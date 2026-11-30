import Foundation

public enum GlobalSearchDestination: Equatable, Hashable, Sendable {
    case stress
    case breathing
    case recovery
    case sleep
    case strain
    case longevityVo2
    case stepsAndZones
    case wakingPostMeal
    case trendMetric(String)
    case workoutToday
    case workoutHistory
    case calisthenicsSkillTree
    case hiitTimer
    case dietToday
    case savedDiets
    case stackBuilder
    case bloodwork
    case bloodworkMarker(String)
    case principlesAndMaxHr
    case profileAndDefaults
    case whoopBand
    case whoopDiagnostics
}

public struct GlobalSearchEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let category: String
    public let keywords: [String]
    public let destination: GlobalSearchDestination

    public init(id: String, title: String, subtitle: String, category: String, keywords: [String], destination: GlobalSearchDestination) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.keywords = keywords
        self.destination = destination
    }
}

public enum GlobalSearchIndex {
    public static func buildEntries(extraLabMarkers: [(id: String, name: String, chapter: String)] = []) -> [GlobalSearchEntry] {
        var out: [GlobalSearchEntry] = [
            GlobalSearchEntry(
                id: "screen.stress",
                title: "Stress & Diurnal Curve",
                subtitle: "24-hour Baevsky autonomic stress curve, day selector & circadian alertness",
                category: "Body",
                keywords: ["stress", "diurnal", "baevsky", "cortisol", "alertness", "curve", "24h"],
                destination: .stress
            ),
            GlobalSearchEntry(
                id: "screen.breathing",
                title: "Guided Breathing & Biofeedback",
                subtitle: "Physiological sigh, 4-7-8, box breathing, resonance 5.5 & Calm Me wrist pacer",
                category: "Body",
                keywords: ["breathe", "breathing", "sigh", "box", "coherence", "calm", "4-7-8", "pacer"],
                destination: .breathing
            ),
            GlobalSearchEntry(
                id: "screen.longevity",
                title: "Longevity, Fitness Age & VO2 Max",
                subtitle: "VO2 max, Fitness Age, Body Age / Vitality (5 Gompertz factors) & ACSM treadmill",
                category: "Body",
                keywords: ["vo2", "vo2max", "longevity", "vitality", "fitness age", "body age", "gompertz", "treadmill", "pai"],
                destination: .longevityVo2
            ),
            GlobalSearchEntry(
                id: "screen.recovery",
                title: "Recovery & Autonomic Readiness",
                subtitle: "Daily 0–100% readiness, HRV, nocturnal RHR, respiratory rate & 31-day history",
                category: "Body",
                keywords: ["recovery", "readiness", "hrv", "rhr", "autonomic", "baseline"],
                destination: .recovery
            ),
            GlobalSearchEntry(
                id: "screen.sleep",
                title: "Sleep Stages & Overnight Signals",
                subtitle: "4-stage hypnogram, unified HR / HRV / breathing / skin temp chart & naps",
                category: "Body",
                keywords: ["sleep", "hypnogram", "deep", "rem", "nap", "bedtime", "wake", "overnight"],
                destination: .sleep
            ),
            GlobalSearchEntry(
                id: "screen.strain",
                title: "Daily Strain & HR Zones",
                subtitle: "0–21 cardiovascular strain curve, TRIMP & waking heart-rate zones",
                category: "Body",
                keywords: ["strain", "trimp", "tsb", "ctl", "atl", "load"],
                destination: .strain
            ),
            GlobalSearchEntry(
                id: "screen.steps",
                title: "Steps & HR Zone 0–5 Calculator",
                subtitle: "Minute-wise & hourly step line chart, Zone 0–5 filter & gait divisor",
                category: "Body",
                keywords: ["steps", "gait", "walk", "run", "zone 0", "zone 2", "step calculator"],
                destination: .stepsAndZones
            ),
            GlobalSearchEntry(
                id: "screen.waking.postmeal",
                title: "Waking & Post-Meal HR / Skin Temp",
                subtitle: "24h stacked HR & skin temperature scrubber with Wake, Meal & Workout +25m jump pills",
                category: "Body",
                keywords: ["waking", "post-meal", "post meal", "skin temp", "temperature", "heart rate", "thermogenic", "+25m"],
                destination: .wakingPostMeal
            ),
            GlobalSearchEntry(
                id: "screen.workout.history",
                title: "Workout History & Daily Sessions",
                subtitle: "Browse workouts by date with exercises, timestamps, HR curve & zones",
                category: "Workout",
                keywords: ["workout history", "past workouts", "sessions", "exercises", "lifting"],
                destination: .workoutHistory
            ),
            GlobalSearchEntry(
                id: "screen.workout.calisthenics",
                title: "Calisthenics Skill Tree & Editor",
                subtitle: "Muscle-up, pullover, front lever, handstand, planche & human flag DAG progression",
                category: "Workout",
                keywords: ["calisthenics", "skill tree", "planche", "front lever", "muscle-up", "pullover", "handstand", "human flag", "l-sit"],
                destination: .calisthenicsSkillTree
            ),
            GlobalSearchEntry(
                id: "screen.workout.hiit",
                title: "HIIT & Interval Timer",
                subtitle: "Work/rest countdown, HR-guided intervals, presets & WHOOP wrist buzz",
                category: "Workout",
                keywords: ["hiit", "interval", "timer", "norwegian", "4x4", "presets", "stopwatch"],
                destination: .hiitTimer
            ),
            GlobalSearchEntry(
                id: "screen.diet.today",
                title: "Daily Diet & Fiber Targets",
                subtitle: "Today's meals, macros, 14g/1,000 kcal fiber & meal timing",
                category: "Diet",
                keywords: ["diet", "meals", "calories", "macros", "fiber", "protein", "food"],
                destination: .dietToday
            ),
            GlobalSearchEntry(
                id: "screen.diet.saved",
                title: "Saved Diets & Templates",
                subtitle: "Apply, create, or edit items inside saved diet templates",
                category: "Diet",
                keywords: ["saved diets", "templates", "meal plan"],
                destination: .savedDiets
            ),
            GlobalSearchEntry(
                id: "screen.supplements.stack",
                title: "Supplement Stack Builder",
                subtitle: "Compare multivitamin & supplement stacks against full planned day or saved diet",
                category: "Diet",
                keywords: ["stack builder", "supplements", "multivitamin", "micronutrients", "aminos"],
                destination: .stackBuilder
            ),
            GlobalSearchEntry(
                id: "screen.bloodwork",
                title: "Bloodwork & Genetics",
                subtitle: "Multi-profile lab draws, 189-marker JSON import/export & optimal ranges",
                category: "Progress",
                keywords: ["bloodwork", "labs", "biomarkers", "genetics", "json template", "profiles"],
                destination: .bloodwork
            ),
            GlobalSearchEntry(
                id: "screen.principles",
                title: "Execution Principles & Max HR",
                subtitle: "Cardio modality matching, fueling, strides/tempo & VO2 limiter settings",
                category: "Progress",
                keywords: ["principles", "modality", "fueling", "strides", "tempo", "limiter", "max hr"],
                destination: .principlesAndMaxHr
            ),
            GlobalSearchEntry(
                id: "screen.profile",
                title: "Profile & Defaults",
                subtitle: "Birth date, auto weight & waist, HR Zones 1–5, warm-up sets (70/90%) & meal times",
                category: "More",
                keywords: ["profile", "defaults", "rules", "birth date", "age", "weight", "waist", "warm-up", "warmup", "heart rate zones", "tanaka", "karvonen"],
                destination: .profileAndDefaults
            ),
            GlobalSearchEntry(
                id: "screen.whoop.band",
                title: "WHOOP Band & Silent Alarms",
                subtitle: "BLE connection, sync status, Apply-to-All-Days alarms & Restart Band",
                category: "More",
                keywords: ["whoop", "band", "bluetooth", "sync", "alarm", "restart", "reboot", "battery"],
                destination: .whoopBand
            ),
            GlobalSearchEntry(
                id: "screen.whoop.diag",
                title: "WHOOP SQLite Diagnostics",
                subtitle: "Inspect substrate tables, sync cursors & export checkpointed DB",
                category: "More",
                keywords: ["diagnostic", "sqlite", "substrate", "inspector"],
                destination: .whoopDiagnostics
            ),
        ]

        for metric in WhoopMetricsExplorerService.catalogue {
            out.append(GlobalSearchEntry(
                id: "trend.\(metric.id)",
                title: metric.title,
                subtitle: "24-Metric Trends · \(metric.category) (\(metric.unit))",
                category: "24-Metric Trends",
                keywords: [metric.id, metric.title.lowercased(), metric.category.lowercased(), "trend"],
                destination: .trendMetric(metric.id)
            ))
        }

        for marker in extraLabMarkers {
            out.append(GlobalSearchEntry(
                id: "lab.\(marker.id)",
                title: marker.name,
                subtitle: "Bloodwork Marker · \(marker.chapter)",
                category: "Bloodwork",
                keywords: [marker.id.lowercased(), marker.name.lowercased(), marker.chapter.lowercased(), "lab", "bloodwork"],
                destination: .bloodworkMarker(marker.id)
            ))
        }

        return out
    }

