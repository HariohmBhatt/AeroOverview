import AppKit
import SwiftUI

struct SpatialDetail: View {
    @ObservedObject private var model: OverlayModel
    let context: OverviewDesignContext
    let displays: [SpatialDisplay]

    init(context: OverviewDesignContext, displays: [SpatialDisplay]) {
        self.context = context
        self.displays = displays
        self._model = ObservedObject(wrappedValue: context.model)
    }

    var body: some View {
        GeometryReader { bounds in
            if let workspace = model.detailWorkspace {
                let frame = SpatialDesign.detailFrame(context)
                let windows = model.detailWindows
                let selected = windows.first { $0.id == model.detail?.windowID }
                let groups = SpatialAppGroup.groups(for: windows)
                surface(workspace, groups: groups, windows: windows, selected: selected)
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: bounds.size.height - frame.midY)
                SpatialHUD(text: "L2  Windows  ·  ← → Browse  ·  Tap to go  ·  ↓ Workspaces")
                    .padding(.leading, min(70, bounds.size.width * 0.035))
                    .padding(.bottom, context.bottomInset + 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .allowsHitTesting(false)
            }
        }
        .foregroundStyle(SpatialPalette.ink)
        .environment(\.colorScheme, .dark)
    }

    private func surface(_ workspace: OverviewWorkspace, groups: [SpatialAppGroup],
                         windows: [WorkspaceWindow], selected: WorkspaceWindow?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return VStack(alignment: .leading, spacing: 13) {
            header(workspace, windows: windows)
            if let message = model.message {
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SpatialPalette.accent)
                    .lineLimit(2)
            }
            if groups.isEmpty {
                Text("No windows in this workspace")
                    .font(.system(size: 16))
                    .foregroundStyle(SpatialPalette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { area in
                    appGroups(groups, size: area.size)
                }
            }
            if let selected {
                SpatialActionBar(model: model, context: context, displays: displays, selected: selected)
                SpatialDestinations(model: model, context: context, displays: displays, selected: selected)
            }
        }
        .padding(23)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [Color(red: 0.14, green: 0.24, blue: 0.30), SpatialPalette.well,
                                    Color(red: 0.08, green: 0.13, blue: 0.18)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(shape)
        }
        .modifier(SpatialOutline(radius: 22, selected: false, border: SpatialPalette.edge.opacity(0.32)))
        .shadow(color: .black.opacity(0.41), radius: 28, y: 14)
    }

    private func header(_ workspace: OverviewWorkspace, windows: [WorkspaceWindow]) -> some View {
        let filtering = model.detail?.appBundleID != nil
        let workspaces = Set(windows.map(\.workspace)).count
        let count = "\(windows.count) \(windows.count == 1 ? "window" : "windows")"
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(filtering ? "\(windows.first?.window.appName ?? "App") windows" : "Workspace \(workspace.id)")
                    .font(.system(size: 31, weight: .bold))
                    .tracking(-0.8)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text(filtering
                     ? "\(count) across \(workspaces) \(workspaces == 1 ? "workspace" : "workspaces")"
                     : "\(context.screenName)  ·  \(count)")
                    .font(.system(size: 13))
                    .foregroundStyle(SpatialPalette.muted)
                    .lineLimit(1)
            }
            Spacer()
            Button(action: context.close) {
                HStack(spacing: 8) {
                    Text("Close")
                    SpatialKey(text: "Esc")
                }
                .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(SpatialChipStyle())
        }
    }

    private func appGroups(_ groups: [SpatialAppGroup], size: CGSize) -> some View {
        let preferredColumns = max(1, Int((size.width + 13) / 245))
        let compactColumns = max(preferredColumns, Int((size.width + 13) / 175))
        let preferredRows = max(1, Int(size.height / 142))
        let maxColumns = min(compactColumns, max(preferredColumns, (groups.count + preferredRows - 1) / preferredRows))
        let rowCount = (groups.count + maxColumns - 1) / maxColumns
        let columns = (groups.count + rowCount - 1) / rowCount
        let rows = stride(from: 0, to: groups.count, by: columns).map { start in
            Array(groups[start..<min(start + columns, groups.count)])
        }
        let spacing = min(13, size.height / CGFloat(rows.count) / 8)
        let height = max(1, (size.height - spacing * CGFloat(rows.count - 1)) / CGFloat(rows.count))
        return VStack(spacing: spacing) {
            ForEach(rows, id: \.first?.id) { row in
                let available = size.width - spacing * CGFloat(row.count - 1)
                let base = max(1, min(205, available / CGFloat(row.count) * 0.70))
                let flexible = max(0, available - base * CGFloat(row.count))
                let weight = row.reduce(0) { $0 + sqrt(CGFloat($1.windows.count)) }
                HStack(spacing: spacing) {
                    ForEach(row) { group in
                        let width = base + flexible * sqrt(CGFloat(group.windows.count)) / weight
                        SpatialAppPane(model: model, context: context, group: group, height: height)
                            .frame(width: width, height: height)
                    }
                }
            }
        }
    }
}

