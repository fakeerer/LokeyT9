# GitHub 云编译使用说明

## 一、上传到 GitHub

### 方式 A：网页上传（最简单）

1. 打开 https://github.com/new 创建新仓库
   - 仓库名：`LokeyT9`
   - 选择 **Public**（公开仓库 Actions 免费无限时长）或 Private（每月 2000 分钟）
   - **不要**勾选 "Add a README"（我们已有文件）

2. 上传文件
   - 点击 "uploading an existing file"
   - 把 `D:\pojia\LokeyT9` 里的**所有文件和文件夹**拖进去
   - 注意：`.github` 是隐藏文件夹，需要先显示隐藏文件再拖
   - 提交

> **提示**：Windows 资源管理器默认不显示 `.github` 和 `.gitignore`。
> 在「查看」里勾选「隐藏的项目」才能看到。

### 方式 B：命令行（如果有 Git）

```bash
cd D:\pojia\LokeyT9
git init
git add .
git commit -m "初始提交"
git branch -M main
git remote add origin https://github.com/你的用户名/LokeyT9.git
git push -u origin main
```

---

## 二、触发编译

上传后自动触发。也可以手动：

1. 打开仓库 → **Actions** 标签页
2. 左侧选 **Build Unsigned IPA**
3. 右侧点 **Run workflow** → **Run workflow**

---

## 三、下载 IPA

编译完成（约 3-5 分钟）后：

1. 点进那次运行
2. 页面底部 **Artifacts** 区域
3. 下载 `LokeyT9-unsigned-ipa.zip`
4. 解压得到 `LokeyT9-unsigned.ipa`

---

## 四、签名安装

### 方案 1：全能签 / ESign（推荐）

你已经在用了：

1. 把 `LokeyT9-unsigned.ipa` 传到手机
2. 全能签 → 导入
3. 用你自己的证书签名
4. **签名配置里勾上「App Groups」**（关键，否则设置同步会失效）
5. 安装

### 方案 2：TrollStore（iOS ≤ 16.6.1 或 17.0）

无需签名，直接安装：

1. 把 IPA 传到手机
2. 用 TrollStore 打开
3. Install

### 方案 3：Sideloadly / AltStore

用 Apple ID 免费签名，7 天有效，需定期重签。

---

## 五、安装后启用键盘

1. 设置 → 通用 → 键盘 → 键盘 → **添加新键盘**
2. 选 **LokeyT9**
3. 点进 **LokeyT9** → 打开 **允许完全访问**
   > 完全访问用于 App Group 同步设置和用户词库，本键盘**不联网**

---

## 六、编译失败怎么办

### 常见错误

| 错误 | 原因 | 解决 |
|---|---|---|
| `xcodebuild: error: Unable to find a destination` | scheme 未共享 | 见下方「生成 scheme」 |
| `error: Signing for "LokeyT9" requires a development team` | 签名参数没传进去 | 检查 workflow 里的 `CODE_SIGNING_ALLOWED=NO` |
| `error: no such module 'XCTest'` | 正常，不影响 | 忽略 |
| `ld: framework not found sqlite3` | 库引用问题 | 检查 pbxproj 里 `libsqlite3.tbd` |

### 生成 scheme（如果报找不到 scheme）

在工作流里加一步：

```yaml
- name: Generate scheme
  run: |
    xcodebuild -project LokeyT9.xcodeproj -list
```

如果输出里没有 scheme，需要手动加 `xcshareddata/xcschemes/LokeyT9.xcscheme`。

### 看日志

Actions 页面点进失败的运行，展开出错的 step，完整日志在里面。
或者下载 `build-logs` artifact。

---

## 七、工作流说明

| 文件 | 作用 |
|---|---|
| `.github/workflows/build.yml` | 每次 push 自动编译，产出未签名 IPA |
| `.github/workflows/release.yml` | 打 tag（如 `v1.0.0`）时自动发布 Release |
| `.github/workflows/lint.yml` | 检查文件完整性、plist 格式、App Group 一致性 |

### 发布版本

```bash
git tag v1.0.0
git push origin v1.0.0
```

会自动创建 GitHub Release 并附上 IPA。

---

## 八、注意事项

1. **未签名 IPA 不能直接装**到未越狱设备，必须用全能签/TrollStore/Sideloadly
2. **App Group 需要在签名时保留**，否则设置改了键盘读不到
3. **键盘扩展必须在真机测试**，模拟器里跑不了
4. 如果编译成功但安装后键盘空白，大概率是 **App Group 没配好**
