import SwiftUI
import AppKit

func brandColor(_ id: String) -> Color {
    switch id {
    case "claude": return Color(red: 0.85, green: 0.47, blue: 0.34)
    case "codex": return Color(red: 0.06, green: 0.70, blue: 0.56)
    default: return Color(red: 0.26, green: 0.52, blue: 0.96)
    }
}

struct RingView: View {
    let window: UsageWindow
    let color: Color
    @State private var shown: Double = 0

    private var tint: Color { window.percent >= 90 ? .red : color }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: shown / 100)
                    .stroke(
                        AngularGradient(colors: [tint.opacity(0.35), tint], center: .center),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(0.7), radius: 5)
                Text("\(Int(shown.rounded()))%")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .frame(width: 66, height: 66)
            Text(window.label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.85))
            Text(window.detail)
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 84)
        }
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { shown = window.percent }
        }
        .onChange(of: window.percent) { _, new in
            withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { shown = new }
        }
    }
}

struct ProviderCard: View {
    let provider: ProviderUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Circle().fill(brandColor(provider.id)).frame(width: 8, height: 8)
                    .shadow(color: brandColor(provider.id), radius: 4)
                Text(provider.name).font(.system(size: 12, weight: .semibold))
                Spacer()
                if let note = provider.note {
                    Text(note).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            if !provider.windows.isEmpty {
                HStack(spacing: 0) {
                    ForEach(provider.windows) { w in
                        RingView(window: w, color: brandColor(provider.id))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1)
                )
        )
    }
}

struct PanelView: View {
    @ObservedObject var store: UsageStore

    private var updatedText: String {
        guard let d = store.updated else { return "Loading…" }
        return "Updated " + d.formatted(date: .omitted, time: .shortened)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("QuotaRing")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Spacer()
                Button { store.refresh() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .help("Refresh now")
            }
            ForEach(store.providers) { p in
                ProviderCard(provider: p)
            }
            HStack {
                Text(updatedText).font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
            }
        }
        .padding(16)
        .frame(width: 340)
        .background(
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.11, blue: 0.18), Color(red: 0.03, green: 0.03, blue: 0.06)],
                startPoint: .top, endPoint: .bottom
            )
        )
        .preferredColorScheme(.dark)
    }
}
