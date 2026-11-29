import AppKit
import CoreGraphics

// MARK: - Screens

/// What the glass design needs to know about a display it does not host: its shape, where windows can sit
/// (in global CoreGraphics coordinates, the same space as `DesktopWindow.bounds`), and its name.
struct GlassScreenInfo {
    var size: CGSize
    var usable: CGRect
    var name: String
    var builtIn: Bool

    var aspect: CGFloat { usable.height > 0 ? usable.width / usable.height : 1.6 }
}

@MainActor
enum GlassScreens {
    /// Test seam: fixed displays for snapshot rendering.
    static var override: [Int: GlassScreenInfo]?

    static func info(_ index: Int) -> GlassScreenInfo? {
        if let override { return override[index] }
        let screens = NSScreen.screens
        guard screens.indices.contains(index) else { return nil }
        let screen = screens[index]
        let primaryHeight = screens[0].frame.height
        let visible = screen.visibleFrame
        let usable = CGRect(x: visible.minX, y: primaryHeight - visible.maxY, width: visible.width, height: visible.height)
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let builtIn = number.map { CGDisplayIsBuiltin(CGDirectDisplayID($0.uint32Value)) != 0 } ?? false
        return GlassScreenInfo(size: screen.frame.size, usable: usable, name: screen.localizedName, builtIn: builtIn)
    }
}

/// Interface scale: the mockup is drawn for a 1080 pt tall display.
func glassUIScale(_ size: CGSize) -> CGFloat {
    min(1.18, max(0.88, size.height / 1080))
}

// MARK: - L1: sections of masonry cards plus an empty tray

/// L1 layout from glass.md: occupied workspaces become cards whose area grows with their window count, packed
/// in balanced rows that keep workspace order; empty ones become pills in one tray per display. The display the
/// panel is on comes first at full scale, the others follow at 76 %. A binary search picks the largest scale that
/// fits without scrolling.
struct GlassL1Layout {
    struct Card {
        let workspace: OverviewWorkspace
        let size: CGSize
        let screenHeight: CGFloat
    }

    struct Section {
        let screenIndex: Int
        let isHere: Bool
        let aspect: CGFloat
        let rows: [[Card]]
        let rowHeights: [CGFloat]
        let empty: [OverviewWorkspace]
        let pillsPerRow: Int
        let trayHeight: CGFloat
        let trayWidth: CGFloat
        let height: CGFloat
        let tooWide: Bool

        var occupiedCount: Int { rows.reduce(0) { $0 + $1.count } }
        var workspaceCount: Int { occupiedCount + empty.count }
    }

    static let areaWeights: [CGFloat] = [0, 1, 1.7, 2.3, 2.8, 3.3]
    static let secondaryScale: CGFloat = 0.76

    let ui: CGFloat
    let sections: [Section]
    let scale: CGFloat
    let fits: Bool

    var head: CGFloat { 44 * ui }
    var pad: CGFloat { 10 * ui }
    var gap: CGFloat { 22 * ui }
    var pillSize: CGSize { CGSize(width: 48 * ui, height: max(40, 44 * ui)) }
    var pillGap: CGFloat { 8 * ui }
    var trayPad: CGFloat { 9 * ui }
    var trayLabel: CGFloat { 96 * ui }
    var sectionHeader: CGFloat { 44 * ui }
    var sectionGap: CGFloat { 30 * ui }
    var trayGap: CGFloat { 18 * ui }

    var height: CGFloat {
        sections.map(\.height).reduce(0, +) + sectionGap * CGFloat(max(0, sections.count - 1))
    }

    init(monitors: [OverviewMonitor], here: Int, aspect: (Int) -> CGFloat,
         maxWidth: CGFloat, availableHeight: CGFloat, ui: CGFloat) {
        let ordered = monitors.filter { $0.screenIndex == here } + monitors.filter { $0.screenIndex != here }
        func build(_ s: CGFloat) -> [Section] {
            ordered.map { monitor in
                let isHere = monitor.screenIndex == here
                return Self.section(monitor, isHere: isHere, scale: isHere ? s : s * Self.secondaryScale,
                                    aspect: aspect(monitor.screenIndex), maxWidth: maxWidth, ui: ui)
            }
        }
        func fits(_ sections: [Section]) -> Bool {
            let total = sections.map(\.height).reduce(0, +) + 30 * ui * CGFloat(max(0, sections.count - 1))
            return total <= availableHeight && !sections.contains(where: \.tooWide)
        }
        var lo = 64 * ui
        var hi = 470 * ui
        var best = build(lo)
        let lowFits = fits(best)
        if lowFits {
            for _ in 0..<18 {
                let mid = (lo + hi) / 2
                let candidate = build(mid)
                if fits(candidate) { lo = mid; best = candidate } else { hi = mid }
            }
        }
        self.ui = ui
        sections = best
        scale = lo
        self.fits = lowFits
    }

