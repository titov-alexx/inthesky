import Foundation

/// Single source of truth for the app's display name at runtime. It comes from the bundle
/// (APP_NAME in Resources/Base.xcconfig), so renaming the app never touches Swift code.
enum AppInfo {
    static let name: String = {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        guard let v, !v.isEmpty, !v.hasPrefix("$(") else { return "App" }   // e.g. bare `swift run`
        return v
    }()

    static let version: String =
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "dev"

    /// e.g. "MyApp/0.1 (personal hobby project)"
    static func userAgent(_ detail: String) -> String {
        "\(name.replacingOccurrences(of: " ", with: ""))/\(version) (\(detail))"
    }
}
