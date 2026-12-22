// Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
import Foundation

enum RideMetric: String, CaseIterable, Codable, Identifiable, Sendable {
    case speed, vehicleCharge, vehicleVoltage, vehiclePower
    case bmsCharge, bmsVoltage, bmsCurrent, cellSpread, batteryTemp
    case controllerSpeed, controllerVoltage, controllerCurrent, controllerTemp, motorTemp
    case batteryMOSTemp, spreadPairedCurrent
    case meterCharge, meterVoltage, meterCurrent, meterPower, meterRemaining, meterDesign, meterCycles, meterCells
    case meterCellMin, meterCellMax, meterSpread, meterSpreadPairedCurrent, meterTemperature, meterMOSTemp

    case vehicleRange
    case vehicleEstimatedRange
    case vehicleTripDistance
    case vehicleTripDuration
    case vehicleTripMax
    case vehicleTripAvg
    case vehicleGear
    case vehicleNOS
    case vehicleNOSOpen
    case vehiclePowered
    case frontPressure
    case rearPressure
    case frontTireTemp
    case rearTireTemp
    case bmsPower
    case bmsRemaining
    case bmsDesign
    case bmsCycles
    case bmsCells
    case cellMin
    case cellMax
    case batteryMinTemp
    case chargeMOS
    case dischargeMOS
    case balancing
    case bmsFault
    case controllerPower
    case controllerRPM
    case controllerRawRPM
    case controllerCharge
    case phaseA
    case phaseC
    case controllerGear
    case controllerBrake
    case controllerFault
    case controllerTripDistance
    case controllerTripMax
    case controllerTripAvg
    case controllerTripDuration
    case gpsSpeed
    case gpsAltitude
    case gpsAccuracy
    case gpsDistance
    case gpsHeading
    case xiaohaCharge
    case xiaohaRSSI
    case ambientTemp
    case cell1
    case cell2
    case cell3
    case cell4
    case cell5
    case cell6
    case cell7
    case cell8
    case cell9
    case cell10
    case cell11
    case cell12
    case cell13
    case cell14
    case cell15
    case cell16
    case cell17
    case cell18
    case cell19
    case cell20
    case cell21
    case cell22
    case cell23
    case cell24
    case cell25
    case cell26
    case cell27
    case cell28
    case cell29
    case cell30
    case cell31
    case cell32
    case cell33
    case cell34
    case cell35
    case cell36
    case cell37
    case cell38
    case cell39
    case cell40
    case cell41
    case cell42
    case cell43
    case cell44
    case cell45
    case cell46
    case cell47
    case cell48
    case cell49
    case cell50
    case cell51
    case cell52
    case cell53
    case cell54
    case cell55
    case cell56
    case cell57
    case cell58
    case cell59
    case cell60
    case cell61
    case cell62
    case cell63
    case cell64
    case temperatureRank1
    case temperatureRank2
    case temperatureRank3
    case temperatureRank4
    case temperatureRank5
    case temperatureRank6
    case temperatureRank7
    case temperatureRank8
    case temperatureRank9
    case temperatureRank10
    case temperatureRank11
    case temperatureRank12
    case temperatureRank13
    case temperatureRank14
    case temperatureRank15
    case temperatureRank16

    static func cell(_ index: Int) -> Self? { Self(rawValue: "cell" + String(index + 1)) }
    static func temperatureRank(_ index: Int) -> Self? { Self(rawValue: "temperatureRank" + String(index + 1)) }

    var id: String { rawValue }


