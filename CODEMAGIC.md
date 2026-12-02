# Codemagic 云编译（GitHub Actions 排不上队时的替代方案）

GitHub 免费账号的 macOS runner 长期排队（实测 30 分钟被系统取消），改用 Codemagic。

## 为什么选 Codemagic

| 项目 | GitHub Actions | Codemagic |
|---|---|---|
| macOS 免费额度 | 新账号经常排不上 | **每月 500 分钟**，专为移动端设计 |
| 排队情况 | 30 分钟仍被取消 | 通常 1-3 分钟启动 |
| 配置难度 | 中等 | 简单，UI 里点几下 |
| 产出 | 未签名 IPA | 未签名 IPA（同样能签名安装） |

## 操作步骤

### 1. 注册

打开 https://codemagic.io/signup

用 **GitHub 账号登录**（推荐，能直接读你的仓库）。

### 2. 添加项目

登录后：

1. 点 **Add application**
2. 选择 **GitHub**
3. 授权 Codemagic 访问你的仓库
4. 找到 **fakeerer/LokeyT9**，勾选
5. **Finish: Add application**

### 3. 选择配置文件

添加后会问你构建配置方式，选：

**Configuration as code** (或 "Use codemagic.yaml")

它会检测到仓库根目录的 `codemagic.yaml`。

### 4. 开始构建

点 **Start new build**：

- Branch: `main`
- Workflow: `Build 狐狸 Unsigned IPA`
- 点 **Start new build**

**约 5-8 分钟出结果。**

### 5. 下载 IPA

构建成功后，页面右侧 **Artifacts** 区域：

- `Fox.ipa` ← 这就是要的
- `build.log` ← 编译日志（失败时看这个）

点下载。

---

## 签名安装

下载的 `Fox.ipa` 是未签名的，和 GitHub Actions 产出的一样：

1. 传到手机
2. 全能签导入
3. 用自己证书签名
4. **签名配置里勾上 App Groups**（重要）
5. 安装

---

## 两个注意点

### ① 邮箱通知要改

`codemagic.yaml` 最后一段：

```yaml
publishing:
  email:
    recipients:
      - your@email.com      # ← 改成你的邮箱
```

不改也能跑，只是收不到通知。

### ② 第一次可能报 `no such scheme`

如果日志里出现：

```
xcodebuild: error: The project 'LokeyT9' does not contain a scheme named 'LokeyT9'.
```

说明我自动生成的 scheme 没生效。告诉我，我改成手写 scheme 文件提交上去。

---

## 如果 Codemagic 也不行

还有备选：

| 服务 | 免费额度 | 备注 |
|---|---|---|
| **Bitrise** | 试用期 | 同样专做移动端 |
| **CircleCI** | 每月 6000 分钟（Linux），macOS 需付费 | macOS 要钱 |
| **Travis CI** | 已基本停止免费 macOS | 不用考虑 |

目前 Codemagic 是最优解。
