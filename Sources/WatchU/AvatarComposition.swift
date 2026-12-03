import CoreGraphics
import Foundation

struct AvatarComposition {
    let placement: AvatarPlacement
    let time: TimeLayout.Placement?
    let center: CGPoint
    let safeArea: CGRect
    let reach: CGRect
    var symbolOnLeft = false

    enum Limit: Equatable {
        case size, position
    }

    struct Footprint {
        let safe: CGRect
        let eyes: CGRect
        var room: CGRect = .null
        var floor: CGFloat?
        var symbol: CGRect = .null
        var mirroredSymbol: CGRect = .null

        func safe(symbolOnLeft: Bool) -> CGRect {
            let room = symbolOnLeft ? mirroredSymbol : symbol
            return room.isNull ? safe : safe.union(room)
        }
    }

    static func resolve(manifest: AvatarManifest, placement: AvatarPlacement, in bounds: CGRect,
                        referenceShortSide: CGFloat? = nil, timeInsets: TimeLayout.Insets = .zero,
                        currentSide: TimeLayout.Side? = nil) -> AvatarComposition {
        var stage = Stage(manifest: manifest, bounds: bounds, referenceShortSide: referenceShortSide,
                          timeInsets: timeInsets)
        let range = AvatarManifest.scaleRange
        let scale = placement.scale.isFinite ? min(range.upperBound, max(range.lowerBound, placement.scale)) : 1
        let position = placement.confined(to: manifest.avatarType).position
        var resolved = stage.keepingEyesVisible(placement.at(scale: scale, position: position))
        stage.settleDate(for: resolved)
        if !stage.isValid(resolved), let fitted = stage.largestScale(upTo: resolved.scale, of: resolved) {
            resolved = stage.keepingEyesVisible(resolved.at(scale: fitted, position: resolved.position))
        }
        let time = stage.time(for: resolved, current: currentSide)
        let onLeft = manifest.avatarType != .twoEyes && time?.side == .right
        return AvatarComposition(placement: resolved, time: time,
                                 center: stage.layout(resolved).center(at: resolved.position),
                                 safeArea: stage.safeArea(resolved), reach: stage.reach(resolved, symbolOnLeft: onLeft),
                                 symbolOnLeft: onLeft)
    }

    static func constrain(_ proposed: AvatarPlacement, from current: AvatarPlacement, manifest: AvatarManifest,
                          in bounds: CGRect, referenceShortSide: CGFloat? = nil, timeInsets: TimeLayout.Insets = .zero,
                          shrinksToFit: Bool = false) -> (placement: AvatarPlacement, limit: Limit?) {
        var stage = Stage(manifest: manifest, bounds: bounds, referenceShortSide: referenceShortSide,
                          timeInsets: timeInsets)
        let proposed = proposed.confined(to: manifest.avatarType)
        let current = current.confined(to: manifest.avatarType)
        let target = stage.keepingEyesVisible(proposed)
        stage.settleDate(for: target)
        if stage.isValid(target) { return (target, nil) }
        let showsTime = manifest.time?.isEnabled == true
        let resizes = abs(proposed.scale - current.scale) > 0.000_001
        if resizes || shrinksToFit || !stage.isValid(current) {
            guard let fitted = stage.largestScale(upTo: target.scale, of: target) else { return (current, nil) }
            let shrunk = stage.keepingEyesVisible(target.at(scale: fitted, position: target.position))
            return (shrunk, showsTime ? .size : nil)
        }
        func along(_ t: Double) -> AvatarPlacement {
            stage.keepingEyesVisible(target.at(scale: target.scale, position: AvatarPosition(
                x: current.position.x + (target.position.x - current.position.x) * t,
                y: current.position.y + (target.position.y - current.position.y) * t)))
        }
        let reach = TimeLayout.largest(in: 0...1) { stage.isValid(along($0)) } ?? 0
        return (reach > 0 ? along(reach) : current, showsTime ? .position : nil)
    }