    var label: (name: String, unit: String) {
        switch self {
        case .speed: return ("原车车速", "km/h")
        case .vehicleCharge: return ("原车电量", "%")
        case .vehicleVoltage: return ("原车电压", "V")
        case .vehiclePower: return ("原车功率", "W")
        case .bmsCharge: return ("电池电量", "%")
        case .bmsVoltage: return ("电池电压", "V")
        case .bmsCurrent: return ("电池电流", "A")
        case .cellSpread: return ("单体压差", "mV")
        case .batteryTemp: return ("电池最高温", "°C")
        case .controllerSpeed: return ("外接控制器车速", "km/h")
        case .controllerVoltage: return ("外接控制器母线电压", "V")
        case .controllerCurrent: return ("外接控制器母线电流", "A")
        case .controllerTemp: return ("控制器温度", "°C")
        case .motorTemp: return ("电机温度", "°C")
        case .batteryMOSTemp: return ("保护板 MOS 温度", "°C")
        case .spreadPairedCurrent: return ("同步电池电流", "A")
        case .meterCharge: return ("计量器电量", "%")
        case .meterVoltage: return ("计量器电压", "V")
        case .meterCurrent: return ("计量器电流", "A")
        case .meterPower: return ("计量器放电功率", "W")
        case .meterRemaining: return ("计量器剩余容量", "Ah")
        case .meterDesign: return ("计量器标称容量", "Ah")
        case .meterCycles: return ("计量器循环次数", "次")
        case .meterCells: return ("计量器串数", "串")
        case .meterCellMin: return ("计量器转发最低单体", "V")
        case .meterCellMax: return ("计量器转发最高单体", "V")
        case .meterSpread: return ("计量器转发压差", "mV")
        case .meterSpreadPairedCurrent: return ("计量器同帧电流", "A")
        case .meterTemperature: return ("计量器温度", "°C")
        case .meterMOSTemp: return ("计量器 MOS 温度", "°C")
        case .vehicleRange: return ("原车剩余续航", "km")
        case .vehicleEstimatedRange: return ("原车估算续航", "km")
        case .vehicleTripDistance: return ("原车行驶里程", "km")
        case .vehicleTripDuration: return ("原车行驶时长", "s")
        case .vehicleTripMax: return ("原车最高车速", "km/h")
        case .vehicleTripAvg: return ("原车平均车速", "km/h")
        case .vehicleGear: return ("原车档位原值", "档")
        case .vehicleNOS: return ("原车 NOS", "%")
        case .vehicleNOSOpen: return ("原车 NOS 开关", "0/1")
        case .vehiclePowered: return ("原车电源状态", "0/1")
        case .frontPressure: return ("前胎胎压", "bar")
        case .rearPressure: return ("后胎胎压", "bar")
        case .frontTireTemp: return ("前胎温度", "°C")
        case .rearTireTemp: return ("后胎温度", "°C")
        case .bmsPower: return ("电池放电功率", "W")
        case .bmsRemaining: return ("电池剩余容量", "Ah")
        case .bmsDesign: return ("电池标称容量", "Ah")
        case .bmsCycles: return ("电池循环次数", "次")
        case .bmsCells: return ("电池串数", "串")
        case .cellMin: return ("最低单体电压", "V")
        case .cellMax: return ("最高单体电压", "V")
        case .batteryMinTemp: return ("电池最低温", "°C")
        case .chargeMOS: return ("充电 MOS 状态", "0/1")
        case .dischargeMOS: return ("放电 MOS 状态", "0/1")
        case .balancing: return ("均衡状态", "0/1")
        case .bmsFault: return ("电池故障是否存在", "0/1")
        case .controllerPower: return ("控制器功率", "W")
        case .controllerRPM: return ("电机转速", "rpm")
        case .controllerRawRPM: return ("控制器原始转速", "rpm")
        case .controllerCharge: return ("控制器电量", "%")
        case .phaseA: return ("A 相电流", "A")
        case .phaseC: return ("C 相电流", "A")
        case .controllerGear: return ("控制器档位", "档")
        case .controllerBrake: return ("控制器刹车状态", "0/1")
        case .controllerFault: return ("控制器故障是否存在", "0/1")
        case .controllerTripDistance: return ("控制器行驶里程", "km")
        case .controllerTripMax: return ("控制器最高车速", "km/h")
        case .controllerTripAvg: return ("控制器平均车速", "km/h")
        case .controllerTripDuration: return ("控制器行驶时长", "s")
        case .gpsSpeed: return ("GPS 车速", "km/h")
        case .gpsAltitude: return ("GPS 海拔", "m")
        case .gpsAccuracy: return ("GPS 水平精度", "m")
        case .gpsDistance: return ("GPS 骑行里程", "km")
        case .gpsHeading: return ("GPS 航向", "°")
        case .xiaohaCharge: return ("小哈广播电量", "%")
        case .xiaohaRSSI: return ("小哈信号强度", "dBm")
        case .ambientTemp: return ("室外气温", "°C")
        default:
            if rawValue.hasPrefix("temperatureRank") {
                return ("电池温度排序 " + rawValue.dropFirst("temperatureRank".count), "°C")
            }
            return ("单体 " + rawValue.dropFirst("cell".count) + " 电压", "V")
        }
    }

