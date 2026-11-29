import AppKit
import SwiftUI

@MainActor
final class OverlayModel: ObservableObject {
    @Published var snapshot: WorkspaceSnapshot?
    @Published var selection: String?
    @Published var detail: DetailSelection?
    @Published var scrubScroll: String?
    @Published var scrubbing = false
    @Published var closeConfirmation: UInt32?
    @Published private(set) var desktopFrames: [UInt32: DesktopWindow] = [:]
    @Published var message: String?
    var session: UUID?
    private var lastVisibleOrder: [String: [UInt32]] = [:]

    private let thumbnails = NSCache<NSNumber, CGImage>()
    private let icons = NSCache<NSString, NSImage>()

    init() {
        thumbnails.totalCostLimit = 48 * 1024 * 1024
        thumbnails.countLimit = 128
        icons.countLimit = 128
    }

    var detailWorkspace: OverviewWorkspace? {
        snapshot?.workspaces.first { $0.id == detail?.workspace }
    }

    var detailWindows: [WorkspaceWindow] {
        guard let detail else { return [] }
        if let bundleID = detail.appBundleID {
            return (snapshot?.workspaces ?? []).flatMap { workspace in
                orderedWindows(in: workspace).filter { $0.bundleID == bundleID }
                    .map { WorkspaceWindow(workspace: workspace.id, window: $0) }
            }
        }
        guard let workspace = detailWorkspace else { return [] }
        return orderedWindows(in: workspace).map { WorkspaceWindow(workspace: detail.workspace, window: $0) }
    }

    func updateDesktopFrames(_ frames: [UInt32: DesktopWindow], for snapshot: WorkspaceSnapshot) {
        lastVisibleOrder = lastVisibleOrder.filter { id, _ in snapshot.workspaces.contains { $0.id == id } }
        for workspace in snapshot.workspaces where workspace.isVisible {
            let order = workspace.windows.compactMap { window in
                frames[window.id].map { (window.id, $0.bounds) }
            }.sorted { lhs, rhs in
                (lhs.1.minY.rounded(), lhs.1.minX.rounded(), lhs.0) <
                (rhs.1.minY.rounded(), rhs.1.minX.rounded(), rhs.0)
            }.map(\.0)
            if !order.isEmpty { lastVisibleOrder[workspace.id] = order }
        }
        if desktopFrames != frames { desktopFrames = frames }
    }

    private func orderedWindows(in workspace: OverviewWorkspace) -> [OverviewWindow] {
        guard let order = lastVisibleOrder[workspace.id] else { return workspace.windows }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
        return workspace.windows.sorted { rank[$0.id, default: Int.max] < rank[$1.id, default: Int.max] }
    }

    func thumbnail(for id: UInt32) -> CGImage? {
        thumbnails.object(forKey: NSNumber(value: id))
    }

    func updateThumbnail(_ image: CGImage?, for id: UInt32) {
        let key = NSNumber(value: id)
        if let image {
            objectWillChange.send()
            thumbnails.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        } else if thumbnails.object(forKey: key) != nil {
            objectWillChange.send()
            thumbnails.removeObject(forKey: key)
        }
    }

    func removeThumbnails() {
        objectWillChange.send()
        thumbnails.removeAllObjects()
    }

    func icon(for window: OverviewWindow) -> NSImage {
        let key = (window.bundleID ?? window.appName) as NSString
        if let image = icons.object(forKey: key) { return image }
        let image: NSImage
        if let bundleID = window.bundleID,
           let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
           let icon = app.icon {
            image = icon
        } else if let bundleID = window.bundleID,
                  let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else {
            image = NSWorkspace.shared.runningApplications.first { $0.localizedName == window.appName }?.icon
                ?? NSWorkspace.shared.icon(for: .application)
        }
        icons.setObject(image, forKey: key)
        return image
    }

    func layout(screenIndex: Int, screenWidth: CGFloat) -> OverviewLayout {
        let monitor = snapshot?.monitors.first { $0.screenIndex == screenIndex }
        let width = OverviewLayout.contentWidth(screenWidth: screenWidth)
        return OverviewLayout(width: width, workspaces: monitor?.workspaces ?? [])
    }
}

let selectionColor = Color(red: 0.51, green: 0.75, blue: 1)
let windowDragType = "local.aerooverview.window-id"
private let windowDragPrefix = UUID().uuidString + ":"

struct OverlayView: View {
    @ObservedObject var model: OverlayModel
    let geometry: TransitionGeometry
    let screenIndex: Int
    let screenName: String
    let screenWidth: CGFloat
    let topInset: CGFloat
    let bottomInset: CGFloat
    let close: () -> Void
    let open: (AeroSpaceClient.Action) -> Void
    let move: (UInt32, String) -> Void

