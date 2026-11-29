import AppKit
import SwiftUI

struct BlueprintDetail: View {
    let context: OverviewDesignContext
    @ObservedObject private var model: OverlayModel

    init(context: OverviewDesignContext) {
        self.context = context
        _model = ObservedObject(wrappedValue: context.model)
    }

    var body: some View {
        GeometryReader { proxy in
            if let workspace = model.detailWorkspace {
                let windows = model.detailWindows
                let selected = windows.first { $0.id == model.detail?.windowID }
                let sameApp = model.detail?.appBundleID != nil
                let railWidth = min(294, max(194, proxy.size.width * 0.175))

                VStack(spacing: 11) {
                    BlueprintHeader(context: context, level: "L2 DETAIL", path: breadcrumb(workspace, selected), detail: true) {
                        if let selected {
                            Button { context.go(selected) } label: {
                                BlueprintBadge(title: "GO  ↵", color: BlueprintInk.selection, filled: true)
                                    .padding(.vertical, 5)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Go to selected window, Return")
                        }
                    }

                    topBar(workspace, windows: windows, sameApp: sameApp)
                    HStack(spacing: 12) {
                        sidebar(windows, selected: selected, sameApp: sameApp, width: railWidth)
                            .frame(width: railWidth)
                        BlueprintDrawing(context: context, entries: windows, compact: false,
                                         useDesktopFrames: workspace.isVisible && !sameApp, sameApp: sameApp,
                                         selectedID: selected?.id)
                    }
                    .frame(maxHeight: .infinity)

                    if let selected {
                        BlueprintActionBar(context: context, selected: selected, sameApp: sameApp,
                                           confirmationArmed: model.closeConfirmation == selected.id)
                            .id(selected.id)
                    }
                    if let message = model.message {
                        Text(message).font(BlueprintInk.mono(12)).foregroundStyle(BlueprintInk.amber).lineLimit(2)
                    }
                    BlueprintHUD(level: "L2", hint: hud(sameApp: sameApp))
                }
                .padding(.horizontal, 37)
                .padding(.top, context.topInset + 31)
                .padding(.bottom, context.bottomInset + 22)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .background {
                    BlueprintPaper(topInset: context.topInset, bottomInset: context.bottomInset)
                }
            }
        }
        .foregroundStyle(BlueprintInk.text)
        .environment(\.colorScheme, .dark)
    }

    private func breadcrumb(_ workspace: OverviewWorkspace, _ selected: WorkspaceWindow?) -> String {
        let monitor = model.snapshot?.monitors.first { $0.screenIndex == context.screenIndex }
        let prefix = monitor.map { "M\($0.id)  ›  " } ?? ""
        let path = prefix + "WS[\(workspace.id)]"
        guard let selected else { return path }
        let source = selected.workspace != workspace.id ? "  ›  WS[\(selected.workspace)]" : ""
        return path + source + "  ›  " + (selected.window.layout ?? "layout unknown")
            + "  ›  " + selected.window.appName + "  ›  " + selected.window.displayTitle + "  #\(selected.id)"
    }

    private func topBar(_ workspace: OverviewWorkspace, windows: [WorkspaceWindow], sameApp: Bool) -> some View {
        let counts = windows.filter { $0.window.isFloating }.count
        return HStack(spacing: 12) {
            BlueprintBadge(title: "WS " + workspace.id, color: BlueprintInk.line, filled: true)
            Text(context.screenName).foregroundStyle(BlueprintInk.text)
            Text("\(Int(context.screenSize.width)) × \(Int(context.screenSize.height)) pt")
                .foregroundStyle(BlueprintInk.muted)
            Spacer(minLength: 4)
            Text("\(windows.count - counts) TILED  /  \(counts) FLOATING").foregroundStyle(BlueprintInk.muted)
            BlueprintBadge(title: sameApp ? "SAME-APP CYCLE" : BlueprintDrawing.layoutLabel(windows.map(\.window)),
                           color: sameApp ? BlueprintInk.selection : BlueprintInk.cyan)
        }
        .font(BlueprintInk.mono(11))
        .lineLimit(1)
        .padding(.horizontal, 11)
        .frame(height: 37)
        .background(BlueprintInk.strip)
        .overlay { BlueprintInk.frame() }
    }

    private func sidebar(_ windows: [WorkspaceWindow], selected: WorkspaceWindow?, sameApp: Bool,
                         width: CGFloat) -> some View {
        let groups = BlueprintAppGroup.group(windows)
        let monitors = model.snapshot?.monitors ?? []
        let appTotals = Dictionary(grouping: monitors.flatMap(\.workspaces).flatMap(\.windows), by: BlueprintAppGroup.key)
        let workspaceCount = monitors.reduce(0) { $0 + $1.workspaces.count }
        let sendColumns = Array(repeating: GridItem(.flexible(), spacing: 5), count: width >= 260 ? 5 : 4)

        return VStack(spacing: 10) {
            VStack(spacing: 0) {
                BlueprintStrip(title: "APP GROUPS", detail: "\(groups.count)")
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(groups) { group in
                                appGroup(group, selected: selected, globalCount: appTotals[group.id]?.count ?? group.windows.count,
                                         sameApp: sameApp)
                                    .id(group.id)
                            }
                        }
                        .padding(7)
                    }
                    .scrollIndicators(.automatic)
                    .onChange(of: selected?.id, initial: true) { _, _ in
                        guard let selected else { return }
                        reader.scrollTo(BlueprintAppGroup.key(selected.window))
                    }
                }
                .frame(minHeight: 68, maxHeight: 227)
            }
            .background(BlueprintInk.panel)
            .overlay { BlueprintInk.frame() }