    var displayUnit: String { isSpread ? "V" : label.unit }
    var isSpread: Bool { self == .cellSpread || self == .meterSpread }
    func displayValue(_ raw: Double) -> Double { isSpread ? raw / 1000 : raw }

    var reportGroup: String {
        if rawValue.hasPrefix("meter") { return "独立计量器" }
        if rawValue.hasPrefix("vehicle") || rawValue.hasPrefix("front") || rawValue.hasPrefix("rear") || self == .speed { return "原车遥测" }
        if rawValue.hasPrefix("controller") || [.phaseA, .phaseC, .motorTemp].contains(self) { return "外接控制器" }
        if rawValue.hasPrefix("bms") || rawValue.hasPrefix("battery") || rawValue.hasPrefix("cell") ||
            rawValue.hasPrefix("temperatureRank") || [.chargeMOS, .dischargeMOS, .balancing].contains(self) { return "电池与单体" }
        return "GPS 与其他来源"
    }

    var minimumInterval: TimeInterval {
        if rawValue.hasPrefix("temperatureRank") || Self.cellMetric(self) { return 4.9 }
        return 0.9
    }

    static func cellMetric(_ metric: Self) -> Bool {
        metric.rawValue.hasPrefix("cell") && Int(metric.rawValue.dropFirst(4)) != nil
    }

    var maximumGap: TimeInterval {
        switch self {
        case .vehicleCharge, .vehicleVoltage, .vehicleRange, .vehicleEstimatedRange, .vehicleTripDistance,
             .vehicleTripDuration, .vehicleTripMax, .vehicleTripAvg, .frontPressure, .rearPressure,
             .frontTireTemp, .rearTireTemp: return 75
        case .ambientTemp: return 1800
        case .xiaohaCharge, .xiaohaRSSI: return 90
        default: return minimumInterval > 1 ? 15 : 4
        }
    }
}

/// Stable, mutually exclusive display groups. Raw samples and the archive are unchanged.
enum RideReportChartGroup: String, CaseIterable, Hashable, Identifiable {
    case temperature, original, battery, cells, meter, controller, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .temperature: return "温度明细"
        case .original: return "原车遥测"
        case .battery: return "电池与保护板"
        case .cells: return "逐节单体电压"
        case .meter: return "独立计量器"
        case .controller: return "外接控制器"
        case .other: return "GPS 与其他来源"
        }
    }
    static func classify(_ metric: RideMetric) -> Self? {
        if metric == .cellSpread || metric == .spreadPairedCurrent || metric == .meterSpreadPairedCurrent { return nil }
        if metric.label.unit == "°C" { return .temperature }
        if RideMetric.cellMetric(metric) { return .cells }
        switch metric.reportGroup {
        case "原车遥测": return .original
        case "电池与单体": return .battery
        case "外接控制器": return .controller
        case "独立计量器": return .meter
        default: return .other
        }
    }
    func metrics(in report: RideReportData) -> [RideMetric] {
        report.metrics.filter { Self.classify($0) == self }
    }
}

