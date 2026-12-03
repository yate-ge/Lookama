import Foundation
import XCTest

final class SaverSourcesTests: XCTestCase {
    func testTheScreenSaverModuleCompilesFromItsList() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let list = try String(contentsOf: root.appendingPathComponent("scripts/saver-sources.txt"), encoding: .utf8)
        let sources = list.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        XCTAssertTrue(sources.contains("Sources/WatchUSaver/WatchUSaverView.swift"))
        for source in sources {
            XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(source).path), "\(source) is listed but missing")
        }
        guard FileManager.default.isExecutableFile(atPath: "/usr/bin/xcrun") else { throw XCTSkip("No xcrun here.") }
        func run(_ arguments: [String]) throws -> (status: Int32, output: String) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            process.arguments = arguments
            process.currentDirectoryURL = root
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }
        let sdk = try run(["--sdk", "macosx", "--show-sdk-path"]).output.trimmingCharacters(in: .whitespacesAndNewlines)
        let checked = try run(["swiftc", "-typecheck", "-sdk", sdk, "-target", "arm64-apple-macosx14.0",
                               "-module-name", "WatchUSaver", "-parse-as-library"] + sources)
        let errors = checked.output.split(separator: "\n").filter { $0.contains("error:") }.prefix(5).joined(separator: "\n")
        XCTAssertEqual(checked.status, 0, "The screen saver module does not compile from scripts/saver-sources.txt:\n\(errors)")
    }
}
