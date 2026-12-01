import AppKit
import TouchDeckCore

/// What the deck view draws. Plain data so the snapshot mode can fake it.
struct DeckState {
    struct Slider {
        var name: String
        var icon: String
        var value: Double?
        /// Shown under the icon (e.g. the active device).
        var detail: String? = nil
        /// The icon zone is a button (tap to mute or unmute).
        var isButton = false
        /// In use right now (Murmur is recording from this mic): tint the icon.
        var live = false
    }
    var sliders: [Slider] = []
    var highlightedCells: Set<Int> = []
    var flashedCells: Set<Int> = []
    /// Slider icon zones under a finger, and ones just tapped.
    var pressedButtons: Set<Int> = []
    var flashedButtons: Set<Int> = []
    var touches: [Point] = []
    /// Small text at the top edge, e.g. how to close a toggled-open deck.
    var hint: String? = nil
    /// Panel names for the tab strip (shown with more than one), the selected one, and
    /// tabs under a finger.
    var tabs: [String] = []
    var selectedTab = 0
    var pressedTabs: Set<Int> = []
    /// Controls screen: a second line on its buttons (the device in use).
    var cellDetails: [Int: String] = [:]
}

/// Borderless, non-activating, click-through panel. It must never take focus, so typed
/// digits land in whatever app is frontmost.
final class OverlayPanel: NSPanel {
    let deckView: DeckView

    init(layout: DeckLayout, panel: Panel) {
        deckView = DeckView(layout: layout, panel: panel)
        
        super.init(contentRect: NSRect(x: 0, y: 0, width: 640, height: 400),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.overlayWindow)))
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none

        let glass = NSVisualEffectView(frame: NSRect(origin: .zero, size: frame.size))
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 28
        glass.layer?.cornerCurve = .continuous
        glass.layer?.masksToBounds = true
        glass.autoresizingMask = [.width, .height]
        deckView.frame = glass.bounds
        deckView.autoresizingMask = [.width, .height]
        glass.addSubview(deckView)
        contentView = glass
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Bumped on every present, so a fade-out that finishes after a quick re-show
    /// doesn't order the panel out.
    private var generation = 0

    func present() {
        generation += 1
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let f = screen?.visibleFrame {
            setFrameOrigin(NSPoint(x: f.midX - frame.width / 2, y: f.midY - frame.height / 2))
        }
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        let gen = generation
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.generation == gen else { return }
            self.orderOut(nil)
        })
    }
}

/// Draws the deck in trackpad coordinates: the view is the trackpad, so a finger at
/// (x, y) on the pad is at the same relative spot in the view.
final class DeckView: NSView {
    private(set) var layout: DeckLayout
    private(set) var panel: Panel
    var state = DeckState() { didSet { needsDisplay = true } }
    /// Fill the background (for snapshots, where there is no glass behind the view).
    var drawsBackdrop = false

    private let inset: CGFloat = 22

    init(layout: DeckLayout, panel: Panel) {
        self.layout = layout
        self.panel = panel
        super.init(frame: .zero)
        wantsLayer = true   // for the slide between screens
    }

    /// Shows another screen. `direction`: true slides in from the right (next screen),
    /// false from the left, nil without animation.
    func setScreen(layout: DeckLayout, panel: Panel, direction: Bool?) {
        self.layout = layout
        self.panel = panel
        if let direction, let layer {
            let t = CATransition()
            t.type = .push
            t.subtype = direction ? .fromRight : .fromLeft
            t.duration = 0.18
            t.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.add(t, forKey: "screen")
        }
        needsDisplay = true
    }

    required init?(coder: NSCoder) { fatalError() }

    private var pad: NSRect { bounds.insetBy(dx: inset, dy: inset) }

    private func viewRect(_ r: Rect) -> NSRect {
        NSRect(x: pad.minX + r.x * pad.width, y: pad.minY + r.y * pad.height,
               width: r.width * pad.width, height: r.height * pad.height)
    }

