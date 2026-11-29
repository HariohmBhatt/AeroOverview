// Native translation of designs/glass.html ("Liquid Glass"). The views live in Designs/Glass/.
//
// - L1 (GlassOverviewView): every display gets a headed section; the panel's own display comes first at full
//   scale, the others follow at 76 % as unregistered copies. Occupied workspaces are glass cards whose area grows
//   with their window count, packed in balanced rows that keep workspace order; empty ones are pills in one tray.
// - L2 (GlassDetailView): a send rail of every workspace on top, the expanded glass panel with the workspace's
//   monitor-shaped screen and its windows, then the action bar and hint chip.
// - Materials: the panel's backdrop blur does the heavy lifting. Only the large chrome slabs (jump capsule, hint
//   chip, L2 rail, panel and action bar) use live glass (`glassEffect` on macOS 26, a SwiftUI material before);
//   cards, trays and pills draw the same gradient-and-rim glass without their own blur.
import AppKit
import SwiftUI

enum GlassDesign: OverviewSkin {
    static let chrome = OverviewChrome(
        backdropMaterial: .fullScreenUI,
        backdropBlurOpacity: 0.94,
        backdropTint: CGColor(red: 0.024, green: 0.031, blue: 0.086, alpha: 0.36),
        scrubRingColor: CGColor(red: 0.749, green: 0.878, blue: 1, alpha: 1),
        scrubRingWidth: 2.5,
        // The panel insets the ring 3 pt outside the item. 22 matches the cards and L2 windows, and stays under half
        // the height of the smallest registered item (an empty pill, at least 40 pt) so the path stays valid.
        scrubRingCornerRadius: 22,
        scrubRingGlowRadius: 14,
        transitionCardCornerRadius: 12
    )

    /// Test seam: render without NSView-backed hosts, anchors or live materials, for ImageRenderer snapshots.
    @MainActor static var snapshotMode = false

    static func overview(_ context: OverviewDesignContext) -> GlassOverviewView {
        GlassOverviewView(model: context.model, context: context)
    }

    static func detail(_ context: OverviewDesignContext) -> GlassDetailView {
        GlassDetailView(model: context.model, context: context)
    }

    /// The expanded glass panel, converted to the panel's bottom-left coordinates.
    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        let metrics = GlassDetailMetrics(size: context.screenSize, topInset: context.topInset,
                                         bottomInset: context.bottomInset)
        let panel = metrics.panel
        return CGRect(x: panel.minX, y: context.screenSize.height - panel.maxY,
                      width: max(1, panel.width), height: max(1, panel.height))
    }

    /// This display's section reads cards first (rows keep workspace order), then the empty tray.
    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? {
        guard let monitor = context.model.snapshot?.monitors.first(where: { $0.screenIndex == context.screenIndex })
        else { return nil }
        let workspaces = monitor.workspaces
        return workspaces.filter { !$0.windows.isEmpty }.map(\.id) + workspaces.filter(\.windows.isEmpty).map(\.id)
    }
}
