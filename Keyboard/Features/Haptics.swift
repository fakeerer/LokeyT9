//
//  Haptics.swift
//  LokeyT9 Keyboard
//
//  震动反馈。用 CoreHaptics 做可调强度的点按反馈，
//  老设备回退到 UIImpactFeedbackGenerator。
//

import UIKit
import CoreHaptics

public final class Haptics {

    private var engine: CHHapticEngine?
    private var supportsHaptics: Bool = false
    private let impactLight = UIImpactFeedbackGenerator(style: .light)
    private let impactMedium = UIImpactFeedbackGenerator(style: .medium)
    private var strength: Float = 0.6

    public init() {
        let capabilities = CHHapticEngine.capabilitiesForHardware()
        supportsHaptics = capabilities.supportsHaptics
        if supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            try? engine?.start()
        }
        impactLight.prepare()
        impactMedium.prepare()
    }

    public func updateStrength(_ value: Float) {
        strength = max(0, min(1, value))
    }

    /// 普通按键
    public func tap() {
        play(intensity: strength * 0.7, sharpness: 0.5)
    }

    /// 删除键（略重）
    public func delete() {
        play(intensity: strength * 0.9, sharpness: 0.7)
    }

    /// 候选选择（很轻）
    public func candidate() {
        play(intensity: strength * 0.4, sharpness: 0.3)
    }

    private func play(intensity: Float, sharpness: Float) {
        guard supportsHaptics, let engine = engine else {
            // 回退
            if intensity > 0.7 {
                impactMedium.impactOccurred(intensity: CGFloat(intensity))
            } else {
                impactLight.impactOccurred(intensity: CGFloat(intensity))
            }
            return
        }

        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: 0
        )

        do {
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {
            // 静默失败，不影响输入
        }
    }

    public func restart() {
        try? engine?.start()
    }

    /// 功能 8：调参时即时试听。
    /// 设置页拖动强度滑杆，每格都调一次它，用户当场就能感受到差别。
    public func preview(strength value: Float) {
        let old = strength
        strength = max(0, min(1, value))
        play(intensity: strength * 0.8, sharpness: 0.5)
        strength = old
    }
}
