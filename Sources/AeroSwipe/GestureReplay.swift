import Foundation
import OverviewIPC

enum GestureReplay: String {
    case up, down, left, right, tap, cancel, short

    func run() -> Bool {
        guard let sender = GestureSender() else {
            Log.info("could not create gesture sender")
            return false
        }

        var recognizer = SwipeRecognizer()
        let id = UInt64.random(in: 1...UInt64.max)
        let direction = SwipeDirection(rawValue: rawValue) ?? .up
        let start = DispatchTime.now().uptimeNanoseconds
        let interval: UInt64 = 8_333_333
        let steps = self == .tap ? 14 : 54
        var sent = 0
        let distance: Double
        switch self {
        case .tap: distance = 0
        case .short: distance = 10
        case .cancel: distance = 20
        case .left, .right: distance = 18
        case .up, .down: distance = 48
        }

        for index in 0...steps + 1 {
            let target = start + UInt64(index) * interval
            let now = DispatchTime.now().uptimeNanoseconds
            if now < target { Thread.sleep(forTimeInterval: Double(target - now) / 1e9) }
            let timestamp = DispatchTime.now().uptimeNanoseconds
            let phase = min(1, Double(index) / Double(steps))
            let travel = distance * (1 - cos(.pi * phase)) / 2
            let fingers = index <= steps ? 4 : (self == .cancel ? 5 : 0)
            if let event = recognizer.process(timestamp: Double(timestamp - start) / 1e9,
                                              touching: fingers,
                                              x: direction.isHorizontal ? direction.sign * travel : 0,
                                              y: direction.isHorizontal ? 0 : direction.sign * travel) {
                guard sender.send(GestureFrame(id: id, timestamp: timestamp, event: event)) else {
                    Log.info("could not reach the resident AeroOverview gesture socket")
                    return false
                }
                sent += 1
            }
        }
        print("Sent \(sent) frames for \(rawValue), gesture \(id)")
        return true
    }
}
