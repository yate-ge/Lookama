import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import WatchU

enum StageSheet {
    struct Cell {
        var manifest: AvatarManifest
        var placement = AvatarPlacement(scale: 1, position: .center)
        var size = CGSize(width: 240, height: 180)
        var expression: EyeExpression?
        var frame: NativeBloubFrame?
    }

    static func draw(_ cells: [Cell], columns: Int, to output: String, marksSafeArea: Bool = false) throws {
        let gap: CGFloat = 6
        let cellWidth = cells.map(\.size.width).max() ?? 0, cellHeight = cells.map(\.size.height).max() ?? 0
        let rows = (cells.count + columns - 1) / columns
        let size = CGSize(width: CGFloat(columns) * (cellWidth + gap) + gap, height: CGFloat(rows) * (cellHeight + gap) + gap)
        let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0.27, green: 0.27, blue: 0.27, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for (index, cell) in cells.enumerated() {
            let bounds = CGRect(x: gap + CGFloat(index % columns) * (cellWidth + gap), y: gap + CGFloat(index / columns) * (cellHeight + gap),
                                width: cell.size.width, height: cell.size.height)
            let composition = AvatarComposition.resolve(manifest: cell.manifest, placement: cell.placement, in: bounds)
            let gaze = NativeBloubFrame.restGaze(at: composition.placement.position)
            let frame: NativeBloubFrame
            if let taken = cell.frame {
                frame = taken
            } else if let expression = cell.expression {
                let engine = NativeBloubEngine()
                engine.update(manifest: cell.manifest, gaze: gaze, expression: .relaxed, atTime: 0)
                engine.update(manifest: cell.manifest, gaze: gaze, expression: expression, atTime: 1)
                frame = engine.frame(atTime: 5.0)
            } else {
                frame = NativeBloubFrame.atRest(cell.manifest, gaze: gaze)
            }
            let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: .immersive,
                                                 sizeMultiplier: composition.placement.scale, position: composition.placement.position)
            let background = CGColor.avatar(hex: cell.manifest.backgroundColor)
            context.saveGState()
            context.clip(to: bounds)
            context.setFillColor(background)
            context.fill(bounds)
            frame.draw(in: context, layout: layout, bodyColor: .avatar(hex: cell.manifest.bodyColor),
                       eyeColor: .avatar(hex: cell.manifest.eyeColor), accessories: cell.manifest.accessories ?? [],
                       glow: cell.manifest.glow, backgroundColor: background)
            if let time = composition.time {
                TimeRenderer.draw(time, text: TimeRenderer.Text(time: "10:24", date: "11月18日 周三"),
                                  color: TimeRenderer.color(for: cell.manifest), in: context)
            }
            if marksSafeArea {
                context.setStrokeColor(CGColor(srgbRed: 0.2, green: 0.83, blue: 0.6, alpha: 0.9))
                context.setLineDash(phase: 0, lengths: [4, 4])
                context.stroke(composition.safeArea, width: 1)
            }
            context.restoreGState()
        }
        let image = try XCTUnwrap(context.makeImage())
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                                        UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }
}
