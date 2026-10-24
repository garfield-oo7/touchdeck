/// Where things live on the trackpad. The overlay draws from the same numbers, so what
/// you see lines up with where your finger is.
///
/// The deck has several screens (Controls, Dev, Numpad); each has its own layout. The
/// factories `controlsScreen` and `panelScreen` build the real ones.
public struct DeckLayout: Equatable {
    public enum Region: Equatable {
        case slider(Int)
        /// The icon zone at the bottom of a slider column.
        case sliderButton(Int)
        /// A tab in the screen strip.
        case tab(Int)
        case panel
    }

    public var sliderCount: Int
    /// Split into `sliderCount` equal columns.
    public var sliderArea: Rect
    /// Holds the panel's cell grid.
    public var panelArea: Rect
    /// Zone above the slider track (shows the percent). The very top edge of the
    /// trackpad is hard to reach, so value 1 sits this far below it.
    public var sliderTopMargin: Double
    /// Zone below the track: the icon, the device name, and a tap target (`sliderButton`).
    /// Value 0 sits at its top edge.
    public var sliderBottomMargin: Double
    /// The strip of screen names, split into `tabCount` equal tabs; nil for none.
    public var tabArea: Rect?
    public var tabCount: Int
    /// Display-only area (the Controls screen's device cards); never a touch target.
    public var infoArea: Rect?

    public init(sliderCount: Int = 3,
                sliderArea: Rect = Rect(x: 0, y: 0, width: 0.42, height: 1),
                panelArea: Rect = Rect(x: 0.46, y: 0, width: 0.54, height: 1),
                sliderTopMargin: Double = 0.08,
                sliderBottomMargin: Double = 0.16,
                tabArea: Rect? = nil,
                tabCount: Int = 0,
                infoArea: Rect? = nil) {
        self.sliderCount = sliderCount
        self.sliderArea = sliderArea
        self.panelArea = panelArea
        self.sliderTopMargin = sliderTopMargin
        self.sliderBottomMargin = sliderBottomMargin
        self.tabArea = tabArea
        self.tabCount = tabCount
        self.infoArea = infoArea
    }

    /// Height of the screen strip across the top of every screen.
    public static let stripHeight = 0.12
    private static func strip(_ count: Int) -> Rect {
        Rect(x: 0, y: 1 - stripHeight, width: 1, height: stripHeight)
    }

    /// Controls screen: three sliders on the left, device cards top right, and a small
    /// button grid (the Controls panel) bottom right.
    public static func controlsScreen(tabCount: Int) -> DeckLayout {
        let below = 1 - stripHeight
        return DeckLayout(sliderCount: 3,
                          sliderArea: Rect(x: 0, y: 0, width: 0.56, height: below),
                          panelArea: Rect(x: 0.6, y: 0, width: 0.4, height: 0.34),
                          sliderTopMargin: 0.07,
                          sliderBottomMargin: 0.16,
                          tabArea: strip(tabCount), tabCount: tabCount,
                          infoArea: Rect(x: 0.6, y: 0.36, width: 0.4, height: below - 0.36))
    }

    /// A panel screen (Dev, Numpad): the grid fills everything below the strip.
    public static func panelScreen(tabCount: Int) -> DeckLayout {
        DeckLayout(sliderCount: 0,
                   sliderArea: Rect(x: 0, y: 0, width: 0, height: 0),
                   panelArea: Rect(x: 0, y: 0, width: 1, height: 1 - stripHeight),
                   tabArea: strip(tabCount), tabCount: tabCount)
    }

    public func tabRect(_ index: Int) -> Rect {
        guard let strip = tabArea else { return Rect(x: 0, y: 0, width: 0, height: 0) }
        let w = strip.width / Double(max(1, tabCount))
        return Rect(x: strip.x + Double(index) * w, y: strip.y, width: w, height: strip.height)
    }

    public func sliderRect(_ index: Int) -> Rect {
        let w = sliderArea.width / Double(max(1, sliderCount))
        return Rect(x: sliderArea.x + Double(index) * w, y: sliderArea.y, width: w, height: sliderArea.height)
    }

    /// Which part of the deck a point falls in, or nil for gaps and display-only areas.
    public func region(at p: Point) -> Region? {
        if let strip = tabArea, tabCount > 0, strip.contains(p) {
            let w = strip.width / Double(tabCount)
            return .tab(min(tabCount - 1, max(0, Int((p.x - strip.x) / w))))
        }
        if sliderCount > 0, sliderArea.width > 0, sliderArea.contains(p) {
            let w = sliderArea.width / Double(sliderCount)
            let i = min(sliderCount - 1, max(0, Int((p.x - sliderArea.x) / w)))
            return p.y < sliderArea.y + sliderBottomMargin ? .sliderButton(i) : .slider(i)
        }
        if panelArea.width > 0, panelArea.contains(p) { return .panel }
        return nil
    }

    /// Absolute mapping: the finger's height sets the value.
    public func sliderValue(y: Double) -> Double {
        clamp01((y - sliderY(value: 0)) / sliderTrackHeight)
    }

    /// Height (in trackpad space) that corresponds to a slider value. Inverse of `sliderValue`.
    public func sliderY(value: Double) -> Double {
        sliderArea.y + sliderBottomMargin + clamp01(value) * sliderTrackHeight
    }

    private var sliderTrackHeight: Double { sliderArea.height - sliderTopMargin - sliderBottomMargin }

    public func cellRect(_ cell: PanelCell, in panel: Panel) -> Rect {
        let grid = panelArea
        let cw = grid.width / Double(panel.columns)
        let rh = grid.height / Double(panel.rows)
        // Rows count from the top; trackpad y counts from the bottom.
        let top = grid.maxY - Double(cell.row) * rh
        let h = Double(cell.rowSpan) * rh
        return Rect(x: grid.x + Double(cell.column) * cw, y: top - h,
                    width: Double(cell.columnSpan) * cw, height: h)
    }

    /// Index into `panel.cells` of the cell under `p`, or nil if `p` is outside the panel.
    public func cellIndex(at p: Point, in panel: Panel) -> Int? {
        guard region(at: p) == .panel else { return nil }
        let grid = panelArea
        let fx = (p.x - grid.x) / grid.width
        let fyFromTop = (grid.maxY - p.y) / grid.height
        let c = min(panel.columns - 1, max(0, Int(fx * Double(panel.columns))))
        let r = min(panel.rows - 1, max(0, Int(fyFromTop * Double(panel.rows))))
        return panel.cells.firstIndex { $0.covers(column: c, row: r) }
    }
}
