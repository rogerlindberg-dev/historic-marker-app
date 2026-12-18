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
    private let audio = CarAudio()
    @ObservationIgnored private var offeredThisDrive: Set<String> = []
    @ObservationIgnored private var buttonAnswer: VoiceAnswerListener.Answer?
    @ObservationIgnored private var activeTask: Task<Void, Never>?
    @ObservationIgnored private var stopRequested = false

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
        audio.end()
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
        Task {
            if settings.listenForVoiceAnswer && !VoiceAnswerListener.isAuthorized {
                _ = await VoiceAnswerListener.requestPermissions()
            }
            offer(Marker.demo(near: lastLocation), distance: 800)
        }
    }

    /// Reads a marker straight away, for example from the map while parked.
    func readNow(_ marker: Marker) {
        guard phase == .watching || phase == .notDriving else { return }
        activeTask = Task {
            currentMarker = marker
            currentDistance = nil
            phase = .reading
            await read(marker)
            finishInteraction()
        }
    }

    /// Plays a sample sentence through the car, for trying voices in Settings.
    func playVoiceSample() {
        guard phase == .watching || phase == .notDriving else { return }
        activeTask = Task {
            beginAudio(.speaking)
            applyVoiceSettings()
            await speech.speak("Historic marker about half a mile ahead: The Old Stone Mill. Would you like me to read it?")
            if !isDriving { audio.end() }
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
        stopRequested = true // in case it is still downloading the text
        speech.stop()
    }

    private func runOffer(_ marker: Marker, distance: CLLocationDistance?) async {
        buttonAnswer = nil
        currentMarker = marker
        currentDistance = distance
        phase = .asking
        // Start downloading the full text now, so it's ready if the answer is yes.
        markers.prefetchInscription(for: marker)
        beginAudio(.speaking)
        applyVoiceSettings()

        let whereText = distance.map { Geo.spokenDistance($0) } ?? "nearby"
        await speech.speak("Historic marker \(whereText): \(marker.title). Would you like me to read it?")
        guard !Task.isCancelled else { return }

        let answer: VoiceAnswerListener.Answer
        if let pressed = buttonAnswer {
            answer = pressed
        } else {
            phase = .listening
            if settings.listenForVoiceAnswer && VoiceAnswerListener.isAuthorized {
                beginAudio(.listening)
            }
            answer = await waitForAnswer()
        }
        guard !Task.isCancelled else { return }

        if answer == .yes {
            phase = .reading
            await read(marker)
        }
        finishInteraction()
    }

    /// Reads the whole marker, getting the inscription from HMdb.org first if needed.
    private func read(_ marker: Marker) async {
        stopRequested = false
        beginAudio(.speaking)
        applyVoiceSettings()
        let full = await markers.withInscription(marker)
        guard !Task.isCancelled else { return }
        currentMarker = full
        history.record(full)
        var text = full.readAloudText
        if full.inscription.isEmpty && !full.isDemo {
            text += " The full inscription isn't on the phone yet, and it couldn't be downloaded right now."
        }
        guard !stopRequested else { return }
        await speech.speak(text)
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
        audio.end()
        // Check right away in case another marker is already in range.
        if isDriving, let lastLocation { handle(lastLocation) }
    }

    // MARK: Audio

    private func applyVoiceSettings() {
        speech.voiceIdentifier = settings.voiceIdentifier
        speech.rate = settings.speechRate
    }

    private func beginAudio(_ use: CarAudio.Use) {
        audio.begin(use, route: settings.carAudioRoute, pauseOthers: settings.pauseOtherAudio)
    }
}
