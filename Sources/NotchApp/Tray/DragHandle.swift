import AppKit
import SwiftUI

enum OwnDrag { case began, moved, ended }

extension EnvironmentValues {
    private struct OwnDragKey: EnvironmentKey {
        static let defaultValue: @MainActor (OwnDrag) -> Void = { _ in }
    }
    /// Told about files being dragged out of the island.
    var onOwnDrag: @MainActor (OwnDrag) -> Void {
        get { self[OwnDragKey.self] }
        set { self[OwnDragKey.self] = newValue }
    }
}

/// Invisible area from which files can be dragged to other apps. Always as a copy, so the originals stay where they are.
struct DragHandle: NSViewRepresentable {
    let files: [(url: URL, image: NSImage)]
    var onDoubleClick: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> DragHandleView { DragHandleView() }

    func updateNSView(_ view: DragHandleView, context: Context) {
        view.handle = self
        view.onOwnDrag = context.environment.onOwnDrag
    }
}

final class DragHandleView: NSView {
    var handle = DragHandle(files: [])
    var onOwnDrag: @MainActor (OwnDrag) -> Void = { _ in }
    private var press: NSEvent?

    init() {
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { handle.onHover(true) }
    override func mouseExited(with event: NSEvent) { handle.onHover(false) }

    override func mouseDown(with event: NSEvent) {
        press = event
        if event.clickCount == 2 { handle.onDoubleClick() }
    }

    override func mouseUp(with event: NSEvent) { press = nil }

    override func mouseDragged(with event: NSEvent) {
        guard let press, !handle.files.isEmpty,
              hypot(event.locationInWindow.x - press.locationInWindow.x, event.locationInWindow.y - press.locationInWindow.y) > 4
        else { return }
        self.press = nil
        let centre = convert(press.locationInWindow, from: nil)
        let items = handle.files.enumerated().map { index, file in
            let item = NSDraggingItem(pasteboardWriter: file.url as NSURL)
            let scale = 48 / max(file.image.size.width, file.image.size.height, 1)
            let size = CGSize(width: file.image.size.width * scale, height: file.image.size.height * scale)
            let shift = CGFloat(min(index, 4)) * 4
            item.setDraggingFrame(CGRect(x: centre.x - size.width / 2 + shift, y: centre.y - size.height / 2 - shift,
                                         width: size.width, height: size.height), contents: file.image)
            return item
        }
        let source = DragSource(onOwnDrag: onOwnDrag)
        DragSource.current = source
        beginDraggingSession(with: items, event: press, source: source)
    }
}

/// Outlives the view, which goes away when the island closes during the drag.
final class DragSource: NSObject, NSDraggingSource {
    @MainActor static var current: DragSource?
    private let onOwnDrag: @MainActor (OwnDrag) -> Void

    init(onOwnDrag: @escaping @MainActor (OwnDrag) -> Void) { self.onOwnDrag = onOwnDrag }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .generic, .link] : []
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) { onOwnDrag(.began) }
    func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) { onOwnDrag(.moved) }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onOwnDrag(.ended)
        Self.current = nil
    }
}