    static func resizePivot(of placement: AvatarPlacement, manifest: AvatarManifest, in bounds: CGRect) -> CGPoint {
        Stage(manifest: manifest, bounds: bounds, referenceShortSide: nil, timeInsets: .zero).resizePivot(placement)
    }

    static func resizeCharacter(to wanted: Double, from base: AvatarPlacement, manifest: AvatarManifest, in bounds: CGRect,
                                referenceShortSide: CGFloat? = nil, timeInsets: TimeLayout.Insets = .zero)
        -> (placement: AvatarPlacement, limit: Limit?) {
        var stage = Stage(manifest: manifest, bounds: bounds, referenceShortSide: referenceShortSide, timeInsets: timeInsets)
        let base = base.confined(to: manifest.avatarType)
        guard wanted.isFinite else { return (base, nil) }
        let range = AvatarManifest.scaleRange
        let scale = min(range.upperBound, max(range.lowerBound, wanted))
        let pivot = stage.resizePivot(base)
        let before = stage.layout(base)
        let center = before.center(at: base.position)

        func at(_ scale: Double) -> AvatarPlacement {
            let after = stage.layout(base.at(scale: scale, position: base.position))
            let ratio = before.scale > 0 ? after.scale / before.scale : 1
            let move = CGSize(width: pivot.x + (center.x - pivot.x) * ratio - bounds.midX,
                              height: pivot.y + (center.y - pivot.y) * ratio - bounds.midY)
            return stage.keepingEyesVisible(base.at(scale: scale, position: after.moving(.center, by: move)))
        }
        let target = at(scale)
        stage.settleDate(for: target)
        if stage.isValid(target) { return (target, nil) }
        let limit: Limit? = manifest.time?.isEnabled == true ? .size : nil
        guard let fitted = TimeLayout.largest(in: range.lowerBound...scale, where: { stage.isValid(at($0)) }) else {
            return (base, limit)
        }
        return (at(fitted), limit)
    }

    enum TimeLimit: Equatable {
        case avatar, screen
    }

    static let smallestYield = 0.5

    static func resizeTime(to wanted: Double, from base: AvatarPlacement, manifest: AvatarManifest, in bounds: CGRect,
                           referenceShortSide: CGFloat? = nil, timeInsets: TimeLayout.Insets = .zero,
                           side: TimeLayout.Side? = nil) -> (placement: AvatarPlacement, limit: TimeLimit?) {
        var stage = Stage(manifest: manifest, bounds: bounds, referenceShortSide: referenceShortSide, timeInsets: timeInsets)
        let base = base.confined(to: manifest.avatarType)
        let shortSide = min(bounds.width, bounds.height)
        guard wanted.isFinite, shortSide > 0, manifest.time?.isEnabled == true else { return (base, nil) }
        let range = TimeLayout.sizeRange
        let size = min(range.upperBound, max(range.lowerBound, wanted))
        stage.settleDate(for: base)

        func at(_ scale: Double) -> AvatarPlacement {
            var placement = stage.keepingEyesVisible(base.at(scale: scale, position: base.position))
            placement.timeSize = size
            return placement
        }
        let sides = side.map { [$0] } ?? TimeLayout.Side.allCases
        func reach(_ scale: Double) -> Double {
            let placement = at(scale)
            return Double(sides.compactMap { stage.time(for: placement, onlyOn: $0)?.fontSize }
                .max() ?? 0) / Double(shortSide)
        }
        func holds(_ scale: Double, _ share: Double) -> Bool { reach(scale) >= share * 0.9999 }

        if holds(base.scale, size) { return (at(base.scale), nil) }
        let lowest = AvatarManifest.scaleRange.lowerBound
        let dateReturns = stage.scaleWhereDateReturns(below: base).map { $0 + 0.002 } ?? lowest
        let floor = min(base.scale, max(lowest, dateReturns, base.scale * smallestYield))
        let atFloor = reach(floor)
        guard atFloor > 0 else { return (base, nil) }
        let target = min(size, atFloor)
        let scale = holds(base.scale, target) ? base.scale
            : TimeLayout.largest(in: floor...base.scale) { holds($0, target) } ?? floor
        var placement = at(scale)
        placement.timeSize = target
        guard target < size * 0.999 else { return (placement, nil) }
        return (placement, reach(lowest) > atFloor * 1.001 ? .avatar : .screen)
    }

