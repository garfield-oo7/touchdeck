/// A point in normalized trackpad space: x and y in 0...1, y = 0 at the bottom edge
/// (the coordinate system MultitouchSupport reports).
public struct Point: Equatable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// An axis-aligned rect in normalized trackpad space (origin at the bottom-left).
public struct Rect: Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }

    /// Half-open on the max edges, except that the trackpad's own 1.0 edge is included.
    public func contains(_ p: Point) -> Bool {
        p.x >= x && (p.x < maxX || (maxX >= 1 && p.x <= 1)) &&
        p.y >= y && (p.y < maxY || (maxY >= 1 && p.y <= 1))
    }
}

func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }
