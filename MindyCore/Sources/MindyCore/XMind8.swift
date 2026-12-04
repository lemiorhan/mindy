import Foundation

/// XMind 8 kept a map in content.xml and its styles in styles.xml. This turns them into
/// the content.json XMind writes today, the way XMind's own converter does (Xmind.app,
/// renderer/3310.js), so one reader reads both formats. An element the converter does
/// not know becomes a field named after it, so the import report still names it.
enum XMind8 {
    static func contentJSON(content: Data, styles: Data?) throws(XMindReadError) -> Data {
        do {
            let converter = Converter(styles: try styles.map { try StyleIndex(document($0)) } ?? StyleIndex())
            let root = try document(content).rootElement()
            let sheets = root?.elements("sheet").map(converter.sheet) ?? []
            return try JSONSerialization.data(withJSONObject: sheets)
        } catch {
            throw .unreadableContent(error.localizedDescription)
        }
    }

    /// XML 1.0 forbids references to most control characters, and XMind 8 wrote some.
    /// External entities are never loaded: a file must not make Mindy read anything else.
    private static func document(_ data: Data) throws -> XMLDocument {
        let text = String(decoding: data, as: UTF8.self).replacing(#/&#(x[0-9a-fA-F]+|[0-9]+);/#) { match in
            let digits = match.output.1
            let code = digits.hasPrefix("x") ? Int(digits.dropFirst(), radix: 16) : Int(digits)
            guard let code, code < 0x20, ![0x9, 0xA, 0xD].contains(code) else { return String(match.output.0) }
            return ""
        }
        return try XMLDocument(xmlString: text, options: [.nodePreserveWhitespace, .nodeLoadExternalEntitiesNever])
    }
}

private struct StyleIndex {
    private var styles: [String: XMLElement] = [:]

    init() {}

    init(_ document: XMLDocument) {
        for style in document.rootElement()?.descendants("style") ?? [] {
            if let id = style.attribute("id") {
                styles[id] = style
            }
        }
    }

    /// The style's type and the attributes of its `<type>-properties` element.
    func style(_ id: String?) -> [String: Any]? {
        guard let id, let style = styles[id], let type = style.attribute("type"),
              let properties = style.descendants("\(type)-properties").first
        else { return nil }
        return ["type": type, "properties": properties.qualifiedAttributes]
    }

    /// A theme gives each family of topic, and the map and relationships, a default style.
    func theme(_ id: String?) -> [String: Any]? {
        guard let id, let theme = styles[id] else { return nil }
        var families: [String: Any] = [:]
        for defaultStyle in theme.descendants("default-style") {
            if let family = defaultStyle.attribute("style-family"), let style = style(defaultStyle.attribute("style-id")) {
                families[family] = style
            }
        }
        return families
    }
}

private struct Converter {
    let styles: StyleIndex

    func sheet(_ element: XMLElement) -> [String: Any] {
        var sheet: [String: Any] = [:]
        for child in element.elementChildren {
            switch child.localName {
            case "title": sheet["title"] = child.stringValue ?? ""
            case "topic": sheet["rootTopic"] = topic(child)
            case "relationships": sheet["relationships"] = child.elements("relationship").map(relationship)
            case "legend": sheet["legend"] = child.attribute("visibility").map { ["visibility": $0] } ?? [:]
            case "sheet-settings": sheet["settings"] = [:]
            case let name?: sheet[name] = true
            case nil: break
            }
        }
        sheet["style"] = styles.style(element.attribute("style-id"))
        sheet["theme"] = styles.theme(element.attribute("theme"))
        return sheet
    }

    private func topic(_ element: XMLElement) -> [String: Any] {
        var topic: [String: Any] = ["id": element.attribute("id") ?? ""]
        topic["class"] = element.attribute("class")
        topic["branch"] = element.attribute("branch")
        topic["structureClass"] = element.attribute("structure-class")
        topic["href"] = element.attribute("href")
        topic["style"] = styles.style(element.attribute("style-id"))
        for child in element.elementChildren {
            switch child.localName {
            case "title":
                topic["title"] = (child.stringValue ?? "").replacingOccurrences(of: "\r", with: "")
                if let width = child.attribute("width").flatMap(Double.init), width != 0 {
                    topic["width"] = width
                }
            case "position": topic["position"] = position(child)
            case "img": topic["image"] = image(child)
            case "notes": topic["notes"] = notes(child)
            case "marker-refs": topic["markers"] = child.elements("marker-ref").map { ["markerId": $0.attribute("marker-id") ?? ""] }
            case "extensions": topic["extensions"] = child.elements("extension").map(extensionContent)
            case "children": topic["children"] = children(child)
            case let name?: topic[name] = true
            case nil: break
            }
        }
        return topic
    }

