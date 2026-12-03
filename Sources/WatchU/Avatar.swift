import SwiftUI

enum EyeExpression: String, CaseIterable {
    case neutral, wide, squint, drowsy
    case relaxed, sleeping, bored, annoyed
    case dizzy
}

enum AvatarType: String, Codable, CaseIterable, Identifiable {
    case sprite = "\u{67}rok-like"
    case twoEyes = "two-eyes"
    case bust

    var id: Self { self }
    var nameKey: String { self == .sprite ? "avatar.type.sprite" : "avatar.type.\(rawValue)" }
    var formerNames: [String] {
        switch self {
        case .sprite: return ["团子", "Blob"]
        case .twoEyes: return ["双眼", "Two Eyes"]
        case .bust: return ["半身", "Bust", "角色", "Characters"]
        }
    }
    var centersHorizontally: Bool { self == .twoEyes }

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self),
              let type = Self(rawValue: value) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.type"))
        }
        self = type
    }
}

enum ShelvedFeatures {
    static var areOffered = false
}

enum AvatarAccessory: String, Codable, CaseIterable, Identifiable {
    case glasses, bowTie, hat
    case antenna, beanie, douli
    case roundGlasses, goldGlasses, sunglasses, monocle
    case necklace

    enum Slot: String, CaseIterable, Identifiable {
        case head, eyewear, neck

        var id: Self { self }
        var titleKey: String { "appearance.accessory_slot.\(rawValue)" }
        var choices: [AvatarAccessory] {
            let all: [AvatarAccessory]
            switch self {
            case .head: all = [.hat, .antenna, .beanie, .douli]
            case .eyewear: all = [.glasses, .roundGlasses, .goldGlasses, .sunglasses, .monocle]
            case .neck: all = [.bowTie, .necklace]
            }
            return all.filter(\.isOffered)
        }

        static var offered: [Slot] { allCases.filter { !$0.choices.isEmpty } }
    }

    var isOffered: Bool {
        switch self {
        case .hat, .antenna, .beanie, .douli, .necklace: return ShelvedFeatures.areOffered
        default: return true
        }
    }

    var slot: Slot {
        switch self {
        case .hat, .antenna, .beanie, .douli: return .head
        case .glasses, .roundGlasses, .goldGlasses, .sunglasses, .monocle: return .eyewear
        case .bowTie, .necklace: return .neck
        }
    }

    var id: Self { self }
    var nameKey: String { "avatar.accessory.\(rawValue)" }

    init(from decoder: Decoder) throws {
        guard let value = try? decoder.singleValueContainer().decode(String.self),
              let accessory = Self(rawValue: value) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.accessory"))
        }
        self = accessory
    }
}

extension Array where Element == AvatarAccessory {
    func worn(_ slot: AvatarAccessory.Slot) -> AvatarAccessory? { first { $0.slot == slot && $0.isOffered } }
}

struct AvatarPosition: Codable, Equatable {
    var x: Double
    var y: Double

    static let center = AvatarPosition(x: 0, y: 0)
    static let range = -2.0...2.0
}

struct AvatarGlow: Codable, Equatable {
    var isEnabled: Bool
    var size: Double
    var brightness: Double

    static let sizeRange = 0.8...2.0
    static let brightnessRange = 0.05...1.0

    private enum CodingKeys: String, CodingKey {
        case isEnabled = "enabled", size, brightness
    }

    init(isEnabled: Bool = true, size: Double = 1.3, brightness: Double = 0.35) {
        self.isEnabled = isEnabled
        self.size = size
        self.brightness = brightness
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try values.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        size = try values.decodeIfPresent(Double.self, forKey: .size) ?? 1.3
        brightness = try values.decodeIfPresent(Double.self, forKey: .brightness) ?? 0.35
    }
}

struct AvatarManifest: Codable, Equatable {
    var schemaVersion: Int = 1
    var id: String
    var name: String
    var author: String?
    var type: AvatarType?
    var accessories: [AvatarAccessory]?
    var eyeSize: Double?
    var eyeSpacing: Double?
    var pupilSize: Double?
    var eyes: AvatarEyes?
    var nose: NoseStyle?
    var mouth: MouthStyle?
    var style: AvatarStyle?
    var character: String?
    var facing: Double?
    var bodyShape: String = "cercle"
    var bodyColor: String = "#677498"
    var eyeColor: String = "#F2EDFF"
    var backgroundColor: String = "#000000"
    var restExpression: String = "neutre"
    var scale: Double?
    var position: AvatarPosition?
    var layoutAspectRatio: Double?
    var layouts: [AvatarDisplayLayout]?
    var cameraEnabled: Bool?
    var trackingMode: TrackingMode?
    var glow: AvatarGlow?
    var time: AvatarTimeDisplay?
    var avatarType: AvatarType { type ?? .sprite }
    static let eyeSizeRange = 0.5...1.6
    static let eyeSpacingRange = TwoEyesEngine.spacingRange
    static let pupilSizeRange = TwoEyesEngine.pupilRange
    var pupilsHardToSee: Bool {
        let hasPupils = showsPupils && eyeShape.holdsPupil
        guard hasPupils, let eye = Self.luminance(eyeColor), let background = Self.luminance(backgroundColor) else {
            return false
        }
        return (max(eye, background) + 0.05) / (min(eye, background) + 0.05) < 1.6
    }

