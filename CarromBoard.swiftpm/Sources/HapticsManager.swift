import CoreHaptics
import AVFoundation
import UIKit

/// Manages haptic feedback and sound effects for the Carrom game
class HapticsManager {

    // MARK: - Singleton
    static let shared = HapticsManager()

    // MARK: - Properties
    private var hapticEngine: CHHapticEngine?
    private var audioPlayers: [String: AVAudioPlayer] = [:]

    // MARK: - Initialization
    private init() {
        setupHaptics()
        setupAudio()
    }

    // MARK: - Haptics Setup

    private func setupHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            return
        }

        do {
            hapticEngine = try CHHapticEngine()
            try hapticEngine?.start()

            // Handle engine reset
            hapticEngine?.resetHandler = { [weak self] in
                do {
                    try self?.hapticEngine?.start()
                } catch {
                    print("Failed to restart haptic engine: \(error)")
                }
            }
        } catch {
            print("Failed to create haptic engine: \(error)")
        }
    }

    // MARK: - Audio Setup

    private func setupAudio() {
        // Setup audio session
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Failed to setup audio session: \(error)")
        }
    }

    // MARK: - Haptic Events

    /// Play haptic feedback for flicking the striker
    func playFlickHaptic() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }

        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.7)
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: 0)

        playHapticPattern([event])

        // Also trigger system haptic as fallback
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }

    /// Play haptic feedback for coin collision
    func playHitHaptic(intensity: Float = 0.5) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            return
        }

        let hapticIntensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity)
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [hapticIntensity, sharpness], relativeTime: 0)

        playHapticPattern([event])
    }

    /// Play haptic feedback for pocketing a coin
    func playPocketHaptic() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            return
        }

        var events: [CHHapticEvent] = []

        // Strong initial hit
        let intensity1 = CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0)
        let sharpness1 = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)
        events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [intensity1, sharpness1], relativeTime: 0))

        // Followed by softer continuation
        let intensity2 = CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5)
        let sharpness2 = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
        events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [intensity2, sharpness2], relativeTime: 0.1))

        playHapticPattern(events)
    }

    /// Play haptic feedback for a foul
    func playFoulHaptic() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
            return
        }

        var events: [CHHapticEvent] = []

        // Two quick error pulses
        let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.4)
        let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.9)

        events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: 0))
        events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: 0.15))

        playHapticPattern(events)
    }

    /// Play haptic feedback for game win
    func playWinHaptic() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            return
        }

        var events: [CHHapticEvent] = []

        // Celebratory pattern
        for i in 0..<5 {
            let intensity = CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(i) * 0.2 + 0.2)
            let sharpness = CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.5)
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [intensity, sharpness], relativeTime: TimeInterval(i) * 0.1))
        }

        playHapticPattern(events)
    }

    private func playHapticPattern(_ events: [CHHapticEvent]) {
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try hapticEngine?.makePlayer(with: pattern)
            try player?.start(atTime: CHHapticTimeImmediate)
        } catch {
            print("Failed to play haptic pattern: \(error)")
        }
    }

    // MARK: - Sound Effects

    /// Play flick sound
    func playFlickSound() {
        playSystemSound(1104)  // Short tap sound
    }

    /// Play collision sound
    func playCollisionSound(intensity: Float = 0.5) {
        playSystemSound(1105)  // Click sound
    }

    /// Play pocket sound
    func playPocketSound() {
        playSystemSound(1025)  // Success sound
    }

    /// Play foul sound
    func playFoulSound() {
        playSystemSound(1053)  // Error sound
    }

    /// Play game win sound
    func playWinSound() {
        playSystemSound(1335)  // Fanfare-like sound
    }

    private func playSystemSound(_ soundID: SystemSoundID) {
        AudioServicesPlaySystemSound(soundID)
    }

    // MARK: - Combined Feedback

    /// Play combined haptic and sound for flicking
    func playFlickFeedback() {
        playFlickHaptic()
        playFlickSound()
    }

    /// Play combined haptic and sound for collision
    func playHitFeedback(intensity: Float = 0.5) {
        playHitHaptic(intensity: intensity)
        playCollisionSound(intensity: intensity)
    }

    /// Play combined haptic and sound for pocketing
    func playPocketFeedback() {
        playPocketHaptic()
        playPocketSound()
    }

    /// Play combined haptic and sound for foul
    func playFoulFeedback() {
        playFoulHaptic()
        playFoulSound()
    }

    /// Play combined haptic and sound for winning
    func playWinFeedback() {
        playWinHaptic()
        playWinSound()
    }

    // MARK: - Selection Feedback

    /// Light haptic for UI selection
    func playSelectionFeedback() {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
    }
}
