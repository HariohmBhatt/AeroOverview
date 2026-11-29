import AppKit

enum AnimationStyle: String, CaseIterable {
    case zoom, rise, depth, fade
}

struct OverviewSettings {
    var style = AnimationStyle.zoom
    var design = OverviewDesign.classic
    var travelMM = 70.0
    var commitProgress = 0.35
    var flingMMPerSecond = 180.0
    var debugLatency = false
    var scrubMM = 18.0
    var closedHorizontal = false
    var designSwitcher = false
    var menuBar = true

    func commits(travel: Double, velocity: Double) -> Bool {
        travel / travelMM >= commitProgress || velocity >= flingMMPerSecond
    }

    static let fileURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/aerooverview/overview.conf")

    static func load(styleOverride: AnimationStyle?, debugLatency: Bool, from url: URL = fileURL) -> Self {
        var settings = Self()
        if let contents = try? String(contentsOf: url, encoding: .utf8) {
            for line in contents.split(whereSeparator: \.isNewline) {
                guard let setting = assignment(in: line), !setting.value.isEmpty else { continue }
                let value = setting.value.trimmingCharacters(in: .whitespaces).lowercased()
                switch setting.key {
                case "style":
                    settings.style = AnimationStyle(rawValue: value) ?? settings.style
                case "design":
                    settings.design = OverviewDesign(name: value) ?? settings.design
                case "travel_mm":
                    if let number = Double(value), (10...200).contains(number) { settings.travelMM = number }
                case "commit_progress":
                    if let number = Double(value), (0.05...0.95).contains(number) { settings.commitProgress = number }
                case "fling_mm_per_second":
                    if let number = Double(value), (20...2000).contains(number) { settings.flingMMPerSecond = number }
                case "scrub_mm":
                    if let number = Double(value), (3...100).contains(number) { settings.scrubMM = number }
                case "design_switcher":
                    settings.designSwitcher = ["on", "true", "yes", "1"].contains(value)
                case "menu_bar":
                    switch value {
                    case "on", "true", "yes", "1": settings.menuBar = true
                    case "off", "false", "no", "0": settings.menuBar = false
                    default: break
                    }
                case "closed_horizontal":
                    settings.closedHorizontal = value == "workspace"
                case "debug_latency":
                    settings.debugLatency = ["true", "yes", "1"].contains(value)
                default:
                    break
                }
            }
        }
        if let styleOverride { settings.style = styleOverride }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { settings.style = .fade }
        settings.debugLatency = settings.debugLatency || debugLatency
        return settings
    }

    static func createFileIfMissing(at url: URL = fileURL) throws {
        let defaults = Self()
        let contents = """
        # Uncomment a line to override the default.
        # design = \(defaults.design.rawValue)
        # style = \(defaults.style.rawValue)
        # travel_mm = \(defaults.travelMM)
        # commit_progress = \(defaults.commitProgress)
        # fling_mm_per_second = \(defaults.flingMMPerSecond)
        # scrub_mm = \(defaults.scrubMM)
        # closed_horizontal = off
        # design_switcher = off
        # debug_latency = off
        # menu_bar = on

        """
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            try Data(contents.utf8).write(to: url, options: .withoutOverwriting)
        } catch CocoaError.fileWriteFileExists {
            // The editor should open the user's existing file.
        }
    }

    static func persistDesign(_ design: OverviewDesign, to configURL: URL = fileURL) throws {
        let url = configURL.resolvingSymlinksInPath()
        let contents: String
        do {
            contents = try String(contentsOf: url, encoding: .utf8)
        } catch CocoaError.fileReadNoSuchFile {
            contents = ""
        }
        var updated = contents
        if let value = contents.split(whereSeparator: \.isNewline).compactMap(assignment)
            .last(where: { $0.key == "design" })?.value {
            let start = value.firstIndex { !$0.isWhitespace } ?? value.endIndex
            let end = value.lastIndex { !$0.isWhitespace }.map { value.index(after: $0) } ?? start
            updated.replaceSubrange(start..<end, with: design.rawValue)
        } else {
            let newline = String(contents.first(where: \.isNewline) ?? "\n")
            if let last = contents.last, !last.isNewline { updated += newline }
            updated += "design = \(design.rawValue)\(newline)"
        }
        guard updated != contents else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try updated.write(to: url, atomically: true, encoding: .utf8)
    }

    private static func assignment(in line: Substring) -> (key: String, value: Substring)? {
        let parts = line.prefix { $0 != "#" }.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        return (parts[0].trimmingCharacters(in: .whitespaces).lowercased(), parts[1])
    }
}

struct OverviewSpring {
    let target: Double
    let position: Double
    let velocity: Double
    let start: Double

    func sample(at time: Double) -> (position: Double, settled: Bool) {
        let elapsed = max(0, time - start)
        // Closed form of a critically damped spring, independent of display refresh rate.
        let omega = 17.0
        let offset = position - target
        let slope = velocity + omega * offset
        let decay = exp(-omega * elapsed)
        let displacement = (offset + slope * elapsed) * decay
        let speed = (velocity - omega * slope * elapsed) * decay
        return (target + displacement, abs(displacement) < 0.001 && abs(speed) < 0.02)
    }
}

func rubberBandedProgress(_ progress: Double) -> Double {
    func resistance(_ excess: Double) -> Double { 0.16 * excess / (0.23 + excess) }
    if progress > 1 { return 1 + resistance(progress - 1) }
    if progress < 0 { return -resistance(-progress) }
    return progress
}
