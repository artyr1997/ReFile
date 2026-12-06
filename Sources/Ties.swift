import AppKit

/// ReFile's Monolith: two windows joined become one page, a folder beside the file it shows. The window
/// showing a file (a picture, a text, a book, a film, the music) keeps it; the other turns into that file's
/// folder, the file chosen there. A file chosen in the list (a click, the arrows, Enter) is shown beside it in
/// its place; the one beside stepping on (the next picture, book, film or song), the list's choice follows.
/// Both without their side buttons and columns. Apart again, each is a window of its own.
enum Ties {
    enum Role { case list, show }

    private static var roles: [ObjectIdentifier: Role] = [:]
    private static var all: [FileWindow] { NSApp.windows.compactMap { $0 as? FileWindow } }

    static func role(of v: FileView) -> Role? { roles[ObjectIdentifier(v)] }
    static func partner(of v: FileView) -> FileView? { (Monolith.partner(of: v.window) as? FileWindow)?.main }

    static func start() {
        NotificationCenter.default.addObserver(forName: Monolith.changed, object: nil, queue: .main) { _ in update() }
        // the music on to another song: the list beside the player follows
        NotificationCenter.default.addObserver(forName: Music.changed, object: nil, queue: .main) { _ in
            for w in all where role(of: w.main) == .show && w.main.mode == .play { shown(w.main) }
        }
    }

    private static func update() {
        for w in all where !Monolith.joined(w) { roles[ObjectIdentifier(w.main)] = nil }
        for w in all where Monolith.leads(w) {
            guard let o = Monolith.partner(of: w) as? FileWindow, role(of: w.main) == nil || role(of: o.main) == nil else { continue }
            tie(w.main, o.main)
        }
        for w in all { w.main.joined = Monolith.joined(w) }
    }

    /// `a` the first (left, or on top): the list, unless only `a` shows a file
    private static func tie(_ a: FileView, _ b: FileView) {
        let (list, show) = a.shownPath != nil && b.shownPath == nil ? (b, a) : (a, b)
        roles[ObjectIdentifier(list)] = .list
        roles[ObjectIdentifier(show)] = .show
        if list.shownPath != nil { list.closeShown() }
        if let path = show.shownPath {
            list.follow(path)
        } else if let e = list.current, !e.isDir {
            show.showBeside(e)
        }
    }

    /// a file chosen in the list: shown beside it
    static func chosen(_ list: FileView) {
        guard role(of: list) == .list, let e = list.current, !e.isDir, let show = partner(of: list) else { return }
        show.showBeside(e)
    }

    /// a file opened in the list (Enter, a double click): shown beside it, not in a window of its own
    static func opened(_ list: FileView, _ e: Entry) -> Bool {
        guard role(of: list) == .list, !e.isDir, let show = partner(of: list) else { return false }
        show.showBeside(e)
        return true
    }

    /// the file shown stepped on to another: the list's choice follows
    static func shown(_ show: FileView) {
        guard role(of: show) == .show, let path = show.shownPath, let list = partner(of: show) else { return }
        list.follow(path)
    }
}
