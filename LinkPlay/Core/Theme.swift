import UIKit

enum Theme {
    static let bg = UIColor(red: 0.965, green: 0.973, blue: 0.988, alpha: 1)
    static let panel = UIColor.white
    static let panel2 = UIColor(red: 0.937, green: 0.949, blue: 0.969, alpha: 1)
    static let txt = UIColor(red: 0.118, green: 0.133, blue: 0.169, alpha: 1)
    static let dim = UIColor(red: 0.463, green: 0.494, blue: 0.549, alpha: 1)
    static let accent = UIColor(red: 0.110, green: 0.459, blue: 0.929, alpha: 1)
    static let vip = UIColor(red: 0.851, green: 0.522, blue: 0.102, alpha: 1)
    static let warn = UIColor(red: 0.898, green: 0.549, blue: 0.102, alpha: 1)
    static let err = UIColor(red: 0.859, green: 0.220, blue: 0.220, alpha: 1)
    static let ok = UIColor(red: 0.102, green: 0.620, blue: 0.361, alpha: 1)
    static let line = UIColor(red: 0.882, green: 0.902, blue: 0.933, alpha: 1)

    static func font(_ size: CGFloat, bold: Bool = false) -> UIFont {
        bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
    }

    static func card() -> UIView {
        let v = UIView()
        v.backgroundColor = panel
        v.layer.cornerRadius = 14
        v.layer.shadowColor = UIColor.black.cgColor
        v.layer.shadowOpacity = 0.05
        v.layer.shadowOffset = CGSize(width: 0, height: 2)
        v.layer.shadowRadius = 6
        return v
    }

    static func primaryButton(_ title: String, height: CGFloat = 44) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = Theme.font(15, bold: true)
        b.backgroundColor = Theme.accent
        b.setTitleColor(.white, for: .normal)
        b.layer.cornerRadius = 10
        b.heightAnchor.constraint(equalToConstant: height).isActive = true
        return b
    }

    static func plainLabel(_ text: String = "", size: CGFloat = 14, bold: Bool = false, color: UIColor = Theme.txt) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = Theme.font(size, bold: bold)
        l.textColor = color
        l.numberOfLines = 0
        return l
    }
}
