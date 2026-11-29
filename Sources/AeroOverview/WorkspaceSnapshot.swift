import Foundation

struct OverviewWindow: Decodable, Equatable, Identifiable {
    let id: UInt32
    let appName: String
    let bundleID: String?
    let title: String?
    var layout: String? = nil
    var isFullscreen: Bool? = nil

    var isFloating: Bool { layout == "floating" }

    var layoutName: String {
        switch layout {
        case "h_tiles": return "Horizontal tiles"
        case "v_tiles": return "Vertical tiles"
        case "h_accordion": return "Horizontal accordion"
        case "v_accordion": return "Vertical accordion"
        case "floating": return "Floating"
        case nil: return "Unknown layout"
        default: return layout ?? ""
        }
    }

    var displayTitle: String {
        guard let title, !title.isEmpty else { return appName }
        return title
    }

    enum CodingKeys: String, CodingKey {
        case id = "window-id"
        case appName = "app-name"
        case bundleID = "app-bundle-id"
        case title = "window-title"
        case layout = "window-layout"
        case isFullscreen = "window-is-fullscreen"
    }
}

struct OverviewWorkspace: Equatable, Identifiable {
    let id: String
    let isFocused: Bool
    let isVisible: Bool
    let windows: [OverviewWindow]
}

struct OverviewMonitor: Equatable, Identifiable {
    let id: Int
    let screenIndex: Int
    let workspaces: [OverviewWorkspace]
}

struct WorkspaceSnapshot: Equatable {
    let monitors: [OverviewMonitor]

    var workspaces: [OverviewWorkspace] { monitors.flatMap(\.workspaces) }

    static func decode(monitors: Data, workspaces: Data, windows: Data) throws -> Self {
        let decoder = JSONDecoder()
        let monitorRows = try decoder.decode([MonitorRow].self, from: monitors)
        let workspaceRows = try decoder.decode([WorkspaceRow].self, from: workspaces)
        let windowRows = try decoder.decode([WindowRow].self, from: windows)
        let windowsByWorkspace = Dictionary(grouping: windowRows, by: \.workspace)
        let workspacesByMonitor = Dictionary(grouping: workspaceRows, by: \.monitorID)

        return try Self(monitors: monitorRows.map { monitor in
            guard monitor.screenNumber > 0 else {
                throw DecodingError.dataCorrupted(.init(
                    codingPath: [MonitorRow.CodingKeys.screenNumber],
                    debugDescription: "The AppKit screen number must be at least 1."
                ))
            }
            return OverviewMonitor(
                id: monitor.id,
                screenIndex: monitor.screenNumber - 1,
                workspaces: workspacesByMonitor[monitor.id, default: []].map { workspace in
                    OverviewWorkspace(
                        id: workspace.name,
                        isFocused: workspace.isFocused,
                        isVisible: workspace.isVisible,
                        windows: windowsByWorkspace[workspace.name, default: []].map(\.window)
                    )
                }
            )
        })
    }

    private struct MonitorRow: Decodable {
        let id: Int
        let screenNumber: Int

        enum CodingKeys: String, CodingKey {
            case id = "monitor-id"
            case screenNumber = "monitor-appkit-nsscreen-screens-id"
        }
    }

    private struct WorkspaceRow: Decodable {
        let name: String
        let monitorID: Int
        let isFocused: Bool
        let isVisible: Bool

        enum CodingKeys: String, CodingKey {
            case name = "workspace"
            case monitorID = "monitor-id"
            case isFocused = "workspace-is-focused"
            case isVisible = "workspace-is-visible"
        }
    }

    private struct WindowRow: Decodable {
        let workspace: String
        let window: OverviewWindow

        enum CodingKeys: String, CodingKey {
            case workspace
        }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            workspace = try values.decode(String.self, forKey: .workspace)
            window = try OverviewWindow(from: decoder)
        }
    }
}
