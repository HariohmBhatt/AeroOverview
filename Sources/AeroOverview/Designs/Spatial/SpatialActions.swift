import AppKit
import SwiftUI

struct SpatialActionBar: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let displays: [SpatialDisplay]
    let selected: WorkspaceWindow
    @State private var presentedAction: SpatialAction?
    @State private var hoveredAction: SpatialAction?

    private var window: OverviewWindow { selected.window }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            identity
            grid(columns: context.screenSize.width >= 970 ? 4 : 2)
        }
        .padding(11)
        .background(SpatialPalette.well.opacity(0.85), in: RoundedRectangle(cornerRadius: 13))
        .modifier(SpatialOutline(radius: 13, selected: false, border: SpatialPalette.accent.opacity(0.22)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Window actions")
    }

    private var identity: some View {
        HStack(spacing: 8) {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(window.appName).font(.system(size: 15, weight: .semibold))
            if let bundleID = window.bundleID {
                Text(bundleID)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(SpatialPalette.muted)
            }
            Spacer()
            if window.isFullscreen == true {
                SpatialBadge(text: "Fullscreen", color: SpatialPalette.accent)
            }
            SpatialBadge(text: window.layoutName, color: window.isFloating ? SpatialPalette.floating : SpatialPalette.ink)
        }
        .lineLimit(1)
        .padding(.horizontal, 3)
    }

    private func grid(columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: columns), spacing: 5) {
            ForEach(SpatialAction.allCases) { action in
                control(action)
                    .onHover { inside in
                        if inside || hoveredAction == action {
                            hoveredAction = inside ? action : nil
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private func control(_ action: SpatialAction) -> some View {
        switch action {
        case .move, .join, .send, .layout, .resize:
            actionPopover(action)
        case .go:
            actionButton(action) { context.go(selected) }
        case .monitor:
            actionButton(action) { context.act(.sendToOtherMonitor) }
        case .float:
            actionButton(action) { context.act(.float) }
        case .fullscreen:
            actionButton(action) { context.act(.fullscreen) }
        case .close:
            actionButton(action) { context.act(.close) }
        case .cycle:
            actionButton(action, perform: context.cycleApp)
                .disabled(window.bundleID == nil)
        case .previous:
            actionButton(action, perform: context.backAndForth)
        }
    }

    private func actionButton(_ action: SpatialAction, perform: @escaping () -> Void) -> some View {
        Button(action: perform) { actionLabel(action) }
            .buttonStyle(.plain)
    }

    private func actionPopover(_ action: SpatialAction) -> some View {
        let isPresented = Binding(
            get: { presentedAction == action },
            set: { presented in
                if !presented && presentedAction == action { presentedAction = nil }
            }
        )
        return Button {
            presentedAction = action
        } label: {
            actionLabel(action, hasChoices: true)
        }
        .buttonStyle(.plain)
        .popover(isPresented: isPresented, arrowEdge: .bottom) {
            popoverChoices(action)
                .padding(10)
                .background(SpatialPalette.glass)
                .foregroundStyle(SpatialPalette.ink)
                .environment(\.colorScheme, .dark)
        }
    }

    @ViewBuilder
    private func popoverChoices(_ action: SpatialAction) -> some View {
        switch action {
        case .move:
            directions(modifier: "⇧", makeAction: AeroSpaceClient.WindowAction.move)
        case .join:
            directions(modifier: "⌃", makeAction: AeroSpaceClient.WindowAction.join)
        case .send:
            sendChoices
        case .layout:
            VStack(spacing: 4) {
                choice("Tiles", key: "/", action: .tiles)
                choice("Accordion", key: ",", action: .accordion)
            }
            .frame(width: 150)
        case .resize:
            VStack(spacing: 4) {
                choice("Smaller", key: "−", action: .shrink)
                choice("Larger", key: "=", action: .grow)
            }
            .frame(width: 150)
        default:
            EmptyView()
        }
    }

    private var sendChoices: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return ViewThatFits(in: .vertical) {
            sendGroups(columns)
            ScrollView { sendGroups(columns) }
        }
        .frame(width: 294)
        .frame(maxHeight: 270)
        .accessibilityLabel("Send to workspace")
    }

    private func sendGroups(_ columns: [GridItem]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(model.snapshot?.monitors ?? []) { monitor in
                Text(SpatialDisplay.name(for: monitor.screenIndex, displays: displays, context: context))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SpatialPalette.muted)
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(monitor.workspaces) { workspace in
                        Button {
                            performChoice(.send(workspace.id))
                        } label: {
                            Text(workspace.id).font(.system(size: 12, weight: .semibold))
                                .lineLimit(1).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SpatialChipStyle())
                        .disabled(workspace.id == selected.workspace)
                        .accessibilityLabel("Send to workspace \(workspace.id)")
                    }
                }
            }
        }
    }

    private func directions(modifier: String,
                            makeAction: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> some View {
        VStack(spacing: 4) {
            choice("Left", key: "\(modifier)H", action: makeAction(.left))
            choice("Down", key: "\(modifier)J", action: makeAction(.down))
            choice("Up", key: "\(modifier)K", action: makeAction(.up))
            choice("Right", key: "\(modifier)L", action: makeAction(.right))
        }
        .frame(width: 136)
    }

    private func choice(_ label: String, key: String, action: AeroSpaceClient.WindowAction) -> some View {
        Button {
            performChoice(action)
        } label: {
            HStack {
                Text(label).font(.system(size: 12, weight: .medium))
                Spacer()
                SpatialKey(text: key, size: 11)
            }
        }
        .buttonStyle(SpatialChipStyle())
    }

    private func performChoice(_ action: AeroSpaceClient.WindowAction) {
        presentedAction = nil
        context.act(action)
    }

    private func actionLabel(_ action: SpatialAction, hasChoices: Bool = false) -> some View {
        let confirming = action == .close && model.closeConfirmation == window.id
        let filtering = action == .cycle && model.detail?.appBundleID != nil
        let name = confirming ? "Confirm close" : filtering ? "All workspace windows" : action.title
        let highlighted = action == .go || confirming || filtering || action == hoveredAction || action == presentedAction
        return HStack(spacing: 5) {
            Text(name).font(.system(size: 12, weight: .medium)).lineLimit(1)
            if hasChoices {
                Image(systemName: "chevron.down").font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(SpatialPalette.muted)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 2)
            SpatialKey(text: action.keys, size: 11)
        }
        .padding(.horizontal, 7)
        .frame(height: 31)
        .foregroundStyle(confirming ? SpatialPalette.floating : SpatialPalette.ink)
        .background((confirming ? SpatialPalette.floating : SpatialPalette.accent)
            .opacity(highlighted ? 0.16 : 0.055),
                    in: RoundedRectangle(cornerRadius: 6))
        .modifier(SpatialOutline(radius: 6, selected: false, border: SpatialPalette.edge.opacity(0.13)))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private enum SpatialAction: CaseIterable, Identifiable {
    case go, move, join, send, monitor, layout, float, fullscreen, resize, close, cycle, previous

    var id: Self { self }

    var title: String {
        switch self {
        case .go: "Focus window"
        case .move: "Move in layout"
        case .join: "Join with neighbour"
        case .send: "Send to workspace"
        case .monitor: "Send to other monitor"
        case .layout: "Tiles or accordion"
        case .float: "Float or tile"
        case .fullscreen: "Fullscreen"
        case .resize: "Resize"
        case .close: "Close window (press twice)"
        case .cycle: "This app’s windows"
        case .previous: "Back-and-forth"
        }
    }

    var keys: String {
        switch self {
        case .go: "↵ · 4F tap"
        case .move: "⇧ H J K L"
        case .join: "⌃ H J K L"
        case .send: "⇧ + workspace key"
        case .monitor: "⇧ Tab"
        case .layout: "/   ,"
        case .float: "F"
        case .fullscreen: "⇧ F"
        case .resize: "−   ="
        case .close: "⌫"
        case .cycle: "A · ← →"
        case .previous: "Tab"
        }
    }
}

struct SpatialDestinations: View {
    let model: OverlayModel
    let context: OverviewDesignContext
    let displays: [SpatialDisplay]
    let selected: WorkspaceWindow

    var body: some View {
        HStack(spacing: 10) {
            Text("Send to")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SpatialPalette.muted)
                .fixedSize()
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(model.snapshot?.monitors ?? []) { monitor in
                        HStack(spacing: 4) {
                            let name = SpatialDisplay.name(for: monitor.screenIndex, displays: displays, context: context)
                            Text(name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(SpatialPalette.muted)
                                .lineLimit(1)
                                .help(name)
                                .padding(.trailing, 3)
                            ForEach(monitor.workspaces) { workspace in
                                SpatialDestination(model: model, context: context, workspace: workspace,
                                                   source: selected.workspace)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct SpatialDestination: View {
    let model: OverlayModel
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let source: String
    @State private var dropTarget = false

    var body: some View {
        let isSource = workspace.id == source
        return Button {
            context.act(.send(workspace.id))
        } label: {
            Text(workspace.id)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 5)
                .frame(minWidth: 27, minHeight: 28)
                .background(SpatialPalette.edge.opacity(isSource ? 0.21 : 0.09), in: RoundedRectangle(cornerRadius: 5))
                .overlay(alignment: .bottomTrailing) {
                    if !workspace.windows.isEmpty {
                        Circle().fill(SpatialPalette.accent.opacity(0.74))
                            .frame(width: 4, height: 4)
                            .padding(3)
                    }
                }
                .modifier(SpatialOutline(radius: 5, selected: dropTarget))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSource)
        .accessibilityLabel(isSource ? "Current workspace \(workspace.id)" : "Send to workspace \(workspace.id)")
        .help("Workspace \(workspace.id) · \(workspace.windows.count) windows")
        .onDrop(of: [windowDragType], isTargeted: $dropTarget) { providers in
            receiveWindowDrop(providers, model: model) { context.move($0, workspace.id) }
        }
    }
}
