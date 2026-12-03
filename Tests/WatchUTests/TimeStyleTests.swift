import CoreGraphics
import XCTest
@testable import WatchU

final class TimeStyleTests: XCTestCase {
    private let screen = CGSize(width: 1600, height: 900)

    private func request(_ style: TimeStyle, avatar: CGRect = CGRect(x: 200, y: 200, width: 500, height: 500),
                         wantsDate: Bool = true, cap: CGFloat = TimeSize.large.cap) -> TimeLayout.Request {
        TimeLayout.Request(screen: screen, margin: 45, avatar: avatar, cap: cap, wantsDate: wantsDate, style: style)
    }

    func testEveryStyleFindsItsRoomAndKeepsOutOfTheCharacter() throws {
        for style in TimeStyle.allCases {
            let request = request(style)
            let placed = try XCTUnwrap(TimeLayout.place(request), "\(style)")
            XCTAssertEqual(placed.style, style)
            XCTAssertFalse(placed.frame.intersects(request.avatar), "\(style)")
            XCTAssertTrue(placed.region.contains(placed.frame), "\(style)")
            let block = style.block
            XCTAssertEqual(placed.frame.width, placed.fontSize * block.width, accuracy: 0.01, "\(style)")
            XCTAssertEqual(placed.frame.height, placed.fontSize * (placed.showsDate ? block.datedHeight : block.height), accuracy: 0.01, "\(style)")
        }
    }

    func testANarrowStyleIsSetLargerInANarrowRoom() throws {
        let avatar = CGRect(x: 0, y: 0, width: 1240, height: 900)
        let rounded = try XCTUnwrap(TimeLayout.place(request(.rounded, avatar: avatar, wantsDate: false)))
        let stacked = try XCTUnwrap(TimeLayout.place(request(.stacked, avatar: avatar, wantsDate: false)))
        let condensed = try XCTUnwrap(TimeLayout.place(request(.condensed, avatar: avatar, wantsDate: false)))
        XCTAssertGreaterThan(stacked.fontSize, rounded.fontSize * 1.5)
        XCTAssertGreaterThan(condensed.fontSize, rounded.fontSize * 1.2)
    }