    private static func section(_ monitor: OverviewMonitor, isHere: Bool, scale s: CGFloat, aspect: CGFloat,
                                maxWidth: CGFloat, ui: CGFloat) -> Section {
        let head = 44 * ui, pad = 10 * ui, gap = 22 * ui
        let occupied = monitor.workspaces.filter { !$0.windows.isEmpty }
        let empty = monitor.workspaces.filter(\.windows.isEmpty)
        let cards = occupied.map { workspace -> Card in
            let weight = areaWeights[min(workspace.windows.count, areaWeights.count - 1)]
            let width = (s * weight.squareRoot()).rounded()
            let screenHeight = ((width - 2 * pad) / aspect).rounded()
            return Card(workspace: workspace, size: CGSize(width: width, height: screenHeight + head + pad),
                        screenHeight: screenHeight)
        }
        func pack(_ limit: CGFloat) -> [[Card]] {
            var rows: [[Card]] = []
            var row: [Card] = []
            var rowWidth: CGFloat = 0
            for card in cards {
                if !row.isEmpty && rowWidth + gap + card.size.width > limit {
                    rows.append(row)
                    row = []
                    rowWidth = 0
                }
                rowWidth += (row.isEmpty ? 0 : gap) + card.size.width
                row.append(card)
            }
            if !row.isEmpty { rows.append(row) }
            return rows
        }
        var rows = pack(maxWidth)
        if rows.count > 1 {
            // Balance the rows: the narrowest limit that still needs no more rows.
            var lo = cards.map(\.size.width).max() ?? 0
            var hi = maxWidth
            while hi - lo > 4 {
                let mid = (lo + hi) / 2
                if pack(mid).count > rows.count { lo = mid } else { hi = mid }
            }
            rows = pack(hi)
        }
        let rowHeights = rows.map { $0.map(\.size.height).max() ?? 0 }
        let cardsHeight = rowHeights.reduce(0, +) + gap * CGFloat(max(0, rows.count - 1))

        let pill = CGSize(width: 48 * ui, height: max(40, 44 * ui))
        let pillGap = 8 * ui, trayPad = 9 * ui, trayLabel = 96 * ui
        let fitPerRow = Int((maxWidth - trayLabel - trayPad * 2 + pillGap) / (pill.width + pillGap))
        let perRow = max(1, min(empty.count, fitPerRow))
        let pillRows = empty.isEmpty ? 0 : (empty.count + perRow - 1) / perRow
        let trayHeight = pillRows == 0 ? 0 : CGFloat(pillRows) * pill.height + CGFloat(pillRows - 1) * pillGap + trayPad * 2
        let trayWidth = pillRows == 0 ? 0 : trayLabel + CGFloat(perRow) * (pill.width + pillGap) - pillGap + trayPad * 2
        let height = 44 * ui + cardsHeight + (!rows.isEmpty && pillRows > 0 ? 18 * ui : 0) + trayHeight
        return Section(screenIndex: monitor.screenIndex, isHere: isHere, aspect: aspect, rows: rows,
                       rowHeights: rowHeights, empty: empty, pillsPerRow: perRow, trayHeight: trayHeight,
                       trayWidth: trayWidth, height: height,
                       tooWide: cards.contains { $0.size.width > maxWidth })
    }
}

// MARK: - Window tiles inside a mini screen

/// Where each window of a workspace sits inside its monitor-shaped mini screen. Visible workspaces use the real
/// desktop frames; the rest use AeroSpace-like splits (one or two columns, accordion offsets), with floating
/// windows above the tiles and fullscreen windows covering everything.
enum GlassTiles {
    struct Tile {
        let rect: CGRect
        let z: Double
    }

    static func frames(_ windows: [OverviewWindow], in size: CGSize, gap: CGFloat, top: UInt32? = nil,
                       desktop: [UInt32: DesktopWindow] = [:], usable: CGRect? = nil) -> [UInt32: Tile] {
        let units = unitFrames(windows, top: top, desktop: desktop, usable: usable)
        var result: [UInt32: Tile] = [:]
        for (id, unit) in units {
            let rect = CGRect(x: unit.rect.minX * (size.width - gap) + gap,
                              y: unit.rect.minY * (size.height - gap) + gap,
                              width: max(1, unit.rect.width * (size.width - gap) - gap),
                              height: max(1, unit.rect.height * (size.height - gap) - gap))
            result[id] = Tile(rect: rect, z: unit.z)
        }
        return result
    }

