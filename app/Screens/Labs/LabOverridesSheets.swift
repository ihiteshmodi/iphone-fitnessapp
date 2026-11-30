import FitnessCore
import SwiftUI
import UniformTypeIdentifiers

struct CustomGeneSheet: View {
    let existing: CustomGeneEntry?
    let service: GeneticsService?
    let today: ISODate
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var variant = ""
    @State private var genotype = ""
    @State private var enteredDate = Date()
    @State private var lab = ""
    @State private var note = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Custom gene / SNP") {
                    TextField("Gene name (e.g. COMT)", text: $name)
                    TextField("Variant / rsID (optional)", text: $variant)
                    TextField("Genotype (e.g. Met/Met)", text: $genotype)
                    DatePicker("Test date", selection: $enteredDate, displayedComponents: .date)
                    TextField("Testing lab (optional)", text: $lab)
                    TextField("Notes (optional)", text: $note)
                }
                if let existing {
                    Section {
                        Button("Delete custom gene", role: .destructive) {
                            try? service?.deleteCustomGene(existing.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? "Add Custom Gene" : "Edit Custom Gene")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            let id = existing?.id ?? name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: " ", with: "-")
                            try service?.upsertCustomGene(CustomGeneEntry(
                                id: id, name: name, variant: variant, genotype: genotype,
                                enteredOn: ISODate(date: enteredDate), lab: lab, note: note
                            ))
                            dismiss()
                        } catch {
                            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
                        }
                    }
                }
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    variant = existing.variant ?? ""
                    genotype = existing.genotype
                    enteredDate = Format.date(from: existing.enteredOn)
                    lab = existing.lab ?? ""
                    note = existing.note ?? ""
                } else {
                    enteredDate = Format.date(from: today)
                }
            }
            .errorAlert($errorMessage)
        }
    }
}

struct MarkerPersonalOverrideSheet: View {
    let marker: LabMarker
    let existing: LabMarkerOverride?
    let service: LabMarkerOverrideService
    @Environment(\.dismiss) private var dismiss
    @State private var lowText = ""
    @State private var highText = ""
    @State private var unit = ""
    @State private var note = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Personal optimal target for \(marker.name)") {
                    TextField("Optimal low (optional)", text: $lowText).keyboardType(.decimalPad)
                    TextField("Optimal high (optional)", text: $highText).keyboardType(.decimalPad)
                    if !marker.units.isEmpty {
                        Picker("Unit", selection: $unit) {
                            ForEach(marker.units, id: \.unit) { Text($0.unit).tag($0.unit) }
                        }
                    } else {
                        TextField("Unit", text: $unit)
                    }
                    TextField("Coach / clinical note (optional)", text: $note)
                }
                if existing != nil {
                    Section {
                        Button("Clear personal target override", role: .destructive) {
                            try? service.deleteOverride(for: marker.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("Personal Target")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            let lo = lowText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Format.decimal(lowText)
                            let hi = highText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Format.decimal(highText)
                            try service.setOverride(LabMarkerOverride(
                                markerID: marker.id,
                                optimalLow: lo,
                                optimalHigh: hi,
                                unit: unit.isEmpty ? (marker.defaultUnit ?? "") : unit,
                                note: note.isEmpty ? nil : note
                            ))
                            dismiss()
                        } catch {
                            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
                        }
                    }
                }
            }
            .onAppear {
                lowText = existing?.optimalLow.map { Format.number($0) } ?? ""
                highText = existing?.optimalHigh.map { Format.number($0) } ?? ""
                unit = existing?.unit ?? marker.defaultUnit ?? marker.units.first?.unit ?? ""
                note = existing?.note ?? ""
            }
            .errorAlert($errorMessage)
        }
    }
}

/// Manage Bloodwork & Genetics profiles (default "Hitesh" + additional profiles with their own sex & birth date).
struct LabProfilesSheet: View {
    let db: Database
    @Environment(\.dismiss) private var dismiss
    @State private var profiles: [LabProfile] = []
    @State private var activeID: String = LabProfileService.defaultProfileID
    @State private var editingProfile: LabProfile?
    @State private var creatingNew = false
    @State private var errorMessage: String?

