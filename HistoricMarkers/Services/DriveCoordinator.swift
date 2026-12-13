import Foundation
import CoreLocation
import AVFoundation
import UIKit
import Observation

/// Runs a drive: watches location, asks about markers ahead, listens for the answer, reads aloud.
@Observable
@MainActor
final class DriveCoordinator {
    enum Phase: Equatable {
        case notDriving
        case watching
        case asking      // speaking the question
        case listening   // waiting for yes or no
        case reading     // reading the inscription
    }

    private(set) var phase: Phase = .notDriving
    private(set) var isDriving = false
    private(set) var currentMarker: Marker?
    private(set) var currentDistance: CLLocationDistance?
    private(set) var lastLocation: CLLocation?
    private(set) var locationDenied = false

    let settings: AppSettings
    let markers: MarkerStore
    let history: HistoryStore
    private let location = LocationService()
    private let speech = SpeechService()
    private let listener = VoiceAnswerListener()
    @ObservationIgnored private var offeredThisDrive: Set<String> = []
    @ObservationIgnored private var buttonAnswer: VoiceAnswerListener.Answer?
    @ObservationIgnored private var activeTask: Task<Void, Never>?

    init(settings: AppSettings, markers: MarkerStore, history: HistoryStore) {
        self.settings = settings
        self.markers = markers
        self.history = history
        location.onUpdate = { [weak self] loc in self?.handle(loc) }
        location.onAuthorizationChange = { [weak self] status in
            self?.locationDenied = (status == .denied || status == .restricted)
        }
    }

    var alertDistance: CLLocationDistance {
        engine.alertDistance(speed: lastLocation?.speed ?? 0)
    }

    private var engine: AlertEngine {
        AlertEngine(leadTime: settings.leadTimeSeconds)
    }

    // MARK: Drive

    func startDrive() async {
        location.requestPermission()
        if settings.listenForVoiceAnswer && !VoiceAnswerListener.isAuthorized {
            _ = await VoiceAnswerListener.requestPermissions()
        }
        offeredThisDrive = []
        configureAudioSession()
        UIApplication.shared.isIdleTimerDisabled = true // keep the screen on in the dash mount
        location.start()
        isDriving = true
        if phase == .notDriving { phase = .watching }
    }

    func endDrive() {
        activeTask?.cancel()
        activeTask = nil
        listener.cancel()
        speech.stop()
        location.stop()
        isDriving = false
        phase = .notDriving
        currentMarker = nil
        currentDistance = nil
        UIApplication.shared.isIdleTimerDisabled = false
        deactivateAudio()
    }

    /// Called for every new position while driving.
    private func handle(_ loc: CLLocation) {
        lastLocation = loc
        guard isDriving, phase == .watching else { return }
        let speed = max(loc.speed, 0)
        let course: CLLocationDirection? = (loc.course >= 0 && speed > 2) ? loc.course : nil
        var excluded = offeredThisDrive
        if settings.skipHeardMarkers { excluded.formUnion(history.heardIDs) }
        let engine = self.engine
        let nearby = markers.markers(near: loc, within: engine.alertDistance(speed: speed))
        guard let hit = engine.nextMarker(
            from: loc, speed: speed, course: course, candidates: nearby, excluding: excluded
        ) else { return }
        offer(hit.marker, distance: hit.distance)
    }

    // MARK: Asking and reading

    /// Asks whether to read a marker, waits for the answer, and reads it on yes.
    func offer(_ marker: Marker, distance: CLLocationDistance?) {
        guard phase == .watching || phase == .notDriving else { return }
        offeredThisDrive.insert(marker.id)
        activeTask = Task { await runOffer(marker, distance: distance) }
    }

    /// Plays the question with a practice marker, so the voice and answer can be tried at home.
    func testPrompt() {
        if !isDriving { configureAudioSession() }
        Task {
            if settings.listenForVoiceAnswer && !VoiceAnswerListener.isAuthorized {
                _ = await VoiceAnswerListener.requestPermissions()
                configureAudioSession()
            }
            offer(Marker.demo(near: lastLocation), distance: 800)
        }
    }

    /// Reads a marker straight away, for example from the map while parked.
    func readNow(_ marker: Marker) {
        guard phase == .watching || phase == .notDriving else { return }
        if !isDriving { configureAudioSession() }
        activeTask = Task {
            currentMarker = marker
            currentDistance = nil
            phase = .reading
            activateAudio()
            applyVoiceSettings()
            history.record(marker)
            await speech.speak(marker.readAloudText)
            finishInteraction()
        }
    }

    /// The on-screen Yes / No buttons.
    func answer(_ answer: VoiceAnswerListener.Answer) {
        guard phase == .asking || phase == .listening else { return }
        buttonAnswer = answer
        if phase == .asking {
            speech.stop() // skip the rest of the question
        }
        listener.cancel()
    }

    /// The on-screen Stop button while reading.
    func stopReading() {
        guard phase == .reading else { return }
        speech.stop()
    }

    private func runOffer(_ marker: Marker, distance: CLLocationDistance?) async {
        buttonAnswer = nil
        currentMarker = marker
        currentDistance = distance
        phase = .asking
        activateAudio()
        applyVoiceSettings()

        let whereText = distance.map { Geo.spokenDistance($0) } ?? "nearby"
        await speech.speak("Historic marker \(whereText): \(marker.title). Would you like me to read it?")
        guard !Task.isCancelled else { return }

        let answer: VoiceAnswerListener.Answer
        if let pressed = buttonAnswer {
            answer = pressed
        } else {
            phase = .listening
            answer = await waitForAnswer()
        }
        guard !Task.isCancelled else { return }

        if answer == .yes {
            phase = .reading
            history.record(marker)
            await speech.speak(marker.readAloudText)
        }
        finishInteraction()
    }

    private func waitForAnswer() async -> VoiceAnswerListener.Answer {
        let timeout = settings.answerTimeoutSeconds
        if settings.listenForVoiceAnswer && VoiceAnswerListener.isAuthorized {
            let heard = await listener.listen(timeout: timeout)
            return buttonAnswer ?? heard
        }
        let deadline = Date().addingTimeInterval(timeout)
        while buttonAnswer == nil && Date() < deadline && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
        return buttonAnswer ?? .none
    }

    private func finishInteraction() {
        guard !Task.isCancelled else { return }
        currentMarker = nil
        currentDistance = nil
        phase = isDriving ? .watching : .notDriving
        deactivateAudio()
        // Check right away in case another marker is already in range.
        if isDriving, let lastLocation { handle(lastLocation) }
    }

    // MARK: Audio

    private func applyVoiceSettings() {
        speech.voiceIdentifier = settings.voiceIdentifier
        speech.rate = settings.speechRate
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            if settings.listenForVoiceAnswer {
                // Lowers music or the radio while speaking, and lets the car's microphone hear "yes" or "no".
                try session.setCategory(
                    .playAndRecord, mode: .default,
                    options: [.duckOthers, .defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP])
            } else {
                try session.setCategory(
                    .playback, mode: .spokenAudio,
                    options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            }
        } catch {
            print("Audio session setup failed: \(error)")
        }
    }

    private func activateAudio() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Audio session activation failed: \(error)")
        }
    }

    private func deactivateAudio() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
