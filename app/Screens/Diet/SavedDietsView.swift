import FitnessCore
import SwiftUI

@MainActor
final class SavedDietsModel: ObservableObject {
    @Published private(set) var diets: [SavedDiet] = []
    @Published var errorMessage: String?

    let day: ISODate
    private let services: Services
    private let onChange: () -> Void

    init(services: Services, day: ISODate, onChange: @escaping () -> Void) {
        self.services = services
        self.day = day
        self.onChange = onChange
    }

    var today: ISODate { services.clock.today() }

    func load() {
        do { diets = try services.savedDiets.all(inForceOn: day) } catch { errorMessage = error.localizedDescription }
    }

    func saveCurrent(as name: String) { perform { try self.services.savedDiets.saveCurrent(as: name, on: self.day) } }
    func use(_ diet: SavedDiet, from start: ISODate) { perform { try self.services.savedDiets.use(diet.id, from: start) } }
    func rename(_ diet: SavedDiet, to name: String) { perform { try self.services.savedDiets.rename(diet.id, to: name) } }
    func delete(_ diet: SavedDiet) { perform { try self.services.savedDiets.delete(diet.id) } }

    func addItem(to dietId: Int, meal: String, foodID: Int, quantity: Double) {
        perform { _ = try self.services.savedDiets.addItem(toDiet: dietId, meal: meal, foodID: foodID, quantity: quantity) }
    }

    func updateItem(in dietId: Int, itemID: Int, meal: String, quantity: Double) {
        perform { try self.services.savedDiets.updateItem(inDiet: dietId, itemID: itemID, meal: meal, quantity: quantity) }
    }

