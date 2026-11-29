import AppKit
import SwiftUI

/// Colors and type from designs/glass.html (the dark-wallpaper theme).
enum GlassPalette {
    static let ink = Color.white
    static let ink2 = Color.white.opacity(0.68)
    static let ink3 = Color.white.opacity(0.44)
    static let glassSolid = Color.white.opacity(0.10)
    static let rimHi = Color.white.opacity(0.85)
    static let rimMid = Color.white.opacity(0.22)
    static let rimLo = Color.white.opacity(0.10)
    static let screen = Color(red: 6 / 255, green: 8 / 255, blue: 24 / 255).opacity(0.30)
    static let ring = Color(red: 0.749, green: 0.878, blue: 1)
    static let glow = Color(red: 0.361, green: 0.667, blue: 1).opacity(0.75)
    static let accent = Color(red: 0.29, green: 0.659, blue: 1)
    static let onScreen = Color(red: 0.204, green: 0.878, blue: 0.478)
    static let focusedTop = Color(red: 0.365, green: 0.706, blue: 1)
    static let focusedBottom = Color(red: 0.039, green: 0.424, blue: 1)
    static let floatTag = Color(red: 88 / 255, green: 66 / 255, blue: 180 / 255).opacity(0.86)
    static let fullscreenTag = Color(red: 10 / 255, green: 108 / 255, blue: 1).opacity(0.9)
    static let floatRim = Color(red: 205 / 255, green: 190 / 255, blue: 1).opacity(0.6)
    static let windowBase = Color(red: 0.11, green: 0.114, blue: 0.137)
    static let chipFill = Color(red: 24 / 255, green: 26 / 255, blue: 40 / 255).opacity(0.72)
    static let solidFallback = Color(red: 0.165, green: 0.176, blue: 0.259)
    static let danger = Color(red: 0.31, green: 0.03, blue: 0.08).opacity(0.72)

    static var focusedGradient: LinearGradient {
        LinearGradient(colors: [focusedTop, focusedBottom], startPoint: .top, endPoint: .bottom)
    }

    /// `--glass`: linear-gradient(165deg, .17, .055 45%, .10)
    static var glassFill: LinearGradient {
        LinearGradient(stops: [.init(color: .white.opacity(0.17), location: 0),
                               .init(color: .white.opacity(0.055), location: 0.45),
                               .init(color: .white.opacity(0.10), location: 1)],
                       startPoint: UnitPoint(x: 0.37, y: 0), endPoint: UnitPoint(x: 0.63, y: 1))
    }

    /// The 1 px specular rim, bright where the light hits (top-left, then bottom-right).
    static var rim: LinearGradient {
        LinearGradient(stops: [.init(color: rimHi, location: 0), .init(color: rimLo, location: 0.22),
                               .init(color: .white.opacity(0.04), location: 0.5),
                               .init(color: rimLo, location: 0.74), .init(color: rimMid, location: 1)],
                       startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
    }

    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// How slabs are drawn. `live` uses real glass (macOS 26) or a SwiftUI material; `flat` draws the same
/// gradient and rim without any blur and is what most cards use, because the panel's backdrop is already blurred.
enum GlassFinish {
    case live, flat
}

/// A glass slab: the mockup's `.glass` primitive. Only a handful of large surfaces per screen use `.live`.
/// Flat slabs skip drop shadows: a shadow of a translucent fill needs an offscreen pass per card.
struct GlassSlab: ViewModifier {
    let radius: CGFloat
    var finish: GlassFinish = .flat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if reduceTransparency {
                    shape.fill(GlassPalette.solidFallback)
                } else if finish == .live && !GlassDesign.snapshotMode {
                    LiveGlass(shape: shape)
                } else {
                    shape.fill(GlassPalette.glassFill)
                        // Lower lens band: a soft light along the bottom edge.
                        .overlay(alignment: .bottom) {
                            shape.fill(LinearGradient(colors: [.clear, .white.opacity(0.07)],
                                                      startPoint: UnitPoint(x: 0.5, y: 0.7), endPoint: .bottom))
                        }
                }
            }
            .overlay { shape.strokeBorder(GlassPalette.rim, lineWidth: 1.2).allowsHitTesting(false) }
    }
}

private struct LiveGlass<S: Shape>: View {
    let shape: S

    var body: some View {
        if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.regular.tint(Color(red: 0.55, green: 0.62, blue: 1).opacity(0.08)), in: shape)
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(GlassPalette.glassFill)
            }
        }
    }
}

extension View {
    func glassSlab(_ radius: CGFloat, _ finish: GlassFinish = .flat) -> some View {
        modifier(GlassSlab(radius: radius, finish: finish))
    }

