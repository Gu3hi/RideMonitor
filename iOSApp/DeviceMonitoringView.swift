// Modified 2026-12-22 for RideMonitor, an unofficial derivative of NinebotDash.
// Added 2026-12-22 for Ride Monitor, an unofficial NinebotDash derivative.
import SwiftUI
import UserNotifications
import BackgroundTasks
#if canImport(NinebotDashCore)
import NinebotDashCore
#endif

@MainActor
final class DeviceMonitoring: ObservableObject {
    enum Channel: String, CaseIterable {
        case battery = "电池 / 计量模块", controller = "外接控制器"
    }
    @Published var policy: DeviceMonitorPolicy {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(policy), forKey: "rm.monitor.limits")
            gates = [:]
        }
    }
    @Published var backgroundEnabled = UserDefaults.standard.bool(forKey: "rm.monitor.background") {
        didSet {
            UserDefaults.standard.set(backgroundEnabled, forKey: "rm.monitor.background")
            if !backgroundEnabled { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: MonitorBackgroundRefresh.identifier) }
        }
    }
    @Published private(set) var notificationsEnabled = false
    @Published private(set) var notificationStatus = ""
    @Published private(set) var events: [Event] = []
    private var gates: [Channel: DeviceMonitorGate] = [:]
    struct Event: Identifiable {
        let id = UUID()
        let date: Date
        let text: String
    }

    init() {
        policy = UserDefaults.standard.data(forKey: "rm.monitor.limits").flatMap {
            try? JSONDecoder().decode(DeviceMonitorPolicy.self, from: $0)
        } ?? DeviceMonitorPolicy()
        notificationsEnabled = UserDefaults.standard.bool(forKey: "rm.monitor.notifications")
    }

    func setNotifications(_ enabled: Bool) async {
        guard enabled else {
            notificationsEnabled = false
            notificationStatus = ""
            UserDefaults.standard.set(false, forKey: "rm.monitor.notifications")
            return
        }
        do {
            let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            notificationsEnabled = allowed
            notificationStatus = allowed ? "" : "通知未授权，可在系统设置中开启。"
            UserDefaults.standard.set(allowed, forKey: "rm.monitor.notifications")
            if allowed { gates = [:] }
        } catch { notificationStatus = error.localizedDescription }
    }

    typealias Evaluation = (issues: [String: String], comparable: Set<String>)

    func battery(_ b: BMSTelemetry) -> Evaluation {
        var v: [DeviceMonitorMetric: Double] = [:]
        v[.spread] = b.deltaCellMillivolts.map(Double.init)
        v[.packHigh] = b.packVoltageVolts; v[.packLow] = b.packVoltageVolts
        v[.cellHigh] = b.maxCellVolts; v[.cellLow] = b.minCellVolts
        let temps = b.temperaturesC.filter { $0.isFinite && $0 != -40 }
        v[.cellHot] = temps.max(); v[.cellCold] = temps.min()
        v[.mosHot] = b.mosfetTempC.flatMap { $0 == -40 ? nil : $0 }
        var flags: [String: String] = [:]
        var available = Set(v.keys.map(\.rawValue))
        if let p = b.antProtectionBits {
            flags.merge(ANTMonitorFlags.decode(p, table: ANTMonitorFlags.protect, prefix: "p"), uniquingKeysWith: { a,_ in a })
            available.formUnion(ANTMonitorFlags.protect.keys.map { "p\($0)" })
        }
        if let w = b.antWarningBits {
            flags.merge(ANTMonitorFlags.decode(w, table: ANTMonitorFlags.warning, prefix: "w"), uniquingKeysWith: { a,_ in a })
            available.formUnion(ANTMonitorFlags.warning.keys.map { "w\($0)" })
        }
        if b.antProtectionBits == nil, b.antWarningBits == nil, b.faultCode != 0 {
            flags["bmsFault"] = b.faultSummary ?? "保护板故障 0x" + String(b.faultCode, radix: 16)
        }
        if b.antProtectionBits == nil && b.antWarningBits == nil { available.insert("bmsFault") }
        return (policy.evaluate(v, flags: flags), available)
    }

    func controller(_ c: ExternalControllerTelemetry, ambient: Double? = nil) -> Evaluation {
        var v: [DeviceMonitorMetric: Double] = [:]
        v[.busHigh] = c.packVoltageVolts; v[.busLow] = c.packVoltageVolts
        v[.controllerHot] = c.controllerTempC.map(Double.init)
        v[.motorHot] = c.motorTempC.map(Double.init)
        if let t = c.controllerTempC, let ambient { v[.outdoorRise] = Double(t) - ambient }
        var flags: [String: String] = [:]
        var available = Set(v.keys.map(\.rawValue))
        if let fault = c.faultFlags {
            available.insert("controllerFault")
            if fault != 0 { flags["controllerFault"] = "控制器故障 0x" + String(fault, radix: 16, uppercase: true) }
        }
        return (policy.evaluate(v, flags: flags), available)
    }

    func receive(_ channel: Channel, source: String, stamp: Date?, evaluation: Evaluation) -> Event? {
        guard let stamp else { return nil }
        let now = Date()
        let new = gates[channel, default: DeviceMonitorGate()].observe(
            source: source, timestamp: stamp, now: now, issues: evaluation.issues, comparable: evaluation.comparable
        )
        guard !new.isEmpty else { return nil }
        let event = Event(date: now, text: channel.rawValue + "：" + new.joined(separator: "、"))
        events.insert(event, at: 0)
        if events.count > 50 { events.removeLast(events.count - 50) }
        if notificationsEnabled { notify(title: channel.rawValue + "告警", body: new.joined(separator: "、")) }
        return event
    }

    func testNotification() { notify(title: "设备监测", body: "这是一条测试通知，不代表设备故障。") }

    private func notify(title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        Task {
            do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)) }
            catch { notificationStatus = error.localizedDescription }
        }
    }
}

