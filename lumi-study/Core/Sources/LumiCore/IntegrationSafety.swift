import Foundation
import CoreFoundation

public enum IntegrationSafety {
    public static let readTools: Set<String> = ["get_my_learning_state", "list_my_videos", "get_lesson_materials", "search_materials", "get_homework", "get_homework_question", "get_pdf_page", "search_transcript", "get_transcript", "get_video_frame"]
    public static func redact(_ value: Any, secrets: [String] = []) -> Any {
        if let dict = value as? [String: Any] {
            var result: [String: Any] = [:]
            for (key, item) in dict {
                let lower = key.lowercased()
                if ["token", "secret", "authorization", "password", "api_key", "sessionid"].contains(where: lower.contains) { continue }
                result[key] = redact(item, secrets: secrets)
            }
            return result
        }
        if let list = value as? [Any] { return list.map { redact($0, secrets: secrets) } }
        if let string = value as? String {
            // Never persist opaque URLs from the connection or tool content, including signed media URLs.
            let pattern = "https?://[^\\s\\\"<>]+"
            var safe = string.replacingOccurrences(of: pattern, with: "[liên kết riêng đã ẩn]", options: .regularExpression)
            for secret in secrets where secret.count >= 4 { safe = safe.replacingOccurrences(of: secret, with: "[bí mật đã ẩn]") }
            return safe
        }
        return value
    }
    public static func validate(arguments: [String: Any], schema: [String: Any]) throws {
        try validateValue(arguments, schema: schema, path: "Tham số")
    }
    private static func validateValue(_ value: Any, schema: [String: Any], path: String) throws {
        func fail(_ note: String) throws { throw StorageError.database(path + ": " + note) }
        if let choices = schema["enum"] as? [Any], !choices.contains(where: { String(describing: $0) == String(describing: value) }) { try fail("không thuộc các lựa chọn của schema") }
        if let branches = schema["anyOf"] as? [[String: Any]] {
            if !branches.contains(where: { (try? validateValue(value, schema: $0, path: path)) != nil }) { try fail("không đúng anyOf") }
        }
        let kind = schema["type"] as? String
        switch kind {
        case "object":
            guard let object = value as? [String: Any] else { try fail("cần JSON object"); return }
            for key in schema["required"] as? [String] ?? [] where object[key] == nil { try fail("thiếu " + key) }
            let properties = schema["properties"] as? [String: [String: Any]] ?? [:]
            for (key, item) in object {
                if let spec = properties[key] { try validateValue(item, schema: spec, path: path + "." + key) }
                else if schema["additionalProperties"] as? Bool == false { try fail("tham số không được hỗ trợ: " + key) }
            }
        case "array":
            guard let array = value as? [Any] else { try fail("cần mảng"); return }
            if let spec = schema["items"] as? [String: Any] { for item in array { try validateValue(item, schema: spec, path: path) } }
        case "string": if !(value is String) { try fail("cần chuỗi") }
        case "boolean": if let n = value as? NSNumber { if CFGetTypeID(n) != CFBooleanGetTypeID() { try fail("cần boolean") } } else { try fail("cần boolean") }
        case "integer", "number":
            guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { try fail("cần số"); return }
            if kind == "integer" && n.doubleValue.rounded() != n.doubleValue { try fail("cần số nguyên") }
            if let low = schema["minimum"] as? NSNumber, n.doubleValue < low.doubleValue { try fail("nhỏ hơn giới hạn") }
            if let high = schema["maximum"] as? NSNumber, n.doubleValue > high.doubleValue { try fail("lớn hơn giới hạn") }
        case "null": if !(value is NSNull) { try fail("cần null") }
        default: break
        }
    }
    public static func aggregateStats(from result: [String: Any]) -> [String: Any]? {
        // Never manufacture totals from streak/state. Server wrappers vary; look only for study_stats.
        if let stats = result["study_stats"] as? [String: Any] { return stats }
        for child in result.values {
            if let object = child as? [String: Any], let found = aggregateStats(from: object) { return found }
            if let list = child as? [[String: Any]] { for object in list { if let found = aggregateStats(from: object) { return found } } }
            if let text = child as? String, let bytes = text.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any], let found = aggregateStats(from: object) { return found }
        }
        return nil
    }
}
