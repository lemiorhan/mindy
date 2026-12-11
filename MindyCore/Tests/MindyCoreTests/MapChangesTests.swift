import CoreGraphics
import Testing
@testable import MindyCore

@Suite("Changed nodes")
struct MapChangesTests {
    @Test func addedRetitledAndNewlyLinkedNodesAreChangedAndDeletedOrUntouchedOnesAreNot() throws {
        var old = costsMap()
        let costs = NodeID(value: 1), rent = NodeID(value: 2)
        let food = old.tab(from: costs)
        let car = old.tab(from: costs)
        let gym = old.tab(from: costs)
        // A pinned node keeps its place when it gets a second structural link, so only
        // the links tell that it changed.
        old.pin(car, at: CGPoint(x: 300, y: 40))

        var new = old
        new.setTitle("Rent and bills", of: rent)
        let fuel = new.tab(from: car)
        try new.setStructural(true, link: try new.drawLink(from: food, to: car), places: [:])
        try new.drawLink(from: car, to: food)
        new.deleteNodes([gym])

        #expect(new.changedNodes(since: old) == [rent, car, fuel])
        #expect(old.changedNodes(since: old).isEmpty)
    }
}
