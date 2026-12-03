import Foundation

enum SystemScreenSaverSelection: Equatable {
    case chosen, notChosen, unknown

    static let moduleName = "Lookama.saver"
    static let legacyModuleName = "WatchU.saver"

    static var wallpaperStore: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) }
        let userHome = home.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser
        return userHome.appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store/Index.plist")
    }

    static func read(wallpaperStore: URL = wallpaperStore) -> Self {
        if let data = try? Data(contentsOf: wallpaperStore) { return parse(wallpaperStore: data) }
        let module = CFPreferencesCopyValue("moduleDict" as CFString, "com.apple.screensaver" as CFString,
                                            kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        return parse(legacyModule: module as? [String: Any])
    }

    static func parse(wallpaperStore data: Data) -> Self {
        guard let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return .unknown
        }
        var entries: [[String: Any]] = []
        if let all = root["AllSpacesAndDisplays"] as? [String: Any] { entries.append(all) }
        for key in ["Displays", "Spaces"] {
            guard let group = root[key] as? [String: Any] else { continue }
            for value in group.values {
                guard let value = value as? [String: Any] else { continue }
                if value["Idle"] != nil || value["Linked"] != nil || value["Type"] != nil { entries.append(value) }
                for nested in value.values {
                    if let nested = nested as? [String: Any], nested["Idle"] != nil || nested["Linked"] != nil {
                        entries.append(nested)
                    }
                }
            }
        }
        guard !entries.isEmpty else { return .unknown }

        var sawChoice = false
        for entry in entries {
            let keys = entry["Type"] as? String == "linked" ? ["Linked"] : ["Idle", "Linked"]
            for key in keys {
                guard let content = (entry[key] as? [String: Any])?["Content"] as? [String: Any],
                      let choices = content["Choices"] as? [[String: Any]] else { continue }
                for choice in choices {
                    sawChoice = true
                    if mentionsWatchU(choice) { return .chosen }
                }
            }
        }
        return sawChoice ? .notChosen : .unknown
    }

    static func parse(legacyModule: [String: Any]?) -> Self {
        guard let legacyModule, !legacyModule.isEmpty else { return .unknown }
        return mentionsWatchU(legacyModule) ? .chosen : .notChosen
    }

    private static func mentionsWatchU(_ value: Any, depth: Int = 0) -> Bool {
        guard depth < 8 else { return false }
        switch value {
        case let string as String:
            return string.removingPercentEncoding?.contains(moduleName) == true || string.contains(moduleName)
                || string == SystemScreenSaverSnapshot.bundleIdentifier
        case let url as URL:
            return url.path.contains(moduleName)
        case let data as Data:
            guard let nested = try? PropertyListSerialization.propertyList(from: data, format: nil) else { return false }
            return mentionsWatchU(nested, depth: depth + 1)
        case let dictionary as [String: Any]:
            return dictionary.values.contains { mentionsWatchU($0, depth: depth + 1) }
        case let array as [Any]:
            return array.contains { mentionsWatchU($0, depth: depth + 1) }
        default:
            return false
        }
    }
}
