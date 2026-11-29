import AppKit
import SwiftUI

enum CanvasDesign: OverviewSkin {
    static let chrome = OverviewChrome(
        backdropMaterial: .hudWindow, backdropBlurOpacity: 0.9,
        backdropTint: CGColor(red: 0.043, green: 0.043, blue: 0.059, alpha: 0.86),
        scrubRingColor: CGColor(red: 0.957, green: 0.945, blue: 0.918, alpha: 1),
        scrubRingWidth: 2.5, scrubRingCornerRadius: 17, scrubRingGlowRadius: 7,
        transitionCardCornerRadius: 10)

    static func overview(_ context: OverviewDesignContext) -> some View {
        CanvasOverview(context: context, model: context.model)
    }

    static func detail(_ context: OverviewDesignContext) -> some View {
        CanvasDetail(context: context, model: context.model)
    }

    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        CGRect(origin: .zero, size: context.screenSize)
    }

    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? {
        let spaces = context.model.snapshot?.monitors.first { $0.screenIndex == context.screenIndex }?.workspaces ?? []
        return (spaces.filter { !$0.windows.isEmpty } + spaces.filter(\.windows.isEmpty)).map(\.id)
    }
}

enum CanvasPaper {
    static let ink = color(0xf4f1ea)
    static let dim = ink.opacity(0.68)
    static let rule = ink.opacity(0.18)
    static let surface = color(0x18181e)
    static let black = color(0x101116)
    static let mint = color(0x2ee59d)
    static let gold = color(0xfbd478)

    static func color(_ rgb: UInt32) -> Color {
        Color(red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
              blue: Double(rgb & 255) / 255)
    }

    static func accent(_ window: OverviewWindow?) -> Color {
        switch window?.appName.lowercased() {
        case "zen", "zen browser": return color(0xff6b4a)
        case "iterm2", "terminal", "ghostty": return mint
        case "google chrome", "safari", "mail": return color(0x4d9bff)
        case "t3 code", "t3 code (nightly)": return color(0xb388ff)
        case "cursor", "visual studio code": return color(0x38bdf8)
        case "claude": return color(0xe88d5a)
        case "figma", "slack": return color(0xf472b6)
        case "spotify", "messages": return color(0x34d399)
        default: return color(0xf0e6d2)
        }
    }

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func mono(_ size: CGFloat = 11, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func apps(_ windows: [OverviewWindow]) -> String {
        var seen = Set<String>()
        let names = windows.map(\.appName).filter { seen.insert($0).inserted }
        let extra = names.count > 2 ? " +\(names.count - 2)" : ""
        return names.prefix(2).joined(separator: " · ") + extra
    }

    static func count(_ number: Int, _ noun: String) -> String {
        "\(number) \(noun)\(number == 1 ? "" : "s")"
    }
}

struct CanvasTag: View {
    let text: String
    var ink = CanvasPaper.dim
    var fill = Color.white.opacity(0.045)

    var body: some View {
        Text(text.uppercased()).font(CanvasPaper.mono(10, .semibold)).tracking(0.65)
            .foregroundStyle(ink).lineLimit(1)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(fill, in: Capsule())
            .overlay { Capsule().strokeBorder(ink.opacity(0.25)) }
    }
}

struct CanvasHUD: View {
    let detail: Bool
    var body: some View {
        HStack(spacing: 10) {
            Text(detail ? "L2" : "L1").foregroundStyle(CanvasPaper.mint)
            Text(detail ? "← → Windows   ·   4F tap / ↩ Go   ·   4F ↓ Overview" :
                    "← → Workspaces   ·   4F ↑ Detail   ·   4F tap / ↩ Go   ·   4F ↓ Close")
        }
        .font(CanvasPaper.mono(11, .semibold)).foregroundStyle(CanvasPaper.ink)
        .padding(.vertical, 8).padding(.horizontal, 15)
        .background(CanvasPaper.black, in: Capsule())
        .overlay { Capsule().strokeBorder(CanvasPaper.rule) }
        .allowsHitTesting(false)
    }
}

struct CanvasDestination: ViewModifier {
    let context: OverviewDesignContext
    let id: String
    let radius: CGFloat
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: radius).strokeBorder(CanvasPaper.mint, lineWidth: 3)
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [windowDragType], isTargeted: $targeted) { providers in
                receiveWindowDrop(providers, model: context.model) { context.move($0, id) }
            }
    }
}

