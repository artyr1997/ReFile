import AppKit

// Favourite folders (FAVO, F) and tags (TAGS, T): a file or a folder marked with one of ReNote's four shapes,
// Feel a diamond, Body a square, Mind a pentagon, Soul a circle. Kept between launches, the same in every
// window. The favourites run down one side of FILE's window, the four shapes down the other.

enum Kept {
    static let changed = Notification.Name("ReFile.kept")
    /// the four shapes, in ReNote's order, and their names
    static let shapes = ["water", "earth", "fire", "air"]
    static let names = ["water": "FEEL", "earth": "BODY", "fire": "MIND", "air": "SOUL"]

    static var favourites: [String] {
        get { Saved.json("favourites") as? [String] ?? [] }
        set { Saved.setJSON("favourites", newValue); NotificationCenter.default.post(name: changed, object: nil) }
    }

    /// each tagged path's shape
    static var tags: [String: String] {
        get { Saved.json("tags") as? [String: String] ?? [:] }
        set { Saved.setJSON("tags", newValue); NotificationCenter.default.post(name: changed, object: nil) }
    }

    static func isFavourite(_ path: String) -> Bool { favourites.contains(path) }

    static func toggleFavourite(_ path: String) {
        var f = favourites
        if let i = f.firstIndex(of: path) { f.remove(at: i) } else { f.append(path) }
        favourites = f
    }

    static func tag(of path: String) -> String? { tags[path] }

    /// a shape on it, or none (nil)
    static func setTag(_ path: String, _ shape: String?) {
        var t = tags
        t[path] = shape
        tags = t
    }

    /// what bears that shape and is still there, folders first, by name
    static func tagged(_ shape: String) -> [Entry] {
        tags.filter { $0.value == shape }.keys.compactMap { Files.entry($0) }.sorted(by: Files.natural)
    }

    /// the favourites still there
    static func favouriteEntries() -> [Entry] { favourites.compactMap { Files.entry($0) }.filter(\.isDir) }
}

/// A side column of FILE's window, as ReSurf's tabs: a dash for each folder or file (its name when pointed
/// at), the one open long and strong; the tags' column only the shapes.
final class SideColumn: Flipped, HintShaped {
    enum Row {
        case shape(String, on: Bool)
        case dash(path: String, title: String, on: Bool)
    }

    let scroll = FadeScroll()
    private let doc = SideDoc()
    var rows: [Row] = [] { didSet { relayout() } }
    var pickPath: ((String) -> Void)?
    var pickShape: ((String) -> Void)?
    var hover: Int? { didSet { if hover != oldValue { doc.needsDisplay = true } } }

    static let dashH: CGFloat = 16
    static let shapeH: CGFloat = 34

    override init(frame: NSRect) {
        super.init(frame: frame)
        doc.list = self
        scroll.documentView = doc
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        scroll.frame = bounds
        relayout()
    }

    private func height(_ r: Row) -> CGFloat {
        if case .shape = r { return Self.shapeH }
        return Self.dashH
    }

    private var total: CGFloat { rows.reduce(0) { $0 + height($1) } }

