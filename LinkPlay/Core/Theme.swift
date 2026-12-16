import UIKit

enum Theme {
    static let bg = UIColor(red: 0.97, green: 0.98, blue: 1.00, alpha: 1)
    static let panel = UIColor.white
    static let panel2 = UIColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 1)
    static let txt = UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1)
    static let dim = UIColor(red: 0.46, green: 0.49, blue: 0.55, alpha: 1)
    static let accent = UIColor(red: 0.11, green: 0.46, blue: 0.93, alpha: 1)
    static let vip = UIColor(red: 0.85, green: 0.52, blue: 0.10, alpha: 1)
    static let warn = UIColor(red: 0.90, green: 0.55, blue: 0.10, alpha: 1)
    static let err = UIColor(red: 0.86, green: 0.22, blue: 0.22, alpha: 1)
    static let ok = UIColor(red: 0.10, green: 0.62, blue: 0.36, alpha: 1)
    static let line = UIColor(red: 0.88, green: 0.90, blue: 0.93, alpha: 1)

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
}
