import XCTest
@testable import WatchU

@MainActor
final class SchemeOrderTests: XCTestCase {
    private func withLibrary(_ body: (AvatarLibrary, () -> AvatarLibrary, URL, UserDefaults) throws -> Void) rethrows {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = UserDefaults.testSuite("watchu-order")
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removeTestDomain(suite)
        }
        let open = { AvatarLibrary(store: directory, defaults: defaults) }
        try body(open(), open, directory, defaults)
    }

    private func names(_ library: AvatarLibrary) -> [String] { library.availableAvatars.map(\.name) }

    func testNewSchemesStayLastAfterReopening() {
        withLibrary { library, open, _, _ in
            let made = (1...8).map { "Scheme \($0)" }
            for name in made { library.createScheme(named: name, type: .sprite) }
            XCTAssertEqual(Array(names(library).dropFirst(6)), made)
            XCTAssertEqual(names(open()), names(library))
            XCTAssertEqual(names(open()), names(library))
        }
    }

    func testAMoveIsKept() {
        withLibrary { library, open, _, _ in
            library.createScheme(named: "A", type: .twoEyes)
            library.createScheme(named: "B", type: .bust)
            let selected = library.selectedAvatar.id
            let last = library.availableAvatars[7].id
            library.moveScheme(id: last, to: 1)
            XCTAssertEqual(library.availableAvatars.map(\.id)[1], last)
            XCTAssertEqual(library.selectedAvatar.id, selected, "Moving never selects")
            XCTAssertEqual(names(open()), names(library))
            library.moveScheme(id: "pudding", to: 99)
            XCTAssertEqual(library.availableAvatars.last?.id, "pudding")
            XCTAssertEqual(names(open()), names(library))
            library.moveScheme(id: "pudding", by: -1)
            XCTAssertEqual(library.availableAvatars[6].id, "pudding")
            library.moveScheme(id: library.availableAvatars[0].id, by: -1)
            XCTAssertEqual(names(open()), names(library))
        }
    }

    func testEditingRenamingAndDeletingLeaveTheOthersInPlace() throws {
        try withLibrary { library, open, _, _ in
            for name in ["A", "B", "C"] { library.createScheme(named: name, type: .sprite) }
            let b = try XCTUnwrap(library.availableAvatars.first { $0.name == "B" })
            library.moveScheme(id: b.id, to: 0)
            library.select(id: b.id)
            library.customize { $0.bodyColor = "#123456" }
            library.renameScheme(id: b.id, to: "Z")
            XCTAssertEqual(library.availableAvatars.first?.name, "Z")
            let a = try XCTUnwrap(library.availableAvatars.first { $0.name == "A" })
            library.deleteScheme(id: a.id)
            XCTAssertEqual(names(library).first, "Z")
            XCTAssertEqual(names(library).last, "C")
            XCTAssertEqual(names(open()), names(library))
            library.duplicateScheme(id: b.id, in: .english)
            XCTAssertEqual(library.availableAvatars.last?.id, library.selectedAvatar.id)
            XCTAssertEqual(names(open()), names(library))
        }
    }

    func testAnOlderLibraryKeepsTheOrderItShowed() throws {
        try withLibrary { library, open, _, defaults in
            for name in ["A", "B", "C", "D"] { library.createScheme(named: name, type: .sprite) }
            defaults.removeObject(forKey: "watchu.schemeOrder")
            let upgraded = open()
            let custom = upgraded.availableAvatars.dropFirst(6).map(\.id)
            XCTAssertEqual(custom, custom.sorted())
            upgraded.createScheme(named: "E", type: .sprite)
            XCTAssertEqual(upgraded.availableAvatars.last?.name, "E")
            XCTAssertEqual(names(open()), names(upgraded))
        }
    }

    func testASchemeThatFailedToLoadKeepsItsPlace() throws {
        try withLibrary { library, open, directory, _ in
            for name in ["A", "B"] { library.createScheme(named: name, type: .sprite) }
            let a = try XCTUnwrap(library.availableAvatars.first { $0.name == "A" })
            library.moveScheme(id: a.id, to: 0)
            let order = names(library)
            let aside = directory.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
            try FileManager.default.moveItem(at: a.directory, to: aside)
            let without = open()
            without.moveScheme(id: "pudding", to: 1)
            without.moveScheme(id: "pudding", to: 0)
            try FileManager.default.moveItem(at: aside, to: a.directory)
            XCTAssertEqual(names(open()), order)
        }
    }

    func testMergingKeepsTheIdsThatAreNotListed() {
        XCTAssertEqual(SchemeOrder.merged(listed: ["c", "a"], into: ["a", "x", "c"]), ["c", "x", "a"])
        XCTAssertEqual(SchemeOrder.merged(listed: ["a", "new"], into: ["x", "a"]), ["x", "a", "new"])
        XCTAssertEqual(SchemeOrder.merged(listed: ["a"], into: []), ["a"])
        XCTAssertEqual(SchemeOrder.merged(listed: ["a", "b"], into: ["a", "a", "b"]), ["a", "b"])
    }

    func testTheGridKnowsWhichCardIsUnderThePoint() {
        let grid = SchemeGrid(columns: 4, width: 832, cardHeight: 151, thumbnailHeight: 111, count: 5)
        XCTAssertEqual(grid.cardWidth, 197.5)
        XCTAssertNil(grid.index(at: CGPoint(x: 100, y: 50)), "the new preset card")
        XCTAssertEqual(grid.index(at: CGPoint(x: 300, y: 50)), 0)
        XCTAssertEqual(grid.index(at: CGPoint(x: 10, y: 180)), 3)
        XCTAssertNil(grid.index(at: CGPoint(x: 300, y: 130)), "over the name")
        XCTAssertNil(grid.index(at: CGPoint(x: 204, y: 50)), "between two cards")
        XCTAssertNil(grid.index(at: CGPoint(x: 500, y: 180)), "past the last card")
    }

    func testADraggedCardTakesTheNearestPlace() {
        let grid = SchemeGrid(columns: 4, width: 832, cardHeight: 151, thumbnailHeight: 111, count: 5)
        for index in 0..<5 {
            let frame = grid.thumbnail(at: index)
            XCTAssertEqual(grid.destination(for: CGPoint(x: frame.midX, y: frame.midY)), index)
        }
        XCTAssertEqual(grid.destination(for: CGPoint(x: -400, y: -400)), 0)
        XCTAssertEqual(grid.destination(for: CGPoint(x: 100, y: 50)), 0, "over the new preset card")
        XCTAssertEqual(grid.destination(for: CGPoint(x: 9000, y: 9000)), 4)
        XCTAssertEqual(grid.destination(for: CGPoint(x: 700, y: 220)), 4, "past the last card")
    }
}
