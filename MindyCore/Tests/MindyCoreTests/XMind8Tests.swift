import CoreGraphics
import Foundation
import Testing
@testable import MindyCore

private let namespaces = """
    xmlns="urn:xmind:xmap:xmlns:content:2.0" xmlns:fo="http://www.w3.org/1999/XSL/Format" \
    xmlns:svg="http://www.w3.org/2000/svg" xmlns:xhtml="http://www.w3.org/1999/xhtml" \
    xmlns:xlink="http://www.w3.org/1999/xlink"
    """

/// One sheet, whose root topic is "Center" with `topics` attached to it.
private func content(_ topics: String, sheetExtra: String = "") -> String {
    """
    <?xml version="1.0" encoding="UTF-8" standalone="no"?>
    <xmap-content \(namespaces) version="2.0"><sheet id="s1"><topic id="root"><title>Center</title>
    <children><topics type="attached">\(topics)</topics></children></topic><title>Sheet</title>\(sheetExtra)</sheet></xmap-content>
    """
}

private func xmind8(_ content: String, styles: String? = nil) throws -> Data {
    var entries = ["content.xml": Data(content.utf8)]
    entries["styles.xml"] = styles.map { Data($0.utf8) }
    return try archive(entries)
}

private func named(_ title: String, in map: MindMap) throws -> Node {
    let matches = map.nodes.values.filter { $0.title == title }
    try #require(matches.count == 1, "\(matches.count) nodes are titled \"\(title)\"")
    return matches[0]
}

@Suite("XMind 8")
struct XMind8Tests {
    /// The twin is written by hand as the content.json XMind's own converter makes of the
    /// XML (Xmind.app, renderer/3310.js). Reading either must give the same map.
    @Test func anXMind8FileReadsAsTheContentJSONXMindConvertsItTo() throws {
        let xml = """
            <?xml version="1.0" encoding="UTF-8" standalone="no"?>
            <xmap-content \(namespaces) modified-by="someone" timestamp="1" version="2.0">
            <sheet id="s1" style-id="mapStyle" theme="theme" timestamp="1">
            <topic id="root" structure-class="org.xmind.ui.map.unbalanced" timestamp="1"><title>Root&#0;</title>
            <children>
            <topics type="attached">
            <topic id="a" branch="folded" style-id="aStyle" xlink:href="https://example.com/a"><title>A</title>
            <xhtml:img svg:height="20" svg:width="30" xhtml:src="xap:attachments/a.png"/>
            <notes><plain>Note</plain><html><xhtml:p>Note</xhtml:p></html></notes>
            <marker-refs><marker-ref marker-id="priority-2"/></marker-refs>
            <children><topics type="attached"><topic id="b"><title>B&#13;&#10;b</title></topic></topics></children>
            </topic>
            <topic id="c"><title svg:width="200">C</title><numbering number-format="org.xmind.numbering.arabic"/></topic>
            </topics>
            <topics type="detached"><topic id="d"><title>D</title><position svg:x="10" svg:y="-20"/></topic></topics>
            </children>
            <extensions><extension provider="org.xmind.ui.map.unbalanced"><content><right-number>1</right-number></content></extension></extensions>
            </topic>
            <title>First</title>
            <relationships><relationship end1="a" end2="d" id="r" style-id="relStyle"><title>uses</title>
            <control-points><control-point amount="0.3" angle="0.5" index="0"/><control-point index="1"><position svg:x="40" svg:y="50"/></control-point></control-points>
            </relationship></relationships>
            </sheet>
            <sheet id="s2"><topic id="lone"><title>Lone</title></topic><title>Second</title></sheet>
            </xmap-content>
            """
        let styles = """
            <?xml version="1.0" encoding="UTF-8" standalone="no"?>
            <xmap-styles xmlns="urn:xmind:xmap:xmlns:style:2.0" xmlns:fo="http://www.w3.org/1999/XSL/Format" xmlns:svg="http://www.w3.org/2000/svg" version="2.0">
            <styles>
            <style id="aStyle" type="topic"><topic-properties svg:fill="#123456" fo:font-weight="bold" line-color="#654321"/></style>
            <style id="relStyle" type="relationship"><relationship-properties line-color="#00FF00" line-pattern="dot"/></style>
            <style id="mapStyle" type="map"><map-properties svg:fill="#FAFAFA"/></style>
            </styles>
            <master-styles><style id="theme" name="Theme" type="theme"><theme-properties>
            <default-style style-family="centralTopic" style-id="centralStyle"/><default-style style-family="mainTopic" style-id="mainStyle"/>
            </theme-properties></style></master-styles>
            <automatic-styles>
            <style id="centralStyle" type="topic"><topic-properties svg:fill="#111111" fo:color="#FFFFFF"/></style>
            <style id="mainStyle" type="topic"><topic-properties svg:fill="#222222"/></style>
            </automatic-styles>
            </xmap-styles>
            """
        let json = """
            [{"title": "First",
              "style": {"type": "map", "properties": {"svg:fill": "#FAFAFA"}},
              "theme": {"centralTopic": {"type": "topic", "properties": {"svg:fill": "#111111", "fo:color": "#FFFFFF"}},
                        "mainTopic": {"type": "topic", "properties": {"svg:fill": "#222222"}}},
              "rootTopic": {"id": "root", "title": "Root", "structureClass": "org.xmind.ui.map.unbalanced",
                "extensions": [{"provider": "org.xmind.ui.map.unbalanced", "content": [{"name": "right-number", "content": "1"}]}],
                "children": {
                  "attached": [
                    {"id": "a", "title": "A", "branch": "folded", "href": "https://example.com/a",
                     "style": {"type": "topic", "properties": {"svg:fill": "#123456", "fo:font-weight": "bold", "line-color": "#654321"}},
                     "image": {"src": "xap:attachments/a.png", "width": 30, "height": 20},
                     "notes": {"plain": {"content": "Note"}},
                     "markers": [{"markerId": "priority-2"}],
                     "children": {"attached": [{"id": "b", "title": "B\\nb"}]}},
                    {"id": "c", "title": "C", "width": 200, "numbering": {"numberFormat": "org.xmind.numbering.arabic"}}],
                  "detached": [{"id": "d", "title": "D", "position": {"x": 10, "y": -20}}]}},
              "relationships": [{"id": "r", "end1Id": "a", "end2Id": "d", "title": "uses",
                "style": {"properties": {"line-color": "#00FF00", "line-pattern": "dot"}},
                "controlPoints": {"0": {"amount": 0.3, "angle": 0.5}, "1": {"amount": 0, "angle": 0, "x": 40, "y": 50}}}]},
             {"title": "Second", "rootTopic": {"id": "lone", "title": "Lone"}}]
            """
        let image = Data("picture".utf8)
        let old = try XMindImport(data: archive([
            "content.xml": Data(xml.utf8), "styles.xml": Data(styles.utf8), "attachments/a.png": image,
        ]))
        let new = try XMindImport(data: archive(["content.json": Data(json.utf8), "attachments/a.png": image]))
        #expect(old.map == new.map)
        #expect(old.skipped == new.skipped)

        let map = old.map
        #expect(map.nodes.count == 6)
        let a = try named("A", in: map)
        #expect(a.isFolded)
        #expect(a.style.fill == RGBAColor(hex: "#123456"))
        #expect(a.image == NodeImage(data: image, size: CGSize(width: 30, height: 20)))
        #expect(a.webAddress == "https://example.com/a")
        #expect(a.note == "Note")
        #expect(a.markers.map(\.id) == ["priority-2"])
        #expect(try named("Root", in: map).ownLayout == .map(.unbalanced(rightCount: 1)))
        let relationship = try #require(map.links.first { !$0.isStructural })
        #expect(relationship.sourceControlPoint == .polar(amount: 0.3, angle: 0.5))
        #expect(relationship.targetControlPoint == .offset(CGPoint(x: 40, y: 50)))
        #expect(relationship.text == "uses")
        #expect(old.skipped == ["Custom widths": 1, "Numbering": 1])
    }

