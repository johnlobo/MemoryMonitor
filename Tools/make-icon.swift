// Genera el icono de MemoryMonitor (PNG 1024x1024).
// Uso: swift Tools/make-icon.swift <salida.png>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"
let S: CGFloat = 1024

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(calibratedRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

// Cuerpo del icono (rejilla de iconos de macOS: 824 px con margen de 100)
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let squircle = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

ctx.saveGState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
rgb(20, 24, 36).setFill()
squircle.fill()
ctx.restoreGState()

ctx.saveGState()
squircle.addClip()
NSGradient(colors: [rgb(44, 52, 78), rgb(14, 17, 28)])!.draw(in: body, angle: -90)

// Chip de memoria
let chip = NSRect(x: 262, y: 262, width: 500, height: 500)
let chipPath = NSBezierPath(roundedRect: chip, xRadius: 56, yRadius: 56)

// Patas del chip
rgb(170, 180, 200).setFill()
let pinCount = 6
let pinW: CGFloat = 30, pinL: CGFloat = 62
for i in 0..<pinCount {
    let t = chip.minY + 70 + CGFloat(i) * (chip.height - 140 - pinW) / CGFloat(pinCount - 1)
    NSBezierPath(roundedRect: NSRect(x: chip.minX - pinL + 8, y: t, width: pinL, height: pinW), xRadius: 8, yRadius: 8).fill()
    NSBezierPath(roundedRect: NSRect(x: chip.maxX - 8, y: t, width: pinL, height: pinW), xRadius: 8, yRadius: 8).fill()
    let u = chip.minX + 70 + CGFloat(i) * (chip.width - 140 - pinW) / CGFloat(pinCount - 1)
    NSBezierPath(roundedRect: NSRect(x: u, y: chip.maxY - 8, width: pinW, height: pinL), xRadius: 8, yRadius: 8).fill()
    NSBezierPath(roundedRect: NSRect(x: u, y: chip.minY - pinL + 8, width: pinW, height: pinL), xRadius: 8, yRadius: 8).fill()
}

// Cuerpo del chip
ctx.saveGState()
let s2 = NSShadow()
s2.shadowColor = NSColor.black.withAlphaComponent(0.5)
s2.shadowBlurRadius = 18
s2.shadowOffset = NSSize(width: 0, height: -6)
s2.set()
rgb(30, 34, 46).setFill()
chipPath.fill()
ctx.restoreGState()
NSGradient(colors: [rgb(52, 58, 76), rgb(26, 29, 40)])!.draw(in: chipPath, angle: -90)
rgb(255, 255, 255, 0.10).setStroke()
chipPath.lineWidth = 4
chipPath.stroke()

// Gráfico de presión dentro del chip
let graph = chip.insetBy(dx: 70, dy: 80)
let values: [CGFloat] = [0.30, 0.36, 0.33, 0.45, 0.52, 0.48, 0.62, 0.70, 0.66, 0.82]
let gap: CGFloat = 8
let barW = (graph.width - gap * CGFloat(values.count - 1)) / CGFloat(values.count)
let green = rgb(76, 217, 100), yellow = rgb(250, 199, 51)
for (i, v) in values.enumerated() {
    let h = graph.height * v
    let r = NSRect(x: graph.minX + CGFloat(i) * (barW + gap), y: graph.minY, width: barW, height: h)
    let color = v > 0.75 ? yellow : green
    NSGradient(colors: [color.withAlphaComponent(0.75), color])!.draw(in: NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6), angle: 90)
}

// Brillo superior sutil
NSGradient(colors: [rgb(255, 255, 255, 0.10), rgb(255, 255, 255, 0)])!
    .draw(in: NSRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("OK: \(out)")