    public static func search(_ query: String, in entries: [GlobalSearchEntry], limit: Int = 25) -> [GlobalSearchEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return [] }

        var scored: [(entry: GlobalSearchEntry, score: Int)] = []
        for (idx, entry) in entries.enumerated() {
            let titleLower = entry.title.lowercased()
            let subLower = entry.subtitle.lowercased()
            let kwLower = entry.keywords.map { $0.lowercased() }

            var totalScore = 0
            var matchedAll = true
            for tok in tokens {
                var tokScore = 0
                if titleLower == tok || kwLower.contains(tok) {
                    tokScore = 120
                } else if titleLower.hasPrefix(tok) {
                    tokScore = 95
                } else if kwLower.contains(where: { $0.hasPrefix(tok) }) {
                    tokScore = 80
                } else if titleLower.contains(tok) {
                    tokScore = 65
                } else if kwLower.contains(where: { $0.contains(tok) }) {
                    tokScore = 50
                } else if subLower.contains(tok) {
                    tokScore = 30
                }

                if tokScore == 0 {
                    matchedAll = false
                    break
                }
                totalScore += tokScore
            }

            if matchedAll {
                // Screen entries outrank individual sub-metrics on identical exact keyword hits (e.g. "stress" -> Stress screen first)
                let screenBonus = entry.id.hasPrefix("screen.") ? 15 : 0
                scored.append((entry, totalScore + screenBonus - min(10, idx / 20)))
            }
        }

        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.entry.title < b.entry.title
        }
        return Array(scored.prefix(max(1, limit)).map(\.entry))
    }
}
