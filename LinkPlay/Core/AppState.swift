import Foundation

/// 启动页预取后一次性交给首页的数据；同时在页面间共享已落地的状态。
struct Bootstrap {
    var meta: JSONObject?
    var plans: JSONObject?
    var me: JSONObject?
    var fav: JSONObject?
    var hist: JSONObject?
    var updateHandled = false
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
        user = d.lp_dict("user")
    }

    func resetUser() {
        user = nil
        fav = nil
        history = nil
    }
}