    /// `--glass-solid` chip: used for keys, pills, groups and action buttons.
    func glassChip(_ radius: CGFloat, fill: Color = GlassPalette.glassSolid) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape)
            .overlay {
                ZStack {
                    shape.strokeBorder(GlassPalette.rimLo, lineWidth: 1)
                    shape.strokeBorder(LinearGradient(colors: [GlassPalette.rimMid, .clear],
                                                      startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25)),
                                       lineWidth: 1)
                }
                .allowsHitTesting(false)
            }
    }

    /// The glowing glass selection ring the mockup springs between items.
    func glassRing(_ visible: Bool, radius: CGFloat, outset: CGFloat = 4) -> some View {
        overlay {
            if visible {
                RoundedRectangle(cornerRadius: radius + outset, style: .continuous)
                    .strokeBorder(GlassPalette.ring, lineWidth: 2.5)
                    .padding(-outset)
                    .shadow(color: GlassPalette.glow, radius: 12)
                    .shadow(color: GlassPalette.glow.opacity(0.5), radius: 3)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
    }
}

/// Workspace key badge (`.key`): rounded glyph in a small squircle, blue when focused.
struct GlassKeyBadge: View {
    let label: String
    var focused = false
    var size: CGFloat = 28

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.36, style: .continuous)
        Text(label)
            .font(GlassPalette.rounded(size * 0.57))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, size * 0.21)
            .frame(minWidth: size, minHeight: size, maxHeight: size)
            .background {
                if focused {
                    shape.fill(GlassPalette.focusedGradient)
                        .shadow(color: GlassPalette.focusedBottom.opacity(0.5), radius: 6, y: 3)
                } else {
                    shape.fill(GlassPalette.glassSolid)
                }
            }
            .overlay {
                shape.strokeBorder(focused ? Color.white.opacity(0.4) : GlassPalette.rimMid, lineWidth: focused ? 0.8 : 1)
            }
            .fixedSize()
    }
}

/// Keyboard cap (`.kc`).
struct GlassKeycap: View {
    let label: String
    var size: CGFloat = 20

    var body: some View {
        Text(label)
            .font(GlassPalette.rounded(size * 0.55, .semibold))
            .foregroundStyle(GlassPalette.ink)
            .lineLimit(1)
            .padding(.horizontal, size * 0.25)
            .frame(minWidth: size, minHeight: size, maxHeight: size)
            .glassChip(size * 0.3)
            .fixedSize()
    }
}

/// Floating / fullscreen badge (`.tag`). Narrow windows get a glyph instead of a word.
struct GlassWindowTags: View {
    let window: OverviewWindow
    var compact = false
    var height: CGFloat = 18

    var body: some View {
        HStack(spacing: 5) {
            if window.isFloating { tag(compact ? "◇" : "floating", fill: GlassPalette.floatTag) }
            if window.isFullscreen == true { tag(compact ? "⤢" : "fullscreen", fill: GlassPalette.fullscreenTag) }
        }
    }

    private func tag(_ text: String, fill: Color) -> some View {
        Text(text)
            .font(.system(size: height * 0.56, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 0 : height * 0.4)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
            .background(fill, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6) }
            .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            .fixedSize()
    }
}

/// App icon in a rounded tile (`.ico`).
struct GlassAppIcon: View {
    let image: NSImage
    var size: CGFloat

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.28), radius: 1.5, y: 1)
    }
}

/// Short app names, as the mockup prints them: "Google Chrome" → "Chrome", "T3 Code (Nightly)" → "T3 Code".
func glassShortName(_ name: String) -> String {
    var result = name
    if let paren = result.range(of: " (") { result = String(result[..<paren.lowerBound]) }
    for prefix in ["Google ", "Microsoft "] where result.hasPrefix(prefix) && result.count > prefix.count + 2 {
        result.removeFirst(prefix.count)
    }
    return result
}

/// A stable two-stop gradient for an app, for the tiny rail minis where a thumbnail would be unreadable.
func glassAppGradient(_ key: String) -> LinearGradient {
    var hash: UInt64 = 1469598103934665603
    for byte in key.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
    let hue = Double(hash % 360) / 360
    return LinearGradient(colors: [Color(hue: hue, saturation: 0.62, brightness: 0.95),
                                   Color(hue: (hue + 0.07).truncatingRemainder(dividingBy: 1), saturation: 0.72,
                                         brightness: 0.62)],
                          startPoint: .topLeading, endPoint: .bottomTrailing)
}

// MARK: - Platform-backed modifiers (tooltips, drag and drop) that ImageRenderer snapshots cannot draw

extension View {
    @MainActor @ViewBuilder
    func glassHelp(_ text: String) -> some View {
        if GlassDesign.snapshotMode { self } else { help(text) }
    }

    @MainActor @ViewBuilder
    func glassDropTarget(_ model: OverlayModel, isTargeted: Binding<Bool>?, enabled: Bool = true,
                         move: @escaping (UInt32) -> Void) -> some View {
        if GlassDesign.snapshotMode || !enabled {
            self
        } else {
            onDrop(of: [windowDragType], isTargeted: isTargeted) { providers in
                receiveWindowDrop(providers, model: model, move: move)
            }
        }
    }

    @MainActor @ViewBuilder
    func glassDragSource(_ window: OverviewWindow, model: OverlayModel) -> some View {
        if GlassDesign.snapshotMode {
            self
        } else {
            onDrag { windowDragProvider(window.id) } preview: {
                Image(nsImage: model.icon(for: window)).resizable().frame(width: 48, height: 48)
            }
        }
    }
}
