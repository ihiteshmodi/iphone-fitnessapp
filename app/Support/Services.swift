import FitnessCore
import Foundation

/// Every service the screens need, built once per open database (the composition root for the app).
final class Services: ObservableObject {
    let db: Database
    let clock: AppClock
    let workout: WorkoutService
    let detail: ExerciseDetailService
    let planEditor: PlanEditor
    let muscleCoverage: PlanMuscleCoverageService
    let library: ExerciseRepository
    let logSets: LogSets
    let formChecks: FormChecks
    let logBody: LogBodyMetrics
    let calories: CalorieService
    let nutrition: NutritionSettings
    let measurements: MeasurementService
    let volume: MuscleVolumeService
    let settings: SettingsRepository
    let muscles: ExerciseMuscleService
    let foods: FoodLibrary
    let dietPlans: DietPlanService
    let dietDays: DietDayService
    let dietRules: DietSettings
    let breaks: BreakModeService
    let savedDiets: SavedDietService
    let savedWorkouts: SavedWorkoutService
    let routines: RoutineService
    let calisthenics: CalisthenicsProgressionService
    let insights: InsightService
    let checkIn: CheckInService
    let refeeds: RefeedService
    let appDefaults: AppDefaultsStore
    let workoutSessions: WorkoutSessionService
    let treadmillVo2: AcsmTreadmillVo2Service
    let markerOverrides: LabMarkerOverrideService
    /// The vault's supplement library, bundled from output/supplement-library.json when present.
    let supplementLibrary: SupplementLibrary?
    let supplementStops: SupplementStops
    /// The bloodwork and genetics catalogue, bundled from output/labs-catalogue.json when present; Labs is hidden without it.
    let labCatalogue: LabCatalogue?
    let labSettings: LabSettings

    init(db: Database, clock: AppClock) {
        self.db = db
        self.clock = clock
        workout = WorkoutService(db, clock: clock)
        detail = ExerciseDetailService(db, clock: clock)
        planEditor = PlanEditor(db)
        muscleCoverage = PlanMuscleCoverageService(db)
        library = ExerciseRepository(db)
        logSets = LogSets(db, clock: clock)
        formChecks = FormChecks(db)
        logBody = LogBodyMetrics(db)
        calories = CalorieService(db)
        nutrition = NutritionSettings(db)
        measurements = MeasurementService(db, clock: clock)
        volume = MuscleVolumeService(db)
        settings = SettingsRepository(db)
        muscles = ExerciseMuscleService(db)
        foods = FoodLibrary(db)
        dietPlans = DietPlanService(db)
        dietDays = DietDayService(db)
        dietRules = DietSettings(db)
        breaks = BreakModeService(db)
        savedDiets = SavedDietService(db)
        savedWorkouts = SavedWorkoutService(db)
        routines = RoutineService(db)
        calisthenics = CalisthenicsProgressionService(db)
        let library = Bundle.main.url(forResource: "supplement-library", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }.flatMap { try? SupplementLibrary(data: $0) }
        supplementLibrary = library
        supplementStops = SupplementStops(db)
        let labs = Bundle.main.url(forResource: "labs-catalogue", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }.flatMap { try? LabCatalogue(data: $0) }
        let supplementRules: [SetupRule] = [SupplementOnRampRule()] + (library.map { [SupplementCheckRule(library: $0, labs: labs)] } ?? [])
        labCatalogue = labs
        labSettings = LabSettings(db)
        insights = InsightService(db, daily: NutritionRules.daily + CheckInRules.daily + TrainingRules.daily,
                                  setup: NutritionRules.setup + TrainingRules.setup + RefeedRules.setup + supplementRules,
                                  labs: labs.map { [LabInsightsRule(catalogue: $0)] } ?? [])
        checkIn = CheckInService(db)
        refeeds = RefeedService(db)
        appDefaults = AppDefaultsStore(db)
        workoutSessions = WorkoutSessionService(fitnessDb: db)
        treadmillVo2 = AcsmTreadmillVo2Service(db)
        markerOverrides = LabMarkerOverrideService(db)
    }

    var labDraws: LabDrawService? { labCatalogue.map { LabDrawService(db, catalogue: $0) } }
    var genetics: GeneticsService? { labCatalogue.map { GeneticsService(db, catalogue: $0) } }
}
