<div align="center">
  <img src="assets/app-icon.png" alt="RideMonitor" width="112" />
  <h1>RideMonitor · 骑行监测</h1>
  <p>独立的 iOS 骑行仪表、设备监测与过程报告工具</p>
</div>

> **非官方衍生项目**。基于 [NinebotDash v1.7.2](https://github.com/zyfzsi/NinebotDash)（原作者 Fancy / zyfzsi，基线 `890416a`），2026-12-22、2026-12-24 修改。与原作者、车辆及硬件厂商没有隶属关系或背书。本仓库发布 RideMonitor 源码及独立的未签名 IPA，均非 NinebotDash 官方安装包。

## 功能

- 手机横屏仪表与原有主题，紧凑悬浮玻璃主页。
- 九号车辆、支持的外接控制器、电池保护板及计量器的独立遥测来源。
- 电池 76 V 平台、单体压差（V）、MOS 温度与保护状态监测。
- 车头一米蓝牙信号校准、近车连接、控制器上电后连接、真实车速触发骑行记录。
- 骑行开始与结束通知、过程采样、历史报告、时间窗口放大和原始 JSON 导出。
- 记录期间保留原车及外接设备各自的实际采样；缺失值与断流不填零、不插值。

## 安装与构建

- 当前开发目标为 iOS（Bundle ID `com.gushi.ridemonitor`）。使用 Xcode 打开 `NinebotDash.xcodeproj`，选择 `NinebotDash` scheme，配置自己的签名后构建。
- 当前公开源码对应 iOS 1.7.2 Build 55。未签名 IPA 在 [GitHub Releases](https://github.com/Gu3hi/RideMonitor/releases) 免费提供；需自行使用合法签名或兼容安装方式，未附带签名材料。
- Android 代码保留为上游参考（独立 applicationId），本项目新增功能未移植至 Android，也未验证 Android 构建。不发布 Android 安装包。
- 构建工作流保存在 `docs/upstream-workflows/` 供参考，本仓库不自动上传发布包。

## 数据与边界

- 遥测、设备凭据及骑行记录在本机管理；报告不包含 GPS 坐标或认证密钥，导出由用户主动触发。
- 配对可能需要车主确认并更新认证密钥；配对结束后车辆遥测采用原有只读查询，不修改车辆参数或电池保护设置。
- 后台蓝牙、定位、系统通知与自动连接依赖 iOS 调度和权限。强制退出 App 或系统挂起时不保证自动连接或持续采样。请停车后进行操作和校准，不要人为触发保护故障来测试。
- 此项目并非专业安全检测设备；显示及告警不能替代车厂仪表、保护板或专业检修。

## 验证与开发记录

- [改动与验收记录](docs/RIDE-MONITOR-HANDOFF.md)
- `swift test --jobs 1`
- `sh Tools/verify-device-monitor.sh`
- `sh Tools/verify-ride-report.sh`
- `python3 Tools/verify-ride-report-ui.py /tmp/ride-report-qa` 创建独立模拟器 QA 工程。
- Build 51：图表分组及局部时间窗、控制器接管后原车遥测保留。已通过 4 项定向蓝牙测试和 3 项模拟器界面测试。
- Build 55：3D 仪表与列表连续联动、边缘渲染稳定化，取消全屏按钮，直接点击完整或收起仪表进入全屏。深浅色模拟器两项完整回归通过；真机视觉、长时间锁屏及实际设备并行连接待复验。

## 许可与署名

项目原创程序源码按照 [GPL-3.0-only](LICENSE) 分发，保留上游 [NOTICE](NOTICE)、既有作者与社区主题署名。上游项目与作者：[NinebotDash / Fancy (zyfzsi)](https://github.com/zyfzsi/NinebotDash)。本项目的修改由 Gu3hi 维护。第三方同人主题及美术素材的许可边界单独见 NOTICE；GPL 不授予相关第三方版权或商标许可，仅作为上游非商业同人主题保留，不用于商业分发。
