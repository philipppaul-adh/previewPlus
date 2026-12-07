import AppKit

/// A small native find bar shown above a web view (R16).
@MainActor
final class FindBar: NSView, NSSearchFieldDelegate {
    let searchField = NSSearchField()
    private let status = NSTextField(labelWithString: "")
    private let navigation = NSSegmentedControl()
    private let done = NSButton(title: "Done", target: nil, action: nil)

    var onSearch: ((String, _ backwards: Bool) -> Void)?
    var onClose: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)

        searchField.placeholderString = "Find"
        searchField.sendsSearchStringImmediately = false
        searchField.sendsWholeSearchString = false
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchFieldChanged(_:))

        navigation.segmentCount = 2
        navigation.trackingMode = .momentary
        navigation.setImage(NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Previous"), forSegment: 0)
        navigation.setImage(NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next"), forSegment: 1)
        navigation.target = self
        navigation.action = #selector(navigate(_:))

        status.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        done.bezelStyle = .rounded
        done.controlSize = .small
        done.target = self
        done.action = #selector(close(_:))
        navigation.controlSize = .small
        searchField.controlSize = .small

        let stack = NSStackView(views: [searchField, navigation, status, NSView(), done])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false
        addSubview(separator)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: separator.topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: bottomAnchor),
            searchField.widthAnchor.constraint(equalToConstant: 260),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var query: String { searchField.stringValue }

    func showResult(found: Bool) {
        status.stringValue = (found || query.isEmpty) ? "" : "Not found"
    }

    @objc private func searchFieldChanged(_ sender: NSSearchField) {
        onSearch?(sender.stringValue, NSEvent.modifierFlags.contains(.shift))
    }

    @objc private func navigate(_ sender: NSSegmentedControl) {
        onSearch?(query, sender.selectedSegment == 0)
    }

    @objc private func close(_ sender: Any?) {
        onClose?()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(cancelOperation(_:)) {
            onClose?()
            return true
        }
        return false
    }
}
