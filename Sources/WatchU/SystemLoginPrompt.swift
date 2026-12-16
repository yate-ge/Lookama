import CoreGraphics
import Foundation

struct SystemLoginPrompt {
    static let timeout: TimeInterval = 30
    static let grace: TimeInterval = 1

    static let typingWindow: TimeInterval = 4

    static let pressSlack: TimeInterval = 0.05
    static let pressWindow: TimeInterval = 0.3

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

    static func raisedByPress(at raisedAt: TimeInterval, keyIdle: TimeInterval, buttonIdle: TimeInterval,
                              now: TimeInterval) -> Bool {
        let press = min(keyIdle, buttonIdle)
        guard press.isFinite, press >= 0 else { return false }
        let pressedAt = now - press
        return pressedAt >= raisedAt - pressSlack && pressedAt <= raisedAt + pressWindow
    }

    static func stillDeciding(raisedAt: TimeInterval, at now: TimeInterval) -> Bool {
        now <= raisedAt + pressWindow + pressSlack
    }

    static func gazeAway(from center: CGPoint, in bounds: CGRect) -> CGPoint {
        CGPoint(x: center.x < bounds.midX - 1 ? -0.9 : 0.9, y: -0.7)
    }
}
