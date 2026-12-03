import CoreGraphics
import Foundation

enum TimeSize: String, Codable, CaseIterable, Identifiable {
    case small, medium, large

    var id: Self { self }
    var cap: CGFloat {
        switch self {
        case .small: return 0.18
        case .medium: return 0.26
        case .large: return 0.38
        }
    }
}

enum TimeStyle: String, Codable, CaseIterable, Identifiable {
    case rounded, thin, condensed, flip, stacked

    var id: Self { self }
    var nameKey: String { "time.style.\(rawValue)" }

    var block: (width: CGFloat, height: CGFloat, datedHeight: CGFloat) {
        switch self {
        case .rounded: return (2.8, 1.2, 1.7)
        case .thin: return (2.7, 1.2, 1.7)
        case .condensed: return (1.9, 1.2, 1.7)
        case .flip: return (2.9, 1.45, 1.95)
        case .stacked: return (1.4, 2.0, 2.45)
        }
    }
}

struct AvatarTimeDisplay: Codable, Equatable {
    var isEnabled: Bool
    var size: TimeSize
    var showsDate: Bool
    var style: TimeStyle

    private enum CodingKeys: String, CodingKey {
        case isEnabled = "enabled", size, showsDate, style
    }

    init(isEnabled: Bool = false, size: TimeSize = .medium, showsDate: Bool = true,
         style: TimeStyle = .rounded) {
        self.isEnabled = isEnabled
        self.size = size
        self.showsDate = showsDate
        self.style = style
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try values.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        size = (try? values.decodeIfPresent(String.self, forKey: .size)).flatMap { $0 }.flatMap(TimeSize.init) ?? .medium
        showsDate = try values.decodeIfPresent(Bool.self, forKey: .showsDate) ?? true
        style = (try? values.decodeIfPresent(String.self, forKey: .style)).flatMap { $0 }.flatMap(TimeStyle.init) ?? .rounded
    }
}

enum TimeLayout {
    static let marginRatio: CGFloat = 0.05
    static let gap: CGFloat = 12
    static let minimumRatio: CGFloat = 0.10
    static let dateRatio: CGFloat = 0.14
    static let dateWidthPerPoint: CGFloat = 1.6
    static let sizeRange: ClosedRange<Double> = Double(minimumRatio)...0.5
    static let sizeTolerance: CGFloat = 0.015
    static let switchAdvantage: CGFloat = 1.15
    static let switchDuration = 0.25

    static let widthPerPoint = TimeStyle.rounded.block.width
    static let heightPerPoint = TimeStyle.rounded.block.height
    static let datedHeightPerPoint = TimeStyle.rounded.block.datedHeight
    static let driftReach: CGFloat = 0.35

    enum Side: String, CaseIterable {
        case top, bottom, left, right
    }

    struct Insets: Equatable {
        var top: CGFloat = 0
        var left: CGFloat = 0
        var bottom: CGFloat = 0
        var right: CGFloat = 0

        static let zero = Insets()

        func scaled(by factor: CGFloat) -> Insets {
            Insets(top: top * factor, left: left * factor, bottom: bottom * factor, right: right * factor)
        }
    }

    struct Request: Equatable {
        var screen: CGSize
        var margin: CGFloat
        var insets: Insets = .zero
        var avatar: CGRect
        var cap: CGFloat
        var holdsSize = false
        var wantsDate: Bool
        var gap: CGFloat = TimeLayout.gap
        var style: TimeStyle = .rounded
        var current: Side?
        var sides: Set<Side> = Set(Side.allCases)
        var axis: CGFloat?
    }

    struct Placement: Equatable {
        let side: Side
        let frame: CGRect
        let fontSize: CGFloat
        let showsDate: Bool
        var dateBasis: CGFloat?
        var style: TimeStyle = .rounded
        var region: CGRect = .null
        var driftsSideways = true

        func drifted(minute: Int) -> Placement {
            guard !region.isNull else { return self }
            let reach = fontSize * TimeLayout.driftReach
            let roomX = driftsSideways ? min(reach, max(0, (region.width - frame.width) / 2)) : 0
            let roomY = min(reach, max(0, (region.height - frame.height) / 2))
            let turn = Double(minute) * 2 * .pi
            let offset = CGPoint(x: CGFloat(sin(turn / 37)) * roomX, y: CGFloat(sin(turn / 29 + 1)) * roomY)
            return Placement(side: side, frame: frame.offsetBy(dx: offset.x, dy: offset.y), fontSize: fontSize,
                             showsDate: showsDate, dateBasis: dateBasis, style: style, region: region, driftsSideways: driftsSideways)
        }
    }

    private struct Candidate {
        let side: Side
        let region: CGRect
        let fontSize: CGFloat
    }

