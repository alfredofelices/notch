import SwiftUI

extension ShapeStyle where Self == Color {
    /// Text and symbols on the island: white, or black on the light look.
    static var ink: Color { Color(nsColor: .ink) }
}

extension NSColor {
    static let ink = NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? .black : .white }
    static let inkShadow = NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? .white : .black }
}