            VStack(spacing: 0) {
                BlueprintStrip(title: "SEND TO WORKSPACE", detail: "⇧ KEY")
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(monitors) { monitor in
                            VStack(alignment: .leading, spacing: 5) {
                                Text("M\(monitor.id)  ·  \(monitor.workspaces.count) WORKSPACES")
                                    .font(BlueprintInk.mono(9)).tracking(0.5)
                                    .foregroundStyle(BlueprintInk.muted)
                                LazyVGrid(columns: sendColumns, spacing: 5) {
                                    ForEach(monitor.workspaces) { workspace in
                                        BlueprintTarget(context: context, workspace: workspace, monitorID: monitor.id,
                                                        schedule: true, current: selected?.workspace == workspace.id,
                                                        disabled: selected == nil) {
                                            context.act(.send(workspace.id))
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(7)
                }
                .scrollIndicators(.automatic)
            }
            .background(BlueprintInk.panel)
            .overlay { BlueprintInk.frame() }
            .accessibilityValue("\(workspaceCount) workspaces")
        }
        .frame(maxHeight: .infinity)
    }

    private func appGroup(_ group: BlueprintAppGroup, selected: WorkspaceWindow?, globalCount: Int, sameApp: Bool) -> some View {
        let app = group.windows[0].window
        let floats = group.windows.filter { $0.window.isFloating }.count
        let active = selected.map { BlueprintAppGroup.key($0.window) == group.id } == true
        let listedWindows = group.windows.prefix(3)
        let activeWindows = Array(listedWindows) + group.windows.dropFirst(listedWindows.count).filter { $0.id == selected?.id }
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(nsImage: model.icon(for: app)).resizable().frame(width: 25, height: 25)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.appName).font(.system(size: 12, weight: .semibold)).foregroundStyle(BlueprintInk.text)
                    if let bundle = app.bundleID {
                        Text(bundle).font(BlueprintInk.mono(9)).foregroundStyle(BlueprintInk.muted)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                BlueprintBadge(title: String(group.windows.count), color: active ? BlueprintInk.selection : BlueprintInk.cyan)
            }
            if floats > 0 || globalCount > group.windows.count {
                HStack(spacing: 6) {
                    if floats > 0 { BlueprintBadge(title: "\(floats) FLOAT", color: BlueprintInk.amber) }
                    if globalCount > group.windows.count {
                        Text("\(globalCount) across workspaces")
                            .font(BlueprintInk.mono(9)).foregroundStyle(BlueprintInk.muted).lineLimit(1)
                    }
                }
            }
            if active {
                VStack(spacing: 2) {
                    ForEach(activeWindows) { entry in
                        Button { context.go(entry) } label: {
                            HStack(spacing: 4) {
                                Text(entry.window.displayTitle).lineLimit(1)
                                Spacer(minLength: 0)
                                if sameApp { Text("WS " + entry.workspace).fixedSize() }
                            }
                            .font(BlueprintInk.mono(10))
                            .foregroundStyle(entry.id == selected?.id ? BlueprintInk.text : BlueprintInk.muted)
                            .padding(5)
                            .background(entry.id == selected?.id ? BlueprintInk.selection.opacity(0.15) : .clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Go to \(entry.window.displayTitle), workspace \(entry.workspace)")
                    }
                }
            }
        }
        .padding(8)
        .background(active ? BlueprintInk.strip : BlueprintInk.well)
        .overlay { BlueprintInk.frame(active ? BlueprintInk.selection.opacity(0.68) : BlueprintInk.line.opacity(0.22)) }
    }

    private func hud(sameApp: Bool) -> String {
        if model.scrubbing { return "← → Windows   ·   Release to select" }
        if sameApp { return "← → Same-app windows   ·   A All workspace windows   ·   Tap to focus   ·   ↓ Workspaces" }
        return "← → Windows   ·   Tap to focus   ·   A Same app   ·   ↓ Workspaces"
    }
}

private struct BlueprintAppGroup: Identifiable {
    let id: String
    let windows: [WorkspaceWindow]

    static func key(_ window: OverviewWindow) -> String {
        if let bundle = window.bundleID { return "bundle:" + bundle }
        return "name:" + window.appName
    }

    static func group(_ windows: [WorkspaceWindow]) -> [Self] {
        let byApp = Dictionary(grouping: windows) { key($0.window) }
        var seen = Set<String>()
        return windows.compactMap { entry in
            let id = key(entry.window)
            guard seen.insert(id).inserted, let members = byApp[id] else { return nil }
            return Self(id: id, windows: members)
        }
    }
}