    static func place(_ request: Request) -> Placement? {
        let screen = CGRect(origin: .zero, size: request.screen)
        let shortSide = min(request.screen.width, request.screen.height)
        guard shortSide > 0, request.screen.width.isFinite, request.screen.height.isFinite else { return nil }
        let insets = request.insets
        let left = max(request.margin, insets.left), right = max(request.margin, insets.right)
        let top = max(request.margin, insets.top), bottom = max(request.margin, insets.bottom)
        let safe = CGRect(x: left, y: top, width: request.screen.width - left - right,
                          height: request.screen.height - top - bottom)
        guard safe.width > 0, safe.height > 0 else { return nil }
        let minimum = shortSide * minimumRatio
        let cap = max(minimum, shortSide * request.cap)
        let block = request.style.block
        let widthPerPoint = block.width, heightPerPoint = block.height, datedHeightPerPoint = block.datedHeight
        let dateHeightPerPoint = datedHeightPerPoint - heightPerPoint
        let smallestBasis = shortSide * dateRatio

        let candidates = preferredOrder(for: request.screen).filter(request.sides.contains).compactMap { side -> Candidate? in
            guard var region = region(on: side, of: safe, around: request.avatar, gap: request.gap) else { return nil }
            if let axis = request.axis, side == .top || side == .bottom {
                let half = min(axis - region.minX, region.maxX - axis)
                guard half > 0 else { return nil }
                region = CGRect(x: axis - half, y: region.minY, width: half * 2, height: region.height)
            }
            let plain = min(cap, region.width / widthPerPoint, region.height / heightPerPoint)
            if request.wantsDate {
                var dated = min(cap, region.width / widthPerPoint, region.height / datedHeightPerPoint)
                if dated < smallestBasis {
                    guard region.width >= smallestBasis * dateWidthPerPoint else { return nil }
                    dated = min(cap, smallestBasis, region.width / widthPerPoint,
                                (region.height - smallestBasis * dateHeightPerPoint) / heightPerPoint)
                }
                guard dated >= minimum - 0.0001 else { return nil }
                return Candidate(side: side, region: region, fontSize: dated)
            }
            guard plain >= minimum - 0.0001 else { return nil }
            return Candidate(side: side, region: region, fontSize: plain)
        }
        guard let largest = candidates.map(\.fontSize).max() else { return nil }

        var choice = candidates.first { $0.fontSize * switchAdvantage >= largest }
        if let current = request.current, let held = candidates.first(where: { $0.side == current }),
           held.fontSize * switchAdvantage >= largest {
            choice = held
        }
        if request.holdsSize {
            let whole = candidates.filter { $0.fontSize >= cap * (1 - sizeTolerance) }
            choice = whole.first { $0.side == request.current } ?? whole.first ?? choice
        }
        guard let choice else { return nil }
        let basis = request.wantsDate ? max(choice.fontSize, smallestBasis) : 0
        let size = CGSize(width: max(choice.fontSize * widthPerPoint, choice.fontSize < basis ? basis * dateWidthPerPoint : 0),
                          height: choice.fontSize * heightPerPoint + basis * dateHeightPerPoint)
        let frame = CGRect(x: choice.region.midX - size.width / 2, y: choice.region.midY - size.height / 2,
                           width: size.width, height: size.height)
        let centred = request.axis != nil && (choice.side == .top || choice.side == .bottom)
        return Placement(side: choice.side, frame: frame, fontSize: choice.fontSize, showsDate: request.wantsDate,
                         dateBasis: choice.fontSize < basis ? basis : nil, style: request.style, region: choice.region, driftsSideways: !centred)
    }

    static func fits(_ request: Request) -> Bool { place(request) != nil }

    static func largest(in range: ClosedRange<Double>, where passes: (Double) -> Bool) -> Double? {
        guard passes(range.lowerBound) else { return nil }
        if passes(range.upperBound) { return range.upperBound }
        var low = range.lowerBound, high = range.upperBound
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if passes(middle) { low = middle } else { high = middle }
        }
        return low
    }

    static func preferredOrder(for screen: CGSize) -> [Side] {
        screen.height > screen.width ? [.bottom, .top, .right, .left] : [.right, .left, .bottom, .top]
    }

    private static func region(on side: Side, of safe: CGRect, around avatar: CGRect, gap: CGFloat) -> CGRect? {
        var minX = safe.minX, maxX = safe.maxX, minY = safe.minY, maxY = safe.maxY
        switch side {
        case .top: maxY = min(maxY, avatar.minY - gap)
        case .bottom: minY = max(minY, avatar.maxY + gap)
        case .left: maxX = min(maxX, avatar.minX - gap)
        case .right: minX = max(minX, avatar.maxX + gap)
        }
        guard maxX > minX, maxY > minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