// Modified 2026-12-22: use the dashboard's native groups, status rows and typography.
struct DeviceMonitoringView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject var dashboard: DashboardController
    @ObservedObject var monitor: DeviceMonitoring
    @ObservedObject var weather: MonitorCityWeather
    @State private var showCity = false
    @State private var showThresholds = false
    @State private var batteryDetails = false
    @State private var showCells = false
    @State private var controllerDetails = false
    @State private var showHistory = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { time in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        RideRecordingEntry(recorder: dashboard.rideRecorder, dashboard: dashboard)
                        let useMeter = !dashboard.bmsConfig.enabled && dashboard.meterConfig.enabled
                        let b = useMeter ? dashboard.meterTelemetry : dashboard.bmsTelemetry
                        let bState = useMeter ? dashboard.meterState : dashboard.bmsState
                        let c = dashboard.controllerTelemetry
                        let hasBattery = fresh(b.lastUpdatedAt, at: time.date) && bState.isConnected
                        let hasController = fresh(c.lastUpdatedAt, at: time.date) && dashboard.controllerState.isConnected
                        let outdoor = dashboard.monitorAmbient(at: time.date)
                        let batteryIssues = hasBattery ? monitor.battery(b).issues.values.sorted() : []
                        let controllerIssues = hasController ? monitor.controller(c, ambient: outdoor).issues.values.sorted() : []
                        statusPanel(batteryIssues: batteryIssues, controllerIssues: controllerIssues,
                                    hasReadings: hasBattery || hasController)
                        monitorSection("实时读数") {
                            VStack(spacing: 10) {
                                batteryPanel(b, state: bState, online: hasBattery, meterOnly: useMeter)
                                controllerPanel(c, online: hasController)
                            }
                        }
                        settingsPanel
                        if !monitor.events.isEmpty { historyPanel }
                    }
                    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                }
            }
            .background(DS.bg.ignoresSafeArea())
            .navigationTitle("设备监测")
            .navigationBarTitleDisplayMode(.inline)
            .tint(DS.accentText)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
            .sheet(isPresented: $showThresholds) { DeviceThresholdsView(monitor: monitor) }
            .sheet(isPresented: $showCity) { MonitorCityPicker(weather: weather) }
            .onAppear { weather.refresh() }
        }
    }

    private func monitorSection<Content: View>(_ title: String,
                                                @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionHeader(title: title)
            content()
        }
    }

    private func statusPanel(batteryIssues: [String], controllerIssues: [String], hasReadings: Bool) -> some View {
        let count = batteryIssues.count + controllerIssues.count
        let listening = dashboard.bmsState.isActive || dashboard.meterState.isActive || dashboard.controllerState.isActive
        let title = dashboard.isDemoMode ? "模拟骑行中" : count > 0 ? "\(count) 项当前告警" : hasReadings ? "当前无告警" : "尚无实时读数"
        let note = dashboard.isDemoMode ? "模拟数据不参与设备告警。" :
            count > 0 ? "仅显示设备当前上报的异常。" :
            hasReadings ? "基于已收到的读数，不替代设备保护。" :
            listening ? "等待电池或控制器返回有效数据。" : "到仪表页连接电池或外接控制器。"
        let color = count > 0 ? DS.amber : hasReadings ? DS.green : DS.textSecondary
        return GroupCard {
            ListRow(title: title, subtitle: note, icon: count > 0 ? "exclamationmark.triangle.fill" : "waveform.path.ecg",
                    tint: color, showChevron: false)
            if count > 0 {
                alertRows(batteryIssues, source: "电池")
                alertRows(controllerIssues, source: "控制器")
            }
        }
        .accessibilityIdentifier("monitor-status-panel")
    }

    @ViewBuilder private func alertRows(_ issues: [String], source: String) -> some View {
        ForEach(Array(issues.enumerated()), id: \.offset) { _, message in
            RowDivider()
            VStack(alignment: .leading, spacing: 3) {
                Text(source).font(.caption2.weight(.semibold)).foregroundStyle(DS.textSecondary)
                Text(message).font(.subheadline).foregroundStyle(DS.amber)
            }
            .padding(.leading, 64).padding(.trailing, 16).padding(.vertical, 9)
        }
    }

    private func batteryPanel(_ b: BMSTelemetry, state: BMSConnectionState, online: Bool, meterOnly: Bool) -> some View {
        GroupCard {
            ListRow(title: meterOnly ? "计量模块" : "电池保护板",
                    subtitle: online ? (b.detectedProtocolLabel ?? "实时读数") : state.statusText,
                    icon: "battery.75percent", tint: online ? DS.green : DS.textSecondary,
                    badge: online ? "实时" : nil, badgeColor: DS.green, showChevron: false)
            if online {
                RowDivider(inset: 16)
                metricGrid([
                    .init("电量", b.socPercent.map(Double.init), "%", tint: DS.green),
                    .init("总压", b.packVoltageVolts, "V"),
                    .init("电流", b.currentAmps, "A"),
                    .init("单体压差", b.deltaCellMillivolts.map { Double($0) / 1000 }, "V", digits: 3)
                ])
                RowDivider(inset: 16)
                expandButton("电池明细", icon: "list.bullet.rectangle", expanded: $batteryDetails)
                if batteryDetails {
                    plainValue("剩余容量", b.remainingCapacityAh, "Ah")
                    plainValue("设计容量", b.designCapacityAh, "Ah")
                    plainValue("循环次数", b.cycleCount.map(Double.init), "次")
                    plainValue("MOS 温度", b.mosfetTempC, "℃")
                    ForEach(Array(b.temperaturesC.enumerated()), id: \.offset) { index, temp in
                        plainValue("温度读数 \(index + 1)", temp == -40 ? nil : temp, "℃")
                    }
                    if !b.cellVoltagesVolts.isEmpty {
                        RowDivider(inset: 16)
                        expandButton("单体电压 · \(b.cellVoltagesVolts.count) 项", icon: "rectangle.split.3x1", expanded: $showCells)
                        if showCells {
                            if b.cellCount != b.cellVoltagesVolts.count { footnote("有读数缺失，不显示电芯位置。") }
                            ForEach(Array(b.cellVoltagesVolts.enumerated()), id: \.offset) { index, value in
                                plainValue(b.cellCount == b.cellVoltagesVolts.count ? "第 \(index + 1) 串" : "有效读数 \(index + 1)",
                                           value, "V", digits: 3)
                            }
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("monitor-battery-panel")
    }

    private func controllerPanel(_ c: ExternalControllerTelemetry, online: Bool) -> some View {
        let waiting = dashboard.controllerState.isActive
        return GroupCard {
            ListRow(title: "外接控制器",
                    subtitle: online ? (c.detectedProtocolLabel ?? "实时读数") : waiting ? "等待读数…" : "未连接",
                    icon: "bolt.horizontal.circle", tint: online ? DS.blue : DS.textSecondary,
                    badge: online ? "实时" : nil, badgeColor: DS.blue, showChevron: false)
            if online {
                RowDivider(inset: 16)
                metricGrid([
                    .init("控制器温度", c.controllerTempC.map(Double.init), "℃", tint: DS.blue),
                    .init("电机温度", c.motorTempC.map(Double.init), "℃"),
                    .init("母线电压", c.packVoltageVolts, "V"),
                    .init("母线电流", c.lineCurrentAmps, "A")
                ])
                RowDivider(inset: 16)
                expandButton("控制器明细", icon: "list.bullet.rectangle", expanded: $controllerDetails)
                if controllerDetails { plainValue("电机转速", c.motorRpm, "RPM") }
            }
        }
        .accessibilityIdentifier("monitor-controller-panel")
    }

    private var settingsPanel: some View {
        monitorSection("监测设置") {
            VStack(alignment: .leading, spacing: 8) {
                GroupCard {
                    SwitchRow(title: "本机告警通知", subtitle: "有新异常时提醒", icon: "bell", tint: DS.blue,
                              isOn: Binding(get: { monitor.notificationsEnabled },
                                            set: { enabled in Task { await monitor.setNotifications(enabled) } }))
                    if monitor.notificationsEnabled {
                        RowDivider()
                        accessibleRow("发送测试通知", subtitle: "不代表设备故障", icon: "bell.badge", tint: DS.blue) {
                            monitor.testNotification()
                        }
                    }
                    RowDivider()
                    SwitchRow(title: "后台低频采样", subtitle: "仅采样已连接设备", icon: "clock", tint: DS.purple,
                              isOn: $monitor.backgroundEnabled)
                    RowDivider()
                    accessibleRow("自定义阈值",
                                  subtitle: monitor.policy.limits.isEmpty ? "未设置额外阈值" : "已设置 \(monitor.policy.limits.count) 项",
                                  icon: "slider.horizontal.3", tint: DS.accentText) { showThresholds = true }
                    if !monitor.notificationStatus.isEmpty { footnote(monitor.notificationStatus) }
                }
                GroupCard {
                    SwitchRow(title: "城市气温参照", subtitle: "用于判断控制器与室外的温差", icon: "thermometer.sun", tint: DS.amber,
                              isOn: $weather.enabled)
                    if weather.enabled {
                        RowDivider()
                        let value = dashboard.monitorAmbient(at: Date())
                        accessibleRow("室外气温 · \(weather.city.name)",
                                      subtitle: value.map { "\($0.formatted()) ℃ · 城市估计" } ?? (weather.failed ? "气温暂不可用" : "等待城市气温…"),
                                      icon: "location", tint: DS.blue) { showCity = true }
                    }
                }
                footnote("后台采样目标约每 5 分钟，iOS 可能延迟或跳过。室外温差仅使用一小时内的 Open-Meteo 城市气温，不新增定位权限。")
            }
        }
    }

    private var historyPanel: some View {
        monitorSection("本次告警记录") {
            GroupCard {
                expandButton("\(monitor.events.count) 条记录", icon: "clock.arrow.circlepath", expanded: $showHistory)
                if showHistory {
                    ForEach(monitor.events) { e in
                        RowDivider()
                        VStack(alignment: .leading, spacing: 4) {
                            Text(e.text).font(.subheadline).foregroundStyle(DS.textPrimary)
                            Text(e.date, style: .time).font(.caption.monospacedDigit()).foregroundStyle(DS.textSecondary)
                        }
                        .padding(.leading, 64).padding(.trailing, 16).padding(.vertical, 10)
                    }
                }
            }
        }
    }

    private func expandButton(_ title: String, icon: String, expanded: Binding<Bool>) -> some View {
        let toggle = { expanded.wrappedValue.toggle() }
        return ListRow(title: title, icon: icon, tint: DS.textSecondary, showChevron: false, action: toggle) {
            Image(systemName: expanded.wrappedValue ? "chevron.up" : "chevron.down")
                .font(.footnote.weight(.semibold)).foregroundStyle(DS.textTertiary)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(expanded.wrappedValue ? "已展开" : "已收起")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { toggle() }
    }

    private func accessibleRow(_ title: String, subtitle: String, icon: String, tint: Color,
                               action: @escaping () -> Void) -> some View {
        ListRow(title: title, subtitle: subtitle, icon: icon, tint: tint, action: action)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(subtitle)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private struct Reading {
        let label: String
        let value: Double?
        let unit: String
        let tint: Color
        let digits: Int
        init(_ label: String, _ value: Double?, _ unit: String, tint: Color = DS.textPrimary, digits: Int = 2) {
            self.label = label; self.value = value; self.unit = unit; self.tint = tint; self.digits = digits
        }
    }

    private func metricGrid(_ readings: [Reading]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: typeSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 13) {
            ForEach(readings, id: \.label) { r in
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.label).font(.footnote).foregroundStyle(DS.textSecondary)
                    Text(format(r.value, r.unit, digits: r.digits))
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(r.value == nil ? DS.textTertiary : r.tint)
                        .lineLimit(1).minimumScaleFactor(0.72)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func plainValue(_ name: String, _ value: Double?, _ unit: String, digits: Int = 2) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(name).foregroundStyle(DS.textSecondary)
            Spacer(minLength: 8)
            Text(format(value, unit, digits: digits)).monospacedDigit().foregroundStyle(DS.textPrimary)
        }
        .font(.subheadline)
        .padding(.horizontal, 16).padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }

    private func footnote(_ note: String) -> some View {
        Text(note).font(.footnote).foregroundStyle(DS.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 6)
    }

    private func format(_ value: Double?, _ unit: String, digits: Int = 2) -> String {
        guard let value, value.isFinite else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0...digits))) + " " + unit
    }

    private func fresh(_ stamp: Date?, at now: Date) -> Bool {
        guard !dashboard.isDemoMode, let stamp else { return false }
        let age = now.timeIntervalSince(stamp)
        return age >= -1 && age < 8
    }
}

private struct DeviceThresholdsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var monitor: DeviceMonitoring
    @State private var fields: [DeviceMonitorMetric: String] = [:]
    @State private var error = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("电池与保护板") {
                    thresholdRows([.spread, .packHigh, .packLow, .cellHigh, .cellLow, .cellHot, .cellCold, .mosHot])
                }
                Section {
                    thresholdRows([.busHigh, .busLow, .controllerHot, .motorHot, .outdoorRise])
                } header: {
                    Text("外接控制器")
                } footer: {
                    Text("留空不启用该阈值。基于设备上报值判断，不替代硬件保护。")
                        .foregroundStyle(DS.textSecondary)
                }
                if !error.isEmpty { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(DS.red) }
            }
            .scrollContentBackground(.hidden)
            .background(DS.bg.ignoresSafeArea())
            .tint(DS.accentText)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("自定义阈值")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { save() } }
            }
            .onAppear {
                fields = Dictionary(uniqueKeysWithValues: monitor.policy.limits.map { key, value in
                    (key, key.displayValue(value).formatted(.number.grouping(.never)))
                })
            }
        }
    }

    private func thresholdRows(_ metrics: [DeviceMonitorMetric]) -> some View {
        ForEach(metrics) { metric in
            HStack {
                Text(metric.title).foregroundStyle(DS.textPrimary)
                TextField("不启用", text: Binding(get: { fields[metric, default: ""] },
                                                 set: { fields[metric] = $0 }))
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel(metric.title + "（" + metric.unit + "）")
                Text(metric.unit).foregroundStyle(DS.textSecondary).accessibilityHidden(true)
            }
            .listRowBackground(DS.surface)
        }
    }

    private func save() {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.isLenient = false
        var next = DeviceMonitorPolicy()
        for metric in DeviceMonitorMetric.allCases {
            let value = fields[metric, default: ""].trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { continue }
            guard let n = (Double(value) ?? formatter.number(from: value)?.doubleValue), n.isFinite,
                  abs(metric.storedValue(n)) <= 100_000, metric.unit == "℃" || n >= 0 else {
                error = "请检查" + metric.title
                return
            }
            next.limits[metric] = metric.storedValue(n)
        }
        let ordered: [(DeviceMonitorMetric, DeviceMonitorMetric)] = [
            (.packLow, .packHigh), (.cellLow, .cellHigh), (.cellCold, .cellHot), (.busLow, .busHigh)
        ]
        for (lower, upper) in ordered {
            if let lo = next.limits[lower], let hi = next.limits[upper], lo >= hi {
                error = lower.title + "必须低于" + upper.title
                return
            }
        }
        monitor.policy = next
        dismiss()
    }
}


