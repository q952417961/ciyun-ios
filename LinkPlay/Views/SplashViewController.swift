import UIKit

/// 启动页：先打通服务器，再做版本门槛，再预取首屏数据，最后一次性进入首页。
///
/// 与安卓端 SplashActivity 同流程：
///   1. 探测 /api/v1/meta：6s 超时，失败间隔 0.8s 重试，总预算 12s；没网直接失败；
///      失败态才给「重试 / 先进入」；
///   2. 版本门槛：优先读 app.version_ios（后台「iOS 端版本」），老服务端回落读 app.version；
///      强制更新停在启动页（只给「立即更新 / 退出」）；可选更新提示一次后继续；
///   3. 预取首屏：/api/v1/plans + 已登录时的 /user/me、/user/fav、/user/history，
///      全部回来或 8s 兜底后进入首页；首帧即终态，不会闪烁。
///
/// 之前版本在这里踩过一个死锁：prefetchThenEnter() 把 didLeave 置 true，
/// 等数据回来调 enter() 时第一行 guard !didLeave 直接 return，永远进不去首页。
/// 现在拆成三个独立标记：`entering`（已进入预取/进入流程）、`didEnter`（已切首页）、
/// `blocked`（强制更新拦截），互不复用。
final class SplashViewController: UIViewController {

    /// SceneDelegate 从 magnet: URL 收到后先放这里，启动流程结束时交给解析页
    static var pendingMagnet: String?

    // 探测预算（与安卓端常量同值）
    private let probeTimeout: TimeInterval = 6
    private let retryGap: TimeInterval = 0.8
    private let maxWait: TimeInterval = 12
    private let minShow: TimeInterval = 0.65
    private let prefetchTimeout: TimeInterval = 6
    private let prefetchMax: TimeInterval = 8

