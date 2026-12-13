import FitnessCore
import SwiftUI

/// "Previously Stopped": shown wherever a supplement the owner stopped comes up again; tap to read why.
struct PreviouslyStoppedBadge: View {
    let foodID: Int
    @EnvironmentObject private var services: Services
    @State private var stop: SupplementStop?
    @State private var showingReason = false

    var body: some View {
        Group {
            if let stop {
                Button { showingReason = true } label: { Pill(text: "Previously Stopped", tone: .amber) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("previously-stopped-\(foodID)")
                    .alert("Previously stopped", isPresented: $showingReason) {
                        Button("OK", role: .cancel) {}
                    } message: {
                        Text("Stopped on \(Format.longDate(stop.stoppedOn)). " + (stop.reason.isEmpty ? "No reason saved." : "Reason: \(stop.reason)"))
                    }
            }
        }
        .onAppear { stop = try? services.supplementStops.stop(for: foodID) }
    }
}

/// On the food form: mark a supplement as stopped (with a reason), or clear the mark.
struct StopSupplementSection: View {
    let foodID: Int
    @EnvironmentObject private var services: Services
    @State private var stop: SupplementStop?
    @State private var askingReason = false
    @State private var reason = ""
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let stop {
                Text("Stopped on \(Format.longDate(stop.stoppedOn))" + (stop.reason.isEmpty ? "" : ": \(stop.reason)"))
                    .font(.system(size: 13)).foregroundColor(Theme.amber).fixedSize(horizontal: false, vertical: true)
                Button("Clear the stopped mark") { run { try services.supplementStops.clear(foodID: foodID) } }
                    .buttonStyle(CompactButtonStyle()).accessibilityIdentifier("food-clear-stopped-button")
            }
            Button(stop == nil ? "Mark as Stopped (with Reason)" : "Update stopped note") { reason = stop?.reason ?? ""; askingReason = true }
                .buttonStyle(CompactButtonStyle()).accessibilityIdentifier("food-mark-stopped-button")
            if let errorMessage { Text(errorMessage).font(.system(size: 12)).foregroundColor(Theme.red) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { stop = try? services.supplementStops.stop(for: foodID) }
        .alert("Why did you stop?", isPresented: $askingReason) {
            TextField("Reason (optional)", text: $reason)
            Button("Save") { run { try services.supplementStops.markStopped(foodID: foodID, on: services.clock.today(), reason: reason) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func run(_ action: () throws -> Void) {
        do {
            try action()
            stop = try services.supplementStops.stop(for: foodID)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
