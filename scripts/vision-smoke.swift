import Foundation
import CoreGraphics
import CoreVideo
import ImageIO

@main
struct VisionSmoke {
    static func main() throws {
        guard (2...3).contains(CommandLine.arguments.count),
              let image = load(CommandLine.arguments[1]) else {
            throw SmokeError.failure("Usage: vision-smoke <public-face-fixture.png> [public-wave-fixture.jpg]")
        }
        if CommandLine.arguments.count == 3 {
            guard let wave = load(CommandLine.arguments[2]) else { throw SmokeError.failure("Unreadable wave fixture") }
            try checkHands(in: wave)
        }
        let detector = CameraFaceDetector()
        func point(at origin: CGPoint) throws -> CGPoint {
            let faces = try detector.faces(in: frame(image: image, origins: [origin]))
            guard faces.count == 1, let face = faces.first else {
                throw SmokeError.failure("Expected one face at \(origin), found \(faces.count)")
            }
            return CameraGazeMapping.normalizedPoint(in: face)
        }
        let blank = try frame(image: image, origins: [])
        guard try detector.faces(in: blank).isEmpty else {
            throw SmokeError.failure("Empty frame incorrectly detected a face")
        }
        let cameraLeft = try point(at: CGPoint(x: 0, y: 100))
        let cameraRight = try point(at: CGPoint(x: 384, y: 100))
        let cameraTop = try point(at: CGPoint(x: 192, y: 220))
        let cameraBottom = try point(at: CGPoint(x: 192, y: 0))
        let pair = try frame(image: image, origins: [CGPoint(x: 0, y: 100), CGPoint(x: 384, y: 100)])
        let pairPoints = try detector.faces(in: pair).map(CameraGazeMapping.normalizedPoint(in:))
        guard pairPoints.count == 2, pairPoints.contains(where: { $0.x > 0 }),
              pairPoints.contains(where: { $0.x < 0 }) else {
            throw SmokeError.failure("Expected one face on each side, found \(pairPoints)")
        }
        guard cameraLeft.x > 0, cameraRight.x < 0,
              cameraTop.y < cameraBottom.y else {
            throw SmokeError.failure("Detected positions did not map to mirrored screen coordinates")
        }
        print("PASS: actual Vision detection, empty and two-face frames, mirrored X, screen-space Y")
        print("cameraLeft=\(cameraLeft), cameraRight=\(cameraRight)")
        print("cameraTop=\(cameraTop), cameraBottom=\(cameraBottom)")
    }

    private static func load(_ path: String) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func checkHands(in image: CGImage) throws {
        let detector = CameraFaceDetector()
        func handPoints(flipped: Bool) throws -> [CGPoint] {
            let found = try detector.detect(in: frame(image: image, filling: true, flipped: flipped), findsHands: true)
            return (found.hands ?? []).map { CameraGazeMapping.normalizedPoint(in: CGRect(origin: $0.palm, size: .zero)) }
        }
        let blank = try detector.detect(in: frame(image: image, origins: []), findsHands: true)
        guard blank.hands == [] else { throw SmokeError.failure("Empty frame incorrectly detected a hand") }
        let asShot = try handPoints(flipped: false)
        let flipped = try handPoints(flipped: true)
        guard let shot = asShot.first, let other = flipped.first else {
            throw SmokeError.failure("Expected a hand in the wave photo, found \(asShot.count) and \(flipped.count) flipped")
        }
        guard (shot.x > 0) != (other.x > 0) else {
            throw SmokeError.failure("Flipping the photo did not move the hand to the other side: \(shot), \(other)")
        }
        print("PASS: hand found and mirrored; as shot \(shot), flipped \(other)")
    }

    private static func frame(image: CGImage, filling: Bool, flipped: Bool) throws -> CVPixelBuffer {
        try frame(image: image, origins: []) { context in
            if flipped {
                context.translateBy(x: 640, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            let height = 640 * CGFloat(image.height) / CGFloat(image.width)
            context.draw(image, in: CGRect(x: 0, y: (480 - height) / 2, width: 640, height: height))
        }
    }

    private static func frame(image: CGImage, origins: [CGPoint],
                              draw: ((CGContext) -> Void)? = nil) throws -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        let attributes = [kCVPixelBufferCGImageCompatibilityKey: true,
                          kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary
        guard CVPixelBufferCreate(kCFAllocatorDefault, 640, 480, kCVPixelFormatType_32BGRA,
                                  attributes, &buffer) == kCVReturnSuccess, let buffer else {
            throw SmokeError.failure("Pixel buffer allocation failed")
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: 640, height: 480,
                                      bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            throw SmokeError.failure("Bitmap context allocation failed")
        }
        context.setFillColor(CGColor(gray: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
        for origin in origins {
            context.draw(image, in: CGRect(origin: origin, size: CGSize(width: 256, height: 256)))
        }
        draw?(context)
        return buffer
    }

    private enum SmokeError: Error { case failure(String) }
}
