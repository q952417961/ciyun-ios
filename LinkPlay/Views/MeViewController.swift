import UIKit

private var MeRowActionKey: UInt8 = 0

final class MeViewController: UIViewController {

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let nameLabel = UILabel()
    private let planLabel = UILabel()
    private let expireLabel = UILabel()
    private let quotaParse = UILabel()
    private let quotaPlay = UILabel()
    private let quotaBox = UIView()
    private let loginButton = UIButton(type: .system)
    private let logoutButton = UIButton(type: .system)
    private let redeemCard = UIView()
    private let redeemHint = UILabel()
    private let redeemCode = UITextField()
    private let redeemButton = UIButton(type: .system)
    private let versionLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的"
        view.backgroundColor = Theme.bg
        buildUI()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onAuthExpired),
                                               name: .lpAuthExpired,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onDataChanged),
                                               name: .lpDataChanged,
                                               object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshMe()
    }

    func apply(boot: Bootstrap) {
        if let me = boot.me { AppState.shared.apply(me: me) }
        if let plans = boot.plans { AppState.shared.apply(plans: plans) }
        render()
    }

    @objc private func onAuthExpired() { render() }
    @objc private func onDataChanged() { render() }

    // MARK: - UI

    private func buildUI() {
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: scroll.bottomAnchor, constant: -24),
            stack.widthAnchor.constraint(equalTo: scroll.widthAnchor, constant: -32)
        ])

        let userCard = Theme.card()
        nameLabel.font = Theme.font(20, bold: true)
        nameLabel.textColor = Theme.txt
        planLabel.font = Theme.font(14, bold: true)
        planLabel.textColor = Theme.dim
        expireLabel.font = Theme.font(12)
        expireLabel.textColor = Theme.dim
        expireLabel.numberOfLines = 0

        quotaParse.font = Theme.font(13)
        quotaParse.textColor = Theme.txt
        quotaPlay.font = Theme.font(13)
        quotaPlay.textColor = Theme.txt
        let qRow1 = row(title: "解析额度", value: quotaParse)
        let qRow2 = row(title: "播放额度", value: quotaPlay)
        let qStack = UIStackView(arrangedSubviews: [qRow1, qRow2])
        qStack.axis = .vertical
        qStack.spacing = 8
        quotaBox.addSubview(qStack)
        qStack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            qStack.leadingAnchor.constraint(equalTo: quotaBox.leadingAnchor, constant: 12),
            qStack.trailingAnchor.constraint(equalTo: quotaBox.trailingAnchor, constant: -12),
            qStack.topAnchor.constraint(equalTo: quotaBox.topAnchor, constant: 10),
            qStack.bottomAnchor.constraint(equalTo: quotaBox.bottomAnchor, constant: -10)
        ])

        let userStack = UIStackView(arrangedSubviews: [nameLabel, planLabel, expireLabel, quotaBox])
        userStack.axis = .vertical
        userStack.spacing = 8
        userStack.translatesAutoresizingMaskIntoConstraints = false
        userCard.addSubview(userStack)
        NSLayoutConstraint.activate([
            userStack.leadingAnchor.constraint(equalTo: userCard.leadingAnchor, constant: 16),
            userStack.trailingAnchor.constraint(equalTo: userCard.trailingAnchor, constant: -16),
            userStack.topAnchor.constraint(equalTo: userCard.topAnchor, constant: 16),
            userStack.bottomAnchor.constraint(equalTo: userCard.bottomAnchor, constant: -16)
        ])

        loginButton.setTitle("登录 / 注册", for: .normal)
        loginButton.titleLabel?.font = Theme.font(15, bold: true)
        loginButton.backgroundColor = Theme.accent
        loginButton.setTitleColor(.white, for: .normal)
        loginButton.layer.cornerRadius = 10
        loginButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        loginButton.addTarget(self, action: #selector(showLogin), for: .touchUpInside)

        logoutButton.setTitle("退出登录", for: .normal)
        logoutButton.titleLabel?.font = Theme.font(14)
        logoutButton.setTitleColor(Theme.err, for: .normal)
        logoutButton.addTarget(self, action: #selector(logout), for: .touchUpInside)

        redeemHint.font = Theme.font(12)
        redeemHint.textColor = Theme.dim
        redeemHint.numberOfLines = 0
        redeemCode.placeholder = "LP-XXXX-XXXX-XXXX"
        redeemCode.borderStyle = .roundedRect
        redeemCode.font = Theme.font(14)
        redeemCode.autocapitalizationType = .allCharacters
        redeemButton.setTitle("兑换", for: .normal)
        redeemButton.titleLabel?.font = Theme.font(14, bold: true)
        redeemButton.backgroundColor = Theme.accent
        redeemButton.setTitleColor(.white, for: .normal)
        redeemButton.layer.cornerRadius = 9
        redeemButton.widthAnchor.constraint(equalToConstant: 76).isActive = true
        redeemButton.addTarget(self, action: #selector(doRedeem), for: .touchUpInside)
        let redeemRow = UIStackView(arrangedSubviews: [redeemCode, redeemButton])
        redeemRow.axis = .horizontal
        redeemRow.spacing = 8
        let redeemStack = UIStackView(arrangedSubviews: [redeemHint, redeemRow])
        redeemStack.axis = .vertical
        redeemStack.spacing = 10
        redeemStack.translatesAutoresizingMaskIntoConstraints = false
        redeemCard.addSubview(redeemStack)
        NSLayoutConstraint.activate([
            redeemStack.leadingAnchor.constraint(equalTo: redeemCard.leadingAnchor, constant: 14),
            redeemStack.trailingAnchor.constraint(equalTo: redeemCard.trailingAnchor, constant: -14),
            redeemStack.topAnchor.constraint(equalTo: redeemCard.topAnchor, constant: 12),
            redeemStack.bottomAnchor.constraint(equalTo: redeemCard.bottomAnchor, constant: -12)
        ])
        redeemCard.isHidden = true

        let pwdRow = buttonRow(title: "修改密码", subtitle: "登录密码至少 6 位") { [weak self] in
            self?.changePassword()
        }
        let contactRow = buttonRow(title: "客服联系方式", subtitle: "点一下复制") { [weak self] in
            let v = Prefs.shared.contact.trimmingCharacters(in: .whitespacesAndNewlines)
            if v.isEmpty { UIH.toast("后台没有配置客服联系方式"); return }
            UIPasteboard.general.string = v
            UIH.toast("已复制：\(v)")
        }
        let siteRow = buttonRow(title: "官网", subtitle: "在浏览器打开") { [weak self] in
            self?.openSite()
        }
        let serverRow = buttonRow(title: "服务器地址", subtitle: Prefs.shared.server) { [weak self] in
            self?.setServer()
        }

        versionLabel.text = "磁云客户端 v\(Prefs.shared.appVersion)"
        versionLabel.font = Theme.font(11)
        versionLabel.textColor = Theme.dim
        versionLabel.textAlignment = .center
        versionLabel.isUserInteractionEnabled = true
        versionLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(setServer)))

        stack.addArrangedSubview(userCard)
        stack.addArrangedSubview(loginButton)
        stack.addArrangedSubview(logoutButton)
        stack.addArrangedSubview(redeemCard)
        stack.addArrangedSubview(pwdRow)
        stack.addArrangedSubview(contactRow)
        stack.addArrangedSubview(siteRow)
        stack.addArrangedSubview(serverRow)
        stack.addArrangedSubview(versionLabel)
        render()
    }

    private func row(title: String, value: UILabel) -> UIView {
        let t = UILabel()
        t.text = title
        t.font = Theme.font(13)
        t.textColor = Theme.dim
        t.widthAnchor.constraint(equalToConstant: 68).isActive = true
        let s = UIStackView(arrangedSubviews: [t, value])
        s.axis = .horizontal
        s.spacing = 8
        return s
    }

    private func buttonRow(title: String, subtitle: String, action: @escaping () -> Void) -> UIView {
        let card = Theme.card()
        let t = UILabel()
        t.text = title
        t.font = Theme.font(14, bold: true)
        t.textColor = Theme.txt
        let s = UILabel()
        s.text = subtitle
        s.font = Theme.font(11)
        s.textColor = Theme.dim
        let st = UIStackView(arrangedSubviews: [t, s])
        st.axis = .vertical
        st.spacing = 3
        st.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(st)
        NSLayoutConstraint.activate([
            st.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            st.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            st.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
            st.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10)
        ])
        card.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(rowTapped(_:))))
        objc_setAssociatedObject(card, &MeRowActionKey, action, .OBJC_ASSOCIATION_COPY_NONATOMIC)
        return card
    }

    @objc private func rowTapped(_ g: UITapGestureRecognizer) {
        guard let v = g.view else { return }
        guard let action = objc_getAssociatedObject(v, &MeRowActionKey) as? (() -> Void) else { return }
        action()
    }

    // MARK: - 数据

    private func refreshMe() {
        guard Prefs.shared.loggedIn else { render(); return }
        API.shared.get("/api/v1/user/me") { [weak self] r in
            guard let self = self else { return }
            if lpAuthExpired(r, self) { self.render(); return }
            guard case let .ok(d) = r, let d = d else { return }
            AppState.shared.apply(me: d)
            self.render()
        }
    }

    private func render() {
        let u = AppState.shared.user
        if let u = u, Prefs.shared.loggedIn {
            let name = u.lp_string("username").isEmpty ? Prefs.shared.username : u.lp_string("username")
            nameLabel.text = name.isEmpty ? "已登录" : name
            let planName = u.lp_string("plan_name").isEmpty ? u.lp_string("plan") : u.lp_string("plan_name")
            planLabel.text = planName.isEmpty ? "会员" : planName
            planLabel.textColor = (u.lp_string("plan") == "admin" || u.lp_string("role") == "admin")
                ? Theme.accent : (u.lp_bool("vip") ? Theme.vip : Theme.dim)

            if u.lp_string("plan") == "admin" || u.lp_string("role") == "admin" {
                expireLabel.text = "管理员 · 不限次数"
            } else if u.lp_bool("expired") {
                expireLabel.text = "会员已过期，已回落普通会员"
            } else if u.lp_bool("vip") {
                expireLabel.text = "会员到期：\(Fmt.date(u.lp_int64("plan_expire_at")))（剩 \(Fmt.left(u.lp_int("plan_expire_in")))）"
            } else {
                expireLabel.text = "普通会员 · 每日有免费解析额度"
            }
            quotaBox.isHidden = false
            if let q = u.lp_dict("quota") {
                quotaParse.text = Fmt.quota(used: q.lp_int("used"), limit: q.lp_int("limit", -1))
                quotaPlay.text = Fmt.quota(used: q.lp_int("play_used"), limit: q.lp_int("play_limit", -1))
            } else {
                quotaParse.text = "—"
                quotaPlay.text = "—"
            }
            loginButton.isHidden = true
            logoutButton.isHidden = false
        } else {
            nameLabel.text = "未登录"
            planLabel.text = "游客"
            planLabel.textColor = Theme.dim
            expireLabel.text = Prefs.shared.requireLogin
                ? "本站需要登录后使用" : "未登录也能解析，登录后可同步历史与额度"
            quotaBox.isHidden = true
            loginButton.isHidden = false
            logoutButton.isHidden = true
        }
        redeemCard.isHidden = !Prefs.shared.redeemEnabled
        redeemHint.text = Prefs.shared.redeemText
    }

    @objc private func showLogin() {
        guard !Prefs.shared.loggedIn else { return }
        let vc = LoginViewController()
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }

    @objc private func logout() {
        UIH.confirm(self, title: "退出登录？", message: "退出后本机不再保存登录凭证。", okTitle: "退出") { [weak self] in
            guard let self = self else { return }
            let token = Prefs.shared.token
            Prefs.shared.clearAuth()
            AppState.shared.resetUser()
            self.render()
            if !token.isEmpty {
                API.shared.post("/api/v1/user/logout", body: [:], tokenOverride: token) { _ in }
            }
            UIH.toast("已退出登录")
            NotificationCenter.default.post(name: .lpDataChanged, object: nil)
        }
    }

    @objc private func doRedeem() {
        guard Prefs.shared.loggedIn else { UIH.toast("请先登录再兑换卡密"); showLogin(); return }
        guard Prefs.shared.redeemEnabled else {
            UIH.toast(Prefs.shared.redeemText.isEmpty ? "站点已关闭卡密兑换" : Prefs.shared.redeemText)
            return
        }
        let code = redeemCode.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !code.isEmpty else { UIH.toast("请输入卡密"); return }
        guard redeemButton.isEnabled else { return }
        redeemButton.isEnabled = false
        redeemButton.setTitle("兑换中", for: .normal)
        API.shared.post("/api/v1/user/redeem", body: ["code": code]) { [weak self] r in
            guard let self = self else { return }
            self.redeemButton.isEnabled = true
            self.redeemButton.setTitle("兑换", for: .normal)
            if lpAuthExpired(r, self) { self.showLogin(); return }
            guard case let .ok(d) = r else { UIH.toast(r.message); return }
            let days = d?.lp_int("days", 0) ?? 0
            let plan = d?.lp_string("plan_name") ?? ""
            if let u = d?.lp_dict("user") { AppState.shared.user = u }
            self.redeemCode.text = ""
            self.render()
            UIH.alert(self, title: "兑换成功", msg: "已开通 \(plan)，有效期 +\(days) 天")
        }
    }

    private func changePassword() {
        guard Prefs.shared.loggedIn else { UIH.toast("请先登录"); showLogin(); return }
        let a = UIAlertController(title: "修改密码", message: nil, preferredStyle: .alert)
        a.addTextField { $0.placeholder = "当前密码"; $0.isSecureTextEntry = true }
        a.addTextField { $0.placeholder = "新密码（至少 6 位）"; $0.isSecureTextEntry = true }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.addAction(UIAlertAction(title: "确认修改", style: .default) { [weak self] _ in
            guard let self = self else { return }
            let old = a.textFields?[0].text ?? ""
            let nw = a.textFields?[1].text ?? ""
            guard nw.count >= 6 else { UIH.toast("新密码至少 6 位"); return }
            API.shared.post("/api/v1/user/password", body: ["old": old, "new": nw]) { r in
                if lpAuthExpired(r, self) { self.showLogin(); return }
                guard r.isOK else { UIH.toast(r.message); return }
                UIH.alert(self, title: "密码已修改", msg: "为安全起见需要重新登录。") { _ in
                    Prefs.shared.clearAuth()
                    AppState.shared.resetUser()
                    self.render()
                    self.showLogin()
                }
            }
        })
        present(a, animated: true)
    }

    private func openSite() {
        guard let u = URL(string: "https://www.ciyun.co") else { return }
        UIApplication.shared.open(u, options: [:]) { ok in
            if !ok { UIH.toast("没有可用的浏览器") }
        }
    }

    @objc private func setServer() {
        UIH.input(self, title: "服务器地址", hint: "https://www.ciyun.co",
                  initial: Prefs.shared.server, maxLength: 200) { [weak self] v in
            guard v.hasPrefix("http://") || v.hasPrefix("https://") else {
                UIH.toast("地址必须以 http:// 或 https:// 开头")
                return
            }
            Prefs.shared.server = v
            UIH.toast("已保存，重启 App 生效")
            self?.versionLabel.text = "服务器：\(v)\n磁云客户端 v\(Prefs.shared.appVersion)"
        }
    }
}

/// UIAlertController 的确认回调借用：给只有一个按钮的 alert 挂动作
private extension UIH {
    static func alert(_ vc: UIViewController,
                      title: String,
                      msg: String,
                      ok: @escaping (UIAlertAction) -> Void) {
        let a = UIAlertController(title: title, message: msg, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "好", style: .default, handler: ok))
        vc.present(a, animated: true)
    }
}
