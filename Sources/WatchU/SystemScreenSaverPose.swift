import CoreGraphics
import Foundation
import notify

struct SystemScreenSaverPose: Equatable {
    var gaze: CGPoint
    var expression: EyeExpression
    var loginPromptIsShowing = false
    var intensity: Double = 1
    var variant: Int = 0
    var drowsiness: Double = 0
    var symbol: ExpressionSymbol?

    var detail: ExpressionDetail {
        ExpressionDetail(intensity: intensity, variant: variant, drowsiness: drowsiness, symbol: symbol)
    }

    static let version: UInt64 = 1

    static let expressionNumbers: [EyeExpression: UInt64] = [
        .wide: 1, .squint: 2, .drowsy: 3, .relaxed: 4, .sleeping: 5, .bored: 6, .annoyed: 7, .dizzy: 9
    ]

    static func expression(numbered number: UInt64) -> EyeExpression {
        expressionNumbers.first { $0.value == number }?.key ?? .relaxed
    }

    private static let loginPromptBit: UInt64 = 1 << 39
    static let maxSequence: UInt32 = 0xFFFF

    func packed(sequence: UInt32) -> UInt64 {
        func level(_ value: Double) -> UInt64 {
            UInt64((value.isFinite ? max(0, min(1, value)) : 0) * 15 + 0.5)
        }
        func component(_ value: CGFloat) -> UInt64 {
            let clamped = value.isFinite ? max(-1, min(1, value)) : 0
            return UInt64(UInt16(bitPattern: Int16((clamped * 2047).rounded()))) & 0xFFF
        }
        let number = Self.expressionNumbers[expression] ?? Self.expressionNumbers[.relaxed]!
        return UInt64(sequence & Self.maxSequence) << 48
            | UInt64(symbol?.rawValue ?? 0) << 44
            | level(drowsiness) << 40
            | (loginPromptIsShowing ? Self.loginPromptBit : 0)
            | Self.version << 36
            | number << 31
            | level(intensity) << 27
            | UInt64(max(0, min(7, variant))) << 24
            | component(gaze.y) << 12
            | component(gaze.x)
    }

    static func unpack(_ state: UInt64) -> (pose: SystemScreenSaverPose, sequence: UInt32)? {
        let loginPrompt = state & loginPromptBit != 0
        switch (state >> 36) & 0x7 {
        case 0: return unpackVersion0(state, loginPrompt: loginPrompt)
        case version:
            let sequence = UInt32(state >> 48)
            guard sequence != 0 else { return nil }
            func level(_ shift: UInt64) -> Double { Double((state >> shift) & 0xF) / 15 }
            func component(_ shift: UInt64) -> CGFloat {
                let raw = Int16(truncatingIfNeeded: (state >> shift) & 0xFFF)
                return CGFloat((raw << 4) >> 4) / 2047
            }
            return (SystemScreenSaverPose(gaze: CGPoint(x: component(0), y: component(12)),
                                          expression: expression(numbered: (state >> 31) & 0x1F),
                                          loginPromptIsShowing: loginPrompt,
                                          intensity: level(27), variant: Int((state >> 24) & 0x7),
                                          drowsiness: level(40),
                                          symbol: ExpressionSymbol(rawValue: Int((state >> 44) & 0xF))), sequence)
        default:
            return nil
        }
    }

    private static func unpackVersion0(_ state: UInt64, loginPrompt: Bool) -> (pose: SystemScreenSaverPose, sequence: UInt32)? {
        let sequence = UInt32(state >> 40)
        let number = (state >> 32) & 0x7F
        guard sequence != 0, number < 10 else { return nil }
        func component(_ shift: UInt64) -> CGFloat {
            CGFloat(Int16(bitPattern: UInt16(truncatingIfNeeded: state >> shift))) / 32767
        }
        return (SystemScreenSaverPose(gaze: CGPoint(x: component(0), y: component(16)),
                                      expression: expression(numbered: number),
                                      loginPromptIsShowing: loginPrompt), sequence)
    }
}

final class SystemScreenSaverPoseChannel {
    private var token = NOTIFY_TOKEN_INVALID
    private var sequence: UInt32 = 0

    init(name: String = "\(SystemScreenSaverSnapshot.bundleIdentifier).pose") {
        if notify_register_check(name, &token) != NOTIFY_STATUS_OK { token = NOTIFY_TOKEN_INVALID }
    }

    deinit {
        if token != NOTIFY_TOKEN_INVALID { notify_cancel(token) }
    }

    func publish(_ pose: SystemScreenSaverPose) {
        guard token != NOTIFY_TOKEN_INVALID else { return }
        sequence = sequence >= SystemScreenSaverPose.maxSequence ? 1 : sequence + 1
        notify_set_state(token, pose.packed(sequence: sequence))
    }

    func clear() {
        guard token != NOTIFY_TOKEN_INVALID else { return }
        notify_set_state(token, 0)
    }

    func read() -> (pose: SystemScreenSaverPose, sequence: UInt32)? {
        var state: UInt64 = 0
        guard token != NOTIFY_TOKEN_INVALID, notify_get_state(token, &state) == NOTIFY_STATUS_OK else { return nil }
        return SystemScreenSaverPose.unpack(state)
    }
}
