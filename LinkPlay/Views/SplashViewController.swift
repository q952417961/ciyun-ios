import UIKit

final class SplashViewController: UIViewController {

    /// SceneDelegate 从 magnet: URL 收到后先放这里，启动流程结束时交给解析页
    static var pendingMagnet: String?

    private let statusLabel = UILabel()
    private let tipLabel = UILabel()
    private let versionLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let skipButton = UIButton(type: .system)
    private var spinner: UIActivityIndicatorView!
    private var didLeave = false
    private var blocked = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        buildUI()
        probe()
    }

    private func buildUI() {
        let logo = UILabel()
        logo.text = "磁云"
        logo.font = Theme.font(46, bold: true)
        logo.textColor = Theme.accent
        logo.textAlignment = .center

        let sub = UILabel()
        sub.text = "MAGNET · PLAY"
        sub.font = Theme.font(13, bold: true)
        sub.textColor = Theme.dim
        sub.textAlignment = .center

        statusLabel.text = "正在连接服务器…"
        statusLabel.font = Theme.font(15)
        statusLabel.textColor = Theme.dim
        statusLabel.textAlignment = .center

        tipLabel.text = ""
        tipLabel.font = Theme.font(13)
        tipLabel.textColor = Theme.dim
        tipLabel.textAlignment = .center
        tipLabel.numberOfLines = 0

        versionLabel.text = "v\(Prefs.shared.appVersion)"
        versionLabel.font = Theme.font(12)
        versionLabel.textColor = Theme.dim
        versionLabel.textAlignment = .center

        retryButton.setTitle("重试", for: .normal)
        retryButton.titleLabel?.font = Theme.font(15, bold: true)
        retryButton.addTarget(self, action: #selector(retry), for: .touchUpInside)
        retryButton.isHidden = true

        skipButton.setTitle("先进入", for: .normal)
        skipButton.titleLabel?.font = Theme.font(14)
        skipButton.addTarget(self, action: #selector(skip), for: .touchUpInside)
        skipButton.isHidden = true

        spinner = UIActivityIndicatorView(style: .medium)
        spinner.color = Theme.accent
        spinner.startAnimating()

        let stack = UIStackView(arrangedSubviews: [
            UIView(), logo, sub, UIView(), spinner, statusLabel, tipLabel,
            retryButton, skipButton, versionLabel, UIView()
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

    static func deliverMagnet(_ raw: String) {
        let decoded = raw.removingPercentEncoding ?? raw
        guard decoded.lowercased().hasPrefix("magnet:") else { return }
        // App 已在首页时（从浏览器点磁力回来），不重跑启动页，直接通知解析页；
        // 否则先存着，等启动页进首页时再交给解析页。
        let root = UIH.keyWindow?.rootViewController
        let navMain = (root as? UINavigationController)?.viewControllers.first as? MainTabBarController
        if root is MainTabBarController || navMain != nil {
            NotificationCenter.default.post(name: .lpOpenMagnet, object: decoded)
        } else {
            pendingMagnet = decoded
        }
    }

    @objc private func retry() {
        retryButton.isHidden = true
        skipButton.isHidden = true
        statusLabel.text = "正在连接服务器…"
        spinner.startAnimating()
        probe()
    }

    @objc private func skip() {
        prefetchThenEnter()
    }

    private func probe() {
        API.shared.get("/api/v1/meta", auth: false, timeout: 8) { [weak self] r in
            guard let self = self, !self.didLeave else { return }
            switch r {
            case let .ok(d):
                self.spinner.stopAnimating()
                self.gate(d)
            case let .err(_, _, msg, _):
                self.spinner.stopAnimating()
                self.statusLabel.text = "连接失败"
                self.tipLabel.text = "\(msg)\n可重试，或先进入应用（可能拿不到最新配置）"
                self.retryButton.isHidden = false
                self.skipButton.isHidden = false
            }
        }
    }

    /// 版本门槛：强制更新停在启动页；可选更新提示后继续
    private func gate(_ meta: JSONObject?) {
        // 优先读后台「iOS 端版本」独立配置（app.version_ios）；
        // 老服务端还没下发该字段时回落读安卓那套（app.version），避免升级过渡期卡死。
        let app = meta?.lp_dict("app")
        let v = app?.lp_dict("version_ios") ?? app?.lp_dict("version")
        let latest = v?.lp_int("latest_code", 0) ?? 0
        let minCode = v?.lp_int("min_code", 0) ?? 0
        let force = v?.lp_bool("force", false) ?? false
        let cur = Prefs.shared.buildCode
        let newer = latest > 0 && cur < latest
        let must = (force && newer) || (minCode > 0 && cur < minCode)
        let url = v?.lp_string("url").trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let latestName = v?.lp_string("latest") ?? ""
        let name = latestName.isEmpty ? "新版本" : latestName
        let notes = v?.lp_string("notes") ?? ""

        var boot = Bootstrap()
        boot.meta = meta
        boot.updateHandled = true

        if must && !url.isEmpty {
            blocked = true
            let a = UIAlertController(
                title: "需要更新后才能继续使用",
                message: "发现 \(name)\n\n\(notes)\niOS 请下载新安装包后用巨魔或自签方式覆盖安装（数据会保留）。",
                preferredStyle: .alert
            )
            a.addAction(UIAlertAction(title: "立即更新", style: .default) { [weak self] _ in
                self?.openUpdate(url)
            })
            a.addAction(UIAlertAction(title: "退出", style: .destructive) { _ in exit(0) })
            present(a, animated: true)
            return
        }

        if newer && !url.isEmpty {
            statusLabel.text = "发现新版本"
            tipLabel.text = name
            let a = UIAlertController(title: "发现新版本 \(name)",
                                      message: notes.isEmpty ? "可前往下载新版安装包" : notes,
                                      preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "立即更新", style: .default) { [weak self] _ in
                self?.openUpdate(url)
            })
            a.addAction(UIAlertAction(title: "以后再说", style: .cancel) { [weak self] _ in
                self?.prefetchThenEnter(boot)
            })
            present(a, animated: true)
            return
        }

        prefetchThenEnter(boot)
    }

    private func openUpdate(_ raw: String) {
        guard let url = URL(string: raw) else {
            UIH.toast("更新地址无效")
            return
        }
        UIApplication.shared.open(url, options: [:]) { [weak self] ok in
            if !ok { self?.showUpdateManual(raw) }
        }
    }

    private func showUpdateManual(_ url: String) {
        let a = UIAlertController(title: "手动下载", message: "请复制下面的地址到浏览器打开：\n\(url)", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "复制", style: .default) { _ in
            UIPasteboard.general.string = url
            UIH.toast("已复制")
        })
        a.addAction(UIAlertAction(title: "好", style: .cancel) { [weak self] _ in
            if self?.blocked == true {
                exit(0)
            } else {
                self?.prefetchThenEnter()
            }
        })
        present(a, animated: true)
    }

    /// 并行预取首屏数据：启动页就把 plans / 用户信息 / 收藏 / 历史拉好，首页首帧即终态
    private func prefetchThenEnter(_ incoming: Bootstrap? = nil) {
        guard !didLeave else { return }
        didLeave = true
        spinner.startAnimating()
        statusLabel.text = "正在同步账号信息…"

        var boot = incoming ?? Bootstrap()
        boot.updateHandled = true
        let group = DispatchGroup()

        func fetch(_ path: String, auth: Bool, into: @escaping (JSONObject?) -> Void) {
            group.enter()
            API.shared.get(path, auth: auth, timeout: 6) { r in
                switch r {
                case let .ok(d): into(d)
                case let .err(_, _, _, d):
                    if r.code == API.CODE_NEED_LOGIN || r.status == 401 {
                        Prefs.shared.clearAuth()
                        into(nil)
                    } else {
                        into(d)   // 业务错误也落地，避免首屏一直空
                    }
                }
                group.leave()
            }
        }

        fetch("/api/v1/plans", auth: false) { boot.plans = $0 }
        if Prefs.shared.loggedIn {
            fetch("/api/v1/user/me", auth: true) { boot.me = $0 }
            fetch("/api/v1/user/fav", auth: true) { boot.fav = $0 }
            fetch("/api/v1/user/history", auth: true) { boot.hist = $0 }
        }

        group.notify(queue: .main) { [weak self] in
            self?.enter(boot)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.enter(boot)
        }
    }

    private func enter(_ boot: Bootstrap) {
        guard !didLeave else { return }
        didLeave = true
        spinner.stopAnimating()

        let state = AppState.shared
        state.boot = boot
        state.apply(meta: boot.meta)
        state.apply(plans: boot.plans)
        if Prefs.shared.loggedIn {
            state.apply(me: boot.me)
            state.fav = boot.fav
            state.history = boot.hist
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
