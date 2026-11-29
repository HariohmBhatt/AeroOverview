import AppKit
import SwiftUI

enum FilmstripDesign: OverviewSkin {
    static let chrome = OverviewChrome(
        backdropMaterial: nil,
        backdropBlurOpacity: 0,
        backdropTint: CGColor(red: 0.06, green: 0.12, blue: 0.15, alpha: 0.15),
        scrubRingColor: CGColor(gray: 1, alpha: 1),
        scrubRingWidth: 3, scrubRingCornerRadius: 17, scrubRingGlowRadius: 0,
        transitionCardCornerRadius: 10
    )

    static func overview(_ context: OverviewDesignContext) -> some View {
        FilmstripOverview(context: context, model: context.model)
    }

    static func detail(_ context: OverviewDesignContext) -> some View {
        FilmstripDetail(context: context, model: context.model)
    }

    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        CGRect(origin: .zero, size: context.screenSize)
    }

    static func workspaces(_ context: OverviewDesignContext) -> [OverviewWorkspace] {
        let list = context.model.snapshot?.monitors.first { $0.screenIndex == context.screenIndex }?.workspaces ?? []
        return list.filter { !$0.windows.isEmpty } + list.filter { $0.windows.isEmpty }
    }

    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? {
        workspaces(context).map(\.id)
    }
}

enum FilmstripInk {
    static let dark = Color(red: 0.08, green: 0.14, blue: 0.17)
    static let panel = Color(red: 0.14, green: 0.22, blue: 0.24)
    static let slate = Color(red: 0.26, green: 0.34, blue: 0.36)
    static let pale = Color(red: 0.91, green: 0.94, blue: 0.92)
    static let mint = Color(red: 0.77, green: 0.92, blue: 0.83)
}

/// Only the settled selection and the controller's offscreen reveal request change rail layout.
/// The panel interpolates its ring between the registered views at gesture frequency.
struct FilmstripRail<Item: Identifiable, Card: View>: View {
    let items: [Item]
    let center: Item.ID?
    let width: CGFloat
    let cardWidth: CGFloat
    let aspect: CGFloat
    @ViewBuilder let card: (Item, CGSize, Int) -> Card

    var body: some View {
        let centerIndex = items.firstIndex { $0.id == center } ?? 0
        let fullHeight = cardWidth / aspect
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 16) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        let distance = index - centerIndex
                        let scale: CGFloat = distance == 0 ? 1 : abs(distance) == 1 ? 0.81 : 0.70
                        card(item, CGSize(width: cardWidth * scale, height: fullHeight * scale), distance.signum())
                            .frame(height: fullHeight + 58)
                            .id(item.id)
                    }
                }
                .padding(.horizontal, max(16, (width - cardWidth) / 2))
                .padding(.vertical, 10)
            }
            .scrollIndicators(.hidden)
            .onChange(of: center, initial: true) { _, id in
                if let id { reader.scrollTo(id, anchor: .center) }
            }
            .onChange(of: items.map(\.id)) {
                if let center { reader.scrollTo(center, anchor: .center) }
            }
        }
        .frame(height: fullHeight + 78)
    }
}

/// Taper the far edge without projecting the hosted AppKit views out of their hit-test plane.
private struct FilmstripBezel: InsettableShape {
    let side: Int
    let radius: CGFloat
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> Self {
        var copy = self
        copy.inset += amount
        return copy
    }

    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: inset, dy: inset)
        let slant = min(12, rect.height * 0.042)
        let left = side > 0 ? slant : 0
        let right = side < 0 ? slant : 0
        let corners = [CGPoint(x: rect.minX, y: rect.minY + left),
                       CGPoint(x: rect.maxX, y: rect.minY + right),
                       CGPoint(x: rect.maxX, y: rect.maxY - right),
                       CGPoint(x: rect.minX, y: rect.maxY - left)]
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        for i in corners.indices {
            path.addArc(tangent1End: corners[i], tangent2End: corners[(i + 1) % 4],
                        radius: max(1, radius - inset))
        }
        path.closeSubpath()
        return path
    }
}

