import AppKit

// Favourite folders (FAVO, F) and tags (TAGS, T): a file or a folder marked with one of five tags, each a
// dash as the favourites' are, cut as Morse is: · —, — ·, — · —, · — ·, — —. Kept between
// launches, the same in every window. The favourites run down one side of FILE's window, the tags the other.

enum Kept {
    static let changed = Notification.Name("ReFile.kept")
    /// the five tags (the first four kept as they were named, for those already tagged), in the order kept
    /// (⌘⇧↑ / ⌘⇧↓ while one's files are listed moves it)
    private static let named = ["water", "earth", "fire", "air", "five"]
    /// read once, then kept in memory (each row of a list asks)
    private static var shapesKept: [String]?
    static var shapes: [String] {
        if let shapesKept { return shapesKept }
        let kept = (Saved.json("tagOrder") as? [String] ?? []).filter { named.contains($0) }
        let all = kept + named.filter { !kept.contains($0) }
        shapesKept = all
        return all
    }

    /// a tag traded with the one above (-1) or below (1) it; false if it is at the end
    @discardableResult static func moveTag(_ shape: String, _ d: Int) -> Bool {
        var all = shapes
        guard let at = all.firstIndex(of: shape), all.indices.contains(at + d) else { return false }
        all.swapAt(at, at + d)
        shapesKept = all
        Saved.setJSON("tagOrder", all)
        NotificationCenter.default.post(name: changed, object: nil)
        return true
    }
    /// each tag's marks: true a dash, false a dot
    static let morse: [String: [Bool]] = [
        "water": [false, true], "earth": [true, false], "fire": [true, false, true],
        "air": [false, true, false], "five": [true, true],
    ]
    /// a tag written out (the title while its files are listed)
    static func written(_ tag: String) -> String { (morse[tag] ?? []).map { $0 ? "—" : "·" }.joined(separator: " ") }

    /// a tag drawn: its dots and dashes filling `width` on the line through `mid`, `thick` high
    static func drawMorse(_ tag: String, mid: NSPoint, width: CGFloat, thick: CGFloat, color: NSColor) {
        let marks = morse[tag] ?? []
        guard !marks.isEmpty else { return }
        let gap = thick
        let dots = CGFloat(marks.filter { !$0 }.count), dashes = CGFloat(marks.filter { $0 }.count)
        let dash = dashes > 0 ? (width - dots * thick - gap * CGFloat(marks.count - 1)) / dashes : 0
        var x = mid.x - width / 2
        color.setFill()
        for m in marks {
            let w = m ? dash : thick
            NSBezierPath(roundedRect: NSRect(x: x, y: mid.y - thick / 2, width: w, height: thick), xRadius: thick / 2, yRadius: thick / 2).fill()
            x += w + gap
        }
    }

    static var favourites: [String] {
        get { Saved.json("favourites") as? [String] ?? [] }
        set { Saved.setJSON("favourites", newValue); NotificationCenter.default.post(name: changed, object: nil) }
    }

    /// each tagged path's shape
    /// read once, then kept in memory (each row of a list asks)
    private static var tagsKept: [String: String]?
    static var tags: [String: String] {
        get {
            if let tagsKept { return tagsKept }
            let t = Saved.json("tags") as? [String: String] ?? [:]
            tagsKept = t
            return t
        }
        set { tagsKept = newValue; Saved.setJSON("tags", newValue); NotificationCenter.default.post(name: changed, object: nil) }
    }

    static func isFavourite(_ path: String) -> Bool { favourites.contains(path) }

    static func toggleFavourite(_ path: String) {
        var f = favourites
        if let i = f.firstIndex(of: path) { f.remove(at: i) } else { f.append(path) }
        favourites = f
    }

    /// a favourite traded with the one shown above (-1) or below (1) it; false if it is at the end, or none
    @discardableResult static func moveFavourite(_ path: String, _ d: Int) -> Bool {
        var f = favourites
        let shown = favouriteEntries().map(\.path)
        guard let at = shown.firstIndex(of: path), shown.indices.contains(at + d),
              let a = f.firstIndex(of: path), let b = f.firstIndex(of: shown[at + d]) else { return false }
        f.swapAt(a, b)
        favourites = f
        return true
    }

