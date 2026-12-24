import Foundation

struct WidgetSummary: Codable {
    #if DEBUG
    static let recordURL = URL(string: "kethe-debug://record")!
    #else
    static let recordURL = URL(string: "kethe://record")!
    #endif

    let date: Date
    let income: String
    let expense: String

    private static var storage: UserDefaults? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "WidgetGroup") as? String else { return nil }
        return UserDefaults(suiteName: group)
    }

    static var current: Self? {
        get {
            guard let data = storage?.data(forKey: "summary") else { return nil }
            return try? JSONDecoder().decode(Self.self, from: data)
        }
        set {
            if let newValue {
                storage?.set(try? JSONEncoder().encode(newValue), forKey: "summary")
            } else {
                storage?.removeObject(forKey: "summary")
            }
        }
    }

    static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }
}
