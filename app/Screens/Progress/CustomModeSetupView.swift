import FitnessCore
import SwiftUI

/// The two Custom mode slots: from-zone, to-zone and weekly target, with presets.
struct CustomModeSetupView: View {
    let onSaved: () -> Void

    @EnvironmentObject private var services: Services
    @State private var drafts = [SlotDraft(slot: CustomModeSettings.starting.slots.first),
                                 SlotDraft(slot: CustomModeSettings.starting.slots.second)]
    @State private var message: String?
    @FocusState private var typing: Bool

    private struct SlotDraft {
        var from: Int
        var to: Int
        var target: String

        init(slot: ZoneSlot) {
            from = slot.zoneRange.lowerBound
            to = slot.zoneRange.upperBound
            target = String(slot.weeklyTargetMinutes)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Custom setup")
            HStack(spacing: 8) {
                ForEach(CustomModeSettings.Preset.allCases, id: \.self) { preset in
                    Button(preset.title) { apply(preset) }
                        .buttonStyle(CompactButtonStyle(ghost: true))
                        .accessibilityIdentifier("custom-preset-\(preset.title)")
                }
            }
            slotRows(0, title: "Slot 1")
            slotRows(1, title: "Slot 2")
            if let message {
                Text(message).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.amber)
                    .accessibilityIdentifier("custom-setup-message")
            }
            Button("Save") { save() }
                .buttonStyle(CompactButtonStyle())
                .accessibilityIdentifier("custom-setup-save")
        }
        .card(padding: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("custom-setup-card")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing = false }
            }
        }
        .onAppear { load() }
    }

    private func slotRows(_ index: Int, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                Spacer(minLength: 4)
                zonePicker("From", selection: $drafts[index].from, id: "custom-slot\(index + 1)-from")
                zonePicker("To", selection: $drafts[index].to, id: "custom-slot\(index + 1)-to")
            }
            HStack(spacing: 6) {
                TextField("Minutes", text: $drafts[index].target)
                    .keyboardType(.numberPad)
                    .focused($typing)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 90)
                    .accessibilityIdentifier("custom-slot\(index + 1)-target")
                Text("min a week").font(.system(size: 12)).foregroundColor(Theme.muted)
                if let minutes = Int(drafts[index].target) {
                    Text("= \(Format.number(Double(minutes) / 60, maxDecimals: 1)) h")
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.muted)
                }
            }
        }
    }

    private func zonePicker(_ label: String, selection: Binding<Int>, id: String) -> some View {
        HStack(spacing: 2) {
            Text(label).font(.system(size: 12)).foregroundColor(Theme.muted)
            Picker(label, selection: selection) {
                ForEach(1...5, id: \.self) { Text("Z\($0)").tag($0) }
            }
            .tint(Theme.green)
            .accessibilityIdentifier(id)
        }
    }

    private func load() {
        do {
            let slots = try services.appDefaults.customMode().slots
            drafts = [SlotDraft(slot: slots.first), SlotDraft(slot: slots.second)]
        } catch {
            message = error.localizedDescription
        }
    }

    private func apply(_ preset: CustomModeSettings.Preset) {
        drafts = [SlotDraft(slot: preset.slots.first), SlotDraft(slot: preset.slots.second)]
        save()
    }

    private func save() {
        typing = false
        do {
            var custom = try services.appDefaults.customMode()
            custom.slots = ZoneSlots(
                first: try CustomModeSettings.slot(.first, from: drafts[0].from, to: drafts[0].to, targetText: drafts[0].target),
                second: try CustomModeSettings.slot(.second, from: drafts[1].from, to: drafts[1].to, targetText: drafts[1].target))
            try services.appDefaults.saveCustomMode(custom)
            message = nil
            onSaved()
        } catch {
            message = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }
}
