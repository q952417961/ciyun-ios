import Foundation

/// 服务端 JSON 对象：[String: Any]。所有字段读取都走这里，避免各处重复类型转换。
typealias JSONObject = [String: Any]

extension Dictionary where Key == String, Value == Any {

    func lp_string(_ key: String, _ fallback: String = "") -> String {
        guard let v = self[key] else { return fallback }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return fallback
    }

    func lp_int(_ key: String, _ fallback: Int = 0) -> Int {
        guard let v = self[key] else { return fallback }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) ?? fallback }
        return fallback
    }

    func lp_int64(_ key: String, _ fallback: Int64 = 0) -> Int64 {
        guard let v = self[key] else { return fallback }
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String { return Int64(s) ?? fallback }
        return fallback
    }

    func lp_double(_ key: String, _ fallback: Double = 0) -> Double {
        guard let v = self[key] else { return fallback }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) ?? fallback }
        return fallback
    }

    func lp_bool(_ key: String, _ fallback: Bool = false) -> Bool {
        guard let v = self[key] else { return fallback }
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String {
            let t = s.lowercased()
            return t == "true" || t == "1" || t == "yes"
        }
        return fallback
    }

    func lp_dict(_ key: String) -> JSONObject? {
        self[key] as? JSONObject
    }

    func lp_array(_ key: String) -> [JSONObject] {
        guard let arr = self[key] as? [Any] else { return [] }
        return arr.compactMap { $0 as? JSONObject }
    }

    func lp_has(_ key: String) -> Bool {
        self[key] != nil
    }
}

/// 把任意 [String: Any] 稳定序列化为字符串（预取数据跨页面传递用）
func lpJSONString(_ obj: JSONObject?) -> String? {
    guard let obj = obj else { return nil }
    guard let data = try? JSONSerialization.data(withJSONObject: obj, options: []) else { return nil }
    return String(data: data, encoding: .utf8)
}

func lpParseJSON(_ str: String?) -> JSONObject? {
    guard let str = str, let data = str.data(using: .utf8) else { return nil }
    guard let obj = try? JSONSerialization.jsonObject(with: data) else { return nil }
    return obj as? JSONObject
}
