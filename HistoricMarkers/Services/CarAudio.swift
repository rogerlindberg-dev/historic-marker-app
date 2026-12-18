import Foundation
import AVFoundation

/// Sets up the phone's audio so the app's voice comes out of the car speakers and
/// pauses or lowers whatever else is playing.
@MainActor
final class CarAudio {
    enum Use {
        case speaking
        case listening
    }

    private var current: (category: AVAudioSession.Category, mode: AVAudioSession.Mode, options: AVAudioSession.CategoryOptions)?

    /// Gets the audio ready for speaking or for listening to an answer, and turns it on.
    func begin(_ use: Use, route: AppSettings.CarAudioRoute, pauseOthers: Bool) {
        let session = AVAudioSession.sharedInstance()
        let othersOptions: AVAudioSession.CategoryOptions =
            pauseOthers ? [] : [.duckOthers, .interruptSpokenAudioAndMixWithOthers]

        let category: AVAudioSession.Category
        let mode: AVAudioSession.Mode
        var options = othersOptions

        switch (route, use) {
        case (.carStereo, .speaking):
            // Plain media playback: full-quality audio over Bluetooth (A2DP) or CarPlay.
            // The voice prompt mode is what navigation apps use for spoken directions.
            category = .playback
            mode = .voicePrompt
        case (.carStereo, .listening):
            // Listen with the iPhone's own microphone. Leaving out the hands-free option keeps
            // the car on high-quality Bluetooth audio instead of switching to a call.
            category = .playAndRecord
            mode = .default
            options.formUnion([.allowBluetoothA2DP, .defaultToSpeaker])
        case (.phoneCall, _):
            // The hands-free (call) channel. Cars break into the radio for it, but it is
            // narrow-band audio, so the voice sounds like a phone call.
            category = .playAndRecord
            mode = .default
            options.formUnion([.allowBluetooth, .defaultToSpeaker])
        }

        do {
            if current?.category != category || current?.mode != mode || current?.options != options {
                try session.setCategory(category, mode: mode, options: options)
                current = (category, mode, options)
            }
            try session.setActive(true)
        } catch let error where pauseOthers {
            // iOS won't let an app in the background stop other audio (for example with the
            // phone locked). Lower it instead so the marker is still heard.
            print("Couldn't pause other audio (\(error)); lowering it instead")
            begin(use, route: route, pauseOthers: false)
        } catch {
            print("Audio session setup failed: \(error)")
        }

        if category == .playAndRecord, route == .carStereo,
           let builtIn = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try? session.setPreferredInput(builtIn)
        }
    }

    /// Turns the app's audio off and lets music or the radio app resume.
    func end() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
