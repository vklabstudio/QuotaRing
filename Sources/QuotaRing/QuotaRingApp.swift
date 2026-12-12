import SwiftUI
import AppKit

@MainActor
final class UsageStore: ObservableObject {
    @Published var providers: [ProviderUsage] = []
    @Published var updated: Date?
    @Published var caps = Config.load()
    private var timer: Timer?
    private let firedKey = "firedAlerts"

    init() {
        Notifier.requestPermission()
        refresh()
        // Reads small local files only, so a minute is plenty and keeps the app idle-cheap.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    var topPercent: Int {
        Int((providers.flatMap { $0.windows }.map { $0.percent }.max() ?? 0).rounded())
    }

    func refresh() {
        Task.detached(priority: .utility) {
            let caps = Config.load()
            let result = [ClaudeProvider.read(caps: caps), CodexProvider.read(), AntigravityProvider.read()]
            await MainActor.run { [weak self] in
                self?.caps = caps
                self?.providers = result
                self?.updated = Date()
                self?.checkAlerts(result, caps: caps)
            }
        }
    }

    /// Saves a settings change to config.json and refreshes.
    func update(_ change: (inout Caps) -> Void) {
        var c = caps
        change(&c)
        Config.save(c)
        refresh()
    }

    func sendTestAlert() {
        Notifier.send(title: "QuotaRing test", body: "Alerts are working.")
    }

    private func checkAlerts(_ result: [ProviderUsage], caps: Caps) {
        var fired = Set(UserDefaults.standard.stringArray(forKey: firedKey) ?? [])
        for p in result {
            for w in p.windows {
                let hits = AlertRules.update(key: "\(p.id)|\(w.label)", percent: w.percent,
                                             thresholds: caps.thresholds, fired: &fired)
                if caps.alertsEnabled, let top = hits.max() {
                    Notifier.send(title: "\(p.name) \(w.label) at \(Int(w.percent.rounded()))%",
                                  body: "Passed your \(top)% alert. \(w.detail)")
                }
            }
        }
        UserDefaults.standard.set(Array(fired), forKey: firedKey)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Closing the main window keeps QuotaRing running in the menu bar. Quit is in the panel.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct QuotaRingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store = UsageStore()

    init() {
        if CommandLine.arguments.contains("--selftest") { SelfTest.run() }
    }

    var body: some Scene {
        WindowGroup("QuotaRing", id: "main") {
            MainView(store: store)
        }
        .defaultSize(width: 620, height: 600)

        MenuBarExtra {
            PanelView(store: store)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "gauge.medium")
                Text("\(store.topPercent)%").monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