    static func luminance(_ hex: String) -> Double? {
        guard hex.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil,
              let value = UInt64(hex.dropFirst(), radix: 16) else { return nil }
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let r = Double((value >> 16) & 255) / 255, g = Double((value >> 8) & 255) / 255, b = Double(value & 255) / 255
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
    static let twoEyesColor = "#3FB8AF"
    static let bustPosition = AvatarPosition(x: 0, y: 0.45)
    var bustCharacter: BustCharacter { BustCharacter.named(character) }
    var bustFacing: Double { BustCharacter.facing(facing) }

    func worn(_ slot: AvatarAccessory.Slot) -> AvatarAccessory? { (accessories ?? []).worn(slot) }

    mutating func wear(_ accessory: AvatarAccessory?, in slot: AvatarAccessory.Slot) {
        var kept = (accessories ?? []).filter { $0.slot != slot }
        if let accessory, accessory.slot == slot { kept.append(accessory) }
        let ordered = AvatarAccessory.Slot.allCases.compactMap { place in kept.first { $0.slot == place } }
        accessories = ordered.isEmpty ? nil : ordered
    }

    var noseStyle: NoseStyle { ShelvedFeatures.areOffered ? (nose ?? .none) : .none }
    mutating func choose(_ chosen: AvatarStyle) {
        style = chosen == .flat ? nil : chosen
        if bodyStyle == .line { glow?.isEnabled = false }
    }

    var bodyStyle: AvatarStyle {
        guard avatarType != .twoEyes, let style, AvatarStyle.offered(for: avatarType).contains(style) else { return .flat }
        return style
    }

    var shownBodyShape: String {
        AvatarCatalog.offeredShapeOptions.contains { $0.id == bodyShape } ? bodyShape : "cercle"
    }
    var mouthStyle: MouthStyle { mouth ?? (avatarType == .bust && bustCharacter.ownMouth ? .line : .none) }

    var eyeShape: EyeShape {
        guard let shape = eyes?.shape, EyeShape.offered(for: avatarType).contains(shape) else {
            return avatarType == .bust ? bustCharacter.eyeShape : .round
        }
        return shape
    }
    var showsPupils: Bool { eyes?.pupils ?? (avatarType != .sprite) }
    var resolvedEyes: AvatarEyes {
        var resolved = eyes ?? AvatarEyes()
        resolved.shape = eyeShape
        resolved.pupils = showsPupils
        return resolved
    }

    var facePlacement: AvatarPlacement {
        switch avatarType {
        case .sprite: return AvatarPlacement(scale: 2, position: .center)
        case .twoEyes: return AvatarPlacement(scale: 1.5, position: .center)
        case .bust: return bustCharacter.tilePlacement
        }
    }

    func placement(showing slot: AvatarAccessory.Slot) -> AvatarPlacement {
        switch (avatarType, slot) {
        case (_, .eyewear): return facePlacement
        case (.bust, .head): return AvatarPlacement(scale: 1, position: AvatarPosition(x: 0, y: 0.55))
        case (.bust, .neck): return AvatarPlacement(scale: 0.9, position: AvatarPosition(x: 0, y: -0.1))
        case (_, .head): return AvatarPlacement(scale: 1.3, position: AvatarPosition(x: 0, y: 0.5))
        case (_, .neck): return AvatarPlacement(scale: 1.5, position: AvatarPosition(x: 0, y: -0.6))
        }
    }

    func facingPreview(_ facing: Double) -> AvatarManifest {
        var preview = self
        preview.facing = facing
        preview.glow = nil
        preview.time = nil
        return preview
    }

    static func facingNameKey(_ facing: Double) -> String {
        switch BustCharacter.facing(facing) {
        case ..<0: return "appearance.facing.left"
        case 0: return "appearance.facing.front"
        default: return "appearance.facing.right"
        }
    }

    static let starterFacing = -35.0

    static func starter(_ type: AvatarType) -> AvatarManifest {
        var manifest = AvatarManifest.default
        manifest.type = type
        switch type {
        case .sprite: break
        case .twoEyes:
            manifest.scale = nil
            manifest.eyeColor = twoEyesColor
        case .bust:
            manifest.character = BustCharacter.naiwa.id
            manifest.facing = starterFacing
            manifest.bodyColor = BustCharacter.naiwa.bodyColor
            manifest.eyeColor = BustCharacter.naiwa.eyeColor
            manifest.position = bustPosition
        }
        return manifest
    }

    mutating func switchType(to type: AvatarType, figure: BustCharacter? = nil) {
        let figure = figure ?? (type == .bust ? bustCharacter : nil)
        guard type != avatarType || (type == .bust && figure?.id != bustCharacter.id) else { return }
        if avatarType == .bust { facing = bustFacing }
        let eyesPalette = avatarType == .twoEyes ? palette : nil
        var eyes = self.eyes ?? AvatarEyes()
        switch type {
        case .sprite:
            eyes.shape = eyeShape
            eyes.pupils = showsPupils
            mouth = mouthStyle
        case .twoEyes:
            eyes.shape = nil
            eyes.pupils = nil
            mouth = nil
            eyeColor = Self.twoEyesColor
        case .bust:
            let figure = figure ?? .naiwa
            character = figure.id
            facing = avatarType == .bust ? bustFacing : BustCharacter.facing(facing ?? Self.starterFacing)
            eyes.shape = nil
            eyes.pupils = nil
            mouth = nil
            bodyColor = figure.bodyColor
            eyeColor = figure.eyeColor
        }
        self.eyes = eyes == AvatarEyes() ? nil : eyes
        self.type = type
        if type == .sprite { eyesPalette?.apply(to: &self) }
    }

    static func figureSample(_ figure: BustCharacter) -> AvatarManifest {
        var sample = starter(.bust)
        sample.facing = 0
        sample.switchType(to: .bust, figure: figure)
        sample.glow = nil
        sample.time = nil
        return sample
    }
    static let scaleRange = 0.2...2.0
    static let legacyScaleRange = 0.6...1.1
    static let `default` = AvatarManifest(id: "bloub", name: "Bloub", author: "Jérémy Perret / bloub", scale: 1,
                                          glow: AvatarGlow())

    static let builtIn: [AvatarManifest] = {
        func scheme(_ id: String, _ name: String, _ type: AvatarType, body: String, eyes: String, background: String,
                    glow: AvatarGlow = AvatarGlow(), time: Bool = false,
                    _ layouts: [AvatarDisplayLayout]) -> AvatarManifest {
            var manifest = AvatarManifest.default
            manifest.id = id
            manifest.name = name
            manifest.type = type
            manifest.bodyColor = body
            manifest.eyeColor = eyes
            manifest.backgroundColor = background
            manifest.glow = glow
            manifest.time = time ? AvatarTimeDisplay(isEnabled: true) : nil
            manifest.scale = layouts[0].placement.scale
            manifest.position = layouts[0].placement.position
            manifest.layoutAspectRatio = layouts[0].aspectRatio
            manifest.layouts = layouts
            return manifest
        }
        func at(_ ratio: Double, _ scale: Double, _ x: Double, _ y: Double, time: Double? = nil) -> AvatarDisplayLayout {
            AvatarDisplayLayout(placement: AvatarPlacement(scale: scale, position: AvatarPosition(x: x, y: y), timeSize: time),
                                aspectRatio: ratio)
        }
        let wide = 16.0 / 9, tablet = 1.45, phone = 2.17, tabletUp = 0.7, wideUp = 9.0 / 16, phoneUp = 0.46
        var pudding = scheme("pudding", "Pudding", .sprite, body: "#F1C500", eyes: "#000000", background: "#071A17",
                             glow: AvatarGlow(isEnabled: true, size: 1.817, brightness: 0.35), [
            at(wide, 1.570, 0.0551, 1.6128), at(tabletUp, 1.42, 0.06, 1.35),
            at(wideUp, 1.45, 0.06, 1.3), at(phoneUp, 1.45, 0.06, 1.25)])
        pudding.style = .jelly
        pudding.eyes = AvatarEyes(shape: .round, pupils: false)
        var blueberry = scheme("blueberry", "Blueberry", .sprite, body: "#7187C9", eyes: "#F9FFFE", background: "#080C15",
                               time: true, [
            at(wide, 1.0938, -0.8996, 1.0270), at(tablet, 0.95, -0.92, 0.6), at(tabletUp, 1, 0, 0.5),
            at(wideUp, 1.05, 0, 0.4), at(phoneUp, 1.05, 0, 0.3)])
        blueberry.bodyShape = "nuage"
        blueberry.eyes = AvatarEyes(shape: .single, pupils: true)
        var donut = scheme("donut", "Donut", .twoEyes, body: "#677498", eyes: "#F04167", background: "#EDE2D0", time: true, [
            at(wide, 1.1396, 0, 0.419, time: 0.1), at(phone, 0.98, 0, 0.42, time: 0.11), at(tablet, 1.2, 0, 0.35, time: 0.11),
            at(tabletUp, 1.6, 0, 0.22, time: 0.16), at(wideUp, 1.7, 0, 0.42, time: 0.18), at(phoneUp, 1.7, 0, 0.32, time: 0.19)])
        donut.eyes = AvatarEyes(shape: .round)
        donut.pupilSize = 0.3
        var soda = scheme("soda", "Soda", .twoEyes, body: "#677498", eyes: "#3FB8AF", background: "#EDE2D0",
                          glow: AvatarGlow(isEnabled: true, size: 1.282, brightness: 0.751), time: true, [
            at(wide, 0.8311, 0, 0.2718, time: 0.1724), at(phone, 0.75, 0, 0.35, time: 0.14), at(tablet, 0.85, 0, 0.22, time: 0.1724),
            at(tabletUp, 1.25, 0, 0.2, time: 0.2), at(wideUp, 1.35, 0, 0.3, time: 0.22), at(phoneUp, 1.35, 0, 0.3, time: 0.23)])
        soda.eyes = AvatarEyes(shape: .dot)
        soda.mouth = .open
        var mango = scheme("mango", "Mango", .bust, body: "#F6B92B", eyes: "#6DB33F", background: "#0A0A0C", time: true, [
            at(wide, 1.1376, 0.6989, 0.2562, time: 0.2424), at(tablet, 0.95, 0.66, 0.3, time: 0.22),
            at(tabletUp, 1.2, 0.35, 0.35, time: 0.22), at(wideUp, 1.25, 0.3, 0.4, time: 0.24), at(phoneUp, 1.25, 0.3, 0.4, time: 0.25)])
        mango.character = BustCharacter.naiwa.id
        mango.facing = -35
        var mochi = scheme("mochi", "Mochi", .bust, body: "#F5F2EC", eyes: "#2B2A33", background: "#0A0A0C", [
            at(wide, 1.6961, 0.0623, -0.2227), at(tabletUp, 1.6, 0.06, -0.12),
            at(wideUp, 1.6, 0.06, -0.15), at(phoneUp, 1.6, 0.06, -0.15)])
        mochi.character = BustCharacter.marshmallow.id
        mochi.facing = 0
        return [pudding, blueberry, donut, soda, mango, mochi]
    }()

    static let formerBuiltIn: [AvatarManifest] = {
        var cloud = AvatarManifest.default
        cloud.id = "mint-cloud"; cloud.name = "Mint Cloud"; cloud.bodyShape = "nuage"; cloud.bodyColor = "#2FBFA0"
        cloud.eyeColor = "#102B27"; cloud.backgroundColor = "#081614"; cloud.scale = 0.85
        var pebble = AvatarManifest.default
        pebble.id = "amber-pebble"; pebble.name = "Amber Pebble"; pebble.bodyShape = "galet"; pebble.bodyColor = "#F0B429"
        pebble.eyeColor = "#37200C"; pebble.backgroundColor = "#190F08"; pebble.scale = 0.9
        return [.default, cloud, pebble]
    }()
}

struct Avatar: Identifiable, Equatable {
    let id: String
    let name: String
    let manifest: AvatarManifest
    let directory: URL
    var isBuiltIn: Bool { !id.hasPrefix("custom.") }
    var isBundled: Bool { directory == Self.bundledDirectory }
    var hasBody: Bool { manifest.avatarType == .sprite }

