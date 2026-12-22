import Foundation
import Testing
@testable import HagimiMonitorDirect

@MainActor
struct MonitorSamplingPlanTests {
    private func plan(_ metrics: Set<MenuBarMetricKind> = [.cpuUsage, .systemPower],
                      panel: Bool = false, statistics: Bool = false, report: Bool = false,
                      gameHUD: Bool = false, interval: MenuBarRefreshInterval = .three) -> MonitorSamplingPlan {
        MonitorSamplingPlan(interval: interval, metrics: metrics, panel: panel,
                            statistics: statistics, report: report, gameHUD: gameHUD)
    }

    @Test func menuBarOnlySkipsUnusedProbes() {
        let idle = plan()
        #expect(idle.kinds == [.cpu, .gpu, .memory, .battery])
        #expect(idle.tickInterval == 3)
        #expect(!idle.needsComponentPower)
        #expect(!idle.needsFan)
        #expect(plan([]).kinds == [.cpu, .gpu, .memory])
        #expect(plan([.gpuPower]).needsComponentPower)
        #expect(plan([.displayPower]).kinds.contains(.battery))
        #expect(plan([.memoryBandwidth]).needsComponentPower)
        #expect(plan([.networkUpload]).kinds.contains(.network))
        #expect(plan([.networkDownload]).kinds.contains(.network))
        #expect(plan([.storageFree]).kinds.contains(.storage))
        #expect(plan([.fanSpeed]).needsFan)
    }

    @Test func liveConsumersKeepSamplingWhileMenuBarSlowsDown() {
        for live in [plan(panel: true), plan(statistics: true), plan(report: true), plan(gameHUD: true)] {
            #expect(live.tickInterval == 1)
            #expect(live.kinds == Set(MonitorKind.samplerBackedCases))
            #expect(live.needsComponentPower && live.needsFan)
            var clock = MenuBarRefreshClock()
            let updates = (1...7).filter { _ in clock.tick(plan: live) }
            #expect(updates == [3, 6])
        }
    }

    @Test func intervalPersistsAndMigrates() throws {
        let domain = "menu-refresh-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(6, forKey: "settings.globalRefreshInterval")
        let settings = MonitorSettings(defaults: defaults)
        #expect(settings.menuBarRefreshInterval == .six)
        for interval in MenuBarRefreshInterval.allCases {
            settings.menuBarRefreshInterval = interval
            #expect(MonitorSettings(defaults: defaults).menuBarRefreshInterval == interval)
            #expect(plan(interval: interval).tickInterval == Double(interval.rawValue))
        }
        defaults.set(0, forKey: "settings.menuBar.refreshInterval")
        #expect(MonitorSettings(defaults: defaults).menuBarRefreshInterval == .three)
    }

    @Test func fullRateClockToleratesSmallTimerDrift() {
        let schedule = MonitorRefreshSchedule()
        let now = Date()
        schedule.markInitialSample(at: now)
        let kinds = schedule.dueKinds(at: now.addingTimeInterval(0.98), tolerance: 0.08)
        #expect(Set(kinds) == [.cpu, .network, .storage])
    }
}
