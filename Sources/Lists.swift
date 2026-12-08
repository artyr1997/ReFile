import AppKit

// A list: its rows' names (the one chosen underlined), and, when it is a table, more columns beside them
// (a file's size and date; a song's artist and time; a station's country and kind). A click chooses, a
// double click opens, a right click asks for the actions.

struct Line {
    var cells: [String]
    /// what plays now: a dot before its name
    var dot = false
    /// ◆ after the name (a station kept)
    var mark: String? = nil
    /// how strong the name is (genres not chosen are fainter)
    var alpha: CGFloat = 1
    /// the tag it bears: its dashes before the name
    var tag: String? = nil
}

struct Column {
    var width: CGFloat? = nil   // nil: the rest
    var share: CGFloat = 1      // of the rest, for the ones without a width
    var size: CGFloat = 16
    var alpha: CGFloat = 1
    var align: NSTextAlignment = .left
}

final class ListView: Flipped {
    let scroll = FadeScroll()
    private let doc = ListDoc()

    var lines: [Line] = [] { didSet { relayout() } }
    var selected: Int? { didSet { doc.needsDisplay = true; needsDisplay = true } }
    /// the chosen one underlined (only in the column the keys move in)
    var underline = true { didSet { doc.needsDisplay = true } }
    var columns: [Column] = [Column()] { didSet { doc.needsDisplay = true } }
    var gap: CGFloat = 22 { didSet { relayout() } }
    var columnGap: CGFloat = 24
    var empty = "" { didSet { doc.needsDisplay = true } }
    var dim: CGFloat = 1 { didSet { alphaValue = dim } }
    /// a short window: the names one after another across, row under row; a table's other columns (the
    /// chosen one's) on a line under them
    var across = false { didSet { if across != oldValue { needsLayout = true; needsDisplay = true } } }
    private let acrossW: CGFloat = 200
    private let acrossGap: CGFloat = 16
    /// the line under the names, for the chosen one's other columns
    private var detailH: CGFloat { across && columns.count > 1 ? 30 : 0 }

    var onSelect: ((Int) -> Void)?
    var onOpen: ((Int) -> Void)?
    var onMenu: ((Int) -> Void)?

    let rowH: CGFloat = 19.2
    var pad: NSSize { NSSize(width: 9.6 + gutter, height: 6.4) }
    /// room before the names for a tag's dashes: the list reaches that much further left than it is placed,
    /// so the names stand where they would without it
    var gutter: CGFloat = 0
    /// how much further right than placed the names stand
    var inset: CGFloat = 0
    /// a list of files and folders: room for their tags
    static func tagged() -> ListView { let l = ListView(); l.gutter = 32; l.inset = 16; return l }
    override var frame: NSRect {
        get { super.frame }
        // the names a little further in than placed, the tags' dashes clear of the window's edge in a small one
        set { super.frame = NSRect(x: newValue.minX - gutter + inset, y: newValue.minY, width: max(0, newValue.width + gutter - inset), height: newValue.height) }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        doc.list = self
        scroll.documentView = doc
        addSubview(scroll)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        scroll.frame = NSRect(x: 0, y: 0, width: bounds.width, height: max(0, bounds.height - detailH))
        relayout()
    }

    /// across: how many names to a row, and how wide each
    private var perRow: Int { max(1, Int((scroll.contentSize.width - pad.width * 2 + columnGap) / (acrossW + columnGap))) }
    private var cellW: CGFloat {
        let k = CGFloat(perRow)
        return max(0, (scroll.contentSize.width - pad.width * 2 - (k - 1) * columnGap) / k)
    }

