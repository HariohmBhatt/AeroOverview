import AppKit
import SwiftUI

struct WorkspaceDetailView: View {
    @ObservedObject var model: OverlayModel
    let geometry: TransitionGeometry
    let topInset: CGFloat
    let bottomInset: CGFloat
    let go: (WorkspaceWindow) -> Void
    let act: (AeroSpaceClient.WindowAction) -> Void
    let cycleApp: () -> Void
    let backAndForth: () -> Void
    let close: () -> Void
    let move: (UInt32, String) -> Void

    static func surfaceFrame(in size: CGSize, topInset: CGFloat, bottomInset: CGFloat) -> CGRect {
        let width = OverviewLayout.contentWidth(screenWidth: size.width)
        let height = max(1, size.height - topInset - bottomInset - 62)
        return CGRect(x: (size.width - width) / 2, y: bottomInset + 46, width: width, height: height)
    }

    var body: some View {
        GeometryReader { bounds in
            if let workspace = model.detailWorkspace {
                let windows = model.detailWindows
                let surface = Self.surfaceFrame(in: bounds.size, topInset: topInset, bottomInset: bottomInset)
                VStack(alignment: .leading, spacing: 12) {
                    header(workspace, windows: windows)
                    GeometryReader { area in
                        windowLayout(windows, workspace: workspace, size: area.size)
                    }
                    if let selected = windows.first(where: { $0.id == model.detail?.windowID }) {
                        actionBar(for: selected)
                        dropTargets()
                    }
                }
                .padding(18)
                .frame(width: surface.width, height: surface.height)
                .background(.black.opacity(0.84), in: RoundedRectangle(cornerRadius: 15))
                .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.19)) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, topInset + 16)
                .overlay(alignment: .top) {
                    Text("L2  Windows  ·  ← → Select  ·  Tap to go  ·  ↓ Workspaces")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 13).padding(.vertical, 7)
                        .background(.black.opacity(0.72), in: Capsule())
                        .padding(.top, topInset + surface.height + 24)
                        .allowsHitTesting(false)
                }
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private func header(_ workspace: OverviewWorkspace, windows: [WorkspaceWindow]) -> some View {
        let groups = Dictionary(grouping: windows, by: { $0.window.bundleID ?? $0.window.appName })
        var seen = Set<String>()
        let apps = windows.filter { seen.insert($0.window.bundleID ?? $0.window.appName).inserted }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.detail?.appBundleID == nil ? "Workspace \(workspace.id)" : "Windows for \(windows.first?.window.appName ?? "app")")
                    .font(.system(size: 23, weight: .semibold))
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }
                    .accessibilityLabel("Close overview")
            }
            if !apps.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 8) {
                        ForEach(apps) { entry in
                            let window = entry.window
                            let count = groups[window.bundleID ?? window.appName]?.count ?? 1
                            HStack(spacing: 5) {
                                Image(nsImage: model.icon(for: window)).resizable().frame(width: 17, height: 17)
                                Text("\(window.appName) · \(count)").lineLimit(1)
                            }
                            .font(.system(size: 12))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.white.opacity(0.1), in: Capsule())
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(.orange)
            }
        }
    }

    private func windowLayout(_ windows: [WorkspaceWindow], workspace: OverviewWorkspace, size: CGSize) -> some View {
        let useDesktop = workspace.isVisible && model.detail?.appBundleID == nil
        let layout = DetailLayout(windows: windows, size: size, desktopFrames: useDesktop ? model.desktopFrames : [:])
        return ZStack(alignment: .topLeading) {
            if windows.isEmpty {
                Text("No windows in this workspace")
                    .foregroundStyle(.secondary)
                    .frame(width: size.width, height: size.height)
            }
            ForEach(windows) { entry in
                if let frame = layout.frames[entry.id] {
                    let selected = model.detail?.windowID == entry.id
                    windowCard(entry, selected: selected)
                        .frame(width: frame.width, height: frame.height)
                        .background {
                            TransitionAnchor { geometry.detailWindows.setObject($0, forKey: NSNumber(value: entry.id)) }
                        }
                        .position(x: frame.midX, y: frame.midY)
                        .zIndex((entry.window.isFloating ? 2 : 0) + (selected ? 1 : 0))
                }
            }
        }
    }

    private func windowCard(_ entry: WorkspaceWindow, selected: Bool) -> some View {
        let window = entry.window
        let shape = RoundedRectangle(cornerRadius: 8)
        return Button { go(entry) } label: {
            VStack(spacing: 0) {
                ZStack {
                    Color(white: 0.13)
                    if let thumbnail = model.thumbnail(for: window.id) {
                        Image(decorative: thumbnail, scale: 1).resizable().scaledToFit()
                    } else {
                        Image(nsImage: model.icon(for: window)).resizable().frame(width: 52, height: 52)
                    }
                }
                HStack(spacing: 6) {
                    Image(nsImage: model.icon(for: window)).resizable().frame(width: 15, height: 15)
                    Text(window.displayTitle).lineLimit(1)
                    Spacer(minLength: 0)
                    if model.detail?.appBundleID != nil { Text(entry.workspace).foregroundStyle(.secondary) }
                    if window.isFloating { Text("Floating").foregroundStyle(selectionColor) }
                }
                .font(.system(size: 12))
                .padding(.horizontal, 8)
                .frame(height: 25)
                .background(Color(white: 0.17))
            }
            .clipShape(shape)
            .contentShape(shape)
            .overlay {
                shape.strokeBorder(selected && !model.scrubbing ? selectionColor : .white.opacity(0.25),
                                   lineWidth: selected && !model.scrubbing ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(window.appName), \(window.displayTitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(window.displayTitle)
        .onDrag { windowDragProvider(window.id) } preview: {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48)
        }
    }

    private func actionBar(for selected: WorkspaceWindow) -> some View {
        let window = selected.window
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(nsImage: model.icon(for: window)).resizable().frame(width: 17, height: 17)
                Text(window.appName).fontWeight(.semibold)
                if let bundle = window.bundleID { Text(bundle).foregroundStyle(.secondary) }
                Text(window.layoutName).foregroundStyle(selectionColor)
                if window.isFullscreen == true { Text("Fullscreen").foregroundStyle(selectionColor) }
            }
            .lineLimit(1)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    directionMenu("Move", modifier: "⇧", action: AeroSpaceClient.WindowAction.move)
                    directionMenu("Join", modifier: "⌃", action: AeroSpaceClient.WindowAction.join)
                    Button("Go ↵") { go(selected) }
                    Button("Other monitor ⇧Tab") { act(.sendToOtherMonitor) }
                    Button("Tiles /") { act(.tiles) }
                    Button("Accordion ,") { act(.accordion) }
                    Button("Float F") { act(.float) }
                    Button("Fullscreen ⇧F") { act(.fullscreen) }
                    Button("Smaller −") { act(.shrink) }
                    Button("Larger =") { act(.grow) }
                    Button(model.closeConfirmation == window.id ? "Confirm close ⌫" : "Close ⌫") { act(.close) }
                    Button(model.detail?.appBundleID == nil ? "App windows A" : "All workspace windows A", action: cycleApp)
                        .disabled(window.bundleID == nil)
                    Button("Back-and-forth Tab", action: backAndForth)
                }
                .buttonStyle(.bordered)
            }
            .scrollIndicators(.hidden)
        }
        .font(.system(size: 12))
    }

    private func directionMenu(_ title: String, modifier: String,
                               action: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> some View {
        Menu(title) {
            Button("Left \(modifier)H") { act(action(.left)) }
            Button("Down \(modifier)J") { act(action(.down)) }
            Button("Up \(modifier)K") { act(action(.up)) }
            Button("Right \(modifier)L") { act(action(.right)) }
        }
        .fixedSize()
    }

    private func dropTargets() -> some View {
        let workspaces = model.snapshot?.workspaces ?? []
        return HStack(spacing: 8) {
            Text("Send to workspace").font(.system(size: 12)).foregroundStyle(.secondary)
            Menu("Send") {
                ForEach(workspaces) { workspace in
                    Button(workspace.id) { act(.send(workspace.id)) }
                }
            }
            .fixedSize()
            .help("Send with Shift and a workspace key, or drag a window onto a workspace card")
            ScrollView(.horizontal) {
                LazyHStack(spacing: 5) {
                    ForEach(workspaces) { workspace in
                        WorkspaceCard(model: model, geometry: geometry, workspace: workspace,
                                      width: max(42, CGFloat(workspace.id.count) * 9 + 24), height: 32, expanded: false,
                                      open: { _ in }, move: move, dropOnly: true)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}
