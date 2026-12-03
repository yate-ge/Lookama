import Foundation

struct SystemScreenSaverSnapshot: Codable {
    static let bundleIdentifier = "studio.watchu.mac.saver"
    private static let maximumBytes = 262_144

    let manifest: AvatarManifest
    let layouts: [String: AvatarDisplayLayout]
    var language: String?
    var isBlank: Bool?

    static var userScreenSaversDirectory: URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) }
        #if os(macOS)
        let userHome = home.map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser
        #else
        let userHome = URL(fileURLWithPath: home ?? NSHomeDirectory(), isDirectory: true)
        #endif
        return userHome.appendingPathComponent("Library/Screen Savers", isDirectory: true)
    }

    private static func dataDirectory(in screenSaversDirectory: URL) -> URL {
        screenSaversDirectory.appendingPathComponent(".\(bundleIdentifier)", isDirectory: true)
    }

    func write(in screenSaversDirectory: URL) throws {
        let folder = Self.dataDirectory(in: screenSaversDirectory)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(self)
        guard data.count <= Self.maximumBytes else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let destination = folder.appendingPathComponent("appearance.json")
        if (try? Data(contentsOf: destination)) != data {
            try data.write(to: destination, options: .atomic)
        }
    }

    static func read(in screenSaversDirectory: URL) -> Self? {
        let url = dataDirectory(in: screenSaversDirectory).appendingPathComponent("appearance.json")
        guard let handle = try? FileHandle(forReadingFrom: url),
              let data = try? handle.read(upToCount: maximumBytes + 1), data.count <= maximumBytes,
              let snapshot = try? JSONDecoder().decode(Self.self, from: data),
              (try? AvatarPackLoader.validate(snapshot.manifest)) != nil else { return nil }
        return Self(manifest: snapshot.manifest, layouts: snapshot.layouts.filter { _, layout in
            AvatarDisplayLayout.isValidAspectRatio(layout.aspectRatio)
                && AvatarManifest.scaleRange.contains(layout.placement.scale)
                && AvatarPosition.range.contains(layout.placement.position.x)
                && AvatarPosition.range.contains(layout.placement.position.y)
        }, language: snapshot.language, isBlank: snapshot.isBlank)
    }

    func placement(on display: ScreenSaverDisplay?) -> AvatarPlacement {
        guard let display, AvatarDisplayLayout.isValidAspectRatio(display.aspectRatio) else {
            return AvatarPlacement(scale: manifest.scale ?? 1, position: manifest.position ?? .center)
        }
        return AvatarDisplayLayout.reference(in: layouts, for: display, manifest: manifest)
            .placement(for: display.aspectRatio, type: manifest.avatarType)
    }
}