    func displayName(in language: AppLanguage) -> String {
        nameKey.map { language.text($0) } ?? name
    }

    var nameKey: String? {
        if id == "bloub", name == "\u{47}rok-like · Bloub" { return "avatar.built_in.bloub" }
        guard let original = (AvatarManifest.builtIn + AvatarManifest.formerBuiltIn).first(where: { $0.id == id }),
              original.name == name else { return nil }
        switch id {
        case "pudding", "blueberry", "donut", "soda", "mango", "mochi": return "avatar.built_in.\(id)"
        case "bloub": return "avatar.built_in.bloub"
        case "mint-cloud": return "avatar.built_in.mint_cloud"
        case "amber-pebble": return "avatar.built_in.amber_pebble"
        default: return nil
        }
    }

    static let blank: Avatar = {
        var manifest = AvatarManifest.default
        manifest.id = "none"
        manifest.name = ""
        manifest.backgroundColor = "#000000"
        manifest.cameraEnabled = false
        return Avatar(id: manifest.id, name: manifest.name, manifest: manifest, directory: bundledDirectory)
    }()
    var isBlank: Bool { id == Self.blank.id }

    var backgroundColor: Color { Color(avatarHex: manifest.backgroundColor) }
    var backgroundColorScheme: ColorScheme {
        let hex = manifest.backgroundColor.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(hex, radix: 16) ?? 0
        func linear(_ shift: UInt64) -> CGFloat {
            let component = CGFloat((value >> shift) & 255) / 255
            return component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
        return luminance < 0.179 ? .dark : .light
    }
    var scale: Double { manifest.scale ?? 1 }
    var position: AvatarPosition { manifest.position ?? .center }
    var placement: AvatarPlacement { AvatarPlacement(scale: scale, position: position) }
    static var bundledDirectory: URL {
        if let manifest = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "Avatars/default") {
            return manifest.deletingLastPathComponent()
        }
        #if SWIFT_PACKAGE
        return Bundle.module.resourceURL!.appendingPathComponent("Avatars/default", isDirectory: true)
        #else
        return Bundle(for: AvatarLibrary.self).resourceURL!.appendingPathComponent("Avatars/default", isDirectory: true)
        #endif
    }
}

extension Color {
    init(avatarHex: String) {
        let hex = avatarHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(hex, radix: 16) ?? 0
        self.init(.sRGB, red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255, opacity: 1)
    }
}

enum AvatarPackError: LocalizedError {
    case invalid(AppMessage)

    var message: AppMessage {
        switch self { case .invalid(let message): return message }
    }

