import AppKit
import SwiftUI

enum SpatialDesign: OverviewSkin {
    static let chrome = OverviewChrome(
        backdropMaterial: .hudWindow,
        backdropBlurOpacity: 0.82,
        backdropTint: CGColor(red: 0.055, green: 0.088, blue: 0.123, alpha: 0.85),
        scrubRingColor: CGColor(red: 0.55, green: 0.90, blue: 0.98, alpha: 1),
        scrubRingWidth: 2,
        scrubRingCornerRadius: 9,
        scrubRingGlowRadius: 10,
        transitionCardCornerRadius: 7
    )

    static func overview(_ context: OverviewDesignContext) -> some View {
        SpatialOverview(context: context, displays: SpatialDisplay.current)
    }

    static func detail(_ context: OverviewDesignContext) -> some View {
        SpatialDetail(context: context, displays: SpatialDisplay.current)
    }

    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        let side = min(88, context.screenSize.width * 0.06)
        let width = max(1, min(1640, context.screenSize.width - 2 * side))
        let available = context.screenSize.height - context.topInset - context.bottomInset
        let height = max(1, min(960, available - 112))
        return CGRect(x: (context.screenSize.width - width) / 2,
                      y: context.bottomInset + (available - height) / 2 + 8,
                      width: width, height: height)
    }

    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? {
        guard let monitor = context.model.snapshot?.monitors.first(where: { $0.screenIndex == context.screenIndex })
        else { return nil }
        return SpatialWorkspaces(monitor.workspaces).orderedIDs
    }
}

struct SpatialWorkspaces {
    let visible: OverviewWorkspace?
    let filmstrip: [OverviewWorkspace]
    let empty: [OverviewWorkspace]

    init(_ workspaces: [OverviewWorkspace]) {
        let front = workspaces.first(where: \.isVisible) ?? workspaces.first(where: \.isFocused)
        visible = front
        filmstrip = workspaces.filter { $0.id != front?.id && !$0.windows.isEmpty }
        empty = workspaces.filter { $0.id != front?.id && $0.windows.isEmpty }
    }

    var orderedIDs: [String] {
        filmstrip.map(\.id) + (visible.map { [$0.id] } ?? []) + empty.map(\.id)
    }
}

struct SpatialDisplay {
    let index: Int
    let name: String
    let frame: CGRect
    let builtIn: Bool
    let hasNotch: Bool

    @MainActor
    static var current: [Self] {
        NSScreen.screens.enumerated().map { index, screen in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            let displayID = screen.deviceDescription[key] as? CGDirectDisplayID
            return Self(index: index, name: screen.localizedName, frame: screen.frame,
                        builtIn: displayID.map { CGDisplayIsBuiltin($0) != 0 } ?? false,
                        hasNotch: screen.safeAreaInsets.top > 0)
        }
    }

    @MainActor
    static func name(for index: Int, displays: [Self], context: OverviewDesignContext) -> String {
        if index == context.screenIndex { return context.screenName }
        return displays.first { $0.index == index }?.name ?? "Display \(index + 1)"
    }
}

enum SpatialPalette {
    static let ink = Color(red: 0.95, green: 0.97, blue: 0.99)
    static let muted = Color(red: 0.65, green: 0.71, blue: 0.78)
    static let accent = Color(red: 0.55, green: 0.90, blue: 0.98)
    static let edge = Color(red: 0.68, green: 0.80, blue: 0.91)
    static let floating = Color(red: 1, green: 0.85, blue: 0.60)
    static let well = Color(red: 0.073, green: 0.115, blue: 0.163)
    static let glass = Color(red: 0.11, green: 0.17, blue: 0.22)

    static func wallpaper(builtIn: Bool) -> some View {
        LinearGradient(
            colors: builtIn
                ? [Color(red: 0.24, green: 0.37, blue: 0.49), Color(red: 0.09, green: 0.14, blue: 0.25),
                   Color(red: 0.14, green: 0.31, blue: 0.41)]
                : [Color(red: 0.26, green: 0.47, blue: 0.53), Color(red: 0.10, green: 0.16, blue: 0.27),
                   Color(red: 0.18, green: 0.36, blue: 0.42)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
}

struct SpatialOutline: ViewModifier {
    let radius: CGFloat
    let selected: Bool
    var border = SpatialPalette.edge.opacity(0.24)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content.overlay {
            if selected {
                shape.strokeBorder(SpatialPalette.accent, lineWidth: 2)
                    .shadow(color: SpatialPalette.accent.opacity(0.60), radius: 5)
                    .allowsHitTesting(false)
            } else {
                shape.strokeBorder(border)
                    .allowsHitTesting(false)
            }
        }
    }
}

struct SpatialKey: View {
    let text: String
    var size: CGFloat = 12

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(SpatialPalette.ink)
            .fixedSize()
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(SpatialPalette.edge.opacity(0.13), in: RoundedRectangle(cornerRadius: 4))
    }
}

struct SpatialChipStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(SpatialPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background((prominent ? SpatialPalette.accent : SpatialPalette.edge)
                .opacity(configuration.isPressed ? 0.30 : prominent ? 0.16 : 0.09),
                        in: RoundedRectangle(cornerRadius: 8))
            .modifier(SpatialOutline(radius: 8, selected: false,
                                     border: SpatialPalette.edge.opacity(0.21)))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct SpatialHUD: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(SpatialPalette.accent)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(SpatialPalette.well.opacity(0.94), in: Capsule())
            .overlay { Capsule().strokeBorder(SpatialPalette.accent.opacity(0.25)) }
            .allowsHitTesting(false)
    }
}
