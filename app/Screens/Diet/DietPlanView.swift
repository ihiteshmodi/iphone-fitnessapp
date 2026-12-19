import FitnessCore
import SwiftUI

@MainActor
final class DietPlanViewModel: ObservableObject {
    @Published var editFrom: ISODate
    @Published private(set) var plan: DietPlan?
    @Published private(set) var planned: DietDay?
    @Published private(set) var foods: [Int: Food] = [:]
    private var bookCache: FoodBook?
    @Published private(set) var rules = DietRules(proteinMinimumGrams: 180, fatMinPercent: 20, fatMaxPercent: 35, fatFloorGramsPerKg: 0.8)
    @Published private(set) var training: Set<Int> = []
    @Published var errorMessage: String?

    private let services: Services

    init(services: Services) {
        self.services = services
        editFrom = services.clock.today()
    }

    var today: ISODate { services.clock.today() }

    func load() {
        do {
            plan = try services.dietPlans.plan(inForceOn: editFrom)
            planned = try services.dietDays.day(editFrom)
            let b = try services.foods.book()
            bookCache = b
            foods = b.foods
            rules = try services.dietRules.load()
            training = try services.dietPlans.trainingWeekdays()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func setEditFrom(_ date: ISODate) {
        editFrom = date
        load()
    }

    func food(_ id: Int) -> Food? { foods[id] }

    func itemCalories(_ item: PlanItem) -> Double {
        (try? bookCache?.nutrition(of: item.foodID, quantity: item.quantity).calories) ?? 0
    }

    func sortedItems(for meal: PlanMeal) -> [PlanItem] {
        meal.items.enumerated()
            .sorted { a, b in
                let calA = itemCalories(a.element)
                let calB = itemCalories(b.element)
                if abs(calA - calB) > 1e-6 { return calA > calB }
                return a.offset < b.offset
            }
            .map(\.element)
    }

    var mealNames: [String] { plan?.meals.map(\.name) ?? [] }

    // MARK: Text

    var changesText: String {
        if let plan, plan.effectiveFrom == editFrom { return "These changes are part of the plan that starts on \(Format.longDate(editFrom))." }
        return "A change you make now starts on \(Format.longDate(editFrom)). Earlier days keep the plan they had."
    }

    var totalsRows: [(value: String, label: String)] {
        guard let planned else { return [] }
        let t = planned.planned
        return [(Format.grouped(t.calories), "kcal"),
                ("\(Format.number(t.protein, maxDecimals: 0)) g", "protein (min \(Format.number(rules.proteinMinimumGrams, maxDecimals: 0)))"),
                ("\(Format.number(t.fat, maxDecimals: 0)) g", "fat (\(Format.number(planned.planTargets.fatMinimumGrams, maxDecimals: 0))–\(Format.number(planned.planTargets.fatMaximumGrams, maxDecimals: 0)))")]
    }

    func cycleText(_ item: PlanItem) -> String? { item.cycle == .daily ? nil : CyclePresentation.summary(item.cycle) }

    // MARK: Edits

    func add(foodID: Int, quantity: Double, meal: String, cycle: CycleRule, mealIndex: Int? = nil) -> Bool {
        run { try self.services.dietPlans.addItem(foodID: foodID, quantity: quantity, meal: meal, cycle: cycle, mealIndex: mealIndex, from: self.editFrom) }
    }

    /// Moves a meal one place up (-1) or down (+1), from the edit date.
    func moveMeal(_ name: String, by offset: Int) {
        guard let index = mealNames.firstIndex(of: name) else { return }
        _ = run { try self.services.dietPlans.moveMeal(name, to: index + offset, from: self.editFrom) }
    }

    func renameMeal(_ name: String, to newName: String) {
        _ = run { try self.services.dietPlans.renameMeal(name, to: newName, from: self.editFrom) }
    }

    func change(_ item: PlanItem, quantity: Double, cycle: CycleRule, meal: String) -> Bool {
        run {
            try self.services.dietPlans.changeItem(meal: item.meal, foodID: item.foodID, from: self.editFrom, quantity: quantity, cycle: cycle,
                                                   moveTo: meal == item.meal ? nil : meal)
        }
    }

    func remove(_ item: PlanItem) -> Bool {
        run { try self.services.dietPlans.removeItem(meal: item.meal, foodID: item.foodID, from: self.editFrom) }
    }

    func saveRules(protein: String, fatMin: String, fatMax: String, floor: String) -> Bool {
        run {
            guard let p = Format.decimal(protein) else { throw ValidationError("Enter the protein minimum as a number") }
            guard let low = Format.decimal(fatMin), let high = Format.decimal(fatMax) else { throw ValidationError("Enter the fat shares as numbers") }
            guard let f = Format.decimal(floor) else { throw ValidationError("Enter the fat floor as a number") }
            try self.services.dietRules.setProteinMinimum(p)
            try self.services.dietRules.setFatRange(minPercent: low, maxPercent: high)
            try self.services.dietRules.setFatFloor(gramsPerKg: f)
        }
    }

    private func run(_ action: () throws -> Void) -> Bool {
        do {
            try action()
            load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

/// The Plan section: the daily plan by meal. Changes start on a date (today by default) and never rewrite earlier days.
struct DietPlanView: View {
    @ObservedObject var model: DietPlanViewModel
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @State private var editing: PlanItem?
    @State private var addingToMeal: MealTarget?
    @State private var renamingMeal: String?
    @State private var editingRules = false
    @State private var selectedPlannedMeal: DietMeal?
    @State private var exportedPlanURL: URL?
    @State private var exportError: String?

    private struct MealTarget: Identifiable {
        let name: String
        var id: String { name }
    }

    var body: some View {
        VStack(spacing: 12) {
            NavigationLink {
                SavedDietsView(services: services, day: model.editFrom, onChange: { session.didChange() })
            } label: {
                HStack {
                    Text("Saved diets").font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                    Spacer()
                    Text("Save, switch back").font(.system(size: 12)).foregroundColor(Theme.muted)
                    Image(systemName: "chevron.right").foregroundColor(Theme.muted)
                }
                .card()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("plan-saved-diets")
            startCard
            totalsCard
            if let planned = model.planned {
                NavigationLink {
                    DailyTargetsView(day: planned, plannedMode: true)
                } label: {
                    HStack {
                        Text("Planned daily targets").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                        Spacer()
                        let rows = DailyTargetReport.dailyRows(planned.plannedProfile)
                        Text("\(rows.filter(\.isMet).count) of \(rows.count) met").font(.system(size: 12)).foregroundColor(Theme.green)
                        Image(systemName: "chevron.right").foregroundColor(Theme.muted)
                    }
                    .card()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("plan-daily-targets-link")
            }
            if let plan = model.plan {
                ForEach(plan.meals, id: \.name) { meal in mealCard(meal) }
            } else {
                Text("There is no plan yet. Add a food to start one.").font(.system(size: 13)).foregroundColor(Theme.muted).card()
            }
            if model.plan != nil {
                Button("Export Plan (.json)") {
                    do {
                        exportedPlanURL = try PlanJsonExport.fileURL(.active(on: services.clock.today()), name: "active", services: services)
                    } catch {
                        exportError = (error as? ValidationError)?.message ?? error.localizedDescription
                    }
                }
                .buttonStyle(PrimaryButtonStyle(ghost: true)).font(.system(size: 14))
                .accessibilityIdentifier("plan-export-json")
            }
            Button("+ Add to a new meal") { addingToMeal = MealTarget(name: "") }
                .buttonStyle(PrimaryButtonStyle(ghost: true)).font(.system(size: 14))
                .accessibilityIdentifier("plan-new-meal")
            rulesCard
        }
        .task(id: session.revision) { model.load() }
        .sheet(item: $editing) { item in
            DietPlanItemSheet(services: services, model: model, item: item, meal: item.meal) { session.didChange() }
        }
        .sheet(item: $addingToMeal) { target in
            DietPlanItemSheet(services: services, model: model, item: nil, meal: target.name) { session.didChange() }
        }
        .mealRenameAlert(meal: $renamingMeal) { old, new in
            model.renameMeal(old, to: new)
            session.didChange()
        }
        .sheet(isPresented: $editingRules) { DietRulesSheet(model: model) { session.didChange() } }
        .sheet(isPresented: Binding(get: { exportedPlanURL != nil }, set: { if !$0 { exportedPlanURL = nil } })) {
            if let exportedPlanURL { ShareSheet(items: [exportedPlanURL]) }
        }
        .errorAlert($exportError)
        .sheet(isPresented: Binding(get: { selectedPlannedMeal != nil }, set: { if !$0 { selectedPlannedMeal = nil } })) {
            if let meal = selectedPlannedMeal {
                MealProfileSheet(meal: meal, services: services, forcePlanned: true)
            }
        }
    }

    private var startCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionLabel("Changes start on")
                    Text(Format.longDate(model.editFrom)).font(.system(size: 17, weight: .bold)).foregroundColor(Theme.text)
                        .accessibilityIdentifier("plan-edit-from")
                }
                Spacer()
                DatePicker("Changes start on", selection: Binding(get: { BodyDates.date(from: model.editFrom) },
                                                                set: { model.setEditFrom(BodyDates.day(from: $0)) }),
                           displayedComponents: .date)
                    .labelsHidden()
                    .accessibilityIdentifier("plan-edit-from-picker")
            }
            Text(model.changesText).font(.system(size: 12)).foregroundColor(Theme.muted)
        }
        .card()
    }

    private var totalsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel("Plan totals")
            HStack(alignment: .top) {
                ForEach(model.totalsRows, id: \.label) { row in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.value).font(.system(size: 20, weight: .heavy)).foregroundColor(Theme.text)
                        Text(row.label).font(.system(size: 10.5)).foregroundColor(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .card()
    }

    private func mealCard(_ meal: PlanMeal) -> some View {
        let dayMeal = model.planned?.meals.first { $0.name == meal.name }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionLabel(meal.name)
                    if let dayMeal {
                        let n = dayMeal.plannedNutrition
                        let glText = dayMeal.plannedGlycemicLoad > 0 ? " · GL \(Format.number(dayMeal.plannedGlycemicLoad, maxDecimals: 1))" : ""
                        Text("\(Format.grouped(n.calories)) kcal · P \(Format.number(n.protein, maxDecimals: 0)) g · F \(Format.number(n.fat, maxDecimals: 0)) g\(glText)")
                            .font(.system(size: 11, weight: .medium)).foregroundColor(Theme.muted)
                    }
                }
                Spacer()
                if let dayMeal {
                    Button("GL & aminos") { selectedPlannedMeal = dayMeal }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.green)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Theme.card2)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("plan-meal-profile-\(meal.name)")
                }
                Button { renamingMeal = meal.name } label: { Image(systemName: "pencil") }
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityLabel("Rename \(meal.name)")
                    .accessibilityIdentifier("plan-rename-\(meal.name)")
                if model.mealNames.first != meal.name {
                    Button { model.moveMeal(meal.name, by: -1); session.didChange() } label: { Image(systemName: "arrow.up") }
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityLabel("Move \(meal.name) up")
                        .accessibilityIdentifier("plan-move-up-\(meal.name)")
                }
                if model.mealNames.last != meal.name {
                    Button { model.moveMeal(meal.name, by: 1); session.didChange() } label: { Image(systemName: "arrow.down") }
                        .font(.system(size: 12, weight: .semibold))
                        .accessibilityLabel("Move \(meal.name) down")
                        .accessibilityIdentifier("plan-move-down-\(meal.name)")
                }
                Button("+ Add") { addingToMeal = MealTarget(name: meal.name) }
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityIdentifier("plan-add-\(meal.name)")
            }
            VStack(spacing: 0) {
                ForEach(model.sortedItems(for: meal)) { item in
                    let kcal = model.itemCalories(item)
                    Button { editing = item } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.food(item.foodID)?.name ?? "").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                                HStack(spacing: 6) {
                                    Text("\(Format.number(kcal, maxDecimals: 0)) kcal")
                                        .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                                    if let cycle = model.cycleText(item) { Pill(text: "⟳ \(cycle)", tone: .green) }
                                    PreviouslyStoppedBadge(foodID: item.foodID)
                                }
                            }
                            Spacer()
                            Text(Format.amount(item.quantity, unit: model.food(item.foodID)?.unit ?? "")).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                            Text("Edit").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.green)
                        }
                        .padding(.vertical, 9).padding(.horizontal, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("plan-item-\(meal.name)-\(model.food(item.foodID)?.name ?? "")")
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 10) }
                }
            }
            .card(padding: 4)
        }
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("Targets")
                Spacer()
                Button("Edit") { editingRules = true }.font(.system(size: 12, weight: .semibold)).accessibilityIdentifier("plan-edit-rules")
            }
            Text("Protein at least \(Format.number(model.rules.proteinMinimumGrams, maxDecimals: 0)) g · fat \(Format.number(model.rules.fatMinPercent))–\(Format.number(model.rules.fatMaxPercent))% of calories, and never under \(Format.number(model.rules.fatFloorGramsPerKg)) g per kg of body weight.")
                .font(.system(size: 13)).foregroundColor(Theme.muted)
        }
        .card()
    }
}

