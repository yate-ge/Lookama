import SwiftUI

struct ResizeHandles: View {
    let pivot: CGPoint
    let extent: CGRect
    let outline: CGRect
    let isShown: Bool
    let onDrag: (Double) -> Void
    let onEnd: () -> Void
    @State private var start: (pivot: CGPoint, length: CGFloat)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "resize"
    static let reach: CGFloat = 16
    private static let grabSize: CGFloat = 24

    static func isOnHandle(_ point: CGPoint, of outline: CGRect) -> Bool {
        Corner.allCases.contains { corner in
            let handle = corner.point(of: outline)
            return max(abs(point.x - handle.x), abs(point.y - handle.y)) <= grabSize / 2
        }
    }

    static func factor(from start: CGPoint, to now: CGPoint, pivot: CGPoint, length: CGFloat) -> Double {
        func distance(_ point: CGPoint) -> CGFloat { hypot(point.x - pivot.x, point.y - pivot.y) }
        let began = distance(start), length = max(length, began)
        guard length > 1 else { return 1 }
        return Double(max(0, 1 + (distance(now) - began) / length))
    }

    private enum Corner: CaseIterable {
        case topLeading, topTrailing, bottomLeading, bottomTrailing

        func point(of rect: CGRect) -> CGPoint {
            switch self {
            case .topLeading: CGPoint(x: rect.minX, y: rect.minY)
            case .topTrailing: CGPoint(x: rect.maxX, y: rect.minY)
            case .bottomLeading: CGPoint(x: rect.minX, y: rect.maxY)
            case .bottomTrailing: CGPoint(x: rect.maxX, y: rect.maxY)
            }
        }

        @available(macOS 15, *)
        var pointer: FrameResizePosition {
            switch self {
            case .topLeading: .topLeading
            case .topTrailing: .topTrailing
            case .bottomLeading: .bottomLeading
            case .bottomTrailing: .bottomTrailing
            }
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Corner.allCases, id: \.self) { corner in
                handle(corner, at: corner.point(of: outline))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .coordinateSpace(.named(Self.space))
        .animation(StageAreaOutline.fade(in: isShown, reduceMotion: reduceMotion)) { $0.opacity(isShown ? 1 : 0) }
        .allowsHitTesting(isShown)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func handle(_ corner: Corner, at point: CGPoint) -> some View {
        let knob = Circle()
            .fill(.primary)
            .frame(width: 9, height: 9)
            .frame(width: Self.grabSize, height: Self.grabSize)
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    let far = corner.point(of: extent)
                    let start = start ?? (pivot, hypot(far.x - pivot.x, far.y - pivot.y))
                    self.start = start
                    onDrag(Self.factor(from: value.startLocation, to: value.location,
                                       pivot: start.pivot, length: start.length))
                }
                .onEnded { _ in
                    start = nil
                    onEnd()
                })
        if #available(macOS 15, *) {
            knob.pointerStyle(.frameResize(position: corner.pointer)).position(point)
        } else {
            knob.position(point)
        }
    }
}

enum StageArea: Equatable {
    case character, time

    static func pointed(at point: CGPoint?, character: CGRect, characterOutline: CGRect,
                        time: CGRect?, timeOutline: CGRect?, shown: StageArea?) -> StageArea? {
        guard let point else { return nil }
        if shown == .character, ResizeHandles.isOnHandle(point, of: characterOutline) { return .character }
        if shown == .time, let timeOutline, ResizeHandles.isOnHandle(point, of: timeOutline) { return .time }
        func distance(_ rect: CGRect) -> CGFloat {
            hypot(max(rect.minX - point.x, 0, point.x - rect.maxX), max(rect.minY - point.y, 0, point.y - rect.maxY))
        }
        let toCharacter = character.isNull ? .infinity : distance(character)
        let toTime = time.map(distance) ?? .infinity
        guard min(toCharacter, toTime) <= ResizeHandles.reach else { return nil }
        return toTime <= toCharacter ? .time : .character
    }
}

final class StageAreaHold {
    var area: StageArea?
}
