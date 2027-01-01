import NotchCore
import SwiftUI

/// The top of a little desktop, for the pictures in the welcome.
struct MiniScreen<Content: View>: View {
    @ViewBuilder let content: Content

    private static var wallpaper: MeshGradient {
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.6, 0.4], [1, 0.6], [0, 1], [0.4, 1], [1, 1],
        ], colors: [
            Color(red: 0.35, green: 0.55, blue: 0.98), Color(red: 0.49, green: 0.55, blue: 0.98), Color(red: 0.72, green: 0.56, blue: 0.95),
            Color(red: 0.42, green: 0.70, blue: 0.97), Color(red: 0.70, green: 0.62, blue: 0.96), Color(red: 0.97, green: 0.62, blue: 0.74),
            Color(red: 0.55, green: 0.84, blue: 0.93), Color(red: 0.93, green: 0.74, blue: 0.86), Color(red: 1.00, green: 0.76, blue: 0.60),
        ])
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack(alignment: .top) { content }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { Self.wallpaper }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.12), lineWidth: 0.5) }
    }
}

/// The open island's player, drawn small.
struct MiniPlayer: View {
    static let size = CGSize(width: 100, height: 54)
    var ink = Color.white
    var width = size.width

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LinearGradient(colors: [.orange, .pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Capsule().fill(ink.opacity(0.95)).frame(width: 32, height: 3)
                    Capsule().fill(ink.opacity(0.5)).frame(width: 20, height: 3)
                }
                Spacer(minLength: 0)
                HStack(spacing: 1.5) {
                    ForEach([4, 8, 6, 9, 5], id: \.self) { Capsule().fill(ink.opacity(0.9)).frame(width: 1.5, height: $0) }
                }
            }
            Capsule().fill(ink.opacity(0.25)).frame(height: 2)
                .overlay(alignment: .leading) { Capsule().fill(ink.opacity(0.95)).frame(width: 30) }
            HStack(spacing: 10) {
                Image(systemName: "backward.fill").font(.system(size: 6))
                Image(systemName: "pause.fill").font(.system(size: 9))
                Image(systemName: "forward.fill").font(.system(size: 6))
            }
            .foregroundStyle(ink)
        }
        .padding(.horizontal, 10)
        .frame(width: width, height: Self.size.height)
    }
}

struct LookStep: View {
    let preferences: Preferences

    var body: some View {
        VStack(spacing: 28) {
            StepHeader(title: "Pick a look", subtitle: "For the open island. You can change it at any time.")
            HStack(alignment: .top, spacing: 13) {
                ForEach(IslandLook.allCases, id: \.self) { look in
                    LookTile(look: look, isSelected: preferences.look == look) { preferences.look = look }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Island look")
        }
        .padding(.top, 20)
    }
}

private struct LookTile: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let look: IslandLook
    let isSelected: Bool
    let select: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var name: String {
        switch look {
        case .dark: "Dark"
        case .light: "Light"
        case .glass: "Glass"
        case .clearGlass: "Clear Glass"
        }
    }

    var body: some View {
        Button(action: select) {
            VStack(spacing: 11) {
                MiniScreen {
                    MiniPlayer(ink: look == .light ? .black : .white, width: 90)
                        .background { island }
                        .environment(\.colorScheme, .dark)
                }
                .frame(width: 110, height: 104)
                .padding(4)
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(.primary, lineWidth: 2)
                        .opacity(isSelected ? 1 : 0)
                        .scaleEffect(isSelected || reduceMotion ? 1 : 0.95)
                }
                Text(name)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressButtonStyle())
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var island: some View {
        switch look {
        case .dark: IslandShape(topRadius: 4, bottomRadius: 14).fill(.black)
        case .light: IslandShape(topRadius: 4, bottomRadius: 14).fill(.white)
        // Reaches above the screen, so that only its bottom corners are round.
        case .glass where reduceTransparency, .clearGlass where reduceTransparency: IslandShape(topRadius: 4, bottomRadius: 14).fill(.black)
        case .glass, .clearGlass: GlassBackground(isClear: look == .clearGlass, cornerRadius: 16).padding(.top, -30)
        }
    }
}