    private struct Reach {
        let side: CGFloat, top: CGFloat, bottom: CGFloat, hatTop: CGFloat
        var hatSide: CGFloat = 0
    }

    private static let reach: [String: Reach] = [
        "cercle": Reach(side: 117, top: 105, bottom: 107, hatTop: 129, hatSide: 132),
        "galet": Reach(side: 108, top: 95, bottom: 95, hatTop: 125, hatSide: 116),
        "squircle": Reach(side: 116, top: 113, bottom: 113, hatTop: 127, hatSide: 120),
        "capsule": Reach(side: 113, top: 89, bottom: 81, hatTop: 102, hatSide: 117),
        "triangle": Reach(side: 113, top: 117, bottom: 99, hatTop: 134, hatSide: 116),
        "hexagone": Reach(side: 109, top: 107, bottom: 107, hatTop: 129, hatSide: 118),
        "nuage": Reach(side: 105, top: 95, bottom: 95, hatTop: 117),
        "goutte": Reach(side: 79, top: 109, bottom: 101, hatTop: 127, hatSide: 99),
        "robot": Reach(side: 107, top: 121, bottom: 95, hatTop: 129)
    ]
    private static let widestReach = Reach(side: 113, top: 117, bottom: 113, hatTop: 129)
    static let twoEyesMargin = CGVector(dx: 0.45, dy: 0.4)
    static let pupillessTwoEyesMargin = CGVector(dx: 0.7, dy: 0.65)

    static func footprint(of manifest: AvatarManifest) -> Footprint {
        var footprint = solidFootprint(of: manifest)
        footprint.room = room(of: manifest, within: footprint.safe)
        footprint.symbol = symbolRoom(of: manifest, left: false)
        footprint.mirroredSymbol = manifest.avatarType == .twoEyes ? footprint.symbol : symbolRoom(of: manifest, left: true)
        return footprint
    }

    private static func room(of manifest: AvatarManifest, within safe: CGRect) -> CGRect {
        if manifest.avatarType == .bust { return safe }
        let style = manifest.resolvedEyes
        let key = "room|\(manifest.avatarType.rawValue)|\(manifest.shownBodyShape)|\(manifest.eyeSize ?? 1)|\(manifest.eyeSpacing ?? 0)"
            + "|\(manifest.restExpression)|\(manifest.nose?.rawValue ?? "")|\(manifest.mouth?.rawValue ?? "")"
            + "|\(manifest.noseStyle.rawValue)|\(manifest.mouthStyle.rawValue)|\(manifest.showsPupils)"
            + "|\(manifest.eyeShape.rawValue)|\(style.shownLashes?.rawValue ?? "")|\(style.brows?.rawValue ?? "")"
            + "|\((manifest.accessories ?? []).map(\.rawValue).joined(separator: ","))"
        roomLock.lock()
        if let cached = roomCache[key] { roomLock.unlock(); return cached }
        roomLock.unlock()
        var room = CGRect.null
        for x in [-1.0, -0.5, 0, 0.5, 1] {
            for y in [-1.0, -0.5, 0, 0.5, 1] {
                let frame = NativeBloubFrame.atRest(manifest, gaze: CGPoint(x: x, y: y))
                if manifest.avatarType != .twoEyes { room = room.union(frame.bodyPath.boundingBoxOfPath) }
                for mark in frame.eyes {
                    room = room.union(mark.path.boundingBoxOfPath.applying(mark.transform))
                }
                if manifest.worn(.eyewear) == .monocle, let mounts = frame.mounts {
                    room = room.union(NativeAvatarAccessories.monocleChainEnd(mounts))
                }
            }
        }
        room = room.union(headwearReach(of: manifest))
        let result = room.isNull ? safe : room
        roomLock.lock()
        roomCache[key] = result
        roomLock.unlock()
        return result
    }

