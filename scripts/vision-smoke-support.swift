import CoreGraphics

struct CameraGazeTarget: Equatable {
    var point: CGPoint
    var faceSize: CGSize = .zero
    var person: Int?
}
