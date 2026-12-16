# 磁云 iOS 客户端（LinkPlay iOS）

对应安卓 3.1.x 的功能子集，使用同一套服务端接口。源码完整，IPA 通过 GitHub Actions 的 macOS runner 编译，最终产物是**未签名 IPA**，用户自行用 Sideloadly / AltStore 自签，或已经装了巨魔（TrollStore）的设备直接安装。

## 目录结构

```
linkplay-ios/
├── LinkPlay/
│   ├── AppDelegate.swift / SceneDelegate.swift
│   ├── Core/                API、存储、格式化、主题、通用 UI、数据类型
│   ├── Views/               启动页、主页、解析页、历史/收藏、我的、播放器、登录
│   └── LinkPlay-Bridging-Header.h
├── .github/workflows/build-ipa.yml   GitHub Actions 构建脚本
├── project.yml                       XcodeGen 工程定义（版本号在这里改）
└── Podfile                           MobileVLCKit 依赖
```

## 构建 IPA（无需 Mac）

1. 把整个 `linkplay-ios` 目录推到自己的 GitHub 仓库（main 或 master 分支）。
2. 打开仓库 → Actions → `Build LinkPlay unsigned IPA` → `Run workflow`。
3. 跑完后在本次运行页面底部 `Artifacts` 下载 `LinkPlay-unsigned-IPA`，解压得到 `LinkPlay-unsigned.ipa`。
4. 用户侧安装二选一：
   - **巨魔**：把 IPA 传到手机，用 TrollStore 打开安装，永久有效；
   - **自签**：Windows 装 Sideloadly，填自己的免费 Apple ID，选 IPA 签名安装，7 天到期后重签（数据不丢）。

> 未签名 IPA 不能直接点开安装，必须先由用户侧签名。免费 Apple ID 签发的 App 不支持推送、App Group、iCloud、关联域名，本客户端不依赖这些能力。

## 版本号与更新门槛

- `project.yml` 里 `CURRENT_PROJECT_VERSION` / `LPBuildCode` 是本客户端的更新比对码（当前 74，与服务端 `app.version_ios.latest_code` 口径一致）。
- 发新版时把它们加 1，服务端后台把 `latest_code` 改成同样的值、`latest` 改成新版本号、更新地址换成新 IPA 的下载页。
- iOS 不能像安卓那样在 App 内静默安装新包，版本提示只打开浏览器里的 IPA 下载说明页，用户自行覆盖安装（Bundle ID 不变，数据保留）。

## 功能范围

- 启动页：拉 `/api/v1/meta`，版本门槛、公告/维护开关、并行预取首屏数据。
- 解析页：磁力输入/粘贴、`/api/v1/files` 文件表、选集、`/api/v1/parse` 签发、收藏按钮。
- 历史/收藏：列表、下拉刷新、删除、点击回填磁力。
- 我的：登录/注册（含图形验证码）、套餐额度、卡密兑换、修改密码、客服/官网、服务器地址设置。
- 播放器：MobileVLCKit，播放/暂停、拖动进度、倍速、上一个/下一个、有效期倒计时与续签提示。

## 已知差异

- 安卓的本地迅雷磁力解析内核没有 iOS 版本，iOS 端只走服务端 `/api/v1/files` + `/api/v1/parse`。
- 最低 iOS 15.0，巨魔支持范围为 iOS 14.0 beta2–16.6.1、16.7 RC(20H18)、17.0；17.0.1+ 的用户只能走自签。
