# 磁云 iOS（LinkPlay iOS）GitHub Actions 构建 IPA 详细教程

本教程面向**没有 Mac** 的情况：源码放在 GitHub，由 GitHub 的 macOS 云主机编译，产出**未签名 IPA**，用户自行用巨魔（TrollStore）或自签（Sideloadly）安装。全程不需要你在本地编译。

你工程里的 `.github/workflows/build-ipa.yml` 已经写好了完整构建流程，本教程只负责把它跑起来。

---

## 一、整体流程（先看懂全局）

```
本地源码 linkplay-ios/
      │  git push 上传
      ▼
GitHub 仓库（main 分支）
      │  触发 Actions
      ▼
GitHub macOS-14 云主机
  1. 装 XcodeGen / CocoaPods
  2. xcodegen generate  生成工程
  3. pod install        装 MobileVLCKit
  4. xcodebuild archive 未签名编译
  5. 打包 Payload → LinkPlay-unsigned.ipa
      │  upload-artifact
      ▼
Actions 运行页底部 Artifacts → 下载 IPA
      │
      ▼
用户安装：巨魔 / Sideloadly 自签
```

---

## 二、前置准备

1. **一个 GitHub 账号**（没有就到 github.com 注册，邮箱验证通过即可）。
2. **本地电脑装 Git**（Windows 装 Git for Windows，装完有 Git Bash）。
3. **确认源码目录完整**，应包含这些关键文件：
   ```
   linkplay-ios/
   ├── .github/workflows/build-ipa.yml   ← 隐藏目录，最关键，别漏
   ├── project.yml
   ├── Podfile
   └── LinkPlay/                         ← 全部 Swift 源码
   ```
4. **安装目标设备**：iOS 15.0 以上的 iPhone/iPad，且已装巨魔或准备自签工具。

> 关于费用：GitHub Actions 对**公有仓库完全免费**（含 macOS 云主机）。私有仓库每月 2000 分钟免费额度，但 macOS 主机按 **10 倍**扣（即约 200 分钟实际时间）。**建议用公有仓库**——源码即使公开也不含任何密钥，服务端地址和账号都在用户端配置，不影响安全。

---

## 三、创建 GitHub 仓库

1. 打开 https://github.com/new
2. 填写：
   - **Repository name**：例如 `linkplay-ios`（随便起，英文）
   - **Public / Private**：建议 Public（额度无忧）
   - **不要勾选** "Add a README file"、".gitignore"、"license"——保持空仓库，方便首次推送
3. 点 **Create repository**。
4. 创建后页面会显示类似地址，记下来：
   ```
   https://github.com/你的用户名/linkplay-ios.git
   ```

---

## 四、上传源码（推荐用 Git 命令行）

网页上传会漏掉 `.github` 隐藏目录（里面就是构建脚本），导致 Actions 不触发，所以**强烈建议用 Git 推送**。

在 Git Bash 里依次执行（把路径和仓库地址换成你自己的）：

```bash
# 1. 进入源码目录
cd /e/workbuddydata/DESKTOP-QMKV99R/2026-11-27-14-37-49/linkplay-ios

# 2. 初始化仓库
git init

# 3. 把所有文件（含 .github 隐藏目录）加入暂存
git add -A

# 4. 提交
git commit -m "init iOS client"

# 5. 绑定远程仓库（换成你刚才记下的地址）
git remote add origin https://github.com/你的用户名/linkplay-ios.git

# 6. 确认分支名为 main
git branch -M main

# 7. 推送（首次会弹出浏览器让你登录 GitHub 授权，按提示完成即可）
git push -u origin main
```

推送成功后，刷新 GitHub 仓库页面，应能看到 `LinkPlay/`、`project.yml`、`Podfile`、`.github/` 等文件。

> 如果 `git push` 要求输入密码：GitHub 已不支持账号密码推送，会弹出浏览器 OAuth 授权（Git Credential Manager），按提示登录一次即可；若没弹窗，用 Personal Access Token 代替密码（GitHub → Settings → Developer settings → Personal access tokens → 生成时勾选 `repo`）。

### 备选：网页上传（不推荐，容易漏 .github）

若要网页上传：仓库页面 → **Add file → Upload files** → 把 `linkplay-ios` 目录里的**全部文件和文件夹**（含隐藏的 `.github`）拖进去 → **Commit changes**。上传后务必检查仓库里有没有 `.github/workflows/build-ipa.yml`，没有就必须补上，否则构建不会触发。

---

## 五、触发构建

1. 打开仓库页面，点顶部 **Actions** 标签。
2. 左侧工作流列表里选 **Build LinkPlay unsigned IPA**。
3. 右侧点 **Run workflow** → 分支选 `main` → 再点绿色 **Run workflow**。
4. 页面出现一次新的运行记录，点进去能看到实时日志。

> 也可以不手动点：以后每次 `git push` 到 main/master 都会自动触发一次构建（workflow 里配了 `push` 触发）。

首次构建较慢，大约 **8–20 分钟**（要下载 MobileVLCKit，体积约 100MB）；后续有缓存会快很多。

---

## 六、下载 IPA

1. 构建跑完（绿色对勾）后，滚动到本次运行页面**最底部**。
2. 在 **Artifacts** 区域找到 **LinkPlay-unsigned-IPA**，点它下载（是一个 zip，约 70–90MB）。
   - 下载 Artifact 需要登录 GitHub；未登录会提示登录。
