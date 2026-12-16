import UIKit

/// 登录 / 注册页：对齐安卓端 showLogin(startInRegister) 的全部交互。
/// - 登录 / 注册切换；注册关闭时提示并禁止提交；
/// - 图片验证码：按 needCapLogin / needCapReg 显示，点图刷新；
/// - 服务端返回 40030（需要验证码但本地开关未同步）时现场补一张并聚焦输入框；
/// - 40030 → 刷新验证码；40320 → 站点已关闭自助注册；
/// - 登录成功：保存 token / username / user，广播 lpLoggedIn + lpDataChanged，
///   历史 / 收藏 / 我的三个页面收到通知后各自强制刷新。
final class LoginViewController: UIViewController {

    private let scroll = UIScrollView()
    private let card = Theme.card()
    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let userField = UITextField()
    private let passField = UITextField()
    private let capBox = UIView()
    private let capField = UITextField()
    private let capImage = UIImageView()
    private let hintLabel = UILabel()
    private let okButton = Theme.primaryButton("登录", height: 46)
    private let switchButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)

    private var regMode = false
    private var ticket: String?
    private var busy = false
    private var capLoading = false

    init(startInRegister: Bool = false) {
        super.init(nibName: nil, bundle: nil)
        self.regMode = startInRegister
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        buildUI()
        render()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onKeyboard(_:)),
                                               name: UIResponder.keyboardWillChangeFrameNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onKeyboard(_:)),
                                               name: UIResponder.keyboardWillHideNotification,
                                               object: nil)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .darkContent }

    // MARK: - UI

    private func buildUI() {
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.keyboardDismissMode = .interactive
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        cancelButton.setTitle("取消", for: .normal)
        cancelButton.titleLabel?.font = Theme.font(15)
        cancelButton.setTitleColor(Theme.dim, for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            cancelButton.heightAnchor.constraint(equalToConstant: 36)
        ])

        card.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(card)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            card.topAnchor.constraint(equalTo: cancelButton.bottomAnchor, constant: 18),
            card.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28)
        ])

        titleLabel.font = Theme.font(24, bold: true)
        titleLabel.textColor = Theme.txt
        subLabel.font = Theme.font(13)
        subLabel.textColor = Theme.dim
        subLabel.numberOfLines = 0

        for tf in [userField, passField, capField] {
            tf.borderStyle = .none
            tf.font = Theme.font(15)
            tf.textColor = Theme.txt
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
            tf.clearsOnBeginEditing = false
            tf.backgroundColor = Theme.panel2
            tf.layer.cornerRadius = 10
            tf.layer.borderWidth = 1
            tf.layer.borderColor = UIColor.clear.cgColor
            tf.heightAnchor.constraint(equalToConstant: 46).isActive = true
            tf.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 46))
            tf.leftViewMode = .always
            tf.delegate = self
        }
        userField.placeholder = "用户名"
        userField.textContentType = .username
        userField.returnKeyType = .next
        passField.placeholder = "密码"
        passField.isSecureTextEntry = true
        passField.textContentType = .password
        passField.returnKeyType = .done
        capField.placeholder = "图片验证码"
        capField.returnKeyType = .done

        capImage.contentMode = .scaleAspectFit
        capImage.backgroundColor = Theme.panel2
        capImage.layer.cornerRadius = 10
        capImage.clipsToBounds = true
        capImage.isUserInteractionEnabled = true
        capImage.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(captchaTapped)))

        capField.translatesAutoresizingMaskIntoConstraints = false
        capImage.translatesAutoresizingMaskIntoConstraints = false
        capBox.addSubview(capField)
        capBox.addSubview(capImage)
        NSLayoutConstraint.activate([
            capField.leadingAnchor.constraint(equalTo: capBox.leadingAnchor),
            capField.topAnchor.constraint(equalTo: capBox.topAnchor),
            capField.bottomAnchor.constraint(equalTo: capBox.bottomAnchor),
            capImage.leadingAnchor.constraint(equalTo: capField.trailingAnchor, constant: 8),
            capImage.trailingAnchor.constraint(equalTo: capBox.trailingAnchor),
            capImage.topAnchor.constraint(equalTo: capBox.topAnchor),
            capImage.bottomAnchor.constraint(equalTo: capBox.bottomAnchor),
            capImage.widthAnchor.constraint(equalToConstant: 112),
            capImage.heightAnchor.constraint(equalToConstant: 46)
        ])

        hintLabel.font = Theme.font(13)
        hintLabel.textColor = Theme.err
        hintLabel.numberOfLines = 0
        hintLabel.isHidden = true

        okButton.addTarget(self, action: #selector(submit), for: .touchUpInside)

        switchButton.titleLabel?.font = Theme.font(14)
        switchButton.setTitleColor(Theme.accent, for: .normal)
        switchButton.addTarget(self, action: #selector(switchMode), for: .touchUpInside)

        let bottom = UIStackView(arrangedSubviews: [switchButton, UIView()])
        bottom.axis = .horizontal

        let stack = UIStackView(arrangedSubviews: [
            titleLabel, subLabel, userField, passField, capBox, hintLabel, okButton, bottom
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(6, after: titleLabel)
        stack.setCustomSpacing(18, after: subLabel)
        stack.setCustomSpacing(8, after: hintLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18)
        ])
    }

    private func needCaptcha() -> Bool {
        regMode ? Prefs.shared.needCapReg : Prefs.shared.needCapLogin
    }

    private func render() {
        titleLabel.text = regMode ? "注册账号" : "登录"
        okButton.setTitle(regMode ? "注册并登录" : "登录", for: .normal)
        switchButton.setTitle(regMode ? "已有账号？去登录" : "没有账号？去注册", for: .normal)
        subLabel.text = regMode
            ? "注册后即可使用免费额度"
            : "登录后可使用解析播放、云端收藏与历史"
        let need = needCaptcha()
        capBox.isHidden = !need
        hintLabel.isHidden = true
        ticket = nil
        capField.text = ""
        if need { loadCaptcha() } else { capImage.image = nil }
        if regMode && !Prefs.shared.registerOpen {
            hint("站点已关闭自助注册，请联系管理员开通", isErr: false)
        }
    }

    private func hint(_ msg: String, isErr: Bool = true) {
        hintLabel.isHidden = false
        hintLabel.text = msg
        hintLabel.textColor = isErr ? Theme.err : Theme.dim
    }

    // MARK: - 动作

    @objc private func switchMode() {
        guard !busy else { return }
        regMode.toggle()
        view.endEditing(true)
        render()
    }

    @objc private func cancelTapped() {
        view.endEditing(true)
        dismiss(animated: true)
    }

    @objc private func captchaTapped() {
        guard needCaptcha() else { return }
        loadCaptcha()
        capField.becomeFirstResponder()
    }

    @objc private func loadCaptcha() {
        guard !capLoading else { return }
        capLoading = true
        capField.text = ""
        ticket = nil
        let scene = regMode ? "register" : "login"
        API.shared.get("/api/v1/captcha?scene=\(scene)", auth: false) { [weak self] r in
            guard let self = self else { return }
            self.capLoading = false
            guard case let .ok(d) = r, let d = d else {
                if self.needCaptcha() { self.hint("验证码加载失败：\(r.message)，点图片重试") }
                return
            }
            self.ticket = d.lp_string("ticket")
            let b64 = d.lp_string("image").components(separatedBy: ",").last ?? ""
            if let data = Data(base64Encoded: b64) {
                self.capImage.image = UIImage(data: data)
            } else {
                self.capImage.image = nil
                self.hint("验证码图片解析失败，点图片重试")
            }
        }
    }

    @objc private func submit() {
        guard !busy else { return }
        let u = userField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let p = passField.text ?? ""
        if u.isEmpty || p.isEmpty { hint("用户名和密码都要填"); return }
        if regMode && !Prefs.shared.registerOpen { hint("站点已关闭自助注册"); return }
        let need = needCaptcha()
        let code = capField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if need && code.isEmpty { hint("请输入图片里的验证码"); return }
        if need && (ticket ?? "").isEmpty { hint("验证码还没加载出来，点图片重试"); return }

        busy = true
        okButton.isEnabled = false
        okButton.alpha = 0.6
        okButton.setTitle(regMode ? "注册中…" : "登录中…", for: .normal)
        view.endEditing(true)

        var body: JSONObject = ["username": u, "password": p]
        if need {
            body["captcha_ticket"] = ticket ?? ""
            body["captcha"] = code
        }
        let path = regMode ? "/api/v1/user/register" : "/api/v1/user/login"
        let wasRegister = regMode
        API.shared.post(path, body: body, auth: false) { [weak self] r in
            guard let self = self else { return }
            self.busy = false
            self.okButton.isEnabled = true
            self.okButton.alpha = 1
            self.okButton.setTitle(wasRegister ? "注册并登录" : "登录", for: .normal)
            switch r {
            case let .ok(d):
                let tk = d?.lp_string("token") ?? ""
                if tk.isEmpty { self.hint("服务器没返回登录凭证"); return }
                Prefs.shared.token = tk
                let user = d?.lp_dict("user")
                let returnedName = user?.lp_string("username") ?? ""
                Prefs.shared.username = returnedName.isEmpty ? u : returnedName
                if let user = user { AppState.shared.user = user }
                else { AppState.shared.apply(me: d) }

                let onScreen = self.presentingViewController != nil || self.navigationController?.presentingViewController != nil
                if onScreen { self.dismiss(animated: true) }
                UIH.toast(wasRegister ? "注册成功，已自动登录" : "登录成功")
                NotificationCenter.default.post(name: .lpLoggedIn, object: nil)
                NotificationCenter.default.post(name: .lpDataChanged, object: nil)
            case let .err(c, _, msg, _):
                self.hint(msg)
                if c == 40030 {
                    if wasRegister { Prefs.shared.needCapReg = true } else { Prefs.shared.needCapLogin = true }
                    self.capBox.isHidden = false
                    self.loadCaptcha()
                    self.capField.becomeFirstResponder()
                    self.hint("验证码不正确，已刷新，请重新输入")
                }
                if c == 40320 {
                    Prefs.shared.registerOpen = false
                    self.hint("站点已关闭自助注册")
                }
            }
        }
    }

    // MARK: - 键盘

    @objc private func onKeyboard(_ note: Notification) {
        guard let info = note.userInfo,
              let frame = (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let hidden = note.name == UIResponder.keyboardWillHideNotification
        let overlap = hidden ? 0 : max(0, view.bounds.height - view.convert(frame, from: nil).minY)
        scroll.contentInset.bottom = overlap
        scroll.verticalScrollIndicatorInsets.bottom = overlap
        if let tf = activeField() {
            let rect = tf.convert(tf.bounds, to: scroll)
            scroll.scrollRectToVisible(rect.insetBy(dx: 0, dy: -24), animated: true)
        }
    }

    private func activeField() -> UITextField? {
        for tf in [userField, passField, capField] where tf.isFirstResponder { return tf }
        return nil
    }
}

extension LoginViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === userField {
            passField.becomeFirstResponder()
        } else if textField === passField && needCaptcha() && !capBox.isHidden {
            capField.becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
            submit()
        }
        return true
    }
}