    /// Returns the refusal message, so the open detail sheet can show it itself.
    func renameMeal(in dietId: Int, from old: String, to new: String) -> String? {
        do {
            try services.savedDiets.renameMeal(old, to: new, inDiet: dietId)
            load()
            onChange()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func removeItem(in dietId: Int, itemID: Int) {
        perform { try self.services.savedDiets.removeItem(inDiet: dietId, itemID: itemID) }
    }

    func allFoods() -> [Food] {
        (try? services.foods.foods(matching: "")) ?? []
    }

    func detail(of dietId: Int) -> SavedDietDetail? {
        do {
            return try services.savedDiets.detail(of: dietId, inForceOn: day)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func summary(_ diet: SavedDiet) -> String {
        let effective = DigestionCost(diet.nutrition).effective(of: diet.nutrition.calories)
        return "\(diet.mealCount) meals · \(diet.itemCount) foods · \(Format.grouped(diet.nutrition.calories)) kcal (effective \(Format.grouped(effective))) · P \(Format.number(diet.nutrition.protein, maxDecimals: 0)) g"
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            load()
            onChange()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Diets kept under a name: save the one in force, switch to any of them from a date.
struct SavedDietsView: View {
    @StateObject private var model: SavedDietsModel
    @State private var naming: NameRequest?
    @State private var choosingStart: SavedDiet?
    @State private var previewing: SavedDietDetail?
    @State private var startDate = Date()
    @State private var nameText = ""
    @State private var exportedURL: URL?
    @State private var exportError: String?
    @EnvironmentObject private var services: Services

    private enum NameRequest: Identifiable {
        case saveCurrent
        case rename(SavedDiet)
        var id: String {
            switch self {
            case .saveCurrent: return "save"
            case .rename(let diet): return "rename-\(diet.id)"
            }
        }
    }

    init(services: Services, day: ISODate, onChange: @escaping () -> Void) {
        _model = StateObject(wrappedValue: SavedDietsModel(services: services, day: day, onChange: onChange))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Keep each diet you follow under a name, then switch back to it from any date. Earlier days keep the diet they had.")
                    .font(.system(size: 13)).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                Button("Save the diet in force on \(Format.shortDate(model.day))") {
                    nameText = ""
                    naming = .saveCurrent
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("save-current-diet")
                if model.diets.isEmpty {
                    Text("No saved diets yet.").font(.system(size: 13)).foregroundColor(Theme.muted).card()
                }
                ForEach(model.diets) { diet in row(diet) }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Saved diets")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: Binding(get: { exportedURL != nil }, set: { if !$0 { exportedURL = nil } })) {
            if let exportedURL { ShareSheet(items: [exportedURL]) }
        }
        .errorAlert($exportError)
        .onAppear { model.load() }
        .errorAlert($model.errorMessage)
        .alert(naming.map(title) ?? "", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $nameText).accessibilityIdentifier("saved-diet-name-field")
            Button("Save") { submitName() }
            Button("Cancel", role: .cancel) { naming = nil }
        }
        .sheet(item: $choosingStart) { diet in startSheet(diet) }
        .sheet(item: $previewing) { detail in
            SavedDietDetailSheet(
                initialDetail: detail,
                model: model
            ) {
                let latestDiet = model.diets.first(where: { $0.id == detail.diet.id }) ?? detail.diet
                previewing = nil
                startDate = BodyDates.date(from: model.today)
                choosingStart = latestDiet
            }
        }
    }

    private func title(_ request: NameRequest) -> String {
        switch request {
        case .saveCurrent: return "Name this diet"
        case .rename: return "Rename diet"
        }
    }

    private func submitName() {
        switch naming {
        case .saveCurrent: model.saveCurrent(as: nameText)
        case .rename(let diet): model.rename(diet, to: nameText)
        case nil: break
        }
        naming = nil
    }

    private func row(_ diet: SavedDiet) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { previewing = model.detail(of: diet.id) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(diet.name).font(.system(size: 16, weight: .bold)).foregroundColor(Theme.text)
                        Spacer()
                        if diet.isInForce { Pill(text: "In force", tone: .green) }
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
                    }
                    Text(model.summary(diet)).font(.system(size: 12)).foregroundColor(Theme.muted)
                    Text("Saved \(Format.shortDate(diet.savedOn)) · " + diet.meals.map(\.name).joined(separator: ", "))
                        .font(.system(size: 12)).foregroundColor(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("preview-diet-\(diet.name)")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button("Preview / Edit") { previewing = model.detail(of: diet.id) }
                        .accessibilityIdentifier("edit-diet-\(diet.name)")
                    Button("Use from…") {
                        startDate = BodyDates.date(from: model.today)
                        choosingStart = diet
                    }
                    .accessibilityIdentifier("use-diet-\(diet.name)")
                    Button("Export (.json)") {
                        do {
                            exportedURL = try PlanJsonExport.fileURL(.saved(id: diet.id), name: diet.name, services: services)
                        } catch {
                            exportError = (error as? ValidationError)?.message ?? error.localizedDescription
                        }
                    }
                    .accessibilityIdentifier("export-diet-\(diet.name)")
                    Button("Rename") {
                        nameText = diet.name
                        naming = .rename(diet)
                    }
                    Button("Delete", role: .destructive) { model.delete(diet) }
                        .accessibilityIdentifier("delete-diet-\(diet.name)")
                }
                .buttonStyle(PrimaryButtonStyle(ghost: true))
                .font(.system(size: 13))
            }
        }
        .card(highlighted: diet.isInForce)
    }

    private func startSheet(_ diet: SavedDiet) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("From this day the plan becomes \(diet.name). Days before keep the diet they had.")
                    .font(.system(size: 13)).foregroundColor(Theme.muted)
                DatePicker("Starts on", selection: $startDate, displayedComponents: .date).tint(Theme.green)
                Button("Use \(diet.name)") {
                    model.use(diet, from: BodyDates.day(from: startDate))
                    choosingStart = nil
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("confirm-use-diet")
                Spacer()
            }
            .padding(16)
            .screenBackground()
            .navigationTitle("Use saved diet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosingStart = nil } } }
        }
        .presentationDetents([.medium])
    }
}

private struct SavedDietDetailSheet: View {
    let initialDetail: SavedDietDetail
    @ObservedObject var model: SavedDietsModel
    let onUse: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var currentDetail: SavedDietDetail?
    @State private var editingItem: (meal: String, item: SavedDietItemDetail)?
    @State private var addingToMeal: String?
    @State private var renamingMeal: String?
    @State private var renameError: String?

