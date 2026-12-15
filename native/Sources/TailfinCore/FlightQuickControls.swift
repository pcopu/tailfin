/// Visible native counterparts of the original closed-menu viewport actions.
public enum FlightQuickControls {
    public enum Action: String, CaseIterable, Sendable { case photo, flash, album, hud, fullscreen, menu, resume }
    public static func visible(open: Bool, clean: Bool, album: Bool, flash: Bool, paused: Bool) -> [Action] {
        guard !open, !clean else { return [] }
        var row: [Action] = []
        if album {
            row.append(.photo)
            if flash { row.append(.flash) }
            row.append(.album)
        }
        row += [.hud,.fullscreen,.menu]
        if paused { row.append(.resume) }
        return row
    }
}