    var errorDescription: String? { message.text(in: .preferred()) }
}

enum AvatarPackLoader {
    static func load(directory: URL, builtIn: Bool = false) throws -> Avatar {
        let manifestURL = directory.appendingPathComponent("manifest.json")
        let attributes = try manifestURL.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey, .isRegularFileKey])
        guard attributes.isSymbolicLink != true, attributes.isRegularFile == true,
              (attributes.fileSize ?? Int.max) <= 65_536 else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.manifest"))
        }
        var manifest = try JSONDecoder().decode(AvatarManifest.self, from: Data(contentsOf: manifestURL))
        try validate(manifest)
        manifest.restExpression = AvatarManifest.default.restExpression
        return Avatar(id: builtIn ? manifest.id : "custom.\(manifest.id)", name: manifest.name,
                      manifest: manifest, directory: directory)
    }

    static func validate(_ manifest: AvatarManifest) throws {
        guard manifest.schemaVersion == 1 else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.schema"))
        }
        guard manifest.id.range(of: "^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$", options: .regularExpression) != nil,
              !manifest.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              manifest.name.count <= 80 else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.identity"))
        }
        guard AvatarCatalog.shapeOptions.contains(where: { $0.id == manifest.bodyShape }) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.shape"))
        }
        for hex in [manifest.bodyColor, manifest.eyeColor, manifest.backgroundColor] {
            guard hex.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil else {
                throw AvatarPackError.invalid(AppMessage("avatar.validation.color"))
            }
        }
        guard AvatarCatalog.legacyRestExpressions.contains(manifest.restExpression) else {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.expression"))
        }
        if let scale = manifest.scale, !AvatarManifest.scaleRange.contains(scale) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.scale"))
        }
        if let eyeSize = manifest.eyeSize, !AvatarManifest.eyeSizeRange.contains(eyeSize) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.eye_size"))
        }
        if let spacing = manifest.eyeSpacing, !AvatarManifest.eyeSpacingRange.contains(spacing) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.eye_spacing"))
        }
        if let pupil = manifest.pupilSize, !AvatarManifest.pupilSizeRange.contains(pupil) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.pupil_size"))
        }
        if let facing = manifest.facing, !(BustCharacter.facings + BustCharacter.retiredFacings).contains(facing) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.facing"))
        }
        if let character = manifest.character, !BustCharacter.all.contains(where: { $0.id == character }) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.character"))
        }
        if let position = manifest.position,
           !AvatarPosition.range.contains(position.x) || !AvatarPosition.range.contains(position.y) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.position"))
        }
        if let ratio = manifest.layoutAspectRatio, !AvatarDisplayLayout.isValidAspectRatio(ratio) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.aspect_ratio"))
        }
        if let layouts = manifest.layouts {
            guard layouts.count <= 16, layouts.allSatisfy({ AvatarDisplayLayout.isValidAspectRatio($0.aspectRatio) }) else {
                throw AvatarPackError.invalid(AppMessage("avatar.validation.aspect_ratio"))
            }
            guard layouts.allSatisfy({ AvatarManifest.scaleRange.contains($0.placement.scale) }) else {
                throw AvatarPackError.invalid(AppMessage("avatar.validation.scale"))
            }
            guard layouts.allSatisfy({ AvatarPosition.range.contains($0.placement.position.x)
                && AvatarPosition.range.contains($0.placement.position.y) }) else {
                throw AvatarPackError.invalid(AppMessage("avatar.validation.position"))
            }
        }
        if let glow = manifest.glow,
           !AvatarGlow.sizeRange.contains(glow.size) || !AvatarGlow.brightnessRange.contains(glow.brightness) {
            throw AvatarPackError.invalid(AppMessage("avatar.validation.glow"))
        }
    }
}

