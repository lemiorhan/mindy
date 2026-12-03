import AppKit

/// An opened XMind file becomes an untitled Mindy map, so Save writes a new .mindy
/// file and never the XMind file.
final class DocumentController: NSDocumentController {
    override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument {
        let document = try super.makeDocument(withContentsOf: url, ofType: typeName)
        if typeName == MindMapDocument.xmindType {
            (document as! MindMapDocument).importedFrom = url
            document.fileURL = nil
            document.fileType = MindMapDocument.mindyType
            document.displayName = url.deletingPathExtension().lastPathComponent
        }
        return document
    }
}
