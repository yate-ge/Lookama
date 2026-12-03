import XCTest
@testable import WatchU

final class BuiltInNameTests: XCTestCase {
    func testBuiltInSchemesHaveLocalizedNames() {
        func avatar(_ id: String, _ name: String) -> Avatar {
            Avatar(id: id, name: name, manifest: .default, directory: Avatar.bundledDirectory)
        }
        XCTAssertEqual(avatar("mint-cloud", "Mint Cloud").nameKey, "avatar.built_in.mint_cloud")
        for scheme in AvatarManifest.builtIn + AvatarManifest.formerBuiltIn {
            let key = avatar(scheme.id, scheme.name).nameKey
            for language in AppLanguage.allCases { XCTAssertNotEqual(language.text(key ?? ""), key, scheme.id) }
        }
        XCTAssertEqual(AvatarManifest.builtIn.map { avatar($0.id, $0.name).displayName(in: .simplifiedChinese) },
                       ["布丁", "蓝莓", "甜甜圈", "汽水", "芒果", "麻薯"])
        XCTAssertNil(avatar("mint-cloud", "Mine").nameKey, "renamed")
        XCTAssertNil(avatar("custom.ABC-123", "Mint Cloud").nameKey)
    }
}
