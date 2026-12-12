import Foundation

// MARK: - Shared models

struct UsageWindow: Identifiable {
    let id = UUID()
    let label: String      // "5h", "24h", "Weekly"
    let percent: Double    // 0...100
    let detail: String     // "1.2M of 5M" or "resets in 2h 10m"
}

struct ProviderUsage: Identifiable {
    let id: String         // "claude", "codex", "antigravity"
    let name: String
    let windows: [UsageWindow]
    let note: String?
}

/// Token budgets used to turn Claude's local token counts into a percentage.
/// Anthropic does not publish exact limits, so these are estimates you can edit in config.json.
struct Caps: Codable, Equatable {
    var claude5h = 5_000_000
    var claude24h = 20_000_000
    var claude7d = 50_000_000
    var alertsEnabled = true
    var thresholds = [70, 90]          // percent levels that trigger a notification

    init() {}

    // Missing keys fall back to defaults, so an older config.json keeps the user's values.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        claude5h = try c.decodeIfPresent(Int.self, forKey: .claude5h) ?? claude5h
        claude24h = try c.decodeIfPresent(Int.self, forKey: .claude24h) ?? claude24h
        claude7d = try c.decodeIfPresent(Int.self, forKey: .claude7d) ?? claude7d
        alertsEnabled = try c.decodeIfPresent(Bool.self, forKey: .alertsEnabled) ?? alertsEnabled
        thresholds = try c.decodeIfPresent([Int].self, forKey: .thresholds) ?? thresholds
    }

    enum Key: String, CodingKey { case claude5h, claude24h, claude7d, alertsEnabled, thresholds }
}

enum Config {
    static let dir = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("QuotaRing")
    static let file = dir.appendingPathComponent("config.json")

    static func load() -> Caps {
        if let data = try? Data(contentsOf: file),
           let caps = try? JSONDecoder().decode(Caps.self, from: data) {
            return caps
        }
        // First run (or unreadable file): write the defaults so they can be edited.
        let caps = Caps()
        save(caps)
        return caps
    }

    static func save(_ caps: Caps) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? enc.encode(caps).write(to: file)
    }
}

// MARK: - Helpers

let isoFrac: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()
let isoPlain = ISO8601DateFormatter()

func pct(_ used: Int, _ cap: Int) -> Double {
    cap > 0 ? min(100, Double(used) / Double(cap) * 100) : 0
}

func fmtTokens(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1e6) }
    if n >= 1_000 { return String(format: "%.0fK", Double(n) / 1e3) }
    return "\(n)"
}

func durText(_ seconds: TimeInterval) -> String {
    let m = Int(seconds / 60)
    if m >= 1440 { return "\(m / 1440)d \((m % 1440) / 60)h" }
    if m >= 60 { return "\(m / 60)h \(m % 60)m" }
    return "\(max(m, 0))m"
}

func listFiles(under root: URL, since cutoff: Date, ext: String = "jsonl") -> [URL] {
    guard let en = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]
    ) else { return [] }
    var out: [URL] = []
    for case let url as URL in en where url.pathExtension == ext {
        let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        if mod >= cutoff { out.append(url) }
    }
    return out
}

// MARK: - Claude Code (local logs in ~/.claude/projects)

enum ClaudeProvider {
    static let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/projects")

    struct Entry { let id: String; let date: Date; let tokens: Int }

    /// One assistant line -> token count. Input + output + cache writes (cache reads are not counted).
    static func parse(_ line: String) -> Entry? {
        guard line.contains("\"usage\""),
              let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let msg = obj["message"] as? [String: Any],
              let usage = msg["usage"] as? [String: Any],
              let id = msg["id"] as? String,
              let ts = obj["timestamp"] as? String,
              let date = isoFrac.date(from: ts) ?? isoPlain.date(from: ts)
        else { return nil }
        func n(_ k: String) -> Int { (usage[k] as? NSNumber)?.intValue ?? 0 }
        return Entry(id: id, date: date,
                     tokens: n("input_tokens") + n("output_tokens") + n("cache_creation_input_tokens"))
    }

    static func read(caps: Caps, now: Date = Date()) -> ProviderUsage {
        let weekAgo = now.addingTimeInterval(-7 * 86400)
        var seen = Set<String>()          // the same message is logged several times
        var t5 = 0, t24 = 0, t7 = 0
        for url in listFiles(under: root, since: weekAgo) {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for line in text.split(separator: "\n") {
                guard let e = parse(String(line)), e.date >= weekAgo, seen.insert(e.id).inserted else { continue }
                let age = now.timeIntervalSince(e.date)
                if age < 5 * 3600 { t5 += e.tokens }
                if age < 86400 { t24 += e.tokens }
                t7 += e.tokens
            }
        }
        let windows = [
            UsageWindow(label: "5h", percent: pct(t5, caps.claude5h),
                        detail: "\(fmtTokens(t5)) of \(fmtTokens(caps.claude5h)) est."),
            UsageWindow(label: "24h", percent: pct(t24, caps.claude24h),
                        detail: "\(fmtTokens(t24)) of \(fmtTokens(caps.claude24h)) est."),
            UsageWindow(label: "Weekly", percent: pct(t7, caps.claude7d),
                        detail: "\(fmtTokens(t7)) of \(fmtTokens(caps.claude7d)) est.")
        ]
        let note = seen.isEmpty ? "No Claude Code usage in the last 7 days" : nil
        return ProviderUsage(id: "claude", name: "Claude", windows: windows, note: note)
    }
}

// MARK: - Codex (rate limits written into ~/.codex/sessions rollout files)

