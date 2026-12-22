import Foundation

/// 只有菜单栏需要数据时，让一次唤醒同时完成采集和显示。
/// 其他消费者活跃时沿用各模块的原始周期，仅限制菜单栏的更新次数。
struct MonitorSamplingPlan: Equatable {
    let menuBarOnly: Bool
    let kinds: Set<MonitorKind>
    let needsFan: Bool
    let needsComponentPower: Bool
    let interval: Int

    var tickInterval: TimeInterval { menuBarOnly ? TimeInterval(interval) : 1 }

    init(interval: MenuBarRefreshInterval, metrics: Set<MenuBarMetricKind>,
         panel: Bool, statistics: Bool, report: Bool, gameHUD: Bool) {
        self.interval = interval.rawValue
        menuBarOnly = !(panel || statistics || report || gameHUD)
        needsFan = !menuBarOnly || metrics.contains(.fanSpeed)
        // 整机功耗来自 SMC / IORegistry，不依赖 IOReport 的分项功耗。
        needsComponentPower = !menuBarOnly || !metrics.isDisjoint(with: [.gpuPower, .displayPower, .memoryBandwidth])
        // 两种菜单栏模式的悬停提示和辅助功能摘要都需要这三项。
        var required: Set<MonitorKind> = [.cpu, .gpu, .memory]
        if !metrics.isDisjoint(with: [.batteryLevel, .systemPower, .displayPower, .gpuPower]) {
            required.insert(.battery)
        }
        if !metrics.isDisjoint(with: [.networkUpload, .networkDownload]) { required.insert(.network) }
        if metrics.contains(.storageFree) { required.insert(.storage) }
        kinds = menuBarOnly ? required : Set(MonitorKind.samplerBackedCases)
    }
}

/// 复用采样计时器，避免额外的 UI 计时器和按墙钟时间比较导致的抖动。
struct MenuBarRefreshClock {
    private var ticksRemaining = 0

    mutating func tick(plan: MonitorSamplingPlan) -> Bool {
        if plan.menuBarOnly { return true }
        ticksRemaining += 1
        guard ticksRemaining >= plan.interval else { return false }
        ticksRemaining = 0
        return true
    }
}