struct RideMetricStatistics {
    let first: RideSample
    let last: RideSample
    let low: RideSample
    let high: RideSample
    let count: Int
    init?(_ readings: [RideSample]) {
        guard let first = readings.first, let last = readings.last else { return nil }
        var low = first
        var high = first
        for reading in readings {
            if reading.value < low.value { low = reading }
            if reading.value > high.value { high = reading }
        }
        self.first = first
        self.last = last
        self.low = low
        self.high = high
        self.count = readings.count
    }
    // Comparing endpoints across a disconnected segment is not a meaningful change.
    var change: Double? {
        count > 1 && first.segment == last.segment ? last.value - first.value : nil
    }
}

struct RideSample: Codable, Identifiable, Sendable {
    let second: TimeInterval
    let value: Double
    let segment: Int
    var id: TimeInterval { second }
}

struct RideReportData: Codable, Identifiable, Sendable {
    struct Event: Codable, Identifiable, Sendable {
        var id = UUID()
        let second: TimeInterval
        let text: String
    }

    var id = UUID()
    let startedAt: Date
    var endedAt: Date?
    var checkpoint: Date
    var interrupted = false
    private(set) var series: [RideMetric: [RideSample]] = [:]
    private(set) var events: [Event] = []
    static let timeLimit: TimeInterval = 12 * 60 * 60
    var elapsed: TimeInterval { max(0, (endedAt ?? checkpoint).timeIntervalSince(startedAt)) }
    /// A zero-only temperature with no associated pressure is a missing TPMS
    /// sensor on N70C. Preserve legacy raw points for export, but not display.
    static func tireTemperature(_ value: Double?, pressure: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return value == 0 && (pressure ?? 0) <= 0 ? nil : value
    }

    var metrics: [RideMetric] {
        RideMetric.allCases.filter { metric in
            guard metric != .spreadPairedCurrent, metric != .meterSpreadPairedCurrent, let samples = series[metric], !samples.isEmpty else { return false }
            let pressure: RideMetric
            switch metric {
            case .frontTireTemp: pressure = .frontPressure
            case .rearTireTemp: pressure = .rearPressure
            default: return true
            }
            return samples.contains { $0.value != 0 } ||
                (series[pressure] ?? []).contains { $0.value > 0 }
        }
    }

    /// Battery temperature on the overview is the protection-board MOS reading.
    /// Ordinary battery/probe temperatures remain available in detailed charts.
    var preferredThermalMetrics: [RideMetric] {
        let available = Set(metrics)
        return [RideMetric.batteryMOSTemp, .controllerTemp, .motorTemp,
                .frontTireTemp, .rearTireTemp, .ambientTemp].filter { available.contains($0) }
    }

    var spreadMetric: RideMetric {
        (series[.cellSpread] ?? []).isEmpty ? .meterSpread : .cellSpread
    }
    var spreadCurrentMetric: RideMetric {
        spreadMetric == .meterSpread ? .meterSpreadPairedCurrent : .spreadPairedCurrent
    }
    var spreadAnalysis: RideSpreadAnalysis {
        RideSpreadAnalysis(samples: series[spreadMetric] ?? [], current: series[spreadCurrentMetric] ?? [])
    }

    func temperature(_ metric: RideMetric) -> RideTemperatureTrend? {
        guard let samples = series[metric], let start = samples.first,
              let end = samples.last, let peak = samples.max(by: { $0.value < $1.value }) else { return nil }
        return RideTemperatureTrend(start: start, end: end, peak: peak, count: samples.count)
    }
    var lastTelemetrySecond: TimeInterval? { series.values.compactMap { $0.last?.second }.max() }
    var hasData: Bool { !series.isEmpty || !events.isEmpty }

    init(startedAt: Date) {
        self.startedAt = startedAt
        self.checkpoint = startedAt
    }

    mutating func record(_ metric: RideMetric, value: Double, stamp: Date, now: Date, breakBefore: Bool) -> Bool {
        guard endedAt == nil, value.isFinite, now.timeIntervalSince(stamp) >= -0.1,
              now.timeIntervalSince(stamp) <= (metric == .ambientTemp ? 3600 : 3) else { return false }
        let time = stamp.timeIntervalSince(startedAt)
        guard (0..<Self.timeLimit).contains(time) else { return false }
        let previous = series[metric]?.last
        if let previous, time - previous.second < metric.minimumInterval { return false }
        let newSegment = previous.map { breakBefore || time - $0.second > metric.maximumGap } ?? false
        series[metric, default: []].append(.init(second: time, value: value,
            segment: (previous?.segment ?? 0) + (newSegment ? 1 : 0)))
        checkpoint = max(checkpoint, stamp)
        return true
    }