    private var detail: SavedDietDetail { currentDetail ?? initialDetail }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(Format.grouped(detail.diet.nutrition.calories)) kcal")
                                .font(.system(size: 20, weight: .bold)).foregroundColor(Theme.text)
                            Text("(effective \(Format.grouped(detail.effectiveCalories)))")
                                .font(.system(size: 13)).foregroundColor(Theme.muted)
                            Spacer()
                            if detail.diet.isInForce { Pill(text: "In force", tone: .green) }
                        }
                        Text("P \(Format.number(detail.diet.nutrition.protein, maxDecimals: 0)) g · C \(Format.number(detail.diet.nutrition.carbs, maxDecimals: 0)) g · F \(Format.number(detail.diet.nutrition.fat, maxDecimals: 0)) g · Fiber \(Format.number(detail.diet.nutrition.fiber, maxDecimals: 1)) g")
                            .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.greenSoft)
                        Text("Tap any item below to edit its amount, move meals, or remove it. Changes stay in this saved diet until you tap 'Use from…'.")
                            .font(.system(size: 11.5)).foregroundColor(Theme.muted)
                    }
                    .card()

                    ForEach(detail.meals) { meal in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(meal.name).font(.system(size: 16, weight: .bold)).foregroundColor(Theme.text)
                                Button { renamingMeal = meal.name } label: { Image(systemName: "pencil").font(.system(size: 12, weight: .semibold)) }
                                    .foregroundColor(Theme.green)
                                    .accessibilityLabel("Rename \(meal.name)")
                                    .accessibilityIdentifier("saved-diet-rename-\(meal.name)")
                                Spacer()
                                Text("\(Format.grouped(meal.nutrition.calories)) kcal · P \(Format.number(meal.nutrition.protein, maxDecimals: 0)) g")
                                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
                                Button("+ Add") { addingToMeal = meal.name }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Theme.green)
                                    .accessibilityIdentifier("saved-diet-add-\(meal.name)")
                            }
                            Divider().overlay(Theme.line)
                            ForEach(meal.items) { item in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Button {
                                        editingItem = (meal.name, item)
                                    } label: {
                                        HStack(alignment: .firstTextBaseline) {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.name).font(.system(size: 14, weight: .medium)).foregroundColor(Theme.text)
                                                if let cycle = item.cycleSummary {
                                                    Text(cycle).font(.system(size: 11)).foregroundColor(Theme.amber)
                                                }
                                            }
                                            Spacer()
                                            VStack(alignment: .trailing, spacing: 2) {
                                                Text(Format.amount(item.quantity, unit: item.unit))
                                                    .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.green)
                                                Text("\(Format.number(item.nutrition.calories, maxDecimals: 0)) kcal · P \(Format.number(item.nutrition.protein, maxDecimals: 1)) g")
                                                    .font(.system(size: 11)).foregroundColor(Theme.muted)
                                            }
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("saved-diet-item-\(item.name)")

                                    Button(role: .destructive) {
                                        model.removeItem(in: detail.diet.id, itemID: item.id)
                                        refreshDetail()
                                    } label: {
                                        Image(systemName: "trash").font(.system(size: 12)).foregroundColor(Theme.red)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityIdentifier("saved-diet-delete-\(item.name)")
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .card()
                    }

                    Button("+ Add item to a meal") { addingToMeal = detail.meals.first?.name ?? "Meal 1" }
                        .buttonStyle(PrimaryButtonStyle(ghost: true))
                        .accessibilityIdentifier("saved-diet-add-any")

                    Button("Use from…", action: onUse)
                        .buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("preview-use-diet")
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle(detail.diet.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("saved-diet-preview-done")
                }
            }
            .mealRenameAlert(meal: $renamingMeal) { old, new in
                renameError = model.renameMeal(in: detail.diet.id, from: old, to: new)
                refreshDetail()
            }
            .errorAlert($renameError)
            .sheet(isPresented: Binding(get: { editingItem != nil }, set: { if !$0 { editingItem = nil } })) {
                if let target = editingItem {
                    SavedDietItemEditorSheet(
                        dietId: detail.diet.id,
                        initialMeal: target.meal,
                        existingItem: target.item,
                        mealSuggestions: detail.meals.map(\.name),
                        model: model
                    ) {
                        editingItem = nil
                        refreshDetail()
                    }
                }
            }
            .sheet(isPresented: Binding(get: { addingToMeal != nil }, set: { if !$0 { addingToMeal = nil } })) {
                if let meal = addingToMeal {
                    SavedDietItemEditorSheet(
                        dietId: detail.diet.id,
                        initialMeal: meal,
                        existingItem: nil,
                        mealSuggestions: detail.meals.map(\.name),
                        model: model
                    ) {
                        addingToMeal = nil
                        refreshDetail()
                    }
                }
            }
        }
    }

    private func refreshDetail() {
        if let updated = model.detail(of: initialDetail.diet.id) {
            currentDetail = updated
        } else {
            dismiss()
        }
    }
}

