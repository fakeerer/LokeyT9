//
//  KeySound.swift
//  LokeyT9 Keyboard
//
//  按键音效（功能 7）。
//
//  实现说明：
//    键盘扩展里不能直接播 AudioServicesPlaySystemSound 的键盘音（那是系统私有的），
//    但可以用 AudioServicesPlaySystemSound 的 1104/1105 编号 —— 这是苹果公开的
//    "Tock"/"Tock" 键盘点击音，任何 App 都能调。
//
//    为了更贴近原生手感，同时提供 AVAudioPlayer 路径播放我们自己合成的短促音，
//    这样音量可调（功能 7 需要「可调」，系统音不能调音量）。
//
//  两条路径：
//    · systemClick()   —— 系统 Tock，零延迟、手感最像原生
//    · playTick()      —— 自合成正弦短音，音量可控
//
//  默认走系统音，只有在用户调过音量后才走自合成路径。
//

import UIKit
import AudioToolbox
import AVFoundation

public final class KeySound {

    public static let shared = KeySound()

    private var player: AVAudioPlayer?
    private var audioData: Data?
    private var enabled = false
    private var volume: Float = 0.5
    private var useSynth = false

    private init() {}

    /// 配置
    /// - Parameters:
    ///   - enabled: 是否开启
    ///   - volume: 0...1，用于自合成音；等于 0.5 时视为「未调过」，走系统音
    public func configure(enabled: Bool, volume: Float) {
        self.enabled = enabled
        self.volume = max(0, min(1, volume))
        // 音量明显偏离默认值时才启用自合成（可调音量）
        useSynth = abs(self.volume - 0.5) > 0.05
        if useSynth && audioData == nil {
            audioData = Self.makeTickWav(volume: self.volume)
        }
        if useSynth, let data = audioData {
            player = try? AVAudioPlayer(data: data)
            player?.prepareToPlay()
        }
    }

    /// 按键音
    public func tap() {
        guard enabled else { return }
        if useSynth, let p = player {
            p.volume = volume
            p.currentTime = 0
            p.play()
        } else {
            // 1104 = Tock，苹果公开的键盘音
            AudioServicesPlaySystemSound(1104)
        }
    }

    /// 功能 8 的同类：设置页试听
    public func preview(volume: Float) {
        let v = max(0, min(1, volume))
        if let data = Self.makeTickWav(volume: v), let p = try? AVAudioPlayer(data: data) {
            p.volume = v
            p.play()
        }
    }

    // MARK: - 合成短促点击音

    /// 生成 12ms 的短促正弦波（带衰减包络），听起来接近键盘"哒"的一声
    private static func makeTickWav(volume: Float) -> Data? {
        let sampleRate = 44100.0
        let duration = 0.012
        let freq = 2400.0
        let count = Int(sampleRate * duration)
        guard count > 0 else { return nil }

        var samples = [Int16]()
        samples.reserveCapacity(count)
        for i in 0..<count {
            let t = Double(i) / sampleRate
            // 指数衰减包络
            let envelope = exp(-t * 320.0)
            let value = sin(2.0 * Double.pi * freq * t) * envelope
            let scaled = Int16(max(-1, min(1, value)) * 32767.0 * 0.6)
            samples.append(scaled)
        }

        return wavContainer(samples: samples, sampleRate: Int(sampleRate))
    }

    /// 手工拼一个 16-bit 单声道 PCM WAV
    private static func wavContainer(samples: [Int16], sampleRate: Int) -> Data {
        var data = Data()
        func appendUInt32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendUInt16(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        let bytesPerSample = 2
        let chunkSize = samples.count * bytesPerSample

        data.append(contentsOf: Array("RIFF".utf8))
        appendUInt32(UInt32(36 + chunkSize))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendUInt32(16)                              // subchunk1 size
        appendUInt16(1)                               // PCM
        appendUInt16(1)                               // mono
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * bytesPerSample))
        appendUInt16(UInt16(bytesPerSample))
        appendUInt16(16)                              // bits per sample
        data.append(contentsOf: Array("data".utf8))
        appendUInt32(UInt32(chunkSize))

        for s in samples {
            var le = s.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        return data
    }
}
