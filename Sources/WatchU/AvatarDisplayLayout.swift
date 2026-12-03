import Foundation
import os

struct AvatarPlacement: Codable, Equatable {
    var scale: Double
    var position: AvatarPosition
    var timeSize: Double?

    func at(scale: Double, position: AvatarPosition) -> AvatarPlacement {
        AvatarPlacement(scale: scale, position: position, timeSize: timeSize)
    }

    func confined(to type: AvatarType) -> AvatarPlacement {
        guard type.centersHorizontally, position.x != 0 else { return self }
        return at(scale: scale, position: AvatarPosition(x: 0, y: position.y))
    }
}

struct AvatarDisplayLayout: Codable, Equatable {
    let placement: AvatarPlacement
    let aspectRatio: Double
    var editedAt: Date?

    static func isValidAspectRatio(_ ratio: Double) -> Bool {
        (0.01...100).contains(ratio)
    }

    static func reference(in layouts: [String: AvatarDisplayLayout], for display: ScreenSaverDisplay,
                          manifest: AvatarManifest) -> AvatarDisplayLayout {
        if let saved = layouts[display.id] { return saved }
        func isUpright(_ ratio: Double) -> Bool { ratio < 1 }
        let edited = layouts.filter {
            $0.value.editedAt != nil && isUpright($0.value.aspectRatio) == isUpright(display.aspectRatio)
        }
        let presets = manifest.layouts ?? []
        if edited.isEmpty, let preset = presets.min(by: {
            abs(log($0.aspectRatio / display.aspectRatio)) < abs(log($1.aspectRatio / display.aspectRatio))
        }) { return preset }
        let layouts = presets.isEmpty ? layouts : edited
        let closest = layouts.min { lhs, rhs in
            let left = abs(log(lhs.value.aspectRatio / display.aspectRatio))
            let right = abs(log(rhs.value.aspectRatio / display.aspectRatio))
            if left != right { return left < right }
            let leftEdit = lhs.value.editedAt ?? .distantPast
            let rightEdit = rhs.value.editedAt ?? .distantPast
            return leftEdit != rightEdit ? leftEdit > rightEdit : lhs.key < rhs.key
        }?.value
        let defaultPlacement = AvatarPlacement(scale: manifest.scale ?? 1, position: manifest.position ?? .center)
        var reference = closest ?? AvatarDisplayLayout(
            placement: defaultPlacement, aspectRatio: manifest.layoutAspectRatio ?? display.aspectRatio)
        reference.editedAt = nil
        return reference
    }

    func placement(for targetRatio: Double, type: AvatarType = .sprite) -> AvatarPlacement {
        guard Self.isValidAspectRatio(aspectRatio), Self.isValidAspectRatio(targetRatio),
              abs(log(targetRatio / aspectRatio)) > 0.0001 else { return placement }

        func bounds(_ ratio: Double) -> CGRect {
            CGRect(x: 0, y: 0, width: 1000 * max(1, ratio), height: 1000 * max(1, 1 / ratio))
        }
        let source = NativeAvatarLayout.placement(in: bounds(aspectRatio), sizeMultiplier: placement.scale, type: type)
        let target = NativeAvatarLayout.placement(in: bounds(targetRatio), sizeMultiplier: placement.scale, type: type)
        let center = source.center(at: placement.position)
        let dx = Self.adaptOffset(center.x - source.bounds.midX, from: source.bounds.width / 2,
                                  to: target.bounds.width / 2, radius: source.halfSize.width)
        let dy = Self.adaptOffset(center.y - source.bounds.midY, from: source.bounds.height / 2,
                                  to: target.bounds.height / 2, radius: source.halfSize.height)
        return placement.at(scale: placement.scale,
                            position: target.moving(.center, by: CGSize(width: dx, height: dy)))
    }

    private static func adaptOffset(_ offset: CGFloat, from sourceHalf: CGFloat,
                                    to targetHalf: CGFloat, radius: CGFloat) -> CGFloat {
        guard sourceHalf != targetHalf else { return offset }
        let distance = abs(offset)
        let gap = sourceHalf - distance - radius
        let oppositeGap = sourceHalf + distance - radius
        let proportional = distance / sourceHalf * targetHalf
        var result = proportional

        if oppositeGap > 0 {
            let anchorZone = radius / 2
            let edgeWeight = max(0, min(1, 1 - gap / anchorZone))
                * min(1, distance / anchorZone) * min(1, oppositeGap / anchorZone)
            let anchored = max(0, targetHalf - radius - gap)
            result += (anchored - proportional) * edgeWeight
        }
        if gap >= 0, targetHalf >= radius {
            result = min(result, targetHalf - radius)
        }
        return offset < 0 ? -result : result
    }
}

enum StoredJSON {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "studio.watchu",
                                    category: "settings")

    static func unreadableKey(_ key: String) -> String { key + ".unreadable" }

    static func decode<T: Decodable>(_ type: T.Type, forKey key: String, in defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            setAside(data, forKey: key, in: defaults, reason: error)
            return nil
        }
    }

    static func decodeEntries<T: Decodable>(_ type: T.Type, forKey key: String,
                                            in defaults: UserDefaults) -> [String: [String: T]]? {
        guard let data = defaults.data(forKey: key) else { return nil }
        do {
            let lossy = try JSONDecoder().decode([String: [String: Lossy<T>]].self, from: data)
            let kept = lossy.mapValues { $0.compactMapValues(\.value) }
            let dropped = lossy.values.reduce(0) { $0 + $1.count } - kept.values.reduce(0) { $0 + $1.count }
            if dropped > 0 {
                setAside(data, forKey: key, in: defaults, reason: "\(dropped) unreadable entries")
            }
            return kept
        } catch {
            setAside(data, forKey: key, in: defaults, reason: error)
            return [:]
        }
    }

    private static func setAside(_ data: Data, forKey key: String, in defaults: UserDefaults, reason: Any) {
        if defaults.data(forKey: unreadableKey(key)) == nil {
            defaults.set(data, forKey: unreadableKey(key))
        }
        log.error("Could not read \(key, privacy: .public): \(String(describing: reason), privacy: .public). Kept a copy under \(unreadableKey(key), privacy: .public).")
    }

    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }
}