enum CodexProvider {
    static let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".codex/sessions")

    /// Finds the last "rate_limits" object in a rollout file.
    static func lastRateLimits(_ text: String) -> [String: Any]? {
        for line in text.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data),
                  let rl = findRateLimits(obj) else { continue }
            return rl
        }
        return nil
    }

    static func findRateLimits(_ v: Any) -> [String: Any]? {
        if let d = v as? [String: Any] {
            if let rl = d["rate_limits"] as? [String: Any] { return rl }
            for x in d.values { if let r = findRateLimits(x) { return r } }
        } else if let a = v as? [Any] {
            for x in a { if let r = findRateLimits(x) { return r } }
        }
        return nil
    }

    static func windows(from rl: [String: Any], now: Date) -> [UsageWindow] {
        var out: [UsageWindow] = []
        for key in ["primary", "secondary"] {
            guard let w = rl[key] as? [String: Any],
                  let used = (w["used_percent"] as? NSNumber)?.doubleValue else { continue }
            let minutes = (w["window_minutes"] as? NSNumber)?.intValue ?? 0
            let label: String
            switch minutes {
            case 300: label = "5h"
            case 1440: label = "24h"
            case 10080: label = "Weekly"
            default: label = minutes >= 1440 ? "\(minutes / 1440)d" : "\(minutes / 60)h"
            }
            let resets = (w["resets_at"] as? NSNumber)?.doubleValue ?? 0
            let left = resets - now.timeIntervalSince1970
            if left <= 0 {
                // The window has already reset; the stored percent is from before that.
                out.append(UsageWindow(label: label, percent: 0, detail: "reset, waiting for Codex"))
            } else {
                out.append(UsageWindow(label: label, percent: min(100, used),
                                       detail: "resets in \(durText(left))"))
            }
        }
        return out
    }

    static func read(now: Date = Date()) -> ProviderUsage {
        let weekAgo = now.addingTimeInterval(-8 * 86400)
        let files = listFiles(under: root, since: weekAgo)
            .filter { $0.lastPathComponent.hasPrefix("rollout-") }
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
                return a > b
            }
        for url in files.prefix(5) {
            guard let text = try? String(contentsOf: url, encoding: .utf8),
                  let rl = lastRateLimits(text) else { continue }
            let plan = (rl["plan_type"] as? String).map { " · \($0) plan" } ?? ""
            return ProviderUsage(id: "codex", name: "Codex", windows: windows(from: rl, now: now),
                                 note: plan.isEmpty ? nil : String(plan.dropFirst(3)))
        }
        return ProviderUsage(id: "codex", name: "Codex", windows: [], note: "No recent Codex usage found")
    }
}

// MARK: - Antigravity (no public local usage file yet)

enum AntigravityProvider {
    // shortcut: no usage source is known yet, so this only shows a placeholder.
    // Upgrade: add a reader here once its local usage file or API is confirmed.
    static func read() -> ProviderUsage {
        ProviderUsage(id: "antigravity", name: "Antigravity", windows: [], note: "Usage source not connected yet")
    }
}

// MARK: - Self-check (run: QuotaRing --selftest)

enum SelfTest {
    static func run() {
        let now = Date()
        let line = #"{"timestamp":"2026-12-12T07:29:41.701Z","message":{"id":"msg_1","usage":{"input_tokens":2,"cache_creation_input_tokens":100,"cache_read_input_tokens":999,"output_tokens":50}}}"#
        check(ClaudeProvider.parse(line)?.tokens == 152, "claude token sum (cache reads excluded)")
        check(ClaudeProvider.parse(line)?.id == "msg_1", "claude message id")
        check(ClaudeProvider.parse(#"{"x":1}"#) == nil, "claude ignores unrelated lines")

        let reset = Int(now.timeIntervalSince1970) + 600
        let text = #"{"type":"event_msg","payload":{"rate_limits":{"primary":{"used_percent":12.5,"window_minutes":300,"resets_at":\#(reset)},"secondary":null}}}"#
        let rl = CodexProvider.lastRateLimits(text)
        check(rl != nil, "codex finds rate_limits")
        let w = CodexProvider.windows(from: rl ?? [:], now: now)
        check(w.count == 1 && w[0].percent == 12.5 && w[0].label == "5h", "codex window parsed")

        // Alert rules: fire once per crossing, re-arm after dropping 5 points below.
        var fired = Set<String>()
        check(AlertRules.update(key: "claude|5h", percent: 72, thresholds: [70, 90], fired: &fired) == [70],
              "alert fires at 70")
        check(AlertRules.update(key: "claude|5h", percent: 73, thresholds: [70, 90], fired: &fired).isEmpty,
              "alert does not repeat")
        check(AlertRules.update(key: "claude|5h", percent: 66, thresholds: [70, 90], fired: &fired).isEmpty,
              "alert re-arms below 65")
        check(AlertRules.update(key: "claude|5h", percent: 71, thresholds: [70, 90], fired: &fired) == [70],
              "alert fires again after re-arm")
        var legacy = Caps()
        check(legacy.alertsEnabled && legacy.thresholds == [70, 90], "caps defaults")
        legacy = (try? JSONDecoder().decode(Caps.self, from: Data(#"{"claude5h":123}"#.utf8))) ?? Caps()
        check(legacy.claude5h == 123 && legacy.thresholds == [70, 90], "old config keeps values")
        print("selftest ok")
        exit(0)
    }

    static func check(_ ok: Bool, _ name: String) {
        if !ok { print("FAIL: \(name)"); exit(1) }
    }
}