    private static func symbolRoom(of manifest: AvatarManifest, left: Bool) -> CGRect {
        let key = "\(manifest.avatarType.rawValue)|\(manifest.shownBodyShape)|\(manifest.eyeSize ?? 1)|\(manifest.eyeSpacing ?? 0)"
            + "|\(manifest.eyeShape.rawValue)|\(manifest.showsPupils)|\(manifest.character ?? "")|\(manifest.bustFacing)"
            + "|\(manifest.noseStyle.rawValue)|\(manifest.mouthStyle.rawValue)|\(left)"
        roomLock.lock()
        if let cached = roomCache[key] { roomLock.unlock(); return cached }
        roomLock.unlock()
        var room = CGRect.null
        if let seat = NativeBloubEngine.symbolSeat(NativeBloubFrame.atRest(manifest), left: left) {
            room = ExpressionSymbolArt.room(seat: seat)
            if manifest.avatarType == .bust { room = room.applying(manifest.bustCharacter.toStage) }
        }
        roomLock.lock()
        roomCache[key] = room
        roomLock.unlock()
        return room
    }

    private static let roomLock = NSLock()
    private static var roomCache: [String: CGRect] = [:]

    private static func solidFootprint(of manifest: AvatarManifest) -> Footprint {
        if manifest.avatarType == .bust {
            let character = manifest.bustCharacter, toStage = character.toStage
            let rest = character.shape(yaw: manifest.bustFacing)
            var eyes = CGRect.null
            for eye in [rest.leftEye, rest.rightEye] {
                eyes = eyes.union(CGRect(x: eye.center.x - eye.radii.width, y: eye.center.y - eye.radii.height,
                                         width: eye.radii.width * 2, height: eye.radii.height * 2))
            }
            let safe = character.extent(facing: manifest.bustFacing).applying(toStage)
            return Footprint(safe: safe.union(headwearReach(of: manifest)),
                             eyes: eyes.applying(toStage), floor: (character.artBottom - character.centre) * character.stageScale)
        }
        if manifest.avatarType == .twoEyes {
            let size = TwoEyesEngine.pairSize(eyeSize: manifest.eyeSize ?? 1,
                                              spacing: manifest.eyeSpacing ?? TwoEyesEngine.defaultSpacing,
                                              single: manifest.eyeShape.isSingle)
            let eyes = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
            let margin = manifest.showsPupils && manifest.eyeShape.holdsPupil ? twoEyesMargin : pupillessTwoEyesMargin
            var safe = eyes.insetBy(dx: -size.height * margin.dx, dy: -size.height * margin.dy)
            safe.size.height += size.height * TwoEyesEngine.faceRoom(nose: manifest.noseStyle, mouth: manifest.mouthStyle)
            return Footprint(safe: safe, eyes: eyes)
        }
        let headwear = manifest.worn(.head)
        let wearsHat = headwear == .hat
        let style = manifest.resolvedEyes
        let key = "\(manifest.shownBodyShape)|\(manifest.eyeSize ?? 1)|\(manifest.restExpression)|\(headwear?.rawValue ?? "")"
            + "|\(manifest.noseStyle.rawValue)|\(manifest.mouthStyle.rawValue)"
            + "|\(style.shape?.rawValue ?? "")|\(style.shownLashes?.rawValue ?? "")|\(style.brows?.rawValue ?? "")"
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let cached = cache[key] { return cached }
        let reach = reach[manifest.shownBodyShape] ?? widestReach
        let side = wearsHat ? max(reach.side, reach.hatSide) : reach.side
        let top = wearsHat ? max(reach.top, reach.hatTop) : reach.top
        var safe = CGRect(x: -side, y: -top, width: side * 2, height: top + reach.bottom)
        if !wearsHat { safe = safe.union(headwearReach(of: manifest)) }
        let frame = NativeBloubFrame.atRest(manifest)
        let body = frame.bodyPath.boundingBoxOfPath
        var eyes = CGRect.null
        for eye in frame.eyes where eye.paint == .eye || eye.paint == .background {
            eyes = eyes.union(eye.path.boundingBoxOfPath.applying(eye.transform))
        }
        let footprint = Footprint(safe: safe, eyes: eyes.isNull ? body : eyes.intersection(body))
        cache[key] = footprint
        return footprint
    }