    /// The parts of XMind 8 the converter does not know: they stand for what a later
    /// XMind 8 wrote. Labels are known, and Mindy does not read them.
    @Test func whatTheConverterDoesNotKnowIsReported() throws {
        let topics = """
            <topic id="a"><title>A</title><future-thing/><labels><label>x</label></labels></topic>
            <topic id="b"><title>B</title></topic>
            """
        let extra = #"<brand-new/><relationships><relationship end1="a" end2="b" id="r"><odd/></relationship></relationships>"#
        let result = try XMindImport(data: xmind8(content(topics, sheetExtra: extra)))
        #expect(result.skipped == [
            "Node field future-thing": 1, "Labels": 1, "Sheet field brand-new": 1, "Relationship field odd": 1,
        ])
    }

    /// A style, a picture or a link in a note's HTML is formatting; paragraphs alone are not.
    @Test func aNoteIsReadAsPlainTextAndItsFormattingIsReported() throws {
        let topics = """
            <topic id="a"><title>A</title><notes><plain>Plain</plain><html><xhtml:p>Plain</xhtml:p></html></notes></topic>
            <topic id="b"><title>B</title><notes><plain>Bold</plain><html><xhtml:p><xhtml:span style-id="s">Bold</xhtml:span></xhtml:p></html></notes></topic>
            <topic id="c"><title>C</title><notes><plain>Link</plain><html><xhtml:p><xhtml:a xlink:href="https://example.com">Link</xhtml:a></xhtml:p></html></notes></topic>
            <topic id="d"><title>D</title><notes><plain>Picture</plain><html><xhtml:p><xhtml:img xhtml:src="xap:attachments/p.png"/></xhtml:p></html></notes></topic>
            """
        let result = try XMindImport(data: xmind8(content(topics)))
        #expect(try ["A", "B", "C", "D"].map { try named($0, in: result.map).note } == ["Plain", "Bold", "Link", "Picture"])
        #expect(result.skipped == ["Note formatting": 3])
    }

    /// A file that names another file as an entity must not get Mindy to read that file.
    @Test func anExternalEntityIsNotLoaded() throws {
        let secret = FileManager.default.temporaryDirectory.appending(path: "mindy-entity-\(UUID().uuidString).txt")
        try Data("SECRET".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }
        let xml = content(#"<topic id="a"><title>&secret;</title></topic>"#)
            .replacingOccurrences(
                of: #"standalone="no"?>"#,
                with: #"standalone="no"?><!DOCTYPE xmap-content [<!ENTITY secret SYSTEM "\#(secret.absoluteString)">]>"#
            )
        let map = try? MindMap(xmind: xmind8(xml))
        #expect(!(map?.nodes.values.contains { $0.title.contains("SECRET") } ?? false))
    }

    @Test func contentXMLThatIsNotXMLIsRejectedWithItsReason() throws {
        let error = #expect(throws: XMindReadError.self) { try MindMap(xmind: xmind8("<xmap-content><sheet>")) }
        guard case .unreadableContent? = error else {
            Issue.record("Expected unreadableContent, got \(String(describing: error))")
            return
        }
    }
}
