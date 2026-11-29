import CoreGraphics

enum CardDirection: String {
    case left, right, up, down
}

struct OverviewLayout {
    struct Row {
        let workspaces: [OverviewWorkspace]
        let width: CGFloat
        let gap: CGFloat
        let height: CGFloat

        var occupiedWidth: CGFloat {
            CGFloat(workspaces.count) * width + CGFloat(workspaces.count - 1) * gap
        }

        func center(of index: Int) -> CGFloat {
            CGFloat(index) * (width + gap) + width / 2
        }
    }

    let width: CGFloat
    let activeRows: [Row]
    let emptyRows: [Row]

    init(width: CGFloat, workspaces: [OverviewWorkspace]) {
        let active = workspaces.filter { !$0.windows.isEmpty }
        let empty = workspaces.filter(\.windows.isEmpty)
        let cardGap: CGFloat = 14
        let activeColumns = max(1, min(active.count, 4, Int((width + cardGap) / (248 + cardGap))))
        let cardWidth = min(440, (width - CGFloat(activeColumns - 1) * cardGap) / CGFloat(activeColumns))
        activeRows = Self.rows(active, columns: activeColumns,
                               width: cardWidth, gap: cardGap, height: max(146, min(239, cardWidth * 0.62)))
        let emptyGap: CGFloat = 9
        let emptyColumns = max(1, Int((width + emptyGap) / (94 + emptyGap)))
        let emptyWidth = min(124, (width - CGFloat(emptyColumns - 1) * emptyGap) / CGFloat(emptyColumns))
        emptyRows = Self.rows(empty, columns: emptyColumns, width: emptyWidth, gap: emptyGap, height: 43)
        self.width = (activeRows + emptyRows).map(\.occupiedWidth).max() ?? min(440, width)
    }

    private static func rows(_ workspaces: [OverviewWorkspace], columns: Int,
                             width: CGFloat, gap: CGFloat, height: CGFloat) -> [Row] {
        stride(from: 0, to: workspaces.count, by: columns).map { start in
            let end = min(start + columns, workspaces.count)
            return Row(workspaces: Array(workspaces[start..<end]), width: width, gap: gap, height: height)
        }
    }

    func neighbor(of workspace: String, toward direction: CardDirection) -> String? {
        let rows = activeRows + emptyRows
        guard let rowIndex = rows.firstIndex(where: { $0.workspaces.contains { $0.id == workspace } }),
              let column = rows[rowIndex].workspaces.firstIndex(where: { $0.id == workspace }) else { return nil }
        let row = rows[rowIndex]

        switch direction {
        case .left, .right:
            let next = column + (direction == .left ? -1 : 1)
            return row.workspaces.indices.contains(next) ? row.workspaces[next].id : nil
        case .up, .down:
            let next = rowIndex + (direction == .up ? -1 : 1)
            guard rows.indices.contains(next) else { return nil }
            let destination = rows[next]
            let center = row.center(of: column)
            let nearest = destination.workspaces.indices.min {
                abs(destination.center(of: $0) - center) < abs(destination.center(of: $1) - center)
            }
            return nearest.map { destination.workspaces[$0].id }
        }
    }

    static let padding: CGFloat = 48

    static func contentWidth(screenWidth: CGFloat) -> CGFloat {
        max(1, min(1560, screenWidth - padding * 2))
    }
}

struct WindowTileLayout {
    static let cardPadding: CGFloat = 12
    static let cardOverhead: CGFloat = cardPadding * 2 + 20 + 8
    static let gap: CGFloat = 8
    static let captionHeight: CGFloat = 25
    let columns: Int
    let size: CGSize

    init(count: Int, cardWidth: CGFloat, cardHeight: CGFloat) {
        let width = max(1, cardWidth - Self.cardPadding * 2)
        let height = max(1, cardHeight - Self.cardOverhead)
        // Reserve enough height for an icon and caption, then scroll unusually crowded cards.
        let columnLimit = max(1, min(count, Int((width + Self.gap) / 93)))
        var best = CGSize.zero
        var bestColumns = 1
        var bestScore: CGFloat = -1

        for columns in 1...columnLimit {
            let rows = max(1, (count + columns - 1) / columns)
            let tileWidth = (width - CGFloat(columns - 1) * Self.gap) / CGFloat(columns)
            let tileHeight = max(58, (height - CGFloat(rows - 1) * Self.gap) / CGFloat(rows))
            let previewHeight = tileHeight - Self.captionHeight
            let scrollPenalty = min(1, (height + Self.gap) / ((tileHeight + Self.gap) * CGFloat(rows)))
            let fit = min(tileWidth / 1.6, previewHeight)
            let score = fit * fit * scrollPenalty
            if score > bestScore {
                best = CGSize(width: tileWidth, height: tileHeight)
                bestColumns = columns
                bestScore = score
            }
        }
        columns = bestColumns
        size = best
    }

    var previewSize: CGSize {
        CGSize(width: size.width, height: size.height - Self.captionHeight)
    }

    static func fit(_ source: CGSize, in bounds: CGSize) -> CGSize {
        guard source.width > 0, source.height > 0 else { return .zero }
        let scale = min(bounds.width / source.width, bounds.height / source.height)
        return CGSize(width: source.width * scale, height: source.height * scale)
    }
}
