import AppKit
import SwiftUI

/// L1: glass slabs over the wallpaper, sized by what is in them, one headed section per display.
struct GlassOverviewView: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext

    var body: some View {
        let size = context.screenSize
        let ui = glassUIScale(size)
        let capsuleHeight = 44 * ui
        let hintsHeight: CGFloat = 40
        let top = context.topInset + 12 * ui
        let bottom = context.bottomInset + 14 * ui
        let scrollHeight = max(120, size.height - top - capsuleHeight - 10 * ui - hintsHeight - bottom - 10 * ui)
        let monitors = model.snapshot?.monitors ?? []
        let layout = GlassL1Layout(monitors: monitors, here: context.screenIndex,
                                   aspect: { GlassScreens.info($0)?.aspect ?? 1.6 },
                                   maxWidth: max(200, size.width - 120 * ui),
                                   availableHeight: scrollHeight - 24 * ui, ui: ui)

        VStack(spacing: 10 * ui) {
            jumpCapsule(ui: ui, height: capsuleHeight)
                .background {
                    if !GlassDesign.snapshotMode { TransitionAnchor { context.geometry.header = $0 } }
                }
            if GlassDesign.snapshotMode {
                content(layout)
                    .padding(.vertical, 12 * ui)
                    .frame(maxWidth: .infinity)
                    .frame(height: scrollHeight)
            } else {
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    content(layout)
                        .padding(.vertical, 12 * ui)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: scrollHeight)
                        .background { backdropHitArea }
                }
                .scrollIndicators(.hidden)
                .scrollDisabled(layout.fits)
                .frame(height: scrollHeight)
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
            GlassHintBar(items: [
                .text("Overview"), .text("← → select workspace"), .key("↑", "swipe for windows"),
                .key("↩", "or tap to go"), .key("esc", "or swipe ↓ to close"),
            ], ui: ui)
            .frame(height: hintsHeight)
        }
        .padding(.top, top)
        .padding(.bottom, bottom)
        .frame(width: size.width, height: size.height, alignment: .top)
        .background { backdropHitArea }
        .environment(\.colorScheme, .dark)
    }

    private var backdropHitArea: some View {
        Color.clear.contentShape(Rectangle()).onTapGesture(perform: context.close).accessibilityHidden(true)
    }

    private func jumpCapsule(ui: CGFloat, height: CGFloat) -> some View {
        let workspaces = model.snapshot?.workspaces ?? []
        let windows = workspaces.reduce(0) { $0 + $1.windows.count }
        let used = workspaces.filter { !$0.windows.isEmpty }
        let keys = Array((used.isEmpty ? workspaces : used).prefix(2).map(\.id))
        return HStack(spacing: 8 * ui) {
            if let message = model.message {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message).foregroundStyle(GlassPalette.ink).lineLimit(1)
            } else if model.snapshot == nil {
                ProgressView().controlSize(.small)
                Text("Loading workspaces…")
            } else {
                Text("Type")
                ForEach(keys, id: \.self) { GlassKeycap(label: $0, size: 21 * ui) }
                Text("… to jump  ·")
                Text("\(windows) window\(windows == 1 ? "" : "s")").fontWeight(.semibold).foregroundStyle(GlassPalette.ink)
                Text("on \(used.count) of \(workspaces.count) workspaces")
            }
        }
        .font(.system(size: 14 * ui))
        .foregroundStyle(GlassPalette.ink2)
        .padding(.horizontal, 20 * ui)
        .frame(height: height)
        .glassSlab(height / 2, .live)
    }

    @ViewBuilder
    private func content(_ layout: GlassL1Layout) -> some View {
        if model.snapshot != nil && layout.sections.allSatisfy({ $0.workspaceCount == 0 }) {
            Text("No workspaces").font(.system(size: 15)).foregroundStyle(GlassPalette.ink2)
        } else {
            VStack(spacing: layout.sectionGap) {
                ForEach(layout.sections, id: \.screenIndex) { section in
                    sectionView(section, layout: layout)
                }
            }
        }
    }

    private func sectionView(_ section: GlassL1Layout.Section, layout: GlassL1Layout) -> some View {
        let ui = layout.ui
        return VStack(spacing: 0) {
            sectionHeader(section, ui: ui)
                .frame(height: 30 * ui)
                .padding(.bottom, 14 * ui)
            VStack(spacing: layout.gap) {
                ForEach(section.rows.indices, id: \.self) { index in
                    HStack(alignment: .center, spacing: layout.gap) {
                        ForEach(section.rows[index], id: \.workspace.id) { card in
                            cardView(card, section: section, layout: layout)
                        }
                    }
                    .frame(height: section.rowHeights[index])
                }
            }
            if !section.rows.isEmpty && !section.empty.isEmpty {
                Spacer().frame(height: layout.trayGap)
            }
            if !section.empty.isEmpty {
                tray(section, layout: layout)
            }
        }
    }

    private func sectionHeader(_ section: GlassL1Layout.Section, ui: CGFloat) -> some View {
        let info = GlassScreens.info(section.screenIndex)
        let name = section.isHere ? context.screenName : (info?.name ?? "Display \(section.screenIndex + 1)")
        let builtIn = info?.builtIn ?? name.localizedCaseInsensitiveContains("built-in")
        let rule = LinearGradient(colors: [.clear, GlassPalette.rimMid], startPoint: .leading, endPoint: .trailing)
        return HStack(spacing: 10 * ui) {
            Rectangle().fill(rule).frame(width: 110 * ui, height: 1)
            Image(systemName: builtIn ? "laptopcomputer" : "display")
                .font(.system(size: 17 * ui, weight: .regular))
            Text(name).font(.system(size: 16 * ui, weight: .semibold)).lineLimit(1)
            Text("\(section.occupiedCount) in use · \(section.empty.count) empty")
                .font(.system(size: 13 * ui)).foregroundStyle(GlassPalette.ink2)
            if section.isHere {
                Text("This display")
                    .font(.system(size: 11 * ui, weight: .semibold))
                    .padding(.horizontal, 8 * ui).padding(.vertical, 2 * ui)
                    .glassChip(9 * ui)
            }
            Rectangle().fill(rule).frame(width: 110 * ui, height: 1).scaleEffect(x: -1)
        }
        .foregroundStyle(GlassPalette.ink)
        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func cardView(_ card: GlassL1Layout.Card, section: GlassL1Layout.Section, layout: GlassL1Layout) -> some View {
        let make = {
            GlassWorkspaceCard(model: model, context: context, workspace: card.workspace, size: card.size,
                               screenHeight: card.screenHeight, screenIndex: section.screenIndex,
                               ui: layout.ui, primary: section.isHere)
        }
        if section.isHere {
            hosted(card.workspace.id, size: card.size, content: make).id(card.workspace.id)
        } else {
            make()
        }
    }

    /// Primary items go in the layer-backed host the transitions and the scrub ring measure.
    @ViewBuilder
    private func hosted<Content: View>(_ id: String, size: CGSize, content: @escaping () -> Content) -> some View {
        if GlassDesign.snapshotMode {
            content().frame(width: size.width, height: size.height)
        } else {
            HostedWorkspaceCard(geometry: context.geometry, workspaceID: id, content: content)
                .frame(width: size.width, height: size.height)
        }
    }

    private func tray(_ section: GlassL1Layout.Section, layout: GlassL1Layout) -> some View {
        let ui = layout.ui
        let pill = layout.pillSize
        let rows = stride(from: 0, to: section.empty.count, by: section.pillsPerRow).map {
            Array(section.empty[$0..<min($0 + section.pillsPerRow, section.empty.count)])
        }
        return HStack(spacing: 0) {
            Text("Empty · \(section.empty.count)")
                .font(.system(size: 12 * ui, weight: .semibold))
                .foregroundStyle(GlassPalette.ink2)
                .frame(width: layout.trayLabel - 11 * ui, alignment: .leading)
                .padding(.leading, 11 * ui)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: layout.pillGap) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack(spacing: layout.pillGap) {
                        ForEach(rows[index]) { workspace in
                            let make = {
                                GlassEmptyPill(model: model, context: context, workspace: workspace, size: pill, ui: ui,
                                               primary: section.isHere)
                            }
                            if section.isHere {
                                hosted(workspace.id, size: pill, content: make).id(workspace.id)
                            } else {
                                make()
                            }
                        }
                    }
                }
            }
        }
        .padding(layout.trayPad)
        .frame(width: section.trayWidth, height: section.trayHeight, alignment: .leading)
        .glassSlab(min(28 * ui, section.trayHeight / 2))
    }
}

