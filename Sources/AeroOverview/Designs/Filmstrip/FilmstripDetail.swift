import SwiftUI

struct FilmstripDetail: View {
    let context: OverviewDesignContext
    @ObservedObject var model: OverlayModel

    @State private var showingDestinations = false

    var body: some View {
        let width = context.screenSize.width
        let height = max(1, context.screenSize.height - context.topInset - context.bottomInset)
        let windows = model.detailWindows
        let selected = windows.first { $0.id == model.detail?.windowID }
        let workspaceID = model.detailWorkspace?.id ?? ""
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 12)
                header(workspaceID, windows: windows, selected: selected)
                    .padding(.horizontal, min(52, width * 0.04))
                if let message = model.message {
                    Text(message).font(.callout.weight(.medium))
                        .foregroundStyle(FilmstripInk.dark)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(FilmstripInk.mint, in: Capsule())
                        .frame(maxWidth: .infinity).padding(.top, 6)
                }
                Spacer(minLength: 12)
                if windows.isEmpty {
                    Button { context.open(.workspace(workspaceID)) } label: {
                        VStack(spacing: 12) {
                            Image(systemName: "macwindow").font(.system(size: 34, weight: .light))
                            Text("No windows in workspace \(workspaceID)").font(.title3)
                        }
                        .padding(24)
                    }
                    .buttonStyle(.plain).frame(maxWidth: .infinity)
                    .accessibilityLabel("Open empty workspace \(workspaceID)")
                } else {
                    FilmstripRail(items: windows, center: selected?.id ?? windows.first?.id,
                                  width: width, cardWidth: min(width * 0.43, height * 0.68, 900), aspect: 2.16) {
                        entry, size, side in
                        windowCard(entry, size: size, side: side, selected: entry.id == selected?.id && !model.scrubbing)
                    }
                }
                Spacer(minLength: 16)
                if let selected {
                    FilmstripActions(context: context, model: model, selected: selected, showingDestinations: $showingDestinations)
                        .frame(maxWidth: min(1480, width * 0.89))
                        .frame(maxWidth: .infinity)
                } else {
                    Button("Back and forth   Tab", action: context.backAndForth)
                        .buttonStyle(.bordered).frame(maxWidth: .infinity)
                }
                Spacer(minLength: 12)
                FilmstripFooter(context: context, hint: model.detail?.appBundleID == nil
                                ? "L2  ·  ← → windows  ·  tap to focus  ·  ↓ workspaces"
                                : "L2  ·  ← → app windows  ·  tap to focus  ·  ↓ workspaces")
            }
            .frame(minHeight: max(1, height - 16))
        }
        .scrollIndicators(.hidden)
        .padding(.top, context.topInset).padding(.bottom, context.bottomInset + 16)
        .foregroundStyle(.white)
        .background {
            LinearGradient(colors: [FilmstripInk.dark.opacity(0.93), FilmstripInk.panel.opacity(0.68),
                                    FilmstripInk.dark.opacity(0.88)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .contentShape(Rectangle()).onTapGesture(perform: context.close)
        }
        .environment(\.colorScheme, .dark)
    }

    private func header(_ workspace: String, windows: [WorkspaceWindow], selected: WorkspaceWindow?) -> some View {
        let groups = Dictionary(grouping: windows) { $0.window.bundleID ?? $0.window.appName }
        var seen: Set<String> = []
        let apps = windows.map(\.window).filter { seen.insert($0.bundleID ?? $0.appName).inserted }
        let selection = selected.map { $0.window.bundleID ?? $0.window.appName }
        return VStack(alignment: .leading, spacing: 9) {
            Text(model.detail?.appBundleID == nil ? "Workspace \(workspace)" : "\(apps.first?.appName ?? "App") across workspaces")
                .font(.system(size: 34, weight: .semibold)).tracking(-0.9)
            if !apps.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(apps) { app in
                            let key = app.bundleID ?? app.appName
                            HStack(spacing: 6) {
                                Image(nsImage: model.icon(for: app)).resizable().frame(width: 19, height: 19)
                                Text(app.appName)
                                Text("× \(groups[key]?.count ?? 0)").foregroundStyle(FilmstripInk.pale.opacity(0.85))
                            }
                            .font(.system(size: 14, weight: .medium))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(FilmstripInk.panel, in: Capsule())
                            .overlay { Capsule().strokeBorder(key == selection ? FilmstripInk.mint : .white.opacity(0.3)) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func windowCard(_ entry: WorkspaceWindow, size: CGSize, side: Int, selected: Bool) -> some View {
        let window = entry.window
        return VStack(spacing: 12) {
            Button { context.go(entry) } label: {
                FilmstripFrame(size: size, side: side, selected: selected) {
                    ZStack {
                        FilmstripInk.slate
                        FilmstripPreview(model: model, window: window, floatingBadge: window.isFloating)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .shadow(color: window.isFloating ? .black.opacity(0.4) : .clear, radius: 3, y: 3)
                            .padding(window.isFloating ? 6 : 0)
                            .offset(y: window.isFloating ? -3 : 0)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Focus \(window.appName), \(window.displayTitle)")
            .background {
                TransitionAnchor { context.geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id)) }
            }
            Button { context.go(entry) } label: {
                HStack(spacing: 8) {
                    Image(nsImage: model.icon(for: window)).resizable().frame(width: 22, height: 22)
                    Text(window.displayTitle).font(.system(size: 18, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("Workspace \(entry.workspace)").font(.system(size: 13, weight: .medium))
                        .fixedSize()
                }
            }
            .buttonStyle(.plain)
        }
        .frame(width: size.width)
        .help(window.displayTitle)
        .onDrag {
            showingDestinations = true
            return windowDragProvider(entry.id)
        } preview: {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48)
        }
    }
}

private struct FilmstripActions: View {
    let context: OverviewDesignContext
    @ObservedObject var model: OverlayModel
    let selected: WorkspaceWindow
    @Binding var showingDestinations: Bool

    var body: some View {
        let window = selected.window
        let columns = context.screenSize.width >= 1060 ? 4 : 2
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(nsImage: model.icon(for: window)).resizable().frame(width: 24, height: 24)
                Text(window.appName).font(.system(size: 19, weight: .semibold))
                if let bundle = window.bundleID {
                    Text(bundle).font(.system(size: 12, design: .monospaced)).foregroundStyle(FilmstripInk.pale)
                }
                Spacer()
                Text(window.layoutName + (window.isFullscreen == true ? " · Fullscreen" : ""))
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(.white.opacity(0.1), in: Capsule())
                    .overlay { Capsule().strokeBorder(FilmstripInk.mint.opacity(0.5)) }
            }
            .lineLimit(1)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: columns), spacing: 4) {
                actionRow("Focus window") { key("↵", "Focus window") { context.go(selected) } }
                actionRow("Move") { directions("⇧", action: AeroSpaceClient.WindowAction.move) }
                actionRow("Join") { directions("⌃", action: AeroSpaceClient.WindowAction.join) }
                actionRow("Send to workspace") {
                    key("⇧ key  …", "Choose a destination workspace") { showingDestinations.toggle() }
                }
                actionRow("Other monitor") { key("⇧Tab", "Send to other monitor") { context.act(.sendToOtherMonitor) } }
                actionRow("Tiles / accordion") {
                    key("/", "Tiles") { context.act(.tiles) }
                    key(",", "Accordion") { context.act(.accordion) }
                }
                actionRow("Float / tile") { key("F", "Float or tile") { context.act(.float) } }
                actionRow("Fullscreen") { key("⇧F", "Toggle fullscreen") { context.act(.fullscreen) } }
                actionRow("Resize") {
                    key("−", "Shrink") { context.act(.shrink) }
                    key("=", "Grow") { context.act(.grow) }
                }
                actionRow(model.closeConfirmation == window.id ? "Confirm close" : "Close window") {
                    key(model.closeConfirmation == window.id ? "⌫" : "⌫ ×2", "Close window") { context.act(.close) }
                }
                actionRow(model.detail?.appBundleID == nil ? "Cycle app windows" : "Workspace windows") {
                    key("A", "Toggle app windows", action: context.cycleApp).disabled(window.bundleID == nil)
                }
                actionRow("Back and forth") { key("Tab", "Back and forth", action: context.backAndForth) }
            }
            if showingDestinations {
                ForEach(model.snapshot?.monitors ?? []) { monitor in
                    HStack {
                        Label("Display \(monitor.screenIndex + 1)", systemImage: "display").font(.caption)
                        ScrollView(.horizontal) {
                            HStack(spacing: 4) {
                                ForEach(monitor.workspaces) {
                                    FilmstripWorkspaceKey(context: context, workspace: $0, selected: false, send: true)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
        }
        .onChange(of: selected.id) { showingDestinations = false }
        .padding(.horizontal, 18).padding(.vertical, 15)
        .background(FilmstripInk.panel.opacity(0.97), in: RoundedRectangle(cornerRadius: 17))
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(FilmstripInk.mint.opacity(0.44)) }
        .shadow(color: .black.opacity(0.17), radius: 9, y: 4)
    }

    private func actionRow(_ label: String, @ViewBuilder controls: () -> some View) -> some View {
        HStack(spacing: 3) {
            Text(label).font(.system(size: context.screenSize.width >= 1800 ? 17 : 14)).lineLimit(1)
            Spacer(minLength: 2)
            controls()
        }
        .frame(minHeight: context.screenSize.width >= 1800 ? 37 : 32)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.13)).frame(height: 1) }
    }

    private func key(_ legend: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(legend).font(.system(size: context.screenSize.width >= 1800 ? 14 : 12, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain).accessibilityLabel("\(label) (\(legend))").help("\(label) (\(legend))")
    }

    @ViewBuilder private func directions(_ modifier: String, action: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> some View {
        ForEach([CardDirection.left, .down, .up, .right], id: \.rawValue) { direction in
            let letter = switch direction { case .left: "H"; case .down: "J"; case .up: "K"; case .right: "L" }
            key(modifier + letter, (modifier == "⇧" ? "Move " : "Join ") + direction.rawValue) {
                context.act(action(direction))
            }
        }
    }
}
