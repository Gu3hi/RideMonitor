#!/usr/bin/env python3
# Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
"""Prepare an isolated, simulator-only Xcode UI-test project with a dense synthetic report.
Usage: python3 Tools/verify-ride-report-ui.py /tmp/existing-or-new-ride-ui-qa
Then run xcodebuild test in that directory, scheme RideReportQA, on one simulator.
Does not touch the production project or write fixtures into a real-device app.
"""
import hashlib, json, plistlib, shutil, subprocess, sys
from pathlib import Path
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
qa = Path(sys.argv[1]).resolve()
assert str(qa).startswith(("/tmp/", "/private/tmp/")) and qa != root
qa.mkdir(parents=True, exist_ok=True)
for name in ("Sources", "iOSApp", "NinebotDash.xcodeproj"):
    shutil.copytree(root / name, qa / name, dirs_exist_ok=True)
for name in ("LICENSE", "NOTICE"):
    shutil.copy2(root / name, qa / name)
shutil.copy2(root / "Tools/RideReportUITests.swift", qa / "RideReportUITests.swift")
content = qa / "iOSApp/ContentView.swift"
s = content.read_text()
needle = '''            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-openThemesTab")'''
fixture = r'''            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-rideDualBatteryQA") {
                controller.showWelcomeNotice = false
                controller.showWhatsNew = false
                controller.isDemoMode = false
                controller.autoConnectSavedDevices = false
                controller.bmsConfig = BMSConfig(enabled: true, kind: .ant, deviceNameHint: "QA board")
                controller.meterConfig = BMSConfig(enabled: true, kind: .lanbao, deviceNameHint: "QA meter")
                controller.bmsState = .connected(deviceName: "QA board")
                controller.meterState = .connected(deviceName: "QA meter")
                var board = BMSTelemetry()
                board.lastUpdatedAt = Date()
                board.detectedKind = .ant
                board.packVoltageVolts = 76.45
                board.currentAmps = 0
                board.socPercent = 42
                board.mosfetTempC = 8
                board.cellVoltagesVolts = Array(repeating: 3.640, count: 19) + [3.639, 3.642]
                board.cellCount = 21
                board.refreshDerivedMetrics()
                board.deltaCellMillivolts = 3
                controller.bmsTelemetry = board
                var meter = BMSTelemetry()
                meter.lastUpdatedAt = Date()
                meter.detectedKind = .lanbao
                meter.packVoltageVolts = 76.44
                meter.currentAmps = -51.2
                meter.socPercent = 42
                meter.deltaCellMillivolts = 29
                meter.temperaturesC = [11]
                meter.refreshDerivedMetrics()
                controller.meterTelemetry = meter
                // Keep only this isolated fixture fresh while XCTest scrolls.
                Task { @MainActor in
                    for _ in 0..<60 {
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                        board.lastUpdatedAt = Date()
                        meter.lastUpdatedAt = Date()
                        controller.bmsTelemetry = board
                        controller.meterTelemetry = meter
                    }
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-rideProximityColdQA") {
                controller.showWelcomeNotice = false
                controller.showWhatsNew = false
                controller.isDemoMode = false
                controller.installProximityColdLaunchQA()
            }
            if ProcessInfo.processInfo.arguments.contains("-rideProximityQA") {
                controller.showWelcomeNotice = false
                controller.showWhatsNew = false
                controller.autoConnectSavedDevices = false
                controller.isDemoMode = false
            }
            if ProcessInfo.processInfo.arguments.contains("-rideAutoEndQA") {
                controller.showWelcomeNotice = false
                controller.showWhatsNew = false
                controller.autoConnectSavedDevices = false
                controller.isDemoMode = false
                controller.rideRecorder.automaticEnabled = true
                controller.rideRecorder.onRecordingChanged = nil
                controller.bleState = .connected(sn: "QA", pn: "QA")
                Task { @MainActor in
                    for tick in 0..<50 {
                        let stamp = Date()
                        let uptime = ProcessInfo.processInfo.systemUptime
                        var data = VehicleBLETelemetry()
                        data.speedKmh = tick < 8 || tick >= 18 ? 0 : 12
                        data.lastSpeedUpdatedAt = stamp
                        data.lastSpeedUpdatedUptime = uptime
                        data.disStatusRaw = tick >= 30 ? 0xD803 : 0xD801
                        data.disStatusSupported = true
                        data.lastDISPowerUpdatedUptime = uptime
                        controller.consumeRideVehicleTelemetry(data)
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-rideAutoQA") {
                controller.showWelcomeNotice = false
                controller.showWhatsNew = false
                controller.autoConnectSavedDevices = false
                controller.isDemoMode = false
                controller.rideRecorder.automaticEnabled = true
                controller.rideRecorder.onRecordingChanged = nil
                controller.bleState = .connected(sn: "QA", pn: "QA")
                Task { @MainActor in
                    for tick in 0..<60 {
                        let stamp = Date()
                        var data = VehicleBLETelemetry()
                        data.speedKmh = tick < 10 ? 0 : 12
                        data.lastSpeedUpdatedAt = stamp
                        data.lastSpeedUpdatedUptime = ProcessInfo.processInfo.systemUptime
                        controller.consumeRideVehicleTelemetry(data)
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-rideReportScrollQA") ||
                ProcessInfo.processInfo.arguments.contains("-ridePopupQA") {
                controller.showWelcomeNotice = false
                controller.showWhatsNew = false
                controller.isDemoMode = false
                controller.rideRecorder.onRecordingChanged = nil
                if ProcessInfo.processInfo.arguments.contains("-ridePopupQA") {
                    controller.rideRecorder.start(now: Date().addingTimeInterval(-60))
                } else {
                    let disk = RideReportDisk(directory: URL.applicationSupportDirectory.appendingPathComponent("RideReports", isDirectory: true))
                    let start = Date().addingTimeInterval(-720)
                    var fixture = RideReportData(startedAt: start)
                    // All metrics including 64 individual cells and 16 temperature ranks;
                    // a deliberate missing period plus enough samples and alerts to stress scrolling.
                    for second in stride(from: 1, through: 600, by: 2) where !(225...265).contains(second) {
                        let stamp = start.addingTimeInterval(Double(second))
                        let wave = sin(Double(second) / 37)
                        for metric in RideMetric.allCases {
                            // Reproduce the actual reported pattern without using the user's raw file:
                            // the original vehicle's speed/power ends early, other sources continue.
                            if second > 145 && (metric == .speed || metric == .vehiclePower || metric == .vehicleTripDistance || metric == .vehicleTripDuration || metric == .vehicleTripMax || metric == .vehicleTripAvg) { continue }
                            let value: Double
                            switch metric.label.unit {
                            case "V": value = RideMetric.cellMetric(metric) ? 3.67 + 0.04 * wave : 77 - 0.7 * wave
                            case "mV": value = 20 + 45 * abs(wave)
                            case "°C": value = 25 + Double(second) / 40 + wave
                            case "A": value = -30 * abs(wave)
                            case "W": value = 1800 * abs(wave)
                            case "km/h": value = 30 + 18 * wave
                            case "km": value = Double(second) / 60
                            case "%": value = 90 - Double(second) / 100
                            default: value = 1 + abs(wave)
                            }
                            _ = fixture.record(metric, value: value, stamp: stamp, now: stamp, breakBefore: second == 267)
                        }
                    }
                    for second in stride(from: 30, through: 600, by: 30) {
                        fixture.recordEvent("QA 示例告警 \(second)", at: start.addingTimeInterval(Double(second)))
                    }
                    fixture.endedAt = start.addingTimeInterval(600)
                    try? disk.save(fixture)
                }
            }
            if ProcessInfo.processInfo.arguments.contains("-openThemesTab")'''