    func testAnOlderSchemeIsWrittenTheUsualWay() throws {
        let old = try JSONDecoder().decode(AvatarTimeDisplay.self, from: Data(#"{"enabled":true,"size":"large","showsDate":false}"#.utf8))
        XCTAssertEqual(old.style, .rounded)
        let unknown = try JSONDecoder().decode(AvatarTimeDisplay.self, from: Data(#"{"enabled":true,"style":"neon","drifts":false}"#.utf8))
        XCTAssertEqual(unknown.style, .rounded)
        let saved = AvatarTimeDisplay(isEnabled: true, style: .flip)
        XCTAssertEqual(try JSONDecoder().decode(AvatarTimeDisplay.self, from: JSONEncoder().encode(saved)), saved)
    }

    func testADriftingTimeWandersInsideItsRoom() throws {
        for style in TimeStyle.allCases {
            let request = request(style, cap: TimeSize.small.cap)
            let placed = try XCTUnwrap(TimeLayout.place(request))
            var seen = Set<String>()
            var previous = placed.drifted(minute: 0).frame
            for minute in 1...240 {
                let frame = placed.drifted(minute: minute).frame
                XCTAssertTrue(placed.region.insetBy(dx: -0.01, dy: -0.01).contains(frame), "\(style) at minute \(minute)")
                XCTAssertFalse(frame.intersects(request.avatar), "\(style) at minute \(minute)")
                XCTAssertEqual(frame.size, placed.frame.size)
                XCTAssertLessThan(hypot(frame.midX - previous.midX, frame.midY - previous.midY), placed.fontSize * 0.2, "\(style)")
                seen.insert("\(Int(frame.midX)),\(Int(frame.midY))")
                previous = frame
            }
            XCTAssertGreaterThan(seen.count, 60, "\(style) keeps moving")
        }
    }

    func testWithNoRoomToSpareItDoesNotDrift() throws {
        let placed = try XCTUnwrap(TimeLayout.place(request(.rounded, avatar: CGRect(x: 0, y: 0, width: 1600, height: 640), wantsDate: false)))
        let tight = TimeLayout.Placement(side: placed.side, frame: placed.frame, fontSize: placed.fontSize, showsDate: false,
                                         style: .rounded, region: placed.frame)
        XCTAssertEqual(tight.drifted(minute: 17).frame, tight.frame)
        let unknownRoom = TimeLayout.Placement(side: .right, frame: placed.frame, fontSize: placed.fontSize, showsDate: false)
        XCTAssertEqual(unknownRoom.drifted(minute: 17).frame, placed.frame)
    }

    func testEveryStyleDrawsInsideItsBlockAndLooksItsOwn() throws {
        let size = CGSize(width: 600, height: 400)
        var pictures: [Data] = []
        for style in TimeStyle.allCases {
            for dated in [false, true] {
                let block = style.block, fontSize: CGFloat = 100
                let frame = CGRect(x: 300 - block.width * 50, y: 200 - (dated ? block.datedHeight : block.height) * 50,
                                   width: block.width * fontSize, height: (dated ? block.datedHeight : block.height) * fontSize)
                let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                                      bytesPerRow: Int(size.width) * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.translateBy(x: 0, y: size.height)
                context.scaleBy(x: 1, y: -1)
                TimeRenderer.draw(TimeLayout.Placement(side: .right, frame: frame, fontSize: fontSize, showsDate: dated, style: style),
                                  text: TimeRenderer.Text(time: "10:24", date: "Wed, Nov 18"),
                                  color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), in: context)
                let bytes = Data(bytes: try XCTUnwrap(context.data), count: Int(size.width * size.height) * 4)
                var box = CGRect.null
                for y in stride(from: 0, to: Int(size.height), by: 2) {
                    for x in stride(from: 0, to: Int(size.width), by: 2) where bytes[(y * Int(size.width) + x) * 4 + 3] > 8 {
                        box = box.union(CGRect(x: x, y: y, width: 1, height: 1))
                    }
                }
                XCTAssertFalse(box.isNull, "\(style) draws nothing")
                XCTAssertTrue(frame.insetBy(dx: -4, dy: -4).contains(box), "\(style) dated \(dated): \(box) outside \(frame)")
                if !dated {
                    XCTAssertFalse(pictures.contains(bytes), "\(style) looks like another style")
                    pictures.append(bytes)
                }
            }
        }
    }

    func testSheet() throws {
        guard let output = ProcessInfo.processInfo.environment["WATCHU_TIME_SHEET"] else {
            throw XCTSkip("Set WATCHU_TIME_SHEET to a file path to draw the sheet.")
        }
        var cells: [StageSheet.Cell] = []
        let wide = CGSize(width: 400, height: 225), tall = CGSize(width: 160, height: 225)
        func scheme(_ style: TimeStyle, dated: Bool, _ edit: (inout AvatarManifest) -> Void = { _ in }) -> AvatarManifest {
            var manifest = AvatarManifest.default
            manifest.time = AvatarTimeDisplay(isEnabled: true, size: .large, showsDate: dated, style: style)
            edit(&manifest)
            return manifest
        }
        let left = AvatarPlacement(scale: 0.8, position: AvatarPosition(x: -0.6, y: 0))
        for dated in [true, false] {
            for style in TimeStyle.allCases { cells.append(.init(manifest: scheme(style, dated: dated), placement: left, size: wide)) }
        }
        for style in TimeStyle.allCases {
            cells.append(.init(manifest: scheme(style, dated: true), placement: AvatarPlacement(scale: 0.7, position: AvatarPosition(x: 0, y: -0.7)), size: tall))
        }
        for style in TimeStyle.allCases {
            cells.append(.init(manifest: scheme(style, dated: true) { $0.backgroundColor = "#F1EFE9"; $0.bodyColor = "#3B93F0"; $0.eyeColor = "#FFFFFF" },
                               placement: AvatarPlacement(scale: 1.2, position: AvatarPosition(x: 0.5, y: 0)), size: wide))
        }
        try StageSheet.draw(cells, columns: 5, to: output, marksSafeArea: true)
    }
}
