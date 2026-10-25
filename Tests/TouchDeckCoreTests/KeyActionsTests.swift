import XCTest
@testable import TouchDeckCore

final class KeyActionsTests: XCTestCase {
    func testShortcuts() {
        XCTAssertEqual(KeyNames.parse("cmd+k"), KeyStroke(keyCode: 0x28, modifiers: .command))
        XCTAssertEqual(KeyNames.parse("Cmd + Shift + O"), KeyStroke(keyCode: 0x1F, modifiers: [.command, .shift]))
        XCTAssertEqual(KeyNames.parse("esc"), KeyStroke(keyCode: 0x35))
        XCTAssertEqual(KeyNames.parse("shift+tab"), KeyStroke(keyCode: 0x30, modifiers: .shift))
        XCTAssertEqual(KeyNames.parse("⌘/"), nil, "parts are joined with +")
        XCTAssertEqual(KeyNames.parse("⌘+/"), KeyStroke(keyCode: 0x2C, modifiers: .command))
    }

    func testBadShortcuts() {
        XCTAssertNil(KeyNames.parse("cmd"), "a modifier alone isn't a key")
        XCTAssertNil(KeyNames.parse("cmd+k+j"), "only one key")
        XCTAssertNil(KeyNames.parse("hyper+k"))
        XCTAssertNil(ConfigPanel.parseAction("keys nope"))
    }

    func testTypeSendKeysActions() {
        XCTAssertEqual(ConfigPanel.parseAction("send /compact"), .send("/compact"))
        XCTAssertEqual(ConfigPanel.parseAction("type Run the tests; then fix"), .type("Run the tests; then fix"))
        XCTAssertEqual(ConfigPanel.parseAction("keys cmd+k"), .key(KeyStroke(keyCode: 0x28, modifiers: .command)))
        XCTAssertEqual(ConfigPanel.parseAction("keys esc ; send /model"),
                       .sequence([.key(KeyStroke(keyCode: 0x35)), .send("/model")]))
    }

    func testTypedTextClosesTheDeck() {
        XCTAssertTrue(CellAction.send("/compact").closesDeck)
        XCTAssertTrue(CellAction.type("hi").closesDeck)
        XCTAssertFalse(CellAction.key(KeyStroke(keyCode: 0x35)).closesDeck, "plain keys keep it open")
        XCTAssertTrue(CellAction.key(KeyStroke(keyCode: 0x2E, modifiers: [.command, .shift])).closesDeck)
    }

    func testDefaultT3Buttons() {
        let (panel, errors) = ConfigPanel.parse(name: DevPad.name, text: DevPad.defaultText)
        XCTAssertEqual(errors, [])
        let compact = panel.cells.first { $0.label == "Compact" }
        XCTAssertEqual(compact?.action, .sequence([.send("/compact"), .key(KeyStroke(keyCode: 0x24))]))
        XCTAssertEqual(panel.cells.first { $0.label == "Model" }?.action,
                       .key(KeyStroke(keyCode: 0x2E, modifiers: [.command, .shift])))
    }
}
