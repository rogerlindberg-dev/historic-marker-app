import Foundation
import AVFoundation
import Observation

/// User preferences, saved between launches.
@Observable
@MainActor
final class AppSettings {
    private enum Keys {
        static let leadTime = "leadTimeSeconds"
        static let skipHeard = "skipHeardMarkers"
        static let listen = "listenForVoiceAnswer"
        static let voice = "voiceIdentifier"
        static let rate = "speechRate"
        static let answerTimeout = "answerTimeoutSeconds"
        static let carAudio = "carAudioRoute"
        static let pauseOthers = "pauseOtherAudio"
    }

    /// How the app's voice reaches the car.
    enum CarAudioRoute: String, CaseIterable, Identifiable {
        /// Normal media audio over Bluetooth or CarPlay: the best sound. The car has to be
        /// on its Bluetooth or CarPlay source, or (in CarPlay) mixes it over the radio.
        case carStereo
        /// Opens the car's hands-free phone channel, which most cars play over any source,
        /// including FM, AM and satellite radio. Sounds like a phone call.
        case phoneCall

        var id: String { rawValue }

        var label: String {
            switch self {
            case .carStereo: return "Car stereo (best sound)"
            case .phoneCall: return "Like a phone call"
            }
        }
    }

    @ObservationIgnored private let defaults = UserDefaults.standard

    /// How many seconds before reaching a marker the app should ask (60 = about 1 mile at 60 mph).
    var leadTimeSeconds: Double {
        didSet { defaults.set(leadTimeSeconds, forKey: Keys.leadTime) }
    }

    /// Skip markers already read to you on an earlier drive.
    var skipHeardMarkers: Bool {
        didSet { defaults.set(skipHeardMarkers, forKey: Keys.skipHeard) }
    }

    /// Listen for a spoken "yes" or "no" after asking.
    var listenForVoiceAnswer: Bool {
        didSet { defaults.set(listenForVoiceAnswer, forKey: Keys.listen) }
    }

    /// The chosen voice, or nil for the best available US English voice.
    var voiceIdentifier: String? {
        didSet { defaults.set(voiceIdentifier, forKey: Keys.voice) }
    }

    var speechRate: Float {
        didSet { defaults.set(speechRate, forKey: Keys.rate) }
    }

    /// How long to wait for an answer before staying quiet.
    var answerTimeoutSeconds: Double {
        didSet { defaults.set(answerTimeoutSeconds, forKey: Keys.answerTimeout) }
    }

    var carAudioRoute: CarAudioRoute {
        didSet { defaults.set(carAudioRoute.rawValue, forKey: Keys.carAudio) }
    }

    /// Pause music, podcasts and other apps while speaking, instead of only lowering them.
    var pauseOtherAudio: Bool {
        didSet { defaults.set(pauseOtherAudio, forKey: Keys.pauseOthers) }
    }

    init() {
        defaults.register(defaults: [
            Keys.leadTime: 60.0,
            Keys.skipHeard: true,
            Keys.listen: true,
            Keys.rate: Double(AVSpeechUtteranceDefaultSpeechRate),
            Keys.answerTimeout: 8.0,
            Keys.carAudio: CarAudioRoute.carStereo.rawValue,
            Keys.pauseOthers: true,
        ])
        leadTimeSeconds = defaults.double(forKey: Keys.leadTime)
        skipHeardMarkers = defaults.bool(forKey: Keys.skipHeard)
        listenForVoiceAnswer = defaults.bool(forKey: Keys.listen)
        voiceIdentifier = defaults.string(forKey: Keys.voice)
        speechRate = defaults.float(forKey: Keys.rate)
        answerTimeoutSeconds = defaults.double(forKey: Keys.answerTimeout)
        carAudioRoute = CarAudioRoute(rawValue: defaults.string(forKey: Keys.carAudio) ?? "") ?? .carStereo
        pauseOtherAudio = defaults.bool(forKey: Keys.pauseOthers)
    }
}
