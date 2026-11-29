import Foundation

/// Shared contract between the AeroOverview app and the aero-swipe gesture daemon.
/// See CONTRACT.md. Do not change these values without updating both sides.
public enum OverviewIPC {
    /// Bundle identifier of AeroOverview.app.
    public static let bundleIdentifier = "local.aerooverview"
    /// App bundle name, installed to ~/Applications/AeroOverview.app.
    public static let appName = "AeroOverview"

    /// Distributed control notifications. Gesture samples use the local socket.
    public static let showNotification = Notification.Name("local.aerooverview.show")
    public static let hideNotification = Notification.Name("local.aerooverview.hide")
    public static let toggleNotification = Notification.Name("local.aerooverview.toggle")

    public static let configureNotification = Notification.Name("local.aerooverview.configure")
    public static let styleOption = "style"
    public static let debugLatencyOption = "debugLatency"
    public static let replayKeyOption = "replayKey"

    /// Command-line flags accepted by the AeroOverview executable.
    public static let showFlag = "--show"
    public static let hideFlag = "--hide"
    public static let toggleFlag = "--toggle"

    public static func post(_ name: Notification.Name, options: [String: String] = [:]) {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: options, deliverImmediately: true)
    }
}
