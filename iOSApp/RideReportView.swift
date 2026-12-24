// Modified 2026-12-22 and 2026-12-24 for RideMonitor, an unofficial derivative of NinebotDash.
import SwiftUI
import Charts
import UserNotifications
#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

@MainActor
final class RideRecorder: ObservableObject {
    @Published private(set) var startedAt: Date?
    @Published private(set) var history: [RideReportSummary] = []
    @Published var error: String?
    @Published private(set) var latestReport: RideReportData?
    var onRecordingChanged: (() -> Void)?
    var onAutomaticChanged: (() -> Void)?
    @Published var automaticEnabled: Bool = UserDefaults.standard.object(forKey: "ride.autoMotionRecording") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automaticEnabled, forKey: "ride.autoMotionRecording")
            motionTrigger.resetSamples()
            onAutomaticChanged?()
        }
    }
    private var motionTrigger = RideMotionTrigger()
    private var ignitionEndGate = RideIgnitionEndGate()
    private var automaticRide = false
    private var finishNoticeSent = false
    private var automaticRetryAfter = Date.distantPast

    func resetMotionSamples() { motionTrigger.resetSamples(); ignitionEndGate.reset() }

    private func sendRideNotice(id: String, title: String, body: String) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("-ride") && $0.hasSuffix("QA") }) { return }
        #endif
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil)) { _ in }
    }

    func observeAutomaticEnd(_ data: VehicleBLETelemetry) {
        guard automaticRide, startedAt != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let moving = data.lastSpeedUpdatedUptime.map { (0...3).contains(now - $0) } == true &&
            (data.speedKmh ?? 0) > 0.5
        if ignitionEndGate.observe(power: data.effectiveVehiclePoweredOn, stamp: data.effectiveVehiclePowerUpdatedUptime,
                                   now: now, moving: moving) {
            _ = finish(confirmedPowerOff: true)
        }
    }

    // Called only by authenticated real-vehicle callbacks, not the render pipeline.
    func observeVehicleMotion(_ data: VehicleBLETelemetry, now: Date = .now) {
        guard automaticEnabled, startedAt == nil, now >= automaticRetryAfter else { return }
        // A cached speed repeated by other register callbacks must not count twice.
        if let beginning = motionTrigger.observe(speed: data.speedKmh,
                                                  stamp: data.lastSpeedUpdatedAt, now: now) {
            start(now: beginning, automatically: true)
            if draft == nil { automaticRetryAfter = now.addingTimeInterval(30) }
        }
    }
    private var draft: RideReportData?
    private var gpsPrevious: (Date, Double, Double)?
    private var gpsDistance = 0.0
    private var xiaohaID: String?
    private var lastSave: Date?
    private var discontinuities: Set<RideMetric> = []
    private var loaded = false
    private let disk = RideReportDisk(directory: URL.applicationSupportDirectory.appendingPathComponent("RideReports", isDirectory: true))

    private static let original: Set<RideMetric> = Set(RideMetric.allCases.filter {
        $0.rawValue.hasPrefix("vehicle") || $0.rawValue.hasPrefix("front") || $0.rawValue.hasPrefix("rear") || $0 == .speed
    })
    private static let controller: Set<RideMetric> = Set(RideMetric.allCases.filter {
        $0.rawValue.hasPrefix("controller") || [.phaseA, .phaseC, .motorTemp].contains($0)
    })
    private static let battery: Set<RideMetric> = Set(RideMetric.allCases.filter {
        $0.rawValue.hasPrefix("bms") || $0.rawValue.hasPrefix("battery") || $0.rawValue.hasPrefix("cell") ||
        $0.rawValue.hasPrefix("temperatureRank") || [.spreadPairedCurrent, .chargeMOS, .dischargeMOS, .balancing].contains($0)
    })

    func load() {
        guard !loaded else { return }
        do {
            try disk.recover()
            history = try disk.reports()
            loaded = true
        } catch { self.error = "无法读取本机记录，请解锁设备后重试。" }
    }

    func start(now: Date = .now, automatically: Bool = false) {
        guard draft == nil else { return }
        load()
        guard loaded else { return }
        let fresh = RideReportData(startedAt: now)
        do {
            try disk.writeDraft(fresh)
            draft = fresh
            automaticRide = automatically
            finishNoticeSent = false
            resetMotionSamples()
            startedAt = now
            lastSave = now
            latestReport = nil
            discontinuities.removeAll()
            gpsDistance = 0
            gpsPrevious = nil
            xiaohaID = nil
            onRecordingChanged?()
            sendRideNotice(id: "ride.start.\(fresh.id.uuidString)",
                           title: automatically ? "检测到骑行" : "骑行记录",
                           body: "骑行记录已开始。")
        } catch { self.error = "无法开始记录，请检查设备存储空间。" }
    }

    @discardableResult
    func finish(now: Date = .now, confirmedPowerOff: Bool = false) -> RideReportData? {
        guard var ride = draft else { return nil }
        ride.endedAt = max(ride.checkpoint, min(now, ride.startedAt.addingTimeInterval(RideReportData.timeLimit)))
        if !finishNoticeSent {
            finishNoticeSent = true
            sendRideNotice(id: "ride.finish.\(ride.id.uuidString)", title: "骑行结束", body: "正在保存本段骑行数据。")
        }
        do {
            try disk.save(ride)
            draft = nil
            // A manual finish or time-limit finish must not restart immediately,
            // even if the next telemetry frame still shows the vehicle moving.
            if confirmedPowerOff { motionTrigger.rearmAfterConfirmedPowerOff() }
            else { motionTrigger.suppressUntilStopped() }
            automaticRide = false
            ignitionEndGate.reset()
            startedAt = nil
            onRecordingChanged?()
            latestReport = ride
            history.insert(.init(ride), at: 0)
            return ride
        } catch {
            self.error = "报告未能保存，记录仍保留。腾出存储空间后可再次结束。"
            // No repeated write/notification loop if an automatic finish failed.
            if confirmedPowerOff {
                automaticRide = false
                sendRideNotice(id: "ride.save-failed.\(ride.id.uuidString)", title: "骑行记录保存失败", body: "数据仍在本机记录中，请打开 App 检查存储后重新结束。")
            }
            return nil
        }
    }

    func read(_ summary: RideReportSummary) -> RideReportData? {
        do { return try disk.read(disk.location(summary.id)) }
        catch {
            self.error = "无法打开这份骑行报告。"
            return nil
        }
    }

    func delete(_ summary: RideReportSummary) {
        do {
            try disk.delete(summary.id)
            history.removeAll { $0.id == summary.id }
            if latestReport?.id == summary.id { latestReport = nil }
        } catch { self.error = "无法删除这份报告。" }
    }

    func checkpoint(now: Date = .now) {
        guard let ride = draft else { return }
        do { try disk.writeDraft(ride); lastSave = now }
        catch { self.error = "无法写入记录，已保存的部分仍在本机。" }
    }

    func breakOriginal() { discontinuities.formUnion(Self.original); resetMotionSamples() }
    func breakBattery() { discontinuities.formUnion(Self.battery) }
    func breakMeter() { discontinuities.formUnion(RideMetric.allCases.filter { $0.rawValue.hasPrefix("meter") }) }
    func breakController() { discontinuities.formUnion(Self.controller) }
    func breakAll() { discontinuities.formUnion(RideMetric.allCases); gpsPrevious = nil; resetMotionSamples() }

    func expire(now: Date = .now) {
        guard let startedAt, now.timeIntervalSince(startedAt) >= RideReportData.timeLimit else { return }
        finish(now: now)
    }

    func recordAlert(_ text: String, at date: Date) {
        expire(now: date)
        guard draft != nil else { return }
        draft?.recordEvent(text, at: date)
        checkpoint(now: date)
    }

    func consumeVehicle(_ data: VehicleBLETelemetry) {
        guard draft != nil else { return }
        let now = Date()
        let uptime = ProcessInfo.processInfo.systemUptime
        func stamp(_ value: TimeInterval?) -> Date? {
            value.map { now.addingTimeInterval($0 - uptime) }
        }
        record([
            (.speed, data.speedKmh, data.lastSpeedUpdatedAt ?? stamp(data.lastSpeedUpdatedUptime)),
            (.vehicleCharge, data.batteryPercent.map(Double.init), stamp(data.lastBatteryUpdatedUptime)),
            (.vehicleVoltage, data.packVoltageVolts, stamp(data.lastVoltageUpdatedUptime)),
            (.vehiclePower, data.powerWatts, stamp(data.lastPowerUpdatedUptime)),
            (.vehicleRange, data.remainingRangeKm, stamp(data.lastRemainingRangeUpdatedUptime)),
            (.vehicleEstimatedRange, data.estimatedRangeKm, stamp(data.lastEstimatedRangeUpdatedUptime)),
            (.vehicleTripDistance, data.tripDistanceKm, stamp(data.lastTripDistanceUpdatedUptime)),
            (.vehicleTripDuration, data.tripDurationSec, stamp(data.lastTripDurationUpdatedUptime)),
            (.vehicleTripMax, data.tripMaxSpeedKmh, stamp(data.lastTripMaxUpdatedUptime)),
            (.vehicleTripAvg, data.tripAvgSpeedKmh, stamp(data.lastTripAvgUpdatedUptime)),
            (.vehicleGear, data.gearRaw.map(Double.init), stamp(data.lastGearUpdatedUptime)),
            (.vehicleNOS, data.nosPercent.map(Double.init), stamp(data.lastNosUpdatedUptime)),
            (.vehicleNOSOpen, Self.flag(data.nosOpen), stamp(data.lastNosUpdatedUptime)),
            (.vehiclePowered, Self.flag(data.effectiveVehiclePoweredOn), stamp(data.effectiveVehiclePowerUpdatedUptime)),
            (.frontPressure, data.tirePressure.isSamplePreview ? nil : data.tirePressure.frontPressureBar, stamp(data.lastTireUpdatedUptime)),
            (.rearPressure, data.tirePressure.isSamplePreview ? nil : data.tirePressure.rearPressureBar, stamp(data.lastTireUpdatedUptime)),
            (.frontTireTemp, data.tirePressure.isSamplePreview ? nil : RideReportData.tireTemperature(data.tirePressure.frontTemperatureC, pressure: data.tirePressure.frontPressureBar), stamp(data.lastTireUpdatedUptime)),
            (.rearTireTemp, data.tirePressure.isSamplePreview ? nil : RideReportData.tireTemperature(data.tirePressure.rearTemperatureC, pressure: data.tirePressure.rearPressureBar), stamp(data.lastTireUpdatedUptime))
        ], now: now)
    }

    func consumeBattery(_ data: BMSTelemetry) {
        guard draft != nil else { return }
        let sameFrame = data.rideSampleTimestamp != nil && data.rideSampleTimestamp == data.rideCellStamp
        let completeCells = data.cellCount == data.cellVoltagesVolts.count && !data.cellVoltagesVolts.isEmpty &&
            data.cellVoltagesVolts.allSatisfy { (0.5...5.5).contains($0) }
        let spread = sameFrame ? data.rideSampleCellSpreadMillivolts :
            (completeCells ? Int((((data.cellVoltagesVolts.max() ?? 0) - (data.cellVoltagesVolts.min() ?? 0)) * 1000).rounded()) : nil)
        let temps = data.temperaturesC.compactMap { Self.temperature($0) }.sorted()
        let mosTemp = data.rideSampleTimestamp == data.rideTempStamp && data.rideSampleTimestamp != nil
                      ? data.rideSampleMOSTempC : Self.temperature(data.mosfetTempC)
        let maxTemp = data.rideSampleTimestamp == data.rideTempStamp && data.rideSampleTimestamp != nil
                      ? data.rideSampleBatteryTempC : temps.last
        var values: [(RideMetric, Double?, Date?)] = [
            (.bmsCharge, data.socPercent.map(Double.init), data.rideSOCStamp),
            (.bmsVoltage, data.packVoltageVolts, data.ridePackStamp),
            (.bmsCurrent, data.currentAmps, data.ridePackStamp),
            (.bmsPower, data.packVoltageVolts.flatMap { v in data.currentAmps.map { -v * $0 } }, data.ridePackStamp),
            (.bmsRemaining, data.remainingCapacityAh, data.rideCapacityStamp),
            (.bmsDesign, data.designCapacityAh, data.rideCapacityStamp),
            (.bmsCycles, data.cycleCount.map(Double.init), data.rideCapacityStamp),
            (.bmsCells, data.cellCount.map(Double.init), data.rideCellStamp ?? data.rideCapacityStamp),
            (.cellSpread, spread.map(Double.init), data.rideCellStamp),
            (.spreadPairedCurrent, sameFrame && spread != nil && data.ridePackStamp == data.rideCellStamp ? data.currentAmps : nil, data.rideCellStamp),
            (.cellMin, completeCells ? data.cellVoltagesVolts.min() : (data.detectedKind == .lanbao ? data.minCellVolts : nil), data.rideCellStamp),
            (.cellMax, completeCells ? data.cellVoltagesVolts.max() : (data.detectedKind == .lanbao ? data.maxCellVolts : nil), data.rideCellStamp),
            (.batteryTemp, maxTemp, data.rideTempStamp),
            (.batteryMinTemp, maxTemp == nil ? nil : temps.first, data.rideTempStamp),
            (.batteryMOSTemp, mosTemp, data.rideTempStamp),
            (.chargeMOS, Self.flag(data.chargeMosfetOn), data.rideSwitchStamp),
            (.dischargeMOS, Self.flag(data.dischargeMosfetOn), data.rideSwitchStamp),
            (.balancing, Self.flag(data.balancingActive), data.rideSwitchStamp),
            (.bmsFault, data.faultCode == 0 && (data.antProtectionBits ?? 0) == 0 && (data.antWarningBits ?? 0) == 0 ? 0 : 1, data.rideFaultStamp)
        ]
        if completeCells {
            for (index, value) in data.cellVoltagesVolts.enumerated() {
                if let metric = RideMetric.cell(index) { values.append((metric, value, data.rideCellStamp)) }
            }
        }
        if maxTemp != nil {
            for (index, value) in temps.enumerated() {
                if let metric = RideMetric.temperatureRank(index) { values.append((metric, value, data.rideTempStamp)) }
            }
        }
        record(values, now: .now)
    }

    // A separate source; never substitute meter samples into the direct BMS series.
    func consumeMeter(_ data: BMSTelemetry) {
        guard draft != nil else { return }
        let sameFrame = data.rideSampleTimestamp != nil && data.rideSampleTimestamp == data.rideCellStamp
        let spread = sameFrame ? data.rideSampleCellSpreadMillivolts : data.deltaCellMillivolts
        let temp = data.rideSampleTimestamp == data.rideTempStamp && data.rideSampleTimestamp != nil
            ? data.rideSampleBatteryTempC : data.temperaturesC.compactMap { Self.temperature($0) }.max()
        let mos = data.rideSampleTimestamp == data.rideTempStamp && data.rideSampleTimestamp != nil
            ? data.rideSampleMOSTempC : Self.temperature(data.mosfetTempC)
        record([
            (.meterCharge, data.socPercent.map(Double.init), data.rideSOCStamp),
            (.meterVoltage, data.packVoltageVolts, data.ridePackStamp),
            (.meterCurrent, data.currentAmps, data.ridePackStamp),
            (.meterPower, data.packVoltageVolts.flatMap { v in data.currentAmps.map { -v * $0 } }, data.ridePackStamp),
            (.meterRemaining, data.remainingCapacityAh, data.rideCapacityStamp),
            (.meterDesign, data.designCapacityAh, data.rideCapacityStamp),
            (.meterCycles, data.cycleCount.map(Double.init), data.rideCapacityStamp),
            (.meterCells, data.cellCount.map(Double.init), data.rideCellStamp ?? data.rideCapacityStamp),
            (.meterCellMin, data.minCellVolts, data.rideCellStamp),
            (.meterCellMax, data.maxCellVolts, data.rideCellStamp),
            (.meterSpread, spread.map(Double.init), data.rideCellStamp),
            (.meterSpreadPairedCurrent, sameFrame && spread != nil && data.ridePackStamp == data.rideCellStamp ? data.currentAmps : nil, data.rideCellStamp),
            (.meterTemperature, temp, data.rideTempStamp),
            (.meterMOSTemp, mos, data.rideTempStamp)
        ], now: .now)
    }

    func consumeController(_ data: ExternalControllerTelemetry) {
        guard draft != nil else { return }
        func stamp(_ field: String) -> Date? { data.rideFieldStamps[field] }
        record([
            (.controllerSpeed, data.speedKmh, data.lastSpeedUpdatedAt),
            (.controllerVoltage, data.packVoltageVolts, stamp("packVoltageVolts")),
            (.controllerCurrent, data.lineCurrentAmps, stamp("lineCurrentAmps")),
            (.controllerTemp, Self.controllerTemperature(data.controllerTempC), stamp("controllerTempC")),
            (.motorTemp, Self.controllerTemperature(data.motorTempC), stamp("motorTempC")),
            (.controllerPower, data.powerWatts, stamp("powerWatts")), (.controllerRPM, data.motorRpm, stamp("motorRpm")),
            (.controllerRawRPM, data.rawRpm.map(Double.init), stamp("rawRpm")),
            (.controllerCharge, data.batteryPercent.map(Double.init), stamp("batteryPercent")),
            (.phaseA, data.phaseACurrentAmps, stamp("phaseACurrentAmps")), (.phaseC, data.phaseCCurrentAmps, stamp("phaseCCurrentAmps")),
            (.controllerGear, data.gear.map(Double.init), stamp("gear")), (.controllerBrake, Self.flag(data.brakeActive), stamp("brakeActive")),
            (.controllerFault, data.faultFlags.map { $0 == 0 ? 0.0 : 1.0 }, stamp("faultFlags")),
            (.controllerTripDistance, data.lastSpeedUpdatedAt == nil ? nil : data.tripDistanceKm, data.lastSpeedUpdatedAt),
            (.controllerTripMax, data.lastSpeedUpdatedAt == nil ? nil : data.tripMaxSpeedKmh, data.lastSpeedUpdatedAt),
            (.controllerTripAvg, data.lastSpeedUpdatedAt == nil ? nil : data.tripAvgSpeedKmh, data.lastSpeedUpdatedAt),
            (.controllerTripDuration, data.lastSpeedUpdatedAt == nil ? nil : data.tripDurationSec, data.lastSpeedUpdatedAt)
        ], now: .now)
    }

    private static func controllerTemperature(_ value: Int?) -> Double? {
        value.flatMap { $0 != -40 && (-60...260).contains($0) ? Double($0) : nil }
    }

    private static func flag(_ value: Bool?) -> Double? { value.map { $0 ? 1 : 0 } }

    func consumeXiaoha(_ data: XiaohaBatteryReading) {
        guard draft != nil else { return }
        if xiaohaID != data.deviceID { discontinuities.formUnion([.xiaohaCharge, .xiaohaRSSI]); xiaohaID = data.deviceID }
        record([(.xiaohaCharge, Double(data.percent), data.observedAt),
                (.xiaohaRSSI, Double(data.rssi), data.observedAt)], now: .now)
    }

    func consumeGPS(stamp: Date, speed: Double?, altitude: Double?, accuracy: Double,
                    heading: Double?, distance: Double?) {
        guard draft != nil else { return }
        if let distance, let previous = gpsPrevious, stamp.timeIntervalSince(previous.0) > 0,
           stamp.timeIntervalSince(previous.0) <= 5, distance >= previous.1 {
            gpsDistance += distance - previous.1
        }
        if let distance { gpsPrevious = (stamp, distance, accuracy) }
        record([(.gpsSpeed, speed, stamp), (.gpsAltitude, altitude, stamp),
                (.gpsAccuracy, accuracy, stamp), (.gpsHeading, heading, stamp),
                (.gpsDistance, distance == nil ? nil : gpsDistance, stamp)], now: .now)
    }

    func consumeAmbient(_ value: Double, stamp: Date) {
        record([(.ambientTemp, value, stamp)], now: .now)
    }

    private static func temperature(_ value: Double?) -> Double? {
        value.flatMap { $0 != -40 && (-60...150).contains($0) ? $0 : nil }
    }

    private func record(_ values: [(RideMetric, Double?, Date?)], now: Date) {
        expire(now: now)
        var appended = false
        for (metric, rawValue, timestamp) in values {
            guard let timestamp else { continue }
            guard let rawValue else {
                if let draft, let previous = draft.series[metric]?.last,
                   timestamp.timeIntervalSince(draft.startedAt) > previous.second {
                    discontinuities.insert(metric)
                }
                continue
            }
            if draft?.record(metric, value: rawValue, stamp: timestamp, now: now,
                             breakBefore: discontinuities.contains(metric)) == true {
                discontinuities.remove(metric)
                appended = true
            }
        }
        if appended, now.timeIntervalSince(lastSave ?? .distantPast) >= 30 { checkpoint(now: now) }
    }
}