/// The three numbers every day is measured against.
struct DietRulesSheet: View {
    @ObservedObject var model: DietPlanViewModel
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var protein = ""
    @State private var fatMin = ""
    @State private var fatMax = ""
    @State private var floor = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BodyField(label: "Protein minimum", text: $protein, unit: "g", identifier: "rules-protein-field")
                    HStack(spacing: 10) {
                        BodyField(label: "Fat at least", text: $fatMin, unit: "% kcal", identifier: "rules-fat-field")
                        BodyField(label: "Fat at most", text: $fatMax, unit: "% kcal", identifier: "rules-fat-max-field")
                    }
                    BodyField(label: "Fat never under", text: $floor, unit: "g per kg", identifier: "rules-floor-field")
                    Text("The vault's rule: fat 20–35% of calories, never under about 0.8 g per kg of body weight (too little fat for long can lower hormones and fat-soluble vitamins need it). The floor uses your 7-day average weight.")
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                    Button("Save") {
                        if model.saveRules(protein: protein, fatMin: fatMin, fatMax: fatMax, floor: floor) {
                            onSaved()
                            dismiss()
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("rules-save-button")
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Targets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .errorAlert($model.errorMessage)
        }
        .onAppear {
            protein = Format.number(model.rules.proteinMinimumGrams)
            fatMin = Format.number(model.rules.fatMinPercent)
            fatMax = Format.number(model.rules.fatMaxPercent)
            floor = Format.number(model.rules.fatFloorGramsPerKg)
        }
    }
}
