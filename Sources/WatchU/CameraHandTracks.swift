import CoreGraphics
import Foundation

struct CameraHandDetection: Equatable {
    var bounds: CGRect
    var palm: CGPoint
}

struct CameraHandTracks {
    static let confirmationTime: TimeInterval = 0.18
    static let occlusionGrace: TimeInterval = 0.6
    static let maximumReported = 2
    static let motionShare: CGFloat = 0.5
    static let motionWindow: TimeInterval = 0.85
    static let motionSmoothing: TimeInterval = 0.5
    static let motionScale: CGFloat = 4

    private struct Track {
        var id: Int
        var bounds: CGRect
        var palm: CGPoint
        var firstSeen: TimeInterval
        var lastSeen: TimeInterval
        var velocity = CGPoint.zero
        var anchor: CGPoint
        var anchorTime: TimeInterval
        var lastMotion: TimeInterval?
        var speed: CGFloat = 0
        var isConfirmed = false
        var isVisible = true

        var width: CGFloat { max(bounds.width, 0.01) }

        func matchingCost(to candidate: CameraHandDetection, at now: TimeInterval) -> CGFloat? {
            let elapsed = now - lastSeen
            let distance = hypot(candidate.palm.x - palm.x, candidate.palm.y - palm.y)
            let reach = min(0.35, max(0.15, width * 2.5)) + elapsed * 0.2
            guard distance <= reach else { return nil }
            let horizon = min(elapsed, 0.25)
            let predicted = hypot(candidate.palm.x - palm.x - velocity.x * horizon,
                                  candidate.palm.y - palm.y - velocity.y * horizon)
            return predicted + abs(candidate.bounds.width - bounds.width) * 0.2 + (isVisible ? 0 : 0.04)
        }

        mutating func update(to candidate: CameraHandDetection, at now: TimeInterval) {
            let elapsed = now - lastSeen
            if elapsed > 0 {
                velocity = CGPoint(x: (candidate.palm.x - palm.x) / elapsed, y: (candidate.palm.y - palm.y) / elapsed)
                let widths = hypot(velocity.x, velocity.y) / width
                let blend = CGFloat(1 - exp(-elapsed / CameraHandTracks.motionSmoothing))
                speed += (widths - speed) * blend
            }
            let moved = hypot(candidate.palm.x - anchor.x, candidate.palm.y - anchor.y)
                >= CameraHandTracks.motionShare * width
            if moved && now - anchorTime <= CameraHandTracks.motionWindow { lastMotion = now }
            if moved || now - anchorTime >= 0.6 {
                anchor = candidate.palm
                anchorTime = now
            }
            bounds = candidate.bounds
            palm = candidate.palm
            lastSeen = now
            isConfirmed = isConfirmed || now - firstSeen >= CameraHandTracks.confirmationTime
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
    private var hasSearched = false

    mutating func update(_ detections: [CameraHandDetection]?, faces: [CameraFace],
                         at now: TimeInterval) -> [CameraHand]? {
        tracks.removeAll { now - $0.lastSeen > Self.occlusionGrace }
        if let detections {
            hasSearched = true
            associate(detections, at: now)
        } else if !hasSearched {
            return nil
        }
        let reported = tracks.filter(\.isConfirmed)
            .sorted { ($0.bounds.width * $0.bounds.height, -$0.id) > ($1.bounds.width * $1.bounds.height, -$1.id) }
            .prefix(Self.maximumReported)
            .sorted { $0.id < $1.id }
        return reported.map { track in
            let point = CameraGazeMapping.normalizedPoint(in: CGRect(origin: track.palm, size: .zero))
            let size = CGSize(width: track.bounds.width, height: track.bounds.height)
            return CameraHand(id: track.id, point: point, isVisible: track.isVisible, lastMotion: track.lastMotion,
                              size: size.width * size.height, dimensions: size,
                              motion: 1 - exp(-track.speed / Self.motionScale),
                              nearFace: Self.nearestFace(to: point, in: faces))
        }
    }

    private mutating func associate(_ detections: [CameraHandDetection], at now: TimeInterval) {
        let candidates = detections.sorted { ($0.palm.x, $0.palm.y) < ($1.palm.x, $1.palm.y) }
        var matches: [Match] = []
        for (index, track) in tracks.enumerated() {
            for (candidate, detection) in candidates.enumerated() {
                if let cost = track.matchingCost(to: detection, at: now) {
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
        for (index, detection) in candidates.enumerated() where !usedCandidates.contains(index) {
            tracks.append(Track(id: nextID, bounds: detection.bounds, palm: detection.palm, firstSeen: now,
                                lastSeen: now, anchor: detection.palm, anchorTime: now))
            nextID += 1
        }
    }

    static func nearestFace(to point: CGPoint, in faces: [CameraFace]) -> Int? {
        faces.compactMap { face -> (id: Int, distance: CGFloat)? in
            let dx = abs(point.x - face.point.x), dy = abs(point.y - face.point.y)
            guard dx <= face.dimensions.width * 3, dy <= face.dimensions.height * 3 else { return nil }
            return (face.id, hypot(dx / max(face.dimensions.width, 0.01), dy / max(face.dimensions.height, 0.01)))
        }
        .min { ($0.distance, $0.id) < ($1.distance, $1.id) }?.id
    }
}
