import Foundation

/// The colors the canvas is drawn in while macOS is dark (docs/kararlar.md, "İkinci turun
/// özellikleri"). A gray turns around and a vivid color stays. A text turns, vivid or not,
/// exactly when what it stands on turns, so a text and its background never meet.
///
/// Every function takes the colors of the light canvas, which are the map's own, and is
/// used only for a map whose canvas `turns(canvas:)`.
public enum DarkMode {
    /// A color whose channels lie closer together than this is a gray.
    static let grayChroma = 0.15
    /// What white and black turn into.
    static let darkest = 0.12
    static let lightest = 0.92

    /// A map whose canvas is already dark, or vivid, is drawn as it is.
    public static func turns(canvas: RGBAColor) -> Bool {
        isGray(canvas) && (max(canvas.red, canvas.green, canvas.blue) + min(canvas.red, canvas.green, canvas.blue)) / 2 >= 0.5
    }

    static func isGray(_ color: RGBAColor) -> Bool {
        max(color.red, color.green, color.blue) - min(color.red, color.green, color.blue) < grayChroma
    }

    /// The same hue and saturation, with the lightness turned around into darkest...lightest.
    static func turned(_ color: RGBAColor) -> RGBAColor {
        let lightness = (max(color.red, color.green, color.blue) + min(color.red, color.green, color.blue)) / 2
        return color.withLightness(darkest + (lightest - darkest) * (1 - lightness))
    }

    public static func color(_ color: RGBAColor) -> RGBAColor {
        isGray(color) ? turned(color) : color
    }

    /// `background` is opaque: the canvas, or a fill already painted over it.
    public static func text(_ text: RGBAColor, over background: RGBAColor) -> RGBAColor {
        isGray(background) ? turned(text) : text
    }

    public static func background(of look: NodeLook, on canvas: RGBAColor) -> RGBAColor {
        look.fill.map { $0.over(canvas) } ?? canvas
    }

    public static func looks(_ looks: Looks) -> Looks {
        Looks(
            nodes: looks.nodes.mapValues { node($0, on: looks.background) },
            links: looks.links.mapValues { link in
                var link = link
                link.color = color(link.color)
                return link
            },
            background: color(looks.background)
        )
    }

    static func node(_ look: NodeLook, on canvas: RGBAColor) -> NodeLook {
        var dark = look
        dark.text = text(look.text, over: background(of: look, on: canvas))
        dark.fill = look.fill.map(color)
        dark.border = look.border.map(color)
        dark.color = color(look.color)
        return dark
    }

    /// What a title editor showing a run in dark mode reads back. A color it shows turned
    /// from the run's own color, or from the node's text color, is read as that color; any
    /// other color is one the user chose while it was dark.
    public static func readBack(
        _ shown: RGBAColor, run own: RGBAColor?, textColor: RGBAColor, over background: RGBAColor
    ) -> RGBAColor {
        shown.isClose(to: text(own ?? textColor, over: background)) ? own ?? textColor : shown
    }

    public static func face(_ face: NodeFace, of look: NodeLook, on canvas: RGBAColor) -> NodeFace {
        let under = background(of: look, on: canvas)
        var dark = face
        for index in dark.titleRuns.indices {
            dark.titleRuns[index].format.color = face.titleRuns[index].format.color.map { text($0, over: under) }
        }
        return dark
    }
}
