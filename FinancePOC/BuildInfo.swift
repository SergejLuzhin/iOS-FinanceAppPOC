import Foundation

enum BuildInfo {
    static var marketingVersion: String? {
        bundleValue(forKey: "CFBundleShortVersionString")
    }

    static var buildNumber: String? {
        bundleValue(forKey: "CFBundleVersion")
    }

    static var versionText: String {
        versionText(marketing: marketingVersion, build: buildNumber)
    }

    static func versionText(marketing: String?, build: String?) -> String {
        let marketingPart = marketing ?? "неизвестно"
        let buildPart = build ?? "неизвестно"
        return "\(marketingPart) (\(buildPart))"
    }

    static func launchResultText(controlLabel: String, expenseCount: Int, version: String?) -> String {
        if let version {
            return "метка \(controlLabel), расходов: \(expenseCount), сборка \(version)"
        }
        return "метка \(controlLabel), расходов: \(expenseCount)"
    }

    private static func bundleValue(forKey key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}