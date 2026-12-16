import Foundation

enum Fmt {
    static func size(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var v = Double(bytes)
        var i = 0
        while v >= 1024 && i < units.count - 1 {
            v /= 1024
            i += 1
        }
        if i == 0 { return "\(Int(v)) B" }
        return String(format: "%.1f %@", v, units[i] as NSString)
    }

    static func date(_ ts: Int64) -> String {
        guard ts > 0 else { return "—" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }

    static func shortDate(_ ts: Int64) -> String {
        guard ts > 0 else { return "—" }
        let d = Date(timeIntervalSince1970: TimeInterval(ts))
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: d)
    }

    static func left(_ seconds: Int) -> String {
        if seconds <= 0 { return "已过期" }
        if seconds < 3600 { return "\(max(1, seconds / 60)) 分钟" }
        if seconds < 86400 { return "\(seconds / 3600) 小时" }
        return "\(seconds / 86400) 天"
    }

    static func hms(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, sec)
            : String(format: "%02d:%02d", m, sec)
    }

    static func quota(used: Int, limit: Int) -> String {
        limit < 0 ? "\(used) 次 · 不限" : "\(used) / \(limit) 次"
    }
}