    static func unitFrames(_ windows: [OverviewWindow], top: UInt32?, desktop: [UInt32: DesktopWindow],
                           usable: CGRect?) -> [UInt32: Tile] {
        if let usable, usable.width > 0, usable.height > 0, !windows.isEmpty,
           windows.allSatisfy({ desktop[$0.id].map { $0.bounds.intersects(usable) } ?? false }) {
            var result: [UInt32: Tile] = [:]
            let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
            for window in windows {
                guard let frame = desktop[window.id] else { continue }
                let bounds = frame.bounds
                let rect = CGRect(x: (bounds.minX - usable.minX) / usable.width,
                                  y: (bounds.minY - usable.minY) / usable.height,
                                  width: bounds.width / usable.width, height: bounds.height / usable.height)
                    .intersection(unit)
                guard !rect.isNull else { continue }
                // Front-most on the desktop draws on top.
                result[window.id] = Tile(rect: rect, z: Double(window.isFloating ? 20 : 1) - Double(frame.order) / 10_000)
            }
            if result.count == windows.count { return result }
        }
        return treeFrames(windows, top: top)
    }

    private static func treeFrames(_ windows: [OverviewWindow], top: UInt32?) -> [UInt32: Tile] {
        var result: [UInt32: Tile] = [:]
        let tiled = windows.filter { !$0.isFloating }
        let floating = windows.filter(\.isFloating)
        let accordion = tiled.count > 1 && tiled.allSatisfy { $0.layout?.hasSuffix("accordion") == true }

        if accordion {
            let horizontal = tiled.first?.layout?.hasPrefix("h") ?? true
            let n = CGFloat(tiled.count)
            let step = min(0.075, 0.3 / (n - 1))
            let length = 1 - (n - 1) * step
            let front = tiled.firstIndex { $0.id == top } ?? 0
            for (index, window) in tiled.enumerated() {
                let offset = CGFloat(index) * step
                let rect = horizontal ? CGRect(x: offset, y: 0, width: length, height: 1)
                                      : CGRect(x: 0, y: offset, width: 1, height: length)
                result[window.id] = Tile(rect: rect, z: 10 - Double(abs(index - front)))
            }
        } else if !tiled.isEmpty {
            // One window per column up to two; otherwise two columns split into rows.
            let columns: [[OverviewWindow]]
            if tiled.count <= 2 {
                columns = tiled.map { [$0] }
            } else {
                let left = tiled.count / 2
                columns = [Array(tiled[..<left]), Array(tiled[left...])]
            }
            let columnWidth = 1 / CGFloat(columns.count)
            for (c, column) in columns.enumerated() {
                let rowHeight = 1 / CGFloat(column.count)
                for (r, window) in column.enumerated() {
                    result[window.id] = Tile(rect: CGRect(x: CGFloat(c) * columnWidth, y: CGFloat(r) * rowHeight,
                                                          width: columnWidth, height: rowHeight), z: 1)
                }
            }
        }

        let soloOver = [CGRect(x: 0.49, y: 0.40, width: 0.46, height: 0.53)]
        let solo = [CGRect(x: 0.17, y: 0.13, width: 0.66, height: 0.74)]
        let many = [CGRect(x: 0.035, y: 0.27, width: 0.47, height: 0.60), CGRect(x: 0.50, y: 0.11, width: 0.465, height: 0.57),
                    CGRect(x: 0.29, y: 0.42, width: 0.46, height: 0.53), CGRect(x: 0.12, y: 0.08, width: 0.45, height: 0.5),
                    CGRect(x: 0.45, y: 0.45, width: 0.45, height: 0.5)]
        let slots = floating.count > 1 ? many : tiled.isEmpty ? solo : soloOver
        for (index, window) in floating.enumerated() {
            let z = (window.id == top ? 30 : 20) + Double(index) * 0.1
            result[window.id] = Tile(rect: slots[index % slots.count], z: z)
        }
        for window in windows where window.isFullscreen == true {
            result[window.id] = Tile(rect: CGRect(x: 0, y: 0, width: 1, height: 1), z: 40)
        }
        return result
    }
}

