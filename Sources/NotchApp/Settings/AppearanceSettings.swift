import NotchCore
import SwiftUI

struct AppearanceSettings: View {
    @Bindable var preferences: Preferences
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        SettingsCard {
            RowTitle("Island appearance", "The closed island stays black.")
            HStack(spacing: 12) {
                tile(.dark, "Dark")
                tile(.light, "Light")
                tile(.glass, "Glass")
                tile(.clearGlass, "Clear Glass")
            }
        }
        SettingsCard {
            Picker(selection: $preferences.width) {
                Text("Narrow").tag(IslandWidth.narrow)
                Text("Medium").tag(IslandWidth.medium)
                Text("Wide").tag(IslandWidth.wide)
            } label: {
                RowTitle("Island width", "On displays without a notch. Narrow leaves more room for menus.")
            }
            .pickerStyle(.segmented)
            Divider()
            Toggle("Round screen corners", isOn: $preferences.roundsScreenCorners)
        }
    }

    private func tile(_ look: IslandLook, _ title: String) -> some View {
        let selected = preferences.look == look
        return Button {
            preferences.look = look
        } label: {
            VStack(spacing: 10) {
                LinearGradient(colors: [.orange, .pink, .indigo, .blue], startPoint: .bottomLeading, endPoint: .topTrailing)
                    .frame(height: 76)
                    .overlay(alignment: .top) {
                        HStack(spacing: 6) {
                            Image(systemName: "music.note")
                                .font(.system(size: 10, weight: .bold))
                                .frame(width: 19, height: 19)
                                .background(.primary.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                            VStack(alignment: .leading, spacing: 4) {
                                Capsule().frame(width: 25, height: 3)
                                Capsule().opacity(0.5).frame(width: 17, height: 3)
                            }
                        }
                        .foregroundStyle(look == .light ? .black : .white)
                        .padding(10)
                        .background {
                            switch look {
                            case .dark: Color.black
                            case .light: Color.white
                            case .glass, .clearGlass:
                                if opaque { Color(white: 0.25) }
                                else {
                                    GlassBackground(isClear: look == .clearGlass)
                                    Color.black.opacity(look == .glass ? 0.4 : 0.18)
                                }
                            }
                        }
                        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 12).inset(by: -3).stroke(selected ? Color.accentColor : .clear, lineWidth: 2))
                    .accessibilityHidden(true)
                Text(title).fontWeight(selected ? .semibold : .regular)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
