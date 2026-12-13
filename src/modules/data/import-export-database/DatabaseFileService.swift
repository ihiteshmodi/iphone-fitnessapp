import Foundation

/// Where the live database file lives on disk.
public struct AppDatabaseLocation {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    /// The app's `Documents` folder. It is visible in the Files app (file sharing is on) and in LiveContainer's
    /// "Open Data Folder", so the database can be dropped in or copied out by hand.
    public static func documents(fileManager: FileManager = .default) throws -> AppDatabaseLocation {
        let directory = try fileManager.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return AppDatabaseLocation(directory: directory)
    }

    public var databaseURL: URL { directory.appendingPathComponent("fitness.sqlite") }
    public var backupsDirectory: URL { directory.appendingPathComponent("Backups", isDirectory: true) }
    /// Where LiveContainer's legacy file picker copies a chosen file.
    public var inboxDirectory: URL { directory.appendingPathComponent("Inbox", isDirectory: true) }
    public var exists: Bool { FileManager.default.fileExists(atPath: databaseURL.path) }
}

/// Imports, validates and exports the single SQLite file that holds all app data.
/// Callers must close any open connection to the live database before `importDatabase`,
/// and reopen it with `openLiveDatabase()` afterwards.
public struct DatabaseFileService {
    public static let notFitnessDatabase = "This is not a Fitness database"
    public static let needsNewerApp = "This database needs a newer app"

    static let requiredTables = [
        "exercises", "plan_days", "plan_entries", "set_logs", "body_weights",
        "body_measurements", "measurement_targets", "calorie_entries", "settings",
    ]
    private static let sqliteHeader = Array("SQLite format 3\0".utf8)

    public let location: AppDatabaseLocation

    public init(location: AppDatabaseLocation) { self.location = location }

    // MARK: Open

    /// Nil on first launch, before any database was imported.
    public func openLiveDatabase() throws -> Database? {
        guard location.exists else { return nil }
        let db = try Database(path: location.databaseURL.path)
        guard db.userVersion <= Schema.currentVersion else { throw ValidationError(Self.needsNewerApp) }
        try Self.migrate(db, from: db.userVersion)
        return db
    }

    /// Creates a brand-new database with the current schema and no data, for starting without any file.
    /// Never replaces an existing database.
    public func createEmptyDatabase() throws {
        guard !location.exists else { throw ValidationError("A database already exists") }
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: location.directory, withIntermediateDirectories: true)