struct CanvasEmptyKey: View {
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let selected: Bool
    var dropOnly = false

    static func width(for id: String) -> CGFloat { max(34, CGFloat(min(16, id.count)) * 13 + 18) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        let width = Self.width(for: workspace.id)
        let label = Text(workspace.id).font(CanvasPaper.serif(22))
            .foregroundStyle(selected ? CanvasPaper.black : CanvasPaper.ink.opacity(0.75))
            .lineLimit(1).minimumScaleFactor(0.5)
            .frame(width: width, height: 34)
            .background(selected ? CanvasPaper.ink : CanvasPaper.ink.opacity(0.035), in: shape)
            .overlay { shape.strokeBorder(CanvasPaper.rule, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
            .contentShape(shape)
        Group {
            if dropOnly {
                label
            } else {
                Button { context.open(.workspace(workspace.id)) } label: { label }.buttonStyle(.plain)
            }
        }
        .help(dropOnly ? "Drop on workspace \(workspace.id)" : "Open or drop on workspace \(workspace.id)")
        .accessibilityLabel("Workspace \(workspace.id)")
        .modifier(CanvasDestination(context: context, id: workspace.id, radius: 8))
    }
}

struct CanvasWindowFace: View {
    @ObservedObject var model: OverlayModel
    let geometry: TransitionGeometry
    let window: OverviewWindow
    var detail = false
    var origin: String?
    var anchorPreview = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    ForEach([0xff766a, 0xf4c162, 0x6ec783] as [UInt32], id: \.self) { rgb in
                        Circle().fill(CanvasPaper.color(rgb)).frame(width: detail ? 7 : 5, height: detail ? 7 : 5)
                    }
                }
                Text(window.displayTitle).font(.system(size: detail ? 13 : 11, weight: .semibold))
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if let origin {
                    Text("WS \(origin)").font(CanvasPaper.mono(10, .bold))
                }
            }
            .foregroundStyle(CanvasPaper.ink).padding(.horizontal, detail ? 12 : 9)
            .frame(height: detail ? 34 : 23)
            .background(Color.white.opacity(0.055))
            ZStack {
                Color.clear
                if let image = model.thumbnail(for: window.id) {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                } else {
                    LinearGradient(colors: [CanvasPaper.accent(window).opacity(0.15), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    VStack(spacing: 8) {
                        Image(nsImage: model.icon(for: window)).resizable().scaledToFit()
                            .frame(maxWidth: detail ? 98 : 62, maxHeight: detail ? 98 : 62)
                        if detail {
                            Text(window.displayTitle).font(CanvasPaper.serif(22, .semibold))
                                .lineLimit(2).multilineTextAlignment(.center)
                                .foregroundStyle(CanvasPaper.ink)
                            Text(window.appName).font(CanvasPaper.mono(11)).foregroundStyle(CanvasPaper.dim)
                                .lineLimit(1)
                        }
                    }.padding(detail ? 12 : 6)
                }
            }
            .background {
                if anchorPreview {
                    TransitionAnchor { geometry.previews.setObject($0, forKey: NSNumber(value: window.id)) }
                }
            }
            .overlay(alignment: .bottomLeading) {
                if detail && (window.isFloating || window.isFullscreen == true) {
                    HStack(spacing: 5) {
                        if window.isFloating { CanvasTag(text: "Floating", ink: CanvasPaper.gold, fill: CanvasPaper.black) }
                        if window.isFullscreen == true { CanvasTag(text: "Fullscreen", fill: CanvasPaper.black) }
                    }.padding(9)
                }
            }
        }
        .background(CanvasPaper.color(0x16171e))
        .clipShape(RoundedRectangle(cornerRadius: detail ? 14 : 10))
        .overlay { RoundedRectangle(cornerRadius: detail ? 14 : 10).strokeBorder(CanvasPaper.rule) }
    }
}