3. 解压 zip，得到 **LinkPlay-unsigned.ipa**——这就是给用户的安装包。
4. Artifact 默认保留 **30 天**（`retention-days: 30`），过期自动删除，及时下载保存。

> 构建失败（红色叉）：点进运行页 → 看红色步骤的日志；若 xcodebuild 步骤失败，页面底部会有 `build-log` artifact，下载后把报错贴出来排查。

---

## 七、用户怎么安装 IPA

未签名 IPA **不能直接点击安装**，必须先签名或用巨魔。两种方式二选一：

### 方式 A：巨魔 TrollStore（推荐，永久有效）

1. 设备要求：iOS **14.0 beta2 – 16.6.1**、16.7 RC(20H18)、**17.0**；17.0.1 以上不支持巨魔。
2. 先按巨魔官方方式在设备上安装 TrollStore（Loader 或相应工具）。
3. 把 `LinkPlay-unsigned.ipa` 传到手机（ AirDrop / 文件 App / 用 Sideloadly 等方式）。
4. 用 **TrollStore 打开该 IPA** → 点 Install。
5. 装好即可长期使用，签名不过期。

### 方式 B：Sideloadly 自签（适合 17.0.1+ 或没有巨魔的设备）

1. Windows 或 Mac 下载安装 Sideloadly（sideloadly.io）。
2. 手机开启「开发者模式」：设置 → 隐私与安全性 → 开发者模式（iOS 16 以上）。
3. 数据线连接手机到电脑，Sideloadly 会识别设备。
4. 填写一个 **Apple ID**（建议专门注册一个次要账号，别用主力账号）。
   - 免费 Apple ID 签出的 App **7 天到期**；付费开发者账号 1 年。
5. 选择 IPA 文件，点 **Start** 签名安装。
6. 到期后用同样的 Apple ID 和**同样的 IPA 再签一次**，覆盖安装即可，**数据不丢**（Bundle ID 没变）。

> 免费 Apple ID 签发的 App 不支持推送、App Group、iCloud、关联域名——本客户端都不依赖这些能力，功能不受影响。

---

## 八、发新版时怎么改版本号（重要）

客户端靠一个整数构建码和服务端比对，决定是否提示更新。三个地方必须一致：

1. **`project.yml`**（本地源码）：
   ```yaml
   CURRENT_PROJECT_VERSION: "73"   # 改这里，比如 74
   ...
   CFBundleVersion: "73"           # 同步改成 74
   CFBundleShortVersionString: "1.0.0"  # 对外显示的版本名，比如 1.0.1
   LPBuildCode: "73"               # 同步改成 74，最关键
   ```
2. 改完执行 `git add -A && git commit -m "bump 74" && git push`，Actions 自动构建新 IPA。
3. **服务端后台**：进入 `/admin` → APP 管理 → 「iOS 端版本」卡片：
   - 最新版本名 = `1.0.1`
   - 最新构建码 = `74`
   - 最低构建码 = 按需
   - IPA 下载/说明页地址 = 新 IPA 的下载页
4. 用户打开 App，启动页读到 `version_ios.latest_code=74` 大于本机的 `LPBuildCode=73`，就会提示更新，打开浏览器下载新 IPA 覆盖安装（Bundle ID 不变，数据保留）。

> iOS 不能像安卓那样在 App 内静默下载安装，更新只能引导用户去下载页自行覆盖安装，这是系统限制。

---

## 九、常见问题排查

| 现象 | 原因 / 处理 |
|---|---|
| 仓库 Actions 里看不到工作流 | `.github/workflows/build-ipa.yml` 没上传成功，或分支不是 main/master。用 `git add -A` 确保隐藏目录被提交。 |
| 提示 `objectVersion` / CocoaPods 相关错误 | workflow 已做兼容处理（自动把 objectVersion 降到 56），一般无需处理；若仍失败，看 build-log。 |
| `pod install` 卡住或失败 | MobileVLCKit 从 CocoaPods CDN 下载，偶发网络问题，**重跑一次**通常就好（Actions 页面 → Re-run all jobs）。 |
| `COPY panjs/ not found` 之类 | 那是服务端 Docker 构建的错误，iOS 仓库不涉及；iOS 只编 Swift，无 panjs 依赖。 |
| 构建成功但下载不了 Artifact | 需登录 GitHub 账号；或已过 30 天保留期。 |
| 用户安装后打开就闪退 | 确认设备 iOS ≥ 15.0；自签的看是否到期/开发者模式是否开启。 |
| 私有仓库额度不够 | 换公有仓库，或在 Settings → Actions → General 里确认 runner 权限。 |

---

## 十、命令速查（复制即用）

```bash
# 首次上传
cd /e/workbuddydata/DESKTOP-QMKV99R/2026-11-27-14-37-49/linkplay-ios
git init
git add -A
git commit -m "init iOS client"
git remote add origin https://github.com/你的用户名/linkplay-ios.git
git branch -M main
git push -u origin main

# 以后每次改完源码发新版
git add -A
git commit -m "update"
git push
```

推送后到 GitHub 仓库的 **Actions** 页确认构建结果，底部 **Artifacts** 下载 IPA。
