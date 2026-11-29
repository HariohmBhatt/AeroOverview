import SwiftUI

struct FilmstripOverview: View {
    let context: OverviewDesignContext
    @ObservedObject var model: OverlayModel

    var body: some View {
        let workspaces = FilmstripDesign.workspaces(context)
        let empty = workspaces.filter(\.windows.isEmpty)
        let requested = (model.scrubbing ? model.scrubScroll : nil) ?? model.selection
        let center = workspaces.first { $0.id == requested } ?? workspaces.first(where: \.isVisible) ?? workspaces.first
        let width = context.screenSize.width
        let height = max(1, context.screenSize.height - context.topInset - context.bottomInset)
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            if let message = model.message {
                Text(message).padding(9).background(FilmstripInk.panel, in: Capsule())
            }
            if workspaces.isEmpty {
                Text(model.snapshot == nil ? "Loading workspaces…" : "No workspaces on this display")
                    .padding().background(FilmstripInk.panel, in: Capsule())
            } else {
                FilmstripRail(items: workspaces, center: center?.id, width: width,
                              cardWidth: min(width * 0.39, height * 0.59, 760), aspect: 1.96) { workspace, size, side in
                    let selected = !model.scrubbing && model.selection == workspace.id
                    VStack(spacing: 14) {
                        HostedWorkspaceCard(geometry: context.geometry, workspaceID: workspace.id) {
                            FilmstripWorkspaceCard(context: context, model: model, workspace: workspace,
                                                  size: size, side: side, selected: selected)
                        }
                        .frame(width: size.width, height: size.height)
                        Button { context.open(.workspace(workspace.id)) } label: {
                            HStack(spacing: 10) {
                                Text(workspace.id)
                                    .font(.system(size: 20, weight: .semibold))
                                    .padding(.horizontal, 7).frame(minWidth: 32, minHeight: 31)
                                    .foregroundStyle(selected ? FilmstripInk.dark : .white)
                                    .background(selected ? .white : FilmstripInk.panel, in: RoundedRectangle(cornerRadius: 7))
                                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.7)) }
                                Text(workspace.windows.first?.appName ?? "Empty workspace")
                                    .font(.system(size: 21, weight: .semibold))
                                if !workspace.windows.isEmpty {
                                    Text(workspace.windows.count == 1 ? "1 window" : "\(workspace.windows.count) windows")
                                        .font(.system(size: 14))
                                }
                            }
                            .lineLimit(1).shadow(color: .black.opacity(0.7), radius: 3)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: size.width)
                }
                .background { TransitionAnchor { context.geometry.header = $0 } }
            }
            if !empty.isEmpty {
                ViewThatFits(in: .horizontal) {
                    emptyKeys(empty).fixedSize()
                    ScrollView(.horizontal) { emptyKeys(empty) }.scrollIndicators(.hidden)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(FilmstripInk.panel.opacity(0.92), in: Capsule())
                .overlay { Capsule().strokeBorder(.white.opacity(0.25)) }
                .padding(.horizontal, 32).padding(.top, 10)
            }
            FilmstripFooter(context: context, hint: "L1  ·  ← → workspaces  ·  ↑ windows  ·  tap to go  ·  ↓ close")
                .padding(.top, 18)
        }
        .padding(.top, context.topInset).padding(.bottom, context.bottomInset + 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        .background {
            LinearGradient(stops: [.init(color: .clear, location: 0.25),
                                   .init(color: FilmstripInk.dark.opacity(0.09), location: 0.43),
                                   .init(color: FilmstripInk.dark.opacity(0.84), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .contentShape(Rectangle()).onTapGesture(perform: context.close)
        }
        .environment(\.colorScheme, .dark)
    }

    private func emptyKeys(_ workspaces: [OverviewWorkspace]) -> some View {
        HStack(spacing: 6) {
            Text("Empty").font(.system(size: 13)).padding(.trailing, 3)
            ForEach(workspaces) { workspace in
                FilmstripWorkspaceKey(context: context, workspace: workspace,
                                      selected: !model.scrubbing && model.selection == workspace.id, send: false)
            }
        }
    }
}

private struct FilmstripWorkspaceCard: View {
    let context: OverviewDesignContext
    @ObservedObject var model: OverlayModel
    let workspace: OverviewWorkspace
    let size: CGSize
    let side: Int
    let selected: Bool
    @State private var targeted = false

    var body: some View {
        FilmstripFrame(size: size, side: side, selected: selected, targeted: targeted) {
            GeometryReader { proxy in
                let area = proxy.size
                let tiled = workspace.windows.filter { !$0.isFloating }
                let floating = workspace.windows.filter(\.isFloating)
                ZStack {
                    Button { context.open(.workspace(workspace.id)) } label: {
                        ZStack {
                            LinearGradient(colors: [FilmstripInk.slate, FilmstripInk.panel],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                            if workspace.windows.isEmpty {
                                VStack(spacing: 10) {
                                    Image(systemName: "rectangle.dashed").font(.system(size: 32, weight: .light))
                                    Text("Workspace \(workspace.id)").font(.headline)
                                }
                                .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Open workspace \(workspace.id)")
                    ForEach(Array(tiled.enumerated()), id: \.element.id) { index, window in
                        tile(window, rect: gridRect(index, count: tiled.count, in: area))
                    }
                    ForEach(Array(floating.enumerated()), id: \.element.id) { index, window in
                        tile(window, rect: floatRect(index, count: floating.count, in: area, hasTiles: !tiled.isEmpty))
                    }
                }
            }
        }
        .foregroundStyle(.white).environment(\.colorScheme, .dark)
        .onDrop(of: [windowDragType], isTargeted: $targeted) {
            receiveWindowDrop($0, model: model) { context.move($0, workspace.id) }
        }
    }

    private func gridRect(_ index: Int, count: Int, in size: CGSize) -> CGRect {
        let columns = min(count, max(1, Int(ceil(sqrt(Double(count))))))
        let rows = (count + columns - 1) / columns
        let width = max(1, (size.width - CGFloat(columns - 1) * 3) / CGFloat(columns))
        let height = max(1, (size.height - CGFloat(rows - 1) * 3) / CGFloat(rows))
        let row = index / columns
        let col = index % columns
        let span = index == count - 1 ? columns - col : 1
        return CGRect(x: CGFloat(col) * (width + 3), y: CGFloat(row) * (height + 3),
                      width: width * CGFloat(span) + 3 * CGFloat(span - 1), height: height)
    }

    private func floatRect(_ index: Int, count: Int, in area: CGSize, hasTiles: Bool) -> CGRect {
        if count <= 2 {
            let x = count == 1 ? 0.17 : 0.035 + 0.36 * CGFloat(index)
            let y = count == 1 ? 0.13 : 0.07 + 0.26 * CGFloat(index)
            return CGRect(x: area.width * x, y: area.height * y, width: area.width * (count == 1 ? 0.66 : 0.57),
                          height: area.height * (count == 1 ? 0.74 : 0.61))
        }
        let shelf = CGSize(width: area.width * 0.94, height: area.height * (hasTiles ? 0.7 : 0.94))
        return gridRect(index, count: count, in: shelf)
            .offsetBy(dx: area.width * 0.03, dy: area.height - shelf.height - area.height * 0.03)
    }

    private func tile(_ window: OverviewWindow, rect: CGRect) -> some View {
        let shape = RoundedRectangle(cornerRadius: window.isFloating ? 6 : 1)
        return Button {
            context.open(.focus(workspace: workspace.id, window: window.id))
        } label: {
            FilmstripPreview(model: model, window: window, titleOverlay: true, floatingBadge: window.isFloating)
                .clipShape(shape)
                .overlay { if window.isFloating { shape.strokeBorder(FilmstripInk.mint.opacity(0.7)) } }
                .background {
                    TransitionAnchor { context.geometry.previews.setObject($0, forKey: NSNumber(value: window.id)) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(window.appName), \(window.displayTitle)").help(window.displayTitle)
        .onDrag { windowDragProvider(window.id) } preview: {
            Image(nsImage: model.icon(for: window)).resizable().frame(width: 44, height: 44)
        }
        .frame(width: rect.width, height: rect.height)
        .shadow(color: window.isFloating ? .black.opacity(0.42) : .clear, radius: 3, y: 2)
        .position(x: rect.midX, y: rect.midY)
    }
}
