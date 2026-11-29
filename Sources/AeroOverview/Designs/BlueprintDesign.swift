import AppKit
import SwiftUI

enum BlueprintDesign: OverviewSkin {
    static let chrome = OverviewChrome(
        backdropMaterial: .hudWindow,
        backdropBlurOpacity: 0.82,
        backdropTint: CGColor(red: 0.018, green: 0.045, blue: 0.096, alpha: 0.76),
        scrubRingColor: CGColor(red: 0.13, green: 0.83, blue: 0.93, alpha: 1),
        scrubRingWidth: 2,
        scrubRingCornerRadius: 3,
        scrubRingGlowRadius: 8,
        transitionCardCornerRadius: 3
    )

    static func overview(_ context: OverviewDesignContext) -> some View {
        BlueprintOverview(context: context)
    }

    static func detail(_ context: OverviewDesignContext) -> some View {
        BlueprintDetail(context: context)
    }

    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        CGRect(origin: .zero, size: context.screenSize)
    }

    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? {
        let workspaces = context.model.snapshot?.monitors
            .first { $0.screenIndex == context.screenIndex }?.workspaces ?? []
        return BlueprintWorkspaceIndex(workspaces).readingOrder
    }
}

struct BlueprintWorkspaceIndex {
    let populated: [OverviewWorkspace]
    let empty: [OverviewWorkspace]

    init(_ workspaces: [OverviewWorkspace]) {
        populated = workspaces.filter { !$0.windows.isEmpty }
        empty = workspaces.filter(\.windows.isEmpty)
    }

    var readingOrder: [String] {
        populated.map(\.id) + empty.map(\.id)
    }
}

enum BlueprintInk {
    static let deep = Color(red: 0.02, green: 0.056, blue: 0.117)
    static let panel = Color(red: 0.028, green: 0.077, blue: 0.155)
    static let strip = Color(red: 0.052, green: 0.120, blue: 0.238)
    static let well = Color(red: 0.036, green: 0.085, blue: 0.163)
    static let text = Color(red: 0.94, green: 0.98, blue: 1)
    static let muted = Color(red: 0.60, green: 0.74, blue: 0.85)
    static let cyan = Color(red: 0.49, green: 0.83, blue: 0.99)
    static let line = Color(red: 0.22, green: 0.74, blue: 0.97)
    static let selection = Color(red: 0.13, green: 0.83, blue: 0.93)
    static let amber = Color(red: 0.98, green: 0.75, blue: 0.14)
    static let mint = Color(red: 0.18, green: 0.83, blue: 0.75)
    static let rose = Color(red: 0.98, green: 0.49, blue: 0.58)

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func frame(_ color: Color = line.opacity(0.30), radius: CGFloat = 4) -> some View {
        RoundedRectangle(cornerRadius: radius).strokeBorder(color)
            .allowsHitTesting(false)
    }
}

struct BlueprintPaper: View {
    let topInset: CGFloat
    let bottomInset: CGFloat

