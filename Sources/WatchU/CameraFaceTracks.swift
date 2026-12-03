import CoreGraphics
import Foundation

struct CameraFace: Equatable, Codable {
    let id: Int
    let point: CGPoint
    let isVisible: Bool
    let lastMotion: TimeInterval?
    var size: CGFloat = 0
    var dimensions: CGSize = .zero

    var target: CameraGazeTarget { CameraGazeTarget(point: point, faceSize: dimensions, person: id) }
}

struct CameraHand: Equatable, Codable {
    let id: Int
    let point: CGPoint
    let isVisible: Bool
    let lastMotion: TimeInterval?
    var size: CGFloat = 0
    var dimensions: CGSize = .zero
    var motion: CGFloat = 0
    var nearFace: Int?
}

enum CameraObservation: Equatable, Codable {
    case unavailable
    case frame([CameraFace], hands: [CameraHand]? = nil)

    var faces: [CameraFace] {
        if case .frame(let faces, _) = self { return faces }
        return []
    }

    var hands: [CameraHand] {
        if case .frame(_, let hands) = self { return hands ?? [] }
        return []
    }
}

struct CameraFaceTracks {
    private static let confirmationTime: TimeInterval = 0.18
    private static let occlusionGrace: TimeInterval = 1.15

    private struct Track {
        var id: Int
        var bounds: CGRect
        var firstSeen: TimeInterval
        var lastSeen: TimeInterval
        var motionAnchor: CGRect
        var motionAnchorTime: TimeInterval
        var velocity = CGPoint.zero
        var lastMotion: TimeInterval?
        var isConfirmed = false
        var isVisible = true

        func matchingCost(to candidate: CGRect, at now: TimeInterval) -> CGFloat? {
            let elapsed = now - lastSeen
            let distance = hypot(candidate.midX - bounds.midX, candidate.midY - bounds.midY)
            let horizon = min(elapsed, 0.25)
            let predictedDistance = hypot(candidate.midX - bounds.midX - velocity.x * horizon,
                                          candidate.midY - bounds.midY - velocity.y * horizon)
            let reach = min(0.28, max(0.14, bounds.width * 0.75) + elapsed * 0.10)
            guard distance <= reach else { return nil }
            let sizeChange = min(0.08, abs(candidate.width - bounds.width) + abs(candidate.height - bounds.height))
            return predictedDistance + sizeChange * 0.2 + (isVisible ? 0 : 0.04)
        }

        mutating func update(to candidate: CGRect, at now: TimeInterval) {
            let elapsed = now - lastSeen
            if elapsed > 0 {
                velocity = CGPoint(x: (candidate.midX - bounds.midX) / elapsed,
                                   y: (candidate.midY - bounds.midY) / elapsed)
            }
            let displacement = hypot(candidate.midX - motionAnchor.midX, candidate.midY - motionAnchor.midY)
            let scaleChange = abs(candidate.width - motionAnchor.width)
            let moved = displacement >= max(0.065, motionAnchor.width * 0.28)
                || scaleChange >= max(0.025, motionAnchor.width * 0.26)
            let withinMotionWindow = now - motionAnchorTime <= 0.85
            if moved && withinMotionWindow { lastMotion = now }
            if moved || now - motionAnchorTime >= 0.6 {
                motionAnchor = candidate
                motionAnchorTime = now
            }
            bounds = candidate
            lastSeen = now
            isConfirmed = isConfirmed || now - firstSeen >= CameraFaceTracks.confirmationTime
            isVisible = true
        }
    }

    private struct Match {
        let track: Int
        let candidate: Int
        let cost: CGFloat
    }

    private var tracks: [Track] = []
    private var nextID = 0

    mutating func update(_ detections: [CGRect], at now: TimeInterval) -> [CameraFace] {
        tracks.removeAll { now - $0.lastSeen > Self.occlusionGrace }
        let candidates = detections.sorted {
            ($0.midX, $0.midY, $0.width, $0.height) < ($1.midX, $1.midY, $1.width, $1.height)
        }
        var matches: [Match] = []
        for (index, track) in tracks.enumerated() {
            for (candidate, bounds) in candidates.enumerated() {
                if let cost = track.matchingCost(to: bounds, at: now) {
                    matches.append(Match(track: index, candidate: candidate, cost: cost))
                }
            }
        }
        matches.sort { ($0.cost, $0.track, $0.candidate) < ($1.cost, $1.track, $1.candidate) }

        var usedTracks: Set<Int> = []
        var usedCandidates: Set<Int> = []
        for match in matches where !usedTracks.contains(match.track) && !usedCandidates.contains(match.candidate) {
            tracks[match.track].update(to: candidates[match.candidate], at: now)
            usedTracks.insert(match.track)
            usedCandidates.insert(match.candidate)
        }
        for index in tracks.indices where !usedTracks.contains(index) {
            tracks[index].isVisible = false
        }
        tracks.removeAll { !$0.isVisible && !$0.isConfirmed }

        for (index, bounds) in candidates.enumerated() where !usedCandidates.contains(index) {
            tracks.append(Track(id: nextID, bounds: bounds, firstSeen: now, lastSeen: now,
                                motionAnchor: bounds, motionAnchorTime: now))
            nextID += 1
        }
        return tracks.filter(\.isConfirmed).map { track in
            CameraFace(id: track.id, point: CameraGazeMapping.normalizedPoint(in: track.bounds),
                       isVisible: track.isVisible, lastMotion: track.lastMotion,
                       size: track.bounds.width * track.bounds.height,
                       dimensions: track.bounds.size)
        }
    }
}
