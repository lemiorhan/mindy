import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import ZIPFoundation
@testable import MindyCore

func archive(_ entries: [String: Data]) throws -> Data {
    let archive = try Archive(accessMode: .create)
    for (path, data) in entries {
        try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(data.count)) { position, size in
            data.subdata(in: Int(position)..<Int(position) + size)
        }
    }
    return try #require(archive.data)
}

/// One sheet, whose root topic is "Center" with `topics` attached to it.
private func sheet(_ topics: String, positioning: String = "fixed", extra: String = "") -> String {
    """
    [{"id": "s1", "title": "Sheet", "topicPositioning": "\(positioning)", \(extra)
      "rootTopic": {"id": "root", "title": "Center", "children": {"attached": [\(topics)]}}}]
    """
}

private func named(_ title: String, in map: MindMap) throws -> Node {
    let matches = map.nodes.values.filter { $0.title == title }
    try #require(matches.count == 1, "\(matches.count) nodes are titled \"\(title)\"")
    return matches[0]
}

/// A PNG of the given size in pixels, made with ImageIO.
private func png(width: Int, height: Int) throws -> Data {
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    try #require(CGImageDestinationFinalize(destination))
    return data as Data
}

@Suite("XMind content")
struct XMindContentTests {
    /// A file a stranger wrote may point at an app or a file instead of a web page.
    @Test func onlyAWebPageOrAMailAddressReadFromAFileOpensWithoutAsking() throws {
        let addresses = [
            "https://example.com": true, "HTTP://example.com": true, "mailto:team@example.com": true,
            "file:///Applications/Calculator.app": false, "x-apple.systempreferences:com.apple.preference.security": false,
            "javascript:alert(1)": false, "xmind:#topic": false, "example.com": false,
        ]
        let topics = addresses.keys.sorted().enumerated().map { index, address in
            #"{"id": "t\#(index)", "title": "T\#(index)", "href": "\#(address)"}"#
        }
        let map = try MindMap(xmind: archive(["content.json": Data(sheet(topics.joined(separator: ", ")).utf8)]))
        let read = Dictionary(uniqueKeysWithValues: map.nodes.values.compactMap { node in
            node.webAddress.map { ($0, node.webAddressOpensWithoutAsking) }
        })
        #expect(read == addresses)
    }

