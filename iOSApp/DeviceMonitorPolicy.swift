// Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
// Added 2026-12-22 for Ride Monitor, an unofficial NinebotDash derivative.
import Foundation

enum DeviceMonitorMetric: String, CaseIterable, Codable, Identifiable {
    case spread, packHigh, packLow, cellHigh, cellLow, cellHot, cellCold, mosHot
    case busHigh, busLow, controllerHot, motorHot, outdoorRise
    var id: String { rawValue }
    var title: String {
        switch self {
        case .spread: return "单体压差上限"
        case .packHigh: return "电池总压上限"
        case .packLow: return "电池总压下限"
        case .cellHigh: return "单体电压上限"
        case .cellLow: return "单体电压下限"
        case .cellHot: return "电芯温度上限"
        case .cellCold: return "电芯温度下限"
        case .mosHot: return "MOS 温度上限"
        case .busHigh: return "控制器母线电压上限"
        case .busLow: return "控制器母线电压下限"
        case .controllerHot: return "控制器温度上限"
        case .motorHot: return "电机温度上限"
        case .outdoorRise: return "控制器高于室外"
        }
    }
    var unit: String {
        switch self {
        case .spread: return "V"
        case .packHigh, .packLow, .cellHigh, .cellLow, .busHigh, .busLow: return "V"
        default: return "℃"
        }
    }
    // Stored thresholds and comparison values remain in the original protocol units.
    func displayValue(_ raw: Double) -> Double { self == .spread ? raw / 1000 : raw }
    func storedValue(_ display: Double) -> Double { self == .spread ? display * 1000 : display }
    var isLower: Bool { [.packLow, .cellLow, .cellCold, .busLow].contains(self) }
}

struct DeviceMonitorPolicy: Codable {
    var limits: [DeviceMonitorMetric: Double] = [:]

    func evaluate(_ values: [DeviceMonitorMetric: Double], flags: [String: String]) -> [String: String] {
        var result = flags
        for (key, value) in values {
            guard let limit = limits[key], limit.isFinite, value.isFinite,
                  key.isLower ? value <= limit : value >= limit else { continue }
            result[key.rawValue] = "\(key.title)：\(key == .spread ? String(format: "%.3f", key.displayValue(value)) : value.formatted()) \(key.unit)"
        }
        return result
    }
}

struct DeviceMonitorGate {
    private var source: String?
    private var sample: Date?
    private var active: [String: Int] = [:]

    mutating func observe(source: String, timestamp: Date, now: Date,
                          issues: [String: String], comparable: Set<String>) -> [String] {
        let age = now.timeIntervalSince(timestamp)
        guard age >= -1 && age < 8 else { return [] }
        if self.source != source {
            self = DeviceMonitorGate()
            self.source = source
        }
        guard sample.map({ timestamp > $0 }) ?? true else { return [] }
        sample = timestamp
        let newlyActive = issues.keys.filter { active[$0] == nil }
        for key in Array(active.keys) where issues[key] == nil && comparable.contains(key) {
            let next = (active[key] ?? 0) + 1
            active[key] = next < 3 ? next : nil
        }
        for key in issues.keys { active[key] = 0 }
        return newlyActive.sorted().compactMap { issues[$0] }
    }
}

enum ANTMonitorFlags {
    static let protect = [
        1:"单体过压保护",2:"单体二级过压保护",3:"总压过压保护",4:"单体欠压保护",5:"单体二级欠压保护",6:"总压欠压保护",7:"单体压差保护",
        8:"电池高温充电保护",9:"电池高温放电保护",10:"MOS 高温保护",11:"电池低温充电保护",12:"电池低温放电保护",
        13:"充电过流保护",14:"放电过流保护",15:"放电二级过流保护",16:"短路保护",
        25:"均衡线掉串",26:"电流异常",27:"放电 MOS 异常",28:"充电 MOS 异常",29:"内部通信异常",30:"预充失败",
        35:"GPS 丢失保护",39:"继电器预充失败",40:"继电器粘连",41:"放电保险异常",42:"充电保险异常"
    ]
    static let warning = [
        0:"单体过压告警",1:"总压过压告警",2:"单体欠压告警",3:"总压欠压告警",4:"单体压差告警",
        5:"电池高温充电告警",6:"电池高温放电告警",7:"电池低温充电告警",8:"电池低温放电告警",9:"MOS 高温告警",
        10:"充电过流告警",11:"放电过流告警",12:"SOC 一级告警",13:"SOC 二级告警",14:"单体校验异常",15:"总压单体校验异常",16:"预充失败",
        30:"均衡过温",31:"电压保护",32:"温度保护",33:"系统错误",34:"GPS 丢失",43:"晶振异常"
    ]
    static func decode(_ bits: UInt64, table: [Int: String], prefix: String) -> [String: String] {
        Dictionary(uniqueKeysWithValues: table.compactMap { bit, label in
            bits & (UInt64(1) << bit) == 0 ? nil : (prefix + String(bit), label)
        })
    }
}


/// Display status is intentionally separate from notification and hardware state.
enum DeviceMonitorEntryState: Equatable {
    case noConnection, awaitingReadings, demo, live(battery: Bool, controller: Bool), alert(Int)

    static func resolve(demo: Bool, hasBattery: Bool, hasController: Bool, pending: Bool, alerts: Int) -> Self {
        if demo { return .demo }
        if hasBattery || hasController {
            if alerts > 0 { return .alert(alerts) }
            return .live(battery: hasBattery, controller: hasController)
        }
        return pending ? .awaitingReadings : .noConnection
    }

    var isAlert: Bool {
        if case .alert = self { return true }
        return false
    }

    var subtitle: String {
        switch self {
        case .noConnection: return "连接电池或控制器后查看"
        case .awaitingReadings: return "等待读取设备数据…"
        case .demo: return "模拟骑行中，不显示实车状态"
        case .live(true, true): return "电池和控制器均在线"
        case .live(true, false): return "电池 / 计量模块在线"
        case .live(false, true): return "外接控制器在线"
        case .live(false, false): return "等待读取设备数据…"
        case .alert(let count): return "\(count) 项告警，点此查看"
        }
    }
}