    static func headwearReach(of manifest: AvatarManifest) -> CGRect {
        guard let accessories = manifest.accessories, accessories.worn(.head) != nil else { return .null }
        var reach = CGRect.null
        for x in [-1.0, 0, 1] {
            for y in [-1.0, 0, 1] {
                let frame = NativeBloubFrame.atRest(manifest, gaze: CGPoint(x: x, y: y))
                for piece in NativeAvatarAccessories.headwearSilhouette(accessories, frame: frame) {
                    reach = reach.union(piece.boundingBoxOfPath)
                }
            }
        }
        return reach.isNull ? reach : reach.insetBy(dx: -4, dy: -4)
    }

    private static var cache: [String: Footprint] = [:]
    private static let cacheLock = NSLock()

    private struct Stage {
        let manifest: AvatarManifest
        let bounds: CGRect
        let footprint: Footprint
        let gap: CGFloat
        let tolerance: CGFloat
        let timeInsets: TimeLayout.Insets
        private var leavesOutDate = false

        init(manifest: AvatarManifest, bounds: CGRect, referenceShortSide: CGFloat?, timeInsets: TimeLayout.Insets) {
            self.manifest = manifest
            self.bounds = bounds
            self.timeInsets = timeInsets
            footprint = AvatarComposition.footprint(of: manifest)
            let shortSide = min(bounds.width, bounds.height)
            let reference = referenceShortSide.flatMap { $0 > 0 ? $0 : nil } ?? shortSide
            gap = TimeLayout.gap * shortSide / max(reference, 1)
            tolerance = shortSide * 0.001 + 0.01
        }

        func layout(_ placement: AvatarPlacement) -> NativeAvatarLayout.Placement {
            NativeAvatarLayout.placement(in: bounds, sizeMultiplier: placement.scale, type: manifest.avatarType)
        }

        private func rect(_ box: CGRect, _ placement: AvatarPlacement) -> CGRect {
            let layout = layout(placement)
            let center = layout.center(at: placement.position)
            return CGRect(x: center.x + box.minX * layout.scale, y: center.y + box.minY * layout.scale,
                          width: box.width * layout.scale, height: box.height * layout.scale)
        }

        func safeArea(_ placement: AvatarPlacement) -> CGRect { rect(footprint.room, placement) }

        func reach(_ placement: AvatarPlacement, symbolOnLeft: Bool) -> CGRect {
            rect(footprint.safe(symbolOnLeft: symbolOnLeft).union(footprint.room), placement)
        }

        private var smallestForDate: Double {
            manifest.avatarType == .twoEyes ? 0.4 : AvatarManifest.scaleRange.lowerBound
        }

        mutating func settleDate(for placement: AvatarPlacement) {
            guard let time = manifest.time, time.isEnabled, time.showsDate, !isValid(placement) else { return }
            leavesOutDate = placement.scale <= smallestForDate
                || self.time(for: keepingEyesVisible(placement.at(scale: smallestForDate, position: placement.position))) == nil
        }

        func scaleWhereDateReturns(below placement: AvatarPlacement) -> Double? {
            guard leavesOutDate else { return nil }
            var dated = self
            dated.leavesOutDate = false
            return dated.largestScale(upTo: placement.scale, of: placement)
        }

        func resizePivot(_ placement: AvatarPlacement) -> CGPoint {
            let layout = layout(placement)
            let center = layout.center(at: placement.position)
            if let floor = footprint.floor, abs(center.y + floor * layout.scale - bounds.maxY) <= tolerance {
                return CGPoint(x: center.x, y: bounds.maxY)
            }
            return center
        }

