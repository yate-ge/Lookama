import Foundation

struct CameraPower: Equatable {
    enum Change: String, Codable {
        case off
        case on
        case firstFrame
    }

    private(set) var activity = ActivitySense()
    private(set) var isOff = false
    private var since: TimeInterval
    private var offAt: TimeInterval?
    private var awaitingFirstFrame = false
    private var delivering = false

    init(at now: TimeInterval) {
        since = now
    }

    @discardableResult
    mutating func observe(_ observation: CameraObservation, at now: TimeInterval) -> Change? {
        activity.observe(observation, at: now)
        guard case .frame = observation else {
            delivering = false
            return nil
        }
        if !delivering {
            delivering = true
            since = max(since, now)
        }
        guard awaitingFirstFrame, !isOff else { return nil }
        awaitingFirstFrame = false
        return .firstFrame
    }

    mutating func note(_ stir: Stir, at now: TimeInterval) {
        activity.note(stir, at: now)
    }

    mutating func update(delay: TimeInterval?, at now: TimeInterval) -> Change? {
        if isOff {
            guard let offAt else { return nil }
            let stirred = activity.lastActivity.map { $0 > offAt } ?? false
            guard delay == nil || stirred else { return nil }
            isOff = false
            self.offAt = nil
            since = now
            delivering = false
            awaitingFirstFrame = true
            return .on
        }
        guard let delay, delivering else { return nil }
        let quietSince = max(since, activity.lastActivity ?? since)
        guard now - quietSince >= delay else { return nil }
        isOff = true
        offAt = now
        delivering = false
        awaitingFirstFrame = false
        return .off
    }

    mutating func reset(at now: TimeInterval) {
        isOff = false
        offAt = nil
        since = now
        delivering = false
        awaitingFirstFrame = false
    }
}
