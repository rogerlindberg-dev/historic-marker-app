import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(MarkerStore.self) private var store
    @Environment(DriveCoordinator.self) private var drive

    @State private var importing = false
    @State private var importMessage: String?
    @State private var confirmRemove = false
    @State private var previewSpeech = SpeechService()

    private let voices = SpeechService.englishVoices

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $settings.leadTimeSeconds, in: 30...120, step: 15) {
                        VStack(alignment: .leading) {
                            Text("Ask \(Int(settings.leadTimeSeconds)) seconds ahead")
                            Text(leadTimeExample)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Skip markers I've already heard", isOn: $settings.skipHeardMarkers)
                    Toggle("Answer by voice", isOn: $settings.listenForVoiceAnswer)
                } header: {
                    Text("While driving")
                } footer: {
                    Text("With answer by voice on, say \u{201C}yes\u{201D} or \u{201C}no\u{201D} after the question. The Yes and No buttons always work too.")
                }

                Section("Voice") {
                    Picker("Voice", selection: $settings.voiceIdentifier) {
                        Text("Automatic").tag(String?.none)
                        ForEach(voices, id: \.identifier) { voice in
                            Text(voiceLabel(voice)).tag(Optional(voice.identifier))
                        }
                    }
                    VStack(alignment: .leading) {
                        Text("Speaking speed")
                        Slider(value: $settings.speechRate, in: 0.35...0.6) {
                            Text("Speaking speed")
                        } minimumValueLabel: {
                            Image(systemName: "tortoise")
                        } maximumValueLabel: {
                            Image(systemName: "hare")
                        }
                    }
                    Button("Hear a sample") {
                        previewSpeech.voiceIdentifier = settings.voiceIdentifier
                        previewSpeech.rate = settings.speechRate
                        Task { await previewSpeech.speak("Historic marker about half a mile ahead. Would you like me to read it?") }
                    }
                    Text("For a more natural voice, download an Enhanced or Premium voice in the Settings app under Accessibility, Spoken Content, Voices.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    LabeledContent("Markers on this phone", value: store.markers.count.formatted())
                    Button("Import marker list\u{2026}") { importing = true }
                    if let importMessage {
                        Text(importMessage)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    if !store.markers.isEmpty {
                        Button("Remove all markers", role: .destructive) { confirmRemove = true }
                    }
                } header: {
                    Text("Marker data")
                } footer: {
                    Text("Import a CSV or JSON file with each marker's title, latitude, longitude and inscription. Markers are stored on the phone, so the app works without cell signal. Marker data from The Historical Marker Database, HMdb.org.")
                }

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
            }
            .navigationTitle("Settings")
            .disabled(drive.isDriving)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .json, .plainText, .text]) { result in
                switch result {
                case .success(let url):
                    importMessage = "Importing\u{2026}"
                    Task {
                        do {
                            let count = try await store.importFile(at: url)
                            importMessage = "Imported \(count.formatted()) markers."
                        } catch {
                            importMessage = "Import failed: \(error.localizedDescription)"
                        }
                    }
                case .failure(let error):
                    importMessage = "Import failed: \(error.localizedDescription)"
                }
            }
            .confirmationDialog("Remove all markers from this phone?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove All", role: .destructive) { store.removeAll() }
            }
        }
    }

    private var leadTimeExample: String {
        let mileAt60 = settings.leadTimeSeconds / 60
        return String(format: "About %.2g mi at 60 mph, %.2g mi at 30 mph", mileAt60, mileAt60 / 2)
    }

    private func voiceLabel(_ voice: AVSpeechSynthesisVoice) -> String {
        let quality: String
        switch voice.quality {
        case .premium: quality = " (Premium)"
        case .enhanced: quality = " (Enhanced)"
        default: quality = ""
        }
        return "\(voice.name)\(quality), \(voice.language)"
    }
}