// MARK: - L2 metrics

/// Resting geometry of the L2 screen, in points from the panel's top-left: the send rail on top, the glass
/// workspace panel with its monitor-shaped screen, then the action bar and the hint chip.
struct GlassDetailMetrics {
    let ui: CGFloat
    let margin: CGFloat
    let railTop: CGFloat
    let railHeight: CGFloat
    let panel: CGRect
    let headHeight: CGFloat
    /// The monitor-shaped window area, relative to `panel`.
    let screen: CGRect
    /// The whole inner area, relative to `panel`, for the same-app grid.
    let inner: CGRect
    let actionBar: CGRect
    let hintsCenterY: CGFloat
    let hintsHeight: CGFloat

    init(size: CGSize, topInset: CGFloat, bottomInset: CGFloat) {
        let ui = glassUIScale(size)
        let width = max(1, size.width), height = max(1, size.height)
        self.ui = ui
        margin = 40 * ui
        railTop = topInset + 12 * ui
        railHeight = 70 * ui
        hintsHeight = 40
        let hintsBottom = height - bottomInset - 14 * ui
        hintsCenterY = hintsBottom - hintsHeight / 2
        let barHeight = 98 * ui
        let barBottom = hintsBottom - hintsHeight - 14 * ui
        let barWidth = min(width - 2 * margin, 1560 * ui)
        actionBar = CGRect(x: (width - barWidth) / 2, y: barBottom - barHeight, width: barWidth, height: barHeight)

        let panelTop = railTop + railHeight + 14 * ui
        let panelHeight = max(220, actionBar.minY - 14 * ui - panelTop)
        headHeight = 58 * ui
        let side = 12 * ui
        let innerHeight = max(40, panelHeight - headHeight - side)
        let aspect = width / max(1, height - topInset)
        var screenWidth = innerHeight * aspect
        let panelWidth = min(width - 2 * margin, max(screenWidth + 2 * side, 0.62 * width))
        var screenHeight = innerHeight
        if screenWidth + 2 * side > panelWidth {
            screenWidth = panelWidth - 2 * side
            screenHeight = screenWidth / aspect
        }
        panel = CGRect(x: (width - panelWidth) / 2, y: panelTop, width: panelWidth, height: panelHeight)
        screen = CGRect(x: (panelWidth - screenWidth) / 2, y: headHeight + (innerHeight - screenHeight) / 2,
                        width: screenWidth, height: screenHeight)
        inner = CGRect(x: side, y: headHeight, width: panelWidth - 2 * side, height: innerHeight)
    }

    /// Same-app mode: every window of one app, whichever workspace it is on, in a centered grid.
    static func appGrid(count: Int, in area: CGRect, ui: CGFloat) -> [CGRect] {
        guard count > 0 else { return [] }
        let columns = count <= 3 ? count : count <= 8 ? (count + 1) / 2 : Int(ceil((Double(count) * 1.6).squareRoot()))
        let rows = (count + columns - 1) / columns
        let gap = 18 * ui
        let cellWidth = min(640 * ui, (area.width - gap * CGFloat(columns + 1)) / CGFloat(columns))
        let cellHeight = min(cellWidth / 1.12, (area.height - gap * CGFloat(rows + 1)) / CGFloat(rows))
        let top = area.minY + (area.height - CGFloat(rows) * cellHeight - CGFloat(rows - 1) * gap) / 2
        return (0..<count).map { index in
            let row = index / columns
            let inRow = min(columns, count - row * columns)
            let left = area.minX + (area.width - CGFloat(inRow) * cellWidth - CGFloat(inRow - 1) * gap) / 2
            return CGRect(x: left + CGFloat(index % columns) * (cellWidth + gap), y: top + CGFloat(row) * (cellHeight + gap),
                          width: cellWidth, height: cellHeight)
        }
    }
}

extension CGRect {
    /// Grows a rect to a minimum size around its center, keeping it inside `bounds`.
    func glassAtLeast(_ minimum: CGFloat, in bounds: CGRect) -> CGRect {
        var rect = self
        if rect.width < minimum { rect = rect.insetBy(dx: (rect.width - minimum) / 2, dy: 0) }
        if rect.height < minimum { rect = rect.insetBy(dx: 0, dy: (rect.height - minimum) / 2) }
        rect.origin.x = min(max(rect.minX, bounds.minX), bounds.maxX - rect.width)
        rect.origin.y = min(max(rect.minY, bounds.minY), bounds.maxY - rect.height)
        return rect
    }
}
