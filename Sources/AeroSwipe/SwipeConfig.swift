import Foundation

/// Gesture tuning. Defaults aim to feel like macOS's own four-finger Mission Control swipe.
///
/// Overrides, later wins:
///   1. `~/.config/aerooverview/swipe.conf` (or the path in `AERO_SWIPE_CONFIG`): `key = value` lines, `#` comments.
///   2. Environment variables `AERO_SWIPE_<KEY>` with the key upper-cased, e.g. `AERO_SWIPE_MIN_TRAVEL=10`.
/// Keys: fingers, start_slop, min_travel, max_duration, vertical_ratio, horizontal_cancel, finger_tolerance, lift_gap,
///       debounce, invert_y.
public struct SwipeConfig: Equatable, Sendable {
    /// Number of fingers that must be touching.
    public var fingers = 4
    /// Vertical travel in millimetres needed to start an interactive gesture.
    public var startSlop = 2.5
    /// Vertical travel in millimetres needed for the discrete fallback.
    public var minTravel = 12.0
    /// Time window for detecting the initial motion after fingers rest on the trackpad.
    public var maxDuration = 0.6
    /// "Mostly vertical": |dy| must be at least this multiple of |dx| (2.0 ≈ within 27° of vertical).
    public var verticalRatio = 2.0
    /// Sideways travel (mm) that, when it dominates, cancels the gesture until all fingers lift.
    public var horizontalCancel = 15.0
    /// Time for the remaining fingers to lift after the first finger leaves.
    public var fingerTolerance = 0.08
    /// A pause in frames this long (s) is treated as "all fingers lifted".
    public var liftGap = 0.25
    /// Minimum seconds between two identical actions (show/show or hide/hide).
    public var debounce = 0.4
    /// Flip the vertical axis (in case a device reports y downward).
    public var invertY = false

    public init() {}

    public static let keys = ["fingers", "start_slop", "min_travel", "max_duration", "vertical_ratio", "horizontal_cancel",
                              "finger_tolerance", "lift_gap", "debounce", "invert_y"]

    /// Applies one `key = value` override. Returns an error message for unknown keys or bad values.
    @discardableResult
    public mutating func apply(key rawKey: String, value rawValue: String) -> String? {
        let key = rawKey.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "-", with: "_")
        let value = rawValue.trimmingCharacters(in: .whitespaces)
        func num(_ range: ClosedRange<Double>) -> Double? {
            guard let d = Double(value), range.contains(d) else { return nil }
            return d
        }
        switch key {
        case "fingers":
            guard let n = Int(value), (2...5).contains(n) else { return "fingers must be 2...5" }
            fingers = n
        case "start_slop":
            guard let d = num(0.5...20) else { return "start_slop must be 0.5...20 (mm)" }
            startSlop = d
        case "min_travel":
            guard let d = num(1...100) else { return "min_travel must be 1...100 (mm)" }
            minTravel = d
        case "max_duration":
            guard let d = num(0.05...5) else { return "max_duration must be 0.05...5 (s)" }
            maxDuration = d
        case "vertical_ratio":
            guard let d = num(0...20) else { return "vertical_ratio must be 0...20" }
            verticalRatio = d
        case "horizontal_cancel":
            guard let d = num(1...200) else { return "horizontal_cancel must be 1...200 (mm)" }
            horizontalCancel = d
        case "finger_tolerance":
            guard let d = num(0...1) else { return "finger_tolerance must be 0...1 (s)" }
            fingerTolerance = d
        case "lift_gap":
            guard let d = num(0.02...5) else { return "lift_gap must be 0.02...5 (s)" }
            liftGap = d
        case "debounce":
            guard let d = num(0...5) else { return "debounce must be 0...5 (s)" }
            debounce = d
        case "invert_y":
            switch value.lowercased() {
            case "1", "true", "yes", "on": invertY = true
            case "0", "false", "no", "off": invertY = false
            default: return "invert_y must be true/false"
            }
        default:
            return "unknown key '\(rawKey)'"
        }
        return nil
    }

    /// Parses config-file text. Returns the problems found (the valid lines are still applied).
    @discardableResult
    public mutating func apply(fileContents: String) -> [String] {
        var problems: [String] = []
        for (i, line) in fileContents.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let content = line.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            let trimmed = content.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let parts = trimmed.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { problems.append("line \(i + 1): expected key = value"); continue }
            if let err = apply(key: parts[0], value: parts[1]) { problems.append("line \(i + 1): \(err)") }
        }
        return problems
    }

    /// Applies `AERO_SWIPE_<KEY>` environment overrides.
    @discardableResult
    public mutating func apply(environment: [String: String]) -> [String] {
        var problems: [String] = []
        for key in Self.keys {
            let name = "AERO_SWIPE_" + key.uppercased()
            if let value = environment[name], let err = apply(key: key, value: value) {
                problems.append("\(name): \(err)")
            }
        }
        return problems
    }

    public static func defaultFilePath(environment: [String: String]) -> String {
        if let p = environment["AERO_SWIPE_CONFIG"], !p.isEmpty { return (p as NSString).expandingTildeInPath }
        return (NSHomeDirectory() as NSString).appendingPathComponent(".config/aerooverview/swipe.conf")
    }

    /// Defaults ← config file ← environment.
    public static func load(environment: [String: String] = ProcessInfo.processInfo.environment) -> (SwipeConfig, [String]) {
        var config = SwipeConfig()
        var problems: [String] = []
        let path = defaultFilePath(environment: environment)
        if let text = try? String(contentsOfFile: path, encoding: .utf8) {
            problems += config.apply(fileContents: text).map { "\(path): \($0)" }
        }
        problems += config.apply(environment: environment)
        return (config, problems)
    }

    public var summary: String {
        "fingers=\(fingers) start_slop=\(startSlop)mm min_travel=\(minTravel)mm max_duration=\(maxDuration)s vertical_ratio=\(verticalRatio) "
            + "horizontal_cancel=\(horizontalCancel)mm finger_tolerance=\(fingerTolerance)s lift_gap=\(liftGap)s "
            + "debounce=\(debounce)s invert_y=\(invertY)"
    }
}