// MARK: - Workspace card

struct GlassWorkspaceCard: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let size: CGSize
    let screenHeight: CGFloat
    let screenIndex: Int
    let ui: CGFloat
    let primary: Bool

    @State private var dropTarget = false
    @State private var hovered = false

    var body: some View {
        let radius = min(26 * ui, max(14, size.width * 0.085))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let selected = !model.scrubbing && model.selection == workspace.id
        let pad = 10 * ui
        let miniSize = CGSize(width: size.width - 2 * pad, height: screenHeight)

        ZStack(alignment: .top) {
            Button { context.open(.workspace(workspace.id)) } label: {
                Color.clear.contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Workspace \(workspace.id): \(appsLabel)")
            .accessibilityValue(workspace.isFocused ? "Focused" : workspace.isVisible ? "On screen" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])

            VStack(spacing: 0) {
                header
                    .padding(.leading, 12 * ui).padding(.trailing, 14 * ui)
                    .frame(height: 44 * ui)
                    .allowsHitTesting(false)
                Spacer(minLength: 0)
                miniScreen(miniSize)
                    .padding(.bottom, pad)
            }
        }
        .frame(width: size.width, height: size.height)
        .glassSlab(radius)
        .overlay {
            if hovered && !dropTarget {
                shape.fill(Color.white.opacity(0.05)).allowsHitTesting(false)
            }
        }
        .overlay { ringOverlay(shape, visible: selected || dropTarget) }
        .scaleEffect(dropTarget ? 1.03 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: dropTarget)
        .onHover { hovered = $0 }
        .glassDropTarget(model, isTargeted: $dropTarget) { context.move($0, workspace.id) }
        .glassHelp("Workspace \(workspace.id)")
        .environment(\.colorScheme, .dark)
    }

    private var appsLabel: String {
        var counts: [(String, Int)] = []
        for window in workspace.windows {
            let name = glassShortName(window.appName)
            if let index = counts.firstIndex(where: { $0.0 == name }) { counts[index].1 += 1 } else { counts.append((name, 1)) }
        }
        return counts.map { $0.1 > 1 ? "\($0.0) ×\($0.1)" : $0.0 }.joined(separator: ", ")
    }

    private var header: some View {
        let wide = size.width > 290 * ui
        let count = workspace.windows.count
        return HStack(spacing: 9 * ui) {
            GlassKeyBadge(label: workspace.id, focused: workspace.isFocused, size: 28 * ui)
            Text(appsLabel)
                .font(.system(size: 13 * ui, weight: .semibold))
                .foregroundStyle(GlassPalette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if workspace.isFocused || workspace.isVisible {
                HStack(spacing: 5) {
                    let dot = workspace.isFocused ? GlassPalette.accent : GlassPalette.onScreen
                    Circle().fill(dot).frame(width: 6, height: 6).shadow(color: dot, radius: 3.5)
                    if wide { Text(workspace.isFocused ? "Focused" : "On screen") }
                }
                .font(.system(size: 11 * ui, weight: .semibold))
                .foregroundStyle(GlassPalette.ink2)
                .fixedSize()
            } else if count > 1 {
                Text(wide ? "\(count) windows" : "\(count)")
                    .font(.system(size: 11 * ui, weight: .semibold))
                    .foregroundStyle(GlassPalette.ink2)
                    .fixedSize()
            }
        }
    }

    private func miniScreen(_ mini: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: max(8, min(20 * ui, mini.height * 0.14)), style: .continuous)
        let frames = GlassTiles.frames(workspace.windows, in: mini, gap: max(3, 5 * ui * min(1, mini.width / 220)),
                                       desktop: workspace.isVisible ? model.desktopFrames : [:],
                                       usable: GlassScreens.info(screenIndex)?.usable)
        return ZStack(alignment: .topLeading) {
            shape.fill(GlassPalette.screen)
            shape.strokeBorder(LinearGradient(colors: [.black.opacity(0.18), GlassPalette.rimLo],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 1)
            ForEach(workspace.windows) { window in
                if let tile = frames[window.id] {
                    GlassTileView(model: model, context: context, window: window, workspaceID: workspace.id,
                                  size: tile.rect.size, ui: ui, primary: primary)
                        .frame(width: tile.rect.width, height: tile.rect.height)
                        .position(x: tile.rect.midX, y: tile.rect.midY)
                        .zIndex(tile.z)
                }
            }
        }
        .frame(width: mini.width, height: mini.height)
        .clipShape(shape)
    }

    private func ringOverlay(_ shape: RoundedRectangle, visible: Bool) -> some View {
        // Drawn on the card's edge, not outside it, so the layer-backed host never clips it.
        ZStack {
            if visible {
                shape.strokeBorder(GlassPalette.ring, lineWidth: 2.5)
                    .shadow(color: GlassPalette.glow, radius: 10)
                shape.strokeBorder(GlassPalette.glow.opacity(0.55), lineWidth: 7).blur(radius: 5).clipShape(shape)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.18), value: visible)
    }
}

