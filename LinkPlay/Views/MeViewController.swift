import UIKit

/// 「我的」页：对齐安卓端 renderMe / renderGuest / doRedeem / showPasswordDialog / confirmLogout。
/// - 启动页预取的 /user/me 通过 apply(boot:) 同步落地，首帧即终态；
/// - 登录态 4s TTL 内不重复拉取，失败不占 TTL；
/// - 卡密兑换卡片完全由 /plans 的 redeem.enabled 决定（缺省隐藏）；
/// - 客服一行后台配了才显示，点一下复制；官网走系统浏览器；
/// - 服务地址固定 https://www.ciyun.co（与安卓一致），不再提供可改入口。
final class MeViewController: UIViewController {

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let nameLabel = UILabel()
    private let planLabel = UILabel()
    private let expireLabel = UILabel()
    private let quotaParse = UILabel()
    private let quotaPlay = UILabel()
    private let quotaBox = UIView()
    private let loginButton = Theme.primaryButton("登录 / 注册", height: 46)
    private let logoutButton = UIButton(type: .system)
    private let redeemCard = Theme.card()
    private let redeemHint = UILabel()
    private let redeemCode = UITextField()
    private let redeemButton = UIButton(type: .system)
    private lazy var contactRow = ActionCard(title: "客服联系方式", subtitle: "点一下复制")
    private lazy var siteRow = ActionCard(title: "官网", subtitle: "在浏览器打开 https://www.ciyun.co")
    private let versionLabel = UILabel()

    private var lastMeAt = Date.distantPast
    private var meSeq = 0
    private var redeemed = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "我的"
        view.backgroundColor = Theme.bg
        buildUI()
        NotificationCenter.default.addObserver(self, selector: #selector(onAuthExpired), name: .lpAuthExpired, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onDataChanged), name: .lpDataChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onLoggedIn), name: .lpLoggedIn, object: nil)
        render()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
        refreshMe(force: false)
    }

    // MARK: - 外部入口

    func apply(boot: Bootstrap) {
        if let me = boot.me {
            AppState.shared.apply(me: me)
            lastMeAt = Date()
        }
        if let plans = boot.plans { AppState.shared.apply(plans: plans) }
        render()
    }

    @objc private func onAuthExpired() {
        lastMeAt = .distantPast
        render()
    }

    @objc private func onDataChanged() { render() }

    @objc private func onLoggedIn() {
        lastMeAt = .distantPast
        refreshMe(force: true)
    }

    // MARK: - UI

