import FitnessCore
import SwiftUI
import UniformTypeIdentifiers

struct FoodRow: Identifiable {
    let food: Food
    let kcalText: String
    let costText: String
    var id: Int { food.id }
}

@MainActor
final class FoodsViewModel: ObservableObject {
    @Published var query = ""
    @Published var kind: FoodKind?
    @Published private(set) var rows: [FoodRow] = []
    @Published private(set) var totalCount = 0

    private let services: Services

    init(services: Services) { self.services = services }

    func load() {
        let book = try? services.foods.book()
        totalCount = book?.foods.count ?? 0
        let foods = (try? services.foods.foods(matching: query, kind: kind)) ?? []
        rows = foods.map { food in
            guard let book else { return FoodRow(food: food, kcalText: "", costText: "") }
            let quantity = Self.displayQuantity(food)
            let nutrition = try? book.nutrition(of: food.id, quantity: quantity)
            let cost = try? book.cost(of: food.id, quantity: quantity)
            return FoodRow(food: food, kcalText: nutrition.map { "\(Format.grouped($0.calories)) kcal" } ?? "",
                           costText: cost.map { $0.isComplete ? "\(Format.money($0)) per \(Format.number(quantity)) \(food.unit)" : "no price" } ?? "")
        }
    }

    /// The quantity a row is described for: a recipe in grams per 100 g, anything else per its base quantity.
    static func displayQuantity(_ food: Food) -> Double {
        if food.isRecipe { return food.unit == "g" || food.unit == "ml" ? 100 : 1 }
        return food.draft.baseQuantity
    }

    var countText: String { "\(totalCount) foods" }
}

/// The Foods section: search, filter by kind, tap a food to edit it or a recipe to see its ingredients.
struct DietFoodsView: View {
    @ObservedObject var model: FoodsViewModel
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @State private var editing: Food?
    @State private var creatingFood = false
    @State private var creatingRecipe = false
    @State private var importingFoodJson = false
    @State private var pendingFoodJsonData: Data?
    @State private var sharedFoodJsonURL: URL?
    @State private var jsonStatusBanner: String?
    @State private var errorMessage: String?

    private let filters: [FoodKind?] = [nil, .food, .topping, .supplement, .herb, .liquid, .packaged, .recipe]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                TextField("Search foods", text: $model.query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundColor(Theme.text)
                    .accessibilityIdentifier("foods-search-field")
                    .onChange(of: model.query) { _ in model.load() }
            }
            .padding(12)
            .background(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(filters, id: \.self) { kind in
                        Button(kind?.title ?? "All") { model.kind = kind; model.load() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(model.kind == kind ? Theme.onGreen : Theme.muted)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(model.kind == kind ? Theme.green : Theme.card)
                            .overlay(Capsule().stroke(Theme.line))
                            .clipShape(Capsule())
                            .accessibilityIdentifier("foods-filter-\(kind?.rawValue ?? "all")")
                    }
                }
            }

            HStack(spacing: 10) {
                Button("+ New food") { creatingFood = true }.accessibilityIdentifier("foods-new-food")
                Button("+ New recipe") { creatingRecipe = true }.accessibilityIdentifier("foods-new-recipe")
            }
            .buttonStyle(PrimaryButtonStyle(ghost: true))
            .font(.system(size: 14))

            HStack(spacing: 10) {
                Button("Export Foods & Diet (.json)") {
                    do {
                        let today = services.clock.today()
                        let data = try FoodDietJsonService(services.db).exportJSON(on: today)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("foods-and-diet-\(today.string).json")
                        try data.write(to: url, options: .atomic)
                        sharedFoodJsonURL = url
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .accessibilityIdentifier("foods-export-json-button")

                Button("Import Foods (.json)") {
                    importingFoodJson = true
                }
                .accessibilityIdentifier("foods-import-json-button")
            }
            .buttonStyle(PrimaryButtonStyle(ghost: true))
            .font(.system(size: 12.5))

            if let jsonStatusBanner {
                Text(jsonStatusBanner)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("foods-json-status-banner")
            }

            VStack(spacing: 0) {
                ForEach(model.rows) { row in
                    if row.food.isRecipe {
                        NavigationLink { DietRecipeView(services: services, recipeID: row.food.id) } label: { rowView(row) }
                            .buttonStyle(.plain)
                    } else {
                        Button { editing = row.food } label: { rowView(row) }.buttonStyle(.plain)
                    }
                }
                if model.rows.isEmpty {
                    Text("No foods match.").font(.system(size: 13)).foregroundColor(Theme.muted).padding(12)
                }
            }
            .card(padding: 4)
        }
        .sheet(item: $editing) { food in
            DietFoodFormSheet(services: services, food: food) { _ in model.load() }
        }
        .sheet(isPresented: $creatingFood) { DietFoodFormSheet(services: services, food: nil) { _ in model.load() } }
        .sheet(isPresented: $creatingRecipe) { DietRecipeFormSheet(services: services, recipe: nil) { _ in model.load() } }
        .sheet(isPresented: Binding(get: { sharedFoodJsonURL != nil }, set: { if !$0 { sharedFoodJsonURL = nil } })) {
            if let sharedFoodJsonURL { ShareSheet(items: [sharedFoodJsonURL]) }
        }
        .fileImporter(isPresented: $importingFoodJson, allowedContentTypes: [.json, .plainText, .data], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                pendingFoodJsonData = try Data(contentsOf: url)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        .confirmationDialog(
            "Import Foods & Diet JSON",
            isPresented: Binding(get: { pendingFoodJsonData != nil }, set: { if !$0 { pendingFoodJsonData = nil } }),
            titleVisibility: .visible
        ) {
            Button("Import Foods, Recipes & Saved Diets Only") {
                if let data = pendingFoodJsonData { runFoodJsonImport(data, applyPlan: false) }
                pendingFoodJsonData = nil
            }
            Button("Import Foods & Apply Active Diet Plan from Today") {
                if let data = pendingFoodJsonData { runFoodJsonImport(data, applyPlan: true) }
                pendingFoodJsonData = nil
            }
            Button("Cancel", role: .cancel) { pendingFoodJsonData = nil }
        }
        .errorAlert($errorMessage)
        .task(id: session.revision) { model.load() }
    }

    private func runFoodJsonImport(_ data: Data, applyPlan: Bool) {
        do {
            let today = services.clock.today()
            let res = try FoodDietJsonService(services.db).importJSON(data, applyActiveDietPlanFrom: applyPlan ? today : nil)
            jsonStatusBanner = "Imported JSON: +\(res.foodsCreated) new, \(res.foodsUpdated) updated foods\(res.activePlanApplied ? " · Plan updated" : "") ✓"
            model.load()
            session.didChange()
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }

    private func rowView(_ row: FoodRow) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(row.food.name).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text)
                    if row.food.isRecipe { Pill(text: "recipe", tone: .gold) }
                    if row.food.kind == .packaged { Pill(text: "packaged", tone: .green) }
                }
                Text(DietFoodText.summary(row.food)).font(.system(size: 12)).foregroundColor(Theme.muted)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text(row.kcalText).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                Text(row.costText).font(.system(size: 11)).foregroundColor(Theme.muted)
            }
        }
        .padding(.vertical, 10).padding(.horizontal, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("food-row-\(row.food.name)")
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, 10) }
    }
}
