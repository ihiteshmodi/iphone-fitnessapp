import Foundation

/// Checks the type of every field of the foods in an import file before anything is added, so a wrong value is reported with its
/// exact path (`foods[1].fat: expected a number, found text "lots"`) instead of being quietly read as 0.
/// Paths count foods from 0, like the file itself. Keys the importer does not read (`_help`, `schema_version`, ...) are never looked at.
/// A missing or empty required field keeps its own message ("Food 1 is missing the required field ...").
enum FoodJsonValidation {
    /// The first problem in `foods`, food by food, or nothing when every field is there and has the type the importer expects.
    static func check(foods value: Any?) throws {
        guard let value, !(value is NSNull) else { return }
        guard let foods = value as? [Any] else { throw mismatch("foods", expected: "a list", found: value) }
        for (index, food) in foods.enumerated() {
            let path = "foods[\(index)]"
            guard let dict = food as? [String: Any] else { throw mismatch(path, expected: "an object", found: food) }
            for key in FoodJsonSchema.requiredKeys {
                let present = dict[key].map { !($0 is NSNull) } ?? false
                let blank = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? false
                if !present || blank { throw ValidationError("Food \(index + 1) is missing the required field \"\(key)\"") }
            }
            try check(food: dict, path: path)
        }
    }

    private static func check(food: [String: Any], path: String) throws {
        for field in FoodJsonSchema.fields {
            guard let value = food[field.key], !(value is NSNull) else { continue }
            let fieldPath = "\(path).\(field.key)"
            switch field.type {
            case .text: try requireText(value, path: fieldPath)
            case .number: try requireNumber(value, path: fieldPath)
            case .list: try checkIngredients(value, path: fieldPath)
            case .ignored: break
            }
        }
        try checkNutrients(food["nutrients"], path: "\(path).nutrients")
        for key in FoodJsonSchema.sectionKeys { try checkNutrients(food[key], path: "\(path).\(key)") }
    }

    private static func checkIngredients(_ value: Any, path: String) throws {
        guard let lines = value as? [Any] else { throw mismatch(path, expected: "a list", found: value) }
        for (index, line) in lines.enumerated() {
            let linePath = "\(path)[\(index)]"
            guard let dict = line as? [String: Any] else { throw mismatch(linePath, expected: "an object", found: line) }
            if let name = dict["food_name"], !(name is NSNull) { try requireText(name, path: "\(linePath).food_name") }
            if let quantity = dict["quantity"], !(quantity is NSNull) { try requireNumber(quantity, path: "\(linePath).quantity") }
        }
    }

    /// Only nutrients the app knows are read, so only those are checked; other keys are ignored as before.
    private static func checkNutrients(_ value: Any?, path: String) throws {
        guard let value, !(value is NSNull) else { return }
        guard let dict = value as? [String: Any] else { throw mismatch(path, expected: "an object", found: value) }
        for key in dict.keys.sorted() where Nutrient(rawValue: key) != nil {
            guard let amount = dict[key], !(amount is NSNull) else { continue }
            try requireNumber(amount, path: "\(path).\(key)")
        }
    }

    private static func requireText(_ value: Any, path: String) throws {
        guard value is String else { throw mismatch(path, expected: "text", found: value) }
    }

    /// A number, or text that holds one ("12"); `140` and `31.0` are the same kind of number.
    private static func requireNumber(_ value: Any, path: String) throws {
        if let number = value as? NSNumber, !isBoolean(number) { return }
        if let text = value as? String, let parsed = Double(text.trimmingCharacters(in: .whitespaces)), parsed.isFinite { return }
        throw mismatch(path, expected: "a number", found: value)
    }

    private static func mismatch(_ path: String, expected: String, found: Any) -> ValidationError {
        ValidationError("\(path): expected \(expected), found \(describe(found))")
    }

    private static func isBoolean(_ number: NSNumber) -> Bool { CFGetTypeID(number) == CFBooleanGetTypeID() }

    private static func describe(_ value: Any) -> String {
        switch value {
        case let text as String:
            let shown = text.count > 40 ? String(text.prefix(40)) + "…" : text
            return "text \"\(shown)\""
        case let number as NSNumber:
            if isBoolean(number) { return "\(number.boolValue ? "true" : "false") (yes/no)" }
            return "number \(number)"
        case is [Any]: return "a list"
        case is [String: Any]: return "an object"
        default: return "something else"
        }
    }
}