    static func tag(of path: String) -> String? { tags[path].flatMap { shapes.contains($0) ? $0 : nil } }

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
/// at), the one open long and strong; the tags' column the five tags, as dashes cut as Morse is.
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

    override init(frame: NSRect) {
        super.init(frame: frame)
        doc.list = self
        scroll.documentView = doc
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        relayout()
    }

    private func height(_ r: Row) -> CGFloat {
        Self.dashH
    }

    private var total: CGFloat { rows.reduce(0) { $0 + height($1) } }

    private func relayout() {
        // many: only the middle half of the column shown, the dashes beyond it fading out, the one marked kept in
        // its middle
        let shown = min(total + 24, bounds.height * 0.5)
        scroll.frame = NSRect(x: 0, y: (bounds.height - shown) / 2, width: bounds.width, height: shown)
        doc.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(total + 24, scroll.contentSize.height))
        doc.removeAllToolTips()
        for (i, row) in rows.enumerated() {
            switch row {
            case .shape(let s, _): doc.addToolTip(rect(i), owner: Kept.written(s) as NSString, userData: nil)
            case .dash(_, let title, _): doc.addToolTip(rect(i), owner: title as NSString, userData: nil)
            }
        }
        doc.needsDisplay = true
        scroll.update()
        let on = rows.firstIndex { if case .dash(_, _, true) = $0 { return true }; if case .shape(_, true) = $0 { return true }; return false }
        if on != followed || bounds.size != followedIn {
            followed = on
            followedIn = bounds.size
            if let on { reveal(on) }
        }
    }

    /// the one marked last brought to the middle: the wheel moves the column freely till another is marked
    private var followed: Int?
    private var followedIn = NSSize.zero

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
        let r = convert(rect(0).union(rect(rows.count - 1)), from: doc).intersection(scroll.frame)
        return NSRect(x: r.midX - 14, y: r.minY, width: 28, height: r.height)
    }

    func draw() {
        for (i, row) in rows.enumerated() {
            let r = rect(i)
            switch row {
            case .shape(let s, let on):
                // as wide as an open favourite's dash; the one listed strong, as it is
                let alpha: CGFloat = on ? 0.5 : hover == i ? 0.4 : 0.25
                Kept.drawMorse(s, mid: NSPoint(x: r.midX, y: r.midY), width: 20, thick: 2, color: NSColor(white: 1, alpha: alpha))
            case .dash(_, _, let on):
                let w: CGFloat = on ? 20 : hover == i ? 14 : 10
                let alpha: CGFloat = on ? 0.5 : hover == i ? 0.4 : 0.25
                NSColor(white: 1, alpha: alpha).setFill()
                NSBezierPath(roundedRect: NSRect(x: r.midX - w / 2, y: r.midY - 1, width: w, height: 2), xRadius: 1, yRadius: 1).fill()
            }
        }
    }

    /// a row brought to the middle of the part shown
    func reveal(_ i: Int) {
        guard rows.indices.contains(i) else { return }
        let most = max(0, doc.frame.height - scroll.contentSize.height)
        let y = min(max(0, rect(i).midY - scroll.contentSize.height / 2), most)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
        scroll.reflectScrolledClipView(scroll.contentView)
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

/// TAGS' popup: the five tags in a row, the one it bears strong. A click (or 1…5) puts that one on, the same
/// again takes it off (⌫ too).
final class ShapePicker: Flipped {
    var chosen: String? { didSet { needsDisplay = true } }
    var onPick: ((String) -> Void)?
    private var hover: Int? { didSet { needsDisplay = true } }
    private let cell: CGFloat = 72, side: CGFloat = 40

    init(chosen: String?) {
        self.chosen = chosen
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: cell * CGFloat(Kept.shapes.count)).isActive = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        for (i, s) in Kept.shapes.enumerated() {
            let alpha: CGFloat = chosen == s ? 0.9 : hover == i ? 0.65 : 0.35
            Kept.drawMorse(s, mid: NSPoint(x: (CGFloat(i) + 0.5) * cell, y: bounds.midY), width: side, thick: 3,
                           color: NSColor(white: 1, alpha: alpha))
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
