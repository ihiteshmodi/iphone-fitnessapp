import FitnessCore
import SwiftUI

/// "Previously Stopped": shown wherever a supplement the owner stopped comes up again; tap to read when and why.
/// Uses a tap gesture rather than a button because it also sits inside rows that are buttons themselves.
struct PreviouslyStoppedBadge: View {
    let foodID: Int
    @EnvironmentObject private var services: Services
    @EnvironmentObject private var session: AppSession
    @State private var stop: SupplementStop?
    @State private var showingReason = false

    var body: some View {
        // The zero-size stand-in keeps the view non-empty; SwiftUI never runs the lookup on a view with no content.
        ZStack {
            Color.clear.frame(width: 0, height: 0)
                .task(id: session.revision) { stop = try? services.supplementStops.stop(for: foodID) }
            if let stop {
                Pill(text: "Previously Stopped", tone: .amber)
                    .contentShape(Rectangle())
                    .onTapGesture { showingReason = true }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("previously-stopped-\(foodID)")
                    .sheet(isPresented: $showingReason) {
                        PreviouslyStoppedSheet(stop: stop)
                            .presentationDetents([.height(230)])
                            .preferredColorScheme(.dark)
                    }
            }
        }
    }
}

struct PreviouslyStoppedSheet: View {
    let stop: SupplementStop
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Previously stopped").font(.system(size: 20, weight: .bold)).foregroundColor(Theme.text)
            Text("Stopped on \(Format.longDate(stop.stoppedOn))")
                .font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.amber)
                .accessibilityIdentifier("previously-stopped-date")
            Text(stop.reasonText)
                .font(.system(size: 15)).foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("previously-stopped-reason")
            Spacer(minLength: 0)
            Button("Done") { dismiss() }
                .buttonStyle(CompactButtonStyle())
                .accessibilityIdentifier("previously-stopped-done")
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .screenBackground()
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