assert needle in s
content.write_text(s.replace(needle, fixture, 1))
# Testing only: persist the same synthetic profile, then feed connected RSSI
# observations through the production gate after relaunch. No real device is used.
dashboard = qa / "iOSApp/DashboardController.swift"
d = dashboard.read_text()
marker = d.rfind("#endif")
assert marker >= 0
qa_extension = r'''@MainActor
extension DashboardController {
    func installProximityColdLaunchQA() {
        let id = "942188B5-13A7-4C35-8BD0-BA3C56EB75D2"
        let sn = "N5DAA000000000"
        let credentials = NinebotBLECredentials(sn: sn, bleKeyHex: String(repeating: "11", count: 16), preferredPeripheralID: id)
        bleCredentials = credentials
        if matchingProximityProfile == nil && !ProcessInfo.processInfo.arguments.contains("-qaFeedProbe") {
            guard let p = VehicleProximityProfile.calibrate(sn: sn, id: id, samples: [-61,-60,-62,-59,-60,-61,-58]) else { return }
            proximityProfile = p
            UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: "ride.vehicleProximity")
        }
        autoConnectSavedDevices = true
        updateProximityScan()
        if ProcessInfo.processInfo.arguments.contains("-qaFeedProbe") {
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                for rssi in [-88,-86,-61,-60,-59] {
                    self?.receiveVehicleRSSI(id: id, rssi: rssi, source: .probe)
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                }
            }
        }
    }
}
'''
dashboard.write_text(d[:marker] + qa_extension + d[marker:])

project_path = qa / "NinebotDash.xcodeproj/project.pbxproj"
data = plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(project_path)]))
objs = data["objects"]
proj_id = data["rootObject"]
proj = objs[proj_id]
app_id = next(t for t in proj["targets"] if objs[t]["productType"] == "com.apple.product-type.application")
app = objs[app_id]
bundle = "com.gushi.ridemonitor.reportqa44"
for config in objs[app["buildConfigurationList"]]["buildConfigurations"]:
    b = objs[config]["buildSettings"]
    b.update({"PRODUCT_BUNDLE_IDENTIFIER": bundle, "CODE_SIGN_IDENTITY": "-", "CODE_SIGN_STYLE": "Manual",
              "DEVELOPMENT_TEAM": "", "PROVISIONING_PROFILE_SPECIFIER": ""})
