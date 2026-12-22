#!/bin/sh
# Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let start = Date(timeIntervalSince1970: 1_000)
func at(_ n: Double) -> Date { start.addingTimeInterval(n) }
var motion = RideMotionTrigger()
func speed(_ t: Double, _ value: Double?, now: Double? = nil) -> Date? {
    motion.observe(speed: value, stamp: at(t), now: at(now ?? t))
}
precondition(speed(0, 0) == nil && speed(0.1, 2) == nil)
precondition(speed(0.1, 2, now: 1) == nil) // same frame repeated
precondition(speed(0.2, 0) == nil)
precondition(speed(1, 2) == nil && speed(1.6, 2) == at(1))
motion.suppressUntilStopped()
precondition(speed(2, 18) == nil && speed(5, 18) == nil)
precondition(speed(6, 0) == nil && speed(7, 0, now: 11) == nil && motion.requiresStop)
precondition(speed(12, 0) == nil && speed(14.1, 0) == nil && !motion.requiresStop)
precondition(speed(15, 2) == nil && speed(19, 2) == at(15)) // standby cadence
motion.resetSamples()
precondition(speed(20, 2) == nil && speed(28, 2) == nil && speed(29, 2) == at(28))
motion.suppressUntilStopped()
motion.resetSamples() // disconnect/reconnect must not rearm while moving
precondition(speed(30, 12) == nil && speed(34, 12) == nil && motion.requiresStop)
var ignition = RideIgnitionEndGate()
precondition(!ignition.observe(power: true, stamp: 10, now: 10, moving: false))
precondition(!ignition.observe(power: false, stamp: 11, now: 11, moving: true))
precondition(!ignition.observe(power: false, stamp: 12, now: 12, moving: false))
precondition(!ignition.observe(power: false, stamp: 12, now: 13, moving: false))
precondition(!ignition.observe(power: false, stamp: 13, now: 22, moving: false))
precondition(ignition.observe(power: false, stamp: 14, now: 14, moving: false))
motion.rearmAfterConfirmedPowerOff()
precondition(speed(40, 2) == nil && speed(41, 2) == at(40))
print("PASS ignition end: stationary at red light, moving, stale and duplicate OFF, confirmed shutdown")
print("PASS automatic motion trigger: fresh distinct moving frames, stationary, stale, standby, gaps, manual finish and reconnect")
var ride = RideReportData(startedAt: start)
func put(_ m: RideMetric, _ v: Double, _ t: Double, now: Double? = nil, broken: Bool = false) -> Bool {
    ride.record(m, value: v, stamp: at(t), now: at(now ?? t), breakBefore: broken)
}
precondition(!ride.hasData && !put(.speed, 9, -1) && !put(.speed, 9, 1, now: 5))
precondition(!put(.speed, .nan, 0) && !put(.speed, 15, 2, now: 0))
precondition(put(.speed, 0, 1) && !put(.speed, 3, 1.2) && !put(.speed, 3, 0.5))
precondition(put(.speed, 18, 2) && put(.speed, 27, 10) && put(.speed, 24, 11, broken: true))
precondition(ride.series[.speed]?.map(\.segment) == [0, 0, 1, 2])
precondition(ride.series[.speed]?.first?.value == 0)
precondition(put(.vehicleVoltage, 77.46, 2) && put(.bmsVoltage, 76.91, 2))
precondition(ride.series[.vehicleVoltage]?.first?.value == 77.46 && ride.series[.bmsVoltage]?.first?.value == 76.91)
precondition(!ride.metrics.contains(.vehicleCharge))
ride.recordEvent("短路保护（测试数据）", at: at(12))
for i in 13..<2200 {
    let value = i == 579 ? 41.3 : i == 588 ? 85.6 : 73.3
    precondition(put(.bmsVoltage, value, Double(i)))
}
let reduced = ride.graph(.bmsVoltage, limit: 120)
precondition(reduced.count < 260 && reduced.contains { $0.value == 41.3 } && reduced.contains { $0.value == 85.6 })
precondition(reduced.map(\.second) == reduced.map(\.second).sorted())
precondition(!put(.speed, 5, RideReportData.timeLimit))
let disk = RideReportDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
try disk.writeDraft(ride)
try disk.recover()
let summaries = try disk.reports()
let restored = try disk.read(disk.location(ride.id))
precondition(summaries.count == 1 && restored.interrupted && restored.elapsed == 2199 && restored.events.first?.second == 12)
precondition(restored.series[.speed]?.map(\.segment) == [0, 0, 1, 2])
precondition(!FileManager.default.fileExists(atPath: disk.active.path))
var completed = RideReportData(startedAt: at(2300))
completed.endedAt = at(2330)
try disk.save(completed)
try disk.writeDraft(completed)
try disk.recover()
let verified = try disk.read(disk.location(completed.id))
precondition(!verified.interrupted && verified.elapsed == 30 && !verified.hasData)
try disk.delete(ride.id)
let remaining = try disk.reports()
precondition(remaining.count == 1 && remaining.first?.id == completed.id)
var dynamics = RideReportData(startedAt: start)
func paired(_ n: Double, spread: Double, current: Double?, broken: Bool = false) {
    precondition(dynamics.record(.cellSpread, value: spread, stamp: at(n), now: at(n), breakBefore: broken))
    if let current {
        precondition(dynamics.record(.spreadPairedCurrent, value: current, stamp: at(n), now: at(n), breakBefore: broken))
    }
}
paired(1, spread: 17, current: 0)
paired(2, spread: 19, current: -1)
paired(3, spread: 20, current: 2)
paired(4, spread: 32, current: -10)
paired(5, spread: 40, current: -20)
paired(6, spread: 34, current: -24)
paired(7, spread: 65, current: 20) // Regen cannot count as a discharge load.
paired(8, spread: 92, current: nil) // Old or unpaired pressure has no inferred current.
paired(20, spread: 99, current: -20, broken: true) // Separate session.
let analysis = dynamics.spreadAnalysis
precondition(analysis.peak?.second == 20 && analysis.peak?.value == 99 && analysis.peakCurrent == -20)
precondition(analysis.comparison?.nearIdlePeak == 20 && analysis.comparison?.loadPeak == 40)
precondition(analysis.comparison?.nearIdleCount == 3 && analysis.comparison?.loadCount == 3)
precondition(!dynamics.metrics.contains(.spreadPairedCurrent))
precondition(ride.spreadAnalysis.comparison == nil) // The previous on-disk format has no exact paired current.
var split = RideReportData(startedAt: start)
for i in 1...6 {
    let stamp = at(Double(i))
    precondition(split.record(.cellSpread, value: Double(i), stamp: stamp, now: stamp, breakBefore: i == 4))
    precondition(split.record(.spreadPairedCurrent, value: i < 4 ? 0 : -20, stamp: stamp, now: stamp, breakBefore: i == 4))
}
precondition(split.spreadAnalysis.comparison == nil)
precondition(dynamics.record(.batteryTemp, value: 28, stamp: at(1), now: at(1), breakBefore: false))
precondition(dynamics.record(.batteryTemp, value: 37, stamp: at(2), now: at(2), breakBefore: false))
precondition(dynamics.record(.batteryTemp, value: 34, stamp: at(3), now: at(3), breakBefore: false))
precondition(dynamics.temperature(.batteryTemp)?.change == 6 && dynamics.temperature(.batteryTemp)?.peak.second == 2)
precondition(dynamics.record(.batteryTemp, value: 54, stamp: at(4), now: at(4), breakBefore: true))
precondition(dynamics.temperature(.batteryTemp)?.change == nil)
precondition(dynamics.temperature(.motorTemp) == nil)
// New full charts retain original archive semantics, cell ordering and cadence.
var full = RideReportData(startedAt: start)
let c1 = RideMetric.cell(0)!
let c21 = RideMetric.cell(20)!
precondition(c1.label.name == "单体 1 电压" && RideMetric.cell(64) == nil)
precondition(RideMetric.temperatureRank(0)?.label.unit == "°C")
for (m, v) in [(c1, 3.73), (c21, 3.71), (RideMetric.phaseA, 0), (.gpsSpeed, 0),
               (.frontPressure, 2.4), (.batteryMinTemp, 27), (.bmsRemaining, 45.6)] {
    precondition(full.record(m, value: v, stamp: at(1), now: at(1), breakBefore: false))
}
precondition(!full.record(c1, value: 3.70, stamp: at(2), now: at(2), breakBefore: false))
precondition(full.record(c1, value: 3.60, stamp: at(6), now: at(6), breakBefore: false))
precondition(full.record(c1, value: 3.72, stamp: at(12), now: at(12), breakBefore: true))
precondition(full.series[c1]?.map(\.segment) == [0, 0, 1])
precondition(full.lastTelemetrySecond == 12)
let roundTrip = try JSONDecoder().decode(RideReportData.self, from: JSONEncoder().encode(full))
precondition(roundTrip.metrics.count == 7 && roundTrip.series[.phaseA]?.first?.value == 0)
precondition(roundTrip.series[c21]?.first?.value == 3.71)
// Missing TPMS is not a temperature; preserve a genuine zero with pressure.
precondition(RideReportData.tireTemperature(0, pressure: nil) == nil)
precondition(RideReportData.tireTemperature(0, pressure: 2.4) == 0)
precondition(RideReportData.tireTemperature(-3, pressure: 2.4) == -3)
precondition(RideReportData.tireTemperature(nil, pressure: 2.4) == nil)
var legacyTemperature = RideReportData(startedAt: start)
for (metric, value) in [(RideMetric.frontTireTemp, 0.0), (.rearTireTemp, 0),
                        (.batteryTemp, 11), (.batteryMinTemp, 11)] {
    precondition(legacyTemperature.record(metric, value: value, stamp: at(1), now: at(1), breakBefore: false))
}
precondition(legacyTemperature.preferredThermalMetrics.isEmpty)
precondition(!legacyTemperature.metrics.contains(.frontTireTemp) && !legacyTemperature.metrics.contains(.rearTireTemp))
precondition(legacyTemperature.series[.frontTireTemp]?.count == 1) // raw export unchanged
precondition(legacyTemperature.metrics.contains(.batteryTemp)) // ordinary temperatures detail only
precondition(legacyTemperature.record(.frontPressure, value: 2.4, stamp: at(1), now: at(1), breakBefore: false))
precondition(legacyTemperature.record(.batteryMOSTemp, value: 30, stamp: at(2), now: at(2), breakBefore: false))
precondition(legacyTemperature.preferredThermalMetrics == [.batteryMOSTemp, .frontTireTemp])
precondition(!RideReportChartGroup.temperature.metrics(in: legacyTemperature).contains(.rearTireTemp))
// Direct BMS and relayed meter data never form cross-source current pairs.
var dual = RideReportData(startedAt: start)
precondition(dual.record(.meterSpread, value: 29, stamp: at(1), now: at(1), breakBefore: false))
precondition(dual.record(.meterSpreadPairedCurrent, value: -51.2, stamp: at(1), now: at(1), breakBefore: false))
precondition(dual.spreadMetric == .meterSpread && dual.spreadAnalysis.peakCurrent == -51.2)
precondition(dual.record(.cellSpread, value: 3, stamp: at(1), now: at(1), breakBefore: false))
precondition(dual.spreadMetric == .cellSpread && dual.spreadAnalysis.peakCurrent == nil)
precondition(RideMetric.cellSpread.label.unit == "mV" && RideMetric.cellSpread.displayUnit == "V")
precondition(abs(RideMetric.cellSpread.displayValue(29) - 0.029) < 0.00000001)
precondition(RideMetric.meterSpread.displayUnit == "V")
precondition(RideReportChartGroup.meter.metrics(in: dual).contains(.meterSpread))
// Every supported reported metric appears in exactly one detail group, apart from the dedicated pressure chart.
var all = RideReportData(startedAt: start)
for metric in RideMetric.allCases {
    precondition(all.record(metric, value: 1, stamp: at(1), now: at(1), breakBefore: false))
}
let grouped = RideReportChartGroup.allCases.flatMap { $0.metrics(in: all) }
precondition(Set(grouped) == Set(all.metrics.filter { $0 != .cellSpread }))
precondition(grouped.count == Set(grouped).count)
precondition(RideReportChartGroup.cells.metrics(in: all).count == 64)
precondition(RideReportChartGroup.temperature.metrics(in: all).count == all.metrics.filter { $0.label.unit == "°C" }.count)
let summary = RideMetricStatistics(full.series[c1]!)!
precondition(summary.low.value == 3.60 && summary.high.value == 3.73 && summary.change == nil)
precondition(RideMetricStatistics([]) == nil)
// Full JSON export is self-describing and preserves every independent raw sample.
dynamics.endedAt = at(22)
dynamics.recordEvent("ignored after finish", at: at(21))
let export = try RideReportExport.write(dynamics, directory: disk.directory)
let object = try JSONSerialization.jsonObject(with: Data(contentsOf: export)) as! [String: Any]
precondition(object["schema"] as? String == "ridemonitor.ride.v1")
precondition(object["durationSeconds"] as? Double == 22)
precondition(object["startedAtUnixSeconds"] as? Double == 1000)
let data = object["series"] as! [[String: Any]]
precondition(data.count == dynamics.series.count)
for series in data {
    let metric = RideMetric(rawValue: series["metric"] as! String)!
    let rows = series["samples"] as! [[Double]]
    let original = dynamics.series[metric]!
    precondition(series["unit"] as? String == metric.label.unit && rows.count == original.count)
    for (row, sample) in zip(rows, original) {
        precondition(row == [sample.second, sample.value, Double(sample.segment)])
    }
}
precondition(data.contains { $0["metric"] as? String == "spreadPairedCurrent" })
RideReportExport.removeTemporaryFile(export)
precondition(!FileManager.default.fileExists(atPath: export.path))
let earlier = try RideReportExport.write(restored, directory: disk.directory)
let earlierObject = try JSONSerialization.jsonObject(with: Data(contentsOf: earlier)) as! [String: Any]
precondition(earlierObject["interrupted"] as? Bool == true)
let exportedEvents = earlierObject["events"] as! [[String: Any]]
precondition(exportedEvents.first?["elapsedSeconds"] as? Double == 12 && exportedEvents.first?["text"] as? String == "短路保护（测试数据）")
let raw = (earlierObject["series"] as! [[String: Any]]).first { $0["metric"] as? String == "bmsVoltage" }!
precondition((raw["samples"] as! [[Double]]).count == restored.series[.bmsVoltage]!.count)
RideReportExport.removeTemporaryFile(earlier)
let emptyExport = try RideReportExport.write(completed, directory: disk.directory)
let emptyObject = try JSONSerialization.jsonObject(with: Data(contentsOf: emptyExport)) as! [String: Any]
precondition((emptyObject["series"] as! [[String: Any]]).isEmpty)
RideReportExport.removeTemporaryFile(emptyExport)
precondition(FileManager.default.fileExists(atPath: disk.location(completed.id).path))
print("PASS JSON export: all raw samples, exact timestamps, units, segment breaks, paired current, events, empty report, archive retained")
print("PASS report group coverage, full cell array, actual extrema and missing values")
print("PASS expanded metric archive, real zero, per-cell cadence and gap")
print("PASS: same-sample load vs near-idle, regen exclusion, disconnect isolation and temperature deltas")
print("PASS: real zero; stale/duplicate/out-of-order; independent sources; disconnections; chart extremes; timed alerts; recovery; finalization; history deletion")
SWIFT
swiftc iOSApp/RideReportData.swift "$tmp/main.swift" -o "$tmp/verify"
"$tmp/verify" "$tmp/reports"
