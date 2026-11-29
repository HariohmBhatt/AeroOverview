enum ClassicDesign: OverviewSkin {
    static let chrome = OverviewChrome.classic

    static func overview(_ context: OverviewDesignContext) -> OverlayView {
        OverlayView(model: context.model, geometry: context.geometry,
                    screenIndex: context.screenIndex, screenName: context.screenName, screenWidth: context.screenSize.width,
                    topInset: context.topInset, bottomInset: context.bottomInset,
                    close: context.close, open: context.open, move: context.move)
    }

    static func detail(_ context: OverviewDesignContext) -> WorkspaceDetailView {
        WorkspaceDetailView(model: context.model, geometry: context.geometry,
                            topInset: context.topInset, bottomInset: context.bottomInset,
                            go: context.go, act: context.act, cycleApp: context.cycleApp,
                            backAndForth: context.backAndForth, close: context.close, move: context.move)
    }
}
