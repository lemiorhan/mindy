import Foundation
import Testing
@testable import MindyCore

private func node(_ id: Int) -> NodeRef { .node(NodeID(value: id)) }
private func link(_ id: Int) -> LinkID { LinkID(value: id) }

/// One change of each kind as Claude writes it, and what it means. Written by hand, not
/// read from the decoder or the schema.
private let examples: [(json: String, change: MapChange)] = [
    (#"{"change":"addNode","under":4,"title":"Rent","label":"rent"}"#, .addNode(under: node(4), title: "Rent", label: "rent")),
    (#"{"change":"addCenterNode","title":"Budget"}"#, .addCenterNode(title: "Budget", label: nil)),
    (#"{"change":"addFreeNode","title":"Later","label":"later"}"#, .addFreeNode(title: "Later", label: "later")),
    (#"{"change":"deleteNodes","nodes":[4,"rent","12"]}"#, .deleteNodes([node(4), .label("rent"), node(12)])),
    (#"{"change":"move","node":"rent","under":2}"#, .move(.label("rent"), under: node(2))),
    (#"{"change":"reorder","node":6,"under":2,"to":0}"#, .reorder(node(6), under: node(2), to: 0)),
    (#"{"change":"setTitle","node":6,"title":"Ğüşıöç"}"#, .setTitle(node(6), "Ğüşıöç")),
    (#"{"change":"setNote","node":6,"note":null}"#, .setNote(node(6), nil)),
    (#"{"change":"setWebAddress","node":6,"webAddress":"https://example.com"}"#, .setWebAddress(node(6), "https://example.com")),
    (#"{"change":"addMarker","node":6,"marker":"priority-1"}"#, .addMarker(node(6), "priority-1")),
    (#"{"change":"removeMarker","node":6,"marker":"flag-red"}"#, .removeMarker(node(6), "flag-red")),
    (#"{"change":"setFolded","node":6,"folded":true}"#, .setFolded(node(6), true)),
    (#"{"change":"markCenter","node":10}"#, .markCenter(node(10))),
    (#"{"change":"drawLink","from":4,"to":"rent","isStructural":false,"text":"Paid from"}"#,
     .drawLink(from: node(4), to: .label("rent"), isStructural: false, text: "Paid from")),
    (#"{"change":"setStructural","link":12,"isStructural":true}"#, .setStructural(link(12), true)),
    (#"{"change":"setText","link":"12","text":"Feeds"}"#, .setText(link(12), "Feeds")),
    (#"{"change":"deleteLinks","links":[12,13]}"#, .deleteLinks([link(12), link(13)])),
]

private func decode(_ text: String) throws -> [MapChange] {
    try MapChange.list(from: JSON(data: Data("[\(text)]".utf8)))
}

private func caseName(_ change: MapChange) -> String {
    Mirror(reflecting: change).children.first?.label ?? "\(change)"
}

@Suite("Map changes as JSON")
struct MapChangeJSONTests {
    @Test(arguments: examples.indices)
    func eachKindOfChangeReadsAsWritten(index: Int) throws {
        #expect(try decode(examples[index].json) == [examples[index].change])
    }

    @Test func theExamplesTheSchemaAndTheChangesNameTheSameKinds() {
        let inExamples = examples.map { caseName($0.change) }
        let kinds = [
            "addNode", "addCenterNode", "addFreeNode", "deleteNodes", "move", "reorder", "setTitle", "setNote",
            "setWebAddress", "addMarker", "removeMarker", "setFolded", "markCenter", "drawLink", "setStructural",
            "setText", "deleteLinks",
        ]
        #expect(inExamples == kinds)
        #expect(MapChange.schemas.map(\.kind) == kinds)
        #expect(examples.map { try? JSON(data: Data($0.json.utf8))["change"]?.string } == kinds)
    }

    /// Each example has every field its kind's schema requires, and no field the schema
    /// does not name.
    @Test func eachExampleFitsItsKindsSchema() throws {
        for (text, _) in examples {
            let json = try JSON(data: Data(text.utf8))
            let schema = try #require(MapChange.schemas.first { $0.kind == json["change"]?.string }).json
            guard case .object(let fields) = json, case .object(let properties)? = schema["properties"],
                  case .array(let required)? = schema["required"] else {
                Issue.record("\(text) or its schema is not an object")
                continue
            }
            #expect(Set(fields.keys).isSubset(of: properties.keys), "\(text)")
            #expect(required.compactMap(\.string).allSatisfy { fields[$0] != nil }, "\(text)")
            #expect(schema["additionalProperties"] == false)
        }
    }

    @Test func theMarkerSchemaListsEveryMarkerMindyDraws() throws {
        let schema = try #require(MapChange.schemas.first { $0.kind == "addMarker" }).json
        guard case .array(let names)? = schema["properties"]?["marker"]?["enum"] else {
            Issue.record("no marker list")
            return
        }
        #expect(names.compactMap(\.string) == Marker.all.map(\.id))
        #expect(names.count > 30)
    }

    @Test func aStringOfDigitsIsAnIdAndAnyOtherStringIsALabel() throws {
        #expect(try decode(#"{"change":"markCenter","node":"007"}"#) == [.markCenter(node(7))])
        #expect(try decode(#"{"change":"markCenter","node":"n7"}"#) == [.markCenter(.label("n7"))])
        #expect(try decode(#"{"change":"markCenter","node":"٣"}"#) == [.markCenter(.label("٣"))])
    }

    @Test(arguments: [
        (#"{"change":"addNode","title":"A"}"#, #""under" is missing."#),
        (#"{"change":"addNode","under":1,"title":2}"#, #""title" must be a string."#),
        (#"{"change":"addNode","under":1.5,"title":"A"}"#, #""under" must be a node id or a label."#),
        (#"{"change":"addNode","under":1,"title":"A","lable":"a"}"#, #""lable" is not a field of addNode."#),
        (#"{"change":"addNode","under":1,"title":"A","label":"12"}"#,
         #""label" must not be only digits, because digits name a node id: "12"."#),
        (#"{"change":"setFolded","node":1,"folded":"yes"}"#, #""folded" must be true or false."#),
        (#"{"change":"reorder","node":1,"under":2,"to":"first"}"#, #""to" must be a whole number."#),
        (#"{"change":"setNote","node":1}"#, #""note" is missing."#),
        (#"{"change":"setNote","node":1,"note":3}"#, #""note" must be a string or null."#),
        (#"{"change":"deleteNodes","nodes":[1,true]}"#, #""nodes" must be a list of node ids or labels."#),
        (#"{"change":"deleteLinks","links":["a"]}"#, #""links" must be a list of link ids."#),
        (#"{"change":"setText","link":"x","text":null}"#, #""link" must be a link id."#),
        (#"{"title":"A"}"#, #"A change must be an object with a "change" field."#),
        (#""addNode""#, #"A change must be an object with a "change" field."#),
    ])
    func anUnreadableChangeSaysWhichFieldAndWhy(text: String, reason: String) {
        #expect(throws: MapChangeReadError(part: 1, reason: reason)) {
            try MapChange.list(from: JSON(data: Data(#"[{"change":"markCenter","node":1},\#(text)]"#.utf8)))
        }
    }

    @Test func anUnknownKindNamesTheKindsThereAre() throws {
        let json = try JSON(data: Data(#"[{"change":"addTopic","title":"A"}]"#.utf8))
        do {
            _ = try MapChange.list(from: json)
            Issue.record("read an unknown kind")
        } catch {
            #expect(error.part == 0)
            #expect(error.reason.hasPrefix(#""addTopic" is not a change. The changes are addNode, addCenterNode, "#))
            #expect(error.reason.hasSuffix("deleteLinks."))
        }
    }

    @Test func theMessageCountsChangesFromOne() {
        #expect(MapChangeReadError(part: 2, reason: "\"under\" is missing.").message
            == "Change 3 could not be read: \"under\" is missing. Nothing was changed.")
    }
}
