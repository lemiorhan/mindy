import CoreText
import Testing
@testable import MindyCore

private let base = TextFont(size: 13)
private let red = RGBAColor(red: 1, green: 0, blue: 0)
private let missingFamily = "No Such Family For Mindy"

/// `format` read back from an editor that shows its run in `font` and the other fields.
private func read(
    _ format: TextFormat, font: TextFont, color: RGBAColor = .black, underline: Bool = false, strikethrough: Bool = false
) -> TextFormat {
    format.reading(
        font: NodeMeasurer.font(font), text: "Plan", color: color, underline: underline, strikethrough: strikethrough,
        over: base, textColor: .black
    )
}

@Suite("Title editing")
struct TitleEditingTests {
    @Test func aRunsFontIsItsFormatOverItsNodesFont() {
        #expect(
            TextFormat(fontSize: 20, italic: true).font(over: TextFont(family: "Helvetica", size: 13, weight: 700))
                == TextFont(family: "Helvetica", size: 20, weight: 700, italic: true)
        )
    }

    @Test func whatTheEditorChangedIsReadBack() {
        #expect(read(TextFormat(), font: TextFont(size: 13, weight: 700)) == TextFormat(fontWeight: 700))
        #expect(read(TextFormat(), font: TextFont(size: 13, italic: true)) == TextFormat(italic: true))
        #expect(read(TextFormat(), font: TextFont(size: 20)) == TextFormat(fontSize: 20))
        #expect(read(TextFormat(), font: TextFont(family: "Helvetica Neue", size: 13)) == TextFormat(fontFamily: "Helvetica Neue"))
        #expect(read(TextFormat(), font: base, color: red) == TextFormat(color: red))
        #expect(read(TextFormat(), font: base, underline: true, strikethrough: true) == TextFormat(underline: true, strikethrough: true))
    }

    @Test func aRunTheEditorShowsAsItDrewItKeepsItsFormat() {
        let format = TextFormat(fontFamily: missingFamily, fontSize: 20, color: red, underline: true)
        #expect(read(format, font: format.font(over: base), color: red, underline: true) == format)
    }

    /// A family that is not installed is drawn in the system font.
    @Test func aFamilyThatIsNotInstalledStaysWhenOnlyTheWeightChanges() {
        #expect(
            read(TextFormat(fontFamily: missingFamily), font: TextFont(size: 13, weight: 700))
                == TextFormat(fontFamily: missingFamily, fontWeight: 700)
        )
    }

    /// AppKit's older text system shows an emoji in the emoji font, whatever the run's font.
    @Test func aFontShownOnlyForACharacterTheRunsFontHasNoGlyphForIsNotAChange() {
        let format = TextFormat(fontFamily: "Helvetica", fontWeight: 700)
        let emoji = CTFontCreateWithName("AppleColorEmoji" as CFString, 13, nil)
        #expect(CTFontCopyFamilyName(emoji) as String == "Apple Color Emoji")
        #expect(
            format.reading(font: emoji, text: "😀", color: .black, underline: false, strikethrough: false, over: base, textColor: .black)
                == format
        )
    }

    @Test func aFieldChangedBackToTheNodesIsCleared() {
        let format = TextFormat(fontSize: 20, fontWeight: 700, color: red, underline: true, strikethrough: true)
        #expect(read(format, font: base) == TextFormat())
    }

    @Test func aColorOffByLessThanHalfAnEightBitStepIsTheSameColor() {
        #expect(read(TextFormat(color: red), font: base, color: RGBAColor(red: 0.999, green: 0.001, blue: 0)) == TextFormat(color: red))
        #expect(read(TextFormat(color: red), font: base, color: RGBAColor(red: 0.99, green: 0, blue: 0)) == TextFormat(color: RGBAColor(red: 0.99, green: 0, blue: 0)))
    }

    @Test(arguments: Array(stride(from: 100, through: 900, by: 100)))
    func aWeightReadsBackFromTheSystemFontItWasDrawnIn(_ weight: Int) {
        #expect(NodeMeasurer.cssWeight(of: NodeMeasurer.font(TextFont(size: 13, weight: weight))) == weight)
    }
}
