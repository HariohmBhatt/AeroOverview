import CoreGraphics
import ScreenCaptureKit

struct ThumbnailRequest {
    let id: CGWindowID
    let pixels: CGSize
}

enum ThumbnailCapture {
    static func refresh(
        _ requests: [ThumbnailRequest],
        receive: @escaping @MainActor (CGWindowID, CGImage?) -> Void
    ) async throws {
        guard !requests.isEmpty, !Task.isCancelled else { return }

        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        let available = Dictionary(uniqueKeysWithValues: content.windows.map { ($0.windowID, $0) })

        await withTaskGroup(of: (CGWindowID, CGImage?).self) { group in
            var pending = requests.makeIterator()
            for _ in 0..<3 {
                guard let request = pending.next() else { break }
                let window = available[request.id]
                group.addTask {
                    (request.id, await image(for: window, fitting: request.pixels))
                }
            }

            for await (id, image) in group {
                guard !Task.isCancelled else {
                    group.cancelAll()
                    break
                }
                await receive(id, image)
                if let request = pending.next() {
                    let window = available[request.id]
                    group.addTask {
                        (request.id, await Self.image(for: window, fitting: request.pixels))
                    }
                }
            }
        }
    }

    private static func image(for window: SCWindow?, fitting pixels: CGSize) async -> CGImage? {
        guard let window, !Task.isCancelled else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let size = WindowTileLayout.fit(filter.contentRect.size, in: pixels)
        guard size.width >= 1, size.height >= 1 else { return nil }

        let configuration = SCStreamConfiguration()
        configuration.width = Int(size.width)
        configuration.height = Int(size.height)
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }
}