// The same recorder powers both the dashboard shortcut and the original monitoring route.
struct RideHomeQuickActions: View {
    @ObservedObject var recorder: RideRecorder
    @ObservedObject var dashboard: DashboardController
    @State private var confirmFinish = false
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case history
        case report(RideReportData)
        var id: String {
            switch self {
            case .history: return "history"
            case .report(let report): return report.id.uuidString
            }
        }
    }

    private var recording: Bool { recorder.startedAt != nil }
    private var canStart: Bool {
        !dashboard.isDemoMode &&
        (dashboard.bleState.isConnected || dashboard.bmsState.isConnected || dashboard.meterState.isConnected || dashboard.controllerState.isConnected)
    }
    private var status: String {
        if dashboard.isDemoMode { return "请关闭模拟骑行" }
        return canStart ? "记录实车数据" : "请先连接蓝牙设备"
    }

    private var streaming: Bool { dashboard.isStreamingToNinebot }

    // Two small accessory pills flank a wider, central projection control.
    // All three stay independent rather than becoming one full-width bar.
    private func floatingAccessory(_ icon: String, color: Color, tint: Color? = nil) -> some View {
        Image(systemName: icon)
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 52, height: 52)
            .contentShape(Circle())
            .homeFloatingGlass(in: Circle(), tint: tint)
    }

    private var finishCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("结束本次骑行记录？")
                .font(.headline).foregroundStyle(DS.textPrimary)
            Text("请在停车后操作。")
                .font(.footnote).foregroundStyle(DS.textSecondary)
            Button {
                confirmFinish = false
                if let result = recorder.finish() { sheet = .report(result) }
            } label: {
                Text("结束并查看报告")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DS.red)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(DS.red.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("ride-home-confirm-finish")
        }
        .padding(14)
        .frame(maxWidth: 228)
        .homeFloatingGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), interactive: false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if confirmFinish && recording {
                // Measured above the left control, not a dialog anchored to the entire bar.
                finishCard
                    .padding(.leading, 18)
            }
            HomeFloatingGlassGroup {
                HStack(spacing: 10) {
                Button {
                    if recording {
                        confirmFinish.toggle()
                    } else if canStart {
                        recorder.start()
                    }
                } label: {
                    floatingAccessory(recording ? "stop.circle.fill" : "record.circle",
                                      color: recording ? DS.red : canStart ? DS.accentText : DS.textSecondary,
                                      tint: recording ? DS.red.opacity(0.12) : nil)
                }
                .buttonStyle(.plain)
                .disabled(!recording && !canStart)
                .accessibilityIdentifier("ride-home-toggle")
                .accessibilityLabel(recording ? (confirmFinish ? "收起结束确认" : "结束检测") : "开始录制")
                .accessibilityHint(recording ? (confirmFinish ? "继续录制" : "停车后结束并查看报告") : status)

                Button {
                    dashboard.toggleNinebotStreaming()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: streaming ? "stop.fill" : "play.fill")
                            .font(.system(size: 15, weight: .semibold))
                        Text(streaming ? "停止" : "开始")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundStyle(streaming ? DS.red : DS.accentText)
                    .frame(width: 126, height: 52)
                    .contentShape(Capsule())
                    .homeFloatingGlass(in: Capsule(), tint: streaming ? DS.red.opacity(0.12) : DS.accent.opacity(0.10))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home-floating-stream")
                .accessibilityLabel(streaming ? "停止投屏" : "开始投屏")
                .accessibilityHint("目标：\(dashboard.dashboardModel.shortActionTitle)")

                Button { sheet = .history } label: {
                    floatingAccessory("chart.xyaxis.line", color: DS.accentText)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("ride-home-reports")
                .accessibilityLabel("骑行报告")
            }
                .frame(maxWidth: .infinity)
            }
        }
        .onChange(of: recording) { active in
            if !active { confirmFinish = false }
        }
        .sheet(item: $sheet) { page in
            NavigationStack {
                Group {
                    switch page {
                    case .history: RideRecordingView(recorder: recorder, dashboard: dashboard)
                    case .report(let report): RideProcessReportView(report: report)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { sheet = nil }
                    }
                }
            }
        }
        .alert("骑行检测", isPresented: Binding(
            get: { sheet == nil && recorder.error != nil },
            set: { if !$0 && sheet == nil { recorder.error = nil } }
        )) {
            Button("好", role: .cancel) { recorder.error = nil }
        } message: {
            Text(recorder.error ?? "")
        }
    }
}

