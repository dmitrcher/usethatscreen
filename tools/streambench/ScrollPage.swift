// Scrolls a page of text on the "Use That Screen" display for SECONDS, one step per display refresh.
import AppKit
let secs = Double(CommandLine.arguments[1])!
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
guard let s = NSScreen.screens.first(where: { $0.localizedName.hasPrefix("Use That Screen") }) else { print("no tablet display"); exit(2) }
final class V: NSView { override var wantsUpdateLayer: Bool { true }
  var n = 0; let page = CALayer(); let h: CGFloat = 4000
  @objc func tick(_ l: CADisplayLink) { n += 1; CATransaction.begin(); CATransaction.setDisableActions(true)
    page.position.y = -CGFloat((n * 8) % Int(h - 1600)); CATransaction.commit() } }
let v = V(frame: NSRect(origin: .zero, size: s.frame.size)); v.wantsLayer = true
let words = "Быстрая прокрутка текста the quick brown fox jumps over lazy dog 0123456789 планшет экран касание частота кадров".split(separator: " ").map(String.init)
var g = SystemRandomNumberGenerator()
let img = NSImage(size: NSSize(width: s.frame.width, height: v.h), flipped: true) { r in
  NSColor.white.setFill(); r.fill(); var y: CGFloat = 8; var i = 0
  while y < r.height { let line = (0..<16).map { words[(i * 7 + $0 * 5 + i / 3) % words.count] }.joined(separator: " ")
    line.draw(at: NSPoint(x: 12, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: i % 9 == 0 ? 20 : 14), .foregroundColor: i % 9 == 0 ? NSColor.systemBlue : NSColor.black])
    if i % 14 == 5 { NSGradient(colors: [.systemOrange, .systemPurple, .systemTeal])!.draw(in: NSRect(x: 12, y: y + 24, width: r.width - 24, height: 120), angle: CGFloat(i * 13)); y += 130 }
    y += 24; i += 1 }
  return true }
v.page.anchorPoint = .zero; v.page.bounds = CGRect(x: 0, y: 0, width: s.frame.width, height: v.h); v.page.contentsScale = 2
v.page.contents = img.layerContents(forContentsScale: 2); v.layer = CALayer(); v.layer!.addSublayer(v.page)
let w = NSWindow(contentRect: s.frame, styleMask: [.borderless], backing: .buffered, defer: false)
w.contentView = v; w.level = .floating; w.ignoresMouseEvents = true; w.orderFrontRegardless(); w.setFrame(s.frame, display: true)
let link = v.displayLink(target: v, selector: #selector(V.tick(_:))); link.preferredFrameRateRange = .init(minimum: 60, maximum: 120, preferred: 120); link.add(to: .main, forMode: .common)
DispatchQueue.main.asyncAfter(deadline: .now() + secs) { print(String(format: "source fps %.1f on %@", Double(v.n) / secs, w.screen?.localizedName ?? "?")); exit(0) }
app.run()