        // Built under a temporary name and moved into place, so a crash never leaves a half-made database.
        let staged = location.directory.appendingPathComponent("fitness-new-\(UUID().uuidString).sqlite")
        defer { try? fileManager.removeItem(at: staged) }
        do {
            let db = try Database(path: staged.path)
            try db.runScript(try Schema.sql())
        }
        try fileManager.moveItem(at: staged, to: location.databaseURL)
    }

    /// Upgrades an older database in place. Each step checks what already exists, so a file whose version number is
    /// older than its actual schema (or a half-finished earlier upgrade) still ends up correct.
    static func migrate(_ db: Database, from version: Int) throws {
        guard version < Schema.currentVersion else { return }
        try db.transaction {
            // Version 2: sets remember whether deload was on, and a setting decides if they count for progress.
            let columns = try db.query("PRAGMA table_info(set_logs)").map { $0.text("name") }
            if !columns.contains("is_deload") {
                try db.execute("ALTER TABLE set_logs ADD COLUMN is_deload INTEGER NOT NULL DEFAULT 0 CHECK (is_deload IN (0, 1))")
            }
            try db.execute("INSERT OR IGNORE INTO settings (key, value) VALUES ('ignore_deload_sessions', '1')")
            // Version 3: muscles the user chose per exercise (no rows = automatic).
            try db.execute("""
                CREATE TABLE IF NOT EXISTS exercise_muscles (
                    exercise_id INTEGER NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
                    part        TEXT NOT NULL,
                    role        TEXT NOT NULL CHECK (role IN ('primary', 'secondary')),
                    PRIMARY KEY (exercise_id, part)
                )
                """)
            // Version 4: calories per day that apply from a date. The newest calories ever typed become the first default.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS calorie_defaults (
                    effective_from TEXT PRIMARY KEY CHECK (effective_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    calories       REAL NOT NULL CHECK (calories > 0),
                    multiplier     REAL NOT NULL DEFAULT 1 CHECK (multiplier > 0)
                )
                """)
            try db.execute("""
                INSERT OR IGNORE INTO calorie_defaults (effective_from, calories, multiplier)
                SELECT logged_on, calories, multiplier FROM calorie_entries ORDER BY logged_on DESC LIMIT 1
                """)
            // Version 5: each measured site grows or reduces. Waist-type sites are the ones where less is better.
            let targetColumns = try db.query("PRAGMA table_info(measurement_targets)").map { $0.text("name") }
            if !targetColumns.contains("direction") {
                try db.execute("ALTER TABLE measurement_targets ADD COLUMN direction TEXT NOT NULL DEFAULT 'grow' CHECK (direction IN ('grow', 'reduce'))")
                try db.execute("""
                    UPDATE measurement_targets SET direction = 'reduce'
                    WHERE site IN ('Waist', 'Waist (belly button)', 'Body Fat (belly button)')
                    """)
            }
            // Version 6: warm-up sets per planned exercise. Existing sets stay main sets, with no warm-ups.
            let entryColumns = try db.query("PRAGMA table_info(plan_entries)").map { $0.text("name") }
            if !entryColumns.contains("warmup_sets") {
                try db.execute("ALTER TABLE plan_entries ADD COLUMN warmup_sets INTEGER NOT NULL DEFAULT 0 CHECK (warmup_sets BETWEEN 0 AND 3)")
            }
            // Version 7: the clean-form answers.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS form_checks (
                    exercise_id  INTEGER NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
                    performed_on TEXT NOT NULL CHECK (performed_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    clean        INTEGER NOT NULL CHECK (clean IN (0, 1)),
                    PRIMARY KEY (exercise_id, performed_on)
                )
                """)
            // Version 8: foods, recipes, the dated diet plan, unticked items, extras, and the diet rules.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS foods (
                    id              INTEGER PRIMARY KEY,
                    name            TEXT NOT NULL UNIQUE COLLATE NOCASE,
                    kind            TEXT NOT NULL DEFAULT 'food' CHECK (kind IN ('food', 'topping', 'supplement', 'herb', 'liquid', 'packaged', 'recipe')),
                    unit            TEXT NOT NULL DEFAULT 'g',
                    base_qty        REAL NOT NULL DEFAULT 100 CHECK (base_qty > 0),
                    protein         REAL NOT NULL DEFAULT 0 CHECK (protein >= 0),
                    carbs           REAL NOT NULL DEFAULT 0 CHECK (carbs >= 0),
                    fat             REAL NOT NULL DEFAULT 0 CHECK (fat >= 0),
                    fiber           REAL NOT NULL DEFAULT 0 CHECK (fiber >= 0),
                    sat_fat         REAL NOT NULL DEFAULT 0 CHECK (sat_fat >= 0),
                    sodium          REAL NOT NULL DEFAULT 0 CHECK (sodium >= 0),
                    label_calories  REAL CHECK (label_calories IS NULL OR label_calories >= 0),
                    price           REAL CHECK (price IS NULL OR price >= 0),
                    pack_size       REAL CHECK (pack_size IS NULL OR pack_size > 0),
                    pieces_per_pack REAL CHECK (pieces_per_pack IS NULL OR pieces_per_pack > 0),
                    piece_weight    REAL CHECK (piece_weight IS NULL OR piece_weight > 0),
                    recipe_makes    REAL CHECK (recipe_makes IS NULL OR recipe_makes > 0),
                    notes           TEXT
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS recipe_items (
                    recipe_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
                    food_id   INTEGER NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
                    position  INTEGER NOT NULL DEFAULT 1,
                    quantity  REAL NOT NULL CHECK (quantity > 0),
                    PRIMARY KEY (recipe_id, food_id)
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS diet_plans (
                    effective_from TEXT PRIMARY KEY CHECK (effective_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS diet_plan_items (
                    id             INTEGER PRIMARY KEY,
                    plan_from      TEXT NOT NULL REFERENCES diet_plans(effective_from) ON DELETE CASCADE,
                    meal           TEXT NOT NULL,
                    position       INTEGER NOT NULL,
                    food_id        INTEGER NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
                    quantity       REAL NOT NULL CHECK (quantity > 0),
                    cycle_mode     TEXT NOT NULL DEFAULT 'daily' CHECK (cycle_mode IN ('daily', 'weeks', 'days', 'weekdays', 'training')),
                    cycle_on       INTEGER CHECK (cycle_on IS NULL OR cycle_on >= 1),
                    cycle_off      INTEGER CHECK (cycle_off IS NULL OR cycle_off >= 1),
                    cycle_start    TEXT CHECK (cycle_start IS NULL OR cycle_start GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    cycle_weekdays INTEGER CHECK (cycle_weekdays IS NULL OR cycle_weekdays BETWEEN 1 AND 127)
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS diet_extras (
                    id      INTEGER PRIMARY KEY,
                    day     TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    food_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
                    amount  REAL NOT NULL CHECK (amount > 0),
                    pieces  REAL CHECK (pieces IS NULL OR pieces > 0)
                )
                """)
            try db.execute("CREATE INDEX IF NOT EXISTS diet_extras_by_day ON diet_extras(day)")
            try db.execute("""
                INSERT OR IGNORE INTO settings (key, value) VALUES
                    ('protein_min_g', '180'), ('diet_fat_percent', '20'), ('fat_ceiling_g_per_lb', '0.4')
                """)
            // Version 9: nothing counts until it is ticked. Items unticked for a day (version 8 stored those) become the
            // exception, so every earlier day keeps exactly what it counted.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS diet_day_ticks (
                    day     TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    meal    TEXT NOT NULL,
                    food_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
                    PRIMARY KEY (day, meal, food_id)
                )
                """)
            let hasSkips = try !db.query("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'diet_day_skips'").isEmpty
            if hasSkips {
                try db.execute("""
                    WITH RECURSIVE
                      latest(day) AS (
                        SELECT MAX(d) FROM (
                          SELECT MAX(day) AS d FROM diet_extras UNION ALL SELECT MAX(day) FROM diet_day_skips
                          UNION ALL SELECT MAX(measured_on) FROM body_weights UNION ALL SELECT MAX(performed_on) FROM set_logs)),
                      days(day) AS (
                        SELECT MIN(effective_from) FROM diet_plans
                        UNION ALL SELECT date(days.day, '+1 day') FROM days, latest WHERE days.day < latest.day)
                    INSERT OR IGNORE INTO diet_day_ticks (day, meal, food_id)
                    SELECT d.day, i.meal, i.food_id
                    FROM days d
                    JOIN diet_plan_items i ON i.plan_from = (SELECT MAX(effective_from) FROM diet_plans WHERE effective_from <= d.day)
                    WHERE d.day IS NOT NULL
                      AND NOT EXISTS (SELECT 1 FROM diet_day_skips s WHERE s.day = d.day AND s.meal = i.meal AND s.food_id = i.food_id)
                    """)
                try db.execute("DROP TABLE diet_day_skips")
            }
            // Version 10: break mode.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS break_periods (
                    id        INTEGER PRIMARY KEY,
                    starts_on TEXT NOT NULL CHECK (starts_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    ends_on   TEXT CHECK (ends_on IS NULL OR (ends_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND ends_on >= starts_on))
                )
                """)
            // Version 11: extras get a name, a time of day and a note; foods can stand for grams in quick add.
            let extraColumns = try db.query("PRAGMA table_info(diet_extras)").map { $0.text("name") }
            if !extraColumns.contains("label") { try db.execute("ALTER TABLE diet_extras ADD COLUMN label TEXT") }
            if !extraColumns.contains("time_tag") {
                try db.execute("ALTER TABLE diet_extras ADD COLUMN time_tag TEXT CHECK (time_tag IS NULL OR time_tag IN ('morning', 'noon', 'evening', 'night'))")
            }
            if !extraColumns.contains("note") { try db.execute("ALTER TABLE diet_extras ADD COLUMN note TEXT") }
            let foodColumns = try db.query("PRAGMA table_info(foods)").map { $0.text("name") }
            if !foodColumns.contains("estimate_grams") {
                try db.execute("ALTER TABLE foods ADD COLUMN estimate_grams REAL CHECK (estimate_grams IS NULL OR estimate_grams > 0)")
                // The owner's own "Extra calorie batches" was meant to be 100 kcal (its note says so) but 7 g + 7 g is 91 kcal.
                // He chose to make it 100 kcal on every day it was used, and to treat one batch as 10 g of a sweet.
                try db.execute("""
                    UPDATE foods SET carbs = 7.7, fat = 7.7, estimate_grams = 10,
                        notes = 'Each batch is 100 calories (7.7 g carbs + 7.7 g fat) and stands for about 10 g of a sweet or snack'
                    WHERE name = 'Extra calorie batches' AND unit = 'unit' AND base_qty = 1 AND protein = 0 AND carbs = 7 AND fat = 7
                    """)
            }
            // Version 12: saved diets.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS saved_diets (
                    id       INTEGER PRIMARY KEY,
                    name     TEXT NOT NULL UNIQUE COLLATE NOCASE,
                    saved_on TEXT NOT NULL CHECK (saved_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS saved_diet_items (
                    diet_id        INTEGER NOT NULL REFERENCES saved_diets(id) ON DELETE CASCADE,
                    meal           TEXT NOT NULL,
                    position       INTEGER NOT NULL,
                    food_id        INTEGER NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
                    quantity       REAL NOT NULL CHECK (quantity > 0),
                    cycle_mode     TEXT NOT NULL DEFAULT 'daily' CHECK (cycle_mode IN ('daily', 'weeks', 'days', 'weekdays', 'training')),
                    cycle_on       INTEGER,
                    cycle_off      INTEGER,
                    cycle_start    TEXT,
                    cycle_weekdays INTEGER,
                    PRIMARY KEY (diet_id, meal, food_id)
                )
                """)
            // Version 13: meals knowingly skipped.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS diet_meal_skips (
                    day  TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    meal TEXT NOT NULL,
                    PRIMARY KEY (day, meal)
                )
                """)
            // Version 14: saved workouts and routines.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS saved_workouts (
                    id        INTEGER PRIMARY KEY,
                    name      TEXT NOT NULL UNIQUE COLLATE NOCASE,
                    saved_on  TEXT NOT NULL CHECK (saved_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    is_preset INTEGER NOT NULL DEFAULT 0 CHECK (is_preset IN (0, 1))
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS saved_workout_days (
                    id         INTEGER PRIMARY KEY,
                    workout_id INTEGER NOT NULL REFERENCES saved_workouts(id) ON DELETE CASCADE,
                    position   INTEGER NOT NULL,
                    weekday    INTEGER CHECK (weekday BETWEEN 1 AND 7),
                    title      TEXT
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS saved_workout_entries (
                    day_id      INTEGER NOT NULL REFERENCES saved_workout_days(id) ON DELETE CASCADE,
                    position    INTEGER NOT NULL,
                    exercise_id INTEGER NOT NULL REFERENCES exercises(id),
                    sets        INTEGER NOT NULL CHECK (sets >= 1),
                    min_reps    INTEGER NOT NULL CHECK (min_reps >= 0),
                    max_reps    INTEGER NOT NULL,
                    warmup_sets INTEGER NOT NULL DEFAULT 0 CHECK (warmup_sets BETWEEN 0 AND 3)
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS routines (
                    id        INTEGER PRIMARY KEY,
                    name      TEXT NOT NULL UNIQUE COLLATE NOCASE,
                    is_preset INTEGER NOT NULL DEFAULT 0 CHECK (is_preset IN (0, 1))
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS routine_entries (
                    routine_id  INTEGER NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
                    position    INTEGER NOT NULL,
                    exercise_id INTEGER NOT NULL REFERENCES exercises(id),
                    sets        INTEGER NOT NULL CHECK (sets >= 1),
                    min_reps    INTEGER NOT NULL CHECK (min_reps >= 0),
                    max_reps    INTEGER NOT NULL,
                    warmup_sets INTEGER NOT NULL DEFAULT 0 CHECK (warmup_sets BETWEEN 0 AND 3)
                )
                """)
            // Version 15: extra nutrients per food and the omega-3 form.
            if !(try db.query("PRAGMA table_info(foods)").map { $0.text("name") }).contains("omega3_form") {
                try db.execute("ALTER TABLE foods ADD COLUMN omega3_form TEXT CHECK (omega3_form IS NULL OR omega3_form IN ('rTG', 'TG', 'EE', 'algae', 'unknown'))")
            }
            try db.execute("""
                CREATE TABLE IF NOT EXISTS food_nutrients (
                    food_id  INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
                    nutrient TEXT NOT NULL,
                    amount   REAL NOT NULL CHECK (amount >= 0),
                    PRIMARY KEY (food_id, nutrient)
                )
                """)
            // Version 16: fat follows the vault (20-35 % of calories, floor 0.8 g/kg) instead of a 0.4 g/lb ceiling.
            try db.execute("INSERT OR IGNORE INTO settings (key, value) VALUES ('fat_max_percent', '35'), ('fat_floor_g_per_kg', '0.8')")
            // Version 16: room for improvement.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS insight_dismissals (
                    key TEXT PRIMARY KEY
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS insight_rules (
                    rule_id TEXT PRIMARY KEY,
                    title   TEXT NOT NULL,
                    status  TEXT NOT NULL CHECK (status IN ('accepted', 'not_applicable')),
                    note    TEXT
                )
                """)
            // Version 17: the check-in.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS checkins (
                    day         TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    urine       TEXT CHECK (urine IS NULL OR urine IN ('clear', 'pale', 'dark')),
                    heavy_sweat INTEGER CHECK (heavy_sweat IS NULL OR heavy_sweat IN (0, 1))
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS meal_walks (
                    day  TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    meal TEXT NOT NULL,
                    PRIMARY KEY (day, meal)
                )
                """)
            try db.execute("""
                CREATE TABLE IF NOT EXISTS recovery_signs (
                    week_start TEXT NOT NULL CHECK (week_start GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    sign       TEXT NOT NULL,
                    PRIMARY KEY (week_start, sign)
                )
                """)
            // Version 18: refeeds.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS refeed_days (
                    day     TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    planned INTEGER NOT NULL DEFAULT 0 CHECK (planned IN (0, 1)),
                    mark    TEXT CHECK (mark IS NULL OR mark IN ('refeed', 'normal', 'skipped'))
                )
                """)
            // Version 19: outside snacks and sweets are mostly carbs, so the owner chose 70% carbs and 30% fat by grams
            // (still 100 kcal), standing for 20 g of food (about 500 kcal per 100 g), on every day it was used.
            try db.execute("""
                UPDATE foods SET carbs = 12.7, fat = 5.5, estimate_grams = 20,
                    notes = 'Each batch is 100 calories (12.7 g carbs + 5.5 g fat, 70/30 by grams) and stands for about 20 g of a sweet or snack'
                WHERE name = 'Extra calorie batches' AND unit = 'unit' AND base_qty = 1 AND protein = 0 AND carbs = 7.7 AND fat = 7.7
                    AND (estimate_grams IS NULL OR estimate_grams = 10)
                """)
            // Version 20: blood draws and their results (Blood Labs).
            try db.runScript(Self.labTables)
            // Version 21: extended pre-analytic draw metadata, custom unit factors, <LOD operators, paired BP, and qualitative/titer results.
            let drawColumns = Set(try db.query("PRAGMA table_info(lab_draws)").map { $0.text("name") })
            for (col, ddl) in [
                ("cycle_day", "INTEGER CHECK (cycle_day IS NULL OR cycle_day >= 1)"),
                ("cycle_phase", "TEXT"),
                ("poor_sleep", "INTEGER CHECK (poor_sleep IS NULL OR poor_sleep IN (0, 1))"),
                ("acute_stress", "INTEGER CHECK (acute_stress IS NULL OR acute_stress IN (0, 1))"),
                ("recent_vaccine_or_surgery", "INTEGER CHECK (recent_vaccine_or_surgery IS NULL OR recent_vaccine_or_surgery IN (0, 1))"),
                ("meds_noted", "TEXT"),
            ] where !drawColumns.contains(col) {
                try db.execute("ALTER TABLE lab_draws ADD COLUMN \(col) \(ddl)")
            }
            let resultColumns = Set(try db.query("PRAGMA table_info(lab_results)").map { $0.text("name") })
            if !resultColumns.contains("text_value") {
                try db.runScript("""
                    CREATE TABLE lab_results_v21 (
                        id                INTEGER PRIMARY KEY,
                        draw_id           INTEGER NOT NULL REFERENCES lab_draws(id) ON DELETE CASCADE,
                        marker_id         TEXT NOT NULL,
                        value             REAL,
                        text_value        TEXT,
                        value_operator    TEXT CHECK (value_operator IS NULL OR value_operator IN ('=', '<', '>')),
                        secondary_value   REAL,
                        custom_to_default REAL CHECK (custom_to_default IS NULL OR custom_to_default > 0),
                        specimen          TEXT,
                        assay             TEXT,
                        unit              TEXT NOT NULL,
                        lab_low           REAL,
                        lab_high          REAL,
                        CHECK (value IS NOT NULL OR text_value IS NOT NULL)
                    );
                    INSERT INTO lab_results_v21 (id, draw_id, marker_id, value, unit, lab_low, lab_high)
                    SELECT id, draw_id, marker_id, value, unit, lab_low, lab_high FROM lab_results;
                    DROP TABLE lab_results;
                    ALTER TABLE lab_results_v21 RENAME TO lab_results;
                    CREATE INDEX IF NOT EXISTS lab_results_by_marker ON lab_results(marker_id);
                    """)
            }
            // Version 22: glycemic_index on foods + unit ('in', 'mm', 'cm', '%') on measurement_targets.
            let foodColumnsV22 = Set(try db.query("PRAGMA table_info(foods)").map { $0.text("name") })
            if !foodColumnsV22.contains("glycemic_index") {
                try db.execute("ALTER TABLE foods ADD COLUMN glycemic_index REAL CHECK (glycemic_index IS NULL OR (glycemic_index >= 0 AND glycemic_index <= 115))")
            }
            let targetColumnsV22 = Set(try db.query("PRAGMA table_info(measurement_targets)").map { $0.text("name") })
            if !targetColumnsV22.contains("unit") {
                try db.execute("ALTER TABLE measurement_targets ADD COLUMN unit TEXT NOT NULL DEFAULT 'in' CHECK (unit IN ('in', 'mm', 'cm', '%'))")
                try db.execute("UPDATE measurement_targets SET unit = 'mm' WHERE site LIKE 'Body Fat (%' COLLATE NOCASE")
                try db.execute("UPDATE measurement_targets SET unit = '%' WHERE site = 'Body Fat' COLLATE NOCASE")
            }
            // Version 23: configurable per-muscle weekly set targets + Vitamin D3 (IU) & functional compounds upgrade on existing supplements.
            try db.execute("""
                CREATE TABLE IF NOT EXISTS muscle_set_targets (
                    region   TEXT PRIMARY KEY,
                    min_sets INTEGER NOT NULL CHECK (min_sets >= 0),
                    max_sets INTEGER NOT NULL CHECK (max_sets >= min_sets)
                )
                """)
            try db.execute("""
                DELETE FROM food_nutrients WHERE nutrient = 'vitamin_d' AND amount = 125
                    AND food_id IN (SELECT id FROM foods WHERE name IN ('D3 5000IU and K2 MK7 100mcg capsule - Nutrija', 'D3 5000IU and K@ 100mcg capsule - Nutrija'))
                """)
            try db.execute("""
                INSERT OR IGNORE INTO food_nutrients (food_id, nutrient, amount)
                SELECT id, 'vitamin_d3', 5000 FROM foods
                WHERE name IN ('D3 5000IU and K2 MK7 100mcg capsule - Nutrija', 'D3 5000IU and K@ 100mcg capsule - Nutrija')
                """)
            try db.execute("""
                DELETE FROM food_nutrients WHERE nutrient = 'vitamin_d' AND amount = 300
                    AND food_id IN (SELECT id FROM foods WHERE name = 'D3 6000IU spray - Zeelabs (custom)')
                """)
            try db.execute("""
                INSERT OR IGNORE INTO food_nutrients (food_id, nutrient, amount)
                SELECT id, 'vitamin_d3', 12000 FROM foods WHERE name = 'D3 6000IU spray - Zeelabs (custom)'
                """)
            try db.execute("""
                INSERT OR IGNORE INTO food_nutrients (food_id, nutrient, amount)
                SELECT id, 'creatine', 1.0 FROM foods WHERE name IN ('Creatine monohydrate - ASES', 'Creatine - ASES')
                """)
            try db.execute("""
                INSERT OR IGNORE INTO food_nutrients (food_id, nutrient, amount)
                SELECT id, 'glycine', 1.0 FROM foods WHERE name = 'Glycine - ASES'
                """)
            try db.execute("""
                INSERT OR IGNORE INTO food_nutrients (food_id, nutrient, amount)
                SELECT id, 'psyllium', 1.0 FROM foods WHERE name = 'Psyllium Husk - ASES'
                """)
            try db.execute("UPDATE foods SET fiber = 0.85 WHERE name = 'Psyllium Husk - ASES' AND fiber = 0")
            // Version 24: ate_at meal timestamps, caffeine/alcohol check-ins, set timestamps, live workout sessions,
            // HIIT presets, ACSM treadmill logs, 7-day WHOOP alarms, genetics/lab editability & marker overrides.
            let setColsV24 = Set(try db.query("PRAGMA table_info(set_logs)").map { $0.text("name") })
            if !setColsV24.contains("logged_at_ts") {
                try db.execute("ALTER TABLE set_logs ADD COLUMN logged_at_ts INTEGER")
            }
            if !setColsV24.contains("session_id") {
                try db.execute("ALTER TABLE set_logs ADD COLUMN session_id TEXT")
            }
            let checkinColsV24 = Set(try db.query("PRAGMA table_info(checkins)").map { $0.text("name") })
            if !checkinColsV24.contains("caffeine_before_noon") {
                try db.execute("ALTER TABLE checkins ADD COLUMN caffeine_before_noon INTEGER CHECK (caffeine_before_noon IS NULL OR caffeine_before_noon IN (0, 1))")
            }
            if !checkinColsV24.contains("no_alcohol_within_3h") {
                try db.execute("ALTER TABLE checkins ADD COLUMN no_alcohol_within_3h INTEGER CHECK (no_alcohol_within_3h IS NULL OR no_alcohol_within_3h IN (0, 1))")
            }
            let tickColsV24 = Set(try db.query("PRAGMA table_info(diet_day_ticks)").map { $0.text("name") })
            if !tickColsV24.contains("ate_at") {
                try db.execute("ALTER TABLE diet_day_ticks ADD COLUMN ate_at TEXT")
            }
            try db.execute("""
                CREATE TABLE IF NOT EXISTS diet_meal_times (
                    day    TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    meal   TEXT NOT NULL,
                    ate_at TEXT NOT NULL,
                    PRIMARY KEY (day, meal)
                )
                """)
            let extraColsV24 = Set(try db.query("PRAGMA table_info(diet_extras)").map { $0.text("name") })
            if !extraColsV24.contains("ate_at") {
                try db.execute("ALTER TABLE diet_extras ADD COLUMN ate_at TEXT")
            }
            let genotypeColsV24 = Set(try db.query("PRAGMA table_info(lab_genotypes)").map { $0.text("name") })
            if !genotypeColsV24.contains("custom_genotype") {
                try db.execute("ALTER TABLE lab_genotypes ADD COLUMN custom_genotype TEXT")
            }
            if !genotypeColsV24.contains("lab") {
                try db.execute("ALTER TABLE lab_genotypes ADD COLUMN lab TEXT")
            }
            if !genotypeColsV24.contains("note") {
                try db.execute("ALTER TABLE lab_genotypes ADD COLUMN note TEXT")
            }
            try db.runScript("""
                CREATE TABLE IF NOT EXISTS lab_custom_genes (
                    id         TEXT PRIMARY KEY,
                    name       TEXT NOT NULL,
                    variant    TEXT,
                    genotype   TEXT NOT NULL,
                    entered_on TEXT NOT NULL CHECK (entered_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    lab        TEXT,
                    note       TEXT
                );
                CREATE TABLE IF NOT EXISTS lab_marker_overrides (
                    marker_id    TEXT PRIMARY KEY,
                    optimal_low  REAL,
                    optimal_high REAL,
                    unit         TEXT NOT NULL,
                    note         TEXT
                );
                CREATE TABLE IF NOT EXISTS workout_sessions (
                    id                    TEXT PRIMARY KEY,
                    performed_on          TEXT NOT NULL CHECK (performed_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    kind                  TEXT NOT NULL DEFAULT 'lifting' CHECK (kind IN ('lifting', 'easy_cardio', 'intervals', 'tempo', 'long_endurance')),
                    sport                 TEXT NOT NULL DEFAULT 'Strength',
                    start_ts              INTEGER NOT NULL,
                    end_ts                INTEGER,
                    active_kcal           REAL,
                    avg_hr                INTEGER,
                    max_hr                INTEGER,
                    strain                REAL,
                    zone0_sec             INTEGER NOT NULL DEFAULT 0,
                    zone1_sec             INTEGER NOT NULL DEFAULT 0,
                    zone2_sec             INTEGER NOT NULL DEFAULT 0,
                    zone3_sec             INTEGER NOT NULL DEFAULT 0,
                    zone4_sec             INTEGER NOT NULL DEFAULT 0,
                    zone5_sec             INTEGER NOT NULL DEFAULT 0,
                    long_endurance_exempt INTEGER NOT NULL DEFAULT 0 CHECK (long_endurance_exempt IN (0, 1)),
                    notes                 TEXT
                );
                CREATE INDEX IF NOT EXISTS idx_workout_sessions_date ON workout_sessions(performed_on);
                CREATE TABLE IF NOT EXISTS hiit_presets (
                    id       TEXT PRIMARY KEY,
                    name     TEXT NOT NULL,
                    mode     TEXT NOT NULL CHECK (mode IN ('time', 'hr_threshold')),
                    work_sec INTEGER NOT NULL DEFAULT 30 CHECK (work_sec >= 5),
                    rest_sec INTEGER NOT NULL DEFAULT 90 CHECK (rest_sec >= 5),
                    rounds   INTEGER NOT NULL DEFAULT 8 CHECK (rounds >= 1),
                    high_bpm INTEGER NOT NULL DEFAULT 170 CHECK (high_bpm >= 60),
                    low_bpm  INTEGER NOT NULL DEFAULT 130 CHECK (low_bpm >= 40),
                    position INTEGER NOT NULL DEFAULT 1
                );
                CREATE TABLE IF NOT EXISTS treadmill_vo2_logs (
                    id               INTEGER PRIMARY KEY,
                    logged_on        TEXT NOT NULL CHECK (logged_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    speed_kmh        REAL NOT NULL CHECK (speed_kmh > 0),
                    grade_pct        REAL NOT NULL CHECK (grade_pct >= 0),
                    duration_min     REAL NOT NULL CHECK (duration_min > 0),
                    steady_hr        INTEGER CHECK (steady_hr IS NULL OR steady_hr > 0),
                    resting_hr       INTEGER,
                    max_hr           INTEGER,
                    vo2_ml_kg_min    REAL NOT NULL,
                    estimated_vo2max REAL NOT NULL,
                    notes            TEXT
                );
                CREATE INDEX IF NOT EXISTS idx_treadmill_vo2_logs_date ON treadmill_vo2_logs(logged_on);
                CREATE TABLE IF NOT EXISTS whoop_alarm_schedules (
                    weekday              INTEGER PRIMARY KEY CHECK (weekday BETWEEN 1 AND 7),
                    hour                 INTEGER NOT NULL CHECK (hour BETWEEN 0 AND 23),
                    minute               INTEGER NOT NULL CHECK (minute BETWEEN 0 AND 59),
                    enabled              INTEGER NOT NULL DEFAULT 0 CHECK (enabled IN (0, 1)),
                    smart_window_minutes INTEGER NOT NULL DEFAULT 0 CHECK (smart_window_minutes BETWEEN 0 AND 60)
                );
                """)
            // Version 25: multi-profile Bloodwork & Genetics ('hitesh' default profile owning all pre-existing draws, genotypes, custom genes & overrides).
            try db.runScript("""
                CREATE TABLE IF NOT EXISTS lab_profiles (
                    id         TEXT PRIMARY KEY,
                    name       TEXT NOT NULL UNIQUE COLLATE NOCASE,
                    sex        TEXT NOT NULL DEFAULT 'male' CHECK (sex IN ('male', 'female')),
                    birth_date TEXT CHECK (birth_date IS NULL OR birth_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    is_default INTEGER NOT NULL DEFAULT 0 CHECK (is_default IN (0, 1))
                );
                INSERT OR IGNORE INTO lab_profiles (id, name, sex, birth_date, is_default)
                VALUES (
                    'hitesh',
                    'Hitesh',
                    COALESCE((SELECT CASE WHEN value IN ('male', 'female') THEN value ELSE 'male' END FROM settings WHERE key = 'labs_sex'), 'male'),
                    (SELECT value FROM settings WHERE key = 'labs_birth_date' AND value GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    1
                );
                INSERT OR IGNORE INTO settings (key, value) VALUES ('labs_active_profile_id', 'hitesh');
                """)
            let drawColsV25 = Set(try db.query("PRAGMA table_info(lab_draws)").map { $0.text("name") })
            if !drawColsV25.contains("profile_id") {
                try db.execute("ALTER TABLE lab_draws ADD COLUMN profile_id TEXT NOT NULL DEFAULT 'hitesh'")
            }
            let genotypeColsV25 = Set(try db.query("PRAGMA table_info(lab_genotypes)").map { $0.text("name") })
            if !genotypeColsV25.contains("profile_id") {
                try db.runScript("""
                    CREATE TABLE lab_genotypes_v25 (
                        profile_id      TEXT NOT NULL DEFAULT 'hitesh' REFERENCES lab_profiles(id) ON DELETE CASCADE,
                        gene_id         TEXT NOT NULL,
                        genotype        TEXT NOT NULL,
                        custom_genotype TEXT,
                        entered_on      TEXT NOT NULL CHECK (entered_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                        lab             TEXT,
                        note            TEXT,
                        PRIMARY KEY (profile_id, gene_id)
                    );
                    INSERT INTO lab_genotypes_v25 (profile_id, gene_id, genotype, custom_genotype, entered_on, lab, note)
                    SELECT 'hitesh', gene_id, genotype, custom_genotype, entered_on, lab, note FROM lab_genotypes;
                    DROP TABLE lab_genotypes;
                    ALTER TABLE lab_genotypes_v25 RENAME TO lab_genotypes;
                    """)
            }
            let customGeneColsV25 = Set(try db.query("PRAGMA table_info(lab_custom_genes)").map { $0.text("name") })
            if !customGeneColsV25.contains("profile_id") {
                try db.runScript("""
                    CREATE TABLE lab_custom_genes_v25 (
                        profile_id TEXT NOT NULL DEFAULT 'hitesh' REFERENCES lab_profiles(id) ON DELETE CASCADE,
                        id         TEXT NOT NULL,
                        name       TEXT NOT NULL,
                        variant    TEXT,
                        genotype   TEXT NOT NULL,
                        entered_on TEXT NOT NULL CHECK (entered_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                        lab        TEXT,
                        note       TEXT,
                        PRIMARY KEY (profile_id, id)
                    );
                    INSERT INTO lab_custom_genes_v25 (profile_id, id, name, variant, genotype, entered_on, lab, note)
                    SELECT 'hitesh', id, name, variant, genotype, entered_on, lab, note FROM lab_custom_genes;
                    DROP TABLE lab_custom_genes;
                    ALTER TABLE lab_custom_genes_v25 RENAME TO lab_custom_genes;
                    """)
            }
            let overrideColsV25 = Set(try db.query("PRAGMA table_info(lab_marker_overrides)").map { $0.text("name") })
            if !overrideColsV25.contains("profile_id") {
                try db.runScript("""
                    CREATE TABLE lab_marker_overrides_v25 (
                        profile_id   TEXT NOT NULL DEFAULT 'hitesh' REFERENCES lab_profiles(id) ON DELETE CASCADE,
                        marker_id    TEXT NOT NULL,
                        optimal_low  REAL,
                        optimal_high REAL,
                        unit         TEXT NOT NULL,
                        note         TEXT,
                        PRIMARY KEY (profile_id, marker_id)
                    );
                    INSERT INTO lab_marker_overrides_v25 (profile_id, marker_id, optimal_low, optimal_high, unit, note)
                    SELECT 'hitesh', marker_id, optimal_low, optimal_high, unit, note FROM lab_marker_overrides;
                    DROP TABLE lab_marker_overrides;
                    ALTER TABLE lab_marker_overrides_v25 RENAME TO lab_marker_overrides;
                    """)
            }
            // Version 26: cycle-scoped coaching/deload banner dismissals + exercise_type ('weightlifting' | 'calisthenics') & Calisthenics Skill-Tree DAG tables.
            let exColsV26 = Set(try db.query("PRAGMA table_info(exercises)").map { $0.text("name") })
            if !exColsV26.contains("exercise_type") {
                try db.execute("ALTER TABLE exercises ADD COLUMN exercise_type TEXT NOT NULL DEFAULT 'weightlifting' CHECK (exercise_type IN ('weightlifting', 'calisthenics', 'maintenance'))")
            }
            try db.runScript("""
                CREATE TABLE IF NOT EXISTS coaching_banner_dismissals (
                    rule_id      TEXT NOT NULL,
                    cycle_key    TEXT NOT NULL,
                    dismissed_at INTEGER NOT NULL,
                    PRIMARY KEY (rule_id, cycle_key)
                );
                CREATE TABLE IF NOT EXISTS calisthenics_pipelines (
                    id       TEXT PRIMARY KEY,
                    name     TEXT NOT NULL,
                    position INTEGER NOT NULL DEFAULT 1
                );
                CREATE TABLE IF NOT EXISTS calisthenics_nodes (
                    node_id            TEXT PRIMARY KEY,
                    pipeline_id        TEXT NOT NULL REFERENCES calisthenics_pipelines(id) ON DELETE CASCADE,
                    name               TEXT NOT NULL,
                    slot               TEXT NOT NULL,
                    unlocked_by_json   TEXT NOT NULL DEFAULT '[]',
                    next_nodes_json    TEXT NOT NULL DEFAULT '[]',
                    tendon_safety_lock INTEGER NOT NULL DEFAULT 0 CHECK (tendon_safety_lock IN (0, 1)),
                    manual_unlocked    INTEGER NOT NULL DEFAULT 0 CHECK (manual_unlocked IN (0, 1)),
                    mastered           INTEGER NOT NULL DEFAULT 0 CHECK (mastered IN (0, 1)),
                    active_step        INTEGER NOT NULL DEFAULT 1 CHECK (active_step >= 1),
                    assigned_day_ids   TEXT,
                    position           INTEGER NOT NULL DEFAULT 1
                );
                CREATE TABLE IF NOT EXISTS calisthenics_sub_steps (
                    node_id      TEXT NOT NULL REFERENCES calisthenics_nodes(node_id) ON DELETE CASCADE,
                    step         INTEGER NOT NULL CHECK (step >= 1),
                    name         TEXT NOT NULL,
                    prescription TEXT NOT NULL,
                    gate         TEXT NOT NULL,
                    completed    INTEGER NOT NULL DEFAULT 0 CHECK (completed IN (0, 1)),
                    completed_on TEXT,
                    PRIMARY KEY (node_id, step)
                );
                CREATE TABLE IF NOT EXISTS calisthenics_logs (
                    id               INTEGER PRIMARY KEY,
                    performed_on     TEXT NOT NULL CHECK (performed_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    node_id          TEXT NOT NULL REFERENCES calisthenics_nodes(node_id) ON DELETE CASCADE,
                    step             INTEGER NOT NULL CHECK (step >= 1),
                    sets_completed   INTEGER NOT NULL CHECK (sets_completed >= 1),
                    reps_or_seconds  INTEGER NOT NULL CHECK (reps_or_seconds >= 0),
                    metric_kind      TEXT NOT NULL DEFAULT 'reps' CHECK (metric_kind IN ('reps', 'seconds', 'pulses', 'cycles', 'steps')),
                    clean_form       INTEGER NOT NULL DEFAULT 1 CHECK (clean_form IN (0, 1)),
                    tendon_pain_free INTEGER NOT NULL DEFAULT 1 CHECK (tendon_pain_free IN (0, 1)),
                    graduated_step   INTEGER NOT NULL DEFAULT 0 CHECK (graduated_step IN (0, 1)),
                    logged_at_ts     INTEGER,
                    notes            TEXT
                );
                CREATE INDEX IF NOT EXISTS idx_calisthenics_logs_node_date ON calisthenics_logs (node_id, performed_on);
                CREATE TABLE IF NOT EXISTS calisthenics_day_order (
                    day_id   INTEGER NOT NULL REFERENCES plan_days(id) ON DELETE CASCADE,
                    item_key TEXT NOT NULL,
                    position INTEGER NOT NULL,
                    PRIMARY KEY (day_id, item_key)
                );
                """)
            // Version 27: supplements stopped, with the reason.
            try db.runScript("""
                CREATE TABLE IF NOT EXISTS supplement_stops (
                    food_id    INTEGER PRIMARY KEY REFERENCES foods(id) ON DELETE CASCADE,
                    stopped_on TEXT NOT NULL CHECK (stopped_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
                    reason     TEXT NOT NULL DEFAULT ''
                );
                CREATE TABLE IF NOT EXISTS calisthenics_set_drafts (
                    node_id     TEXT NOT NULL REFERENCES calisthenics_nodes(node_id) ON DELETE CASCADE,
                    step        INTEGER NOT NULL CHECK (step >= 1),
                    values_json TEXT NOT NULL,
                    updated_at  INTEGER NOT NULL,
                    PRIMARY KEY (node_id, step)
                );
                """)
        }
        // Outside the transaction on purpose: SQLite only lets foreign keys be switched off between transactions.
        try allowMaintenanceExercises(db)
        try db.execute("PRAGMA user_version = \(Schema.currentVersion)")
    }

    /// Version 27: exercises may be 'maintenance' and carry a measure unit. SQLite cannot change a CHECK in place, so the table is rebuilt.
    private static func allowMaintenanceExercises(_ db: Database) throws {
        let definition = try db.query("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'exercises'").first?.optionalText("sql") ?? ""
        guard !definition.contains("'maintenance'") || !definition.contains("measure_unit") else { return }
        try db.execute("PRAGMA foreign_keys = OFF")
        defer { try? db.execute("PRAGMA foreign_keys = ON") }
        try db.transaction {
            try db.runScript("""
                CREATE TABLE exercises_v27 (
                    id            INTEGER PRIMARY KEY,
                    name          TEXT NOT NULL UNIQUE COLLATE NOCASE,
                    muscle        TEXT,
                    instructions  TEXT,
                    source        TEXT NOT NULL DEFAULT 'library' CHECK (source IN ('library', 'log', 'user')),
                    exercise_type TEXT NOT NULL DEFAULT 'weightlifting' CHECK (exercise_type IN ('weightlifting', 'calisthenics', 'maintenance')),
                    measure_unit  TEXT NOT NULL DEFAULT 'min' CHECK (measure_unit IN ('min', 'sec'))
                );
                INSERT INTO exercises_v27 (id, name, muscle, instructions, source, exercise_type)
                    SELECT id, name, muscle, instructions, source, exercise_type FROM exercises;
                DROP TABLE exercises;
                ALTER TABLE exercises_v27 RENAME TO exercises;
                """)
        }
    }

    private static let labTables = """
-- Blood draws: date and the state the draw was taken in (the bloodwork volume's draw protocol). Flags are
-- 1 yes / 0 no / NULL not answered. Results are typed as printed, in a unit the labs catalogue lists for the marker.
CREATE TABLE IF NOT EXISTS lab_draws (
    id             INTEGER PRIMARY KEY,
    draw_date      TEXT NOT NULL CHECK (draw_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    draw_time      TEXT,
    lab            TEXT,
    fasted_hours   REAL CHECK (fasted_hours IS NULL OR fasted_hours >= 0),
    trained_72h    INTEGER CHECK (trained_72h IS NULL OR trained_72h IN (0, 1)),
    alcohol_5d     INTEGER CHECK (alcohol_5d IS NULL OR alcohol_5d IN (0, 1)),
    biotin_stopped INTEGER CHECK (biotin_stopped IS NULL OR biotin_stopped IN (0, 1)),
    iron_stopped   INTEGER CHECK (iron_stopped IS NULL OR iron_stopped IN (0, 1)),
    ill_recently   INTEGER CHECK (ill_recently IS NULL OR ill_recently IN (0, 1)),
    note           TEXT
);
CREATE TABLE IF NOT EXISTS lab_results (
    id        INTEGER PRIMARY KEY,
    draw_id   INTEGER NOT NULL REFERENCES lab_draws(id) ON DELETE CASCADE,
    marker_id TEXT NOT NULL,
    value     REAL NOT NULL,
    unit      TEXT NOT NULL,
    lab_low   REAL,
    lab_high  REAL
);
CREATE INDEX IF NOT EXISTS lab_results_by_marker ON lab_results(marker_id);
-- One genotype per gene, picked from that gene's table in the genetics volume.
CREATE TABLE IF NOT EXISTS lab_genotypes (
    gene_id    TEXT PRIMARY KEY,
    genotype   TEXT NOT NULL,
    entered_on TEXT NOT NULL CHECK (entered_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')
);
"""

    // MARK: Find

    private static let databaseExtensions: Set<String> = ["sqlite", "sqlite3", "db"]
    private static let listingLimit = 12

    /// Fitness databases lying in the app folder under another name, for example a copy made by hand ("fitness 2.sqlite")
    /// or the Inbox copy made by LiveContainer's legacy file picker. Newest first. The live database and backups are skipped.
    public func foundDatabases() -> [URL] {
        let candidates = [location.directory, location.inboxDirectory].flatMap { files(in: $0) }
            .filter { Self.databaseExtensions.contains($0.pathExtension.lowercased()) }
            .filter { $0.standardizedFileURL != location.databaseURL.standardizedFileURL }
            .filter { (try? validate(fileAt: $0)) != nil }
        return candidates.sorted { modified($0) > modified($1) }
    }

    /// Names of the files in the app folder (hidden ones left out), so the screen can show what the app sees.
    public func folderListing() -> [String] {
        Array(files(in: location.directory).map(\.lastPathComponent).sorted().prefix(Self.listingLimit))
    }

    private func files(in directory: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        return urls.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
    }

    private func modified(_ url: URL) -> Date {
        ((try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate) ?? .distantPast
    }

    // MARK: Validate

    public func validate(fileAt url: URL) throws {
        let notFitness = ValidationError(Self.notFitnessDatabase)
        guard Self.hasSQLiteHeader(url) else { throw notFitness }

        let db: Database
        do { db = try Database(path: url.path, readOnly: true) } catch { throw notFitness }

        // A garbage body behind a valid header only shows up once SQLite reads pages.
        let tables: Set<String>
        do {
            tables = Set(try db.query("SELECT name FROM sqlite_master WHERE type = 'table'").map { $0.text("name") })
        } catch { throw notFitness }
        guard Self.requiredTables.allSatisfy(tables.contains) else { throw notFitness }

        let integrity = try? db.query("PRAGMA integrity_check").map { $0.text("integrity_check") }
        guard integrity == ["ok"] else { throw notFitness }

        guard db.userVersion <= Schema.currentVersion else { throw ValidationError(Self.needsNewerApp) }
    }

    private static func hasSQLiteHeader(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: sqliteHeader.count)) ?? Data()
        return Array(header) == sqliteHeader
    }

    // MARK: Import

    /// Replaces the live database with `source`. The old one is kept in `Backups/` first, because an
    /// import is the one action that can destroy weeks of logs. The new file is staged next to the
    /// live one so the final move is a same-volume atomic rename.
    public func importDatabase(from source: URL, clock: AppClock) throws {
        try validate(fileAt: source)

        let fileManager = FileManager.default
        try fileManager.createDirectory(at: location.directory, withIntermediateDirectories: true)
        let staged = location.directory.appendingPathComponent(".import-\(UUID().uuidString).tmp")
        do {
            try fileManager.copyItem(at: source, to: staged)
            try validate(fileAt: staged)
            let stagedVersion = try Database(path: staged.path, readOnly: true).userVersion
            try Self.migrateFile(at: staged, from: stagedVersion)

            if location.exists { try backUpLiveDatabase(clock: clock) }
            try replaceLiveDatabase(with: staged)
        } catch {
            try? fileManager.removeItem(at: staged)
            throw error
        }
    }

    /// Hook for future schema upgrades; nothing to do while only version 1 exists.
    private static func migrateFile(at url: URL, from version: Int) throws {}

    private func backUpLiveDatabase(clock: AppClock) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: location.backupsDirectory, withIntermediateDirectories: true)

        var counter = 1
        var backup: URL
        repeat {
            backup = location.backupsDirectory.appendingPathComponent("fitness-before-import-\(clock.today())-\(counter).sqlite")
            counter += 1
        } while fileManager.fileExists(atPath: backup.path)

        try fileManager.moveItem(at: location.databaseURL, to: backup)
        // Leftover journal files would otherwise be applied to the new database.
        for suffix in ["-wal", "-shm", "-journal"] {
            try? fileManager.removeItem(atPath: location.databaseURL.path + suffix)
        }
    }

    private func replaceLiveDatabase(with staged: URL) throws {
        try FileManager.default.moveItem(at: staged, to: location.databaseURL)
    }

    // MARK: Export

    /// Writes a dated copy into `directory`. `VACUUM INTO` takes a consistent snapshot through the live
    /// connection, so a plain file copy never catches a half-written page or misses WAL content.
    public func export(from db: Database, clock: AppClock, to directory: URL) throws -> URL {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        var target = directory.appendingPathComponent("fitness-\(clock.today()).sqlite")
        var suffix = 2
        while fileManager.fileExists(atPath: target.path) {
            target = directory.appendingPathComponent("fitness-\(clock.today())-\(suffix).sqlite")
            suffix += 1
        }

        do {
            try db.execute("VACUUM INTO ?", [.text(target.path)])
            try validate(fileAt: target)
        } catch {
            try? fileManager.removeItem(at: target)
            throw error
        }
        return target
    }
}
