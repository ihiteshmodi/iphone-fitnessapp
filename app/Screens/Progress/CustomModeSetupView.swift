import FitnessCore
import SwiftUI

/// The two Custom mode slots (from-zone, to-zone, weekly target, presets) and the safety switches.
struct CustomModeSetupView: View {
    let onSaved: () -> Void

    @EnvironmentObject private var services: Services
    @State private var drafts = [SlotDraft(slot: CustomModeSettings.starting.slots.first),
                                 SlotDraft(slot: CustomModeSettings.starting.slots.second)]
    @State private var switches: Set<CustomSafetySwitch> = []
    @State private var ceiling = String(CustomModeSettings.starting.grayZoneCeilingBpm)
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
            safetySwitches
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

    private var safetySwitches: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Safety switches only add check lines, warnings and deload suggestions. They never change your targets.")
                .font(.system(size: 11)).foregroundColor(Theme.muted)
            ForEach(CustomSafetySwitch.Group.allCases, id: \.self) { group in
                SectionLabel(group.title)
                ForEach(group.switches, id: \.self) { check in
                    Toggle(check.title, isOn: Binding(get: { switches.contains(check) }, set: { set(check, on: $0) }))
                        .font(.system(size: 13)).foregroundColor(Theme.text)
                        .tint(Theme.green)
                        .accessibilityIdentifier("custom-switch-\(check.rawValue)")
                    if check == .grayZone && switches.contains(.grayZone) { ceilingRow }
                }
            }
        }
    }

    private var ceilingRow: some View {
        HStack(spacing: 6) {
            Text("Ceiling").font(.system(size: 12)).foregroundColor(Theme.muted)
            TextField("bpm", text: $ceiling)
                .keyboardType(.numberPad)
                .focused($typing)
                .textFieldStyle(.roundedBorder)
                .frame(width: 70)
                .accessibilityIdentifier("custom-gray-ceiling")
            Text("bpm · tap Save").font(.system(size: 12)).foregroundColor(Theme.muted)
        }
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
            let custom = try services.appDefaults.customMode()
            drafts = [SlotDraft(slot: custom.slots.first), SlotDraft(slot: custom.slots.second)]
            switches = custom.switches
            ceiling = String(custom.grayZoneCeilingBpm)
        } catch {
            message = error.localizedDescription
        }
    }

    /// A switch is saved at once; slot edits still waiting for Save are left alone.
    private func set(_ check: CustomSafetySwitch, on: Bool) {
        do {
            var custom = try services.appDefaults.customMode()
            if on { custom.switches.insert(check) } else { custom.switches.remove(check) }
            try services.appDefaults.saveCustomMode(custom)
            switches = custom.switches
            message = nil
            onSaved()
        } catch {
            message = (error as? ValidationError)?.message ?? error.localizedDescription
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
            // A blank or non-number ceiling fails the same range check.
            custom.grayZoneCeilingBpm = Int(ceiling.trimmingCharacters(in: .whitespaces)) ?? 0
            try services.appDefaults.saveCustomMode(custom)
            message = nil
            onSaved()
        } catch {
            message = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }
}