    private func relayout() {
        let n = CGFloat(across ? (lines.count + perRow - 1) / perRow : lines.count)
        let step = across ? acrossGap : gap
        let h = pad.height * 2 + n * rowH + max(0, n - 1) * step
        doc.frame = NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: max(h, scroll.contentSize.height))
        doc.needsDisplay = true
        scroll.update()
    }

    func rect(_ i: Int) -> NSRect {
        if across {
            let k = perRow, w = cellW
            return NSRect(x: pad.width + CGFloat(i % k) * (w + columnGap), y: pad.height + CGFloat(i / k) * (rowH + acrossGap), width: w, height: rowH)
        }
        return NSRect(x: pad.width, y: pad.height + CGFloat(i) * (rowH + gap), width: max(0, doc.bounds.width - pad.width * 2), height: rowH)
    }

    func row(at p: NSPoint) -> Int? {
        if across {
            let r = Int(floor((p.y - pad.height + acrossGap / 2) / (rowH + acrossGap)))
            let c = Int(floor((p.x - pad.width + columnGap / 2) / (cellW + columnGap)))
            guard r >= 0, c >= 0, c < perRow else { return nil }
            let i = r * perRow + c
            return i < lines.count ? i : nil
        }
        let i = Int((p.y - pad.height + gap / 2) / (rowH + gap))
        return i >= 0 && i < lines.count ? i : nil
    }

    /// across: the chosen one's other columns (a file's size and date), on the line under the names
    override func draw(_ dirtyRect: NSRect) {
        guard detailH > 0, let i = selected, i < lines.count else { return }
        let rest = lines[i].cells.dropFirst().filter { !$0.isEmpty }
        guard !rest.isEmpty else { return }
        let s = attributed(rest.joined(separator: "   ·   "), Fonts.words(14), NSColor(white: 1, alpha: 0.8 * 0.6))
        s.draw(at: NSPoint(x: pad.width, y: bounds.height - detailH + (detailH - s.size().height) / 2))
    }

    /// the row chosen kept in sight, clear of the faded edges
    func reveal(_ i: Int?) {
        guard let i, i < lines.count else { return }
        doc.scrollToVisible(rect(i).insetBy(dx: 0, dy: -FadeScroll.fade))
        scroll.update()
    }

    /// the columns' places in a row `width` wide
    func places(_ width: CGFloat) -> [(x: CGFloat, w: CGFloat)] {
        let fixed = columns.compactMap(\.width).reduce(0, +)
        let shares = columns.filter { $0.width == nil }.map(\.share).reduce(0, +)
        let rest = max(0, width - fixed - columnGap * CGFloat(columns.count - 1))
        var x: CGFloat = 0
        return columns.map { c in
            let w = c.width ?? rest * c.share / max(shares, 1)
            defer { x += w + columnGap }
            return (x, w)
        }
    }

    func drawRows(_ dirty: NSRect) {
        if lines.isEmpty {
            attributed(empty, Fonts.words(16), NSColor(white: 1, alpha: 0.6 * 0.45)).draw(at: NSPoint(x: pad.width, y: pad.height))
            return
        }
        let p = NSMutableParagraphStyle()
        p.lineBreakMode = .byTruncatingTail
        for (i, line) in lines.enumerated() {
            let r = rect(i)
            guard r.intersects(dirty.insetBy(dx: 0, dy: -30)) else { continue }
            let at = across ? [(x: CGFloat(0), w: r.width)] : places(r.width)
            for (c, text) in line.cells.enumerated() where c < (across ? 1 : columns.count) {
                let col = columns[c]
                var x = r.minX + at[c].x
                var w = at[c].w
                var attrs: [NSAttributedString.Key: Any] = [.font: Fonts.words(col.size), .foregroundColor: NSColor(white: 1, alpha: 0.8 * col.alpha * (c == 0 ? line.alpha : 1))]
                let style = p.mutableCopy() as! NSMutableParagraphStyle
                style.alignment = col.align
                attrs[.paragraphStyle] = style
                if c == 0 {
                    if line.dot {
                        Ink.text.setFill()
                        NSBezierPath(ovalIn: NSRect(x: x, y: r.minY + 7, width: 7, height: 7)).fill()
                        x += 11
                        w -= 11
                    }
                    if let tag = line.tag {
                        // in the margin before the name, the name where it stands
                        Kept.drawMorse(tag, mid: NSPoint(x: x - 20, y: r.minY + 10.5), width: 20, thick: 2,
                                       color: NSColor(white: 1, alpha: 0.8 * 0.55 * line.alpha))
                    }
                    if i == selected && underline {
                        attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                        attrs[.underlineColor] = Ink.text
                    }
                    var markW: CGFloat = 0
                    if let mark = line.mark {
                        let m = attributed(mark, Fonts.words(9), NSColor(white: 1, alpha: 0.8 * 0.55))
                        markW = m.size().width + 8
                        let nameW = min(w - markW, NSAttributedString(string: text, attributes: attrs).size().width)
                        m.draw(at: NSPoint(x: x + nameW + 8, y: r.minY + 5))
                    }
                    NSAttributedString(string: text, attributes: attrs).draw(with: NSRect(x: x, y: r.minY, width: max(0, w - markW), height: r.height + 4),
                                                                         options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
                } else {
                    let s = NSAttributedString(string: text, attributes: attrs)
                    let dy = (16 - col.size) * 0.8
                    s.draw(with: NSRect(x: x, y: r.minY + dy, width: w, height: r.height + 4), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
                }
            }
        }
    }

    func clicked(_ e: NSEvent, in view: NSView) {
        guard let i = row(at: view.convert(e.locationInWindow, from: nil)) else { return }
        if e.type == .rightMouseDown { return onMenu?(i) ?? () }
        if e.clickCount == 2 { onOpen?(i) } else { onSelect?(i) }
    }
}

private final class ListDoc: Flipped {
    weak var list: ListView?
    override func draw(_ dirtyRect: NSRect) { list?.drawRows(dirtyRect) }
    override func mouseDown(with event: NSEvent) { list?.clicked(event, in: self) }
    override func rightMouseDown(with event: NSEvent) { list?.clicked(event, in: self) }
}