    private let logoLabel = UILabel()
    private let subLabel = UILabel()
    private let statusLabel = UILabel()
    private let tipLabel = UILabel()
    private let versionLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let skipButton = UIButton(type: .system)
    private let updateButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)

    private var startedAt = Date()
    private var tries = 0
    private var metaObj: JSONObject?

    private var blocked = false          // 强制更新命中：启动页是终点
    private var entering = false         // 已进入预取流程
    private var didEnter = false         // 已经切到首页
    private var prefDone = false
    private var prefResult: Bootstrap?
    private var prefTimer: DispatchWorkItem?

    // 版本信息（本次 meta 的）
    private var updateUrl = ""
    private var updateName = ""
    private var updateNotes = ""
    private var updateForced = false
    private var updateLatestCode = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        buildUI()
        versionLabel.text = "v\(Prefs.shared.appVersion)"
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onBecomeActive),
                                               name: UIApplication.didBecomeActiveNotification,
                                               object: nil)
        startedAt = Date()
        probe()
    }

    deinit {
        prefTimer?.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - UI

    private func buildUI() {
        logoLabel.text = "磁云"
        logoLabel.font = Theme.font(46, bold: true)
        logoLabel.textColor = Theme.accent
        logoLabel.textAlignment = .center

        subLabel.text = "MAGNET · PLAY"
        subLabel.font = Theme.font(13, bold: true)
        subLabel.textColor = Theme.dim
        subLabel.textAlignment = .center

        statusLabel.text = "正在连接服务器…"
        statusLabel.font = Theme.font(15)
        statusLabel.textColor = Theme.dim
        statusLabel.textAlignment = .center

        tipLabel.text = ""
        tipLabel.font = Theme.font(13)
        tipLabel.textColor = Theme.dim
        tipLabel.textAlignment = .center
        tipLabel.numberOfLines = 0
        tipLabel.isHidden = true

        versionLabel.font = Theme.font(12)
        versionLabel.textColor = Theme.dim
        versionLabel.textAlignment = .center

        retryButton.setTitle("重试", for: .normal)
        retryButton.titleLabel?.font = Theme.font(15, bold: true)
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)
        retryButton.isHidden = true

        skipButton.setTitle("先进入", for: .normal)
        skipButton.titleLabel?.font = Theme.font(14)
        skipButton.addTarget(self, action: #selector(skipTapped), for: .touchUpInside)
        skipButton.isHidden = true

        updateButton.setTitle("立即更新", for: .normal)
        updateButton.titleLabel?.font = Theme.font(15, bold: true)
        updateButton.backgroundColor = Theme.accent
        updateButton.setTitleColor(.white, for: .normal)
        updateButton.layer.cornerRadius = 10
        updateButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        updateButton.addTarget(self, action: #selector(updateTapped), for: .touchUpInside)
        updateButton.isHidden = true

        spinner.color = Theme.accent
        spinner.startAnimating()

        let stack = UIStackView(arrangedSubviews: [
            UIView(), logoLabel, subLabel, UIView(), spinner, statusLabel, tipLabel,
            updateButton, retryButton, skipButton, versionLabel, UIView()
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    private func setStatus(_ text: String, showSpinner: Bool) {
        statusLabel.text = text
        statusLabel.isHidden = false
        if showSpinner { spinner.startAnimating() } else { spinner.stopAnimating() }
    }

    private func presentSafely(_ a: UIAlertController) {
        guard presentedViewController == nil, !didEnter else { return }
        if view.window == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self = self, self.presentedViewController == nil, self.view.window != nil else { return }
                self.present(a, animated: true)
            }
        } else {
            present(a, animated: true)
        }
    }

    // MARK: - 深链

    static func deliverMagnet(_ raw: String) {
        let decoded = raw.removingPercentEncoding ?? raw
        guard decoded.lowercased().hasPrefix("magnet:") else { return }
        if let main = UIH.mainTabBar() {
            main.selectedIndex = 0
            NotificationCenter.default.post(name: .lpOpenMagnet, object: decoded)
        } else {
            pendingMagnet = decoded
        }
    }

    // MARK: - 探测

    private func probe() {
        guard !entering, !didEnter, !blocked else { return }
        tries += 1
        setStatus(tries <= 1 ? "正在连接服务器…" : "正在重试…（第 \(tries) 次）", showSpinner: true)
        let myTry = tries
        API.shared.get("/api/v1/meta", auth: false, timeout: probeTimeout) { [weak self] r in
            guard let self = self,
                  !self.entering, !self.didEnter, !self.blocked,
                  myTry == self.tries else { return }
            switch r {
            case let .ok(d):
                self.metaObj = d ?? [:]
                self.gate()
            case let .err(_, _, msg, _):
                let used = Date().timeIntervalSince(self.startedAt)
                if msg.contains("网络未连接") {
                    self.fail("没有可用网络\n请打开 Wi-Fi 或移动数据后重试")
                } else if used + self.retryGap < self.maxWait {
                    DispatchQueue.main.asyncAfter(deadline: .now() + self.retryGap) { [weak self] in
                        guard let self = self, self.tries == myTry else { return }
                        self.probe()
                    }
                } else {
                    self.fail("连不上服务器\n\(msg)")
                }
            }
        }
    }

    private func fail(_ msg: String) {
        spinner.stopAnimating()
        statusLabel.isHidden = true
        tipLabel.text = msg
        tipLabel.isHidden = false
        retryButton.isHidden = false
        skipButton.isHidden = false
        updateButton.isHidden = true
    }

    @objc private func retryTapped() {
        guard !entering, !didEnter, !blocked else { return }
        tries = 0
        startedAt = Date()
        retryButton.isHidden = true
        skipButton.isHidden = true
        tipLabel.isHidden = true
        probe()
    }

    @objc private func skipTapped() {
        guard !entering, !didEnter, !blocked else { return }
        prefetchAndEnter()
    }

    // MARK: - 版本门槛（与安卓端 gateThenEnter 同规则）

    private func gate() {
        guard !entering, !didEnter, !blocked else { return }
        let app = metaObj?.lp_dict("app")
        // 优先读后台「iOS 端版本」独立配置（app.version_ios）；老服务端没下发时回落读安卓的 app.version
        let v = app?.lp_dict("version_ios") ?? app?.lp_dict("version")
        let latestCode = v?.lp_int("latest_code", 0) ?? 0
        let minCode = v?.lp_int("min_code", 0) ?? 0
        let force = v?.lp_bool("force", false) ?? false
        updateUrl = (v?.lp_string("url") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        updateNotes = v?.lp_string("notes") ?? ""
        updateName = v?.lp_string("latest") ?? ""
        updateLatestCode = latestCode

        let cur = Prefs.shared.buildCode
        let newer = latestCode > 0 && cur < latestCode
        updateForced = (force && newer) || (minCode > 0 && cur < minCode)

        if !updateForced && !newer {
            prefetchAndEnter()
            return
        }
        if updateForced && !updateUrl.isEmpty {
            blocked = true
            spinner.stopAnimating()
            statusLabel.isHidden = true
            tipLabel.text = "请先完成更新\n装好新版本后重新打开应用即可"
            tipLabel.isHidden = false
            retryButton.isHidden = true
            skipButton.isHidden = true
            updateButton.isHidden = false
            showForceAlert()
            return
        }
        showOptionalAlert()
    }

    private func updateMessage(force: Bool) -> String {
        var parts: [String] = []
        if !updateName.isEmpty { parts.append("最新版本：\(updateName)") }
        if !updateNotes.isEmpty { parts.append(updateNotes.trimmingCharacters(in: .whitespacesAndNewlines)) }
        parts.append("当前版本：\(Prefs.shared.appVersion)")
        if force && updateUrl.isEmpty {
            parts.append("下载地址还没配好，请联系客服获取安装包。")
        }
        parts.append("iOS 请下载新安装包后，用巨魔或自签方式覆盖安装（数据会保留）。")
        return parts.joined(separator: "\n\n")
    }

    private func showForceAlert() {
        let a = UIAlertController(title: "需要更新后才能继续使用",
                                  message: updateMessage(force: true),
                                  preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "立即更新", style: .default) { [weak self] _ in
            self?.openUpdate()
        })
        a.addAction(UIAlertAction(title: "退出", style: .destructive) { _ in
            exit(0)
        })
        presentSafely(a)
    }

    private func showOptionalAlert() {
        spinner.stopAnimating()
        statusLabel.isHidden = true
        let hasUrl = !updateUrl.isEmpty
        let title = updateForced ? "需要更新" : "发现新版本"
        let a = UIAlertController(title: title, message: updateMessage(force: false), preferredStyle: .alert)
        if hasUrl {
            a.addAction(UIAlertAction(title: "立即更新", style: .default) { [weak self] _ in
                self?.openUpdate()
                self?.prefetchAndEnter()
            })
        }
        let later = hasUrl ? (updateForced ? "继续使用" : "以后再说") : "知道了"
        a.addAction(UIAlertAction(title: later, style: .cancel) { [weak self] _ in
            self?.prefetchAndEnter()
        })
        presentSafely(a)
    }

    @objc private func updateTapped() {
        openUpdate()
    }

    /// 从浏览器更新页返回时，强制更新仍没完成 → 重新给出提示
    @objc private func onBecomeActive() {
        if blocked && !didEnter && presentedViewController == nil {
            showForceAlert()
        }
    }

    private func openUpdate() {
        guard let url = URL(string: updateUrl) else {
            UIH.toast("更新地址无效")
            return
        }
        UIApplication.shared.open(url, options: [:]) { [weak self] ok in
            if !ok {
                UIPasteboard.general.string = self?.updateUrl ?? ""
                UIH.toast("打不开浏览器，已复制更新地址")
            }
        }
    }

    // MARK: - 首屏预取

    private func prefetchAndEnter() {
        guard !entering, !didEnter, !blocked else { return }
        entering = true
        prefDone = false
        setStatus("正在同步账号信息…", showSpinner: true)
        tipLabel.isHidden = true
        retryButton.isHidden = true
        skipButton.isHidden = true
        updateButton.isHidden = true

        var boot = Bootstrap()
        boot.meta = metaObj
        boot.updateHandled = true

        let group = DispatchGroup()
        let applyLock = NSLock()

        func fetch(_ path: String, auth: Bool, apply: @escaping (JSONObject) -> Void) {
            group.enter()
            API.shared.get(path, auth: auth, timeout: prefetchTimeout) { r in
                switch r {
                case let .ok(d):
                    if let d = d { apply(d) }
                case let .err(code, status, _, _):
                    if code == API.CODE_NEED_LOGIN || status == 401 {
                        Prefs.shared.clearAuth()
                    }
                }
                group.leave()
            }
        }

        if Prefs.shared.loggedIn {
            fetch("/api/v1/plans", auth: false) { applyLock.lock(); boot.plans = $0; applyLock.unlock() }
            fetch("/api/v1/user/me", auth: true) { applyLock.lock(); boot.me = $0; applyLock.unlock() }
            fetch("/api/v1/user/fav", auth: true) { applyLock.lock(); boot.fav = $0; applyLock.unlock() }
            fetch("/api/v1/user/history", auth: true) { applyLock.lock(); boot.hist = $0; applyLock.unlock() }
        } else {
            fetch("/api/v1/plans", auth: false) { applyLock.lock(); boot.plans = $0; applyLock.unlock() }
        }

        group.notify(queue: .main) { [weak self] in
            self?.finishPrefetch(boot)
        }
        let timer = DispatchWorkItem { [weak self] in
            self?.finishPrefetch(boot)
        }
        prefTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + prefetchMax, execute: timer)
    }

    private func finishPrefetch(_ boot: Bootstrap) {
        guard !prefDone, !didEnter, !blocked else { return }
        prefDone = true
        prefTimer?.cancel()
        prefTimer = nil
        prefResult = boot
        let elapsed = Date().timeIntervalSince(startedAt)
        let rest = max(0, minShow - elapsed)
        DispatchQueue.main.asyncAfter(deadline: .now() + rest) { [weak self] in
            self?.enterMain()
        }
    }

    private func enterMain() {
        guard !didEnter, !blocked, let boot = prefResult else { return }
        didEnter = true
        spinner.stopAnimating()

        let state = AppState.shared
        state.boot = boot
        state.apply(meta: boot.meta)
        state.apply(plans: boot.plans)
        if Prefs.shared.loggedIn {
            if let me = boot.me { state.apply(me: me) }
            if let fav = boot.fav { state.fav = fav }
            if let hist = boot.hist { state.history = hist }
        } else {
            state.resetUser()
        }

        let main = MainTabBarController(boot: boot)
        navigationController?.setViewControllers([main], animated: false)

        if let mag = SplashViewController.pendingMagnet {
            SplashViewController.pendingMagnet = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                NotificationCenter.default.post(name: .lpOpenMagnet, object: mag)
            }
        }
    }
}