    var body: some View {
        LinearGradient(
            colors: [BlueprintInk.strip.opacity(0.68), BlueprintInk.deep.opacity(0.82)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay { BlueprintGrid(step: 20, majorEvery: 5) }
        .overlay {
            Canvas { context, size in
                let left: CGFloat = 25
                let top = topInset + 20
                let right = size.width - left
                let bottom = size.height - bottomInset - 12
                guard right > left, bottom > top else { return }
                var rule = Path(CGRect(x: left, y: top, width: right - left, height: bottom - top))
                var smallTicks = Path()
                for x in stride(from: 20, to: Int(right - left), by: 20) {
                    let point = left + CGFloat(x)
                    let major = x.isMultiple(of: 100)
                    let tick = CGPoint(x: point, y: top - (major ? 8 : 4))
                    smallTicks.move(to: tick)
                    smallTicks.addLine(to: CGPoint(x: point, y: top))
                    if major && point < right - 24 {
                        context.draw(rulerLabel(x), at: CGPoint(x: point + 4, y: top - 8), anchor: .leading)
                    }
                }
                for y in stride(from: 20, to: Int(bottom - top), by: 20) {
                    let point = top + CGFloat(y)
                    let major = y.isMultiple(of: 100)
                    smallTicks.move(to: CGPoint(x: left - (major ? 5 : 3), y: point))
                    smallTicks.addLine(to: CGPoint(x: left, y: point))
                    if major {
                        context.draw(rulerLabel(y), at: CGPoint(x: left - 6, y: point), anchor: .trailing)
                    }
                }
                for corner in [CGPoint(x: left, y: top), CGPoint(x: left, y: bottom),
                               CGPoint(x: right, y: top), CGPoint(x: right, y: bottom)] {
                    rule.move(to: CGPoint(x: corner.x - 5, y: corner.y))
                    rule.addLine(to: CGPoint(x: corner.x + 5, y: corner.y))
                    rule.move(to: CGPoint(x: corner.x, y: corner.y - 5))
                    rule.addLine(to: CGPoint(x: corner.x, y: corner.y + 5))
                }
                context.stroke(rule, with: .color(BlueprintInk.line.opacity(0.36)), lineWidth: 1)
                context.stroke(smallTicks, with: .color(BlueprintInk.line.opacity(0.46)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func rulerLabel(_ value: Int) -> Text {
        Text(String(value)).font(BlueprintInk.mono(8)).foregroundStyle(BlueprintInk.cyan.opacity(0.64))
    }
}

struct BlueprintGrid: View {
    let step: Int
    var majorEvery = 0

    var body: some View {
        Canvas { context, size in
            var minor = Path()
            var major = Path()
            for x in stride(from: step, to: Int(size.width), by: step) {
                addLine(from: CGPoint(x: x, y: 0), to: CGPoint(x: CGFloat(x), y: size.height),
                        major: isMajor(x), to: &minor, and: &major)
            }
            for y in stride(from: step, to: Int(size.height), by: step) {
                addLine(from: CGPoint(x: 0, y: y), to: CGPoint(x: size.width, y: CGFloat(y)),
                        major: isMajor(y), to: &minor, and: &major)
            }
            context.stroke(minor, with: .color(BlueprintInk.line.opacity(0.061)), lineWidth: 1)
            context.stroke(major, with: .color(BlueprintInk.line.opacity(0.138)), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func isMajor(_ coordinate: Int) -> Bool {
        majorEvery > 0 && (coordinate / step).isMultiple(of: majorEvery)
    }

    private func addLine(from start: CGPoint, to end: CGPoint, major isMajor: Bool,
                         to minor: inout Path, and major: inout Path) {
        if isMajor {
            major.move(to: start)
            major.addLine(to: end)
        } else {
            minor.move(to: start)
            minor.addLine(to: end)
        }
    }
}

struct BlueprintReticle: View {
    var color = BlueprintInk.selection

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let arm = min(12, rect.width / 4, rect.height / 3)
            guard arm > 0 else { return }
            var marks = Path()
            for (x, dx) in [(rect.minX, arm), (rect.maxX, -arm)] {
                for (y, dy) in [(rect.minY, arm), (rect.maxY, -arm)] {
                    marks.move(to: CGPoint(x: x + dx, y: y))
                    marks.addLine(to: CGPoint(x: x, y: y))
                    marks.addLine(to: CGPoint(x: x, y: y + dy))
                }
            }
            context.stroke(Path(roundedRect: rect, cornerRadius: 3), with: .color(color), lineWidth: 1)
            context.stroke(marks, with: .color(BlueprintInk.text), lineWidth: 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct BlueprintBadge: View {
    let title: String
    var color = BlueprintInk.cyan
    var filled = false

    var body: some View {
        Text(title)
            .font(BlueprintInk.mono(10, .semibold))
            .foregroundStyle(filled ? BlueprintInk.deep : color)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(filled ? color : BlueprintInk.deep.opacity(0.94), in: RoundedRectangle(cornerRadius: 2))
            .overlay { BlueprintInk.frame(color.opacity(0.54), radius: 2) }
            .fixedSize()
    }
}

struct BlueprintHeader<Trailing: View>: View {
    let context: OverviewDesignContext
    let level: String
    let path: String
    var detail = false
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(BlueprintInk.cyan)
                .frame(width: 32, height: 32)
                .background(BlueprintInk.line.opacity(0.11))
                .overlay { BlueprintInk.frame(BlueprintInk.line.opacity(0.70), radius: 3) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("TILING BLUEPRINT")
                    .font(BlueprintInk.mono(15, .bold)).tracking(1.3)
                    .foregroundStyle(BlueprintInk.text)
                Text("AeroOverview")
                    .font(BlueprintInk.mono(11))
                    .foregroundStyle(BlueprintInk.muted)
            }
            .fixedSize()
            BlueprintBadge(title: level, color: detail ? BlueprintInk.amber : BlueprintInk.selection)
            HStack(spacing: 10) {
                BlueprintBadge(title: "PATH")
                Text(path)
                    .font(BlueprintInk.mono(12))
                    .foregroundStyle(BlueprintInk.cyan)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(BlueprintInk.deep)
            .overlay { BlueprintInk.frame() }
            trailing()
            Button(action: context.close) {
                Text("Close  Esc")
                    .font(BlueprintInk.mono(11, .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(BlueprintInk.strip)
                    .overlay { BlueprintInk.frame() }
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel("Close overview, Escape")
        }
        .padding(.horizontal, 14)
        .frame(height: 55)
        .background(BlueprintInk.panel)
        .overlay(alignment: .leading) { BlueprintInk.line.frame(width: 3) }
        .overlay { BlueprintInk.frame() }
    }
}

struct BlueprintStrip: View {
    let title: String
    var detail: String = ""
    var height: CGFloat = 32
    var color = BlueprintInk.cyan

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(BlueprintInk.mono(11, .semibold)).tracking(0.7).foregroundStyle(color)
            Spacer(minLength: 4)
            if !detail.isEmpty {
                Text(detail).font(BlueprintInk.mono(10)).foregroundStyle(BlueprintInk.muted)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .frame(height: height)
        .background(BlueprintInk.strip)
        .overlay(alignment: .bottom) { BlueprintInk.line.opacity(0.28).frame(height: 1) }
    }
}

struct BlueprintHUD: View {
    let level: String
    let hint: String

    var body: some View {
        HStack(spacing: 11) {
            BlueprintBadge(title: level, color: level == "L2" ? BlueprintInk.amber : BlueprintInk.selection)
            Text(hint)
                .font(BlueprintInk.mono(12))
                .foregroundStyle(BlueprintInk.text)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(BlueprintInk.deep.opacity(0.96))
        .overlay { BlueprintInk.frame(BlueprintInk.line.opacity(0.51)) }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }
}

struct BlueprintTarget: View {
    let context: OverviewDesignContext
    let workspace: OverviewWorkspace
    let monitorID: Int
    var schedule = false
    var selected = false
    var current = false
    var disabled = false
    let action: () -> Void

    @State private var targeted = false
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 3) {
                    Text(workspace.id).font(BlueprintInk.mono(13, .bold))
                        .foregroundStyle(current ? BlueprintInk.amber : BlueprintInk.text)
                    Spacer(minLength: 0)
                    if !schedule { Text("M\(monitorID)").font(BlueprintInk.mono(9)) }
                }
                Text(statusLabel).font(BlueprintInk.mono(9))
            }
            .foregroundStyle(targeted ? BlueprintInk.mint : BlueprintInk.muted)
            .lineLimit(1)
            .padding(.horizontal, schedule ? 5 : 7)
            .frame(height: schedule ? 34 : 42)
            .background(targeted ? BlueprintInk.mint.opacity(0.17)
                        : hovered || selected ? BlueprintInk.strip : BlueprintInk.well)
            .overlay { BlueprintInk.frame(border, radius: 3) }
            .overlay {
                if selected && !context.model.scrubbing { BlueprintReticle() }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled || current)
        .accessibilityLabel(schedule ? "Send to workspace \(workspace.id)" : "Open workspace \(workspace.id)")
        .accessibilityValue(status)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .onHover { hovered = $0 }
        .onDrop(of: [windowDragType], isTargeted: $targeted) { providers in
            receiveWindowDrop(providers, model: context.model) { context.move($0, workspace.id) }
        }
    }

    private var border: Color {
        if targeted { return BlueprintInk.mint }
        if current { return BlueprintInk.amber.opacity(0.48) }
        return BlueprintInk.line.opacity(hovered ? 0.66 : 0.25)
    }

    private var statusLabel: String {
        if schedule {
            if current && !targeted { return "HERE" }
            if !targeted && workspace.isVisible { return workspace.isFocused ? "FOCUS" : "LIVE" }
        }
        return status
    }

    private var status: String {
        if targeted { return "DROP" }
        if current { return "CURRENT" }
        if workspace.isFocused { return "FOCUSED" }
        if workspace.isVisible { return "VISIBLE" }
        return workspace.windows.isEmpty ? "EMPTY" : "\(workspace.windows.count) WIN"
    }
}