    mutating func recordEvent(_ message: String, at date: Date) {
        let second = date.timeIntervalSince(startedAt)
        guard endedAt == nil, (0..<Self.timeLimit).contains(second) else { return }
        events.append(.init(second: second, text: message))
        checkpoint = max(checkpoint, date)
    }

    // Retain each bucket's extremes and never average away a voltage dip or a temperature spike.
    func graph(_ metric: RideMetric, limit: Int = 700) -> [RideSample] {
        let raw = series[metric] ?? []
        guard raw.count > limit else { return raw }
        let width = max(2, Int(ceil(Double(raw.count) / Double(max(1, limit / 2)))))
        var result: [RideSample] = []
        var start = 0
        while start < raw.count {
            var end = start + 1
            var lo = start
            var hi = start
            while end < raw.count, end - start < width, raw[end].segment == raw[start].segment {
                if raw[end].value < raw[lo].value { lo = end }
                if raw[end].value > raw[hi].value { hi = end }
                end += 1
            }
            for index in Set([start, lo, hi, end - 1]).sorted() { result.append(raw[index]) }
            start = end
        }
        return result
    }
}

struct RideSpreadAnalysis {
    struct Comparison {
        let nearIdlePeak: Double
        let loadPeak: Double
        let nearIdleCount: Int
        let loadCount: Int
    }

    let peak: RideSample?
    let peakCurrent: Double?
    let comparison: Comparison?

    init(samples: [RideSample], current: [RideSample]) {
        let currentAt = Dictionary(current.map { ($0.second, $0.value) }, uniquingKeysWith: { first, _ in first })
        let peak = samples.max { $0.value < $1.value }
        self.peak = peak
        peakCurrent = peak.flatMap { currentAt[$0.second] }

        // BMS polarity: positive charge/regen, negative discharge. Compare only paired
        // samples from a single continuous segment (the segment with the most usable pairs).
        var groups: [Int: (idle: [Double], load: [Double])] = [:]
        for sample in samples {
            guard let amps = currentAt[sample.second] else { continue }
            if abs(amps) <= 2 { groups[sample.segment, default: ([], [])].idle.append(sample.value) }
            else if amps <= -10 { groups[sample.segment, default: ([], [])].load.append(sample.value) }
        }
        let candidates = groups.filter { $0.value.idle.count >= 3 && $0.value.load.count >= 3 }
        if let winner = candidates.keys.sorted().max(by: {
            let a = candidates[$0]!, b = candidates[$1]!
            return min(a.idle.count, a.load.count) < min(b.idle.count, b.load.count)
        }).flatMap({ candidates[$0] }), let idle = winner.idle.max(), let load = winner.load.max() {
            comparison = Comparison(nearIdlePeak: idle, loadPeak: load,
                                    nearIdleCount: winner.idle.count, loadCount: winner.load.count)
        } else { comparison = nil }
    }
}

struct RideTemperatureTrend {
    let start: RideSample
    let end: RideSample
    let peak: RideSample
    let count: Int

    /// Do not report a rise across disconnections or compare different devices.
    var change: Double? { count > 1 && start.segment == end.segment ? end.value - start.value : nil }
}

struct RideReportSummary: Identifiable {
    let id: UUID
    let startedAt: Date
    let elapsed: TimeInterval
    let interrupted: Bool
    let eventCount: Int

    init(_ ride: RideReportData) {
        id = ride.id
        startedAt = ride.startedAt
        elapsed = ride.elapsed
        interrupted = ride.interrupted
        eventCount = ride.events.count
    }
}

