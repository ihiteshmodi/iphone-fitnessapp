-- Single source of truth for the Fitness database.
-- Used by the seed script (tools/seed-db) and embedded in the app (tests and first-run).
-- Dates are ISO text (YYYY-MM-DD). Weights are kg, measurements are inches.
PRAGMA foreign_keys = ON;

CREATE TABLE exercises (
    id            INTEGER PRIMARY KEY,
    name          TEXT NOT NULL UNIQUE COLLATE NOCASE,
    muscle        TEXT,
    instructions  TEXT,
    -- library = "Exercise to muscle & instruction" sheet, log = only seen in the Master Sheet, user = created in the app
    source        TEXT NOT NULL DEFAULT 'library' CHECK (source IN ('library', 'log', 'user')),
    exercise_type TEXT NOT NULL DEFAULT 'weightlifting' CHECK (exercise_type IN ('weightlifting', 'calisthenics', 'maintenance')),
    -- maintenance exercises only: what the planned number counts (minutes or seconds)
    measure_unit  TEXT NOT NULL DEFAULT 'min' CHECK (measure_unit IN ('min', 'sec'))
);

-- A training day in the plan. The user can add, remove and reorder days.
-- weekday is ISO (1 = Monday ... 7 = Sunday) and optional; title is an optional free label such as "Pull + Chest".
CREATE TABLE plan_days (
    id       INTEGER PRIMARY KEY,
    position INTEGER NOT NULL UNIQUE CHECK (position >= 1),
    weekday  INTEGER CHECK (weekday BETWEEN 1 AND 7),
    title    TEXT
);

CREATE TABLE plan_entries (
    id          INTEGER PRIMARY KEY,
    day_id      INTEGER NOT NULL REFERENCES plan_days(id) ON DELETE CASCADE,
    position    INTEGER NOT NULL,
    exercise_id INTEGER NOT NULL REFERENCES exercises(id),
    sets        INTEGER NOT NULL CHECK (sets >= 1),
    min_reps    INTEGER NOT NULL CHECK (min_reps >= 0),
    max_reps    INTEGER NOT NULL,
    rep_type    TEXT,
    -- sets = main sets (logged and counted). warmup_sets are reference only: shown with weights, never logged.
    warmup_sets INTEGER NOT NULL DEFAULT 0 CHECK (warmup_sets BETWEEN 0 AND 3),
    CHECK (min_reps <= max_reps),
    UNIQUE (day_id, exercise_id)
);

-- Muscles the user chose for one exercise. No rows for an exercise means "automatic": the app works them out from
-- the exercise's name and group. `part` is a MusclePart key (see src/modules/planning/muscle-anatomy).
CREATE TABLE exercise_muscles (
    exercise_id INTEGER NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
    part        TEXT NOT NULL,
    role        TEXT NOT NULL CHECK (role IN ('primary', 'secondary')),
    PRIMARY KEY (exercise_id, part)
);