    private func viewPoint(_ p: Point) -> NSPoint {
        NSPoint(x: pad.minX + p.x * pad.width, y: pad.minY + p.y * pad.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        if drawsBackdrop {
            NSColor(white: 0.12, alpha: 1).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 28, yRadius: 28).fill()
        }
        for i in 0..<layout.sliderCount { drawSlider(i) }
        if state.tabs.count > 1 { for i in state.tabs.indices { drawTab(i) } }
        for (i, cell) in panel.cells.enumerated() { drawCell(cell, index: i) }
        if let hint = state.hint {
            drawText(hint, centeredAt: NSPoint(x: bounds.midX, y: bounds.maxY - inset / 2 - 1),
                     font: .systemFont(ofSize: 10, weight: .medium), alpha: 0.6, maxWidth: bounds.width - 60)
        }
        for t in state.touches {
            let c = viewPoint(t)
            NSColor.white.withAlphaComponent(0.55).setFill()
            NSBezierPath(ovalIn: NSRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18)).fill()
        }
    }

    private func drawSlider(_ index: Int) {
        let slider = index < state.sliders.count ? state.sliders[index] : nil
        let column = viewRect(layout.sliderRect(index))
        // Narrow tracks and inset icon zones leave clear gaps between the columns.
        let width = min(column.width * 0.48, 54)
        // The track spans exactly the 0...1 range of the mapping, so the top of the fill
        // sits under the finger. Icon and percent go in the dead zones above and below.
        let bottom = pad.minY + layout.sliderY(value: 0) * pad.height
        let top = pad.minY + layout.sliderY(value: 1) * pad.height
        let track = NSRect(x: column.midX - width / 2, y: bottom, width: width, height: top - bottom)
        let radius: CGFloat = 16

        NSColor.white.withAlphaComponent(0.10).setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()

        if let value = slider?.value {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).addClip()
            var fill = track
            fill.size.height = track.height * CGFloat(min(1, max(0, value)))
            NSColor.white.withAlphaComponent(0.85).setFill()
            fill.fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        let text = slider?.value.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
        let areaTop = pad.minY + layout.sliderArea.maxY * pad.height
        drawText(text, centeredAt: NSPoint(x: column.midX, y: (top + areaTop) / 2 + 2),
                 font: .monospacedDigitSystemFont(ofSize: 13, weight: .semibold), alpha: 0.9)

        // Icon zone: icon plus device name. When it's a button, draw it as one.
        let zoneWidth = min(column.width - 24, 96)
        let zone = NSRect(x: column.midX - zoneWidth / 2, y: pad.minY, width: zoneWidth, height: bottom - pad.minY - 8)
        if slider?.isButton == true {
            let fill: NSColor
            if state.flashedButtons.contains(index) { fill = NSColor.controlAccentColor.withAlphaComponent(0.85) }
            else if state.pressedButtons.contains(index) { fill = NSColor.white.withAlphaComponent(0.38) }
            else { fill = NSColor.white.withAlphaComponent(0.08) }
            fill.setFill()
            NSBezierPath(roundedRect: zone, xRadius: 12, yRadius: 12).fill()
        }
        let hasDetail = slider?.detail != nil
        let iconCenter = NSPoint(x: zone.midX, y: hasDetail ? zone.midY + 8 : zone.midY)
        if let icon = slider?.icon,
           let image = NSImage(systemSymbolName: icon, accessibilityDescription: slider?.name)?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .semibold)) {
            let color: NSColor = slider?.live == true ? .systemRed
                : .white.withAlphaComponent(slider?.value == nil ? 0.35 : 0.9)
            let tinted = image.tinted(color)
            let s = tinted.size
            tinted.draw(in: NSRect(x: iconCenter.x - s.width / 2, y: iconCenter.y - s.height / 2, width: s.width, height: s.height))
        }
        if let detail = slider?.detail {
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            para.lineBreakMode = .byTruncatingTail
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.75),
                .paragraphStyle: para,
            ]
            (detail as NSString).draw(in: NSRect(x: zone.minX + 4, y: zone.midY - 20, width: zone.width - 8, height: 14),
                                      withAttributes: attrs)
        }
    }

    private func drawCell(_ cell: PanelCell, index: Int) {
        let r = viewRect(layout.cellRect(cell, in: panel)).insetBy(dx: 5, dy: 5)
        let path = NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14)
        if cell.threadTile == .empty {
            NSColor.white.withAlphaComponent(0.07).setStroke()
            path.lineWidth = 1
            path.stroke()
            return
        }
        let color: NSColor
        if state.flashedCells.contains(index) {
            color = NSColor.controlAccentColor.withAlphaComponent(0.85)
        } else if state.highlightedCells.contains(index) {
            color = NSColor.white.withAlphaComponent(0.38)
        } else {
            color = NSColor.white.withAlphaComponent(0.08)
        }
        color.setFill()
        path.fill()
        if case let .thread(threadState) = cell.threadTile {
            let lit = state.flashedCells.contains(index) || state.highlightedCells.contains(index)
            drawThreadTile(cell.label, state: threadState, in: r, path: path, lit: lit)
        } else if let image = iconImage(for: cell) {
            // The icon and its label sit in the middle of the cell as one block. Symbols
            // differ in height, so each gets the same slot and the labels in a row line up.
            let s = image.size
            let slot: CGFloat = cell.icon?.hasPrefix(ConfigPanel.appIcon) == true ? 40 : 34
            let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            let labelHeight = ceil(font.ascender - font.descender)
            let gap: CGFloat = 5
            let bottom = r.midY - (slot + gap + labelHeight) / 2
            image.draw(in: NSRect(x: r.midX - s.width / 2, y: bottom + labelHeight + gap + (slot - s.height) / 2,
                                  width: s.width, height: s.height))
            drawText(cell.label, centeredAt: NSPoint(x: r.midX, y: bottom + labelHeight / 2),
                     font: font, alpha: 0.9, maxWidth: r.width - 14)
        } else if layout.sliderCount > 0, let detail = state.cellDetails[index] {   // Controls buttons only
            // The device in use; tapping switches to the next one.
            drawText(cell.label, centeredAt: NSPoint(x: r.midX, y: r.midY + 8),
                     font: .systemFont(ofSize: 14, weight: .semibold), alpha: 0.95, maxWidth: r.width - 14)
            drawText(detail, centeredAt: NSPoint(x: r.midX, y: r.midY - 10),
                     font: .systemFont(ofSize: 11, weight: .medium), alpha: 0.6, maxWidth: r.width - 14)
        } else {
            // Short labels (digits) big; longer ones (app names, buttons) smaller.
            let size: CGFloat = cell.label.count <= 2 ? 26 : 13
            drawText(cell.label, centeredAt: NSPoint(x: r.midX, y: r.midY),
                     font: .systemFont(ofSize: size, weight: cell.label.count <= 2 ? .medium : .semibold), alpha: 0.95,
                     maxWidth: r.width - 14)
        }
    }

    /// The colour that marks a thread's state; idle threads have none.
    private static func mark(_ state: ThreadState) -> NSColor? {
        switch state {
        case .needsYou: return .systemOrange
        case .running: return .systemBlue
        case .failed: return .systemRed
        case .unread: return .systemGreen
        case .idle: return nil
        }
    }

    /// A T3 thread tile: a tint in the state's colour (unless the cell is lit by a finger),
    /// a dot of it in the corner, and the title centred on up to two lines.
    private func drawThreadTile(_ title: String, state: ThreadState, in r: NSRect, path: NSBezierPath, lit: Bool) {
        let mark = Self.mark(state)
        if let mark, !lit {
            mark.withAlphaComponent(0.16).setFill()
            path.fill()
        }
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byWordWrapping
        para.alignment = .center
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white.withAlphaComponent(mark == nil ? 0.6 : 0.95),
            .paragraphStyle: para,
        ]
        let text = NSAttributedString(string: title, attributes: attrs)
        let lineHeight = ceil(font.boundingRectForFont.height)
        let box = NSSize(width: r.width - 24, height: lineHeight * 2)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        let height = min(box.height, ceil(text.boundingRect(with: box, options: options).height))
        // The title sits in the middle of the tile; the dot keeps to the top left corner.
        text.draw(with: NSRect(x: r.minX + 12, y: r.midY - height / 2, width: box.width, height: height),
                  options: options)
        if let mark {
            let dot: CGFloat = 7
            mark.setFill()
            NSBezierPath(ovalIn: NSRect(x: r.minX + 9, y: r.maxY - 9 - dot, width: dot, height: dot)).fill()
        }
    }

    /// App icons are looked up once per app.
    private var appIcons: [String: NSImage] = [:]

    /// The cell's icon: an app's own icon for `@app` / `@app:NAME`, else a white SF Symbol.
    private func iconImage(for cell: PanelCell) -> NSImage? {
        guard let icon = cell.icon else { return nil }
        if icon.hasPrefix(ConfigPanel.appIcon) {
            guard let name = ConfigPanel.iconApp(icon, action: cell.action) else { return nil }
            if let cached = appIcons[name] { return cached }
            guard let url = ActionRunner.appURL(name) else { return nil }
            let image = NSWorkspace.shared.icon(forFile: url.path)
            image.size = NSSize(width: 40, height: 40)
            appIcons[name] = image
            return image
        }
        return NSImage(systemSymbolName: icon, accessibilityDescription: cell.label)?
            .withSymbolConfiguration(.init(pointSize: 26, weight: .medium))?
            .tinted(.white.withAlphaComponent(0.92))
    }

    private func drawTab(_ index: Int) {
        let r = viewRect(layout.tabRect(index)).insetBy(dx: 5, dy: 5)
        let selected = index == state.selectedTab
        let color: NSColor = state.pressedTabs.contains(index) ? .white.withAlphaComponent(0.38)
            : selected ? .white.withAlphaComponent(0.22) : .white.withAlphaComponent(0.06)
        color.setFill()
        NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
        drawText(state.tabs[index], centeredAt: NSPoint(x: r.midX, y: r.midY),
                 font: .systemFont(ofSize: 12, weight: selected ? .bold : .medium), alpha: selected ? 1 : 0.6)
    }

    /// Draws `s` centred on `p`. Text wider than `maxWidth` shrinks (to 75%), then is cut with "…".
    private func drawText(_ s: String, centeredAt p: NSPoint, font: NSFont, alpha: CGFloat,
                          maxWidth: CGFloat = .greatestFiniteMagnitude) {
        func attrs(_ f: NSFont) -> [NSAttributedString.Key: Any] {
            [.font: f, .foregroundColor: NSColor.white.withAlphaComponent(alpha)]
        }
        var f = font
        var size = (s as NSString).size(withAttributes: attrs(f))
        if size.width > maxWidth {
            let scaled = max(font.pointSize * 0.75, font.pointSize * maxWidth / size.width)
            f = NSFont.systemFont(ofSize: scaled, weight: font.fontDescriptor.weight)
            size = (s as NSString).size(withAttributes: attrs(f))
        }
        guard size.width > maxWidth else {
            (s as NSString).draw(at: NSPoint(x: p.x - size.width / 2, y: p.y - size.height / 2), withAttributes: attrs(f))
            return
        }
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        var a = attrs(f)
        a[.paragraphStyle] = style
        (s as NSString).draw(in: NSRect(x: p.x - maxWidth / 2, y: p.y - size.height / 2, width: maxWidth, height: size.height),
                             withAttributes: a)
    }
}

private extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}

private extension NSFontDescriptor {
    var weight: NSFont.Weight {
        let traits = object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any]
        return NSFont.Weight(rawValue: traits?[.weight] as? CGFloat ?? 0)
    }
}