struct RideReportDisk {
    let directory: URL
    var active: URL { directory.appendingPathComponent("current.json") }

    func writeDraft(_ ride: RideReportData) throws { try write(ride, to: active) }

    func save(_ ride: RideReportData) throws {
        try write(ride, to: location(ride.id))
        if FileManager.default.fileExists(atPath: active.path) { try FileManager.default.removeItem(at: active) }
    }

    func read(_ url: URL) throws -> RideReportData {
        try JSONDecoder().decode(RideReportData.self, from: Data(contentsOf: url))
    }

    func recover() throws {
        guard FileManager.default.fileExists(atPath: active.path) else { return }
        var ride = try read(active)
        let final = location(ride.id)
        if FileManager.default.fileExists(atPath: final.path) {
            // A crash after the final write but before removal must not overwrite the final report.
            _ = try read(final)
            try FileManager.default.removeItem(at: active)
            return
        }
        ride.endedAt = ride.checkpoint
        ride.interrupted = true
        try save(ride)
    }

    func reports() throws -> [RideReportSummary] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil }
            .compactMap { try? read($0) }.map(RideReportSummary.init).sorted { $0.startedAt > $1.startedAt }
    }

    func location(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".json") }
    func delete(_ id: UUID) throws { try FileManager.default.removeItem(at: location(id)) }

    private func write(_ ride: RideReportData, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        try JSONEncoder().encode(ride).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try JSONEncoder().encode(ride).write(to: url, options: .atomic)
        #endif
    }
}

// A self-describing, versioned interchange format independent of the app's local archive.
// Tuple encoding keeps all recorded points (not the downsampled display charts).
enum RideReportExport {
    private struct Header: Encodable {
        let schema = "ridemonitor.ride.v1"
        let startedAtUTC: String
        let startedAtUnixSeconds: Double
        let endedAtUnixSeconds: Double
        let durationSeconds: Double
        let interrupted: Bool
        let sampleColumns = ["elapsedSeconds", "value", "segment"]
        let notes = [
            "原始已保存采样，未经图表降采样；不是底层蓝牙数据包。",
            "各指标独立采样；segment 变化表示数据断开，不应跨段插值。空缺不代表零。",
            "BMS/计量器电流：正值充电或能量回收，负值放电；压差配对电流仅来自同一设备同一接收帧，转发数据不一定物理同步。",
            "温度排名为各帧内排序，不代表固定物理传感器。报告无 GPS 坐标或设备认证信息。"
        ]
        let events: [ExportEvent]
    }

    private struct ExportEvent: Encodable {
        let elapsedSeconds: Double
        let text: String
    }

    private struct SampleTuple: Encodable {
        let sample: RideSample
        func encode(to encoder: Encoder) throws {
            var row = encoder.unkeyedContainer()
            try row.encode(sample.second)
            try row.encode(sample.value)
            try row.encode(sample.segment)
        }
    }

    private struct Series: Encodable {
        let metric: String
        let name: String
        let unit: String
        let samples: [SampleTuple]
    }

