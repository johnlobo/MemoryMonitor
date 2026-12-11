// MemoryMonitor — widget flotante de memoria en tiempo real (estilo Monitor de Actividad)
// Compilar: ./build.sh

import AppKit
import SwiftUI
import Combine
import Darwin

// MARK: - Lectura de memoria

struct MemSnapshot {
    var total: UInt64 = 0
    var used: UInt64 = 0
    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0
    var swapUsed: UInt64 = 0
    var pressure: Double = 0      // 0...1
    var pressureLevel: Int = 1    // 1 normal, 2 aviso, 4 crítico
}

enum MemReader {
    static func sysctlInt<T: FixedWidthInteger>(_ name: String, _ type: T.Type) -> T {
        var value: T = 0
        var size = MemoryLayout<T>.size
        sysctlbyname(name, &value, &size, nil, 0)
        return value
    }

    static func read() -> MemSnapshot {
        var s = MemSnapshot()
        s.total = sysctlInt("hw.memsize", UInt64.self)

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let page = UInt64(vm_kernel_page_size)
            let internalPages = UInt64(stats.internal_page_count)
            let purgeable = UInt64(stats.purgeable_count)
            let external = UInt64(stats.external_page_count)
            s.app = (internalPages > purgeable ? internalPages - purgeable : 0) * page
            s.wired = UInt64(stats.wire_count) * page
            s.compressed = UInt64(stats.compressor_page_count) * page
            s.cached = (external + purgeable) * page
            s.used = s.app + s.wired + s.compressed
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            s.swapUsed = swap.xsu_used
        }

        let freePct = sysctlInt("kern.memorystatus_level", Int32.self)
        s.pressure = max(0, min(1, Double(100 - freePct) / 100))
        s.pressureLevel = Int(sysctlInt("kern.memorystatus_vm_pressure_level", Int32.self))
        return s
    }
}

func fmt(_ bytes: UInt64) -> String {
    let gb = Double(bytes) / 1_073_741_824
    if gb >= 1 { return String(format: "%.2f GB", gb) }
    return String(format: "%.1f MB", Double(bytes) / 1_048_576)
}

// MARK: - Modelo

final class MemModel: ObservableObject {
    @Published var snap = MemSnapshot()
    @Published var history: [(Double, Int)] = []
    let maxPoints = 90
    private var timer: Timer?

    init() {
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    }

    func tick() {
        snap = MemReader.read()
        history.append((snap.pressure, snap.pressureLevel))
        if history.count > maxPoints { history.removeFirst(history.count - maxPoints) }
    }
}

func pressureColor(_ level: Int) -> Color {
    switch level {
    case 4: return Color(red: 0.95, green: 0.25, blue: 0.25)
    case 2: return Color(red: 0.98, green: 0.78, blue: 0.20)
    default: return Color(red: 0.30, green: 0.85, blue: 0.40)
    }
}

// MARK: - Vistas

struct PressureGraph: View {
    let history: [(Double, Int)]
    let maxPoints: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let step = w / CGFloat(max(maxPoints - 1, 1))
            let offset = CGFloat(maxPoints - history.count) * step
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.35))
                ForEach(1..<4) { i in
                    Path { p in
                        let y = h * CGFloat(i) / 4
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y))
                    }.stroke(Color.white.opacity(0.08), lineWidth: 1)
                }
                // Barras verticales coloreadas por nivel de presión (como Monitor de Actividad)
                ForEach(Array(history.enumerated()), id: \.offset) { idx, item in
                    let x = offset + CGFloat(idx) * step
                    let barH = max(1, h * CGFloat(item.0))
                    Rectangle()
                        .fill(pressureColor(item.1).opacity(0.85))
                        .frame(width: max(step, 1.5), height: barH)
                        .position(x: x, y: h - barH / 2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }
}

struct Row: View {
    let label: String
    let value: String
    var color: Color? = nil
    var body: some View {
        HStack(spacing: 6) {
            if let color { Circle().fill(color).frame(width: 7, height: 7) }
            Text(label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).monospacedDigit()
        }
        .font(.system(size: 11))
    }
}

struct MemView: View {
    @ObservedObject var model: MemModel

    var body: some View {
        let s = model.snap
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Memoria").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(Int(s.pressure * 100))%")
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(pressureColor(s.pressureLevel))
            }
            Text("Presión de memoria").font(.system(size: 10)).foregroundStyle(.secondary)
            PressureGraph(history: model.history, maxPoints: model.maxPoints)
                .frame(height: 60)

            UsageBar(s: s).frame(height: 8)

            VStack(spacing: 3) {
                Row(label: "Memoria física", value: fmt(s.total))
                Row(label: "Memoria usada", value: fmt(s.used))
                Row(label: "Archivos en caché", value: fmt(s.cached), color: .gray)
                Row(label: "Swap usado", value: fmt(s.swapUsed))
            }
            Divider().opacity(0.4)
            VStack(spacing: 3) {
                Row(label: "Memoria de apps", value: fmt(s.app), color: .blue)
                Row(label: "Memoria con cable", value: fmt(s.wired), color: .orange)
                Row(label: "Comprimida", value: fmt(s.compressed), color: .purple)
            }
        }
        .padding(12)
        .frame(width: 240)
    }
}