private struct SavedDietItemEditorSheet: View {
    let dietId: Int
    let initialMeal: String
    let existingItem: SavedDietItemDetail?
    let mealSuggestions: [String]
    @ObservedObject var model: SavedDietsModel
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var mealText = ""
    @State private var quantityText = ""
    @State private var searchQuery = ""
    @State private var selectedFood: Food?

    var body: some View {
        let allFoods = model.allFoods()
        let filteredFoods = searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
            ? Array(allFoods.prefix(40))
            : allFoods.filter { $0.name.localizedCaseInsensitiveContains(searchQuery) }

        NavigationStack {
            Form {
                Section("Meal") {
                    TextField("Meal name (e.g. Breakfast)", text: $mealText)
                        .accessibilityIdentifier("saved-diet-item-meal")
                    if !mealSuggestions.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(mealSuggestions, id: \.self) { m in
                                    Button(m) { mealText = m }
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(mealText == m ? Theme.onGreen : Theme.text)
                                        .padding(.horizontal, 10).padding(.vertical, 5)
                                        .background(mealText == m ? Theme.green : Theme.card2)
                                        .clipShape(Capsule())
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                if let item = existingItem {
                    Section("Food") {
                        Text(item.name).font(.system(size: 14, weight: .semibold))
                    }
                } else {
                    Section("Pick Food") {
                        TextField("Search foods…", text: $searchQuery)
                            .textInputAutocapitalization(.never)
                            .accessibilityIdentifier("saved-diet-food-search")
                        ForEach(Array(filteredFoods.prefix(25))) { food in
                            foodPickerRow(food)
                        }
                    }
                }

                Section("Quantity (\(existingItem?.unit ?? selectedFood?.unit ?? "g"))") {
                    TextField("Amount", text: $quantityText)
                        .keyboardType(.decimalPad)
                        .accessibilityIdentifier("saved-diet-item-qty")
                }
            }
            .navigationTitle(existingItem == nil ? "Add Food" : "Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let qty = Format.decimal(quantityText), qty > 0 else { return }
                        if let item = existingItem {
                            model.updateItem(in: dietId, itemID: item.id, meal: mealText, quantity: qty)
                            onSaved()
                        } else if let food = selectedFood {
                            model.addItem(to: dietId, meal: mealText, foodID: food.id, quantity: qty)
                            onSaved()
                        }
                    }
                    .accessibilityIdentifier("saved-diet-item-save")
                }
            }
            .onAppear {
                mealText = initialMeal
                if let item = existingItem {
                    quantityText = Format.number(item.quantity, maxDecimals: 1)
                } else {
                    selectedFood = allFoods.first
                    if let first = allFoods.first {
                        quantityText = Format.number(first.draft.baseQuantity, maxDecimals: 1)
                    }
                }
            }
        }
    }

    private func foodPickerRow(_ food: Food) -> some View {
        Button {
            selectedFood = food
            if quantityText.isEmpty {
                quantityText = Format.number(food.draft.baseQuantity, maxDecimals: 1)
            }
        } label: {
            HStack {
                Text(food.name).foregroundColor(Theme.text)
                Spacer()
                if selectedFood?.id == food.id {
                    Image(systemName: "checkmark").foregroundColor(Theme.green)
                }
            }
        }
    }
}
