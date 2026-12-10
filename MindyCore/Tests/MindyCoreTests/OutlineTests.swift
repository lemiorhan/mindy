import CoreGraphics
import Testing
@testable import MindyCore

/// Node and link ids share one counter, so the ids below follow the order things are made.
private struct Sample {
    var map = MindMap()
    let center: NodeID
    let costs: NodeID

    init() throws {
        center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        costs = map.tab(from: center)
        let rent = map.tab(from: costs)
        let tax = map.tab(from: center)
        let vat = map.tab(from: tax)
        let free = map.addFreeNode(at: CGPoint(x: 0, y: 400))
        let shared = try map.drawLink(from: free, to: rent)
        try map.setStructural(true, link: shared, places: [rent: CGPoint(x: 1, y: 1)])
        let paid = try map.drawLink(from: rent, to: tax)
        try map.setText("Paid from", ofLink: paid)
        try map.drawLink(from: costs, to: free)
        try map.drawLink(from: vat, to: free)
        for (id, title) in [(center, "Budget plan"), (costs, "Costs"), (rent, "Rent"), (tax, "Tax"), (vat, "VAT"), (free, "Loose \"note\"")] {
            map.setTitle(title, of: id)
        }
        try map.setCenterTitle("Sheet one", of: center)
        map.toggleMarker(Marker(id: "priority-1")!, of: center)
        map.setNote("Paid\nmonthly", of: costs)
        map.setWebAddress("https://example.com/a", of: costs)
        map.setFolded(true, node: tax)
    }
}

@Suite("Outline")
struct OutlineTests {
    @Test func theOutlineWritesEachNodeUnderItsSourceOnceAndTheRelationshipLinksApart() throws {
        let s = try Sample()
        let outline = s.map.outline(selection: [s.center], linkSelection: [LinkID(value: 3), LinkID(value: 13)])
        #expect(outline == #"""
            Nodes:
            - 1 "Budget plan" (center, center title "Sheet one", selected)
              markers: priority-1
              - 2 "Costs" (link 3 selected)
                note: "Paid\nmonthly"
                web address: "https://example.com/a"
                - 4 "Rent" (link 5, also under 10)
              - 6 "Tax" (link 7, folded)
                - 8 "VAT" (link 9)
            - 10 "Loose \"note\"" (free)
              - 4 "Rent" (link 11, shown above)

            Relationship links:
            - 12 from 4 to 6 (text "Paid from")
            - 13 from 2 to 10 (selected)
            - 14 from 8 to 10
            """#)
    }

    @Test func theOutlineUnderANodeHasItsNodesAndTheRelationshipLinksTouchingThem() throws {
        let s = try Sample()
        #expect(s.map.outline(under: s.costs) == #"""
            Nodes:
            - 2 "Costs"
              note: "Paid\nmonthly"
              web address: "https://example.com/a"
              - 4 "Rent" (link 5, also under 10)

            Relationship links:
            - 12 from 4 to 6 (text "Paid from")
            - 13 from 2 to 10
            """#)
        #expect(s.map.outline(under: NodeID(value: 999)) == nil)
    }

    @Test func anEmptyMapHasNoNodesAndNoLinks() {
        #expect(MindMap().outline() == "Nodes: none\n\nRelationship links: none")
    }
}
