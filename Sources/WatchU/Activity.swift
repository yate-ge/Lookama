import Foundation

enum Stir: Equatable, Codable {
    case person
    case hand
    case pointer
    case click
    case finger
    case desk(DeskStir)
    case systemInput
}

enum DeskStir: String, Codable {
    case bump, active, busy, pickedUp, putDown
}

struct ActivitySense: Equatable {
    static let handRecency: TimeInterval = 10

    private(set) var lastActivity: TimeInterval?
    private(set) var lastStir: Stir?
    private(set) var seesSomeone = false

    static func stirs(in observation: CameraObservation, at now: TimeInterval) -> [Stir] {
        var stirs: [Stir] = []
        if observation.faces.contains(where: \.isVisible) { stirs.append(.person) }
        if observation.hands.contains(where: { hand in
            hand.isVisible && hand.lastMotion.map { now - $0 <= handRecency } == true
        }) { stirs.append(.hand) }
        return stirs
    }

    @discardableResult
    mutating func observe(_ observation: CameraObservation, at now: TimeInterval) -> [Stir] {
        let stirs = Self.stirs(in: observation, at: now)
        seesSomeone = !stirs.isEmpty
        for stir in stirs { note(stir, at: now) }
        return stirs
    }

    mutating func note(_ stir: Stir, at now: TimeInterval) {
        if lastActivity.map({ now >= $0 }) ?? true {
            lastActivity = now
            lastStir = stir
        }
    }
}

extension CameraObservation {
    func seesSomeone(at now: TimeInterval) -> Bool {
        !ActivitySense.stirs(in: self, at: now).isEmpty
    }
}
