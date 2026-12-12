import SwiftUI
import AppKit

@MainActor
final class UsageStore: ObservableObject {
    @Published var providers: [ProviderUsage] = []
    @Published var updated: Date?
    private var timer: Timer?

    init() {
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
                self?.providers = result
                self?.updated = Date()
            }
        }
    }
}

@main
struct QuotaRingApp: App {
    @StateObject private var store = UsageStore()

    init() {
        if CommandLine.arguments.contains("--selftest") { SelfTest.run() }
        NSApplication.shared.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
    }

    var body: some Scene {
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