    static func write(_ report: RideReportData, directory: URL) throws -> URL {
        let timestamp = ISO8601DateFormatter().string(from: report.startedAt)
        let parent = directory.appendingPathComponent("RideExport-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let file = parent.appendingPathComponent("RideMonitor-" + timestamp.replacingOccurrences(of: ":", with: "-") + ".json")
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            let header = Header(startedAtUTC: timestamp,
                                startedAtUnixSeconds: report.startedAt.timeIntervalSince1970,
                                endedAtUnixSeconds: (report.endedAt ?? report.checkpoint).timeIntervalSince1970,
                                durationSeconds: report.elapsed, interrupted: report.interrupted,
                                events: report.events.map { .init(elapsedSeconds: $0.second, text: $0.text) })
            // Buffer at most one metric, rather than constructing a second entire ride in memory.
            let headerData = try encoder.encode(header)
            guard headerData.last == 125 else { throw CocoaError(.fileWriteUnknown) }
            #if os(iOS)
            try Data(headerData.dropLast()).write(to: file, options: [.completeFileProtectionUntilFirstUserAuthentication])
            #else
            try Data(headerData.dropLast()).write(to: file)
            #endif
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(",\"series\":[".utf8))
            var first = true
            for metric in RideMetric.allCases {
                guard let samples = report.series[metric], !samples.isEmpty else { continue }
                if !first { try handle.write(contentsOf: Data(",".utf8)) }
                first = false
                try handle.write(contentsOf: encoder.encode(Series(metric: metric.rawValue,
                    name: metric.label.name, unit: metric.label.unit,
                    samples: samples.map { SampleTuple(sample: $0) })))
            }
            try handle.write(contentsOf: Data("]}".utf8))
            try handle.synchronize()
            return file
        } catch {
            try? FileManager.default.removeItem(at: parent)
            throw error
        }
    }

    static func removeTemporaryFile(_ file: URL) {
        // Only delete the dedicated temporary export directory, never the archive.
        let parent = file.deletingLastPathComponent()
        guard parent.lastPathComponent.hasPrefix("RideExport-") else { return }
        try? FileManager.default.removeItem(at: parent)
    }
}

// Uses only distinct, fresh hardware speed observations. No GPS/IMU or
// interpolated display speed participates in the decision.
struct RideMotionTrigger {
    private(set) var requiresStop = false
    private var lastStamp: Date?
    private var movingSince: Date?
    private var stoppedSince: Date?

    mutating func resetSamples() {
        lastStamp = nil
        movingSince = nil
        stoppedSince = nil
    }

    mutating func rearmAfterConfirmedPowerOff() {
        requiresStop = false
        resetSamples()
    }

    mutating func suppressUntilStopped() {
        requiresStop = true
        resetSamples()
    }

    mutating func observe(speed: Double?, stamp: Date?, now: Date) -> Date? {
        // Other register callbacks may repeat an old speed timestamp. Even
        // after that cached value ages out, don't disturb a pending streak.
        if let stamp, let lastStamp, stamp <= lastStamp { return nil }
        guard let stamp, let speed, speed.isFinite, (0...300).contains(speed),
              (-0.1...3).contains(now.timeIntervalSince(stamp)) else {
            // Unknown or stale isn't a stop. Only discard an unconfirmed moving streak.
            movingSince = nil
            stoppedSince = nil
            return nil
        }
        if let lastStamp {
            // Standby polls speed roughly every four seconds; a longer gap is
            // not evidence of uninterrupted movement or a confirmed stop.
            if stamp.timeIntervalSince(lastStamp) > 6 {
                movingSince = nil
                stoppedSince = nil
            }
        }
        lastStamp = stamp
        if requiresStop {
            movingSince = nil
            if speed <= 0.5 {
                if stoppedSince == nil { stoppedSince = stamp }
                if stamp.timeIntervalSince(stoppedSince ?? stamp) >= 2 {
                    requiresStop = false
                    stoppedSince = nil
                }
            } else { stoppedSince = nil }
            return nil
        }
        guard speed >= 1.5 else {
            movingSince = nil
            return nil
        }
        if movingSince == nil { movingSince = stamp }
        guard let beginning = movingSince, stamp.timeIntervalSince(beginning) >= 0.5 else { return nil }
        movingSince = nil
        return beginning
    }
}

/// Automatic end requires two distinct real vehicle power-off receipts.
struct RideIgnitionEndGate {
    private var last: TimeInterval?
    private var firstOff: TimeInterval?
    mutating func reset() { last = nil; firstOff = nil }
    mutating func observe(power: Bool?, stamp: TimeInterval?, now: TimeInterval, moving: Bool) -> Bool {
        guard let stamp, let power, (0...8).contains(now - stamp) else { return false }
        if let last, stamp <= last { return false }
        if let last, stamp - last > 12 { firstOff = nil }
        last = stamp
        guard !power, !moving else { firstOff = nil; return false }
        if firstOff == nil { firstOff = stamp }
        return stamp - (firstOff ?? stamp) >= 0.5
    }
}
