import Foundation
import os
import SystemConfiguration

/// Enforces website allowlist mode (`WebsiteAllowlist`) by managing every network service's proxy
/// settings with `networksetup`. Saves the user's own settings before the first change and puts
/// them back when the session ends, including after a crash (the backup is on disk).
/// Re-checked every tick, so changing the proxy in System Settings mid-session is undone.
final class ProxyAllowlist: @unchecked Sendable {   // used only from the supervisor's queue
    private static let backupURL = DaemonPaths.stateDirectory.appendingPathComponent("proxy.backup.json")
    private static let networksetup = "/usr/sbin/networksetup"
    private let log = Logger(subsystem: MacLockID.daemon, category: "Proxy")
    private var lastApplied = Date.distantPast

    /// One network service's proxy settings, as `networksetup` reports them.
    struct Saved: Codable {
        var service: String
        var web: Proxy
        var secure: Proxy
        var socksEnabled: Bool
        var autoURL: String?
        var autoEnabled: Bool
        var bypass: [String]
    }

    struct Proxy: Codable {
        var enabled: Bool
        var server: String
        var port: String
    }

    /// `allowed` nil: no allowlist session, so restore the user's settings if MacLock changed them.
    func reconcile(allowed: [String]?) {
        guard let allowed else {
            restoreIfNeeded()
            return
        }
        let bypass = WebsiteAllowlist.bypassList(allowed: allowed)
        guard !isInEffect(bypass: bypass) else { return }
        // networksetup is slow-ish; don't hammer it if a service keeps refusing.
        guard Date().timeIntervalSince(lastApplied) > 3 else { return }
        lastApplied = Date()

        let services = Self.services()
        if !FileManager.default.fileExists(atPath: Self.backupURL.path) {
            let saved = services.map(Self.read)
            try? FileManager.default.createDirectory(at: DaemonPaths.stateDirectory, withIntermediateDirectories: true)
            try? JSONEncoder().encode(saved).write(to: Self.backupURL, options: .atomic)
        }
        let host = WebsiteAllowlist.proxyHost, port = String(WebsiteAllowlist.proxyPort)
        for service in services {
            Self.run(["-setwebproxy", service, host, port, "off"])
            Self.run(["-setsecurewebproxy", service, host, port, "off"])
            Self.run(["-setproxybypassdomains", service] + bypass)
            Self.run(["-setautoproxystate", service, "off"])
            Self.run(["-setproxyautodiscovery", service, "off"])
            Self.run(["-setsocksfirewallproxystate", service, "off"])
        }
        log.notice("Website allowlist on: \(allowed.count) sites across \(services.count) network services")
    }

    /// Whether the system's current proxy settings already match the allowlist.
    private func isInEffect(bypass: [String]) -> Bool {
        guard let proxies = SCDynamicStoreCopyProxies(nil) as? [String: Any] else { return false }
        func int(_ key: CFString) -> Int { (proxies[key as String] as? NSNumber)?.intValue ?? 0 }
        func string(_ key: CFString) -> String { proxies[key as String] as? String ?? "" }
        let exceptions = Set(proxies[kSCPropNetProxiesExceptionsList as String] as? [String] ?? [])
        return int(kSCPropNetProxiesHTTPSEnable) == 1 && int(kSCPropNetProxiesHTTPEnable) == 1
            && string(kSCPropNetProxiesHTTPSProxy) == WebsiteAllowlist.proxyHost
            && string(kSCPropNetProxiesHTTPProxy) == WebsiteAllowlist.proxyHost
            && int(kSCPropNetProxiesHTTPSPort) == WebsiteAllowlist.proxyPort
            && int(kSCPropNetProxiesHTTPPort) == WebsiteAllowlist.proxyPort
            && int(kSCPropNetProxiesProxyAutoConfigEnable) == 0
            && int(kSCPropNetProxiesSOCKSEnable) == 0
            && exceptions == Set(bypass)
    }

    private func restoreIfNeeded() {
        guard let data = try? Data(contentsOf: Self.backupURL) else { return }
        let saved = (try? JSONDecoder().decode([Saved].self, from: data)) ?? []
        for s in saved {
            Self.restore(proxy: s.web, flag: "-setwebproxy", state: "-setwebproxystate", service: s.service)
            Self.restore(proxy: s.secure, flag: "-setsecurewebproxy", state: "-setsecurewebproxystate", service: s.service)
            Self.run(["-setproxybypassdomains", s.service] + (s.bypass.isEmpty ? ["Empty"] : s.bypass))
            if let url = s.autoURL, !url.isEmpty { Self.run(["-setautoproxyurl", s.service, url]) }
            Self.run(["-setautoproxystate", s.service, s.autoEnabled ? "on" : "off"])
            Self.run(["-setsocksfirewallproxystate", s.service, s.socksEnabled ? "on" : "off"])
        }
        try? FileManager.default.removeItem(at: Self.backupURL)
        log.notice("Website allowlist off: restored proxy settings for \(saved.count) network services")
    }

    private static func restore(proxy: Proxy, flag: String, state: String, service: String) {
        if !proxy.server.isEmpty, proxy.server != WebsiteAllowlist.proxyHost {
            // Setting a server also turns the proxy on, so the state is set afterwards.
            run([flag, service, proxy.server, proxy.port.isEmpty ? "0" : proxy.port, "off"])
            run([state, service, proxy.enabled ? "on" : "off"])
        } else {
            run([state, service, "off"])
        }
    }

    // MARK: networksetup

    /// Enabled network services (Wi-Fi, Ethernet, …). Disabled ones are listed with a leading "*".
    private static func services() -> [String] {
        run(["-listallnetworkservices"]).split(separator: "\n").dropFirst()
            .map(String.init).filter { !$0.hasPrefix("*") && !$0.isEmpty }
    }

    private static func read(_ service: String) -> Saved {
        func fields(_ output: String) -> [String: String] {
            Dictionary(output.split(separator: "\n").compactMap { line in
                guard let colon = line.firstIndex(of: ":") else { return nil }
                return (String(line[..<colon]).trimmingCharacters(in: .whitespaces),
                        String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces))
            }, uniquingKeysWith: { a, _ in a })
        }
        func proxy(_ flag: String) -> Proxy {
            let f = fields(run([flag, service]))
            return Proxy(enabled: f["Enabled"] == "Yes", server: f["Server"] ?? "", port: f["Port"] ?? "")
        }
        let auto = fields(run(["-getautoproxyurl", service]))
        let bypassOutput = run(["-getproxybypassdomains", service])
        let bypass = bypassOutput.contains("aren't any") ? [] : bypassOutput.split(separator: "\n").map(String.init)
        return Saved(service: service, web: proxy("-getwebproxy"), secure: proxy("-getsecurewebproxy"),
                     socksEnabled: fields(run(["-getsocksfirewallproxy", service]))["Enabled"] == "Yes",
                     autoURL: auto["URL"].flatMap { $0 == "(null)" ? nil : $0 }, autoEnabled: auto["Enabled"] == "Yes",
                     bypass: bypass)
    }

    @discardableResult
    private static func run(_ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: networksetup)
        process.arguments = arguments
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return "" }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