struct RideRecordingEntry: View {
    @ObservedObject var recorder: RideRecorder
    @ObservedObject var dashboard: DashboardController
    @State private var opened = false

    var body: some View {
        GroupCard {
            ListRow(title: "骑行检测",
                    subtitle: recorder.startedAt == nil ? "记录实测数据，结束后查看报告" : "正在记录，可离开此页面",
                    icon: "chart.xyaxis.line", tint: DS.accentText,
                    badge: recorder.startedAt == nil ? nil : "记录中", badgeColor: DS.red,
                    action: { opened = true })
        }
        .navigationDestination(isPresented: $opened) { RideRecordingView(recorder: recorder, dashboard: dashboard) }
    }
}

struct RideRecordingView: View {
    @ObservedObject var recorder: RideRecorder
    @ObservedObject var dashboard: DashboardController
    @State private var selected: RideReportData?
    @State private var showReport = false
    @State private var confirmFinish = false
    @State private var deletion: RideReportSummary?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                GroupCard {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        if let start = recorder.startedAt {
                            let elapsed = min(RideReportData.timeLimit, max(0, context.date.timeIntervalSince(start)))
                            ListRow(title: "正在记录 · " + RideTime.elapsed(elapsed),
                                    subtitle: "收到实车数据才记录；无读数时图表留空。",
                                    icon: "record.circle", tint: DS.red, showChevron: false)
                            RowDivider()
                            ListRow(title: "结束并查看报告", subtitle: "请在停车后操作。",
                                    icon: "stop.circle", tint: DS.red, showChevron: false, action: { confirmFinish = true })
                                .accessibilityIdentifier("ride-stop")
                        } else {
                            let available = dashboard.bleState.isConnected || dashboard.bmsState.isConnected || dashboard.meterState.isConnected || dashboard.controllerState.isConnected
                            ListRow(title: "开始骑行检测",
                                    subtitle: dashboard.isDemoMode ? "请先关闭模拟骑行，再连接实车。" :
                                        available ? "记录已连接车辆和设备的实测数据。" : "连接原车、电池或控制器后可开始。",
                                    icon: "record.circle", tint: DS.accentText,
                                    showChevron: false, action: { recorder.start() })
                                .disabled(!available || dashboard.isDemoMode)
                                .accessibilityIdentifier("ride-start")
                        }
                    }
                }
                GroupCard {
                    SwitchRow(title: "移动时自动录制",
                              subtitle: "连接九号车辆后识别实际车速，停车等候仍保持记录。确认熄火后自动保存；手动结束后需先停车再重新触发。",
                              icon: "record.circle", tint: DS.accentText,
                              isOn: $recorder.automaticEnabled)
                        .accessibilityIdentifier("ride-auto-record")
                }
                Text("骑行期间允许后台蓝牙与 GPS 速度、里程采样；报告仅保存数值，不保存坐标或路线。系统中止时曲线会留空。结束后恢复常规省电。")
                    .font(.footnote).foregroundStyle(DS.textSecondary)
                SectionHeader(title: "骑行报告")
                if recorder.history.isEmpty {
                    GroupCard {
                        ListRow(title: "暂无骑行报告", subtitle: "结束记录后，可在这里回看曲线和告警。",
                                icon: "chart.xyaxis.line", tint: DS.blue, showChevron: false)
                    }
                } else {
                    ForEach(recorder.history) { ride in
                        GroupCard {
                            ListRow(title: ride.startedAt.formatted(.dateTime.month().day().hour().minute()),
                                    subtitle: RideTime.elapsed(ride.elapsed) + " · " + (ride.interrupted ? "中断保存 · " : "") + "\(ride.eventCount) 条告警",
                                    icon: "chart.xyaxis.line", tint: DS.blue, action: {
                                        if let report = recorder.read(ride) { open(report) }
                                    })
                                .accessibilityIdentifier("ride-report-history-row")
                                .contextMenu {
                                    Button("删除报告", role: .destructive) { deletion = ride }
                                }
                        }
                    }
                    Text("共 \(recorder.history.count) 份报告")
                        .font(.caption).foregroundStyle(DS.textSecondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
        }
        .background(DS.bg.ignoresSafeArea())
        .navigationTitle("骑行检测")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showReport) {
            if let selected { RideProcessReportView(report: selected) }
        }
        .confirmationDialog("结束本次骑行记录？", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("结束并查看报告") { if let report = recorder.finish() { open(report) } }
            Button("继续记录", role: .cancel) {}
        }
        .alert("删除这份骑行报告？", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), presenting: deletion) { ride in
            Button("删除", role: .destructive) { recorder.delete(ride); deletion = nil }
            Button("取消", role: .cancel) { deletion = nil }
        }
        .alert("骑行检测", isPresented: Binding(get: { recorder.error != nil }, set: { if !$0 { recorder.error = nil } })) {
            Button("好", role: .cancel) { recorder.error = nil }
        } message: { Text(recorder.error ?? "") }
        .onAppear { recorder.load(); recorder.expire() }
        .onChange(of: recorder.latestReport?.id) { _ in
            if !showReport, let report = recorder.latestReport { open(report) }
        }
    }

    private func open(_ ride: RideReportData) { selected = ride; showReport = true }
}

