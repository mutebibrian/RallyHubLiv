import Foundation
import AVFoundation
import AudioToolbox
import UIKit
import UserNotifications

/// Loud two-tone alarm with vibration for hazard alerts from other cars.
/// Plays even with the ring/silent switch on, and posts a notification when
/// the app is in the background.
@MainActor
final class AlarmPlayer {
    static let shared = AlarmPlayer()

    private var player: AVAudioPlayer?
    private var vibrateTimer: Timer?
    private var stopWork: DispatchWorkItem?

    /// Asks once for permission to show alert notifications.
    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Sounds the alarm and vibrates until `stop()` or `seconds` have passed.
    func start(title: String, body: String, seconds: TimeInterval = 20) {
        stop()

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        if let p = try? AVAudioPlayer(data: Self.alarmWav) {
            p.numberOfLoops = -1
            p.volume = 1
            p.play()
            player = p
        }

        vibrate()
        vibrateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in AlarmPlayer.shared.vibrate() }
        }

        if UIApplication.shared.applicationState != .active {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            UNUserNotificationCenter.current().add(
                UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            )
        }

        let work = DispatchWorkItem { Task { @MainActor in AlarmPlayer.shared.stop() } }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func stop() {
        player?.stop()
        player = nil
        vibrateTimer?.invalidate()
        vibrateTimer = nil
        stopWork?.cancel()
        stopWork = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Short attention beep + buzz (used for non-hazard signals and countdowns).
    func chirp() {
        AudioServicesPlaySystemSound(1057)
        vibrate()
    }

    private func vibrate() {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    /// 1.2 s of alternating 1000 Hz / 750 Hz tones as a 16-bit mono WAV, generated once.
    private static let alarmWav: Data = {
        let rate = 22_050
        var samples = [Int16]()
        for (freq, dur) in [(1000.0, 0.3), (750.0, 0.3), (1000.0, 0.3), (750.0, 0.3)] {
            let n = Int(Double(rate) * dur)
            for i in 0..<n {
                let env = min(1.0, Double(min(i, n - i)) / 200.0)   // soften clicks
                let v = sin(2 * .pi * freq * Double(i) / Double(rate)) * 0.9 * env
                samples.append(Int16(v * Double(Int16.max)))
            }
        }
        var data = Data()
        func put32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func put16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        let byteCount = UInt32(samples.count * 2)
        data.append("RIFF".data(using: .ascii)!); put32(36 + byteCount)
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!); put32(16); put16(1); put16(1)
        put32(UInt32(rate)); put32(UInt32(rate * 2)); put16(2); put16(16)
        data.append("data".data(using: .ascii)!); put32(byteCount)
        samples.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }()
}
