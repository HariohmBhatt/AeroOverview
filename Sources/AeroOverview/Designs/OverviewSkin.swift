import AppKit
import SwiftUI

@MainActor
struct OverviewDesignContext {
    let model: OverlayModel
    var geometry: TransitionGeometry
    let screenIndex: Int
    let screenName: String
    let screenSize: CGSize
    let topInset: CGFloat
    let bottomInset: CGFloat
    let close: () -> Void
    let open: (AeroSpaceClient.Action) -> Void
    let move: (UInt32, String) -> Void
    let go: (WorkspaceWindow) -> Void
    let act: (AeroSpaceClient.WindowAction) -> Void
    let cycleApp: () -> Void
    let backAndForth: () -> Void
}

struct OverviewChrome {
    var backdropMaterial: NSVisualEffectView.Material? = .hudWindow
    var backdropBlurOpacity: CGFloat = 1
    var backdropTint = CGColor(red: 0.027, green: 0.037, blue: 0.061, alpha: 0.62)
    var scrubRingColor = CGColor(red: 0.51, green: 0.75, blue: 1, alpha: 1)
    var scrubRingWidth: CGFloat = 2
    var scrubRingCornerRadius: CGFloat = 12
    var scrubRingGlowRadius: CGFloat = 0
    var transitionCardCornerRadius: CGFloat = 0

    static let classic = Self()
}

@MainActor
protocol OverviewSkin {
    associatedtype Overview: View
    associatedtype Detail: View

    static var chrome: OverviewChrome { get }
    static func overview(_ context: OverviewDesignContext) -> Overview
    static func detail(_ context: OverviewDesignContext) -> Detail
    static func detailFrame(_ context: OverviewDesignContext) -> CGRect
    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]?
}

extension OverviewSkin {
    static func detailFrame(_ context: OverviewDesignContext) -> CGRect {
        WorkspaceDetailView.surfaceFrame(in: context.screenSize, topInset: context.topInset,
                                         bottomInset: context.bottomInset)
    }

    static func workspaceOrder(_ context: OverviewDesignContext) -> [String]? { nil }

    static func hostedViews(_ context: OverviewDesignContext, design: OverviewDesign) -> (AnyView, AnyView) {
        (AnyView(overview(context).id(design)), AnyView(detail(context).id(design)))
    }
}
