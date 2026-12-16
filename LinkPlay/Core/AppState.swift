import Foundation

/// 启动页预取后一次性交给首页的数据；同时在页面间共享已落地的状态。
struct Bootstrap {
    var meta: JSONObject?
    var plans: JSONObject?
    var me: JSONObject?
    var fav: JSONObject?
    var hist: JSONObject?
    var updateHandled = true
}

final class AppState {
    static let shared = AppState()
    private init() {}

    var meta: JSONObject?
    var plans: JSONObject?
    var user: JSONObject?
    var fav: JSONObject?
    var history: JSONObject?
    var files: JSONObject?
    var lastMagnet = ""
    var boot = Bootstrap()

    var requireLogin: Bool { Prefs.shared.requireLogin }

    func apply(meta d: JSONObject?) {
        guard let d = d else { return }
        meta = d
        if let us = d.lp_dict("user_system") {
            Prefs.shared.requireLogin = us.lp_bool("require_login")
            Prefs.shared.registerOpen = us.lp_bool("register_open", true)
        }
        if let cap = d.lp_dict("captcha") {
            Prefs.shared.needCapReg = cap.lp_bool("register")
            Prefs.shared.needCapLogin = cap.lp_bool("login")
        }
        Prefs.shared.apply(app: d.lp_dict("app"))
    }

    func apply(plans d: JSONObject?) {
        guard let d = d else { return }
        plans = d
        Prefs.shared.apply(plans: d)
    }

    func apply(me d: JSONObject?) {
        guard let d = d else { return }
        if let u = d.lp_dict("user") { user = u }
    }

    func applyQuota(_ q: JSONObject?) {
        guard let q = q, var u = user else { return }
        u["quota"] = q
        user = u
    }

    func resetUser() {
        user = nil
        fav = nil
        history = nil
    }

    // MARK: - 收藏索引（与安卓端 MainActivity 的 favIdByBtih / favIdByMagnet 同口径）

    var favItems: [JSONObject] { fav?.lp_array("items") ?? [] }
    var favFolders: [JSONObject] { fav?.lp_array("folders") ?? [] }
    var favFolderApi: Bool { fav?.lp_has("folders") ?? false }
    var favFolderMax: Int { fav?.lp_int("folder_max", 30) ?? 30 }

    func favItem(byRaw raw: String) -> JSONObject? {
        let r = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !r.isEmpty else { return nil }
        let bh = lpBtihOf(r).lowercased()
        for it in favItems {
            let a = it.lp_string("btih").lowercased()
            if !bh.isEmpty, !a.isEmpty, a == bh { return it }
            if !it.lp_string("magnet").isEmpty, it.lp_string("magnet") == r { return it }
        }
        return nil
    }
}
