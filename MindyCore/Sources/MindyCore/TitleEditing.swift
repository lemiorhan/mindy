import CoreGraphics
import CoreText

extension TextFormat {
    /// The font a run in this format is drawn in, over its node's font.
    public func font(over base: TextFont) -> TextFont {
        TextFont(
            family: fontFamily ?? base.family, size: fontSize ?? base.size,
            weight: fontWeight ?? base.weight, italic: italic ?? base.italic
        )
    }

    /// A run in this format as a title editor shows it after editing, read back. The
    /// editor drew the run in this format over `base` and `textColor`. A field the editor
    /// still shows as it drew it keeps this format's value: a family that is not
    /// installed is drawn in the system font, and must not be lost when the run is
    /// only made bold. A changed field takes what the editor shows, or nil when that
    /// is the node's. A font shown for `text` only because the drawn font has no glyph
    /// for it, such as an emoji's, is not a change.
    public func reading(
        font shown: CTFont, text: String, color: RGBAColor, underline: Bool, strikethrough: Bool, over base: TextFont,
        textColor: RGBAColor
    ) -> TextFormat {
        let drawn = NodeMeasurer.font(font(over: base))
        let shown = Self.hasGlyphs(drawn, for: text) ? shown : drawn
        var read = self
        let family = Self.family(of: shown)
        if family != Self.family(of: drawn) {
            read.fontFamily = family == base.family ? nil : family
        }
        let size = Double(CTFontGetSize(shown))
        if size != Double(CTFontGetSize(drawn)) {
            read.fontSize = size == base.size ? nil : size
        }
        let weight = NodeMeasurer.cssWeight(of: shown)
        if weight != NodeMeasurer.cssWeight(of: drawn) {
            read.fontWeight = weight == base.weight ? nil : weight
        }
        let italic = Self.isItalic(shown)
        if italic != Self.isItalic(drawn) {
            read.italic = italic == base.italic ? nil : italic
        }
        if !color.isClose(to: self.color ?? textColor) {
            read.color = color.isClose(to: textColor) ? nil : color
        }
        if underline != (self.underline ?? false) {
            read.underline = underline ? true : nil
        }
        if strikethrough != (self.strikethrough ?? false) {
            read.strikethrough = strikethrough ? true : nil
        }
        return read
    }

    /// Nil for the system font, whose family names start with a dot.
    private static func family(of font: CTFont) -> String? {
        let name = CTFontCopyFamilyName(font) as String
        return name.hasPrefix(".") ? nil : name
    }

    private static func hasGlyphs(_ font: CTFont, for text: String) -> Bool {
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        return CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
    }

    private static func isItalic(_ font: CTFont) -> Bool {
        CTFontGetSymbolicTraits(font).contains(.traitItalic)
    }
}

extension RGBAColor {
    /// Equal at 8 bits a component. A color that went through the editor's color type
    /// and back is not always equal to the bit.
    func isClose(to other: RGBAColor) -> Bool {
        [(red, other.red), (green, other.green), (blue, other.blue), (alpha, other.alpha)].allSatisfy { abs($0 - $1) < 0.5 / 255 }
    }
}