private enum RideTime {
    static func elapsed(_ seconds: TimeInterval) -> String {
        let n = Int(max(0, seconds))
        if n >= 3600 { return String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) }
        return String(format: "%02d:%02d", n / 60, n % 60)
    }
}

private struct RideProcessReportView: View {
    let report: RideReportData
    private let stats: [RideMetric: RideMetricStatistics]
    private struct MetricGroup: Identifiable {
        let group: RideReportChartGroup
        let metrics: [RideMetric]
        var id: RideReportChartGroup { group }
    }
    private let groups: [MetricGroup]
    private let pressure: RideSpreadAnalysis
    @State private var expandedGroups: Set<RideReportChartGroup> = []
    @State private var selectedMetrics: [RideReportChartGroup: RideMetric] = [:]
    @State private var metricPicker: MetricGroup?
    private struct ExportItem: Identifiable {
        let url: URL
        var id: URL { url }
    }
    @State private var exportItem: ExportItem?
    @State private var exportToClean: URL?
    @State private var exporting = false
    @State private var exportError = false

    init(report: RideReportData) {
        self.report = report
        stats = Dictionary(uniqueKeysWithValues: report.metrics.compactMap { metric in
            RideMetricStatistics(report.series[metric] ?? []).map { (metric, $0) }
        })
        groups = RideReportChartGroup.allCases.compactMap { group in
            let metrics = group.metrics(in: report)
            return metrics.isEmpty ? nil : MetricGroup(group: group, metrics: metrics)
        }
        pressure = report.spreadAnalysis
    }

