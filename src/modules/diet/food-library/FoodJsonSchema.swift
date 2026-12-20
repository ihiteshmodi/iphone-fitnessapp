import Foundation

/// The fields of one food in the Foods JSON, written once: the importer's required-field check and the blank food template
/// both read this list, and the nutrient sections come from `Nutrient`, so neither can drift from what the app really reads.
enum FoodJsonSchema {
    struct Field {
        let key: String
        let required: Bool
        /// What the importer does when the field is left out, in plain words.
        let help: String
        let blank: Any
        /// What the importer expects the value to be, checked before anything is added. Calculated fields are ignored, so they have no type.
        var type: ValueType = .text
    }

    enum ValueType { case text, number, list, ignored }

    static let sectionKeys = ["amino_acids", "fatty_acids_and_other", "vitamins", "minerals", "compounds"]

    static let fields: [Field] = [
        Field(key: "name", required: true, help: "Required. The food's name; it must not be empty. A name already in the library updates that food.", blank: ""),
        Field(key: "unit", required: true, help: "Required. What amounts are counted in, e.g. g, ml, piece, capsule.", blank: "g"),
        Field(key: "kind", required: false, help: "food, topping, supplement, herb, liquid, packaged or recipe. Left out: food.", blank: "food"),
        Field(key: "base_qty", required: false, help: "The amount in `unit` that every number below is for. Left out: 100.", blank: 100, type: .number),
        Field(key: "estimate_grams", required: false, help: "Quick add: grams of real food one unit stands for. Left out: not a quick-add food.", blank: NSNull(), type: .number),
        Field(key: "label_calories", required: false, help: "Calories printed on the label per base_qty. Left out: worked out from protein, carbs and fat.", blank: NSNull(), type: .number),
        Field(key: "protein", required: false, help: "Grams per base_qty. Left out: 0.", blank: 0, type: .number),
        Field(key: "carbs", required: false, help: "Grams per base_qty. Left out: 0.", blank: 0, type: .number),
        Field(key: "fat", required: false, help: "Grams per base_qty. Left out: 0.", blank: 0, type: .number),
        Field(key: "fiber", required: false, help: "Grams per base_qty. Left out: 0.", blank: 0, type: .number),
        Field(key: "sat_fat", required: false, help: "Saturated fat, grams per base_qty. Left out: 0.", blank: 0, type: .number),
        Field(key: "sodium", required: false, help: "Milligrams per base_qty. Left out: 0.", blank: 0, type: .number),
        Field(key: "glycemic_index", required: false, help: "0 to 115. Left out: unknown (a recipe works it out from its ingredients).", blank: NSNull(), type: .number),
        Field(key: "price", required: false, help: "What one pack costs, in rupees. Left out: no price, so no cost.", blank: NSNull(), type: .number),
        Field(key: "pack_size", required: false, help: "How much one pack holds, in `unit`. Left out: no cost.", blank: NSNull(), type: .number),
        Field(key: "pieces_per_pack", required: false, help: "Pieces in one pack, for foods sold by weight. Left out: unknown.", blank: NSNull(), type: .number),
        Field(key: "piece_weight", required: false, help: "Weight of one piece, in `unit`. Left out: unknown.", blank: NSNull(), type: .number),
        Field(key: "recipe_makes", required: false, help: "Recipes only: how many base_qty the recipe makes. Left out: 1 for a recipe.", blank: NSNull(), type: .number),
        Field(key: "omega3_form", required: false, help: "rTG, TG, EE, algae or unknown. Left out: not stated.", blank: NSNull()),
        Field(key: "notes", required: false, help: "Free text. Left out: none.", blank: NSNull()),
        Field(key: "recipe_ingredients", required: false,
              help: "Recipes only: a list of {\"food_name\": \"...\", \"quantity\": 0}; each food must already exist or be in the same file, and quantity must be above 0.",
              blank: [Any](), type: .list),
        Field(key: "calories_per_base_qty", required: false, help: "Calculated by the app; ignored on import.", blank: NSNull(), type: .ignored),
        Field(key: "glycemic_load_per_base_qty", required: false, help: "Calculated by the app; ignored on import.", blank: NSNull(), type: .ignored),
        Field(key: "cost_per_base_qty", required: false, help: "Calculated from price and pack_size; ignored on import.", blank: NSNull(), type: .ignored),
    ]

    static var requiredKeys: [String] { fields.filter(\.required).map(\.key) }

    /// Every nutrient the app tracks, in its section, with `value` for each (or nothing known when `value` returns nil).
    static func sections(_ value: (Nutrient) -> Double?) -> [String: [String: Any]] {
        func section(_ groups: [NutrientGroup]) -> [String: Any] {
            var out: [String: Any] = [:]
            for n in Nutrient.allCases where groups.contains(n.group) { out[n.rawValue] = value(n) ?? NSNull() }
            return out
        }
        return [
            "amino_acids": section([.aminoAcids]),
            "fatty_acids_and_other": section([.fatTypes, .omega, .alcoholCaffeine]),
            "vitamins": section([.vitamins]),
            "minerals": section([.minerals]),
            "compounds": section([.compounds]),
        ]
    }

    /// The nutrient sections' help: the unit every nutrient is counted in.
    static var sectionHelp: [String: String] {
        let units = sections { _ in nil }.mapValues { section in
            section.keys.sorted().compactMap { key in Nutrient(rawValue: key).map { "\(key) (\($0.unit))" } }.joined(separator: ", ")
        }
        return units.mapValues { "Per base_qty, one entry per nutrient, null or left out = unknown, never 0: " + $0 }
    }

    /// One blank food: required fields empty or at their usual value, every other field at what the importer assumes when it is left out.
    static func blankFood() -> [String: Any] {
        var food: [String: Any] = [:]
        for field in fields { food[field.key] = field.blank }
        for (key, section) in sections({ _ in nil }) { food[key] = section }
        return food
    }
}