    private func buildUI() {
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.alwaysBounceVertical = true
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32)
        ])

        // 账号卡片
        let userCard = Theme.card()
        nameLabel.font = Theme.font(22, bold: true)
        nameLabel.textColor = Theme.txt
        planLabel.font = Theme.font(14, bold: true)
        planLabel.textColor = Theme.dim
        expireLabel.font = Theme.font(12)
        expireLabel.textColor = Theme.dim
        expireLabel.numberOfLines = 0

        quotaParse.font = Theme.font(14, bold: true)
        quotaParse.textColor = Theme.txt
        quotaParse.textAlignment = .right
        quotaPlay.font = Theme.font(14, bold: true)
        quotaPlay.textColor = Theme.txt
        quotaPlay.textAlignment = .right

        let qBox = UIView()
        qBox.backgroundColor = Theme.panel2
        qBox.layer.cornerRadius = 10
        let qRow1 = quotaRow(title: "解析额度", value: quotaParse)
        let qRow2 = quotaRow(title: "播放额度", value: quotaPlay)
        let qStack = UIStackView(arrangedSubviews: [qRow1, qRow2])
        qStack.axis = .vertical
        qStack.spacing = 8
        qStack.translatesAutoresizingMaskIntoConstraints = false
        qBox.addSubview(qStack)
        NSLayoutConstraint.activate([
            qStack.leadingAnchor.constraint(equalTo: qBox.leadingAnchor, constant: 12),
            qStack.trailingAnchor.constraint(equalTo: qBox.trailingAnchor, constant: -12),
            qStack.topAnchor.constraint(equalTo: qBox.topAnchor, constant: 10),
            qStack.bottomAnchor.constraint(equalTo: qBox.bottomAnchor, constant: -10)
        ])
        quotaBox.addSubview(qBox)
        qBox.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            qBox.leadingAnchor.constraint(equalTo: quotaBox.leadingAnchor),
            qBox.trailingAnchor.constraint(equalTo: quotaBox.trailingAnchor),
            qBox.topAnchor.constraint(equalTo: quotaBox.topAnchor),
            qBox.bottomAnchor.constraint(equalTo: quotaBox.bottomAnchor)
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

        loginButton.addTarget(self, action: #selector(showLogin), for: .touchUpInside)

        logoutButton.setTitle("退出登录", for: .normal)
        logoutButton.titleLabel?.font = Theme.font(15, bold: true)
        logoutButton.setTitleColor(Theme.err, for: .normal)
        logoutButton.backgroundColor = Theme.panel
        logoutButton.layer.cornerRadius = 12
        logoutButton.layer.borderWidth = 1
        logoutButton.layer.borderColor = Theme.line.cgColor
        logoutButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        logoutButton.addTarget(self, action: #selector(logoutTapped), for: .touchUpInside)

        // 卡密兑换卡片
        redeemHint.font = Theme.font(12)
        redeemHint.textColor = Theme.dim
        redeemHint.numberOfLines = 0

        redeemCode.placeholder = "LP-XXXX-XXXX-XXXX"
        redeemCode.font = Theme.font(15)
        redeemCode.textColor = Theme.txt
        redeemCode.autocapitalizationType = .allCharacters
        redeemCode.autocorrectionType = .no
        redeemCode.returnKeyType = .done
        redeemCode.backgroundColor = Theme.panel2
        redeemCode.layer.cornerRadius = 10
        redeemCode.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 44))
        redeemCode.leftViewMode = .always
        redeemCode.delegate = self
        redeemCode.heightAnchor.constraint(equalToConstant: 44).isActive = true

        redeemButton.setTitle("兑换", for: .normal)
        redeemButton.titleLabel?.font = Theme.font(15, bold: true)
        redeemButton.backgroundColor = Theme.accent
        redeemButton.setTitleColor(.white, for: .normal)
        redeemButton.layer.cornerRadius = 10
        redeemButton.widthAnchor.constraint(equalToConstant: 78).isActive = true
        redeemButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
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
            redeemStack.topAnchor.constraint(equalTo: redeemCard.topAnchor, constant: 14),
            redeemStack.bottomAnchor.constraint(equalTo: redeemCard.bottomAnchor, constant: -14)
        ])

        // 功能行
        let pwdRow = ActionCard(title: "修改密码", subtitle: "登录密码至少 6 位")
        pwdRow.onTap = { [weak self] in self?.changePassword() }

        contactRow.onTap = { [weak self] in self?.copyContact() }
        siteRow.onTap = { [weak self] in self?.openSite() }

        versionLabel.text = "磁云客户端 v\(Prefs.shared.appVersion)"
        versionLabel.font = Theme.font(12)
        versionLabel.textColor = Theme.dim
        versionLabel.textAlignment = .center
        versionLabel.numberOfLines = 0

        stack.addArrangedSubview(userCard)
        stack.addArrangedSubview(loginButton)
        stack.addArrangedSubview(logoutButton)
        stack.addArrangedSubview(redeemCard)
        stack.addArrangedSubview(pwdRow)
        stack.addArrangedSubview(contactRow)
        stack.addArrangedSubview(siteRow)
        stack.addArrangedSubview(versionLabel)
        stack.setCustomSpacing(8, after: logoutButton)
        stack.setCustomSpacing(8, after: versionLabel)
    }

    private func quotaRow(title: String, value: UILabel) -> UIView {
        let t = UILabel()
        t.text = title
        t.font = Theme.font(13)
        t.textColor = Theme.dim
        let s = UIStackView(arrangedSubviews: [t, value])
        s.axis = .horizontal
        s.alignment = .center
        s.spacing = 8
        value.setContentHuggingPriority(.required, for: .horizontal)
        return s
    }

    // MARK: - 数据

    private func refreshMe(force: Bool) {
        guard Prefs.shared.loggedIn else {
            render()
            return
        }
        let now = Date()
        if !force && now.timeIntervalSince(lastMeAt) < 4 { return }
        lastMeAt = now
        meSeq += 1
        let seq = meSeq
        API.shared.get("/api/v1/user/me") { [weak self] r in
            guard let self = self, seq == self.meSeq else { return }
            if lpAuthExpired(r, self) { self.render(); return }
            switch r {
            case let .ok(d):
                AppState.shared.apply(me: d)
                self.render()
            case .err:
                self.lastMeAt = .distantPast // 失败不占 TTL，下次进页面还能重试
                self.render()
            }
        }
    }

    private func render() {
        let loggedIn = Prefs.shared.loggedIn
        let u = loggedIn ? AppState.shared.user : nil
        if let u = u {
            let name = u.lp_string("username")
            nameLabel.text = name.isEmpty ? (Prefs.shared.username.isEmpty ? "已登录" : Prefs.shared.username) : name
            let planName = u.lp_string("plan_name").isEmpty ? u.lp_string("plan") : u.lp_string("plan_name")
            planLabel.text = planName.isEmpty ? "会员" : planName
            let isAdmin = u.lp_string("plan") == "admin" || u.lp_string("role") == "admin"
            let vip = u.lp_bool("vip")
            planLabel.textColor = isAdmin ? Theme.accent : (vip ? Theme.vip : Theme.dim)

            if isAdmin {
                expireLabel.text = "管理员 · 不限次数"
            } else if u.lp_bool("expired") {
                expireLabel.text = "会员已过期，已回落普通会员"
            } else if vip {
                expireLabel.text = "会员到期：\(Fmt.date(u.lp_int64("plan_expire_at")))（剩 \(Fmt.left(u.lp_int("plan_expire_in")))）"
            } else {
                expireLabel.text = "普通会员 · 每日有免费解析额度"
            }

            if let q = u.lp_dict("quota") {
                quotaBox.isHidden = false
                let limit = q.lp_int("limit", -1)
                let used = q.lp_int("used", 0)
                let plimit = q.lp_int("play_limit", -1)
                let pused = q.lp_int("play_used", 0)
                quotaParse.text = Fmt.quota(used: used, limit: limit)
                quotaParse.textColor = (limit >= 0 && used >= limit) ? Theme.warn : Theme.txt
                quotaPlay.text = Fmt.quota(used: pused, limit: plimit)
                quotaPlay.textColor = (plimit >= 0 && pused >= plimit) ? Theme.warn : Theme.txt
            } else {
                quotaBox.isHidden = true
            }
            loginButton.isHidden = true
            logoutButton.isHidden = false
        } else {
            nameLabel.text = "未登录"
            planLabel.text = "游客"
            planLabel.textColor = Theme.dim
            expireLabel.text = Prefs.shared.requireLogin
                ? "本站需要登录后使用"
                : "未登录也能解析，登录后可同步历史与额度"
            quotaBox.isHidden = true
            loginButton.isHidden = false
            logoutButton.isHidden = true
        }

        redeemCard.isHidden = !Prefs.shared.redeemEnabled
        if Prefs.shared.redeemEnabled {
            redeemHint.text = Prefs.shared.redeemText.isEmpty ? "输入卡密兑换会员时长" : Prefs.shared.redeemText
        }
        let contact = Prefs.shared.contact.trimmingCharacters(in: .whitespacesAndNewlines)
        contactRow.isHidden = contact.isEmpty
        contactRow.setSubtitle("点一下复制：\(contact)")
        versionLabel.text = "磁云客户端 v\(Prefs.shared.appVersion)"
    }

    // MARK: - 动作

    @objc private func showLogin() {
        guard !Prefs.shared.loggedIn else { return }
        lpPresentLogin(from: self)
    }

    @objc private func logoutTapped() {
        view.endEditing(true)
        UIH.confirm(self, title: "退出登录？", msg: "退出后本机不再保存登录凭证。", okTitle: "退出") { [weak self] in
            guard let self = self else { return }
            // 先记住旧 token 再清本地：logout 请求需要带上它，服务端会话才能注销
            let oldToken = Prefs.shared.token
            Prefs.shared.clearAuth()
            AppState.shared.resetUser()
            self.lastMeAt = .distantPast
            self.render()
            if !oldToken.isEmpty {
                API.shared.post("/api/v1/user/logout", body: [:], tokenOverride: oldToken) { _ in }
            }
            NotificationCenter.default.post(name: .lpAuthExpired, object: nil)
            NotificationCenter.default.post(name: .lpDataChanged, object: nil)
            UIH.toast("已退出登录")
        }
    }

    @objc private func doRedeem() {
        guard Prefs.shared.loggedIn else {
            UIH.toast("请先登录再兑换卡密")
            showLogin()
            return
        }
        guard Prefs.shared.redeemEnabled else {
            UIH.toast(Prefs.shared.redeemText.isEmpty ? "站点已关闭卡密兑换" : Prefs.shared.redeemText)
            return
        }
        let code = (redeemCode.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else {
            UIH.toast("请输入卡密（形如 LP-XXXX-XXXX-XXXX）")
            return
        }
        guard !redeemed else { return }
        redeemed = true
        redeemButton.isEnabled = false
        redeemButton.alpha = 0.6
        redeemButton.setTitle("兑换中…", for: .normal)
        view.endEditing(true)
        API.shared.post("/api/v1/user/redeem", body: ["code": code]) { [weak self] r in
            guard let self = self else { return }
            self.redeemed = false
            self.redeemButton.isEnabled = true
            self.redeemButton.alpha = 1
            self.redeemButton.setTitle("兑换", for: .normal)
            if lpAuthExpired(r, self) { self.showLogin(); return }
            switch r {
            case let .ok(d):
                let days = d?.lp_int("days", 0) ?? 0
                let plan = d?.lp_string("plan_name") ?? ""
                if let u = d?.lp_dict("user") {
                    AppState.shared.user = u
                } else {
                    AppState.shared.apply(me: d)
                }
                self.redeemCode.text = ""
                self.lastMeAt = Date()
                self.render()
                UIH.alert(self, title: "兑换成功",
                          msg: "已开通 \(plan)，有效期 +\(days) 天（原有剩余时长自动叠加）",
                          okTitle: "好")
                NotificationCenter.default.post(name: .lpDataChanged, object: nil)
            case .err:
                UIH.toast(r.message)
            }
        }
    }

    private func changePassword() {
        guard Prefs.shared.loggedIn else { UIH.toast("请先登录"); showLogin(); return }
        let a = UIAlertController(title: "修改密码", message: nil, preferredStyle: .alert)
        a.addTextField { tf in
            tf.placeholder = "当前密码"
            tf.isSecureTextEntry = true
            tf.font = Theme.font(15)
        }
        a.addTextField { tf in
            tf.placeholder = "新密码（至少 6 位）"
            tf.isSecureTextEntry = true
            tf.font = Theme.font(15)
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.addAction(UIAlertAction(title: "确认修改", style: .default) { [weak self, weak a] _ in
            guard let self = self else { return }
            let old = a?.textFields?[0].text ?? ""
            let nw = a?.textFields?[1].text ?? ""
            guard nw.count >= 6 else {
                UIH.toast("新密码至少 6 位")
                return
            }
            if old.isEmpty {
                UIH.toast("请输入当前密码")
                return
            }
            API.shared.post("/api/v1/user/password", body: ["old": old, "new": nw]) { r in
                if lpAuthExpired(r, self) { self.showLogin(); return }
                switch r {
                case .ok:
                    let done = UIAlertController(title: "密码已修改", message: "为安全起见需要重新登录。", preferredStyle: .alert)
                    done.addAction(UIAlertAction(title: "去登录", style: .default) { [weak self] _ in
                        guard let self = self else { return }
                        Prefs.shared.clearAuth()
                        AppState.shared.resetUser()
                        self.lastMeAt = .distantPast
                        self.render()
                        NotificationCenter.default.post(name: .lpAuthExpired, object: nil)
                        NotificationCenter.default.post(name: .lpDataChanged, object: nil)
                        self.showLogin()
                    })
                    self.present(done, animated: true)
                case .err:
                    UIH.toast(r.message)
                }
            }
        })
        present(a, animated: true)
    }

    private func copyContact() {
        let v = Prefs.shared.contact.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else {
            UIH.toast("后台没有配置客服联系方式")
            return
        }
        UIPasteboard.general.string = v
        UIH.toast("已复制：\(v)")
    }

    private func openSite() {
        guard let u = URL(string: Prefs.shared.server) else { return }
        UIApplication.shared.open(u, options: [:]) { ok in
            if !ok { UIH.toast("没有可用的浏览器") }
        }
    }
}

extension MeViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        doRedeem()
        return true
    }
}
