import CoreGraphics

public enum Edge: Sendable, Hashable {
    case left, right, top, bottom
    public var opposite: Edge {
        switch self {
        case .left: .right
        case .right: .left
        case .top: .bottom
        case .bottom: .top
        }
    }
}

/// A stretch of a screen's edge shared with a neighbouring screen.
public struct Door: Equatable, Sendable {
    public let edge: Edge
    public let to: Int
    /// Global coordinates along the edge: y for left/right, x for top/bottom.
    public let span: ClosedRange<CGFloat>

    public init(edge: Edge, to: Int, span: ClosedRange<CGFloat>) {
        self.edge = edge
        self.to = to
        self.span = span
    }
}

/// How screens touch each other (frames in global coordinates).
public struct ScreenLayout: Sendable {
    public static let tolerance: CGFloat = 1
    public static let minSpan: CGFloat = 40
    public let frames: [CGRect]

    public init(frames: [CGRect]) { self.frames = frames }

    public func doors(from i: Int) -> [Door] {
        let a = frames[i]
        var out: [Door] = []
        for (j, b) in frames.enumerated() where j != i {
            let ys = overlap(a.minY...a.maxY, b.minY...b.maxY)
            let xs = overlap(a.minX...a.maxX, b.minX...b.maxX)
            if abs(a.maxX - b.minX) <= Self.tolerance, let ys { out.append(Door(edge: .right, to: j, span: ys)) }
            if abs(a.minX - b.maxX) <= Self.tolerance, let ys { out.append(Door(edge: .left, to: j, span: ys)) }
            if abs(a.maxY - b.minY) <= Self.tolerance, let xs { out.append(Door(edge: .top, to: j, span: xs)) }
            if abs(a.minY - b.maxY) <= Self.tolerance, let xs { out.append(Door(edge: .bottom, to: j, span: xs)) }
        }
        return out
    }

    private func overlap(_ a: ClosedRange<CGFloat>, _ b: ClosedRange<CGFloat>) -> ClosedRange<CGFloat>? {
        let lo = max(a.lowerBound, b.lowerBound), hi = min(a.upperBound, b.upperBound)
        return hi - lo >= Self.minSpan ? lo...hi : nil
    }
}
