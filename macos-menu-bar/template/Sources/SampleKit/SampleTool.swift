import AppKit

/// The tool, without a menu bar item: the app that hosts it adds `menuItems()` to its menu.
public final class SampleTool: NSObject {
    /// Called when the state changes, so that the host redraws its icon.
    public var onChange: (() -> Void)?
    private let defaults: UserDefaults

    /// The standalone app's domain, so that both apps share the settings.
    public convenience override init() {
        self.init(defaults: UserDefaults(suiteName: "local.sample") ?? .standard)
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        super.init()
    }

    public private(set) var enabled: Bool {
        get { defaults.bool(forKey: "enabled") }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    public var subtitle: String { enabled ? "Actif" : "Inactif" }

    /// Timers, listeners and observers start here, never in `init`.
    public func start() {}

    public func toggle() { toggleEnabled() }

    @objc private func toggleEnabled() {
        enabled.toggle()
        onChange?()
    }

    public func menuItems() -> [NSMenuItem] {
        let toggle = NSMenuItem(title: "Sample", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = enabled ? .on : .off
        toggle.image = NSImage(systemSymbolName: "star", accessibilityDescription: nil)
        toggle.subtitle = subtitle
        return [toggle]
    }
}
