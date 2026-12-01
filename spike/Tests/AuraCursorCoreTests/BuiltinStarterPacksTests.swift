import XCTest
@testable import AuraCursorCore

final class BuiltinStarterPacksTests: XCTestCase {
    func testAllBuiltinStarterPacksParseWithValidHotspotsAndMultiScaleRender() throws {
        XCTAssertEqual(BuiltinStarterPacks.all.count, 2)

        for pack in BuiltinStarterPacks.all {
            XCTAssertGreaterThanOrEqual(pack.cursors.count, 5)
            let roles = Set(pack.cursors.map(\.role))
            XCTAssertTrue(roles.contains(.arrow))
            XCTAssertTrue(roles.contains(.ibeam))
            XCTAssertTrue(roles.contains(.hand))
            XCTAssertTrue(roles.contains(.cross))
            XCTAssertTrue(roles.contains(.sizeAll))

            for cursor in pack.cursors {
                let svg = try SvgParser.parse(cursor.svgData)
                XCTAssertNotNil(svg.declaredHotspotInViewBox, "Starter cursor \(cursor.fileName) should declare hotspot")
                let hotspot = svg.defaultHotspot(for: 32)
                XCTAssertGreaterThanOrEqual(hotspot.x, 0)
                XCTAssertLessThan(hotspot.x, 32)
                XCTAssertGreaterThanOrEqual(hotspot.y, 0)
                XCTAssertLessThan(hotspot.y, 32)
                let rendered = try svg.renderMultiScale(logicalSize: 32)
                XCTAssertEqual(rendered.image1x.width, 32)
                XCTAssertEqual(rendered.image2x.width, 64)
                XCTAssertEqual(rendered.image3x.width, 96)
            }
        }
    }
}