    var body: some View {
        let layout = model.layout(screenIndex: screenIndex, screenWidth: screenWidth)
        GeometryReader { bounds in
            ScrollViewReader { reader in
                ScrollView {
                    content(layout)
                        .frame(width: layout.width)
                        .padding(.vertical, 28)
                        .frame(minHeight: max(0, bounds.size.height - topInset - bottomInset))
                        .frame(maxWidth: .infinity)
                        .background { backdropHitArea }
                }
                .scrollIndicators(.hidden)
                .padding(.top, topInset)
                .padding(.bottom, bottomInset)
                .onChange(of: model.selection, initial: true) { previous, selection in
                    guard let selection, !model.scrubbing || previous == selection else { return }
                    reader.scrollTo(selection)
                }
                .onChange(of: model.scrubScroll, initial: true) { _, selection in
                    guard let selection else { return }
                    reader.scrollTo(selection)
                }
            }
        }
        .background { backdropHitArea }
        .overlay(alignment: .bottom) {
            Text("L1  Workspaces  ·  ← → Select  ·  Tap to go  ·  ↓ Close")
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 13).padding(.vertical, 7)
                .background(.black.opacity(0.72), in: Capsule())
                .padding(.bottom, bottomInset + 12)
                .allowsHitTesting(false)
        }
        .environment(\.colorScheme, .dark)
    }

    private var backdropHitArea: some View {
        Color.clear.contentShape(Rectangle()).onTapGesture(perform: close).accessibilityHidden(true)
    }

    private func content(_ layout: OverviewLayout) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Workspaces").font(.system(size: 31, weight: .semibold))
                Text(screenName).font(.system(size: 14)).foregroundStyle(.secondary)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close overview")
            }
            .background { TransitionAnchor { geometry.header = $0 } }

            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(Color.orange).textSelection(.enabled)
            }

            if layout.activeRows.isEmpty && layout.emptyRows.isEmpty {
                Text(model.snapshot == nil && model.message == nil ? "Loading workspaces…" : "No workspaces on this display")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 18)
            }

            rows(layout.activeRows, expanded: true, gap: 14)
            rows(layout.emptyRows, expanded: false, gap: 9)

        }
        .padding(.bottom, 26)
    }

    @ViewBuilder
    private func rows(_ rows: [OverviewLayout.Row], expanded: Bool, gap: CGFloat) -> some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: gap) {
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    HStack(spacing: row.gap) {
                        ForEach(row.workspaces) { workspace in
                            HostedWorkspaceCard(geometry: geometry, workspaceID: workspace.id) {
                                WorkspaceCard(
                                    model: model, geometry: geometry, workspace: workspace,
                                    width: row.width, height: row.height, expanded: expanded, open: open, move: move
                                )
                            }
                            .frame(width: row.width, height: row.height)
                            .id(workspace.id)
                        }
                    }
                }
            }
        }
    }
}

struct HostedWorkspaceCard<Content: View>: NSViewRepresentable {
    let geometry: TransitionGeometry
    let workspaceID: String
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let view = NSHostingView(rootView: content())
        view.sizingOptions = []
        view.wantsLayer = true
        geometry.cards.setObject(view, forKey: workspaceID as NSString)
        return view
    }

    func updateNSView(_ view: NSHostingView<Content>, context: Context) {
        view.rootView = content()
        geometry.cards.setObject(view, forKey: workspaceID as NSString)
    }
}

struct WorkspaceCard: View {
    @ObservedObject var model: OverlayModel
    let geometry: TransitionGeometry
    let workspace: OverviewWorkspace
    let width: CGFloat
    let height: CGFloat
    let expanded: Bool
    let open: (AeroSpaceClient.Action) -> Void
    let move: (UInt32, String) -> Void
    var dropOnly = false

    @State private var dropTarget = false
    @State private var hovered = false

