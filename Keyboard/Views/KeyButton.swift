//
//  KeyButton.swift
//  LokeyT9 Keyboard
//
//  单个按键。
//  Apple 键盘的按键特点：
//    - 主字母居中，数字小字在键帽顶部中间或右上
//    - 按下时背景变亮 + 轻微缩放
//    - 圆角 5pt，无边框，无阴影
//    - 触摸反馈区比视觉区略大（外扩 1-2pt）
//

import UIKit

public final class KeyButton: UIControl {

    public enum Style {
        case letter     // 普通字母/数字键（白底）
        case function   // 功能键（灰底，如删除、回车）
        case accent     // 回车键（蓝底）
    }

    // MARK: - 子视图

    private let titleLabel = UILabel()
    private let digitLabel = UILabel()
    private let iconView = UIImageView()

    // MARK: - 状态

    private var currentStyle: Style = .letter
    private var touchExpandedInsets = UIEdgeInsets(top: -2, left: -2, bottom: -2, right: -2)

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        layer.cornerRadius = KeyboardTheme.keyCornerRadius
        layer.masksToBounds = false

        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        digitLabel.textAlignment = .center
        digitLabel.translatesAutoresizingMaskIntoConstraints = false
        digitLabel.font = .systemFont(ofSize: KeyboardTheme.digitFontSize, weight: .regular)
        addSubview(digitLabel)

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 2),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -2),

            digitLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            digitLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),

            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),
        ])
        digitLabel.isHidden = true
        iconView.isHidden = true

        isAccessibilityElement = true
    }

    // MARK: - 配置

    public func configure(letter: String, digit: String?, style: Style, appearance: UIUserInterfaceStyle) {
        currentStyle = style
        applyAppearance(appearance)

        titleLabel.isHidden = false
        iconView.isHidden = true
        titleLabel.text = letter
        titleLabel.font = .systemFont(
            ofSize: KeyboardTheme.letterFontSize,
            weight: style == .letter ? .regular : .regular
        )
        titleLabel.textColor = KeyboardTheme.keyTitleColor(for: appearance)
        layer.cornerRadius = (style == .letter)
            ? KeyboardTheme.keyCornerRadius
            : KeyboardTheme.functionKeyCornerRadius

        if let d = digit, style == .letter {
            digitLabel.isHidden = false
            digitLabel.text = d
            digitLabel.textColor = KeyboardTheme.keyTitleColor(for: appearance).withAlphaComponent(0.55)
        } else {
            digitLabel.isHidden = true
        }
        accessibilityLabel = letter
    }

    public func configure(symbol: UIImage?, style: Style, appearance: UIUserInterfaceStyle) {
        currentStyle = style
        applyAppearance(appearance)

        titleLabel.isHidden = true
        digitLabel.isHidden = true
        iconView.isHidden = false
        iconView.image = symbol?.withRenderingMode(.alwaysTemplate)
        iconView.tintColor = KeyboardTheme.keyTitleColor(for: appearance)
        layer.cornerRadius = KeyboardTheme.functionKeyCornerRadius
        accessibilityLabel = nil
    }

    public func configure(text: String, style: Style, appearance: UIUserInterfaceStyle) {
        currentStyle = style
        applyAppearance(appearance)

        titleLabel.isHidden = false
        digitLabel.isHidden = true
        iconView.isHidden = true
        titleLabel.text = text
        titleLabel.font = .systemFont(ofSize: KeyboardTheme.functionFontSize, weight: .regular)
        titleLabel.textColor = (style == .accent) ? .white : KeyboardTheme.keyTitleColor(for: appearance)
        layer.cornerRadius = KeyboardTheme.functionKeyCornerRadius
        accessibilityLabel = text
    }

    private func applyAppearance(_ appearance: UIUserInterfaceStyle) {
        switch currentStyle {
        case .letter:
            backgroundColor = KeyboardTheme.letterKeyBackground(for: appearance)
        case .function:
            backgroundColor = KeyboardTheme.functionKeyBackground(for: appearance)
        case .accent:
            backgroundColor = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
        }
    }

    func setAppearance(_ appearance: UIUserInterfaceStyle) {
        if currentStyle == .accent {
            backgroundColor = UIColor(red: 0.0, green: 0.48, blue: 1.0, alpha: 1.0)
            return
        }
        backgroundColor = (currentStyle == .letter)
            ? KeyboardTheme.letterKeyBackground(for: appearance)
            : KeyboardTheme.functionKeyBackground(for: appearance)
        titleLabel.textColor = KeyboardTheme.keyTitleColor(for: appearance)
        iconView.tintColor = KeyboardTheme.keyTitleColor(for: appearance)
        digitLabel.textColor = KeyboardTheme.keyTitleColor(for: appearance).withAlphaComponent(0.55)
    }

    // MARK: - 按压反馈

    public override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: KeyboardTheme.keyPressDuration) {
                if self.isHighlighted {
                    let appearance = self.traitCollection.userInterfaceStyle
                    if self.currentStyle == .accent {
                        self.backgroundColor = UIColor(red: 0.0, green: 0.40, blue: 0.87, alpha: 1.0)
                    } else {
                        self.backgroundColor = KeyboardTheme.keyHighlight(for: appearance)
                    }
                    self.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
                } else {
                    self.setAppearance(self.traitCollection.userInterfaceStyle)
                    self.transform = .identity
                }
            }
        }
    }

    /// 扩大触摸响应区
    public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let expanded = bounds.inset(by: touchExpandedInsets)
        return expanded.contains(point)
    }

    // MARK: - 触觉反馈

    private lazy var haptics = Haptics()

    func setHapticsEnabled(_ enabled: Bool, strength: Float) {
        hapticsEnabled = enabled
        haptics.updateStrength(strength)
    }

    private var hapticsEnabled = true

    public override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        if hapticsEnabled { haptics.tap() }
    }
}