private enum SpatialAppID: Hashable {
    case bundle(String)
    case name(String)
}

private struct SpatialAppGroup: Identifiable {
    let id: SpatialAppID
    let windows: [WorkspaceWindow]
    var app: OverviewWindow { windows[0].window }

    static func groups(for windows: [WorkspaceWindow]) -> [Self] {
        func key(_ entry: WorkspaceWindow) -> SpatialAppID {
            entry.window.bundleID.map(SpatialAppID.bundle) ?? .name(entry.window.appName)
        }
        let grouped = Dictionary(grouping: windows, by: key)
        var seen = Set<SpatialAppID>()
        return windows.compactMap { entry in
            let id = key(entry)
            guard seen.insert(id).inserted, let entries = grouped[id] else { return nil }
            return Self(id: id, windows: entries)
        }
    }
}

private struct SpatialAppPane: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let group: SpatialAppGroup
    let height: CGFloat

    var body: some View {
        let compact = height < 110
        let iconSize = min(compact ? 18 : 25, height * 0.25)
        return VStack(alignment: .leading, spacing: compact ? 4 : 10) {
            HStack(spacing: 8) {
                Image(nsImage: model.icon(for: group.app)).resizable().frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)
                Text(group.app.appName)
                    .font(.system(size: compact ? 12 : 15, weight: .semibold))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 1)
                SpatialBadge(text: "\(group.windows.count)")
                    .accessibilityLabel("\(group.windows.count) windows")
            }
            .frame(height: max(iconSize, min(19, height * 0.3)))
            .clipped()
            GeometryReader { area in
                let frames = SpatialWindowFrames(windows: group.windows.map(\.window),
                                                 in: CGRect(origin: .zero, size: area.size),
                                                 gap: 9, composition: .appGroup)
                ForEach(group.windows) { entry in
                    if let frame = frames.frames[entry.id] {
                        let selected = entry.id == model.detail?.windowID
                        windowCard(entry, size: frame.size, selected: selected)
                            .position(x: frame.midX, y: frame.midY)
                            .zIndex((entry.window.isFloating ? 2 : 0) + (selected ? 1 : 0))
                    }
                }
            }
        }
        .padding(min(12, height * 0.09))
        .background {
            LinearGradient(colors: [Color(red: 0.15, green: 0.23, blue: 0.28), Color(red: 0.065, green: 0.101, blue: 0.142)],
                           startPoint: .top, endPoint: .center)
                .clipShape(RoundedRectangle(cornerRadius: 13))
        }
        .modifier(SpatialOutline(radius: 13, selected: false))
    }

    private func windowCard(_ entry: WorkspaceWindow, size: CGSize, selected: Bool) -> some View {
        let window = entry.window
        let captionHeight = min(27, size.height * 0.27)
        let showCaption = captionHeight >= 12
        let imageSize = CGSize(width: size.width, height: max(1, size.height - (showCaption ? captionHeight : 0)))
        let shape = RoundedRectangle(cornerRadius: 8)

        return Button {
            context.go(entry)
        } label: {
            VStack(spacing: 0) {
                SpatialWindowImage(model: model, window: window, size: imageSize, showFallbackTitle: !showCaption)
                    .clipShape(shape)
                    .modifier(SpatialOutline(radius: 8, selected: false,
                                             border: SpatialPalette.edge.opacity(0.49)))
                    .overlay(alignment: .topTrailing) {
                        if size.width >= 64 && size.height >= 49 {
                            if window.isFloating {
                                SpatialBadge(text: "Floating", color: SpatialPalette.floating, backed: true).padding(5)
                            } else if window.isFullscreen == true {
                                SpatialBadge(text: "Fullscreen", color: SpatialPalette.accent, backed: true).padding(5)
                            }
                        }
                    }
                if showCaption {
                    HStack(spacing: 5) {
                        Text(window.displayTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if model.detail?.appBundleID != nil && size.width >= 55 {
                            SpatialBadge(text: size.width >= 140 ? "Workspace \(entry.workspace)" : entry.workspace)
                        }
                    }
                    .padding(.horizontal, 3)
                    .frame(height: captionHeight)
                    .clipped()
                }
            }
            .frame(width: size.width, height: size.height)
            .background(SpatialPalette.well, in: shape)
            .modifier(SpatialOutline(radius: 8, selected: selected && !model.scrubbing, border: .clear))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .background {
            TransitionAnchor { context.geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id)) }
        }
        .accessibilityLabel("\(window.appName), \(window.displayTitle), workspace \(entry.workspace), \(window.layoutName)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(window.displayTitle) · \(window.layoutName)")
        .onDrag { windowDragProvider(window.id) } preview: {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48)
        }
        .shadow(color: .black.opacity(window.isFloating ? 0.52 : 0.25),
                radius: window.isFloating ? 7 : 3, y: 3)
    }
}

struct SpatialBadge: View {
    let text: String
    var color = SpatialPalette.ink
    var backed = false

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(backed ? SpatialPalette.well.opacity(0.96) : color.opacity(0.12))
            }
    }
}