// MARK: - Window tile inside a card

struct GlassTileView: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let window: OverviewWindow
    let workspaceID: String
    let size: CGSize
    let ui: CGFloat
    let primary: Bool

    @State private var hovered = false

    var body: some View {
        let radius = max(4, min(12 * ui, min(size.width, size.height) * 0.12))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let thumbnail = model.thumbnail(for: window.id)
        Button {
            context.open(.focus(workspace: workspaceID, window: window.id))
        } label: {
            ZStack {
                if let thumbnail {
                    GlassPalette.windowBase
                    Image(decorative: thumbnail, scale: 1)
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                        .frame(width: size.width, height: size.height, alignment: .top)
                        .clipped()
                } else {
                    fallback
                }
                if thumbnail != nil && size.height >= 40 && size.width >= 34 {
                    chip.frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, min(6, size.height * 0.06))
                }
                if window.isFloating || window.isFullscreen == true {
                    GlassWindowTags(window: window, compact: size.width < 150, height: 16 * ui)
                        .padding(5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .overlay {
                ZStack {
                    shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                    shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), .clear], startPoint: .top,
                                                      endPoint: UnitPoint(x: 0.5, y: 0.08)), lineWidth: 1)
                    if window.isFloating { shape.strokeBorder(GlassPalette.floatRim, lineWidth: 1) }
                }
            }
            .brightness(hovered ? 0.06 : 0)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .background {
            if primary && !GlassDesign.snapshotMode {
                TransitionAnchor { context.geometry.previews.setObject($0, forKey: NSNumber(value: window.id)) }
            }
        }
        .accessibilityLabel("\(window.appName), \(window.displayTitle)\(window.isFloating ? ", floating" : "")")
        .glassHelp("\(window.appName) — \(window.displayTitle)")
        .glassDragSource(window, model: model)
    }

    private var chip: some View {
        let compact = size.width < 120 * ui
        let height = min(26 * ui, max(18, size.height * 0.3))
        return HStack(spacing: 6) {
            GlassAppIcon(image: model.icon(for: window), size: height - 6)
            if !compact {
                Text(window.displayTitle)
                    .font(.system(size: 11.5 * ui, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.leading, 3)
        .padding(.trailing, compact ? 3 : 10)
        .frame(height: height)
        .background(GlassPalette.chipFill, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 0.6) }
        .frame(maxWidth: size.width - 10)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var fallback: some View {
        let icon = max(12, min(48 * ui, size.height * 0.42, size.width * 0.6))
        return ZStack {
            GlassPalette.glassSolid
            Color(red: 0.17, green: 0.19, blue: 0.31).opacity(0.55)
            VStack(spacing: 6) {
                GlassAppIcon(image: model.icon(for: window), size: icon)
                if size.height > 80 && size.width > 70 {
                    Text(window.displayTitle)
                        .font(.system(size: 12 * ui, weight: .medium))
                        .foregroundStyle(GlassPalette.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 6)
                }
            }
        }
    }
}

// MARK: - Empty workspace pill

struct GlassEmptyPill: View {
    @ObservedObject var model: OverlayModel
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let size: CGSize
    let ui: CGFloat
    let primary: Bool

    @State private var dropTarget = false
    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14 * ui, style: .continuous)
        let selected = !model.scrubbing && model.selection == workspace.id
        Button { context.open(.workspace(workspace.id)) } label: {
            Text(workspace.id)
                .font(GlassPalette.rounded(15 * ui, .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: size.width, height: size.height)
                .background {
                    if workspace.isFocused {
                        shape.fill(GlassPalette.focusedGradient)
                    } else if dropTarget {
                        shape.fill(Color(red: 0.47, green: 0.725, blue: 1).opacity(0.42))
                    } else {
                        shape.fill(Color.white.opacity(hovered ? 0.2 : 0.1))
                    }
                }
                .overlay(alignment: .bottom) {
                    if workspace.isVisible && !workspace.isFocused {
                        Circle().fill(GlassPalette.onScreen).frame(width: 4, height: 4).padding(.bottom, 4)
                    }
                }
                .overlay {
                    ZStack {
                        shape.strokeBorder(GlassPalette.rimLo, lineWidth: 1)
                        shape.strokeBorder(LinearGradient(colors: [GlassPalette.rimMid, .clear], startPoint: .top,
                                                          endPoint: UnitPoint(x: 0.5, y: 0.3)), lineWidth: 1)
                        if selected || dropTarget {
                            shape.strokeBorder(GlassPalette.ring, lineWidth: 2.5).shadow(color: GlassPalette.glow, radius: 8)
                        }
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .glassDropTarget(model, isTargeted: $dropTarget) { context.move($0, workspace.id) }
        .accessibilityLabel("Workspace \(workspace.id), empty")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .glassHelp("Workspace \(workspace.id) is empty")
    }
}

// MARK: - Hint chip

struct GlassHintBar: View {
    enum Item: Hashable {
        case text(String)
        case key(String, String)
    }

    let items: [Item]
    let ui: CGFloat

    var body: some View {
        HStack(spacing: 18 * ui) {
            ForEach(items, id: \.self) { item in
                switch item {
                case .text(let text):
                    Text(text)
                case .key(let key, let text):
                    HStack(spacing: 6) {
                        GlassKeycap(label: key, size: 21)
                        Text(text)
                    }
                }
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(GlassPalette.ink2)
        .lineLimit(1)
        .padding(.horizontal, 22)
        .frame(height: 40)
        .glassSlab(20, .live)
        .allowsHitTesting(false)
    }
}
