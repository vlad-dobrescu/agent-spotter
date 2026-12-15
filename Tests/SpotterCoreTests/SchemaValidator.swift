import Foundation

/// Minimal JSON Schema validator for the subset used by `schemas/report-v1.json`:
/// type (string or array), const, enum, properties, required, additionalProperties (false or schema),
/// items, minItems, minimum, pattern, $ref to #/$defs/*.
struct SchemaValidator {
    let root: [String: Any]

    init(schemaURL: URL) throws {
        root = try JSONSerialization.jsonObject(with: Data(contentsOf: schemaURL)) as! [String: Any]
    }

    func validate(_ instance: Any) -> [String] {
        var errors: [String] = []
        check(instance, root, path: "$", &errors)
        return errors
    }

    private func resolve(_ schema: [String: Any]) -> [String: Any] {
        guard let ref = schema["$ref"] as? String, ref.hasPrefix("#/$defs/") else { return schema }
        let name = String(ref.dropFirst("#/$defs/".count))
        return (root["$defs"] as! [String: Any])[name] as! [String: Any]
    }

    private func typeMatches(_ t: String, _ v: Any) -> Bool {
        switch t {
        case "string": return v is String
        case "boolean": return (v as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } ?? false
        case "integer":
            guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return false }
            return n.doubleValue == n.doubleValue.rounded()
        case "number": return (v as? NSNumber).map { CFGetTypeID($0) != CFBooleanGetTypeID() } ?? false
        case "object": return v is [String: Any]
        case "array": return v is [Any]
        case "null": return v is NSNull
        default: return false
        }
    }

    private func check(_ v: Any, _ raw: [String: Any], path: String, _ errors: inout [String]) {
        let s = resolve(raw)
        if let t = s["type"] as? String, !typeMatches(t, v) {
            errors.append("\(path): expected \(t)")
            return
        }
        if let ts = s["type"] as? [String], !ts.contains(where: { typeMatches($0, v) }) {
            errors.append("\(path): expected one of \(ts)")
            return
        }
        if let c = s["const"] as? String, (v as? String) != c {
            errors.append("\(path): expected const \(c)")
        }
        if let e = s["enum"] as? [String], !e.contains((v as? String) ?? "\u{0}") {
            errors.append("\(path): \(v) not in enum \(e)")
        }
        if let pat = s["pattern"] as? String, let str = v as? String,
            str.range(of: pat, options: .regularExpression) == nil
        {
            errors.append("\(path): does not match pattern")
        }
        if let min = s["minimum"] as? Double, let n = v as? NSNumber, n.doubleValue < min {
            errors.append("\(path): below minimum \(min)")
        }
        if let arr = v as? [Any] {
            if let m = s["minItems"] as? Int, arr.count < m {
                errors.append("\(path): fewer than \(m) items")
            }
            if let items = s["items"] as? [String: Any] {
                for (i, x) in arr.enumerated() { check(x, items, path: "\(path)[\(i)]", &errors) }
            }
        }
        if let obj = v as? [String: Any] {
            let props = s["properties"] as? [String: Any] ?? [:]
            for r in (s["required"] as? [String]) ?? [] where obj[r] == nil {
                errors.append("\(path): missing \(r)")
            }
            for (k, x) in obj {
                if let p = props[k] as? [String: Any] {
                    check(x, p, path: "\(path).\(k)", &errors)
                } else if let ap = s["additionalProperties"] as? Bool, ap == false {
                    errors.append("\(path): unexpected property \(k)")
                } else if let ap = s["additionalProperties"] as? [String: Any] {
                    check(x, ap, path: "\(path).\(k)", &errors)
                }
            }
        }
    }
}
