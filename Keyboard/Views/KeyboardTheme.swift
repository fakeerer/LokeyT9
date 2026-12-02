//
//  KeyboardTheme.swift
//  LokeyT9 Keyboard
//
//  Apple 官方键盘的视觉参数。
//  所有数值按 iOS 17 系统键盘实测比例设定，保证「视觉 1:1」。
//
//  关键比例（iPhone 竖屏，宽 390pt）：
//      候选栏高度        44pt
//      九宫格区域高度     224pt（4 行）
//      底部功能行         52pt
//      键盘总高          320pt（含安全区）
//      按键间距           6pt
//      按键圆角           5pt（普通键）/ 8pt（功能键）
//

import UIKit

public struct KeyboardTheme {

    // MARK: - 尺寸

    /// 候选栏高度
    public static let candidateBarHeight: CGFloat = 44

    /// 按键间距
    public static let keySpacing: CGFloat = 6

    /// 键盘左右边距
    public static let keyboardPadding: CGFloat = 3

    /// 按键圆角
    public static let keyCornerRadius: CGFloat = 5
    public static let functionKeyCornerRadius: CGFloat = 8

    /// 九宫格每行高度（原生九键约 54pt）
    public static let gridRowHeight: CGFloat = 54

    /// 底部功能行高度（原生九键约 46pt）
    public static let bottomRowHeight: CGFloat = 46

    /// 键盘内容区总高度（不含安全区）
    public static var totalHeight: CGFloat {
        candidateBarHeight + gridRowHeight * 3 + bottomRowHeight
            + keySpacing * 3 + 10
    }

    // MARK: - 颜色

    /// 普通字母键背景
    public static func letterKeyBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.42, green: 0.42, blue: 0.44, alpha: 1.0)   // #6B6B70
        default:
            return .white
        }
    }

    /// 功能键背景（删除、回车、数字/符号切换）
    public static func functionKeyBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.26, green: 0.26, blue: 0.28, alpha: 1.0)   // #424247
        default:
            return UIColor(red: 0.68, green: 0.69, blue: 0.71, alpha: 1.0)   // #ADAFB5
        }
    }

    /// 键盘底色
    public static func keyboardBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1.0)   // #1C1C1E
        default:
            return UIColor(red: 0.82, green: 0.83, blue: 0.85, alpha: 1.0)   // #D1D3D9
        }
    }

    /// 候选栏背景
    public static func candidateBarBackground(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 1.0)
        default:
            return UIColor(red: 0.89, green: 0.90, blue: 0.91, alpha: 1.0)
        }
    }

    /// 按键文字颜色
    public static func keyTitleColor(for style: UIUserInterfaceStyle) -> UIColor {
        style == .dark ? .white : .black
    }

    /// 按键按下时的背景（高亮）
    public static func keyHighlight(for style: UIUserInterfaceStyle) -> UIColor {
        switch style {
        case .dark:
            return UIColor(white: 0.62, alpha: 1.0)
        default:
            return UIColor(white: 0.80, alpha: 1.0)
        }
    }

    // MARK: - 字体

    public static let letterFontSize: CGFloat = 24
    public static let digitFontSize: CGFloat = 11
    public static let candidateFontSize: CGFloat = 20
    public static let functionFontSize: CGFloat = 16

    // MARK: - 动画

    public static let keyPressDuration: TimeInterval = 0.06
}
