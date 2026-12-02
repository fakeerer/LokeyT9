#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
生成 EmojiData.swift —— 表情面板的分类数据。

不把 emoji 字符直接写进源码，而是用码位区间 + 分类表生成，
理由：
  1. 避免源码文件里堆几万个非 ASCII 字符
  2. 码位区间可读性更好，也方便后续增删
  3. 生成结果就是标准 Unicode，iOS 用系统字体渲染即为苹果官方表情
"""

import os

OUT = os.path.join(os.path.dirname(__file__), "..", "Keyboard", "Views", "EmojiData.swift")

def rng(a, b):
    """闭区间码位转字符列表"""
    return [chr(c) for c in range(a, b + 1)]

# ── 分类数据 ─────────────────────────────────────────────
# 每项: (Swift 变量名, 码位列表)
# 只收 iOS 能正常渲染的常用区段

CATEGORIES = []

# 笑脸与情绪
smileys = []
smileys += rng(0x1F600, 0x1F64F)   # Emoticons
smileys += rng(0x1F910, 0x1F92F)   # Supplemental Symbols
smileys += rng(0x1F970, 0x1F976)
smileys += [chr(c) for c in (0x2764, 0x1F494, 0x1F495, 0x1F49E, 0x1F4AF)]
smileys += ["\U0001F9D0", "\U0001F9E0", "\U0001F440", "\U0001F441"]
CATEGORIES.append(("smileys", smileys))

# 人物与手势
people = []
people += rng(0x1F464, 0x1F46B)
people += rng(0x1F46E, 0x1F487)
people += rng(0x1F44A, 0x1F450)   # 手势
people += rng(0x1F590, 0x1F596)
people += rng(0x1F918, 0x1F91F)
people += rng(0x1F930, 0x1F93A)
people += rng(0x1F9B5, 0x1F9B8)
CATEGORIES.append(("people", people))

# 动物与自然
animals = []
animals += rng(0x1F400, 0x1F43E)   # 动物
animals += rng(0x1F980, 0x1F997)
animals += rng(0x1F330, 0x1F343)   # 植物
animals += rng(0x1F340, 0x1F34F)
CATEGORIES.append(("animals", animals))

# 食物与饮品
food = []
food += rng(0x1F345, 0x1F37F)
food += rng(0x1F950, 0x1F96F)
food += rng(0x1F9C0, 0x1F9CB)
food += [chr(c) for c in (0x2615, 0x1F37A, 0x1F37B, 0x1F377)]
CATEGORIES.append(("food", food))

# 活动
activity = []
activity += rng(0x1F3A0, 0x1F3C4)
activity += rng(0x1F3C5, 0x1F3CA)
activity += rng(0x1F3CB, 0x1F3D3)
activity += rng(0x1F3D4, 0x1F3F0)
activity += rng(0x1F3F3, 0x1F3F5)
activity += rng(0x1F3F7, 0x1F3FA)
CATEGORIES.append(("activity", activity))

# 旅行与地点
travel = []
travel += rng(0x1F680, 0x1F6A4)
travel += rng(0x1F6A5, 0x1F6B6)
travel += rng(0x1F6B7, 0x1F6C5)
travel += rng(0x1F30D, 0x1F32C)   # 天体
travel += rng(0x1F5FA, 0x1F5FF)
CATEGORIES.append(("travel", travel))

# 物品
objects = []
objects += rng(0x1F4A1, 0x1F4FF)
objects += rng(0x1F500, 0x1F53D)
objects += rng(0x1F550, 0x1F567)   # 时钟
objects += rng(0x1F5A5, 0x1F5C4)
objects += rng(0x1F4E0, 0x1F4F0)
CATEGORIES.append(("objects", objects))

# 符号
symbols = []
symbols += rng(0x2600, 0x26FF)
symbols += rng(0x2700, 0x27BF)
symbols += rng(0x2B00, 0x2B55)
symbols += rng(0x1F500, 0x1F52F)
CATEGORIES.append(("symbols", symbols))

# 旗帜
flags = []
flags += rng(0x1F1E6, 0x1F1FF)   # 区域指示符（单独渲染为字母）
flags += ["\U0001F3C1", "\U0001F3F3", "\U0001F3F4", "\U0001F6A9"]
CATEGORIES.append(("flags", flags))

# ── 生成 Swift ───────────────────────────────────────────

HEADER = """//
//  EmojiData.swift
//  LokeyT9 Keyboard
//
//  自动生成，勿手工编辑。生成脚本：tools/gen_emoji_data.py
//
//  数据来源：Unicode 标准码位区间。
//  这些字符由 iOS 系统字体（Apple Color Emoji）渲染，
//  也就是苹果官方表情，无需任何图片资源。
//

import Foundation

extension EmojiKeyboardView {

"""

def emit(name, chars):
    # 去重保序
    seen = set()
    uniq = []
    for c in chars:
        if c not in seen:
            seen.add(c)
            uniq.append(c)
    # 每行 24 个，用 unicode 转义避免源码直接含大量异体字
    lines = []
    for i in range(0, len(uniq), 24):
        chunk = uniq[i:i+24]
        body = ", ".join('"\\u{%s}"' % format(ord(c), 'X') for c in chunk)
        lines.append("        " + body + ",")
    return "    static let %s: [String] = [\n%s\n    ]\n" % (name, "\n".join(lines))

parts = [HEADER]
for name, chars in CATEGORIES:
    parts.append(emit(name, chars))
parts.append("}\n")

out = "\n".join(parts)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w", encoding="utf-8", newline="\n") as f:
    f.write(out)

total = sum(len(dict.fromkeys(c)) for _, c in CATEGORIES)
print("generated:", os.path.abspath(OUT))
print("categories:", len(CATEGORIES))
print("total emojis:", total)
print("bytes:", os.path.getsize(OUT))