-- Whole workouts kept under a name, and routines (ready groups of exercises) to pull into a day. Presets are read-only.
CREATE TABLE saved_workouts (
    id        INTEGER PRIMARY KEY,
    name      TEXT NOT NULL UNIQUE COLLATE NOCASE,
    saved_on  TEXT NOT NULL CHECK (saved_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    is_preset INTEGER NOT NULL DEFAULT 0 CHECK (is_preset IN (0, 1))
);
CREATE TABLE saved_workout_days (
    id         INTEGER PRIMARY KEY,
    workout_id INTEGER NOT NULL REFERENCES saved_workouts(id) ON DELETE CASCADE,
    position   INTEGER NOT NULL,
    weekday    INTEGER CHECK (weekday BETWEEN 1 AND 7),
    title      TEXT
);
CREATE TABLE saved_workout_entries (
    day_id      INTEGER NOT NULL REFERENCES saved_workout_days(id) ON DELETE CASCADE,
    position    INTEGER NOT NULL,
    exercise_id INTEGER NOT NULL REFERENCES exercises(id),
    sets        INTEGER NOT NULL CHECK (sets >= 1),
    min_reps    INTEGER NOT NULL CHECK (min_reps >= 0),
    max_reps    INTEGER NOT NULL,
    warmup_sets INTEGER NOT NULL DEFAULT 0 CHECK (warmup_sets BETWEEN 0 AND 3)
);
CREATE TABLE routines (
    id        INTEGER PRIMARY KEY,
    name      TEXT NOT NULL UNIQUE COLLATE NOCASE,
    is_preset INTEGER NOT NULL DEFAULT 0 CHECK (is_preset IN (0, 1))
);
CREATE TABLE routine_entries (
    routine_id  INTEGER NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
    position    INTEGER NOT NULL,
    exercise_id INTEGER NOT NULL REFERENCES exercises(id),
    sets        INTEGER NOT NULL CHECK (sets >= 1),
    min_reps    INTEGER NOT NULL CHECK (min_reps >= 0),
    max_reps    INTEGER NOT NULL,
    warmup_sets INTEGER NOT NULL DEFAULT 0 CHECK (warmup_sets BETWEEN 0 AND 3)
);

CREATE TABLE set_logs (
    id             INTEGER PRIMARY KEY,
    performed_on   TEXT NOT NULL CHECK (performed_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    exercise_id    INTEGER NOT NULL REFERENCES exercises(id),
    weight_kg      REAL NOT NULL CHECK (weight_kg >= 0),
    reps           INTEGER NOT NULL CHECK (reps >= 0),
    -- muscle label as typed in the old Master Sheet; kept for fidelity, never used for analytics
    logged_muscle  TEXT,
    -- 1 when the set was logged while deload mode was on; can be left out of progress (setting ignore_deload_sessions)
    is_deload      INTEGER NOT NULL DEFAULT 0 CHECK (is_deload IN (0, 1)),
    logged_at_ts   INTEGER,
    session_id     TEXT
);
CREATE INDEX idx_set_logs_exercise_date ON set_logs (exercise_id, performed_on);
CREATE INDEX idx_set_logs_date ON set_logs (performed_on);

-- The answer to "did every rep have a full contraction?", asked once per exercise per day when the top of the rep
-- range is reached. 1 = clean, 0 = not clean. No row means it was never asked (older sessions count as clean).
CREATE TABLE form_checks (
    exercise_id  INTEGER NOT NULL REFERENCES exercises(id) ON DELETE CASCADE,
    performed_on TEXT NOT NULL CHECK (performed_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    clean        INTEGER NOT NULL CHECK (clean IN (0, 1)),
    PRIMARY KEY (exercise_id, performed_on)
);

CREATE TABLE body_weights (
    id          INTEGER PRIMARY KEY,
    measured_on TEXT NOT NULL CHECK (measured_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    weight_kg   REAL NOT NULL CHECK (weight_kg > 0)
);
CREATE INDEX idx_body_weights_date ON body_weights (measured_on);

CREATE TABLE body_measurements (
    id          INTEGER PRIMARY KEY,
    measured_on TEXT NOT NULL CHECK (measured_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    site        TEXT NOT NULL COLLATE NOCASE,
    inches      REAL NOT NULL CHECK (inches > 0)
);
CREATE INDEX idx_body_measurements_site_date ON body_measurements (site, measured_on);

-- direction: grow means at or above the target is achieved (shoulders, arms); reduce means at or below is (waist).
CREATE TABLE measurement_targets (
    site   TEXT PRIMARY KEY COLLATE NOCASE,
    inches REAL NOT NULL CHECK (inches > 0),
    set_on TEXT,
    direction TEXT NOT NULL DEFAULT 'grow' CHECK (direction IN ('grow', 'reduce')),
    unit   TEXT NOT NULL DEFAULT 'in' CHECK (unit IN ('in', 'mm', 'cm', '%'))
);

CREATE TABLE calorie_entries (
    logged_on  TEXT PRIMARY KEY CHECK (logged_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    calories   REAL NOT NULL CHECK (calories > 0),
    multiplier REAL NOT NULL DEFAULT 1 CHECK (multiplier > 0)
);

-- The calories per day that apply from a date onward (and the goal multiplier chosen with them). A day without a row
-- in calorie_entries uses the newest default whose effective_from is on or before it.
CREATE TABLE calorie_defaults (
    effective_from TEXT PRIMARY KEY CHECK (effective_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    calories       REAL NOT NULL CHECK (calories > 0),
    multiplier     REAL NOT NULL DEFAULT 1 CHECK (multiplier > 0)
);

-- Room for improvement: items dismissed for one day (key = rule@day), and rules accepted or marked as not applying.
CREATE TABLE insight_dismissals (
    key TEXT PRIMARY KEY
);
CREATE TABLE insight_rules (
    rule_id TEXT PRIMARY KEY,
    title   TEXT NOT NULL,
    status  TEXT NOT NULL CHECK (status IN ('accepted', 'not_applicable')),
    note    TEXT
);

-- The optional check-in: urine colour and heavy sweat per day, walks after meals, recovery signs per week (Monday).
CREATE TABLE checkins (
    day                  TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    urine                TEXT CHECK (urine IS NULL OR urine IN ('clear', 'pale', 'dark')),
    heavy_sweat          INTEGER CHECK (heavy_sweat IS NULL OR heavy_sweat IN (0, 1)),
    caffeine_before_noon INTEGER CHECK (caffeine_before_noon IS NULL OR caffeine_before_noon IN (0, 1)),
    no_alcohol_within_3h INTEGER CHECK (no_alcohol_within_3h IS NULL OR no_alcohol_within_3h IN (0, 1))
);
CREATE TABLE meal_walks (
    day  TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    meal TEXT NOT NULL,
    PRIMARY KEY (day, meal)
);
CREATE TABLE recovery_signs (
    week_start TEXT NOT NULL CHECK (week_start GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    sign       TEXT NOT NULL,
    PRIMARY KEY (week_start, sign)
);

-- Refeeds while cutting: dates chosen as refeed days (weekdays are the refeed_weekdays setting) and what each day was marked.
CREATE TABLE refeed_days (
    day     TEXT PRIMARY KEY CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    planned INTEGER NOT NULL DEFAULT 0 CHECK (planned IN (0, 1)),
    mark    TEXT CHECK (mark IS NULL OR mark IN ('refeed', 'normal', 'skipped'))
);

CREATE TABLE settings (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

-- Days off logging (a trip, a holiday). ends_on is empty while the break is still on. The calorie maths leaves these days out.
CREATE TABLE break_periods (
    id        INTEGER PRIMARY KEY,
    starts_on TEXT NOT NULL CHECK (starts_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    ends_on   TEXT CHECK (ends_on IS NULL OR (ends_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND ends_on >= starts_on))
);

-- A food, a supplement or a recipe. Nutrition is for base_qty of the food's unit (100 for grams, 1 for a capsule or a piece).
-- label_calories is what the pack says; when it is empty calories are worked out as 4 x protein + 4 x carbs + 9 x fat.
-- price is for one pack of pack_size units. pieces_per_pack and piece_weight let "4 biscuits" become grams.
-- A recipe (kind = 'recipe') has no nutrition of its own: it is worked out from recipe_items and divided by recipe_makes units.
-- estimate_grams: quick add by weight, the grams of real food one unit stands for (a 100 kcal "batch" is about 20 g of a sweet).
CREATE TABLE foods (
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
    notes           TEXT,
    estimate_grams  REAL CHECK (estimate_grams IS NULL OR estimate_grams > 0),
    omega3_form     TEXT CHECK (omega3_form IS NULL OR omega3_form IN ('rTG', 'TG', 'EE', 'algae', 'unknown')),
    glycemic_index  REAL CHECK (glycemic_index IS NULL OR (glycemic_index >= 0 AND glycemic_index <= 115))
);

CREATE TABLE recipe_items (
    recipe_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
    food_id   INTEGER NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
    position  INTEGER NOT NULL DEFAULT 1,
    quantity  REAL NOT NULL CHECK (quantity > 0),
    PRIMARY KEY (recipe_id, food_id)
);

-- The plan applies from effective_from onward until a newer plan starts (the same idea as calorie_defaults).
CREATE TABLE diet_plans (
    effective_from TEXT PRIMARY KEY CHECK (effective_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')
);

-- cycle_mode: daily = every day; weeks and days count cycle_on / cycle_off from cycle_start (a Monday for weeks);
-- weekdays uses the cycle_weekdays bit mask (Monday = 1 ... Sunday = 64); training follows the workout plan's weekdays.
CREATE TABLE diet_plan_items (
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
);

-- A planned item ticked as eaten on one day. Nothing counts until it is ticked.
CREATE TABLE diet_day_ticks (
    day     TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    meal    TEXT NOT NULL,
    food_id INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
    ate_at  TEXT,
    PRIMARY KEY (day, meal, food_id)
);

CREATE TABLE IF NOT EXISTS diet_meal_times (
    day    TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    meal   TEXT NOT NULL,
    ate_at TEXT NOT NULL,
    PRIMARY KEY (day, meal)
);

-- Something eaten on top of the plan. amount is in the food's unit (grams for a packet); pieces is only for showing.
-- Extra nutrients per food, per base_qty (keys such as leucine, trans, epa, vitamin_d). No row = unknown, never 0.
CREATE TABLE food_nutrients (
    food_id  INTEGER NOT NULL REFERENCES foods(id) ON DELETE CASCADE,
    nutrient TEXT NOT NULL,
    amount   REAL NOT NULL CHECK (amount >= 0),
    PRIMARY KEY (food_id, nutrient)
);

-- Whole diets kept under a name ("Summer cut"), to switch back to from any date. Copies of the plan items.
CREATE TABLE saved_diets (
    id       INTEGER PRIMARY KEY,
    name     TEXT NOT NULL UNIQUE COLLATE NOCASE,
    saved_on TEXT NOT NULL CHECK (saved_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')
);
CREATE TABLE saved_diet_items (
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
);

-- A planned meal knowingly not eaten that day, so the app stops asking whether it was forgotten.
CREATE TABLE diet_meal_skips (
    day  TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    meal TEXT NOT NULL,
    PRIMARY KEY (day, meal)
);

-- label, time_tag, ate_at and note are optional: a name of its own (street food logged against a preset), when it was eaten, a note.
CREATE TABLE diet_extras (
    id       INTEGER PRIMARY KEY,
    day      TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    food_id  INTEGER NOT NULL REFERENCES foods(id) ON DELETE RESTRICT,
    amount   REAL NOT NULL CHECK (amount > 0),
    pieces   REAL CHECK (pieces IS NULL OR pieces > 0),
    label    TEXT,
    time_tag TEXT CHECK (time_tag IS NULL OR time_tag IN ('morning', 'noon', 'evening', 'night')),
    ate_at   TEXT,
    note     TEXT
);
CREATE INDEX diet_extras_by_day ON diet_extras(day);

CREATE TABLE IF NOT EXISTS lab_profiles (
    id         TEXT PRIMARY KEY,
    name       TEXT NOT NULL UNIQUE COLLATE NOCASE,
    sex        TEXT NOT NULL DEFAULT 'male' CHECK (sex IN ('male', 'female')),
    birth_date TEXT CHECK (birth_date IS NULL OR birth_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    is_default INTEGER NOT NULL DEFAULT 0 CHECK (is_default IN (0, 1))
);
INSERT OR IGNORE INTO lab_profiles (id, name, sex, birth_date, is_default)
VALUES ('hitesh', 'Hitesh', 'male', NULL, 1);

-- Blood draws: date and the state the draw was taken in (the bloodwork volume's draw protocol). Flags are
-- 1 yes / 0 no / NULL not answered. Results are typed as printed, in a unit the labs catalogue lists for the marker.
CREATE TABLE IF NOT EXISTS lab_draws (
    id                        INTEGER PRIMARY KEY,
    profile_id                TEXT NOT NULL DEFAULT 'hitesh' REFERENCES lab_profiles(id) ON DELETE CASCADE,
    draw_date                 TEXT NOT NULL CHECK (draw_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    draw_time                 TEXT,
    lab                       TEXT,
    fasted_hours              REAL CHECK (fasted_hours IS NULL OR fasted_hours >= 0),
    trained_72h               INTEGER CHECK (trained_72h IS NULL OR trained_72h IN (0, 1)),
    alcohol_5d                INTEGER CHECK (alcohol_5d IS NULL OR alcohol_5d IN (0, 1)),
    biotin_stopped            INTEGER CHECK (biotin_stopped IS NULL OR biotin_stopped IN (0, 1)),
    iron_stopped              INTEGER CHECK (iron_stopped IS NULL OR iron_stopped IN (0, 1)),
    ill_recently              INTEGER CHECK (ill_recently IS NULL OR ill_recently IN (0, 1)),
    cycle_day                 INTEGER CHECK (cycle_day IS NULL OR cycle_day >= 1),
    cycle_phase               TEXT,
    poor_sleep                INTEGER CHECK (poor_sleep IS NULL OR poor_sleep IN (0, 1)),
    acute_stress              INTEGER CHECK (acute_stress IS NULL OR acute_stress IN (0, 1)),
    recent_vaccine_or_surgery INTEGER CHECK (recent_vaccine_or_surgery IS NULL OR recent_vaccine_or_surgery IN (0, 1)),
    meds_noted                TEXT,
    note                      TEXT
);
CREATE TABLE IF NOT EXISTS lab_results (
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
CREATE INDEX IF NOT EXISTS lab_results_by_marker ON lab_results(marker_id);

-- One genotype per gene per profile, picked from that gene's table in the genetics volume (plus optional custom_genotype, lab, and note).
CREATE TABLE IF NOT EXISTS lab_genotypes (
    profile_id      TEXT NOT NULL DEFAULT 'hitesh' REFERENCES lab_profiles(id) ON DELETE CASCADE,
    gene_id         TEXT NOT NULL,
    genotype        TEXT NOT NULL,
    custom_genotype TEXT,
    entered_on      TEXT NOT NULL CHECK (entered_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    lab             TEXT,
    note            TEXT,
    PRIMARY KEY (profile_id, gene_id)
);

CREATE TABLE IF NOT EXISTS lab_custom_genes (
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

CREATE TABLE IF NOT EXISTS lab_marker_overrides (
    profile_id   TEXT NOT NULL DEFAULT 'hitesh' REFERENCES lab_profiles(id) ON DELETE CASCADE,
    marker_id    TEXT NOT NULL,
    optimal_low  REAL,
    optimal_high REAL,
    unit         TEXT NOT NULL,
    note         TEXT,
    PRIMARY KEY (profile_id, marker_id)
);

-- Optional per-muscle weekly hard-set target overrides (default is 10-20 sets per MuscleRegion).
CREATE TABLE IF NOT EXISTS muscle_set_targets (
    region   TEXT PRIMARY KEY,
    min_sets INTEGER NOT NULL CHECK (min_sets >= 0),
    max_sets INTEGER NOT NULL CHECK (max_sets >= min_sets)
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

-- Cycle-scoped dismissals for deload, setup, and coaching banners (hides only for the active week/block cycle).
CREATE TABLE IF NOT EXISTS coaching_banner_dismissals (
    rule_id      TEXT NOT NULL,
    cycle_key    TEXT NOT NULL,
    dismissed_at INTEGER NOT NULL,
    PRIMARY KEY (rule_id, cycle_key)
);

-- Configurable Calisthenics Skill-Tree & DAG Progression System.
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

-- Each setting is one independent knob. history_start_date affects every screen that looks at progress;
-- the deload_* settings only affect the workout targets.
INSERT INTO settings (key, value) VALUES
    ('history_start_date', '2026-08-31'),
    ('day_label_mode', 'number'),
    ('deload_enabled', '0'),
    ('deload_weight_multiplier', '1'),
    ('deload_reps_multiplier', '0.75'),
    ('ignore_deload_sessions', '1'),
    ('protein_g_per_lb', '1.2'),
    ('fat_percent_of_calories', '25'),
    ('protein_min_g', '180'),
    ('diet_fat_percent', '20'),
    ('fat_max_percent', '35'),
    ('fat_floor_g_per_kg', '0.8'),
    ('labs_active_profile_id', 'hitesh');

-- Version 27: supplements the owner stopped, with why, flagged when they come up again.
CREATE TABLE IF NOT EXISTS supplement_stops (
    food_id    INTEGER PRIMARY KEY REFERENCES foods(id) ON DELETE CASCADE,
    stopped_on TEXT NOT NULL CHECK (stopped_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
    reason     TEXT NOT NULL DEFAULT ''
);

-- Version 27: set values edited but not yet saved, kept per skill step so they survive leaving the screen or locking the phone.
CREATE TABLE IF NOT EXISTS calisthenics_set_drafts (
    node_id     TEXT NOT NULL REFERENCES calisthenics_nodes(node_id) ON DELETE CASCADE,
    step        INTEGER NOT NULL CHECK (step >= 1),
    values_json TEXT NOT NULL,
    updated_at  INTEGER NOT NULL,
    PRIMARY KEY (node_id, step)
);

PRAGMA user_version = 27;
