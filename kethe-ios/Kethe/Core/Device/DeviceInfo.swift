import Darwin

enum DeviceInfo {
    static let modelIdentifier: String? = {
        #if targetEnvironment(simulator)
        return "Simulator"
        #else
        var info = utsname()
        guard uname(&info) == 0 else { return nil }
        return withUnsafeBytes(of: &info.machine) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        #endif
    }()
}
