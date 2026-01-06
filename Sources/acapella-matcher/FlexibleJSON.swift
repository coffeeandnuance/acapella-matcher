import Foundation

enum FlexibleJSON {
    static func string(from value: Any?) -> String? {
        switch value {
        case let string as String:
            return string
        case let int as Int:
            return String(int)
        case let double as Double:
            if double == floor(double) {
                return String(Int(double))
            }
            return String(double)
        case let array as [Any]:
            return string(from: array.first)
        default:
            return nil
        }
    }

    static func stringArray(from value: Any?) -> [String] {
        switch value {
        case let strings as [String]:
            return strings
        case let array as [Any]:
            return array.compactMap { string(from: $0) }
        case let string as String:
            return [string]
        default:
            return []
        }
    }

    static func int(from value: Any?) -> Int? {
        switch value {
        case let int as Int:
            return int
        case let string as String:
            return Int(string)
        case let double as Double:
            return Int(double)
        default:
            return nil
        }
    }
}