    var body: some View {
        let selected = !dropOnly && !model.scrubbing && model.selection == workspace.id
        let outline = RoundedRectangle(cornerRadius: expanded ? 15 : 10)
        ZStack(alignment: .topLeading) {
            Button {
                open(.workspace(workspace.id))
            } label: {
                outline.fill(.white.opacity(hovered ? 0.14 : expanded ? 0.09 : 0.055))
                    .contentShape(outline)
            }
            .buttonStyle(.plain)
            .disabled(dropOnly)
            .accessibilityLabel(dropOnly ? "Drop on workspace \(workspace.id)" : "Open workspace \(workspace.id)")
            .accessibilityValue(workspace.isFocused ? "Focused" : workspace.isVisible ? "Visible" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])

            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    header
                        .frame(height: 20)
                        .allowsHitTesting(false)
                    previews
                }
                .padding(WindowTileLayout.cardPadding)
            } else {
                header
                    .frame(height: height)
                    .padding(.horizontal, WindowTileLayout.cardPadding)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        .overlay {
            outline.strokeBorder(
                dropTarget || selected ? selectionColor : workspace.isVisible ? selectionColor.opacity(0.46) : .white.opacity(0.13),
                lineWidth: selected || dropTarget ? 2 : 1
            )
            .allowsHitTesting(false)
        }
        .onHover { hovered = $0 }
        .onDrop(of: [windowDragType], isTargeted: $dropTarget) { providers in
            receiveWindowDrop(providers, model: model) { move($0, workspace.id) }
        }
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 7) {
            Text(workspace.id)
                .font(.system(size: expanded ? 17 : 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(expanded || workspace.isVisible ? .white : .secondary)
                .lineLimit(1)
            if workspace.isVisible {
                Circle()
                    .fill(workspace.isFocused ? selectionColor : selectionColor.opacity(0.6))
                    .frame(width: 6, height: 6)
                if expanded {
                    Text(workspace.isFocused ? "Focused" : "Visible")
                        .font(.system(size: 12))
                        .foregroundStyle(selectionColor)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private var previews: some View {
        let areaHeight = height - WindowTileLayout.cardOverhead
        let layout = WindowTileLayout(count: workspace.windows.count, cardWidth: width, cardHeight: height)
        let columns = Array(repeating: GridItem(.fixed(layout.size.width), spacing: WindowTileLayout.gap,
                                               alignment: .topLeading), count: layout.columns)
        let grid = LazyVGrid(columns: columns, alignment: .leading, spacing: WindowTileLayout.gap) {
            ForEach(workspace.windows) { window in
                thumbnail(window, layout: layout)
            }
        }
        let rowCount = (workspace.windows.count + layout.columns - 1) / layout.columns
        let requiredHeight = CGFloat(rowCount) * layout.size.height + CGFloat(rowCount - 1) * WindowTileLayout.gap
        return Group {
            if requiredHeight > areaHeight + 1 {
                ScrollView { grid }.scrollIndicators(.automatic).frame(height: areaHeight)
            } else {
                grid
            }
        }
    }

    private func thumbnail(_ window: OverviewWindow, layout: WindowTileLayout) -> some View {
        Button {
            open(.focus(workspace: workspace.id, window: window.id))
        } label: {
            VStack(spacing: 0) {
                ZStack {
                    Color.black.opacity(0.28)
                    if let thumbnail = model.thumbnail(for: window.id) {
                        Image(decorative: thumbnail, scale: 1)
                            .resizable()
                            .scaledToFit()
                            .frame(width: layout.previewSize.width, height: layout.previewSize.height)
                    } else {
                        let iconSize = min(66, layout.previewSize.height * 0.75)
                        Image(nsImage: model.icon(for: window)).resizable()
                            .frame(width: iconSize, height: iconSize)
                    }
                }
                .frame(width: layout.previewSize.width, height: layout.previewSize.height)
                .background {
                    TransitionAnchor { geometry.previews.setObject($0, forKey: NSNumber(value: window.id)) }
                }
                HStack(spacing: 6) {
                    Image(nsImage: model.icon(for: window))
                        .resizable()
                        .frame(width: 14, height: 14)
                    Text(window.displayTitle)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 7)
                .frame(height: WindowTileLayout.captionHeight)
                .background(.black.opacity(0.42))
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(window.appName), \(window.displayTitle)")
        .help(window.displayTitle)
        .onDrag {
            windowDragProvider(window.id)
        } preview: {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48)
        }
    }

}

@MainActor
func receiveWindowDrop(_ providers: [NSItemProvider], model: OverlayModel, move: @escaping (UInt32) -> Void) -> Bool {
    guard let provider = providers.first, let session = model.session else { return false }
    _ = provider.loadDataRepresentation(forTypeIdentifier: windowDragType) { data, _ in
        guard let data else { return }
        let payload = String(decoding: data, as: UTF8.self)
        guard payload.hasPrefix(windowDragPrefix),
              let id = UInt32(payload.dropFirst(windowDragPrefix.count)) else { return }
        DispatchQueue.main.async {
            guard model.session == session else { return }
            move(id)
        }
    }
    return true
}

func windowDragProvider(_ id: UInt32) -> NSItemProvider {
    let provider = NSItemProvider()
    provider.registerDataRepresentation(forTypeIdentifier: windowDragType, visibility: .ownProcess) { completion in
        completion(Data((windowDragPrefix + String(id)).utf8), nil)
        return nil
    }
    return provider
}
