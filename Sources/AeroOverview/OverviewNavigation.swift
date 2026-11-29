import CoreGraphics
import OverviewIPC

enum OverviewLevel: Int {
    case closed, workspaces, windows

    var position: Double { Double(rawValue) }
}

struct OverviewStep {
    let lower: OverviewLevel

    init?(from level: OverviewLevel, direction: SwipeDirection) {
        switch (level, direction) {
        case (.closed, .up), (.workspaces, .down): lower = .closed
        case (.workspaces, .up), (.windows, .down): lower = .workspaces
        default: return nil
        }
    }

    var upper: OverviewLevel { lower == .closed ? .workspaces : .windows }

    func destination(_ direction: SwipeDirection) -> OverviewLevel {
        direction == .up ? upper : lower
    }
}

enum NavigationItem: Equatable {
    case workspace(String)
    case window(UInt32)
}

struct SelectionScrub {
    let items: [NavigationItem]
    let startIndex: Int

    var start: Double { Double(startIndex) }
    private var last: Double { Double(items.count - 1) }

    func position(at raw: Double) -> Double {
        if raw < 0 { return rubberBandedProgress(raw) }
        if raw > last { return last + rubberBandedProgress(1 + raw - last) - 1 }
        return raw
    }

    func index(at position: Double) -> Int {
        Int(min(last, max(0, position.rounded())))
    }

    func destination(at position: Double, velocity: Double, flickThreshold: Double) -> Int {
        let nearest = index(at: position)
        guard abs(velocity) >= flickThreshold else { return nearest }
        return min(items.count - 1, max(0, nearest + (velocity > 0 ? 1 : -1)))
    }
}

struct DetailSelection: Equatable {
    let workspace: String
    var windowID: UInt32?
    var appBundleID: String?
}

struct WorkspaceWindow: Identifiable {
    let workspace: String
    let window: OverviewWindow
    var id: UInt32 { window.id }
}

struct DetailLayout {
    let frames: [UInt32: CGRect]

    init(windows: [WorkspaceWindow], size: CGSize, desktopFrames: [UInt32: DesktopWindow]) {
        let tiled = windows.filter { !$0.window.isFloating }
        let floating = windows.filter { $0.window.isFloating }
        let visible = windows.compactMap { desktopFrames[$0.id]?.bounds }
        let tiledBounds = tiled.compactMap { desktopFrames[$0.id]?.bounds }
        let measuredBounds = (tiledBounds.isEmpty ? visible : tiledBounds).reduce(CGRect.null) { $0.union($1) }
        let width = size.width
        let height = size.height
        let count = max(1, tiled.count)
        let columns = min(count, max(1, Int(ceil(sqrt(Double(count) * 1.3)))))
        let rows = (count + columns - 1) / columns
        var frames: [UInt32: CGRect] = [:]

        // Split rows evenly, including the last row when it has fewer windows.
        for (index, entry) in tiled.enumerated() {
            let row = index / columns
            let rowCount = min(columns, count - row * columns)
            let cell = CGSize(width: width / CGFloat(rowCount), height: height / CGFloat(rows))
            let rect = CGRect(x: CGFloat(index % columns) * cell.width, y: CGFloat(row) * cell.height,
                              width: cell.width, height: cell.height)
            frames[entry.id] = rect.insetBy(dx: min(5, cell.width / 6), dy: min(5, cell.height / 6))
        }
        for (index, entry) in floating.enumerated() {
            let fraction = CGFloat(index + 1) / CGFloat(floating.count + 1)
            let w = width * (tiled.isEmpty && floating.count == 1 ? 0.76 : 0.53)
            let h = height * (tiled.isEmpty && floating.count == 1 ? 0.78 : 0.58)
            frames[entry.id] = CGRect(x: (width - w) * fraction, y: (height - h) * fraction, width: w, height: h)
        }

        if !measuredBounds.isNull, measuredBounds.width > 0, measuredBounds.height > 0 {
            let fit = min(width / measuredBounds.width, height / measuredBounds.height)
            let offset = CGPoint(x: (width - measuredBounds.width * fit) / 2,
                                 y: (height - measuredBounds.height * fit) / 2)
            for window in windows {
                guard let bounds = desktopFrames[window.id]?.bounds else { continue }
                let rect = CGRect(x: offset.x + (bounds.minX - measuredBounds.minX) * fit,
                                  y: offset.y + (bounds.minY - measuredBounds.minY) * fit,
                                  width: bounds.width * fit, height: bounds.height * fit)
                    .intersection(CGRect(origin: .zero, size: size))
                if !rect.isNull, rect.width >= 20, rect.height >= 20 {
                    frames[window.id] = rect.insetBy(dx: 3, dy: 3)
                }
            }
        }
        self.frames = frames
    }
}