@MainActor
final class AvatarLibrary: ObservableObject {
    @Published private(set) var availableAvatars: [Avatar] = []
    @Published private(set) var selectedAvatar: Avatar
    @Published var error: AppMessage?
    @Published var timeNotice: TimeRoomNotice?
    @Published private var displayLayouts: [String: [String: AvatarDisplayLayout]]
    private var typeCompositions: [String: [String: TypeComposition]]
    private var schemeOrder: [String]
    private let store: URL
    private let defaults: UserDefaults
    private let legacyCameraEnabled: Bool
    private var builtInCameraChoices: [String: Bool]
    private var deletedBuiltIns: Set<String>
    @Published var newSchemesUseCamera: Bool {
        didSet {
            guard newSchemesUseCamera != oldValue else { return }
            defaults.set(newSchemesUseCamera, forKey: Self.newSchemeCameraKey)
        }
    }
    private var language: AppLanguage { .preferred(defaults: defaults) }
    private nonisolated static let selectionKey = "watchu.selectedAvatar"
    private nonisolated static let activeSchemeKey = "watchu.activeScheme"
    private nonisolated static let displayLayoutsKey = "watchu.avatarDisplayLayouts"
    private nonisolated static let typeCompositionsKey = "watchu.avatarTypeCompositions"
    private nonisolated static let schemeOrderKey = "watchu.schemeOrder"
    private static let builtInCameraKey = "watchu.builtInCameraChoices"
    private static let builtInSetKey = "watchu.builtInSet"
    private static let deletedBuiltInsKey = "watchu.deletedBuiltIns"
    private static let newSchemeCameraKey = "watchu.newSchemesUseCamera"
    nonisolated static let storedKeys = [selectionKey, activeSchemeKey, displayLayoutsKey, "trackingMode"]
    nonisolated static var defaultStore: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WatchU/Avatars", isDirectory: true)
    }

    init(store: URL? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        legacyCameraEnabled = defaults.string(forKey: "trackingMode") == TrackingMode.camera.rawValue
        builtInCameraChoices = defaults.dictionary(forKey: Self.builtInCameraKey) as? [String: Bool] ?? [:]
        deletedBuiltIns = Set(defaults.stringArray(forKey: Self.deletedBuiltInsKey) ?? [])
        newSchemesUseCamera = defaults.bool(forKey: Self.newSchemeCameraKey)
        displayLayouts = StoredJSON.decodeEntries(AvatarDisplayLayout.self, forKey: Self.displayLayoutsKey,
                                                  in: defaults) ?? [:]
        typeCompositions = StoredJSON.decodeEntries(TypeComposition.self, forKey: Self.typeCompositionsKey,
                                                    in: defaults) ?? [:]
        schemeOrder = defaults.stringArray(forKey: Self.schemeOrderKey) ?? []
        self.store = store ?? Self.defaultStore
        selectedAvatar = .blank
        let usesFormerSet = defaults.object(forKey: Self.builtInSetKey) == nil
            && (Self.storedKeys + [Self.schemeOrderKey, Self.deletedBuiltInsKey]).contains { defaults.object(forKey: $0) != nil }
        if !usesFormerSet { defaults.set(2, forKey: Self.builtInSetKey) }
        let builtIns = usesFormerSet ? AvatarManifest.formerBuiltIn : AvatarManifest.builtIn
        availableAvatars = builtIns.filter { !deletedBuiltIns.contains($0.id) }
            .map { Avatar(id: $0.id, name: $0.name, manifest: $0, directory: Avatar.bundledDirectory) }
        do {
            try FileManager.default.createDirectory(at: self.store, withIntermediateDirectories: true)
            let folders = try FileManager.default.contentsOfDirectory(at: self.store, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
            let savedScale = defaults.double(forKey: "characterScale")
            let range = AvatarManifest.legacyScaleRange
            let legacyScale = savedScale.isFinite && savedScale > 0 ? min(range.upperBound, max(range.lowerBound, savedScale)) : 1
            for folder in folders.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                let builtIn = builtIns.first { Self.builtInFolderName($0.id) == folder.lastPathComponent }
                if let builtIn, deletedBuiltIns.contains(builtIn.id) { continue }
                do {
                    let loaded = try AvatarPackLoader.load(directory: folder, builtIn: builtIn != nil)
                    var manifest = loaded.manifest
                    if loaded.hasBody { manifest.scale = manifest.scale ?? legacyScale }
                    let avatar = Avatar(id: loaded.id, name: loaded.name, manifest: manifest, directory: loaded.directory)
                    if let index = availableAvatars.firstIndex(where: { $0.id == avatar.id }) { availableAvatars[index] = avatar }
                    else if builtIn == nil { availableAvatars.append(avatar) }
                }
                catch { self.error = Self.failure("avatar.load_pack_failed", error, folder.lastPathComponent) }
            }
        } catch { self.error = Self.failure("avatar.read_failed", error) }
        availableAvatars = SchemeOrder.sorted(availableAvatars, by: schemeOrder)
        saveSchemeOrder()
        if let saved = defaults.string(forKey: Self.selectionKey), let avatar = availableAvatars.first(where: { $0.id == saved }) {
            selectedAvatar = avatar
        } else {
            selectedAvatar = availableAvatars.first { $0.id == AvatarManifest.default.id } ?? availableAvatars.first ?? .blank
        }
        if let active = defaults.string(forKey: Self.activeSchemeKey) {
            if availableAvatars.contains(where: { $0.id == active }) { select(id: active) }
            defaults.removeObject(forKey: Self.activeSchemeKey)
        }
        defaults.set(selectedAvatar.id, forKey: Self.selectionKey)
        #if DEBUG
        showStarterForTesting()
        #endif
    }

    #if DEBUG
    private func showStarterForTesting() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-watchu.avatar"), index + 1 < arguments.count else { return }
        let parts = arguments[index + 1].split(separator: ":").map(String.init)
        guard let type = AvatarType(rawValue: parts[0]) else { return }
        var manifest = AvatarManifest.starter(type)
        if parts.count > 1, type == .bust { manifest.switchType(to: .bust, figure: BustCharacter.named(parts[1])) }
        if let at = arguments.firstIndex(of: "-watchu.time"), at + 1 < arguments.count,
           let size = TimeSize(rawValue: arguments[at + 1]) {
            manifest.time = AvatarTimeDisplay(isEnabled: true, size: size)
        }
        if let at = arguments.firstIndex(of: "-watchu.eyes"), at + 1 < arguments.count,
           let shape = EyeShape(rawValue: arguments[at + 1]) {
            var eyes = manifest.eyes ?? AvatarEyes()
            eyes.shape = shape
            manifest.eyes = eyes
        }
        manifest.id = "debug-" + arguments[index + 1]
        selectedAvatar = Avatar(id: manifest.id, name: manifest.name, manifest: manifest, directory: Avatar.bundledDirectory)
    }
    #endif

    var feedback: SchemeFeedback? {
        error.map { SchemeFeedback(isFailure: true, title: $0) }
    }

    func dismissFeedback() {
        error = nil
    }

    private static func failure(_ key: String, _ error: Error, _ context: String...) -> AppMessage {
        let detail = (error as? AvatarPackError)?.message ?? .verbatim(error.localizedDescription)
        return .localized(key, context.map(AppMessage.verbatim) + [detail])
    }

    func select(id: String) {
        guard let avatar = availableAvatars.first(where: { $0.id == id }) else { return }
        select(avatar)
    }

    private func select(_ avatar: Avatar) {
        selectedAvatar = avatar
        defaults.set(avatar.id, forKey: Self.selectionKey)
    }

    var hasScheme: Bool { !selectedAvatar.isBlank }

    func cameraEnabled(for avatar: Avatar) -> Bool {
        if let enabled = avatar.manifest.cameraEnabled { return enabled }
        if let choice = builtInCameraChoices[avatar.id] { return choice }
        if let legacy = avatar.manifest.trackingMode { return legacy == .camera }
        return legacyCameraEnabled
    }

    func setCameraEnabled(_ enabled: Bool) {
        guard enabled != cameraEnabled(for: selectedAvatar) else { return }
        customize { $0.cameraEnabled = enabled }
    }

    func applyTourCameraChoice() {
        for avatar in availableAvatars where avatar.isBuiltIn && avatar.id != selectedAvatar.id
            && avatar.manifest.cameraEnabled == nil && builtInCameraChoices[avatar.id] == nil {
            builtInCameraChoices[avatar.id] = newSchemesUseCamera
        }
        defaults.set(builtInCameraChoices, forKey: Self.builtInCameraKey)
    }

    func placement(for avatar: Avatar, on display: ScreenSaverDisplay?) -> AvatarPlacement {
        guard let display else { return avatar.placement }
        return AvatarComposition.resolve(manifest: avatar.manifest, placement: savedPlacement(for: avatar, on: display),
                                         in: CGRect(origin: .zero, size: display.size),
                                         timeInsets: display.timeInsets).placement
    }

    private func savedPlacement(for avatar: Avatar, on display: ScreenSaverDisplay) -> AvatarPlacement {
        referenceLayout(for: avatar, on: display).placement(for: display.aspectRatio, type: avatar.manifest.avatarType)
    }

    func rememberLayout(for avatar: Avatar, on display: ScreenSaverDisplay) {
        guard !avatar.isBlank, displayLayouts[avatar.id]?[display.id] == nil else { return }
        let reference = referenceLayout(for: avatar, on: display)
        displayLayouts[avatar.id, default: [:]][display.id] = reference
        persistDisplayLayouts()
    }

    func editPlacement(on display: ScreenSaverDisplay, shrinksToFit: Bool = false,
                       _ edit: (inout AvatarPlacement) -> Void) {
        guard hasScheme else { return }
        let current = placement(for: selectedAvatar, on: display)
        var proposed = current
        edit(&proposed)
        guard proposed != current else { return }
        let result = AvatarComposition.constrain(proposed, from: current, manifest: selectedAvatar.manifest,
                                                 in: CGRect(origin: .zero, size: display.size), timeInsets: display.timeInsets,
                                                 shrinksToFit: shrinksToFit)
        if let limit = result.limit { reportLayoutLimit(limit) }
        guard result.placement != current else { return }
        save(result.placement, for: selectedAvatar, on: display)
    }

    func timeSize(on display: ScreenSaverDisplay) -> Double? {
        let shortSide = min(display.size.width, display.size.height)
        guard shortSide > 0, let time = composition(on: display).time else { return nil }
        return Double(time.fontSize / shortSide)
    }

    func composition(on display: ScreenSaverDisplay) -> AvatarComposition {
        AvatarComposition.resolve(manifest: selectedAvatar.manifest, placement: savedPlacement(for: selectedAvatar, on: display),
                                  in: CGRect(origin: .zero, size: display.size), timeInsets: display.timeInsets)
    }

    func resizeTime(to size: Double, from base: AvatarComposition, on display: ScreenSaverDisplay) {
        guard hasScheme else { return }
        let result = AvatarComposition.resizeTime(
            to: size, from: base.placement, manifest: selectedAvatar.manifest,
            in: CGRect(origin: .zero, size: display.size), timeInsets: display.timeInsets)
        reportTimeResize(result)
        guard result.placement != placement(for: selectedAvatar, on: display) else { return }
        save(result.placement, for: selectedAvatar, on: display)
    }

    func reportTimeResize(_ result: (placement: AvatarPlacement, limit: AvatarComposition.TimeLimit?)) {
        let reason: TimeRoomNotice.Reason
        switch result.limit {
        case .avatar: reason = .timeAvatar
        case .screen: reason = .timeScreen
        case nil:
            if let notice = timeNotice, notice.isAboutTheTime { timeNotice = nil }
            return
        }
        guard timeNotice?.reason != reason || timeNotice?.avatarID != selectedAvatar.id else { return }
        timeNotice = TimeRoomNotice(reason, avatarID: selectedAvatar.id)
    }

    func setShowsDate(_ showsDate: Bool, on display: ScreenSaverDisplay?) {
        let before = display.map { composition(on: $0) }
        customize { manifest in
            var time = manifest.time ?? AvatarTimeDisplay()
            time.showsDate = showsDate
            manifest.time = time
        }
        guard showsDate, let display, let before, before.placement.timeSize != nil, let had = before.time?.fontSize,
              before.time?.showsDate == false, let has = composition(on: display).time?.fontSize, has < had * 0.99 else { return }
        resizeTime(to: Double(had / min(display.size.width, display.size.height)), from: before, on: display)
    }

    func reportLayoutLimit(_ limit: AvatarComposition.Limit) {
        timeNotice = TimeRoomNotice(limit == .size ? .size : .position, avatarID: selectedAvatar.id)
    }

    private func save(_ placement: AvatarPlacement, for avatar: Avatar, on display: ScreenSaverDisplay) {
        displayLayouts[avatar.id, default: [:]][display.id] =
            AvatarDisplayLayout(placement: placement, aspectRatio: display.aspectRatio, editedAt: Date())
        persistDisplayLayouts()
    }

    func setShowsTime(_ isEnabled: Bool, on display: ScreenSaverDisplay?) {
        let before = display.map { savedPlacement(for: selectedAvatar, on: $0) }
        customize { manifest in
            var time = manifest.time ?? AvatarTimeDisplay()
            time.isEnabled = isEnabled
            manifest.time = time
        }
        guard isEnabled, let display, let before, selectedAvatar.manifest.time?.isEnabled == true else { return }
        let fitted = placement(for: selectedAvatar, on: display)
        guard fitted.scale < before.scale - 0.001 else { return }
        save(fitted, for: selectedAvatar, on: display)
    }

    func systemScreenSaverSnapshot() -> SystemScreenSaverSnapshot {
        let avatar = selectedAvatar
        return SystemScreenSaverSnapshot(manifest: avatar.isBlank ? .default : avatar.manifest, layouts: displayLayouts[avatar.id, default: [:]],
                                         language: language.rawValue, isBlank: avatar.isBlank ? true : nil)
    }

    private func referenceLayout(for avatar: Avatar, on display: ScreenSaverDisplay) -> AvatarDisplayLayout {
        AvatarDisplayLayout.reference(in: displayLayouts[avatar.id, default: [:]], for: display,
                                      manifest: avatar.manifest)
    }

    private func persistDisplayLayouts() {
        let persistent = displayLayouts.compactMapValues { layouts in
            let saved = layouts.filter { !$0.key.hasPrefix("session:") }
            return saved.isEmpty ? nil : saved
        }
        if let data = try? JSONEncoder().encode(persistent) {
            defaults.set(data, forKey: Self.displayLayoutsKey)
        }
    }

    static var shapeOptions: [AvatarOption] { AvatarCatalog.offeredShapeOptions }

    func customize(_ edit: (inout AvatarManifest) -> Void) {
        guard hasScheme else { return }
        var manifest = selectedAvatar.manifest
        edit(&manifest)
        guard manifest != selectedAvatar.manifest else { return }
        manifest.cameraEnabled = manifest.cameraEnabled ?? cameraEnabled(for: selectedAvatar)
        var id = selectedAvatar.id
        if !availableAvatars.contains(where: { $0.id == id }) {
            manifest.id = UUID().uuidString.lowercased()
            id = "custom.\(manifest.id)"
        }
        saveChanges(manifest, to: id)
    }

    func switchType(to type: AvatarType, figure: BustCharacter? = nil) {
        guard hasScheme else { return }
        let source = selectedAvatar
        let oldType = source.manifest.avatarType
        var manifest = source.manifest
        manifest.switchType(to: type, figure: figure)
        guard manifest != source.manifest else { return }
        guard type != oldType else { return customize { $0 = manifest } }

        let leaving = TypeComposition(layouts: displayLayouts[source.id, default: [:]].filter { !$0.key.hasPrefix("session:") },
                                      scale: manifest.scale, position: manifest.position,
                                      layoutAspectRatio: manifest.layoutAspectRatio, presets: manifest.layouts)
        var aside = typeCompositions[source.id, default: [:]]
        aside[oldType.rawValue] = leaving
        let arriving = aside.removeValue(forKey: type.rawValue)
            ?? TypeComposition(layouts: [:], scale: AvatarManifest.starter(type).scale,
                               position: AvatarManifest.starter(type).position, layoutAspectRatio: nil)
        manifest.scale = arriving.scale
        manifest.position = arriving.position
        manifest.layoutAspectRatio = arriving.layoutAspectRatio
        manifest.layouts = arriving.presets
        if let name = renamedForType(source, from: oldType, to: type) { manifest.name = name }
        customize { $0 = manifest }

        let id = selectedAvatar.id
        displayLayouts[id] = arriving.layouts.isEmpty ? nil : arriving.layouts
        persistDisplayLayouts()
        typeCompositions[id] = aside
        persistTypeCompositions()
    }

    private func renamedForType(_ avatar: Avatar, from oldType: AvatarType, to type: AvatarType) -> String? {
        let typeNames = AppLanguage.allCases.map { $0.text(oldType.nameKey) } + oldType.formerNames
        let isDefault = AppLanguage.allCases.contains { language in
            typeNames.contains { typeName in
                let pattern = language.text("avatar.default_name", typeName, "")
                guard avatar.name.hasPrefix(pattern) else { return false }
                let number = avatar.name.dropFirst(pattern.count)
                return !number.isEmpty && number.allSatisfy(\.isNumber)
            }
        }
        return isDefault ? defaultSchemeName(for: type, in: language) : nil
    }

    private func persistTypeCompositions() {
        let kept = typeCompositions.filter { !$0.value.isEmpty }
        if let data = try? JSONEncoder().encode(kept) {
            defaults.set(data, forKey: Self.typeCompositionsKey)
        }
    }

    func createScheme(named name: String, type: AvatarType? = nil) {
        let avatar = selectedAvatar
        let requestedType = type ?? avatar.manifest.avatarType
        var manifest = avatar.manifest
        let startsFresh = avatar.isBlank || requestedType != manifest.avatarType
        if startsFresh { manifest = AvatarManifest.starter(requestedType) }
        manifest.type = requestedType
        let sourceID = startsFresh ? nil : avatar.id
        createScheme(from: manifest, named: name, cameraEnabled: newSchemesUseCamera, copyingLayoutsFrom: sourceID)
    }

    func defaultSchemeName(for type: AvatarType, in language: AppLanguage) -> String {
        let typeName = language.text(type.nameKey)
        let taken = Set(availableAvatars.map { $0.displayName(in: language) })
        var number = 1
        while taken.contains(language.text("avatar.default_name", typeName, String(number))) { number += 1 }
        return language.text("avatar.default_name", typeName, String(number))
    }

    func duplicateScheme(id: String, in language: AppLanguage) {
        guard let avatar = availableAvatars.first(where: { $0.id == id }) else { return }
        let nameLimit = 80 - language.text("avatar.copy_name", "").count
        let baseName = String(avatar.displayName(in: language).prefix(nameLimit))
        copyScheme(avatar, named: language.text("avatar.copy_name", baseName))
    }

    private func copyScheme(_ avatar: Avatar, named name: String) {
        createScheme(from: avatar.manifest, named: name, cameraEnabled: cameraEnabled(for: avatar),
                     copyingLayoutsFrom: avatar.id)
    }

    private func createScheme(from source: AvatarManifest, named name: String, cameraEnabled: Bool,
                              copyingLayoutsFrom sourceID: String?) {
        var manifest = source
        manifest.cameraEnabled = cameraEnabled
        manifest.trackingMode = nil
        manifest.id = UUID().uuidString.lowercased()
        manifest.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        saveChanges(manifest, to: "custom.\(manifest.id)", copyingLayoutsFrom: sourceID)
    }

    func renameScheme(id: String, to name: String) {
        guard let avatar = availableAvatars.first(where: { $0.id == id }) else { return }
        var manifest = avatar.manifest
        manifest.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard manifest.name != avatar.displayName(in: language) else { return }
        saveChanges(manifest, to: id, selectSaved: false)
    }

    func moveScheme(id: String, to index: Int) {
        guard let current = availableAvatars.firstIndex(where: { $0.id == id }) else { return }
        let target = min(max(index, 0), availableAvatars.count - 1)
        guard target != current else { return }
        var moved = availableAvatars
        moved.insert(moved.remove(at: current), at: target)
        availableAvatars = moved
        saveSchemeOrder()
    }

    func moveScheme(id: String, by offset: Int) {
        guard let current = availableAvatars.firstIndex(where: { $0.id == id }) else { return }
        moveScheme(id: id, to: current + offset)
    }

    private func saveSchemeOrder() {
        let order = SchemeOrder.merged(listed: availableAvatars.map(\.id), into: schemeOrder)
        guard order != schemeOrder else { return }
        schemeOrder = order
        defaults.set(order, forKey: Self.schemeOrderKey)
    }

    func deleteScheme(id: String) {
        guard let index = availableAvatars.firstIndex(where: { $0.id == id }) else { return }
        let avatar = availableAvatars[index]
        do {
            if !avatar.isBundled { try FileManager.default.removeItem(at: avatar.directory) }
            if avatar.isBuiltIn {
                deletedBuiltIns.insert(id)
                defaults.set(deletedBuiltIns.sorted(), forKey: Self.deletedBuiltInsKey)
            }
            displayLayouts.removeValue(forKey: avatar.id)
            persistDisplayLayouts()
            if typeCompositions.removeValue(forKey: avatar.id) != nil { persistTypeCompositions() }
            availableAvatars.remove(at: index)
            schemeOrder.removeAll { $0 == avatar.id }
            defaults.set(schemeOrder, forKey: Self.schemeOrderKey)
            if selectedAvatar.id == id {
                select(availableAvatars.isEmpty ? .blank : availableAvatars[min(index, availableAvatars.count - 1)])
            }
            error = nil
        } catch { self.error = Self.failure("avatar.delete_failed", error) }
    }

    private static func builtInFolderName(_ id: String) -> String { "built-in-\(id)" }

    private func saveChanges(_ manifest: AvatarManifest, to id: String, copyingLayoutsFrom sourceID: String? = nil,
                             selectSaved: Bool = true) {
        do {
            try saveScheme(manifest, to: id, copyingLayoutsFrom: sourceID, selectSaved: selectSaved)
        } catch { self.error = Self.failure("avatar.save_failed", error) }
    }

    private func saveScheme(_ manifest: AvatarManifest, to id: String, copyingLayoutsFrom sourceID: String?,
                            selectSaved: Bool) throws {
        try AvatarPackLoader.validate(manifest)
        let existing = availableAvatars.firstIndex { $0.id == id }
        let destination: URL
        if let existing, !availableAvatars[existing].isBundled {
            destination = availableAvatars[existing].directory
        } else {
            let folder = existing == nil ? manifest.id : Self.builtInFolderName(id)
            destination = store.appendingPathComponent(folder, isDirectory: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(manifest)
        let manager = FileManager.default
        let alreadyExists = manager.fileExists(atPath: destination.path)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        do {
            try data.write(to: destination.appendingPathComponent("manifest.json"), options: .atomic)
        } catch {
            if !alreadyExists { try? manager.removeItem(at: destination) }
            throw error
        }
        let avatar = Avatar(id: id, name: manifest.name, manifest: manifest, directory: destination)
        if let existing, availableAvatars[existing].manifest.avatarType != manifest.avatarType {
            displayLayouts.removeValue(forKey: id)
            persistDisplayLayouts()
        } else if let sourceID, sourceID != id, let layouts = displayLayouts[sourceID] {
            displayLayouts[id] = layouts
            persistDisplayLayouts()
            if let aside = typeCompositions[sourceID] {
                typeCompositions[id] = aside
                persistTypeCompositions()
            }
        }
        if let existing { availableAvatars[existing] = avatar }
        else {
            availableAvatars.append(avatar)
            saveSchemeOrder()
        }
        if selectSaved { select(id: id) }
        else if selectedAvatar.id == id { selectedAvatar = avatar }
        error = nil
    }
}

struct TypeComposition: Codable {
    var layouts: [String: AvatarDisplayLayout]
    var scale: Double?
    var position: AvatarPosition?
    var layoutAspectRatio: Double?
    var presets: [AvatarDisplayLayout]?
}

struct TimeRoomNotice: Equatable {
    enum Reason: Equatable { case size, position, timeAvatar, timeScreen }

    let id = UUID()
    let reason: Reason
    let avatarID: String

    init(_ reason: Reason, avatarID: String) {
        self.reason = reason
        self.avatarID = avatarID
    }

    var textKey: String {
        switch reason {
        case .size: "time.limit.size"
        case .position: "time.limit.position"
        case .timeAvatar: "time.limit.avatar"
        case .timeScreen: "time.limit.screen"
        }
    }

    var isAboutTheTime: Bool { reason == .timeAvatar || reason == .timeScreen }

    static let duration = Duration.seconds(2)
}

struct SchemeFeedback: Equatable {
    let isFailure: Bool
    let title: AppMessage
}

struct AvatarPalette: Identifiable, Equatable {
    let id: String
    let background: String
    let body: String
    let eyes: String

    var nameKey: String { "palette.\(id)" }

    func eyeColor(for type: AvatarType) -> String { type == .twoEyes ? body : eyes }

    func matches(_ manifest: AvatarManifest) -> Bool {
        func same(_ a: String, _ b: String) -> Bool { a.caseInsensitiveCompare(b) == .orderedSame }
        return same(manifest.backgroundColor, background) && same(manifest.eyeColor, eyeColor(for: manifest.avatarType))
            && (manifest.avatarType == .twoEyes || same(manifest.bodyColor, body))
    }

    func apply(to manifest: inout AvatarManifest) {
        manifest.backgroundColor = background
        manifest.eyeColor = eyeColor(for: manifest.avatarType)
        if manifest.avatarType != .twoEyes { manifest.bodyColor = body }
    }
}

extension AvatarManifest {
    static func sample(for type: AvatarType) -> AvatarManifest {
        var sample = starter(type)
        if type == .bust { sample.facing = 0 }
        AvatarCatalog.samplePalette.apply(to: &sample)
        if type == .sprite {
            sample.bodyShape = "nuage"
            sample.mouth = .smile
        }
        sample.id = "sample.\(type.rawValue)"
        return sample
    }

    static func sample(like manifest: AvatarManifest) -> AvatarManifest {
        var sample = sample(for: manifest.avatarType)
        if manifest.avatarType == .bust { sample.character = manifest.bustCharacter.id }
        return sample
    }

    var palette: AvatarPalette? { AvatarCatalog.palettes.first { $0.matches(self) } }
}

struct AvatarOption: Identifiable {
    let id: String
    let nameKey: String
}

enum AvatarCatalog {
    static let palettes: [AvatarPalette] = [
        .init(id: "mint", background: "#071A17", body: "#2FBFA0", eyes: "#ECFFF6"),
        .init(id: "dusk", background: "#170E24", body: "#AC8DE4", eyes: "#FAF0FF"),
        .init(id: "violet_lime", background: "#6A3FB5", body: "#9BE84A", eyes: "#21113F"),
        .init(id: "honey", background: "#1F4FD8", body: "#FFC933", eyes: "#101F5C"),
        .init(id: "berry", background: "#EDE2D0", body: "#F04167", eyes: "#553021"),
        .init(id: "cream", background: "#F1EFE9", body: "#A1A9D7", eyes: "#212B45")
    ]
    static let samplePalette = AvatarPalette(id: "sample", background: "#080C15", body: "#7187C9", eyes: "#F3F1FF")
    static let shapeOptions: [AvatarOption] = [
        .init(id: "cercle", nameKey: "avatar.shape.cercle"), .init(id: "galet", nameKey: "avatar.shape.galet"),
        .init(id: "squircle", nameKey: "avatar.shape.squircle"), .init(id: "capsule", nameKey: "avatar.shape.capsule"),
        .init(id: "triangle", nameKey: "avatar.shape.triangle"), .init(id: "hexagone", nameKey: "avatar.shape.hexagone"),
        .init(id: "nuage", nameKey: "avatar.shape.nuage"), .init(id: "goutte", nameKey: "avatar.shape.goutte"),
        .init(id: "caca", nameKey: "avatar.shape.caca"), .init(id: "robot", nameKey: "avatar.shape.robot")
    ]
    static let shelvedShapeIDs: Set<String> = ["hexagone", "goutte"]
    static var offeredShapeOptions: [AvatarOption] {
        ShelvedFeatures.areOffered ? shapeOptions : shapeOptions.filter { !shelvedShapeIDs.contains($0.id) }
    }
    static let legacyRestExpressions: Set<String> = [
        "neutre", "attentif", "surpris", "excite", "heureux", "hilare", "colere", "triste",
        "effraye", "mefiant", "confus", "curieux", "fier", "timide", "blase", "somnolent"
    ]
    static let colorOptions: [AvatarOption] = [
        .init(id: "#0A0A0C", nameKey: "avatar.color.ink"), .init(id: "#8B5E3C", nameKey: "avatar.color.brown"),
        .init(id: "#E8483F", nameKey: "avatar.color.coral"), .init(id: "#F08A24", nameKey: "avatar.color.orange"),
        .init(id: "#F0B429", nameKey: "avatar.color.amber"), .init(id: "#2FBFA0", nameKey: "avatar.color.mint"),
        .init(id: "#3B93F0", nameKey: "avatar.color.sky"), .init(id: "#8B5CF6", nameKey: "avatar.color.violet"),
        .init(id: "#E152B0", nameKey: "avatar.color.rose"), .init(id: "#FF9EBB", nameKey: "avatar.color.pink"),
        .init(id: "#A3A3A3", nameKey: "avatar.color.gray"), .init(id: "#F1EFE9", nameKey: "avatar.color.cream")
    ]
}
