import XCTest
@testable import TouchDeckCore

final class DeckLayoutTests: XCTestCase {
    let layout = DeckLayout()
    let numpad = NumpadPanel()

    func label(_ x: Double, _ y: Double) -> String? {
        layout.cellIndex(at: Point(x: x, y: y), in: numpad).map { numpad.cells[$0].label }
    }

    func testRegions() {
        XCTAssertEqual(layout.region(at: Point(x: 0.0, y: 0.5)), .slider(0))
        XCTAssertEqual(layout.region(at: Point(x: 0.13, y: 0.5)), .slider(0))
        XCTAssertEqual(layout.region(at: Point(x: 0.15, y: 0.5)), .slider(1))
        XCTAssertEqual(layout.region(at: Point(x: 0.41, y: 0.2)), .slider(2))
        XCTAssertEqual(layout.region(at: Point(x: 0.41, y: 0.0)), .sliderButton(2))
        XCTAssertEqual(layout.region(at: Point(x: 0.05, y: 0.15)), .sliderButton(0))
        XCTAssertEqual(layout.region(at: Point(x: 0.05, y: 0.16)), .slider(0))
        XCTAssertNil(layout.region(at: Point(x: 0.44, y: 0.5)), "gap between sliders and panel")
        XCTAssertEqual(layout.region(at: Point(x: 0.46, y: 0.5)), .panel)
        XCTAssertEqual(layout.region(at: Point(x: 1.0, y: 1.0)), .panel, "far corner is inside")
    }

    func testSliderValueClampsInMargins() {
        XCTAssertEqual(layout.sliderValue(y: 0), 0)
        XCTAssertEqual(layout.sliderValue(y: 0.10), 0, "icon zone clamps to 0")
        XCTAssertEqual(layout.sliderValue(y: 0.16), 0, accuracy: 1e-9)
        XCTAssertEqual(layout.sliderValue(y: 0.54), 0.5, accuracy: 1e-9)
        XCTAssertEqual(layout.sliderValue(y: 0.92), 1, accuracy: 1e-9)
        XCTAssertEqual(layout.sliderValue(y: 1), 1)
        XCTAssertEqual(layout.sliderValue(y: -0.2), 0)
        XCTAssertEqual(layout.sliderValue(y: 1.3), 1)
    }

    func testSliderYRoundTrips() {
        for v in stride(from: 0.0, through: 1.0, by: 0.1) {
            XCTAssertEqual(layout.sliderValue(y: layout.sliderY(value: v)), v, accuracy: 1e-9)
        }
    }

    func testSliderRectsTileTheArea() {
        let r0 = layout.sliderRect(0), r2 = layout.sliderRect(2)
        XCTAssertEqual(r0.x, 0)
        XCTAssertEqual(r2.maxX, layout.sliderArea.maxX, accuracy: 1e-9)
        XCTAssertEqual(r0.width, layout.sliderArea.width / 3, accuracy: 1e-9)
    }

    func testNumpadHitTesting() {
        // Panel spans x 0.46...1.0 in 4 columns of 0.135; rows of 0.25 from the top.
        XCTAssertEqual(label(0.50, 0.95), "7")
        XCTAssertEqual(label(0.66, 0.80), "8")
        XCTAssertEqual(label(0.80, 0.80), "9")
        XCTAssertEqual(label(0.50, 0.60), "4")
        XCTAssertEqual(label(0.66, 0.30), "2")
        XCTAssertEqual(label(0.50, 0.10), "0")
        XCTAssertEqual(label(0.66, 0.10), "0", "0 spans two columns")
        XCTAssertEqual(label(0.80, 0.00), ".")
        XCTAssertEqual(label(0.95, 0.95), "⌫")
        XCTAssertEqual(label(0.95, 0.55), "⌫", "⌫ spans two rows")
        XCTAssertEqual(label(1.00, 0.40), "⏎")
        XCTAssertEqual(label(0.95, 0.00), "⏎")
        XCTAssertNil(label(0.30, 0.50))
    }

    func testNumpadCoversEveryGridSlotExactlyOnce() {
        for c in 0..<numpad.columns {
            for r in 0..<numpad.rows {
                XCTAssertEqual(numpad.cells.filter { $0.covers(column: c, row: r) }.count, 1, "slot \(c),\(r)")
            }
        }
    }

    func testCellRectsMatchHitTesting() {
        for (i, cell) in numpad.cells.enumerated() {
            let r = layout.cellRect(cell, in: numpad)
            let center = Point(x: r.x + r.width / 2, y: r.y + r.height / 2)
            XCTAssertEqual(layout.cellIndex(at: center, in: numpad), i, cell.label)
        }
    }

    func testDigitsUseKeypadCodes() {
        let seven = numpad.cells.first { $0.label == "7" }!
        XCTAssertEqual(seven.key, KeyStroke(keyCode: 0x59, numericPad: true))
        let ret = numpad.cells.first { $0.label == "⏎" }!
        XCTAssertEqual(ret.key, KeyStroke(keyCode: 0x24, numericPad: false))
    }
}
