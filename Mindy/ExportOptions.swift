import AppKit
import MindyCore
import UniformTypeIdentifiers

/// The export panel's own controls: the format, and whether only the selected part is
/// exported. The name's extension follows the format.
@MainActor
final class ExportOptions: NSObject {
    enum Format: Int, CaseIterable {
        case png, pdf

        var title: String {
            switch self {
            case .png: "PNG"
            case .pdf: "PDF"
            }
        }

        var type: UTType {
            switch self {
            case .png: .png
            case .pdf: .pdf
            }
        }

        func data(of export: CanvasExport) throws -> Data {
            switch self {
            case .png: try export.pngData()
            case .pdf: export.pdfData()
            }
        }
    }

    let view: NSView
    private let formatButton = NSPopUpButton()
    private let selectionOnlyButton = NSButton(checkboxWithTitle: "Only the selection", target: nil, action: nil)
    private weak var panel: NSSavePanel?

    var format: Format { Format(rawValue: formatButton.indexOfSelectedItem)! }
    var selectionOnly: Bool { selectionOnlyButton.state == .on }

    init(panel: NSSavePanel, hasSelection: Bool) {
        self.panel = panel
        formatButton.addItems(withTitles: Format.allCases.map(\.title))
        formatButton.setAccessibilityIdentifier("exportFormat")
        selectionOnlyButton.setAccessibilityIdentifier("exportSelectionOnly")
        selectionOnlyButton.isEnabled = hasSelection
        let format = NSStackView(views: [NSTextField(labelWithString: "Format:"), formatButton])
        let stack = NSStackView(views: [format, selectionOnlyButton])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)
        stack.setFrameSize(stack.fittingSize)
        view = stack
        super.init()
        formatButton.target = self
        formatButton.action = #selector(formatChanged(_:))
        panel.accessoryView = view
        panel.isExtensionHidden = false
        formatChanged(nil)
    }

    @objc private func formatChanged(_ sender: Any?) {
        panel?.allowedContentTypes = [format.type]
    }
}
