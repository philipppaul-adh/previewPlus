import WebKit

/// A content rule list that blocks every load outside the `viewer:` scheme (R19). This backs up
/// the content security policy: even if a page tried, WebKit would not touch the network.
@MainActor
enum NetworkBlocker {
    private static let identifier = "previewplus.block-network.v1"
    private static let rules = """
    [
      {"trigger": {"url-filter": ".*"}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^viewer:"}, "action": {"type": "ignore-previous-rules"}}
    ]
    """

    private static var cached: WKContentRuleList?
    private static var waiters: [(WKContentRuleList?) -> Void] = []

    /// Looks the compiled list up on disk, compiling it on first use. Calls back on the main actor.
    static func ruleList(_ completion: @escaping (WKContentRuleList?) -> Void) {
        if let cached { return completion(cached) }
        waiters.append(completion)
        guard waiters.count == 1 else { return }

        let store = WKContentRuleListStore.default()!
        store.lookUpContentRuleList(forIdentifier: identifier) { list, _ in
            MainActor.assumeIsolated {
                if let list { return finish(list) }
                store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: rules) { list, error in
                    MainActor.assumeIsolated {
                        if let error { NSLog("previewPlus: rule list compile failed: \(error)") }
                        finish(list)
                    }
                }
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
