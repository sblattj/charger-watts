import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var rule = WeakChargerRule()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        refresh()
        // macOS updates these numbers about once a minute, so 30 seconds is enough.
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

    @objc private func refresh() {
        let text = menuText(readBattery(), rule: &rule, now: Int(Date().timeIntervalSince1970))
        item.button?.title = text.title
        guard let menu = item.menu else { return }
        menu.removeAllItems()
        for line in text.lines { menu.addItem(withTitle: line, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Refresh", action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Quit Charger Watts", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
    }
}

// "--print" shows the text in the terminal instead of the menu bar. With saved
// samples it plays them in order, one minute apart (or "--gap SECONDS" first),
// and prints the last one.
let args = CommandLine.arguments
if args.count > 1, args[1] == "--print" {
    var rule = WeakChargerRule()
    var text = MenuText(title: "", lines: [])
    if args.count == 2 {
        text = menuText(readBattery(), rule: &rule, now: 0)
    }
    var samples = args.dropFirst(2)
    var gap = 60
    if samples.first == "--gap" {
        gap = samples.dropFirst().first.flatMap { Int($0) } ?? gap
        samples = samples.dropFirst(2)
    }
    for (i, path) in samples.enumerated() {
        text = menuText(readSample(path), rule: &rule, now: 1000 + i * gap)
    }
    print(([text.title, "---"] + text.lines).joined(separator: "\n"))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
