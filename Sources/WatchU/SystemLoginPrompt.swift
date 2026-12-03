import CoreGraphics
import Foundation

struct SystemLoginPrompt {
    static let timeout: TimeInterval = 30
    static let grace: TimeInterval = 1

    static let typingWindow: TimeInterval = 4

    private let saverStartedAt: TimeInterval

    init(saverStartedAt: TimeInterval) {
        self.saverStartedAt = saverStartedAt
    }

    func isShowing(idle: TimeInterval, at now: TimeInterval) -> Bool {
        guard idle.isFinite, idle >= 0, idle < Self.timeout else { return false }
        return now - idle > saverStartedAt + Self.grace
    }

    static func isTyping(keyIdle: TimeInterval, pointerIdle: TimeInterval = .infinity) -> Bool {
        keyIdle.isFinite && keyIdle >= 0 && keyIdle < typingWindow && keyIdle <= pointerIdle
    }

    static func gazeAway(from center: CGPoint, in bounds: CGRect) -> CGPoint {
        CGPoint(x: center.x < bounds.midX - 1 ? -0.9 : 0.9, y: -0.7)
    }
}
