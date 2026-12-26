import AppKit

extension NSMenu {
    /// Adds an item under a name that stays the same when the menu is built again.
    func add(_ item: NSMenuItem, _ id: String) {
        item.identifier = NSUserInterfaceItemIdentifier(id)
        addItem(item)
    }

    /// Makes this menu look like `fresh`, changing the items it already has instead of
    /// replacing them. Replacing would close an open submenu.
    func update(from fresh: NSMenu) {
        let new = fresh.items
        fresh.removeAllItems()
        for (i, item) in new.enumerated() {
            guard let at = items.indices.first(where: { $0 >= i && items[$0].identifier == item.identifier }) else {
                insertItem(item, at: i)
                continue
            }
            for _ in i..<at { removeItem(at: i) }
            items[i].copyContent(from: item)
        }
        while items.count > new.count { removeItem(at: items.count - 1) }
    }
}

private extension NSMenuItem {
    func copyContent(from new: NSMenuItem) {
        // Any change makes an open menu lay itself out again and drop its highlight,
        // so leave alone what is already right.
        if title != new.title { title = new.title }
        if toolTip != new.toolTip { toolTip = new.toolTip }
        if state != new.state { state = new.state }
        if isEnabled != new.isEnabled { isEnabled = new.isEnabled }
        if let submenu, let fresh = new.submenu { submenu.update(from: fresh) }
        if let bar = view as? UsageBarView, let fresh = new.view as? UsageBarView { bar.update(from: fresh) }
        view?.needsDisplay = true
    }
}
