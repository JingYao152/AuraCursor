import XCTest
@testable import AuraCursorCore

final class AccessibilityAndAppearanceTests: XCTestCase {
    func testDefaultPointerColorsReportNoConflict() {
        XCTAssertNil(AccessibilityPointerDetector.detect(fillColorDict: nil, outlineColorDict: nil))

        let defaultFill: [String: Any] = ["red": 0.0, "green": 0.0, "blue": 0.0, "alpha": 1.0]
        let defaultOutline: [String: Any] = ["red": 1.0, "green": 1.0, "blue": 1.0, "alpha": 1.0]
        XCTAssertNil(AccessibilityPointerDetector.detect(fillColorDict: defaultFill, outlineColorDict: defaultOutline))
    }

    func testCustomFillOutlineOrTranslucentAlphaReportsConflict() {
        let redFill: [String: Any] = ["red": 0.95, "green": 0.1, "blue": 0.1, "alpha": 1.0]
        let conflict1 = AccessibilityPointerDetector.detect(fillColorDict: redFill, outlineColorDict: nil)
        XCTAssertEqual(conflict1, AccessibilityPointerConflict(hasCustomFill: true, hasCustomOutline: false))

        let translucentOutline: [String: Any] = ["red": 1.0, "green": 1.0, "blue": 1.0, "alpha": 0.5]
        let conflict2 = AccessibilityPointerDetector.detect(fillColorDict: nil, outlineColorDict: translucentOutline)
        XCTAssertEqual(conflict2, AccessibilityPointerConflict(hasCustomFill: false, hasCustomOutline: true))

        // 非有限数值应安全忽略，不误报也不崩溃
        let nanDict: [String: Any] = ["red": Double.nan, "green": 0.0, "blue": 0.0, "alpha": 1.0]
        XCTAssertNil(AccessibilityPointerDetector.detect(fillColorDict: nanDict, outlineColorDict: nil))
    }

    func testCursorScaleClamping() {
        XCTAssertEqual(CursorScaleBounds.clamp(0.2), 1.0)
        XCTAssertEqual(CursorScaleBounds.clamp(1.75), 1.75)
        XCTAssertEqual(CursorScaleBounds.clamp(5.0), 3.0)
        XCTAssertEqual(CursorScaleBounds.clamp(Float.nan), 1.0)
    }

    func testAppearancePreferencesBackwardCompatibleDecodeAndRoundTrip() throws {
        let oldJSON = """
        {
          "autoApplyOnDrop": false,
          "isLeftHandedMode": true,
          "libraryFilter": "all",
          "libraryViewMode": "groupedByPack"
        }
        """
        let decoded = try JSONDecoder().decode(AuraPreferences.self, from: Data(oldJSON.utf8))
        XCTAssertTrue(decoded.isLeftHandedMode)
        XCTAssertFalse(decoded.appearanceAutoSwitchEnabled)
        XCTAssertNil(decoded.lightSchemeID)
        XCTAssertNil(decoded.darkSchemeID)

        let lightID = UUID()
        let darkID = UUID()
        let updated = AuraPreferences(
            autoApplyOnDrop: false,
            libraryViewMode: .groupedByPack,
            libraryFilter: .all,
            isLeftHandedMode: true,
            appearanceAutoSwitchEnabled: true,
            lightSchemeID: lightID,
            darkSchemeID: darkID
        )
        let encoded = try JSONEncoder().encode(updated)
        let roundTrip = try JSONDecoder().decode(AuraPreferences.self, from: encoded)
        XCTAssertEqual(roundTrip, updated)
    }
}
