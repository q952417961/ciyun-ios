import UIKit

enum UIH {
    static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }

    static func topViewController() -> UIViewController? {
        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        if let nav = top as? UINavigationController { return nav.topViewController }
        if let tab = top as? UITabBarController { return tab.selectedViewController }
        return top
    }

    /// 当前是否已经进入首页（主 Tab 已挂到窗口上）
    static func mainTabBar() -> MainTabBarController? {
        let root = keyWindow?.rootViewController
        if let tab = root as? MainTabBarController { return tab }
        if let nav = root as? UINavigationController {
            if let first = nav.viewControllers.first as? MainTabBarController { return first }
            if let tab = nav.viewControllers.first as? UITabBarController { return tab as? MainTabBarController }
        }
        return nil
    }

    static func toast(_ msg: String) {
        guard !msg.isEmpty, let win = keyWindow else { return }
        for v in win.subviews where v.tag == 99881 { v.removeFromSuperview() }
        let label = UILabel()
        label.tag = 99881
        label.text = msg
        label.font = Theme.font(14)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.78)
        label.numberOfLines = 0
        label.textAlignment = .center
        label.layer.cornerRadius = 10
        label.clipsToBounds = true
        let maxW = min(win.bounds.width - 40, 440)
        let fitting = label.sizeThatFits(CGSize(width: maxW - 28, height: 200))
        label.frame = CGRect(x: (win.bounds.width - maxW) / 2,
                             y: win.bounds.height - 140,
                             width: maxW,
                             height: min(140, fitting.height + 22))
        win.addSubview(label)
        label.alpha = 0
        UIView.animate(withDuration: 0.18, animations: { label.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.8, animations: { label.alpha = 0 }) { _ in
                label.removeFromSuperview()
            }
        }
    }

    @discardableResult
    static func alert(_ vc: UIViewController,
                      title: String,
                      msg: String,
                      okTitle: String = "知道了",
                      ok: (() -> Void)? = nil) -> UIAlertController {
        let a = UIAlertController(title: title, message: msg, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: okTitle, style: .default) { _ in ok?() })
        vc.present(a, animated: true)
        return a
    }

    static func confirm(_ vc: UIViewController,
                        title: String,
                        msg: String,
                        okTitle: String = "确定",
                        onOK: @escaping () -> Void) {
        let a = UIAlertController(title: title, message: msg, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.addAction(UIAlertAction(title: okTitle, style: .destructive) { _ in onOK() })
        vc.present(a, animated: true)
    }

    static func input(_ vc: UIViewController,
                      title: String,
                      hint: String,
                      initial: String = "",
                      maxLength: Int = 20,
                      onOK: @escaping (String) -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        a.addTextField { tf in
            tf.placeholder = hint
            tf.text = initial
            tf.font = Theme.font(15)
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.addAction(UIAlertAction(title: "确定", style: .default) { [weak vc] _ in
            let v = a.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if v.isEmpty {
                toast("名字不能为空")
                return
            }
            if v.count > maxLength {
                toast("名字最长 \(maxLength) 个字")
                return
            }
            onOK(v)
            _ = vc
        })
        vc.present(a, animated: true)
    }
}

/// 登录失效统一处理：清凭证、通知各页面回未登录态
@discardableResult
func lpAuthExpired(_ r: APIResult, _ vc: UIViewController? = nil, toastMsg: String = "登录已过期，请重新登录") -> Bool {
    guard r.code == API.CODE_NEED_LOGIN || r.status == 401 else { return false }
    Prefs.shared.clearAuth()
    AppState.shared.user = nil
    AppState.shared.fav = nil
    AppState.shared.history = nil
    NotificationCenter.default.post(name: .lpAuthExpired, object: nil)
    if let vc = vc, vc.presentedViewController != nil, vc.presentedViewController is UIAlertController {
        // 弹窗之上再 toast 也没问题，这里只是避免干扰
    }
    if !toastMsg.isEmpty { UIH.toast(toastMsg) }
    return true
}

extension Notification.Name {
    static let lpAuthExpired = Notification.Name("lpAuthExpired")
    static let lpOpenMagnet = Notification.Name("lpOpenMagnet")
    static let lpDataChanged = Notification.Name("lpDataChanged")
    static let lpLoggedIn = Notification.Name("lpLoggedIn")
}

/// 从磁力或裸 infohash 里抠 40 位 hex；32 位 base32 交给服务端归一化
func lpBtihOf(_ raw: String) -> String {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let pattern = "xt=urn:btih:([a-zA-Z0-9]+)"
    var v = s
    if let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
       let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
       let r = Range(m.range(at: 1), in: s) {
        v = String(s[r])
    }
    guard v.range(of: "^[0-9a-fA-F]{40}$", options: .regularExpression) != nil else { return "" }
    return v.uppercased()
}

/// 导航控制器：横竖屏统一由这里裁决 —— 只有播放页允许横屏，其余页面固定竖屏。
final class LPNavController: UINavigationController {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        if topViewController is PlayerViewController { return .allButUpsideDown }
        return .portrait
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        topViewController?.preferredStatusBarStyle ?? .darkContent
    }

    override var childForStatusBarStyle: UIViewController? { topViewController }
    override var childForStatusBarHidden: UIViewController? { topViewController }
}

/// 全屏弹出登录页（未登录时才弹）
func lpPresentLogin(from vc: UIViewController) {
    if Prefs.shared.loggedIn { return }
    let nav = LPNavController(rootViewController: LoginViewController())
    nav.modalPresentationStyle = .fullScreen
    vc.present(nav, animated: true)
}

/// 通用可点击卡片：替代此前用 associated object 挂闭包的写法
final class ActionCard: UIControl {
    var onTap: (() -> Void)?
    private let titleLbl = UILabel()
    private let subLbl = UILabel()

    init(title: String, subtitle: String = "") {
        super.init(frame: .zero)
        backgroundColor = Theme.panel
        layer.cornerRadius = 14
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.05
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 6

        titleLbl.text = title
        titleLbl.font = Theme.font(14, bold: true)
        titleLbl.textColor = Theme.txt
        subLbl.text = subtitle
        subLbl.font = Theme.font(11)
        subLbl.textColor = Theme.dim
        subLbl.numberOfLines = 0

        let st = UIStackView(arrangedSubviews: [titleLbl, subLbl])
        st.axis = .vertical
        st.spacing = 3
        st.isUserInteractionEnabled = false
        st.translatesAutoresizingMaskIntoConstraints = false
        addSubview(st)
        NSLayoutConstraint.activate([
            st.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            st.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            st.topAnchor.constraint(equalTo: topAnchor, constant: 11),
            st.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -11)
        ])
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setSubtitle(_ s: String) { subLbl.text = s }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.55 : 1.0 }
    }

    @objc private func tapped() { onTap?() }
}
