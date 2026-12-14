//
//  KeyboardViewController.swift
//  LokeyT9 Keyboard
//
//  ⚠️ 这是极简诊断版本。
//
//  目的：排除一切可能因素，确认键盘扩展能否被 iOS 正常加载。
//
//  背景：完整版本在真机上「选中后弹回原键盘」，且没有任何日志，
//  说明 viewDidLoad 都没进，问题在扩展加载阶段而非代码逻辑。
//
//  这个版本只做三件事：
//    1. 不碰 App Group、不碰 SQLite、不碰 6MB 词库
//    2. 不加载任何自定义视图（T9GridView / QWERTYKeyboardView / EmojiKeyboardView）
//    3. 只放原生 UILabel 和 UIButton，viewDidLoad 第一行就写日志
//
//  如果这个版本能显示 → 问题在某个自定义视图或依赖初始化
//  如果这个版本也弹回 → 问题在签名/扩展注册，与代码无关
//

import UIKit
import os

/// 统一日志通道：subsystem 固定，方便在设备上用
///   pymobiledevice3 syslog live | grep com.lokeyt9.diag
/// 过滤。写在文件里的日志只有扩展自己的沙盒能读，宿主 App 读不到，
/// 所以真正的读取通道必须是统一日志。
private let diag = Logger(subsystem: "com.lokeyt9.diag", category: "keyboard")

public final class KeyboardViewController: UIInputViewController {

    private let statusLabel = UILabel()

    public override func viewDidLoad() {
        super.viewDidLoad()

        // 第一行就记日志：能写出来说明扩展确实启动了
        writeDiag("A:viewDidLoad.enter")

        view.backgroundColor = .systemGray5

        // 键盘高度：UIInputViewController 的 view 没有固有高度，
        // 只给 centerX/centerY 约束时系统可能按 0 高度布局。
        let heightLock = view.heightAnchor.constraint(equalToConstant: 260)
        heightLock.priority = .defaultHigh
        heightLock.isActive = true

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.text = "LOKEY-T9 已启动"
        statusLabel.font = .systemFont(ofSize: 18, weight: .medium)
        statusLabel.textColor = .label
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        view.addSubview(statusLabel)

        NSLayoutConstraint.activate([
            statusLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])

        // 一行能打字的按钮，验证文本上屏通路
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(row)

        for title in ["测试", "空格", "⌫"] {
            let b = UIButton(type: .system)
            b.setTitle(title, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 20)
            b.backgroundColor = .systemBackground
            b.layer.cornerRadius = 8
            b.addAction(UIAction { [weak self] _ in
                guard let self = self else { return }
                switch title {
                case "测试": self.textDocumentProxy.insertText("测试成功")
                case "空格": self.textDocumentProxy.insertText(" ")
                default:     self.textDocumentProxy.deleteBackward()
                }
            }, for: .touchUpInside)
            row.addArrangedSubview(b)
        }

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            row.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            row.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            row.heightAnchor.constraint(equalToConstant: 44),
        ])

        writeDiag("B:viewDidLoad.done")
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        writeDiag("C:viewWillAppear")
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        writeDiag("D:viewDidAppear 扩展显示成功")
    }

    /// 诊断写入：统一日志 + 沙盒文件双通道
    private func writeDiag(_ s: String) {
        NSLog("[LokeyT9-DIAG] %@", s)
        diag.notice("\(s, privacy: .public)")

        let fm = FileManager.default
        // 有 App Group 就写共享容器（宿主 App 可读），否则落沙盒 Documents
        let dir = fm.containerURL(forSecurityApplicationGroupIdentifier: KeyboardSettings.Keys.appGroupID)
            ?? fm.urls(for: .documentDirectory, in: .userDomainMask).first
        guard let dir else { return }
        let url = dir.appendingPathComponent("diag.log")
        let line = "\(Date().timeIntervalSince1970) \(s)\n"
        guard let data = line.data(using: .utf8) else { return }

        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            h.seekToEndOfFile()
            h.write(data)
            try? h.synchronize()
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}
