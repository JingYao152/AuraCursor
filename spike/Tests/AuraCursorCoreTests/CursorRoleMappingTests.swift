import XCTest
@testable import AuraCursorCore

final class CursorRoleMappingTests: XCTestCase {
    func testSystemApplicableRolesCountAndUniqueness() {
        let applicable = CursorRole.systemApplicableRoles
        XCTAssertEqual(applicable.count, 13)
        XCTAssertEqual(Set(applicable).count, 13)

        let primaryKeys = applicable.compactMap { $0.cgsKeySpec?.primary }
        XCTAssertEqual(primaryKeys.count, 13)
        XCTAssertEqual(Set(primaryKeys).count, 13, "每个可应用角色必须对应唯一的 CGS 主键名")
    }

    func testCoreRolesAreSubsetOfSystemApplicableRoles() {
        for role in CursorRole.coreApplicableRoles {
            XCTAssertTrue(role.isCoreApplicable)
            XCTAssertTrue(role.isSystemApplicable)
            XCTAssertTrue(CursorRole.systemApplicableRoles.contains(role))
            XCTAssertNotNil(role.cgsKeySpec)
        }
        XCTAssertEqual(CursorRole.arrow.cgsKeySpec?.sVariant, "com.apple.coregraphics.ArrowS")
        XCTAssertEqual(CursorRole.ibeam.cgsKeySpec?.sVariant, "com.apple.coregraphics.IBeamS")
    }

    func testNonNativeWindowsRolesReturnNilCGSKeySpec() {
        let nonNative: [CursorRole] = [.handwriting, .upArrow, .pin, .person]
        for role in nonNative {
            XCTAssertNil(role.cgsKeySpec, "\(role.rawValue) 不应映射到无关的 macOS 系统键")
            XCTAssertFalse(role.isSystemApplicable)
            XCTAssertFalse(role.isApplicableInMVP)
        }
    }

    func testAllSystemApplicableRolesHaveDistinctTitles() {
        for role in CursorRole.systemApplicableRoles {
            XCTAssertFalse(role.applyActionTitle.isEmpty)
            XCTAssertFalse(role.restoreActionTitle.isEmpty)
            XCTAssertNotEqual(role.applyActionTitle, "macOS 无对应系统光标")
        }
    }
}