    private var speedMetric: RideMetric? {
        preferredMetric([.speed, .gpsSpeed, .controllerSpeed])
    }
    private var powerMetric: RideMetric? {
        preferredMetric([.bmsPower, .meterPower, .vehiclePower, .controllerPower])
    }
    // Never summarize a short, truncated source as the entire trip when a more
    // continuous source is available. Keep sources distinct and visibly named.
    private func preferredMetric(_ choices: [RideMetric]) -> RideMetric? {
        let available = choices.filter { stats[$0] != nil }
        let coverage = Dictionary(uniqueKeysWithValues: available.map { metric in
            let points = report.series[metric] ?? []
            return (metric, zip(points, points.dropFirst()).reduce(0.0) { total, pair in
                total + (pair.0.segment == pair.1.segment ? max(0, pair.1.second - pair.0.second) : 0)
            })
        })
        let best = coverage.values.max() ?? 0
        return available.first { (coverage[$0] ?? 0) >= best * 0.70 }
    }
    private var distanceMetric: RideMetric? {
        [.gpsDistance, .vehicleTripDistance, .controllerTripDistance].first {
            guard let reading = stats[$0] else { return false }
            if $0 == .gpsDistance { return true }
            return (reading.change ?? -1) >= 0
        }
    }
    private var distance: Double? {
        guard let metric = distanceMetric, let reading = stats[metric] else { return nil }
        return metric == .gpsDistance ? reading.last.value : reading.change
    }
    private var thermalMetrics: [RideMetric] {
        groups.first { $0.group == .temperature }?.metrics ?? []
    }
    private var mainThermalMetrics: [RideMetric] {
        report.preferredThermalMetrics
    }
    private var temperaturePeakMetric: RideMetric? {
        if stats[.batteryMOSTemp] != nil { return .batteryMOSTemp }
        return mainThermalMetrics.max { (stats[$0]?.high.value ?? -.infinity) < (stats[$1]?.high.value ?? -.infinity) }
    }
    private var allExpanded: Bool { !groups.isEmpty && expandedGroups.count == groups.count }
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // One lazy container owns every chart and every event. No nested lazy stacks
                // or chart gesture recognizers can interfere with vertical scroll measurement.
                LazyVStack(alignment: .leading, spacing: 12) {
                    overview
                        .id("report-overview")
                    if speedMetric != nil || powerMetric != nil {
                        sectionTitle("骑行表现").id("report-motion")
                        if let speedMetric { metricCard(speedMetric, tint: DS.accentText) }
                        if let powerMetric { metricCard(powerMetric, tint: DS.blue) }
                    }
                    sectionTitle("动态单体压差").id("report-spread")
                    spreadCard
                    sectionTitle("温度变化").id("report-thermal")
                    thermalCard
                    if !groups.isEmpty {
                        HStack {
                            sectionTitle("完整过程数据")
                            Spacer()
                            Button(allExpanded ? "全部收起" : "展开各组") {
                                expandedGroups = allExpanded ? [] : Set(groups.map { $0.group })
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DS.accentText)
                            .accessibilityIdentifier("ride-report-expand-all")
                        }
                        .id("report-data")
                        note("按来源选择指标，拖动图表下方的时间滑块读取实际采样。所有数据仍可导出。")
                        ForEach(groups) { entry in
                            groupHeader(entry.group, count: entry.metrics.count)
                                .id("group-" + entry.group.rawValue)
                            if expandedGroups.contains(entry.group) {
                                groupExplorer(entry)
                                    .id("explorer-" + entry.group.rawValue)
                            }
                        }
                    }
                    sectionTitle("告警时间线").id("report-events")
                    if report.events.isEmpty {
                        empty("未记录到告警", "不代表未采样时段没有异常。", "bell")
                    } else {
                        ForEach(report.events) { event in
                            HStack(alignment: .top, spacing: 9) {
                                Circle().fill(DS.amber).frame(width: 8, height: 8)
                                    .padding(.top, 6)
                                Text(RideTime.elapsed(event.second))
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(DS.textSecondary)
                                    .frame(minWidth: 48, alignment: .leading)
                                Text(event.text)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(DS.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    VStack(spacing: 5) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 18))
                        Text("报告结束").font(.subheadline.weight(.medium))
                        Text("共 \(report.metrics.count) 项有效数据 · \(report.events.count) 条告警")
                            .font(.caption)
                    }
                    .foregroundStyle(DS.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ride-report-end")
                    .id("report-end")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .accessibilityIdentifier("ride-report-scroll")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button(action: exportReport) {
                        if exporting {
                            ProgressView()
                        } else {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                    .disabled(exporting)
                    .accessibilityLabel("导出骑行记录")
                    .accessibilityIdentifier("ride-report-export")
                    Button {
                        proxy.scrollTo("report-end", anchor: .bottom)
                    } label: {
                        Image(systemName: "arrow.down.to.line")
                    }
                    .accessibilityLabel("报告末尾")
                    .accessibilityIdentifier("ride-report-jump-end")
                    directoryMenu(proxy)
                }
            }
        }
        .navigationTitle("骑行报告")
        .navigationBarTitleDisplayMode(.inline)
        .background(DS.bg.ignoresSafeArea())
        .sheet(item: $exportItem, onDismiss: {
            if let file = exportToClean { RideReportExport.removeTemporaryFile(file) }
            exportToClean = nil
        }) { item in
            ActivityShareSheet(items: [item.url]) { exportItem = nil }
        }
        .sheet(item: $metricPicker) { entry in
            NavigationStack {
                List(entry.metrics) { metric in
                    Button {
                        selectedMetrics[entry.group] = metric
                        metricPicker = nil
                    } label: {
                        HStack {
                            Text(metric.label.name).foregroundStyle(DS.textPrimary)
                            Spacer()
                            Text(metric.displayUnit).font(.caption).foregroundStyle(DS.textSecondary)
                            if metric == (selectedMetrics[entry.group] ?? entry.metrics[0]) {
                                Image(systemName: "checkmark").foregroundStyle(DS.accentText)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ride-report-choose-" + metric.rawValue)
                }
                .listStyle(.plain)
                .navigationTitle(entry.group.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { metricPicker = nil } } }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert("无法导出骑行记录", isPresented: $exportError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请确认手机有可用存储空间，再试一次。原报告不受影响。")
        }
    }

    private func exportReport() {
        guard !exporting, exportItem == nil else { return }
        exporting = true
        let ride = report
        Task {
            do {
                let url = try await Task.detached(priority: .userInitiated) {
                    try RideReportExport.write(ride, directory: FileManager.default.temporaryDirectory)
                }.value
                exportToClean = url
                exportItem = ExportItem(url: url)
            } catch {
                exportError = true
            }
            exporting = false
        }
    }

    private func directoryMenu(_ proxy: ScrollViewProxy) -> some View {
        Menu {
            Button("骑行概况") { proxy.scrollTo("report-overview", anchor: .top) }
            if speedMetric != nil || powerMetric != nil {
                Button("骑行表现") { proxy.scrollTo("report-motion", anchor: .top) }
            }
            Button("动态单体压差") { proxy.scrollTo("report-spread", anchor: .top) }
            Button("温度变化") { proxy.scrollTo("report-thermal", anchor: .top) }
            if !groups.isEmpty {
                Button("完整过程数据") { proxy.scrollTo("report-data", anchor: .top) }
            }
            ForEach(groups) { entry in
                Button(entry.group.title) { proxy.scrollTo("group-" + entry.group.rawValue, anchor: .top) }
            }
            Button("告警时间线") { proxy.scrollTo("report-events", anchor: .top) }
            Button("报告末尾") { proxy.scrollTo("report-end", anchor: .bottom) }
        } label: {
            Image(systemName: "list.bullet")
        }
        .accessibilityLabel("报告目录")
        .accessibilityIdentifier("ride-report-directory")
    }

    private var overview: some View {
        GroupCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(report.startedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.subheadline.weight(.medium)).foregroundStyle(DS.textSecondary)
                    Spacer(minLength: 6)
                    if report.interrupted {
                        Text("中断保存").font(.caption.weight(.semibold)).foregroundStyle(DS.amber)
                    }
                }
                Text(RideTime.elapsed(report.elapsed))
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(DS.textPrimary)
                Text("记录时长").font(.caption).foregroundStyle(DS.textSecondary)
                Divider()
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 14) {
                    GridRow {
                        summaryItem("最高车速", speedMetric.flatMap { stats[$0] }.map { number($0.high.value) + " km/h" } ?? "—",
                                    speedMetric?.label.name ?? "未收到车速")
                        summaryItem("记录里程", distance.map { number($0, precision: 2) + " km" } ?? "—",
                                    distanceMetric?.label.name ?? "缺少可靠读数")
                    }
                    GridRow {
                        summaryItem("有效数据", "\(report.metrics.count) 项", "仅实测读数")
                        summaryItem("告警", "\(report.events.count) 条", "见告警时间线")
                    }
                }
                Divider()
                note(report.lastTelemetrySecond.map { "最后有效采样 \(RideTime.elapsed($0)) · 缺口表示未收到数据。" } ?? "未收到有效采样。")
            }
            .padding(16)
        }
    }

    private func summaryItem(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(DS.textSecondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
                .foregroundStyle(DS.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption).foregroundStyle(DS.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var spreadCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let peak = pressure.peak {
                GroupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(spreadVolts(peak.value) + " V")
                                .font(.title.weight(.semibold)).monospacedDigit()
                                .foregroundStyle(DS.amber)
                            Spacer()
                            Text("峰值 · " + RideTime.elapsed(peak.second))
                                .font(.caption).foregroundStyle(DS.textSecondary)
                        }
                        if let current = pressure.peakCurrent {
                            note("峰值出现时同步电流 \(number(current)) A")
                        }
                        RideMetricChart(report: report, metric: report.spreadMetric, tint: DS.amber, highlight: peak, height: 185)
                        if !(report.series[report.spreadCurrentMetric] ?? []).isEmpty {
                            Text("同步电池电流 · A").font(.subheadline.weight(.semibold)).foregroundStyle(DS.textPrimary)
                            RideMetricChart(report: report, metric: report.spreadCurrentMetric, tint: DS.blue, height: 145)
                        }
                        Divider()
                        if let comparison = pressure.comparison {
                            HStack(alignment: .top, spacing: 14) {
                                summaryItem("低电流峰值", spreadVolts(comparison.nearIdlePeak) + " V", "\(comparison.nearIdleCount) 个同步样本")
                                summaryItem("放电负载峰值", spreadVolts(comparison.loadPeak) + " V", "\(comparison.loadCount) 个同步样本")
                            }
                            note("同一连续时段：|电流| ≤ 2 A 与放电 ≥ 10 A；分组仅用于对比。")
                        } else {
                            note("缺少同一连续时段各 3 个同步样本，暂不比较负载压差。")
                        }
                    }.padding(14)
                }
                note(report.spreadMetric == .meterSpread ? "来源：计量器转发压差；同接收帧不保证物理同步。" : "来源：电池数据。最高与最低单体电压之差，不是整包电压下降。")
            } else {
                empty("未收到单体压差", "需设备实际返回单体压差，整包电压不能代替。", "battery.75percent")
            }
        }
    }

    private var thermalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let metric = temperaturePeakMetric, let reading = stats[metric] {
                GroupCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(metric == .batteryMOSTemp ? "电池 MOS 峰值" : "其他温度峰值").font(.caption).foregroundStyle(DS.textSecondary)
                        HStack(alignment: .firstTextBaseline) {
                            Text(number(reading.high.value) + " °C")
                                .font(.title.weight(.semibold)).monospacedDigit().foregroundStyle(DS.red)
                            Spacer()
                            Text(metric.label.name).font(.caption).foregroundStyle(DS.textSecondary)
                        }
                        RideMetricChart(report: report, metric: metric, tint: DS.red, highlight: reading.high, height: 180)
                        Divider()
                        ForEach(mainThermalMetrics.prefix(4)) { item in
                            if let value = stats[item] {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(item.label.name).font(.subheadline.weight(.semibold))
                                        Spacer()
                                        Text(number(value.high.value) + " °C").font(.subheadline.weight(.medium)).monospacedDigit()
                                    }
                                    .foregroundStyle(DS.textPrimary)
                                    note(temperatureSummary(value))
                                }
                                if item != mainThermalMetrics.prefix(4).last { Divider() }
                            }
                        }
                        if stats[.batteryMOSTemp] == nil {
                            note("未收到电池 MOS 温度，不以其他探头读数代替。")
                        }
                        note("共 \(thermalMetrics.count) 项温度读数，全部曲线在下方温度明细。")
                        if thermalMetrics.contains(where: { $0.rawValue.hasPrefix("temperatureRank") }) {
                            note("排序温度是每帧有效探头按高低排列，并非固定探头编号。")
                        }
                    }.padding(14)
                }
            } else {
                empty("未收到电池 MOS 温度", thermalMetrics.isEmpty
                      ? "设备没有返回可显示的温度读数。"
                      : "其他实际温度在下方温度明细，不作为 MOS 温度。", "thermometer.medium")
            }
        }
    }

    private func groupHeader(_ group: RideReportChartGroup, count: Int) -> some View {
        let open = expandedGroups.contains(group)
        return Button {
            if open { expandedGroups.remove(group) } else { expandedGroups.insert(group) }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.title).font(.headline).foregroundStyle(DS.textPrimary)
                    Text("\(count) 项指标 · 可逐项查看").font(.caption).foregroundStyle(DS.textSecondary)
                }
                Spacer()
                Image(systemName: open ? "chevron.up" : "chevron.down")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(DS.accentText)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DS.surface, in: RoundedRectangle(cornerRadius: DS.innerRadius))
            .overlay { RoundedRectangle(cornerRadius: DS.innerRadius).stroke(DS.border, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(group.title + "，\(count) 项")
        .accessibilityValue(open ? "已展开" : "已收起")
        .accessibilityIdentifier("ride-report-group-" + group.rawValue)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.headline.weight(.semibold)).foregroundStyle(DS.textPrimary)
            .padding(.top, 7)
            .accessibilityAddTraits(.isHeader)
    }

    private func temperatureSummary(_ value: RideMetricStatistics) -> String {
        if let change = value.change {
            let signed = (change > 0 ? "+" : "") + number(change)
            return "\(number(value.first.value)) → \(number(value.last.value)) °C（\(signed) °C）"
        }
        if value.count == 1 { return "仅 1 个样本" }
        return "采样中断，不计算净变化"
    }

    private func spreadVolts(_ raw: Double) -> String { String(format: "%.3f", raw / 1000) }
    private func number(_ value: Double, precision: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...precision)))
    }
    private func note(_ string: String) -> some View {
        Text(string).font(.footnote).foregroundStyle(DS.textSecondary)
    }
    private func empty(_ title: String, _ subtitle: String, _ icon: String) -> some View {
        GroupCard { ListRow(title: title, subtitle: subtitle, subtitleLineLimit: 4,
                            icon: icon, tint: DS.textSecondary, showChevron: false) }
    }
    private func groupExplorer(_ entry: MetricGroup) -> some View {
        let metric = selectedMetrics[entry.group] ?? entry.metrics[0]
        let index = entry.metrics.firstIndex(of: metric) ?? 0
        return GroupCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Button {
                        selectedMetrics[entry.group] = entry.metrics[max(0, index - 1)]
                    } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.disabled(index == 0).accessibilityLabel("上一个指标")
                    Button { metricPicker = entry } label: {
                        VStack(spacing: 3) {
                            HStack(spacing: 5) {
                                Text(metric.label.name).font(.subheadline.weight(.semibold))
                                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                            }
                            Text("\(index + 1) / \(entry.metrics.count) · \(metric.displayUnit)")
                                .font(.caption).foregroundStyle(DS.textSecondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }.accessibilityIdentifier("ride-report-metric-picker-" + entry.group.rawValue)
                    Button {
                        selectedMetrics[entry.group] = entry.metrics[min(entry.metrics.count - 1, index + 1)]
                    } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
                    }.disabled(index == entry.metrics.count - 1).accessibilityLabel("下一个指标")
                }
                .foregroundStyle(DS.accentText)
                .buttonStyle(.plain)
                .background(DS.surfaceHigh, in: RoundedRectangle(cornerRadius: DS.smallRadius))
                metricContent(metric, tint: entry.group == .temperature ? DS.red : DS.blue, interactive: true)
                    .id(metric)
            }.padding(14)
        }
    }

    private func metricCard(_ metric: RideMetric, tint: Color) -> some View {
        GroupCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(metric.label.name + " · " + metric.displayUnit)
                    .font(.headline).foregroundStyle(DS.textPrimary)
                metricContent(metric, tint: tint, interactive: false)
            }.padding(14)
        }
        .accessibilityIdentifier("ride-report-chart-" + metric.rawValue)
    }

    private func metricContent(_ metric: RideMetric, tint: Color, interactive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let value = stats[metric] {
                HStack(alignment: .top, spacing: 10) {
                    summaryItem("最低", formatted(metric, value.low.value), RideTime.elapsed(value.low.second))
                    summaryItem("最高", formatted(metric, value.high.value), RideTime.elapsed(value.high.second))
                    summaryItem("末次", formatted(metric, value.last.value), RideTime.elapsed(value.last.second))
                }
                RideMetricChart(report: report, metric: metric, tint: tint, highlight: value.high,
                                height: interactive ? 220 : 190, interactive: interactive)
                note("\(value.count) 个采样 · \(RideTime.elapsed(value.first.second))–\(RideTime.elapsed(value.last.second))")
                if value.last.second < report.elapsed - max(10, metric.maximumGap) {
                    note("此指标后段无数据，未补零或推算。")
                }
                if metric.label.unit == "°C" { note(temperatureSummary(value)) }
            }
        }
    }

    private func formatted(_ metric: RideMetric, _ raw: Double) -> String {
        if metric.isSpread { return spreadVolts(raw) }
        return number(raw, precision: RideMetric.cellMetric(metric) || metric == .cellMin || metric == .cellMax ? 3 : 2)
    }

}