    private func children(_ element: XMLElement) -> [String: Any] {
        var kinds: [String: [[String: Any]]] = [:]
        for group in element.elements("topics") {
            kinds[group.attribute("type") ?? "", default: []] += group.elements("topic").map(topic)
        }
        return kinds
    }

    private func position(_ element: XMLElement) -> [String: Any] {
        ["x": element.attribute("x").flatMap(Double.init) ?? 0, "y": element.attribute("y").flatMap(Double.init) ?? 0]
    }

    private func image(_ element: XMLElement) -> [String: Any] {
        var image: [String: Any] = ["src": element.attribute("src") ?? ""]
        image["width"] = element.attribute("width").flatMap(Double.init)
        image["height"] = element.attribute("height").flatMap(Double.init)
        return image
    }

    /// The HTML of a note is kept only when it has formatting, which plain text loses:
    /// a style, a picture or a link. Today's XMind keeps it as `realHTML`.
    private func notes(_ element: XMLElement) -> [String: Any] {
        var notes: [String: Any] = [:]
        if let plain = element.elements("plain").first {
            notes["plain"] = ["content": plain.stringValue ?? ""]
        }
        if let html = element.elements("html").first,
           html.descendants().contains(where: { $0.attribute("style-id") != nil || ["img", "a"].contains($0.localName ?? "") }) {
            notes["realHTML"] = ["content": html.xmlString]
        }
        return notes
    }

    private func extensionContent(_ element: XMLElement) -> [String: Any] {
        var content: [String: Any] = [:]
        content["provider"] = element.attribute("provider")
        content["content"] = element.elements("content").first?.elementChildren.map {
            ["name": $0.name ?? "", "content": $0.stringValue ?? ""]
        }
        return content
    }

    /// A missing amount or angle is 0, as in XMind's converter.
    private func relationship(_ element: XMLElement) -> [String: Any] {
        var relationship: [String: Any] = ["end1Id": element.attribute("end1") ?? "", "end2Id": element.attribute("end2") ?? ""]
        relationship["id"] = element.attribute("id")
        relationship["style"] = styles.style(element.attribute("style-id"))
        for child in element.elementChildren {
            switch child.localName {
            case "title":
                if let title = child.stringValue, !title.isEmpty {
                    relationship["title"] = title
                }
            case "control-points":
                var points: [String: Any] = [:]
                for point in child.elements("control-point") {
                    guard let index = point.attribute("index") else { continue }
                    var values: [String: Any] = [
                        "amount": point.attribute("amount").flatMap(Double.init) ?? 0,
                        "angle": point.attribute("angle").flatMap(Double.init) ?? 0,
                    ]
                    if let place = point.elements("position").first {
                        values.merge(position(place)) { _, new in new }
                    }
                    points[index] = values
                }
                relationship["controlPoints"] = points
            case let name?: relationship[name] = true
            case nil: break
            }
        }
        return relationship
    }
}

private extension XMLElement {
    var elementChildren: [XMLElement] {
        (children ?? []).compactMap { $0 as? XMLElement }
    }

    func elements(_ localName: String) -> [XMLElement] {
        elementChildren.filter { $0.localName == localName }
    }

    func descendants(_ localName: String? = nil) -> [XMLElement] {
        elementChildren.flatMap { [$0] + $0.descendants() }.filter { localName == nil || $0.localName == localName }
    }

    func attribute(_ localName: String) -> String? {
        attributes?.first { $0.localName == localName }?.stringValue
    }

    /// By their names in the file, such as `svg:fill`, which are XMind's property names.
    var qualifiedAttributes: [String: String] {
        Dictionary((attributes ?? []).map { ($0.name ?? "", $0.stringValue ?? "") }) { first, _ in first }
    }
}
