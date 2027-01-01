import SwiftUI

/// Single-line text that fades its trailing edge only when it overflows the available width.
struct TrackTitleView: View {
    let text: String
    var font: Font
    var color: Color
    var fadeWidth: CGFloat = 26

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0

    private var overflows: Bool {
        containerWidth > 0 && textWidth > containerWidth + 0.5
    }

    var body: some View {
        Text(text)
            .font(font)
            .lineLimit(1)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { containerWidth = $0 }
            .overlay(alignment: .leading) {
                Text(text)
                    .font(font)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .allowsTightening(false)
                    .fixedSize(horizontal: true, vertical: false)
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
            }
            .clipped()
            .mask {
                if overflows {
                    let startStop = max(0, 1 - fadeWidth / max(containerWidth, 1))
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: startStop),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                } else {
                    Rectangle().fill(.black)
                }
            }
            .accessibilityLabel(text)
    }
}