private struct RideMetricChart: View {
    let report: RideReportData
    let metric: RideMetric
    let tint: Color
    var highlight: RideSample?
    let height: CGFloat
    var interactive = false
    @State private var cursor: Double?
    @State private var zoom: Int = 0

    private var duration: Double { max(3, report.elapsed) }
    private var domain: ClosedRange<Double> {
        guard zoom > 0, duration > Double(zoom) else { return 0...duration }
        let width = Double(zoom)
        let start = min(duration - width, max(0, (cursor ?? duration / 2) - width / 2))
        return start...(start + width)
    }
    private var ticks: [Double] {
        let intervals: [Double] = [1, 2, 5, 10, 15, 30, 60, 120, 180, 300, 600, 900, 1800, 3600, 7200, 10800, 14400]
        let step = intervals.first { $0 >= (domain.upperBound - domain.lowerBound) / 3 } ?? 14400
        let first = ceil(domain.lowerBound / step) * step
        return Array(stride(from: first, through: domain.upperBound, by: step))
    }
    private var selected: RideSample? {
        guard let cursor, let samples = report.series[metric], let first = samples.first, let last = samples.last,
              cursor >= first.second, cursor <= last.second else { return nil }
        // Binary search original observations, never interpolated or decimated values.
        var lo = 0, hi = samples.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if samples[mid].second < cursor { lo = mid + 1 } else { hi = mid }
        }
        let candidates = [max(0, lo - 1), min(samples.count - 1, lo)]
        if lo > 0, lo < samples.count, samples[lo - 1].segment != samples[lo].segment,
           cursor > samples[lo - 1].second, cursor < samples[lo].second { return nil }
        guard let i = candidates.min(by: { abs(samples[$0].second - cursor) < abs(samples[$1].second - cursor) }),
              abs(samples[i].second - cursor) <= metric.maximumGap / 2 else { return nil }
        return samples[i]
    }
    private var marker: RideSample? { (cursor == nil ? highlight : selected).flatMap { domain.contains($0.second) ? $0 : nil } }
    private var axisPrecision: Int {
        metric.isSpread || RideMetric.cellMetric(metric) || metric == .cellMin || metric == .cellMax ? 3 : 1
    }

    @available(iOS 18.0, *)
    private func vectorChart(_ points: [RideSample], singletons: Set<Int>) -> some View {
        let lines = points.filter { !singletons.contains($0.segment) }
        let dots = points.filter { singletons.contains($0.segment) }
        return Chart {
            if !lines.isEmpty {
                LinePlot(lines, x: .value("用时", \.second),
                         y: .value(metric.displayUnit, \.value),
                         series: .value("连续采样段", \.segment))
                    .foregroundStyle(tint).lineStyle(StrokeStyle(lineWidth: 1.7))
            }
            if !dots.isEmpty {
                PointPlot(dots, x: .value("用时", \.second),
                          y: .value(metric.displayUnit, \.value))
                    .foregroundStyle(tint)
            }
            if let cursor { RuleMark(x: .value("查看时间", cursor)).foregroundStyle(DS.textSecondary.opacity(0.75)) }
            if let marker {
                PointMark(x: .value("采样用时", marker.second), y: .value(metric.displayUnit, metric.displayValue(marker.value)))
                    .foregroundStyle(tint).symbolSize(52)
            }
        }
    }

    private func standardChart(_ points: [RideSample], singletons: Set<Int>) -> some View {
        Chart {
            ForEach(points) { point in
                if singletons.contains(point.segment) {
                    PointMark(x: .value("用时", point.second), y: .value(metric.displayUnit, point.value))
                        .foregroundStyle(tint)
                } else {
                    LineMark(x: .value("用时", point.second), y: .value(metric.displayUnit, point.value),
                             series: .value("连续采样段", point.segment))
                        .foregroundStyle(tint)
                }
            }
            if let cursor { RuleMark(x: .value("查看时间", cursor)).foregroundStyle(DS.textSecondary.opacity(0.75)) }
            if let marker {
                PointMark(x: .value("采样用时", marker.second), y: .value(metric.displayUnit, metric.displayValue(marker.value)))
                    .foregroundStyle(tint).symbolSize(52)
            }
        }
    }

    @ViewBuilder
    private func plot(_ points: [RideSample], singletons: Set<Int>) -> some View {
        if #available(iOS 18.0, *) {
            vectorChart(points, singletons: singletons)
        } else {
            standardChart(points, singletons: singletons)
        }
    }

    var body: some View {
        let raw = zoom == 0 || !interactive ? report.graph(metric, limit: 420) :
            (report.series[metric] ?? []).filter { domain.contains($0.second) }
        let points = raw.map { RideSample(second: $0.second, value: metric.displayValue($0.value), segment: $0.segment) }
        let singletons = Set(Dictionary(grouping: points, by: \.segment).filter { $0.value.count == 1 }.keys)
        VStack(alignment: .leading, spacing: 8) {
            if interactive {
                Picker("时间范围", selection: $zoom) {
                    Text("全程").tag(0)
                    Text("5 分钟").tag(300)
                    Text("1 分钟").tag(60)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("ride-report-time-range")
                .onChange(of: zoom) { value in
                    if value > 0, cursor == nil { cursor = highlight?.second ?? duration / 2 }
                }
            }
            plot(points, singletons: singletons)
                .chartXScale(domain: domain)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis {
                    AxisMarks(values: ticks) { tick in
                        AxisGridLine().foregroundStyle(DS.separator)
                        AxisValueLabel {
                            if let value = tick.as(Double.self) {
                                Text(RideTime.elapsed(value)).font(.caption2.monospacedDigit()).foregroundStyle(DS.textSecondary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { tick in
                        AxisGridLine().foregroundStyle(DS.separator)
                        AxisValueLabel {
                            if let value = tick.as(Double.self) {
                                Text(value.formatted(.number.precision(.fractionLength(0...axisPrecision))))
                                    .font(.caption2.monospacedDigit()).foregroundStyle(DS.textSecondary)
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }
                    }
                }
                .frame(height: height)
                .allowsHitTesting(false)
                .accessibilityLabel(metric.label.name + "随骑行时间变化")
            if interactive {
                HStack(alignment: .firstTextBaseline) {
                    Text(cursor.map(RideTime.elapsed) ?? "拖动查看采样")
                        .font(.caption.monospacedDigit()).foregroundStyle(DS.textSecondary)
                    Spacer()
                    if let selected {
                        Text(metric.displayValue(selected.value).formatted(.number.precision(.fractionLength(0...max(axisPrecision, 2)))) + " " + metric.displayUnit)
                            .font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(DS.textPrimary)
                        Text(RideTime.elapsed(selected.second)).font(.caption2.monospacedDigit()).foregroundStyle(DS.textSecondary)
                    } else if cursor != nil {
                        Text("此处无采样").font(.caption).foregroundStyle(DS.textSecondary)
                    }
                }
                Slider(value: Binding(get: { cursor ?? 0 }, set: { cursor = $0 }), in: 0...duration)
                    .tint(DS.accentText)
                    .accessibilityLabel("查看骑行时间")
                    .accessibilityIdentifier("ride-report-time-slider")
            }
        }
    }
}
