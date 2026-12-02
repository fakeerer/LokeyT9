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

    // MARK: - 全键盘样式
    //
    // 参考图的关键视觉差异：
    //   · 大圆角 17pt（九键是 5pt）
    //   · 中灰键帽 + 深色底盘
    //   · 字号更大，居中
    // 这里用 qwertyStyle 开关切换，不影响九键外观。

    var qwertyStyle = false {
        didSet {
            guard qwertyStyle != oldValue else { return }
            layer.cornerRadius = qwertyStyle ? 17 : KeyboardTheme.keyCornerRadius
        }
    }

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
                    } else if self.qwertyStyle {
                        // 全键盘用苹果官方高亮色
                        self.backgroundColor = QWERTYTheme.highlight(for: appearance)
                    } else {
                        self.backgroundColor = KeyboardTheme.keyHighlight(for: appearance)
                    }
                    // 苹果键帽按下是「回弹感」，不缩放，只变亮
                    if !self.qwertyStyle {
                        self.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
                    }
                } else {
                    if self.qwertyStyle {
                        self.setQWERTYAppearance(self.traitCollection.userInterfaceStyle)
                    } else {
                        self.setAppearance(self.traitCollection.userInterfaceStyle)
                    }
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
        touchStartPoint = touches.first?.location(in: self)
        slideTriggered = false
        if hapticsEnabled { haptics.tap() }
    }

    // MARK: - 功能 6：上滑出数字
    //
    // 九键的每个字母键，向上滑动即可输入该键对应的数字（与原生一致）。
    // 实现方式：记录按下点，手指移动超过阈值且方向向上 → 触发 onSlideUp，
    // 然后取消本次点击，避免同时输入字母。

    /// 上滑触发回调（参数为该键对应的数字/备用字符）
    public var onSlideUp: (() -> Void)?

    /// 上滑判定阈值（pt）
    private let slideThreshold: CGFloat = 22

    /// 按下时的起点
    private var touchStartPoint: CGPoint?
    /// 本次触摸是否已经被判定为上滑
    private var slideTriggered = false
    /// 是否启用上滑
    private var slideEnabled = false

    func setSlideNumbersEnabled(_ enabled: Bool) {
        slideEnabled = enabled
    }

    public override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesMoved(touches, with: event)
        guard slideEnabled, let touch = touches.first else { return }
        guard let start = touchStartPoint else {
            touchStartPoint = touch.location(in: self)
            return
        }
        // 只认第一次触发
        guard !slideTriggered else { return }

        let now = touch.location(in: self)
        let dy = start.y - now.y      // 向上为正
        let dx = abs(start.x - now.x)

        // 竖直位移足够大，且明显比横向大 → 判定为上滑
        if dy > slideThreshold && dy > dx * 1.2 {
            slideTriggered = true
            // 视觉反馈：轻微上移
            UIView.animate(withDuration: 0.08) {
                self.transform = CGAffineTransform(translationX: 0, y: -4)
            }
            if hapticsEnabled { haptics.tap() }
            onSlideUp?()
        }
    }

    public override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        touchStartPoint = nil
        if slideTriggered {
            // 这次触摸已经被上滑消费：撤销视觉位移。
            // 注意：slideTriggered 保持 true，让随后的 endTracking 知道要拦掉 touchUpInside，
            // 由 endTracking 负责复位，否则会出现「既上滑出数字又输入字母」。
            UIView.animate(withDuration: 0.08) {
                self.transform = .identity
            }
            isHighlighted = false
        }
    }

    public override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        touchStartPoint = nil
        slideTriggered = false
        transform = .identity
        isHighlighted = false
    }

    /// 上滑已被消费时，不再派发 .touchUpInside
    public override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        if slideTriggered {
            // 复位状态，且不调用 super，避免触发 touchUpInside
            slideTriggered = false
            touchStartPoint = nil
            isHighlighted = false
            return
        }
        super.endTracking(touch, with: event)
    }

    // MARK: - 全键盘样式：对外接口

    /// 设置纯文字（全键盘用）
    func setQWERTYTitle(_ text: String, fontSize: CGFloat) {
        titleLabel.isHidden = false
        digitLabel.isHidden = true
        iconView.isHidden = true
        titleLabel.text = text
        titleLabel.font = .systemFont(ofSize: fontSize, weight: .regular)
        accessibilityLabel = text
    }

    /// 设置图标（全键盘用）
    func setQWERTYIcon(_ image: UIImage?) {
        titleLabel.isHidden = true
        digitLabel.isHidden = true
        iconView.isHidden = false
        iconView.image = image?.withRenderingMode(.alwaysTemplate)
        iconView.image = image
    }

    /// 应用全键盘配色（苹果官方键盘白/夜双套）
    func setQWERTYAppearance(_ style: UIUserInterfaceStyle) {
        // 全键盘下区分「字母/数字键」与「功能键」两类底色
        let isFunction: Bool
        switch currentStyle {
        case .function, .accent: isFunction = true
        case .letter: isFunction = false
        }

        backgroundColor = isFunction
            ? QWERTYTheme.functionKeyBackground(for: style)
            : QWERTYTheme.keyBackground(for: style)

        let color = QWERTYTheme.title(for: style)
        titleLabel.textColor = color
        iconView.tintColor = color
        digitLabel.textColor = color.withAlphaComponent(0.55)
        layer.cornerRadius = 17
    }

    /// 设置是否为功能键（供全键盘判断底色）
    func setQWERTYStyleRole(function: Bool) {
        currentStyle = function ? .function : .letter
    }
}
