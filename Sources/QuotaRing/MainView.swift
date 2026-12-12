import SwiftUI
import ServiceManagement

/// "Open at login" via SMAppService (macOS 13+). Only works from the bundled .app.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("QuotaRing login item failed: \(error.localizedDescription)")
        }
    }
}

/// The main window opened from the Dock icon or the panel. Shows the same providers in full,
/// with the alert settings always visible.
struct MainView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("QuotaRing")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                        Text(store.updated.map { "Updated " + $0.formatted(date: .omitted, time: .shortened) } ?? "Loading…")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { store.refresh() } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .keyboardShortcut("r")
                }
                ForEach(store.providers) { p in
                    ProviderCard(provider: p)
                }
                SettingsView(store: store)
            }
            .padding(22)
        }
        .frame(minWidth: 520, minHeight: 520)
        .background(
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.11, blue: 0.18), Color(red: 0.03, green: 0.03, blue: 0.06)],
                startPoint: .top, endPoint: .bottom
            )
        )
        .preferredColorScheme(.dark)
    }
}