    @Test func runsThatSpellTheTitleKeepTheirFormat() throws {
        let content = sheet("""
            {"id": "a", "title": "Make it bold", "attributedTitle": [
              {"text": "Make it "},
              {"text": "bold", "fo:font-weight": "700", "fo:color": "#FF000080", "fo:font-style": "italic",
               "fo:text-decoration": "underline line-through", "fo:font-size": "24pt", "fo:font-family": "Courier, monospace"}]}
            """)
        let map = try MindMap(xmind: archive(["content.json": Data(content.utf8)]))
        #expect(try named("Make it bold", in: map).titleRuns == [
            TitleRun(text: "Make it "),
            TitleRun(text: "bold", format: TextFormat(
                fontFamily: "Courier", fontSize: 24, fontWeight: 700, italic: true,
                color: RGBAColor(red: 1, green: 0, blue: 0, alpha: 128.0 / 255), underline: true, strikethrough: true
            )),
        ])
    }

    /// XMind draws the plain title when the runs spell something else, and so does Mindy.
    @Test(arguments: [
        #"{"id": "a", "title": "Real title", "attributedTitle": [{"text": "Other", "fo:font-weight": "700"}]}"#,
        #"{"id": "a", "title": "Real title", "attributedTitle": [{"text": "Real title"}]}"#,
        #"{"id": "a", "title": "Real title", "attributedTitle": []}"#,
    ])
    func runsThatDoNotSpellTheTitleOrHaveNoFormatGiveNoRuns(topic: String) throws {
        let map = try MindMap(xmind: archive(["content.json": Data(sheet(topic).utf8)]))
        #expect(try named("Real title", in: map).titleRuns == [])
    }

    @Test func aFoldedBranchAWebAddressANoteAndKnownMarkersAreRead() throws {
        let content = sheet("""
            {"id": "a", "title": "Folded", "branch": "folded", "href": "https://example.com/x?y=1",
             "notes": {"plain": {"content": "Line one\\nLine two"}, "realHTML": {"content": "Line one Line two"}},
             "markers": [{"markerId": "priority-1"}, {"markerId": "smiley-laugh"}, {"markerId": "flag-dark-blue"}],
             "children": {"attached": [{"id": "b", "title": "Hidden"}]}}
            """)
        let map = try MindMap(xmind: archive(["content.json": Data(content.utf8)]))
        let folded = try named("Folded", in: map)
        #expect(folded.isFolded)
        #expect(folded.webAddress == "https://example.com/x?y=1")
        #expect(folded.note == "Line one\nLine two")
        #expect(folded.markers.map(\.id) == ["priority-1", "flag-dark-blue"])
        #expect(try !named("Hidden", in: map).isFolded)
        #expect(map.hiddenNodes() == [try named("Hidden", in: map).id])
    }

    @Test func anImageComesFromTheZipAtTheSizeXMindGivesOrElseAtItsOwnSize() throws {
        let sized = Data("any bytes".utf8)
        let unsized = try png(width: 3, height: 5)
        let content = sheet("""
            {"id": "a", "title": "Sized", "image": {"src": "xap:resources/one.png", "width": 40, "height": 20.5}},
            {"id": "b", "title": "Unsized", "image": {"src": "xap:resources/two.png"}}
            """)
        let map = try MindMap(xmind: archive([
            "content.json": Data(content.utf8), "resources/one.png": sized, "resources/two.png": unsized,
        ]))
        #expect(try named("Sized", in: map).image == NodeImage(data: sized, size: CGSize(width: 40, height: 20.5)))
        #expect(try named("Unsized", in: map).image == NodeImage(data: unsized, size: CGSize(width: 3, height: 5)))
    }

    /// Only "free" positioning keeps a main node where it was dragged, measured from the
    /// center. A sub node's position and the position of a free node's target are left out.
    @Test func aMainNodeKeepsItsPositionOnlyOnAFreeSheet() throws {
        let topics = """
            {"id": "a", "title": "Main", "position": {"x": 300, "y": -50},
             "children": {"attached": [{"id": "b", "title": "Sub", "position": {"x": 10, "y": 10}}]}}
            """
        let detached = #""children": {"attached": [], "detached": [{"id": "f", "title": "Free", "position": {"x": 0, "y": 400}, "children": {"attached": [{"id": "g", "title": "Under free", "position": {"x": 5, "y": 5}}]}}]}"#
        let free = try MindMap(xmind: archive(["content.json": Data(sheet(topics, positioning: "free").utf8)]))
        let center = try #require(try named("Center", in: free).position)
        let main = try named("Main", in: free)
        #expect(main.position.map { CGPoint(x: $0.x - center.x, y: $0.y - center.y) } == CGPoint(x: 300, y: -50))
        #expect(free.isPinned(main.id))
        #expect(main.ownTheme == nil)
        #expect(try named("Sub", in: free).position == nil)
        let fixed = try MindMap(xmind: archive(["content.json": Data(sheet(topics).utf8)]))
        #expect(try named("Main", in: fixed).position == nil)
        let underFree = try MindMap(xmind: archive(["content.json": Data("""
            [{"id": "s1", "title": "Sheet", "topicPositioning": "free",
              "rootTopic": {"id": "root", "title": "Center", \(detached)}}]
            """.utf8)]))
        #expect(try named("Under free", in: underFree).position == nil)
    }

    /// Each name counts the places in the file that have it. The keys "futureThing" and
    /// "brandNew" stand for anything XMind writes that the reader does not know.
    @Test func whatTheReaderLeavesOutIsReportedAndThatIncludesKeysItDoesNotKnow() throws {
        let content = sheet("""
            {"id": "a", "title": "A", "labels": ["x"], "customWidth": 120, "futureThing": 1,
             "notes": {"plain": {"content": "- one"}, "ops": {"ops": [{"insert": "one"}, {"attributes": {"list": "bullet"}, "insert": "\\n"}]}},
             "markers": [{"markerId": "smiley-laugh"}],
             "image": {"src": "xap:resources/gone.png", "width": 10, "height": 10},
             "extensions": [{"provider": "org.xmind.ui.spreadsheet", "content": {}},
                            {"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "1"}]}]},
            {"id": "b", "title": "B", "width": 80, "customWidth": 80, "class": "topic", "titleUnedited": true, "depth": 1,
             "extensions": [{"provider": "org.xmind.ui.numbering", "content": {}}],
             "children": {"attached": [], "summary": [{"id": "s", "title": "S"}, {"id": "t", "title": "T"}]}},
            {"id": "c", "title": "C", "image": {"src": "https://example.com/c.png"}}
            """, extra: """
            "id": "s1", "class": "sheet", "brandNew": true, "zones": [{"id": "z"}], "legend": {"visibility": "visible"},
            "compactLayoutModeLevel": "Second", "extensions": [{"provider": "org.xmind.ui.task", "content": {}}],
            "relationships": [{"id": "r", "end1Id": "a", "end2Id": "b", "title": "uses", "attributedTitle": [{"text": "uses"}]}],
            """)
        let result = try XMindImport(data: archive(["content.json": Data(content.utf8)]))
        #expect(result.skipped == [
            "Labels": 1, "Custom widths": 2, "Node field futureThing": 1, "Note formatting": 1, "Marker smiley-laugh": 1,
            "Images missing from the file": 1, "Images from the web": 1, "Extension org.xmind.ui.spreadsheet": 1,
            "Numbering": 1, "Nodes of kind summary": 2, "Sheet field brandNew": 1, "Zones": 1, "Marker legend": 1,
            "Compact layout": 1, "Sheet extension org.xmind.ui.task": 1,
        ])
    }

    /// Mindy draws a link's text in one format, so a run's own format is left out.
    @Test func aRelationshipsTextIsReadAndOnlyItsRunFormattingIsReported() throws {
        let content = sheet(
            #"{"id": "a", "title": "A"}, {"id": "b", "title": "B"}"#,
            extra: #""relationships": [{"id": "r", "end1Id": "a", "end2Id": "b", "title": "uses", "attributedTitle": [{"text": "uses"}]}, {"id": "q", "end1Id": "b", "end2Id": "a", "title": "feeds", "attributedTitle": [{"text": "fe"}, {"text": "eds", "fo:font-weight": "bold"}]}],"#
        )
        let result = try XMindImport(data: archive(["content.json": Data(content.utf8)]))
        #expect(Set(result.map.links.filter { !$0.isStructural }.compactMap(\.text)) == ["uses", "feeds"])
        #expect(result.skipped == ["Relationship text formatting": 1])
    }

    /// Relationship titles that spell nothing draw nothing, so they are not left out.
    @Test func aFileWithNothingLeftOutHasAnEmptyReport() throws {
        let content = sheet(
            #"{"id": "a", "title": "A", "class": "topic", "branch": "folded", "href": "https://example.com"}, {"id": "b", "title": "B"}"#,
            extra: #""relationships": [{"id": "r", "end1Id": "a", "end2Id": "b", "title": ""}, {"id": "q", "end1Id": "b", "end2Id": "a", "attributedTitle": [{"text": ""}]}],"#
        )
        let result = try XMindImport(data: archive(["content.json": Data(content.utf8)]))
        #expect(result.skipped == [:])
        #expect(result.map.links.filter { !$0.isStructural }.count == 2)
        #expect(result.map.links.allSatisfy { $0.text == nil })
    }
}
