import Foundation

/// The palettes and themes kept in the app, apart from any map (GLOSSARY.md,
/// "Kütüphane"). Mindy's own theme is always in it. A palette is kept once: every theme
/// here that uses a palette holds the library's copy of it.
public struct StyleLibrary: Equatable, Sendable {
    public private(set) var themes: [Theme]
    public private(set) var palettes: [Palette]

    public init() {
        self.init(themes: [.mindy], palettes: Theme.mindy.palette.map { [$0] } ?? [])
    }

    init(themes: [Theme], palettes: [Palette]) {
        self.themes = themes
        self.palettes = palettes
    }

    public func theme(_ id: ThemeID) -> Theme? {
        themes.first { $0.id == id }
    }

    /// Adds the theme, or puts it in place of the one with its id. Its palette is saved
    /// with it.
    public mutating func save(_ theme: Theme) {
        if let index = themes.firstIndex(where: { $0.id == theme.id }) {
            themes[index] = theme
        } else {
            themes.append(theme)
        }
        if let palette = theme.palette {
            save(palette)
        }
    }

    /// Adds the palette, or puts it in place of the one with its id, and every theme here
    /// whose palette has its id takes the new copy.
    public mutating func save(_ palette: Palette) {
        if let index = palettes.firstIndex(where: { $0.id == palette.id }) {
            palettes[index] = palette
        } else {
            palettes.append(palette)
        }
        for index in themes.indices where themes[index].palette?.id == palette.id {
            themes[index].palette = palette
        }
    }

    /// Mindy's own theme is not deleted. Maps keep their copy of a deleted theme.
    public mutating func deleteTheme(_ id: ThemeID) {
        guard id != Theme.mindy.id else { return }
        themes.removeAll { $0.id == id }
    }

    /// Themes keep their copy of a deleted palette.
    public mutating func deletePalette(_ id: PaletteID) {
        palettes.removeAll { $0.id == id }
    }

    /// For each theme the map uses whose copy here differs from the map's, palette
    /// included, the copy here. A theme that is not here is not a change.
    public func changes(for map: MindMap) -> [Theme] {
        map.themes.values
            .compactMap { copy in theme(copy.id).flatMap { $0 == copy ? nil : $0 } }
            .sorted { $0.id.value < $1.id.value }
    }
}
