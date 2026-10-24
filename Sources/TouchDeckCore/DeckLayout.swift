/// Where things live on the trackpad. The overlay draws from the same numbers, so what
/// you see lines up with where your finger is.
public struct DeckLayout: Equatable {
    public enum Region: Equatable {
        case slider(Int)
        /// The icon zone at the bottom of a slider column.
        case sliderButton(Int)
        case panel
    }

    public var sliderCount: Int
    /// Left part of the trackpad, split into `sliderCount` equal columns.
    public var sliderArea: Rect
    /// Right part of the trackpad, holding the panel grid.
    public var panelArea: Rect
    /// Zone above the slider track (shows the percent). The very top edge of the
    /// trackpad is hard to reach, so value 1 sits this far below it.
    public var sliderTopMargin: Double
    /// Zone below the track: the icon, the device name, and a tap target (`sliderButton`).
    /// Value 0 sits at its top edge.
    public var sliderBottomMargin: Double

    public init(sliderCount: Int = 3,
                sliderArea: Rect = Rect(x: 0, y: 0, width: 0.42, height: 1),
                panelArea: Rect = Rect(x: 0.46, y: 0, width: 0.54, height: 1),
                sliderTopMargin: Double = 0.08,
                sliderBottomMargin: Double = 0.16) {
        self.sliderCount = sliderCount
        self.sliderArea = sliderArea
        self.panelArea = panelArea
        self.sliderTopMargin = sliderTopMargin
        self.sliderBottomMargin = sliderBottomMargin
    }

    public func sliderRect(_ index: Int) -> Rect {
        let w = sliderArea.width / Double(sliderCount)
        return Rect(x: sliderArea.x + Double(index) * w, y: sliderArea.y, width: w, height: sliderArea.height)
    }

    /// Which part of the deck a point falls in, or nil for the gap between them.
    public func region(at p: Point) -> Region? {
        if sliderArea.contains(p) {
            let w = sliderArea.width / Double(sliderCount)
            let i = min(sliderCount - 1, max(0, Int((p.x - sliderArea.x) / w)))
            return p.y < sliderArea.y + sliderBottomMargin ? .sliderButton(i) : .slider(i)
        }
        if panelArea.contains(p) { return .panel }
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
        let cw = panelArea.width / Double(panel.columns)
        let rh = panelArea.height / Double(panel.rows)
        // Rows count from the top; trackpad y counts from the bottom.
        let top = panelArea.maxY - Double(cell.row) * rh
        let h = Double(cell.rowSpan) * rh
        return Rect(x: panelArea.x + Double(cell.column) * cw, y: top - h,
                    width: Double(cell.columnSpan) * cw, height: h)
    }

    /// Index into `panel.cells` of the cell under `p`, or nil if `p` is outside the panel.
    public func cellIndex(at p: Point, in panel: Panel) -> Int? {
        guard panelArea.contains(p) else { return nil }
        let fx = (p.x - panelArea.x) / panelArea.width
        let fyFromTop = (panelArea.maxY - p.y) / panelArea.height
        let c = min(panel.columns - 1, max(0, Int(fx * Double(panel.columns))))
        let r = min(panel.rows - 1, max(0, Int(fyFromTop * Double(panel.rows))))
        return panel.cells.firstIndex { $0.covers(column: c, row: r) }
    }
}
