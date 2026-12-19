import SwiftUI

/// Asks for a new name for a meal; `onRename` gets the old and the new name.
private struct MealRenameAlert: ViewModifier {
    @Binding var meal: String?
    let onRename: (_ old: String, _ new: String) -> Void
    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: meal) { name in if let name { text = name } }
            .alert("Rename meal", isPresented: Binding(get: { meal != nil }, set: { if !$0 { meal = nil } })) {
                TextField("Meal name", text: $text).accessibilityIdentifier("rename-meal-field")
                Button("Rename") {
                    if let meal { onRename(meal, text) }
                    meal = nil
                }
                .accessibilityIdentifier("rename-meal-confirm")
                Button("Cancel", role: .cancel) { meal = nil }
            } message: {
                Text("Only this diet changes. Other diets and earlier days keep the old name.")
            }
    }
}

extension View {
    func mealRenameAlert(meal: Binding<String?>, onRename: @escaping (_ old: String, _ new: String) -> Void) -> some View {
        modifier(MealRenameAlert(meal: meal, onRename: onRename))
    }
}
