import Foundation

/// Website allowlist mode. `/etc/hosts` can only block named sites, so "only these sites" works
/// through the system proxy instead: every network service's web proxies point at a closed local
/// port, and the allowed sites are the proxy's bypass list, so they connect directly and every
/// other site fails to load. Browsers (Safari and Chromium-based ones like Chrome, Arc and Dia)
/// follow the system proxy settings.
nonisolated enum WebsiteAllowlist {
    /// Nothing listens here (the old "discard" port), so proxied connections are refused at once.
    static let proxyHost = "127.0.0.1"
    static let proxyPort = 9

    /// Always reachable, so the Mac keeps working: local addresses, Apple's services, and the
    /// AI provider MacLock itself talks to.
    static let essentials = ["localhost", "127.0.0.1", "::1", "*.local", "169.254/16",
                             "apple.com", "*.apple.com", "icloud.com", "*.icloud.com",
                             "mzstatic.com", "*.mzstatic.com", "anthropic.com", "*.anthropic.com"]

    /// The proxy bypass list for a set of allowed sites: each site and its subdomains, plus the essentials.
    static func bypassList(allowed: [String]) -> [String] {
        var seen = Set<String>()
        let sites = allowed.compactMap(HostsFile.normalize).flatMap { [$0, "*." + $0] }
        return (sites + essentials).filter { seen.insert($0).inserted }
    }

    /// Whether `host` would load under this allowlist (the same matching as the bypass list).
    static func allows(_ host: String, allowed: [String]) -> Bool {
        let host = host.lowercased()
        return bypassList(allowed: allowed).contains { entry in
            entry.hasPrefix("*.") ? host.hasSuffix(String(entry.dropFirst(1))) : host == entry
        }
    }
}