def uid(name): return hashlib.sha1(("rideqa44:"+name).encode()).hexdigest()[:24].upper()
target, product, source, buildfile = map(uid, ("target", "product", "source", "buildfile"))
phase, fwphase, cfglist, debug, release, proxy, dep = map(uid, ("phase", "fwphase", "cfglist", "debug", "release", "proxy", "dep"))
objs[product] = dict(isa="PBXFileReference", explicitFileType="wrapper.cfbundle", path="RideReportUITests.xctest", sourceTree="BUILT_PRODUCTS_DIR", includeInIndex="0")
objs[source] = dict(isa="PBXFileReference", lastKnownFileType="sourcecode.swift", path="RideReportUITests.swift", sourceTree="<group>")
objs[buildfile] = dict(isa="PBXBuildFile", fileRef=source)
objs[phase] = dict(isa="PBXSourcesBuildPhase", buildActionMask="2147483647", files=[buildfile], runOnlyForDeploymentPostprocessing="0")
objs[fwphase] = dict(isa="PBXFrameworksBuildPhase", buildActionMask="2147483647", files=[], runOnlyForDeploymentPostprocessing="0")
objs[proxy] = dict(isa="PBXContainerItemProxy", containerPortal=proj_id, proxyType="1", remoteGlobalIDString=app_id, remoteInfo="NinebotDash")
objs[dep] = dict(isa="PBXTargetDependency", target=app_id, targetProxy=proxy)
settings = dict(PRODUCT_BUNDLE_IDENTIFIER=bundle+".UITests", PRODUCT_NAME="RideReportUITests",
                GENERATE_INFOPLIST_FILE="YES", SWIFT_VERSION="5.0", SDKROOT="iphoneos",
                IPHONEOS_DEPLOYMENT_TARGET="16.0", TARGETED_DEVICE_FAMILY="1",
                TEST_TARGET_NAME="NinebotDash", CODE_SIGN_IDENTITY="-", CODE_SIGN_STYLE="Manual",
                DEVELOPMENT_TEAM="", PROVISIONING_PROFILE_SPECIFIER="")
objs[debug] = dict(isa="XCBuildConfiguration", buildSettings=settings, name="Debug")
objs[release] = dict(isa="XCBuildConfiguration", buildSettings=settings, name="Release")
objs[cfglist] = dict(isa="XCConfigurationList", buildConfigurations=[debug, release], defaultConfigurationIsVisible="0", defaultConfigurationName="Debug")
objs[target] = dict(isa="PBXNativeTarget", name="RideReportUITests", productName="RideReportUITests", productType="com.apple.product-type.bundle.ui-testing",
                    productReference=product, buildConfigurationList=cfglist, buildPhases=[phase, fwphase], buildRules=[], dependencies=[dep])
proj["targets"].append(target)
proj["attributes"]["TargetAttributes"][target] = dict(CreatedOnToolsVersion="26.4", TestTargetID=app_id)
objs[proj["mainGroup"]]["children"].append(source)
objs[proj["productRefGroup"]]["children"].append(product)
def serialize(obj, level=0):
    prefix="\t"*level
    if isinstance(obj, dict):
        return "{\n"+"".join(prefix+"\t"+json.dumps(str(k),ensure_ascii=False)+" = "+serialize(v,level+1)+";\n" for k,v in obj.items())+prefix+"}"
    if isinstance(obj,list):
        return "(\n"+"".join(prefix+"\t"+serialize(v,level+1)+",\n" for v in obj)+prefix+")"
    return json.dumps(str(obj),ensure_ascii=False)
project_path.write_text("// !$*UTF8*$!\n"+serialize(data)+"\n")
scheme = ET.parse(qa / "NinebotDash.xcodeproj/xcshareddata/xcschemes/NinebotDash.xcscheme").getroot()
build_entries = scheme.find("./BuildAction/BuildActionEntries")
testentry = ET.SubElement(build_entries,"BuildActionEntry",{k: ("YES" if k=="buildForTesting" else "NO") for k in ("buildForTesting","buildForRunning","buildForProfiling","buildForArchiving","buildForAnalyzing")})
attrs={"BuildableIdentifier":"primary","BlueprintIdentifier":target,"BuildableName":"RideReportUITests.xctest","BlueprintName":"RideReportUITests","ReferencedContainer":"container:NinebotDash.xcodeproj"}
ET.SubElement(testentry,"BuildableReference",attrs)
action=ET.Element("TestAction",{"buildConfiguration":"Debug","selectedDebuggerIdentifier":"Xcode.DebuggerFoundation.Debugger.LLDB","selectedLauncherIdentifier":"Xcode.DebuggerFoundation.Launcher.LLDB","shouldUseLaunchSchemeArgsEnv":"YES"})
testables=ET.SubElement(action,"Testables")
testable=ET.SubElement(testables,"TestableReference",{"skipped":"NO","parallelizable":"NO"})
ET.SubElement(testable,"BuildableReference",attrs)
scheme.insert(1,action)
ET.ElementTree(scheme).write(qa / "NinebotDash.xcodeproj/xcshareddata/xcschemes/RideReportQA.xcscheme",encoding="utf-8",xml_declaration=True)
print(qa)
