import AppKit
import SwiftUI

struct BlueprintActionBar: View {
    let context: OverviewDesignContext
    let selected: WorkspaceWindow
    let sameApp: Bool
    let confirmationArmed: Bool

    @State private var hoveredCommand: String?
    @State private var lastCommand: String?
    @State private var presentedMenu: ActionMenu?

    private enum ActionMenu {
        case move, join, send
    }

    var body: some View {
        VStack(spacing: 0) {
            metadata
            ViewThatFits(in: .horizontal) {
                actions()
                ScrollView(.horizontal) { actions() }
                    .scrollIndicators(.automatic)
            }
            .padding(7)
        }
        .background(BlueprintInk.panel)
        .overlay { BlueprintInk.frame(BlueprintInk.line.opacity(0.42)) }
    }

    private var metadata: some View {
        let window = selected.window
        return HStack(spacing: 9) {
            Image(nsImage: context.model.icon(for: window)).resizable().frame(width: 18, height: 18)
            Text(window.appName).fontWeight(.semibold).foregroundStyle(BlueprintInk.text)
            if let bundle = window.bundleID {
                Text(bundle).foregroundStyle(BlueprintInk.muted).truncationMode(.middle)
            }
            BlueprintBadge(title: window.layoutName, color: window.isFloating ? BlueprintInk.amber : BlueprintInk.cyan)
            if window.isFullscreen == true { BlueprintBadge(title: "FULLSCREEN", color: BlueprintInk.amber) }
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Text("$").foregroundStyle(BlueprintInk.mint).accessibilityHidden(true)
                Text(hoveredCommand ?? lastCommand ?? command(.focus(workspace: selected.workspace, window: selected.id)))
                    .foregroundStyle(BlueprintInk.selection)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 8)
            .frame(height: 23)
            .background(BlueprintInk.strip)
            .overlay { BlueprintInk.frame(BlueprintInk.selection.opacity(0.32), radius: 3) }
        }
        .font(BlueprintInk.mono(11))
        .lineLimit(1)
        .padding(.horizontal, 11)
        .frame(height: 37)
        .background(BlueprintInk.deep)
        .overlay(alignment: .bottom) { BlueprintInk.line.opacity(0.23).frame(height: 1) }
    }

    private func actions() -> some View {
        HStack(spacing: 6) {
            focusButton
            directionMenu(.move, title: "Move", modifier: "⇧", action: AeroSpaceClient.WindowAction.move)
            directionMenu(.join, title: "Join", modifier: "⌃", action: AeroSpaceClient.WindowAction.join)
            sendMenu
            windowAction("Other monitor", key: "⇧Tab", action: .sendToOtherMonitor)
            windowAction("Tiles", key: "/", action: .tiles)
            windowAction("Accordion", key: ",", action: .accordion)
            windowAction("Float / tile", key: "F", action: .float)
            windowAction("Fullscreen", key: "⇧F", action: .fullscreen)
            windowAction("Smaller", key: "−", action: .shrink)
            windowAction("Larger", key: "=", action: .grow)
            windowAction(confirmationArmed ? "Confirm close" : "Close", key: "⌫", action: .close,
                         color: confirmationArmed ? BlueprintInk.rose : BlueprintInk.cyan)
            Button(action: context.cycleApp) {
                BlueprintActionKey(title: sameApp ? "All windows" : "Same app", key: "A",
                                   color: sameApp ? BlueprintInk.selection : BlueprintInk.cyan)
            }
            .buttonStyle(.plain)
            .disabled(selected.window.bundleID == nil)
            .accessibilityLabel(sameApp ? "Show all workspace windows, A" : "Cycle app windows, A")
            Button(action: context.backAndForth) {
                BlueprintActionKey(title: "Back and forth", key: "Tab")
            }
            .buttonStyle(.plain)
            .onHover { hover($0, command: command(.backAndForth)) }
            .accessibilityLabel("Workspace back and forth, Tab")
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity)
    }

    private var focusButton: some View {
        let cli = command(.focus(workspace: selected.workspace, window: selected.id))
        return Button { context.go(selected) } label: {
            BlueprintActionKey(title: "Go", key: "↵", color: BlueprintInk.selection)
        }
        .buttonStyle(.plain)
        .onHover { hover($0, command: cli) }
        .accessibilityLabel("Go to selected window, Return")
    }

    private func windowAction(_ title: String, key: String, action: AeroSpaceClient.WindowAction,
                              color: Color = BlueprintInk.cyan) -> some View {
        let cli = command(.window(selected.id, action))
        return Button { run(action) } label: {
            BlueprintActionKey(title: title, key: key, color: color)
        }
        .buttonStyle(.plain)
        .onHover { hover($0, command: cli) }
        .accessibilityLabel("\(title), \(key)")
    }

    private func directionMenu(_ menu: ActionMenu, title: String, modifier: String,
                               action: @escaping (CardDirection) -> AeroSpaceClient.WindowAction) -> some View {
        let options: [(CardDirection, String)] = [(.left, "H"), (.down, "J"), (.up, "K"), (.right, "L")]
        return actionMenu(menu, title: title, key: modifier + "HJKL") {
            VStack(spacing: 4) {
                ForEach(options, id: \.0) { option in
                    menuChoice(option.0.rawValue.capitalized, key: modifier + option.1, action: action(option.0))
                }
            }
            .padding(7)
            .frame(width: 164)
        }
        .accessibilityLabel("\(title) left, down, up or right, \(modifier)HJKL")
    }

    private var sendMenu: some View {
        actionMenu(.send, title: "Send", key: "⇧ WS") {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(context.model.snapshot?.monitors ?? []) { monitor in
                        Text("MONITOR \(monitor.id)")
                            .font(BlueprintInk.mono(10, .semibold)).foregroundStyle(BlueprintInk.cyan)
                        ForEach(monitor.workspaces) { workspace in
                            menuChoice("Workspace " + workspace.id, action: .send(workspace.id))
                                .disabled(workspace.id == selected.workspace)
                        }
                    }
                }
                .padding(8)
            }
            .frame(width: 190, height: 320)
        }
        .accessibilityLabel("Send selected window to a workspace, Shift and workspace key")
    }

    private func actionMenu<Content: View>(_ menu: ActionMenu, title: String, key: String,
                                          @ViewBuilder content: @escaping () -> Content) -> some View {
        Button {
            presentedMenu = menu
        } label: {
            BlueprintActionKey(title: title, key: key, menu: true)
        }
        .buttonStyle(.plain)
        .popover(isPresented: Binding(
            get: { presentedMenu == menu },
            set: { if !$0 && presentedMenu == menu { presentedMenu = nil } }
        ), arrowEdge: .bottom) {
            content().background(BlueprintInk.panel)
                .environment(\.colorScheme, .dark)
        }
    }

    private func menuChoice(_ title: String, key: String? = nil, action: AeroSpaceClient.WindowAction) -> some View {
        Button { run(action) } label: {
            HStack {
                Text(title).foregroundStyle(BlueprintInk.text)
                Spacer()
                if let key { BlueprintBadge(title: key) }
            }
            .font(BlueprintInk.mono(11))
            .padding(.horizontal, 7)
            .frame(height: 25)
            .background(BlueprintInk.strip)
            .overlay { BlueprintInk.frame() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(command(.window(selected.id, action)))
    }

    private func run(_ action: AeroSpaceClient.WindowAction) {
        presentedMenu = nil
        if action != .close || confirmationArmed {
            lastCommand = command(.window(selected.id, action))
        }
        context.act(action)
    }

    private func hover(_ hovering: Bool, command: String) {
        if hovering {
            hoveredCommand = command
        } else if hoveredCommand == command {
            hoveredCommand = nil
        }
    }

    private func command(_ action: AeroSpaceClient.Action) -> String {
        action.commands.map { arguments in
            "aerospace " + arguments.map { word in
                if word.allSatisfy({ $0.isLetter || $0.isNumber || "-_+./".contains($0) }), !word.isEmpty {
                    return word
                }
                return "'" + word.replacingOccurrences(of: "'", with: "'\\''") + "'"
            }.joined(separator: " ")
        }.joined(separator: " && ")
    }
}

private struct BlueprintActionKey: View {
    let title: String
    let key: String
    var color = BlueprintInk.cyan
    var menu = false

    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        VStack(spacing: 3) {
            BlueprintBadge(title: key, color: color)
            HStack(spacing: 4) {
                Text(title)
                if menu {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            .font(BlueprintInk.mono(10))
            .foregroundStyle(hovered ? BlueprintInk.text : BlueprintInk.muted)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 52, minHeight: 47)
        .background(hovered ? BlueprintInk.line.opacity(0.23) : BlueprintInk.strip)
        .overlay { BlueprintInk.frame(color.opacity(hovered ? 0.78 : 0.31), radius: 3) }
        .contentShape(Rectangle())
        .opacity(enabled ? 1 : 0.50)
        .onHover { hovered = $0 }
    }
}
