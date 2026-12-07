import CryptoKit
import WebKit

/// A content rule list that blocks every load outside the `viewer:` scheme (R19). This backs up
/// the content security policy: even if a page tried, WebKit would not touch the network.
/// Public so pp-check can test it on a page without the policy.
@MainActor
public enum NetworkBlocker {
    private static let rules = """
    [
      {"trigger": {"url-filter": ".*"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^viewer:"}, "action": {"type": "ignore-previous-rules"}}
    ]
    """

    /// Named after a hash of the rules, so editing them forces a recompile of the stored list.
    private static let identifier: String = {
        let digest = SHA256.hash(data: Data(rules.utf8))
        return "previewplus.block-network." + digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }()

    private static var cached: WKContentRuleList?
    private static var waiters: [(WKContentRuleList?) -> Void] = []

    /// Looks the compiled list up on disk, compiling it on first use. Calls back on the main actor
    /// with nil if the list cannot be built; callers must then not load content (fail closed).
    public static func ruleList(_ completion: @escaping (WKContentRuleList?) -> Void) {
        if let cached { return completion(cached) }
        waiters.append(completion)
        guard waiters.count == 1 else { return }

        let store = WKContentRuleListStore.default()!
        store.lookUpContentRuleList(forIdentifier: identifier) { list, _ in
            MainActor.assumeIsolated {
                if let list { return finish(list) }
                removeStaleLists(from: store)
                store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: rules) { list, error in
                    MainActor.assumeIsolated {
                        if let error { NSLog("previewPlus: rule list compile failed: \(error)") }
                        finish(list)
                    }
                }
            }
        }
    }

    private static func removeStaleLists(from store: WKContentRuleListStore) {
        let current = identifier
        store.getAvailableContentRuleListIdentifiers { identifiers in
            for old in identifiers ?? [] where old.hasPrefix("previewplus.") && old != current {
                store.removeContentRuleList(forIdentifier: old) { _ in }
            }
        }
    }

    private static func finish(_ list: WKContentRuleList?) {
        cached = list
        let pending = waiters
        waiters = []
        pending.forEach { $0(list) }
    }
}
