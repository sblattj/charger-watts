// Reads the charger data and turns it into menu text.
// Same rules and same wording as charger-watts.30s.sh; test/run.sh compares the two.
import Foundation
import IOKit

struct WeakChargerRule {
    static let nearLimitPercent = 80   // live draw at least this much of the rating
    static let dropPoints = 3          // battery points lost while near the limit
    static let maxGapSeconds = 300     // a longer gap (sleep) starts over

    private var top: Int?
    private var last = 0

    /// The highest percent of this run when the warning applies, else nil.
    mutating func check(percent: Int?, watts: Int?, draw: Int?, now: Int) -> Int? {
        guard let percent, let watts, let draw, draw >= watts * 10 * Self.nearLimitPercent else {
            top = nil
            return nil
        }
        var newTop = percent
        if let top, now - last <= Self.maxGapSeconds { newTop = max(newTop, top) }
        top = newTop
        last = now
        return newTop - percent >= Self.dropPoints ? newTop : nil
    }

    mutating func reset() { top = nil }
}

struct MenuText {
    var title: String
    var lines: [String]
}

func readBattery() -> [String: Any]? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    var props: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return nil }
    return props?.takeRetainedValue() as? [String: Any]
}

func readSample(_ path: String) -> [String: Any]? {
    guard let data = FileManager.default.contents(atPath: path),
          let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]]
    else { return nil }
    return list.first
}

func menuText(_ battery: [String: Any]?, rule: inout WeakChargerRule, now: Int) -> MenuText {
    guard let battery, let connected = battery["ExternalConnected"] as? Bool else {
        return MenuText(title: "AC", lines: ["No battery in this Mac, so macOS has no charger data"])
    }
    func num(_ dict: [String: Any]?, _ key: String) -> Int? {
        guard let n = (dict?[key] as? NSNumber)?.int64Value, n > 0 else { return nil }
        return Int(n)
    }
    let percent = num(battery, "MaxCapacity").map { (num(battery, "CurrentCapacity") ?? 0) * 100 / $0 }
    let at = percent.map { ", \($0)%" } ?? ""

    guard connected else {
        rule.reset()
        return MenuText(title: "batt", lines: ["No charger connected", "Battery: on battery\(at)"])
    }

    let adapter = battery["AdapterDetails"] as? [String: Any]
    let watts = num(adapter, "Watts")
    let draw = num(battery["PowerTelemetryData"] as? [String: Any], "SystemPowerIn")
    let name = (adapter?["Name"] as? String ?? "").filter { $0 != "|" && $0 != "\n" }

    var title = watts.map { "\($0)W" } ?? "AC"
    var lines: [String] = []
    if let top = rule.check(percent: percent, watts: watts, draw: draw, now: now), let percent {
        title = "⚠ " + title
        lines.append("⚠ Charger can't keep up: battery fell from \(top)% to \(percent)%")
    }
    if !name.isEmpty { lines.append("Charger: \(name)") }

    // The watts printed in the charger's own name, like "140W USB-C Power Adapter"
    let digits = name.prefix { $0.isASCII && $0.isNumber }
    let label = name.dropFirst(digits.count).first == "W" ? Int(digits) : nil
    if let watts {
        if let label, watts < label * 9 / 10 {
            lines.append("Rated: \(watts) W (charger says \(label) W; cable, port or Mac may limit it)")
        } else {
            lines.append("Rated: \(watts) W")
        }
    } else {
        lines.append("Rated: not reported")
    }
    if let mv = num(adapter, "AdapterVoltage"), let ma = num(adapter, "Current") {
        let v = (mv + 50) / 100, a = (ma + 5) / 10
        lines.append(String(format: "Agreed: %d.%d V x %d.%02d A", v / 10, v % 10, a / 100, a % 100))
    } else {
        lines.append("Agreed: not reported")
    }
    if let draw {
        let d = (draw + 50) / 100
        lines.append("Live draw: \(d / 10).\(d % 10) W")
    } else {
        lines.append("Live draw: not reported")
    }
    if battery["FullyCharged"] as? Bool == true {
        lines.append("Battery: full\(at)")
    } else if battery["IsCharging"] as? Bool == true {
        lines.append("Battery: charging\(at)")
    } else {
        lines.append("Battery: not charging\(at)")
    }
    return MenuText(title: title, lines: lines)
}
