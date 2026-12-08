import AppKit
import SceneKit

/// Transparent SceneKit view that handles drag, click, double-click and right-click.
final class CompanionView: SCNView {
    weak var character: Character?
    var contextMenu: NSMenu?
    var onDragEnded: (() -> Void)?

    private var dragStart = NSPoint.zero
    private var windowStart = NSPoint.zero
    private var lastMouse = NSPoint.zero
    private var dragged = false
    private(set) var isDragging = false

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        dragStart = NSEvent.mouseLocation
        lastMouse = dragStart
        windowStart = window?.frame.origin ?? .zero
        dragged = false
        isDragging = true
    }

    override func mouseDragged(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        let dx = p.x - dragStart.x, dy = p.y - dragStart.y
        if !dragged {
            if hypot(dx, dy) < 3 { return }
            dragged = true
            character?.beginDrag()
        }
        window?.setFrameOrigin(NSPoint(x: windowStart.x + dx, y: windowStart.y + dy))
        character?.dragMoved(dx: p.x - lastMouse.x)
        lastMouse = p
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        if dragged {
            character?.endDrag()
            onDragEnded?()
        } else if event.clickCount >= 2 {
            character?.spin()
        } else {
            character?.poke()
        }
        dragged = false
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu = contextMenu { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }

    /// True when the given screen point is over Bao (so clicks elsewhere pass through to apps below).
    func isOverCharacter(screenPoint: NSPoint) -> Bool {
        guard let window, let character else { return false }
        let inWindow = window.convertPoint(fromScreen: screenPoint)
        let p = convert(inWindow, from: nil)
        guard bounds.contains(p) else { return false }
        let hits = hitTest(p, options: [
            .rootNode: character.root,
            .boundingBoxOnly: true,
            .searchMode: SCNHitTestSearchMode.any.rawValue,
        ])
        return !hits.isEmpty
    }
}

/// Borderless panel that may sit partly off-screen (needed for edge clinging).
final class BaoPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}