        func keepingEyesVisible(_ placement: AvatarPlacement) -> AvatarPlacement {
            let eyes = rect(footprint.eyes, placement)
            func shift(_ low: CGFloat, _ high: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat {
                if high - low > to - from { return (from + to) / 2 - (low + high) / 2 }
                if low < from { return from - low }
                if high > to { return to - high }
                return 0
            }
            var move = CGSize(width: shift(eyes.minX, eyes.maxX, bounds.minX, bounds.maxX),
                              height: shift(eyes.minY, eyes.maxY, bounds.minY, bounds.maxY))
            if let floor = footprint.floor {
                let layout = layout(placement)
                let bottom = layout.center(at: placement.position).y + floor * layout.scale
                if bottom + move.height < bounds.maxY { move.height = bounds.maxY - bottom }
            }
            guard abs(move.width) > tolerance / 4 || abs(move.height) > tolerance / 4 else { return placement }
            return placement.at(scale: placement.scale,
                                position: layout(placement).moving(placement.position, by: move))
        }

        func time(for placement: AvatarPlacement, current: TimeLayout.Side? = nil, onlyOn side: TimeLayout.Side? = nil) -> TimeLayout.Placement? {
            guard let time = manifest.time, time.isEnabled else { return nil }
            let shortSide = min(bounds.width, bounds.height)
            let avatar = safeArea(placement).offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            let range = TimeLayout.sizeRange
            let chosen = placement.timeSize.flatMap { $0.isFinite ? min(range.upperBound, max(range.lowerBound, $0)) : nil }
            var request = TimeLayout.Request(
                screen: bounds.size, margin: shortSide * TimeLayout.marginRatio, insets: timeInsets,
                avatar: avatar, cap: chosen.map { CGFloat($0) } ?? time.size.cap, wantsDate: time.showsDate && !leavesOutDate, gap: gap, style: time.style, current: current)
            request.holdsSize = chosen != nil
            if manifest.avatarType.centersHorizontally {
                request.sides = [.top, .bottom]
                request.axis = avatar.midX
            }
            if let side { request.sides.formIntersection([side]) }
            guard let placed = TimeLayout.place(request) else { return nil }
            return TimeLayout.Placement(side: placed.side, frame: placed.frame.offsetBy(dx: bounds.minX, dy: bounds.minY),
                                        fontSize: placed.fontSize, showsDate: placed.showsDate, dateBasis: placed.dateBasis,
                                        style: placed.style,
                                        region: placed.region.offsetBy(dx: bounds.minX, dy: bounds.minY),
                                        driftsSideways: placed.driftsSideways)
        }

        func isValid(_ placement: AvatarPlacement) -> Bool {
            let eyes = rect(footprint.eyes, placement)
            guard bounds.insetBy(dx: -tolerance, dy: -tolerance).contains(eyes) else { return false }
            return manifest.time?.isEnabled != true || time(for: placement) != nil
        }

        func largestScale(upTo scale: Double, of placement: AvatarPlacement) -> Double? {
            let lowest = AvatarManifest.scaleRange.lowerBound
            guard scale > lowest else { return nil }
            return TimeLayout.largest(in: lowest...scale) {
                isValid(keepingEyesVisible(placement.at(scale: $0, position: placement.position)))
            }
        }
    }
}

enum QuickComposition: CaseIterable {
    case center, left, right, corner, higher, lower

    static func options(for type: AvatarType) -> [QuickComposition] {
        type.centersHorizontally ? [.center, .higher, .lower] : [.center, .left, .right, .corner]
    }

    var position: AvatarPosition {
        switch self {
        case .center: return .center
        case .left: return AvatarPosition(x: -0.6, y: 0)
        case .right: return AvatarPosition(x: 0.6, y: 0)
        case .corner: return AvatarPosition(x: 0.85, y: 0.8)
        case .higher: return AvatarPosition(x: 0, y: -0.6)
        case .lower: return AvatarPosition(x: 0, y: 0.6)
        }
    }

    var titleKey: String {
        switch self {
        case .center: return "appearance.center"
        case .left: return "editor.quick.left"
        case .right: return "editor.quick.right"
        case .corner: return "editor.quick.corner"
        case .higher: return "editor.quick.higher"
        case .lower: return "editor.quick.lower"
        }
    }
}
