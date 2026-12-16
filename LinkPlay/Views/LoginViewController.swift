import UIKit

final class LoginViewController: UIViewController {

    private let titleLabel = UILabel()
    private let subLabel = UILabel()
    private let userField = UITextField()
    private let passField = UITextField()
    private let capBox = UIView()
    private let capField = UITextField()
    private let capImage = UIImageView()
    private let hintLabel = UILabel()
    private let okButton = UIButton(type: .system)
    private let switchButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)

    private var regMode = false
    private var ticket: String?
    private var busy = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        buildUI()
        render()
    }

    private func buildUI() {
        navigationController?.setNavigationBarHidden(true, animated: false)

        titleLabel.font = Theme.font(24, bold: true)
        titleLabel.textColor = Theme.txt
        userField.placeholder = "用户名"
        passField.placeholder = "密码"
        capField.placeholder = "图片验证码"
        for tf in [userField, passField, capField] {
            tf.borderStyle = .roundedRect
            tf.font = Theme.font(15)
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
        }
        passField.isSecureTextEntry = true

        capImage.contentMode = .scaleAspectFit
        capImage.backgroundColor = Theme.panel2
        capImage.layer.cornerRadius = 6
        capImage.isUserInteractionEnabled = true
        capImage.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(loadCaptcha)))

        let capRow = UIStackView(arrangedSubviews: [capField, capImage])
        capRow.axis = .horizontal
        capRow.spacing = 8
        capImage.widthAnchor.constraint(equalToConstant: 110).isActive = true
        capImage.heightAnchor.constraint(equalToConstant: 42).isActive = true
        capBox.addSubview(capRow)
        capRow.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            capRow.leadingAnchor.constraint(equalTo: capBox.leadingAnchor),
            capRow.trailingAnchor.constraint(equalTo: capBox.trailingAnchor),
            capRow.topAnchor.constraint(equalTo: capBox.topAnchor),
            capRow.bottomAnchor.constraint(equalTo: capBox.bottomAnchor)
        ])

        subLabel.font = Theme.font(13)
        subLabel.textColor = Theme.dim
        subLabel.numberOfLines = 0
        hintLabel.font = Theme.font(13)
        hintLabel.textColor = Theme.err
        hintLabel.numberOfLines = 0
        hintLabel.isHidden = true

        okButton.setTitle("登录", for: .normal)
        okButton.titleLabel?.font = Theme.font(16, bold: true)
        okButton.backgroundColor = Theme.accent
        okButton.setTitleColor(.white, for: .normal)
        okButton.layer.cornerRadius = 10
        okButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        okButton.addTarget(self, action: #selector(submit), for: .touchUpInside)

        switchButton.titleLabel?.font = Theme.font(14)
        switchButton.addTarget(self, action: #selector(switchMode), for: .touchUpInside)
        cancelButton.setTitle("取消", for: .normal)
        cancelButton.titleLabel?.font = Theme.font(14)
        cancelButton.setTitleColor(Theme.dim, for: .normal)
        cancelButton.addTarget(self, action: #selector(cancel), for: .touchUpInside)

        let bottom = UIStackView(arrangedSubviews: [switchButton, UIView(), cancelButton])
        bottom.axis = .horizontal

        let stack = UIStackView(arrangedSubviews: [
            titleLabel, subLabel, userField, passField, capBox, hintLabel, okButton, bottom
        ])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -26),
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 50)
        ])
    }

    private func needCaptcha() -> Bool { regMode ? Prefs.shared.needCapReg : Prefs.shared.needCapLogin }

    private func render() {
        titleLabel.text = regMode ? "注册账号" : "登录"
        okButton.setTitle(regMode ? "注册并登录" : "登录", for: .normal)
        switchButton.setTitle(regMode ? "已有账号？去登录" : "没有账号？去注册", for: .normal)
        subLabel.text = regMode ? "注册后即可使用免费额度" : "登录后可使用解析播放、云端收藏与历史"
        capBox.isHidden = !needCaptcha()
        hintLabel.isHidden = true
        if regMode && !Prefs.shared.registerOpen {
            hint("站点已关闭自助注册，请联系管理员开通", false)
        }
        if needCaptcha() { loadCaptcha() }
    }

    private func hint(_ msg: String, _ isErr: Bool = true) {
        hintLabel.isHidden = false
        hintLabel.text = msg
        hintLabel.textColor = isErr ? Theme.err : Theme.dim
    }

    @objc private func switchMode() {
        regMode.toggle()
        render()
    }

    @objc private func cancel() { dismiss(animated: true) }

    @objc func loadCaptcha() {
        capField.text = ""
        ticket = nil
        let scene = regMode ? "register" : "login"
        API.shared.get("/api/v1/captcha?scene=\(scene)", auth: false) { [weak self] r in
            guard let self = self else { return }
            guard case let .ok(d) = r, let d = d else { return }
            self.ticket = d.lp_string("ticket")
            let b64 = d.lp_string("image").components(separatedBy: ",").last ?? ""
            guard let data = Data(base64Encoded: b64) else { return }
            self.capImage.image = UIImage(data: data)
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
        okButton.setTitle(regMode ? "注册中…" : "登录中…", for: .normal)
        view.endEditing(true)

        var body: JSONObject = ["username": u, "password": p]
        if need {
            body["captcha_ticket"] = ticket ?? ""
            body["captcha"] = code
        }
        let path = regMode ? "/api/v1/user/register" : "/api/v1/user/login"
        API.shared.post(path, body: body, auth: false) { [weak self] r in
            guard let self = self else { return }
            self.busy = false
            self.okButton.isEnabled = true
            self.okButton.setTitle(self.regMode ? "注册并登录" : "登录", for: .normal)
            switch r {
            case let .ok(d):
                let tk = d?.lp_string("token") ?? ""
                if tk.isEmpty { self.hint("服务器没返回登录凭证"); return }
                Prefs.shared.token = tk
                let returnedName = d?.lp_dict("user")?.lp_string("username") ?? ""
                Prefs.shared.username = returnedName.isEmpty ? u : returnedName
                AppState.shared.user = d?.lp_dict("user")
                self.dismiss(animated: true)
                UIH.toast(self.regMode ? "注册成功，已自动登录" : "登录成功")
                NotificationCenter.default.post(name: .lpDataChanged, object: nil)
                NotificationCenter.default.post(name: .lpLoggedIn, object: nil)
            case let .err(c, _, msg, _):
                self.hint(msg)
                if c == 40030 {
                    if self.regMode { Prefs.shared.needCapReg = true } else { Prefs.shared.needCapLogin = true }
                    self.capBox.isHidden = false
                    self.capField.becomeFirstResponder()
                    self.loadCaptcha()
                    self.hint("验证码不正确，已刷新，请重新输入")
                }
                if c == 40320 { self.hint("站点已关闭自助注册") }
            }
        }
    }
}

extension Notification.Name {
    static let lpLoggedIn = Notification.Name("lpLoggedIn")
}