private struct MonitorCityPicker: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var weather: MonitorCityWeather
    @State private var query = ""
    @State private var results: [MonitorCity] = []
    @State private var failure = false

    var body: some View {
        NavigationStack {
            List {
                if failure { Text("暂时无法搜索城市").foregroundStyle(.secondary) }
                ForEach(results) { city in
                    Button {
                        weather.select(city)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading) {
                            Text(city.name)
                            Text([city.admin1, city.admin2].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.disabled(weather.loading)
                    .listRowBackground(DS.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.bg.ignoresSafeArea())
            .tint(DS.accentText)
            .navigationTitle("搜索城市")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "城市名称")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .task(id: query) {
                let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                results = []; failure = false
                guard q.count >= 2 && weather.enabled else { return }
                do {
                    try await Task.sleep(nanoseconds: 300_000_000)
                    let matches = try await MonitorCityWeather.search(q)
                    if !Task.isCancelled { results = matches }
                } catch {
                    if !Task.isCancelled { failure = true }
                }
            }
        }
    }
}


@MainActor
enum MonitorBackgroundRefresh {
    static let identifier = "com.gushi.ridemonitor.accessories.refresh"
    static weak var owner: DashboardController?

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            MainActor.assumeIsolated {
                guard let refresh = task as? BGAppRefreshTask, let owner else {
                    task.setTaskCompleted(success: false)
                    return
                }
                owner.performMonitorRefresh(refresh)
            }
        }
    }
}
