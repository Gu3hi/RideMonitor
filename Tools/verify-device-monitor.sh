#!/bin/sh
# Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
set -eu
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
var policy = DeviceMonitorPolicy()
policy.limits[.spread] = 50
precondition(DeviceMonitorMetric.spread.unit == "V")
precondition(DeviceMonitorMetric.spread.displayValue(50) == 0.05)
precondition(DeviceMonitorMetric.spread.storedValue(0.05) == 50)
precondition(policy.evaluate([.spread: 50], flags: [:])[DeviceMonitorMetric.spread.rawValue]?.contains("0.050 V") == true)
policy.limits[.cellLow] = 3.2
precondition(policy.evaluate([.spread: 50, .cellLow: 3.2], flags: [:]).count == 2)
precondition(policy.evaluate([.spread: 49, .cellLow: 3.3, .motorHot: .nan], flags: [:]).isEmpty)
let bits = (UInt64(1) << 16) | (UInt64(1) << 22) | (UInt64(1) << 42)
let protection = ANTMonitorFlags.decode(bits, table: ANTMonitorFlags.protect, prefix: "p")
precondition(protection == ["p16": "短路保护", "p42": "充电保险异常"])
precondition(ANTMonitorFlags.decode(UInt64(1) << 24, table: ANTMonitorFlags.warning, prefix: "w").isEmpty)
let start = Date(timeIntervalSince1970: 1000)
var gate = DeviceMonitorGate()
let alert = ["cellLow": "欠压"]
func step(_ n: TimeInterval, issues: [String: String] = [:], comparable: Set<String> = ["cellLow"], source: String = "a", delta: TimeInterval = 0) -> [String] {
    let t = start.addingTimeInterval(n)
    return gate.observe(source: source, timestamp: t, now: t.addingTimeInterval(delta),
                        issues: issues, comparable: comparable)
}
precondition(step(1, issues: alert, delta: 8).isEmpty)
precondition(step(2, issues: alert) == ["欠压"])
precondition(step(2).isEmpty && step(1).isEmpty)
precondition(step(3, comparable: []).isEmpty && step(4, comparable: []).isEmpty && step(5, comparable: []).isEmpty)
precondition(step(6, issues: alert).isEmpty)
precondition(step(7).isEmpty && step(8).isEmpty && step(9).isEmpty)
precondition(step(10, issues: alert) == ["欠压"])
precondition(step(11, issues: alert, source: "b") == ["欠压"])
print("PASS thresholds, ANT masks, stale/duplicate/non-comparable frames, recovery, device changes")
typealias E = DeviceMonitorEntryState
precondition(E.resolve(demo: false, hasBattery: false, hasController: false, pending: false, alerts: 3) == .noConnection)
precondition(E.resolve(demo: false, hasBattery: false, hasController: false, pending: true, alerts: 0) == .awaitingReadings)
precondition(E.resolve(demo: true, hasBattery: true, hasController: true, pending: true, alerts: 2) == .demo)
precondition(E.resolve(demo: false, hasBattery: true, hasController: false, pending: true, alerts: 0) == .live(battery: true, controller: false))
precondition(E.resolve(demo: false, hasBattery: false, hasController: true, pending: true, alerts: 0) == .live(battery: false, controller: true))
precondition(E.resolve(demo: false, hasBattery: true, hasController: true, pending: true, alerts: 0) == .live(battery: true, controller: true))
precondition(E.resolve(demo: false, hasBattery: true, hasController: false, pending: true, alerts: 3).isAlert)
print("PASS device entry: offline, waiting, demo, one or two live sources, actual alerts")

SWIFT
swiftc iOSApp/DeviceMonitorPolicy.swift "$tmp/main.swift" -o "$tmp/verify-monitor"
"$tmp/verify-monitor"
