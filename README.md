# LokeyT9 — iOS 九键中文键盘

纯离线、无会员、可自由修改的 iOS 九键拼音输入法。样式对齐 Apple 官方键盘。

---

## 功能

### 输入

- **九键拼音**：2=abc 3=def 4=ghi 5=jkl 6=mno 7=pqrs 8=tuv 9=wxyz
- **多音节切分**：`94664` 自动识别为 `zhong`，也保留 `zhi`+`ng` 等其它解释
- **简拼**：`zg` → 中国
- **前缀预测**：输入 `zh`（`94`）就能出「中国、知道、之后…」
- **候选栏横向滚动**，词间竖线分隔，首候选加粗
- **点拼音串** 直接把原始数字上屏

### 学习

- 每次选词给该词加权，下次同输入排更前
- 用户权重上限 200，不会无限压制常用词
- 权重存 App Group，宿主与键盘共享
- 用户自造词自动收录

### 设置

| 开关 | 说明 |
|---|---|
| 简拼输入 | `zg` → 中国 |
| 模糊音 | zh/z、ch/c、sh/s、n/l、an/ang、en/eng、in/ing |
| 繁体输出 | 简体 ↔ 繁体单字转换 + 词级例外（干活/干净/头发…） |
| 按键震动 | 0–100% 无级调节（CoreHaptics） |
| 双击空格句号 | 连按两次空格输出「。」 |
| 快捷短语 | 自定义替换 + 内置 `rq`→日期、`sj`→时间、`xq`→星期 |

### 样式

按 iOS 17 系统键盘实测比例还原：

| 项目 | 数值 |
|---|---|
| 候选栏高度 | 44pt |
| 九宫格行高 | 56pt |
| 底部功能行 | 48pt |
| 按键间距 | 6pt |
| 按键圆角 | 5pt / 功能键 8pt |
| 浅色字母键 | `#FFFFFF` |
| 浅色功能键 | `#ADAFB5` |
| 深色字母键 | `#6B6B70` |
| 深色功能键 | `#424247` |
| 浅色底 | `#D1D3D9` |
| 深色底 | `#1C1C1E` |

按键按下：背景变亮 + 缩放 0.97 + 震动反馈。

---

## 编译

### 环境

- macOS 13+
- Xcode 15+
- iOS 16.0+ 真机（模拟器无法测试键盘扩展）

### 步骤

```bash
# 1. 打开工程
open LokeyT9.xcodeproj

# 2. 设置签名
#    Xcode → 选中 LokeyT9 target → Signing & Capabilities
#    Team 选你自己的 Apple ID
#    Bundle Identifier 改成 com.你的名字.lokeyt9
#    同样改 Keyboard target 的 Bundle Identifier

# 3. App Group
#    两个 target 都要加 App Groups capability
#    Group ID: group.com.lokeyt9.keyboard
#    （如果改了这个 ID，记得同步改 KeyboardSettings.Keys.appGroupID）

# 4. 运行到真机
#    ⌘R
```

### 启用键盘

1. 设置 → 通用 → 键盘 → 键盘 → 添加新键盘 → LokeyT9
2. 点进 LokeyT9 → 打开「允许完全访问」（用于 App Group 同步设置和用户词库）
3. 输入时点地球键切换

---

## 构建词库

内置只有 60 条常用词。要扩展：

### 从 Rime 词表导入

```bash
cd tools
python3 build_lexicon.py --dict ~/rime/luna_pinyin.dict.yaml \
                         --output ../Keyboard/Resources/lexicon.sqlite
```

### 从 TSV 导入

TSV 格式：`拼音<TAB>词<TAB>词频`

```bash
python3 build_lexicon.py --tsv my_words.tsv --output ../Keyboard/Resources/lexicon.sqlite
```

### 自定义小词表

```tsv
zhongguo	中国	10000
beijing	北京	8000
shanghai	上海	7900
```

---

## 架构

```
LokeyT9/
├── App/                          宿主 App
│   ├── AppDelegate.swift         入口
│   ├── SceneDelegate.swift       窗口
│   ├── ContentView.swift         主界面 + 启用引导
│   └── SettingsView.swift        设置页
│
├── Keyboard/                     键盘扩展
│   ├── KeyboardViewController.swift   主入口，事件串联
│   ├── Views/
│   │   ├── KeyboardTheme.swift   Apple 配色与尺寸常量
│   │   ├── KeyButton.swift       单个按键
│   │   ├── CandidateBar.swift    候选栏（UICollectionView）
│   │   └── T9GridView.swift      九宫格布局
│   ├── Engine/
│   │   ├── T9Mapping.swift       数字↔字母映射
│   │   ├── PinyinSyllable.swift  400+ 拼音音节表
│   │   ├── PinyinSegmenter.swift 数字串切分（DFS 回溯）
│   │   ├── Lexicon.swift         SQLite 词库 + 前缀索引
│   │   ├── UserLexicon.swift     用户词频
│   │   ├── T9Engine.swift        候选计算总入口
│   │   ├── KeyboardSettings.swift 设置持久化
│   │   └── BuiltinLexicon.swift  兜底词库
│   └── Features/
│       ├── FuzzyPinyin.swift     模糊音
│       ├── ScriptConverter.swift 简繁转换
│       ├── Shortcuts.swift       快捷短语
│       └── Haptics.swift         震动
│
└── tools/
    └── build_lexicon.py          词库构建脚本
```

### 数据流

```
用户按 "9" "4" "6" "6" "4"
    ↓
T9GridView.onKeyTap → KeyboardViewController.handleDigit
    ↓
T9Engine.input(digit:) → currentKeys = "94664"
    ↓
PinyinSegmenter.segment → [["zhong"], ["zhi","ng"], ...]
    ↓
Lexicon.lookup + lookupPrefix + lookupJianpin
    ↓
UserLexicon.weight 加权
    ↓
候选项排序 → CandidateBar 刷新
    ↓
用户点候选 → textDocumentProxy.insertText
```

---

## 扩展点（以后加功能改哪里）

| 想加的功能 | 改哪里 |
|---|---|
| 新输入模式（英文/手写） | `T9GridView.Mode` 加枚举值 |
| 新候选来源（emoji、符号） | `Candidate.Source` 加枚举值 |
| 改键盘布局 | `T9GridView.Self.grid` 数组 |
| 新短语 | `ShortcutResolver.builtins` 加一行 |
| 更多简繁映射 | `ScriptConverter.simplifiedToTraditional` 加条目 |
| 更多模糊音规则 | `FuzzyPinyin.groups` 加一组 |
| 换词库格式 | `Lexicon.load(databaseURL:)` |
| 新候选排序策略 | `T9Engine.recompute()` 里的 add() 顺序与 score |
| 键盘高度 | `KeyboardTheme.totalHeight` 或设置里的 keyboardHeight |
| 配色 | `KeyboardTheme` 全部静态方法 |

---

## 已知限制

- **只支持九键拼音**，不支持全键、双拼、手写
- **没有滑行输入**（一笔连写）
- **没有神经纠错**（需要模型权重，本项目不含）
- 简繁转换是**单字级 + 少量词级例外**，不是完整词表
- 内置词库只有 60 条，需要自己构建完整词库

---

## 许可

代码由你自行使用和修改。