    var body: some View {
        let svc = LabProfileService(db)
        NavigationStack {
            List {
                Section("Profiles") {
                    ForEach(profiles) { profile in
                        HStack(spacing: 10) {
                            Button {
                                try? svc.setActiveProfile(profile.id)
                                reload()
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: profile.id == activeID ? "checkmark.circle.fill" : "circle")
                                        .foregroundColor(profile.id == activeID ? Theme.green : Theme.muted)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(profile.name).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                                        let dobText = profile.birthDate.map { " · Born \($0.string)" } ?? ""
                                        Text("\(profile.sex == .female ? "Female" : "Male")\(dobText)")
                                            .font(.system(size: 12)).foregroundColor(Theme.muted)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("lab-profile-row-\(profile.name)")

                            Spacer()

                            Button("Edit") { editingProfile = profile }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.green)
                                .buttonStyle(.borderless)

                            if !profile.isDefault {
                                Button(role: .destructive) {
                                    do {
                                        try svc.deleteProfile(profile.id)
                                        reload()
                                    } catch {
                                        errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
                                    }
                                } label: {
                                    Image(systemName: "trash").font(.system(size: 13)).foregroundColor(Theme.red)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }

                Section {
                    Button("+ Add Profile") { creatingNew = true }
                        .fontWeight(.semibold)
                        .foregroundColor(Theme.green)
                        .accessibilityIdentifier("lab-profile-add-button")
                }
            }
            .navigationTitle("Bloodwork Profiles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear(perform: reload)
            .sheet(isPresented: $creatingNew, onDismiss: reload) {
                LabProfileEditorSheet(db: db, existing: nil)
            }
            .sheet(item: $editingProfile, onDismiss: reload) { p in
                LabProfileEditorSheet(db: db, existing: p)
            }
            .errorAlert($errorMessage)
        }
    }

    private func reload() {
        let svc = LabProfileService(db)
        profiles = (try? svc.profiles()) ?? []
        activeID = svc.activeProfileID()
    }
}

private struct LabProfileEditorSheet: View {
    let db: Database
    let existing: LabProfile?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var sex: LabSex = .male
    @State private var hasBirthDate = false
    @State private var birthDate = Calendar.current.date(byAdding: .year, value: -30, to: Date()) ?? Date()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile Details") {
                    TextField("Name (e.g. Wife, Mom)", text: $name)
                        .accessibilityIdentifier("lab-profile-name-field")
                    Picker("Sex (sets reference ranges)", selection: $sex) {
                        Text("Male").tag(LabSex.male)
                        Text("Female").tag(LabSex.female)
                    }
                    Toggle("Birth date known", isOn: $hasBirthDate)
                    if hasBirthDate {
                        DatePicker("Birth date", selection: $birthDate, displayedComponents: .date)
                    }
                }
            }
            .navigationTitle(existing == nil ? "New Profile" : "Edit Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            let svc = LabProfileService(db)
                            let dob = hasBirthDate ? BodyDates.day(from: birthDate) : nil
                            if let existing {
                                try svc.updateProfile(existing.id, name: name, sex: sex, birthDate: dob)
                            } else {
                                let created = try svc.createProfile(name: name, sex: sex, birthDate: dob)
                                try svc.setActiveProfile(created.id)
                            }
                            dismiss()
                        } catch {
                            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
                        }
                    }
                    .accessibilityIdentifier("lab-profile-save-button")
                }
            }
            .onAppear {
                if let existing {
                    name = existing.name
                    sex = existing.sex == .female ? .female : .male
                    hasBirthDate = existing.birthDate != nil
                    if let dob = existing.birthDate { birthDate = BodyDates.date(from: dob) }
                }
            }
            .errorAlert($errorMessage)
        }
    }
}

/// Bulk JSON Lab Tests & Genetics Inserter Sheet (upload .json file or paste raw JSON, export all 189 markers, and pick target profile).
struct LabJsonInserterSheet: View {
    let db: Database
    let catalogue: LabCatalogue
    let today: ISODate
    @Environment(\.dismiss) private var dismiss

    @State private var jsonText = ""
    @State private var profiles: [LabProfile] = []
    @State private var selectedProfileID: String = LabProfileService.defaultProfileID
    @State private var pickingFile = false
    @State private var pendingDataToConfirm: Data?
    @State private var managingProfiles = false
    @State private var importBanner: String?
    @State private var sharedFile: LabShareItem?
    @State private var errorMessage: String?

    struct LabShareItem: Identifiable {
        let id = UUID()
        let url: URL
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Target Profile") {
                    Picker("Import into profile", selection: $selectedProfileID) {
                        ForEach(profiles) { p in
                            Text("\(p.name) (\(p.sex == .female ? "Female" : "Male"))").tag(p.id)
                        }
                    }
                    .accessibilityIdentifier("labs-json-profile-picker")
                    Button("+ Manage / Add Profile…") {
                        managingProfiles = true
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.green)
                }

