import Foundation

/// 本地轻量存储：只存登录凭证、站点开关缓存与版本信息。
/// 服务地址与安卓端保持一致：写死 https://www.ciyun.co，不读也不允许用户改。
final class Prefs {
    static let shared = Prefs()
    private let ud = UserDefaults.standard

    let server = "https://www.ciyun.co"

    private enum K {
        static let token = "lp_token"
        static let username = "lp_username"
        static let requireLogin = "lp_require_login"
        static let registerOpen = "lp_register_open"
        static let captchaReg = "lp_captcha_reg"
        static let captchaLogin = "lp_captcha_login"
        static let redeemEnabled = "lp_redeem_enabled"
        static let redeemText = "lp_redeem_text"
        static let noticeOn = "lp_notice_on"
        static let noticeTitle = "lp_notice_title"
        static let noticeText = "lp_notice_text"
        static let maintOn = "lp_maint_on"
        static let maintText = "lp_maint_text"
        static let parseEnabled = "lp_parse_enabled"
        static let contact = "lp_contact"
    }

    var token: String {
        get { ud.string(forKey: K.token) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.token) }
    }

    var username: String {
        get { ud.string(forKey: K.username) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.username) }
    }

    var loggedIn: Bool { !token.isEmpty }

    var requireLogin: Bool {
        get { ud.bool(forKey: K.requireLogin) }
        set { ud.set(newValue, forKey: K.requireLogin) }
    }

    var registerOpen: Bool {
        get { ud.object(forKey: K.registerOpen) == nil ? true : ud.bool(forKey: K.registerOpen) }
        set { ud.set(newValue, forKey: K.registerOpen) }
    }

    var needCapReg: Bool {
        get { ud.bool(forKey: K.captchaReg) }
        set { ud.set(newValue, forKey: K.captchaReg) }
    }

    var needCapLogin: Bool {
        get { ud.bool(forKey: K.captchaLogin) }
        set { ud.set(newValue, forKey: K.captchaLogin) }
    }

    var redeemEnabled: Bool {
        get { ud.bool(forKey: K.redeemEnabled) }
        set { ud.set(newValue, forKey: K.redeemEnabled) }
    }

    var redeemText: String {
        get { ud.string(forKey: K.redeemText) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.redeemText) }
    }

    var noticeOn: Bool {
        get { ud.bool(forKey: K.noticeOn) }
        set { ud.set(newValue, forKey: K.noticeOn) }
    }

    var noticeTitle: String {
        get { ud.string(forKey: K.noticeTitle) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.noticeTitle) }
    }

    var noticeText: String {
        get { ud.string(forKey: K.noticeText) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.noticeText) }
    }

    var maintOn: Bool {
        get { ud.bool(forKey: K.maintOn) }
        set { ud.set(newValue, forKey: K.maintOn) }
    }

    var maintText: String {
        get { ud.string(forKey: K.maintText) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.maintText) }
    }

    var parseEnabled: Bool {
        get { ud.object(forKey: K.parseEnabled) == nil ? true : ud.bool(forKey: K.parseEnabled) }
        set { ud.set(newValue, forKey: K.parseEnabled) }
    }

    var contact: String {
        get { ud.string(forKey: K.contact) ?? "" }
        set { ud.set(newValue.isEmpty ? nil : newValue, forKey: K.contact) }
    }

    /// 本客户端的更新比对码（与后台 app.version_ios.latest_code / Android versionCode 同口径）
    var buildCode: Int {
        let fromPlist = Bundle.main.object(forInfoDictionaryKey: "LPBuildCode") as? String ?? ""
        return Int(fromPlist) ?? 74
    }

    var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.1"
        return "\(v)（\(buildCode)）"
    }

    func clearAuth() {
        token = ""
        username = ""
    }

    /// 把 meta.app 落到本地缓存（公告 / 维护 / 解析开关 / 客服）
    func apply(app: JSONObject?) {
        guard let app = app else { return }
        if let nt = app.lp_dict("notice") {
            noticeOn = nt.lp_bool("enabled")
            noticeTitle = nt.lp_string("title")
            noticeText = nt.lp_string("text")
        }
        if let mt = app.lp_dict("maintenance") {
            maintOn = mt.lp_bool("enabled")
            maintText = mt.lp_string("text")
        }
        parseEnabled = app.lp_bool("parse_enabled", true)
        contact = app.lp_string("contact")
    }

    /// 把 plans 落地：注册 / 验证码 / 卡密兑换开关
    func apply(plans: JSONObject?) {
        guard let plans = plans else { return }
        registerOpen = plans.lp_bool("register_open", true)
        if let rs = plans.lp_dict("redeem") {
            // 缺省按关闭：宁可晚出现，也不能先把入口露出来再收回去
            redeemEnabled = rs.lp_bool("enabled", false)
            redeemText = rs.lp_string("text")
        }
        if let cap = plans.lp_dict("captcha") {
            needCapReg = cap.lp_bool("register")
            needCapLogin = cap.lp_bool("login")
        }
    }
}