struct UsageBar: View {
    let s: MemSnapshot
    var body: some View {
        GeometryReader { geo in
            let t = max(Double(s.total), 1)
            let w = geo.size.width
            HStack(spacing: 0) {
                Rectangle().fill(.blue).frame(width: w * CGFloat(Double(s.app) / t))
                Rectangle().fill(.orange).frame(width: w * CGFloat(Double(s.wired) / t))
                Rectangle().fill(.purple).frame(width: w * CGFloat(Double(s.compressed) / t))
                Rectangle().fill(.gray.opacity(0.6)).frame(width: w * CGFloat(min(Double(s.cached) / t, 1)))
                Spacer(minLength: 0)
            }
            .frame(width: w, alignment: .leading)
            .background(Color.white.opacity(0.1))
            .clipShape(Capsule())
        }
    }
}

// MARK: - Ventana y app

final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: NSPanel!
    var statusItem: NSStatusItem!
    let model = MemModel()
    let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ note: Notification) {
        let host = NSHostingView(rootView: MemView(model: model))
        host.frame.size = host.fittingSize

        let blur = NSVisualEffectView(frame: NSRect(origin: .zero, size: host.fittingSize))
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 14
        blur.layer?.masksToBounds = true
        blur.addSubview(host)

        panel = NSPanel(contentRect: blur.frame,
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.contentView = blur
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        applyLevel()

        if let saved = defaults.string(forKey: "origin") {
            panel.setFrameOrigin(NSPointFromString(saved))
        } else if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.maxX - blur.frame.width - 20, y: f.maxY - blur.frame.height - 20))
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.defaults.set(NSStringFromPoint(self.panel.frame.origin), forKey: "origin")
        }
        if showPanel { panel.orderFrontRegardless() }

        // Barra de menús: mini gráfico + texto en vivo, clic = popover, clic derecho = menú
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(statusClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageLeft
        }
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: MemView(model: model))
        rebuildMenu()
        updateStatusItem()
        cancellable = model.$snap.receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateStatusItem() }
        }
    }

    let popover = NSPopover()
    var menu = NSMenu()
    var cancellable: AnyCancellable?

    var showPanel: Bool {
        get { defaults.object(forKey: "showPanel") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showPanel") }
    }

    var showText: Bool {
        get { defaults.object(forKey: "showText") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showText") }
    }

    func updateStatusItem() {
        guard let button = statusItem?.button else { return }
        let s = model.snap
        button.image = miniGraph(Array(model.history.suffix(14)))
        if showText {
            let gb = Double(s.used) / 1_073_741_824
            button.attributedTitle = NSAttributedString(
                string: String(format: " %.1f GB", gb),
                attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)])
        } else {
            button.title = ""
        }
        button.toolTip = "Presión \(Int(s.pressure * 100))% · Usada \(fmt(s.used)) de \(fmt(s.total)) · Swap \(fmt(s.swapUsed))"
    }

    func miniGraph(_ data: [(Double, Int)]) -> NSImage {
        let size = NSSize(width: 18, height: 16)
        return NSImage(size: size, flipped: false) { rect in
            let frame = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 2.5, yRadius: 2.5)
            NSColor.labelColor.withAlphaComponent(0.55).setStroke()
            frame.lineWidth = 1
            frame.stroke()
            let inner = rect.insetBy(dx: 2, dy: 2)
            let n = 14
            let w = inner.width / CGFloat(n)
            for (i, item) in data.enumerated() {
                let x = inner.minX + CGFloat(n - data.count + i) * w
                let h = max(1, inner.height * CGFloat(item.0))
                NSColor(pressureColor(item.1)).setFill()
                NSRect(x: x, y: inner.minY, width: w, height: h).fill()
            }
            return true
        }
    }

    @objc func statusClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            popover.performClose(nil)
            statusItem.menu = menu
            sender.performClick(nil)
            statusItem.menu = nil
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    var onTop: Bool {
        get { defaults.object(forKey: "onTop") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "onTop") }
    }

    func applyLevel() {
        panel.level = onTop ? .floating
                            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    func rebuildMenu() {
        let menu = NSMenu()
        let show = NSMenuItem(title: "Widget flotante", action: #selector(toggleVisible), keyEquivalent: "")
        show.state = showPanel ? .on : .off
        let top = NSMenuItem(title: "Widget siempre encima", action: #selector(toggleTop), keyEquivalent: "")
        top.state = onTop ? .on : .off
        let text = NSMenuItem(title: "Mostrar GB en la barra", action: #selector(toggleText), keyEquivalent: "")
        text.state = showText ? .on : .off
        let am = NSMenuItem(title: "Abrir Monitor de Actividad", action: #selector(openAM), keyEquivalent: "")
        let quit = NSMenuItem(title: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        [show, top, text, am].forEach { $0.target = self; menu.addItem($0) }
        menu.addItem(.separator())
        menu.addItem(quit)
        self.menu = menu
        panel.contentView?.subviews.first?.menu = menu
    }

    @objc func toggleVisible() {
        showPanel.toggle()
        showPanel ? panel.orderFrontRegardless() : panel.orderOut(nil)
        rebuildMenu()
    }

    @objc func toggleText() {
        showText.toggle(); updateStatusItem(); rebuildMenu()
    }

    @objc func toggleTop() {
        onTop.toggle(); applyLevel(); rebuildMenu()
    }

    @objc func openAM() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // sin icono en el Dock
app.run()