    private func relayout() {
        doc.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(total + 24, scroll.contentSize.height))
        doc.removeAllToolTips()
        for (i, row) in rows.enumerated() {
            switch row {
            case .shape(let s, _): doc.addToolTip(rect(i), owner: (Kept.names[s] ?? s) as NSString, userData: nil)
            case .dash(_, let title, _): doc.addToolTip(rect(i), owner: title as NSString, userData: nil)
            }
        }
        doc.needsDisplay = true
        scroll.update()
    }

    /// the rows in the middle of the column
    private var top: CGFloat { max(12, (doc.bounds.height - total) / 2) }

    func rect(_ i: Int) -> NSRect {
        var y = top
        for k in 0..<i { y += height(rows[k]) }
        return NSRect(x: 0, y: y, width: doc.bounds.width, height: height(rows[i]))
    }

    func index(_ p: NSPoint) -> Int? { rows.indices.first { rect($0).contains(p) } }

    /// the rows, for the hints' frame
    var hintRect: NSRect {
        guard !rows.isEmpty else { return .zero }
        let r = convert(rect(0).union(rect(rows.count - 1)), from: doc).intersection(bounds)
        return NSRect(x: r.midX - 14, y: r.minY, width: 28, height: r.height)
    }

    func draw() {
        for (i, row) in rows.enumerated() {
            let r = rect(i)
            switch row {
            case .shape(let s, let on):
                let side: CGFloat = 12
                let box = NSRect(x: r.midX - side / 2, y: r.midY - side / 2, width: side, height: side)
                let alpha: CGFloat = on ? 0.6 : hover == i ? 0.5 : 0.32
                Shape.draw(s, in: box, stroke: 1.2, filled: on, color: NSColor(white: 1, alpha: alpha))
            case .dash(_, _, let on):
                let w: CGFloat = on ? 20 : hover == i ? 14 : 10
                let alpha: CGFloat = on ? 0.5 : hover == i ? 0.4 : 0.25
                NSColor(white: 1, alpha: alpha).setFill()
                NSBezierPath(roundedRect: NSRect(x: r.midX - w / 2, y: r.midY - 1, width: w, height: 2), xRadius: 1, yRadius: 1).fill()
            }
        }
    }

    func picked(_ i: Int) {
        switch rows[i] {
        case .shape(let s, _): pickShape?(s)
        case .dash(let path, _, _): pickPath?(path)
        }
    }
}

private final class SideDoc: Flipped {
    weak var list: SideColumn?
    private var area: NSTrackingArea?

    override func draw(_ dirtyRect: NSRect) { list?.draw() }

    override func updateTrackingAreas() {
        if let area { removeTrackingArea(area) }
        area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area!)
    }

    override func mouseMoved(with event: NSEvent) { list?.hover = list?.index(convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { list?.hover = nil }
    override func mouseDown(with event: NSEvent) {
        guard let list, let i = list.index(convert(event.locationInWindow, from: nil)) else { return }
        list.picked(i)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// TAGS' popup: the four shapes in a row, their names under them; the one it bears filled. A click (or 1…4)
/// puts that one on, the same again takes it off (⌫ too).
final class ShapePicker: Flipped {
    var chosen: String? { didSet { needsDisplay = true } }
    var onPick: ((String) -> Void)?
    private var hover: Int? { didSet { needsDisplay = true } }
    private let cell: CGFloat = 84, side: CGFloat = 30

    init(chosen: String?) {
        self.chosen = chosen
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: cell * CGFloat(Kept.shapes.count)).isActive = true
        heightAnchor.constraint(equalToConstant: side + 40).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        for (i, s) in Kept.shapes.enumerated() {
            let cx = (CGFloat(i) + 0.5) * cell
            let on = chosen == s
            let alpha: CGFloat = on ? 0.9 : hover == i ? 0.7 : 0.45
            Shape.draw(s, in: NSRect(x: cx - side / 2, y: 4, width: side, height: side), stroke: 1.5, filled: false,
                       color: NSColor(white: 1, alpha: alpha))
            if on {
                Shape.draw(s, in: NSRect(x: cx - 5, y: 4 + side / 2 - 5, width: 10, height: 10), stroke: 1, filled: true,
                           color: NSColor(white: 1, alpha: 0.7))
            }
            let name = NSAttributedString(string: t(Kept.names[s] ?? ""), attributes: [
                .font: Fonts.buttons(11), .foregroundColor: NSColor(white: 1, alpha: alpha * 0.8), .kern: 2.2])
            let size = name.size()
            name.draw(at: NSPoint(x: cx - size.width / 2, y: side + 16))
        }
    }

    private func index(_ e: NSEvent) -> Int? {
        let p = convert(e.locationInWindow, from: nil)
        let i = Int(p.x / cell)
        return i >= 0 && i < Kept.shapes.count ? i : nil
    }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) { hover = index(event) }
    override func mouseExited(with event: NSEvent) { hover = nil }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { if let i = index(event) { onPick?(Kept.shapes[i]) } }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}