struct FilmstripFrame<Content: View>: View {
    let size: CGSize
    let side: Int
    let selected: Bool
    var targeted = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        let bezel = FilmstripBezel(side: side, radius: 15)
        content()
            .clipShape(FilmstripBezel(side: side, radius: 9))
            .padding(6)
            .frame(width: size.width, height: size.height)
            .background(selected ? FilmstripInk.pale : FilmstripInk.slate, in: bezel)
            .overlay { bezel.strokeBorder(.white.opacity(0.48)) }
            .overlay {
                if selected || targeted {
                    bezel.inset(by: -4).strokeBorder(targeted ? FilmstripInk.mint : .white, lineWidth: 3)
                }
            }
            .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
    }
}

struct FilmstripPreview: View {
    let model: OverlayModel
    let window: OverviewWindow
    var titleOverlay = false
    var floatingBadge = false

    var body: some View {
        GeometryReader { area in
            let image = model.thumbnail(for: window.id)
            ZStack {
                LinearGradient(colors: [FilmstripInk.slate, FilmstripInk.panel, FilmstripInk.dark],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable().scaledToFit()
                } else {
                    let side = min(72, area.size.width * 0.45, area.size.height * 0.44)
                    Image(nsImage: model.icon(for: window))
                        .resizable().scaledToFit().frame(width: side, height: side)
                }
            }
            .frame(width: area.size.width, height: area.size.height)
            .overlay(alignment: .bottomLeading) {
                if titleOverlay, area.size.height > 30 {
                    Text(window.displayTitle)
                        .font(.system(size: 12, weight: .medium)).lineLimit(1)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(FilmstripInk.dark.opacity(0.91), in: RoundedRectangle(cornerRadius: 5))
                        .padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if floatingBadge, area.size.height > 45, area.size.width > 82 {
                    Text("Floating").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(FilmstripInk.mint)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(FilmstripInk.panel, in: Capsule())
                        .overlay { Capsule().strokeBorder(FilmstripInk.mint.opacity(0.65)) }
                        .padding(6)
                }
            }
            .clipped()
        }
    }
}

struct FilmstripFooter: View {
    let context: OverviewDesignContext
    let hint: String

    var body: some View {
        ZStack {
            HStack {
                Label(context.screenName, systemImage: "display")
                    .font(.system(size: 14, weight: .medium)).lineLimit(1)
                    .shadow(color: .black, radius: 3)
                Spacer()
                Button(action: context.close) {
                    Image(systemName: "xmark").frame(width: 30, height: 30)
                        .background(FilmstripInk.panel.opacity(0.94), in: Circle())
                }
                .buttonStyle(.plain).accessibilityLabel("Close overview").help("Close overview (Esc)")
            }
            VStack(spacing: 8) {
                Capsule().fill(.white.opacity(0.77)).frame(width: 68, height: 4)
                Text(hint).font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 15).padding(.vertical, 6)
                    .background(FilmstripInk.panel.opacity(0.95), in: Capsule())
                    .overlay { Capsule().strokeBorder(.white.opacity(0.36)) }
            }
        }
        .padding(.horizontal, 32)
    }
}

struct FilmstripWorkspaceKey: View {
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let selected: Bool
    let send: Bool
    @State private var targeted = false

    var body: some View {
        Button {
            if send { context.act(.send(workspace.id)) } else { context.open(.workspace(workspace.id)) }
        } label: {
            Text(workspace.id).lineLimit(1).font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 4).frame(minWidth: 25, minHeight: 25)
                .foregroundStyle(targeted || selected ? FilmstripInk.dark : .white)
                .background(targeted ? FilmstripInk.mint : selected ? .white : .white.opacity(0.09), in: Capsule())
                .overlay { Capsule().strokeBorder(.white.opacity(0.27)) }
        }
        .buttonStyle(.plain)
        .help(send ? "Send to workspace \(workspace.id)" : "Open workspace \(workspace.id)")
        .accessibilityLabel("\(send ? "Send to" : "Open") workspace \(workspace.id)")
        .onDrop(of: [windowDragType], isTargeted: $targeted) {
            receiveWindowDrop($0, model: context.model) { context.move($0, workspace.id) }
        }
    }
}
