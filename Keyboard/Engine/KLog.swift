//
//  KLog.swift
//  LokeyT9 Keyboard
//
//  启动诊断日志。
//
//  背景：键盘扩展在真机上「选中后弹回原键盘」，且拿不到崩溃日志。
//  这种情况下需要知道扩展到底执行到了哪一步。
//  os_log 在扩展被 SIGKILL 时常常来不及落盘，
//  因此这里用「打开-追加-关闭-同步」的方式直接写文件，
//  每次调用都立即落盘，保证进程被杀后日志仍在。
//
//  日志位置：App Group 共享容器 / KeyboardStartup.log
//  宿主 App 可在「设置」页里读出并显示，便于在设备上直接查看。
//

import Foundation

enum KLog {

    /// 写一条带时间戳的记录，立即落盘
    static func mark(_ tag: String) {
        let line = "\(timestamp()) \(tag)\n"

        // 同时输出到系统日志，接 Xcode 时也能看到
        NSLog("[LokeyT9] %@", tag)

        guard let url = logURL else { return }
        guard let data = line.data(using: .utf8) else { return }

        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            handle.seekToEndOfFile()
            handle.write(data)
            // 强制同步，避免进程被杀导致缓冲区丢失
            try? handle.synchronize()
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// 清空日志（每次启动时可选择调用）
    static func reset() {
        guard let url = logURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// 读出全部日志
    static func read() -> String {
        guard let url = logURL,
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "（无日志文件）"
        }
        return text
    }

    /// 日志文件位置：优先 App Group，回退到临时目录
    private static var logURL: URL? {
        let base: URL?
        if let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: KeyboardSettings.Keys.appGroupID) {
            base = container
        } else {
            base = FileManager.default.temporaryDirectory
        }
        return base?.appendingPathComponent("KeyboardStartup.log")
    }

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f.string(from: Date())
    }
}