                Section("Import / Export Lab JSON (All \(catalogue.markers.count) Markers)") {
                    Text("Export the full \(catalogue.markers.count)-marker AI template (every marker includes ID, name, unit, description, included=false, value=null), then choose a .json file or paste the filled JSON below.")
                        .font(.system(size: 12)).foregroundColor(Theme.muted)

                    // Separate rows + borderless style so SwiftUI Form never combines Choose File with Export ShareSheet!
                    Button {
                        sharedFile = nil
                        pickingFile = true
                    } label: {
                        HStack {
                            Image(systemName: "folder.badge.plus").foregroundColor(Theme.green)
                            Text("Choose a JSON file (.json)")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(Theme.green)
                            Spacer()
                            Text("Open")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.muted)
                        }
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("labs-json-choose-file")

                    let docsFiles = Self.discoveredDocumentJsonFiles()
                    if !docsFiles.isEmpty {
                        ForEach(docsFiles, id: \.path) { docUrl in
                            Button {
                                if let data = try? Data(contentsOf: docUrl) {
                                    pendingDataToConfirm = data
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "doc.text.fill").foregroundColor(Theme.greenSoft)
                                    Text("Load \(docUrl.lastPathComponent) (from App Folder)")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(Theme.text)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("labs-json-doc-\(docUrl.lastPathComponent)")
                        }
                    }

                    Button {
                        pickingFile = false
                        if let data = try? LabJsonTemplateService(db: db, catalogue: catalogue).exportTemplateJSON(includeExistingDraws: false) {
                            let url = FileManager.default.temporaryDirectory.appendingPathComponent("labs-ai-template.json")
                            try? data.write(to: url, options: .atomic)
                            sharedFile = LabShareItem(url: url)
                        }
                    } label: {
                        HStack {
                            Image(systemName: "square.and.arrow.up").foregroundColor(Theme.muted)
                            Text("Export Blank AI Template (\(catalogue.markers.count) markers)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Theme.text)
                            Spacer()
                        }
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("labs-json-export-blank")

                    Button("Load Sample Payload") {
                        jsonText = """
                        {
                          "schema_version": 1,
                          "draws": [
                            {
                              "draw_date": "\(today.string)",
                              "lab": "Metropolis",
                              "fasted_hours": 12,
                              "results": [
                                { "marker_id": "apob", "included": true, "value": 71.0, "unit": "mg/dL" },
                                { "marker_id": "hs-crp", "included": true, "value": 0.6, "unit": "mg/L" }
                              ]
                            }
                          ]
                        }
                        """
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityIdentifier("labs-json-load-sample")

                    TextEditor(text: $jsonText)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minHeight: 190)
                        .accessibilityIdentifier("labs-json-text-editor")

                    Button("Insert JSON Lab Results") {
                        stagePasteImport()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("labs-json-insert-confirm")

                    if let importBanner {
                        Text(importBanner)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(Theme.green)
                            .accessibilityIdentifier("labs-json-import-banner")
                    }
                }
            }
            .navigationTitle("JSON Lab Inserter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("labs-json-done-button")
                }
            }
            .onAppear(perform: reloadProfiles)
            .sheet(isPresented: $managingProfiles, onDismiss: reloadProfiles) {
                LabProfilesSheet(db: db)
            }
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.json, .plainText, .data], allowsMultipleSelection: false) { result in
                do {
                    guard let url = try result.get().first else { return }
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    pendingDataToConfirm = data
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .confirmationDialog(
                "Choose profile for this Lab / DNA JSON import",
                isPresented: Binding(get: { pendingDataToConfirm != nil }, set: { if !$0 { pendingDataToConfirm = nil } }),
                titleVisibility: .visible
            ) {
                ForEach(profiles) { p in
                    Button("Import into \(p.name)") {
                        if let data = pendingDataToConfirm {
                            runImport(data, into: p)
                        }
                        pendingDataToConfirm = nil
                    }
                    .accessibilityIdentifier("confirm-import-profile-\(p.name)")
                }
                Button("Cancel", role: .cancel) { pendingDataToConfirm = nil }
            }
            .sheet(item: $sharedFile) { item in ShareSheet(items: [item.url]) }
            .errorAlert($errorMessage)
        }
    }

    private static func discoveredDocumentJsonFiles() -> [URL] {
        guard let docs = try? FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false) else {
            return []
        }
        let dirs = [docs, docs.appendingPathComponent("Inbox", isDirectory: true)]
        var urls: [URL] = []
        for dir in dirs {
            if let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                urls.append(contentsOf: items.filter { $0.pathExtension.lowercased() == "json" })
            }
        }
        return urls.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func reloadProfiles() {
        let svc = LabProfileService(db)
        profiles = (try? svc.profiles()) ?? []
        selectedProfileID = svc.activeProfileID()
    }

    private func stagePasteImport() {
        let trimmed = jsonText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Paste a JSON payload or choose a .json file first."
            return
        }
        let data = Data(trimmed.utf8)
        if profiles.count > 1 {
            pendingDataToConfirm = data
        } else if let target = profiles.first(where: { $0.id == selectedProfileID }) ?? profiles.first {
            runImport(data, into: target)
        }
    }

    private func runImport(_ data: Data, into profile: LabProfile) {
        do {
            let summary = try LabJsonTemplateService(db: db, catalogue: catalogue)
                .importFilledJSON(data, intoProfileID: profile.id)
            selectedProfileID = profile.id
            try? LabProfileService(db).setActiveProfile(profile.id)
            importBanner = "Imported into \(profile.name): \(summary.resultsImported) marker result(s) (\(summary.drawsCreated) new draw, \(summary.drawsUpdated) updated) ✓"
        } catch {
            errorMessage = (error as? ValidationError)?.message ?? error.localizedDescription
        }
    }
}
