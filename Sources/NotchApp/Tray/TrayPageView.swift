import NotchCore
import SwiftUI

/// The files kept in the island. Fills `IslandGeometry.expandedSize`; page dots cover the bottom 12 points.
struct TrayPageView: View {
    let tray: TrayService
    let drop: DropTargets?
    let topInset: CGFloat

    private static let places = 5

    var body: some View {
        Group {
            if let drop {
                HStack(spacing: 8) {
                    target("Keep", "tray.and.arrow.down", isActive: !drop.isOverAirDrop)
                    if drop.canAirDrop { target("AirDrop", "dot.radiowaves.up.forward", isActive: drop.isOverAirDrop) }
                }
                .padding(.horizontal, 14)
            } else if tray.list.items.isEmpty {
                target("Drop files to keep them here", "tray.and.arrow.down", isActive: false).padding(.horizontal, 14)
            } else {
                VStack(spacing: topInset > 0 ? 3 : 8) {
                    header
                    tiles
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.top, topInset > 0 ? topInset + 2 : 11)
        .padding(.bottom, 15)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func target(_ title: String, _ symbol: String, isActive: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 22, weight: .medium)).frame(height: 26)
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(.ink.opacity(isActive ? 1 : 0.6))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            shape.fill(.ink.opacity(isActive ? 0.16 : 0.04))
            shape.strokeBorder(.ink.opacity(isActive ? 0.6 : 0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }
        .accessibilityElement(children: .combine)
    }

    private var header: some View {
        HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "square.stack.3d.up.fill").font(.system(size: 10, weight: .semibold))
                Text(tray.list.items.count == 1 ? "1 file" : "\(tray.list.items.count) files")
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(.ink.opacity(0.75))
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(.ink.opacity(0.1), in: .capsule)
            .overlay { DragHandle(files: dragged(tray.list.items[...])) }
            .help("Drag to take every file")
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { tray.airDrop(tray.files) } label: {
                Label("AirDrop", systemImage: "dot.radiowaves.up.forward")
            }
            .disabled(tray.files.isEmpty)
            Button("Clear") { tray.clear() }
                .accessibilityHint("Empties the tray. Your files stay where they are.")
        }
        .buttonStyle(ChipButtonStyle())
    }

    private var tiles: some View {
        let row = tray.list.row(places: Self.places)
        return HStack(alignment: .top, spacing: 0) {
            ForEach(row.shown) { item in
                TrayTile(item: item, image: tray.image(of: item), isMissing: tray.missing.contains(item.id),
                         files: dragged([item]), open: { tray.open(item) }, remove: { tray.remove(item) })
            }
            if !row.rest.isEmpty {
                Text("+\(row.rest.count)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.ink.opacity(0.75))
                    .frame(width: 44, height: 44)
                    .background(.ink.opacity(0.1), in: .rect(cornerRadius: 9, style: .continuous))
                    .frame(width: TrayTile.width)
                    .overlay { DragHandle(files: dragged(row.rest)) }
                    .accessibilityLabel("\(row.rest.count) more files")
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }

    private func dragged(_ items: ArraySlice<TrayItem>) -> [(url: URL, image: NSImage)] {
        items.filter { !tray.missing.contains($0.id) }.map { ($0.url, tray.image(of: $0)) }
    }
}

private struct TrayTile: View {
    static let width: CGFloat = 62

    let item: TrayItem
    let image: NSImage
    let isMissing: Bool
    let files: [(url: URL, image: NSImage)]
    let open: () -> Void
    let remove: () -> Void

    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)
                .clipShape(.rect(cornerRadius: 4, style: .continuous))
            Text(item.name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.ink.opacity(0.75))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 3)
        }
        .opacity(isMissing ? 0.35 : 1)
        .frame(width: Self.width)
        .overlay { DragHandle(files: files, onDoubleClick: open) { isHovered = $0 } }
        .overlay(alignment: .topLeading) {
            // A file that is gone has nothing else to offer.
            if isHovered || isMissing {
                Button(action: remove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 16, height: 16)
                        .background(Color(white: 0.3), in: .circle)
                        .frame(width: 22, height: 22)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .offset(x: -1, y: -6)
            }
        }
        .help(isMissing ? "\(item.name) is no longer there" : item.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMissing ? "\(item.name), missing" : item.name)
        .accessibilityAction(named: "Open", open)
        .accessibilityAction(named: "Remove", remove)
    }
}

struct ChipButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.ink.opacity(isEnabled ? 0.85 : 0.35))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(.ink.opacity(configuration.isPressed ? 0.22 : 0.12), in: .capsule)
            .contentShape(.capsule)
    }
}
