import FitnessCore
import SwiftUI

struct ProgressTabView: View {
    @EnvironmentObject private var services: Services

    var body: some View {
        // A new database means new services, so the view model must be rebuilt with them.
        ProgressScreen(services: services).id(ObjectIdentifier(services))
    }
}

private struct ProgressScreen: View {
    @EnvironmentObject private var session: AppSession
    @StateObject private var model: ProgressViewModel
    @State private var addingSite = false
    @State private var editingTolerance = false

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    init(services: Services) {
        _model = StateObject(wrappedValue: ProgressViewModel(services: services))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    BodyHeader(caption: "Tap a ring to change current or target", title: "Progress")
                    if let loadError = model.loadError {
                        Text(loadError).font(.system(size: 13)).foregroundColor(Theme.red).card()
                    }
                    WhoopCoachingSection()
                    toleranceRow
                    ringGrid
                    Button("+ Add a body site") { addingSite = true }
                        .buttonStyle(PrimaryButtonStyle(ghost: true))
                        .font(.system(size: 14))
                        .accessibilityIdentifier("add-site-button")
                    ProgressVolumeSection(model: model)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .screenBackground()
            .navigationTitle("Progress")
            .toolbar(.hidden, for: .navigationBar)
        }
        .task(id: session.revision) { model.loadIfNeeded(revision: session.revision) }
        .sheet(isPresented: $addingSite) {
            ProgressAddSiteSheet(model: model, onSaved: { session.didChange() })
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $editingTolerance) {
            BodyValueEntrySheet(title: "Tolerance", fieldLabel: "Tolerance", unit: "%", initialText: Format.number(model.tolerancePercent, maxDecimals: 1),
                                today: model.today) { percent, _ in
                try model.setTolerance(percent)
                session.didChange()
            }
        }
    }

    /// The tolerance that decides when a ring turns amber or red.
    private var toleranceRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(model.toleranceCaption).font(.system(size: 12)).foregroundColor(Theme.muted)
            Spacer(minLength: 0)
            Button("±\(Format.number(model.tolerancePercent, maxDecimals: 1))%") { editingTolerance = true }
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.green)
                .accessibilityIdentifier("tolerance-button")
        }
    }

    @ViewBuilder
    private var ringGrid: some View {
        if model.rings.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("No body sites yet").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.text)
                Text("Add a site with a first reading and a target to see how far you have left to go.")
                    .font(.system(size: 13)).foregroundColor(Theme.muted)
            }
            .card()
        } else {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(model.rings) { ring in
                    NavigationLink {
                        MeasurementDetailView(site: ring.site)
                    } label: {
                        ProgressRingCard(ring: ring)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("measurement-ring-\(ring.site)")
                }
            }
        }
    }
}

private struct ProgressRingCard: View {
    let ring: MeasurementProgress

    var body: some View {
        HStack(spacing: 10) {
            RingView(progress: ring.fraction, size: 46, lineWidth: 5, color: MeasurementText.ringColor(ring.attention))
            VStack(alignment: .leading, spacing: 2) {
                Text(ring.site).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text).lineLimit(2)
                Text("\(MeasurementText.inches(ring.current)) → \(MeasurementText.inches(ring.target)) \(ring.unit.rawValue)")
                    .font(.system(size: 11)).foregroundColor(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
                Text(MeasurementText.statusLine(ring.status, unit: ring.unit))
                    .font(.system(size: 11)).foregroundColor(MeasurementText.color(ring.attention))
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let percent = MeasurementText.percentText(ring.percentFromTarget) {
                    Text(percent)
                        .font(.system(size: 11, weight: .semibold)).foregroundColor(MeasurementText.color(ring.attention))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Theme.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

struct ProgressAddSiteSheet: View {
    let model: ProgressViewModel
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var reading = ""
    @State private var target = ""
    @State private var unit: MeasurementUnit = .inches
    @State private var userPickedUnit = false
    @State private var errorMessage: String?

    var body: some View {
        let nameBinding = Binding<String>(
            get: { name },
            set: { updated in
                name = updated
                if !userPickedUnit {
                    unit = MeasurementUnit.inferred(for: updated)
                }
            }
        )
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    BodyField(label: "Name", text: nameBinding, identifier: "site-name-field", keyboard: .default)
                    VStack(alignment: .leading, spacing: 6) {
                        SectionLabel("Unit")
                        Picker("Unit", selection: Binding(get: { unit }, set: { chosen in
                            userPickedUnit = true
                            unit = chosen
                        })) {
                            ForEach(MeasurementUnit.allCases, id: \.self) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("site-unit-picker")
                    }
                    BodyField(label: "First reading (today)", text: $reading, unit: unit.rawValue, identifier: "site-reading-field")
                    BodyField(label: "Target", text: $target, unit: unit.rawValue, identifier: "site-target-field")
                }
                .padding(16)
            }
            .screenBackground()
            .navigationTitle("Add a body site")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.bold).accessibilityIdentifier("sheet-save-button")
                }
            }
            .errorAlert($errorMessage)
        }
    }

    private func save() {
        do {
            try model.addSite(nameText: name, firstReadingText: reading, targetText: target, unit: unit)
            onSaved()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
