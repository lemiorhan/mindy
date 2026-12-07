import AppKit
import MindyCore

/// The app's style library. It is read from Application Support, or from the file the
/// `MindyLibrary` argument names, which UI tests pass. A missing file is the default
/// library, and nothing is written until the library changes. A file that is there but
/// cannot be read is the user's all the same, and is never written over.
@MainActor
final class Library {
    static let shared = Library()
    static let didChange = Notification.Name("MindyLibraryDidChange")

    private(set) var styles = StyleLibrary()
    private var url: URL?
    private var colorLists: [PaletteID: NSColorList] = [:]
    private var isShowingPalettes = false

    private init() {
        url = UserDefaults.standard.string(forKey: "MindyLibrary").map { URL(filePath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Mindy/Library.json")
        if let url {
            do {
                styles = try StyleLibrary(json: Data(contentsOf: url))
            } catch CocoaError.fileReadNoSuchFile {
            } catch {
                self.url = nil
                let alert = NSAlert()
                alert.messageText = (error as? StyleLibraryReadError)?.message ?? error.localizedDescription
                alert.informativeText = "Mindy uses its own theme until the library is fixed, and won't save changes to it."
                DispatchQueue.main.async { alert.runModal() }
            }
        }
        showPalettes()
        NotificationCenter.default.addObserver(
            self, selector: #selector(colorListChanged(_:)), name: NSColorList.didChangeNotification, object: nil
        )
    }

    func change(_ body: (inout StyleLibrary) -> Void) {
        var changed = styles
        body(&changed)
        guard changed != styles else { return }
        styles = changed
        if let url {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try styles.json().write(to: url, options: .atomic)
            } catch {
                self.url = nil
                let alert = NSAlert()
                alert.messageText = "Mindy couldn't save the library."
                alert.informativeText = error.localizedDescription
                    + " Changes to the library won't be saved until Mindy is opened again."
                DispatchQueue.main.async { alert.runModal() }
            }
        }
        showPalettes()
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    /// Each palette is a color list in the color panel, so its colors are at hand when a
    /// color is picked, and editing the list there edits the palette.
    private func showPalettes() {
        isShowingPalettes = true
        defer { isShowingPalettes = false }
        let panel = NSColorPanel.shared
        for palette in styles.palettes {
            let list = colorLists[palette.id] ?? NSColorList(name: palette.name)
            for key in list.allKeys {
                list.removeColor(withKey: key)
            }
            for (index, color) in palette.colors.enumerated() {
                list.insertColor(NSColor(cgColor: color.cgColor)!, key: "\(index + 1) \(color.hex)", at: index)
            }
            if colorLists[palette.id] == nil {
                colorLists[palette.id] = list
                panel.attachColorList(list)
            }
        }
    }

    @objc private func colorListChanged(_ notification: Notification) {
        guard !isShowingPalettes, let list = notification.object as? NSColorList,
              let id = colorLists.first(where: { $0.value === list })?.key,
              var palette = styles.palettes.first(where: { $0.id == id })
        else { return }
        palette.colors = list.allKeys.compactMap { list.color(withKey: $0).flatMap(RGBAColor.init) }
        change { $0.save(palette) }
    }
}

extension RGBAColor {
    /// The color in sRGB, whatever space it came in. A color that has no sRGB form, such
    /// as a pattern, gives nil.
    init?(_ color: NSColor) {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        self.init(red: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent, alpha: srgb.alphaComponent)
    }
}

extension NSColor {
    convenience init(_ color: RGBAColor) {
        self.init(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
    }
}
