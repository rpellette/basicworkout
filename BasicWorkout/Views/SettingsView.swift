import AVFAudio
import SwiftUI
import UniformTypeIdentifiers

struct BackupFile: FileDocument, Transferable {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            file.data
        }
        .suggestedFileName("basic-workout-backup-\(DateFormatters.dayKey(from: Date())).json")
    }
}

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var importing = false
    @State private var message: String? = nil
    @State private var confirmReset = false

    private let nudgeOptions = [0, 2, 3, 4, 5, 7, 10, 14]
    private var voices: [AVSpeechSynthesisVoice] {
        Feedback.availableEnglishVoices()
    }

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.1"
    }

    var body: some View {
        @Bindable var bindStore = store
        NavigationStack {
            Form {
                Section("Workout") {
                    Toggle("Sounds", isOn: $bindStore.data.settings.sound)
                    Toggle("10-second warning beep", isOn: $bindStore.data.settings.warnBeep)
                    Toggle("Haptics", isOn: $bindStore.data.settings.haptics)
                    NumberStepper(
                        title: "Get ready countdown",
                        value: $bindStore.data.settings.getReadySeconds,
                        range: 0...15,
                        step: 1,
                        format: { $0 == 0 ? "Off" : "\($0)s" }
                    )
                    Toggle("Keep screen on", isOn: $bindStore.data.settings.keepAwake)
                }

                Section {
                    Toggle("Voice announcements", isOn: $bindStore.data.settings.voice)

                    if store.data.settings.voice {
                        Picker(
                            "Voice",
                            selection: Binding<String>(
                                get: { store.data.settings.voiceId ?? "" },
                                set: { store.data.settings.voiceId = $0.isEmpty ? nil : $0 }
                            )
                        ) {
                            Text("Automatic").tag("")
                            ForEach(voices, id: \.identifier) { voice in
                                let suffix = (voice.quality == .enhanced || voice.quality == .premium) ? " (Enhanced)" : ""
                                Text("\(voice.name) (\(voice.language))\(suffix)")
                                    .tag(voice.identifier)
                            }
                        }

                        Button("Preview") {
                            Feedback.shared.previewVoice(voiceId: store.data.settings.voiceId)
                        }
                    }
                } header: {
                    Text("Voice")
                } footer: {
                    Text("Says the routine name at the start and each exercise as it begins, using your device’s own voices. For a more natural voice, download an Enhanced one in Settings › Accessibility › Spoken Content › Voices.")
                }

                Section("Reminders") {
                    Picker("Nudge me after", selection: $bindStore.data.settings.inactivityNudgeDays) {
                        ForEach(nudgeOptions, id: \.self) { days in
                            if days == 0 {
                                Text("Off").tag(0)
                            } else {
                                Text("\(days) days without a workout").tag(days)
                            }
                        }
                    }
                    .onChange(of: store.data.settings.inactivityNudgeDays) { _, newValue in
                        if newValue > 0 {
                            Task {
                                await Notifier.shared.requestAuthorization()
                                store.syncNotifications()
                            }
                        } else {
                            store.syncNotifications()
                        }
                    }
                }

                Section("Appearance") {
                    Picker("Theme", selection: $bindStore.data.settings.theme) {
                        ForEach(ThemeChoice.allCases, id: \.self) { choice in
                            Text(choice.label).tag(choice)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Your data") {
                    let backup = BackupFile(data: store.exportBackupData())
                    ShareLink(
                        item: backup,
                        preview: SharePreview("Basic Workout backup")
                    ) {
                        Label("Export backup", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        importing = true
                    } label: {
                        Label("Import backup", systemImage: "square.and.arrow.down")
                    }

                    Button(role: .destructive) {
                        confirmReset = true
                    } label: {
                        Text("Reset everything")
                    }
                }

                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(appVersion)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Basic Workout is free, has no account and no tracking. Everything is stored only on this device; backups are plain JSON files you control.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let secured = url.startAccessingSecurityScopedResource()
                    defer { if secured { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let raw = try Data(contentsOf: url)
                        try store.importBackup(from: raw)
                        message = "Backup restored."
                    } catch let err as ImportError {
                        message = err.localizedDescription
                    } catch {
                        message = "Couldn’t read that file."
                    }
                case .failure:
                    message = "Couldn’t read that file."
                }
            }
            .alert(
                "Basic Workout backup",
                isPresented: Binding(
                    get: { message != nil },
                    set: { if !$0 { message = nil } }
                )
            ) {
                Button("OK", role: .cancel) { message = nil }
            } message: {
                Text(message ?? "")
            }
            .confirmationDialog(
                "Reset everything?",
                isPresented: $confirmReset,
                titleVisibility: .visible
            ) {
                Button("Delete all my data", role: .destructive) {
                    store.resetAll()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Routines, groups, schedules and history are deleted. This can’t be undone.")
            }
        }
    }
}
