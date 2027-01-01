import SwiftUI

/// Liquid Glass through the system's own class, which the macOS 15 SDK does not declare.
/// Before macOS 26 it is a blurred material.
struct GlassBackground: NSViewRepresentable {
    var isClear = false
    var cornerRadius: CGFloat = 0

    static let isAvailable = NSClassFromString("NSGlassEffectView") != nil

    func makeNSView(context: Context) -> NSView {
        guard let type = NSClassFromString("NSGlassEffectView") as? NSView.Type else {
            let view = NSVisualEffectView()
            view.blendingMode = .behindWindow
            view.material = .hudWindow
            view.state = .active
            view.wantsLayer = true
            return view
        }
        return type.init(frame: .zero)
    }

    func updateNSView(_ view: NSView, context: Context) {
        if view is NSVisualEffectView {
            view.layer?.cornerRadius = cornerRadius
        } else {
            view.setValue(isClear ? 1 : 0, forKey: "style")
            view.setValue(cornerRadius, forKey: "cornerRadius")
        }
    }
}
