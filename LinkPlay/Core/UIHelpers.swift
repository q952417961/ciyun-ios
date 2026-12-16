import UIKit

enum UIH {
    static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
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
        let maxW = min(win.bounds.width - 40, 420)
        let fitting = label.sizeThatFits(CGSize(width: maxW - 28, height: 200))
        label.frame = CGRect(x: (win.bounds.width - maxW) / 2,
                             y: win.bounds.height - 140,
                             width: maxW,
                             height: min(120, fitting.height + 20))
        win.addSubview(label)
        UIView.animate(withDuration: 0.18, animations: { label.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.3, delay: 2.0, animations: { label.alpha = 0 }) { _ in
                label.removeFromSuperview()
            }
        }
    }

    @discardableResult
    static func alert(_ vc: UIViewController,
                      title: String,
                      msg: String,
                      actions: [UIAlertAction]? = nil) -> UIAlertController {
        let a = UIAlertController(title: title, message: msg, preferredStyle: .alert)
        if let actions = actions, !actions.isEmpty {
            actions.forEach { a.addAction($0) }
        } else {
            a.addAction(UIAlertAction(title: "知道了", style: .default))
        }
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
        a.addAction(UIAlertAction(title: "确定", style: .default) { _ in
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
        })
        vc.present(a, animated: true)
    }

    static func spinner(in view: UIView) -> UIActivityIndicatorView {
        let s = UIActivityIndicatorView(style: .medium)
        s.color = Theme.accent
        s.hidesWhenStopped = true
        s.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(s)
        NSLayoutConstraint.activate([
            s.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            s.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        s.startAnimating()
        return s
    }
}

/// 登录失效时各页面共用：清凭证、回未登录态，返回 true 表示已处理
func lpAuthExpired(_ r: APIResult, _ vc: UIViewController) -> Bool {
    guard r.code == API.CODE_NEED_LOGIN || r.status == 401 else { return false }
    Prefs.shared.clearAuth()
    NotificationCenter.default.post(name: .lpAuthExpired, object: nil)
    UIH.toast("登录已过期，请重新登录")
    return true
}

extension Notification.Name {
    static let lpAuthExpired = Notification.Name("lpAuthExpired")
    static let lpOpenMagnet = Notification.Name("lpOpenMagnet")
    static let lpDataChanged = Notification.Name("lpDataChanged")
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
