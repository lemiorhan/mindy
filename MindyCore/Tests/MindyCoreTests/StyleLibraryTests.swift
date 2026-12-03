import Foundation
import Testing
@testable import MindyCore

private let red = RGBAColor(red: 1, green: 0, blue: 0)
private let blue = RGBAColor(red: 0, green: 0, blue: 1)
private let warm = Palette(id: PaletteID("warm"), name: "Warm", colors: [red])
private let cold = Palette(id: PaletteID("cold"), name: "Cold", colors: [blue])

private func theme(_ id: String, _ palette: Palette?) -> Theme {
    var theme = flowTheme(id, palette: palette, subColorFlows: true)
    theme.name = id.capitalized
    return theme
}

@Suite("Style library")
struct StyleLibraryTests {
    @Test func mindysOwnThemeIsAlwaysInTheLibrary() throws {
        var library = StyleLibrary()
        #expect(library.themes == [.mindy])
        library.deleteTheme(Theme.mindy.id)
        #expect(library.themes == [.mindy])
        let withoutMindy = try StyleLibrary(json: Data(#"{"version": 1, "themes": [], "palettes": []}"#.utf8))
        #expect(withoutMindy.themes == [.mindy])
    }

    @Test func savingAPaletteGivesItToEveryThemeInTheLibraryThatUsesAPaletteWithItsID() {
        var library = StyleLibrary()
        library.save(theme("a", warm))
        library.save(theme("b", warm))
        library.save(theme("c", cold))
        var warmer = warm
        warmer.colors = [red, blue]
        library.save(warmer)
        #expect(library.themes.map { $0.palette?.colors } == [Theme.mindy.palette?.colors, [red, blue], [red, blue], [blue]])
        #expect(library.palettes.map(\.id.value) == ["mindy", "warm", "cold"])
        #expect(library.palettes[1] == warmer)
    }

    @Test func savingAThemeSavesItsPaletteAndPutsItInPlaceOfTheThemeWithItsID() {
        var library = StyleLibrary()
        library.save(theme("a", warm))
        var renamed = theme("a", cold)
        renamed.name = "Renamed"
        library.save(renamed)
        #expect(library.themes == [.mindy, renamed])
        #expect(library.palettes.map(\.id.value) == ["mindy", "warm", "cold"])
    }

    /// The map's copy of "a" has the old warm palette. The map has no copy of "b", and
    /// the library none of "c".
    @Test func aChangeIsTheLibrarysCopyOfAThemeTheMapUsesWhenTheTwoDiffer() throws {
        var map = MindMap()
        let first = map.addFreeNode(at: .zero)
        let second = map.addFreeNode(at: CGPoint(x: 0, y: 200))
        try map.setOwnTheme(theme("a", warm), of: first)
        try map.setOwnTheme(theme("c", cold), of: second)
        var library = StyleLibrary()
        library.save(theme("a", warm))
        library.save(theme("b", cold))
        #expect(library.changes(for: map) == [])

        var warmer = warm
        warmer.colors = [blue]
        library.save(warmer)
        #expect(library.changes(for: map) == [theme("a", warmer)])

        library.deleteTheme(ThemeID("a"))
        #expect(library.changes(for: map) == [])
        #expect(map.themes[ThemeID("a")] == theme("a", warm))
    }

    @Test func aLibraryIsReadBackAsItWasWritten() throws {
        var library = StyleLibrary()
        library.save(theme("a", warm))
        library.save(theme("b", nil))
        library.save(cold)
        #expect(try StyleLibrary(json: library.json()) == library)
    }

    @Test(arguments: [
        ("not json", "The style library can't be read"),
        (#"{"version": 2, "themes": [], "palettes": []}"#, "The style library was saved by a newer Mindy."),
        (#"{"version": 1, "themes": [], "palettes": [{"id": "p", "name": "", "colors": []}, {"id": "p", "name": "", "colors": []}]}"#,
         "The style library has two palettes with the id p."),
    ])
    func aLibraryThatCannotBeReadIsTurnedDownWithItsReason(json: String, reason: String) {
        #expect {
            try StyleLibrary(json: Data(json.utf8))
        } throws: { error in
            (error as? StyleLibraryReadError)?.message.hasPrefix(reason) == true
        }
    }

    @Test func aLibraryWithTwoThemesOfOneIDIsTurnedDown() throws {
        var library = StyleLibrary()
        library.save(theme("a", nil))
        var json = try #require(JSONSerialization.jsonObject(with: library.json()) as? [String: Any])
        var themes = try #require(json["themes"] as? [Any])
        themes.append(themes[1])
        json["themes"] = themes
        #expect {
            try StyleLibrary(json: JSONSerialization.data(withJSONObject: json))
        } throws: { error in
            (error as? StyleLibraryReadError)?.message == "The style library has two themes with the id a."
        }
    }
}
