import CoreGraphics
import Testing
@testable import MindyCore

private let unused = CGPoint(x: -1, y: -1)

private struct Pair: Hashable {
    let source: NodeID
    let target: NodeID
}

private func pairs(_ map: MindMap) -> Set<Pair> {
    Set(map.links.map { Pair(source: $0.source, target: $0.target) })
}

/// p1 gives structural links to x and y, in that order. p2 gives them to w and x.
private struct TwoSources {
    var map = MindMap()
    let p1: NodeID
    let p2: NodeID
    let w: NodeID
    let x: NodeID
    let y: NodeID
    static let xPlace = CGPoint(x: 50, y: 60)

    init() throws {
        p1 = map.addFreeNode(at: CGPoint(x: 0, y: 0))
        p2 = map.addFreeNode(at: CGPoint(x: 0, y: 500))
        x = map.tab(from: p1)
        y = map.tab(from: p1)
        w = map.tab(from: p2)
        let link = try map.drawLink(from: p2, to: x)
        try map.setStructural(true, link: link, places: [x: Self.xPlace])
    }
}

@Suite("Editing rules")
struct EditingRulesTests {
    @Test func tabOpensANodeThatReceivesAStructuralLinkFromTheSelectedNode() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let child = map.tab(from: center)
        #expect(map.structuralSources(of: child) == [center])
        #expect(pairs(map) == [Pair(source: center, target: child)])
        #expect(map.nodes[child]?.position == nil)
    }

    @Test func tabPutsTheNewNodeAtTheEndOfTheOrder() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        let c = map.tab(from: center)
        #expect(map.structuralTargets(of: center) == [a, b, c])
    }

    @Test func enterOpensANodeThatReceivesLinksFromEverySourceOfTheSelectedNode() throws {
        var s = try TwoSources()
        let n = s.map.enter(from: s.x, placeIfPinned: CGPoint(x: 5, y: 5))
        #expect(Set(s.map.structuralSources(of: n)) == [s.p1, s.p2])
    }

    @Test func enterPutsTheNewNodeRightAfterTheSelectedNodeInEverySource() throws {
        var s = try TwoSources()
        let n = s.map.enter(from: s.x, placeIfPinned: CGPoint(x: 5, y: 5))
        #expect(s.map.structuralTargets(of: s.p1) == [s.x, n, s.y])
        #expect(s.map.structuralTargets(of: s.p2) == [s.w, s.x, n])
    }

    @Test func enterOnANodeWithSeveralSourcesPinsTheNewNode() throws {
        var s = try TwoSources()
        let n = s.map.enter(from: s.x, placeIfPinned: CGPoint(x: 5, y: 5))
        #expect(s.map.nodes[n]?.position == CGPoint(x: 5, y: 5))
    }

    @Test func enterOnANodeWithOneSourceLeavesTheNewNodeToTheLayout() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        let n = map.enter(from: a, placeIfPinned: unused)
        #expect(map.structuralTargets(of: center) == [a, n, b])
        #expect(map.nodes[n]?.position == nil)
    }

    @Test func enterOnACenterNodeActsLikeTab() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let a = map.tab(from: center)
        let n = map.enter(from: center, placeIfPinned: unused)
        #expect(map.structuralSources(of: n) == [center])
        #expect(map.structuralTargets(of: center) == [a, n])
    }

    @Test func enterOnAFreeNodeActsLikeTab() {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let n = map.enter(from: free, placeIfPinned: unused)
        #expect(map.structuralSources(of: n) == [free])
        #expect(map.nodes[n]?.position == nil)
    }

    @Test func reorderingInOneSourceLeavesTheOrderInTheOtherSourceAlone() throws {
        var s = try TwoSources()
        s.map.reorder(s.x, under: s.p1, to: 1)
        #expect(s.map.structuralTargets(of: s.p1) == [s.y, s.x])
        #expect(s.map.structuralTargets(of: s.p2) == [s.w, s.x])
    }

    @Test func reorderingMovesTheNodeToTheGivenPlaceInTheOrder() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        let d = map.tab(from: center)
        map.reorder(a, under: center, to: 2)
        #expect(map.structuralTargets(of: center) == [b, d, a])
        map.reorder(a, under: center, to: 1)
        #expect(map.structuralTargets(of: center) == [b, a, d])
        map.reorder(d, under: center, to: 0)
        #expect(map.structuralTargets(of: center) == [d, b, a])
    }

    @Test func reorderingUnpinsTheNode() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        _ = map.tab(from: center)
        let b = map.tab(from: center)
        map.pin(b, at: CGPoint(x: 9, y: 9))
        map.reorder(b, under: center, to: 0)
        #expect(map.nodes[b]?.position == nil)
    }

    @Test func reorderingANodeWithSeveralSourcesKeepsItPinned() throws {
        var s = try TwoSources()
        s.map.reorder(s.x, under: s.p1, to: 1)
        #expect(s.map.nodes[s.x]?.position == TwoSources.xPlace)
    }

    @Test func droppingANodeAwayFromItsSiblingsPinsItThere() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        map.pin(a, at: CGPoint(x: 30, y: 40))
        #expect(map.nodes[a]?.position == CGPoint(x: 30, y: 40))
    }

    @Test func unpinClearsThePlaceOfANodeWithOneStructuralLink() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        map.pin(a, at: CGPoint(x: 30, y: 40))
        map.unpin([a])
        #expect(map.nodes[a]?.position == nil)
    }

    @Test func unpinLeavesANodeWithSeveralStructuralLinksPinned() throws {
        var s = try TwoSources()
        s.map.unpin([s.x])
        #expect(s.map.nodes[s.x]?.position == TwoSources.xPlace)
    }

    @Test func unpinLeavesCenterAndFreeNodesWhereTheyAre() {
        var map = MindMap()
        let center = map.addFreeNode(at: CGPoint(x: 1, y: 2))
        map.markCenter(center, places: [:])
        let free = map.addFreeNode(at: CGPoint(x: 3, y: 4))
        map.unpin([center, free])
        #expect(map.nodes[center]?.position == CGPoint(x: 1, y: 2))
        #expect(map.nodes[free]?.position == CGPoint(x: 3, y: 4))
    }

    @Test func addingAFreeNodePutsANodeWithNoLinksAtThatPlace() {
        var map = MindMap()
        let free = map.addFreeNode(at: CGPoint(x: 70, y: 80))
        #expect(map.nodes[free]?.position == CGPoint(x: 70, y: 80))
        #expect(map.nodes[free]?.isCenter == false)
        #expect(map.links.isEmpty)
    }

    @Test func aLinkDrawnBetweenTwoNodesIsARelationshipLink() throws {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let b = map.addFreeNode(at: CGPoint(x: 100, y: 0))
        let link = try map.drawLink(from: a, to: b)
        #expect(map.link(link)?.isStructural == false)
        #expect(map.structuralSources(of: b).isEmpty)
    }

    @Test func aRelationshipLinkTakesTextAndAnEmptyTextRemovesIt() throws {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let b = map.addFreeNode(at: CGPoint(x: 100, y: 0))
        let link = try map.drawLink(from: a, to: b)
        try map.setText("feeds", ofLink: link)
        #expect(map.link(link)?.text == "feeds")
        try map.setText("", ofLink: link)
        #expect(map.link(link)?.text == nil)
    }

    @Test func aStructuralLinkTakesNoText() {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let b = map.tab(from: a)
        let link = map.links[0].id
        let before = map
        #expect(throws: EditRejection.textNeedsRelationshipLink) { try map.setText("feeds", ofLink: link) }
        #expect(map == before)
        #expect(map.structuralSources(of: b) == [a])
    }

    @Test func aRelationshipLinkThatJoinsTheStructureLosesItsText() throws {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let b = map.addFreeNode(at: CGPoint(x: 100, y: 0))
        let link = try map.drawLink(from: a, to: b)
        try map.setText("feeds", ofLink: link)
        try map.setStructural(true, link: link, places: [:])
        #expect(map.link(link)?.isStructural == true)
        #expect(map.link(link)?.text == nil)
    }

    @Test func aNodeCannotLinkToItself() {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let before = map
        #expect(throws: EditRejection.selfLink) { try map.drawLink(from: a, to: a) }
        #expect(map == before)
    }

    @Test func aSecondStructuralLinkBetweenTheSameTwoNodesIsRejected() throws {
        var map = MindMap()
        let a = map.addFreeNode(at: .zero)
        let b = map.tab(from: a)
        let link = try map.drawLink(from: a, to: b)
        let before = map
        #expect(throws: EditRejection.duplicateStructuralLink) {
            try map.setStructural(true, link: link, places: [b: unused])
        }
        #expect(map == before)
    }

    @Test func aLinkThatWouldCloseALoopCannotJoinTheStructure() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let b = map.tab(from: a)
        let d = map.tab(from: b)
        let link = try map.drawLink(from: d, to: a)
        let before = map
        #expect(throws: EditRejection.wouldCreateCycle) {
            try map.setStructural(true, link: link, places: [a: unused])
        }
        #expect(map == before)
    }

    @Test func aStructuralLinkToACenterNodeRemovesItsCenterMarkThemeAndTitle() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: CGPoint(x: 100, y: 100))
        map.markCenter(center, places: [:])
        try map.setCenterTitle("Sheet 1", of: center)
        try map.setOwnTheme(flowTheme("dark", palette: nil, subColorFlows: true), of: center)
        let other = map.addFreeNode(at: .zero)
        let link = try map.drawLink(from: other, to: center)
        try map.setStructural(true, link: link, places: [:])
        let node = try #require(map.nodes[center])
        #expect(!node.isCenter)
        #expect(node.centerTitle == nil)
        #expect(node.ownTheme == nil)
    }

    @Test func aCenterNodeThatReceivesAStructuralLinkJoinsTheLayoutAtTheEndOfTheOrder() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: CGPoint(x: 100, y: 100))
        map.markCenter(center, places: [:])
        let other = map.addFreeNode(at: .zero)
        let link = try map.drawLink(from: other, to: center)
        let a = map.tab(from: other)
        try map.setStructural(true, link: link, places: [:])
        #expect(map.structuralTargets(of: other) == [a, center])
        #expect(map.nodes[center]?.position == nil)
    }

    @Test func unmarkingACenterNodeClearsItsThemeAndTitle() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: CGPoint(x: 100, y: 100))
        map.markCenter(center, places: [:])
        try map.setCenterTitle("Sheet 1", of: center)
        try map.setOwnTheme(flowTheme("dark", palette: nil, subColorFlows: true), of: center)
        map.unmarkCenter(center)
        let node = try #require(map.nodes[center])
        #expect(!node.isCenter)
        #expect(node.centerTitle == nil)
        #expect(node.ownTheme == nil)
        #expect(node.position == CGPoint(x: 100, y: 100))
    }

    @Test func unmarkingAFreeNodeThatIsNotACenterKeepsItsOwnTheme() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        try map.setOwnTheme(flowTheme("dark", palette: nil, subColorFlows: true), of: free)
        map.unmarkCenter(free)
        #expect(map.nodes[free]?.ownTheme == ThemeID("dark"))
    }

    @Test func aFreeNodeWithItsOwnThemeLosesItWhenItReceivesAStructuralLink() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let free = map.addFreeNode(at: CGPoint(x: 300, y: 300))
        try map.setOwnTheme(flowTheme("dark", palette: nil, subColorFlows: true), of: free)
        let link = try map.drawLink(from: center, to: free)
        try map.setStructural(true, link: link, places: [:])
        #expect(map.nodes[free]?.ownTheme == nil)
    }

    @Test func aFreeNodeThatReceivesAStructuralLinkJoinsTheLayoutAtTheEndOfTheOrder() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let free = map.addFreeNode(at: CGPoint(x: 300, y: 300))
        let link = try map.drawLink(from: center, to: free)
        let a = map.tab(from: center)
        try map.setStructural(true, link: link, places: [:])
        #expect(map.structuralTargets(of: center) == [a, free])
        #expect(map.nodes[free]?.position == nil)
    }

    @Test func aNodeThatReceivesASecondStructuralLinkIsPinnedWhereItIs() throws {
        let s = try TwoSources()
        #expect(s.map.nodes[s.x]?.position == TwoSources.xPlace)
    }

    @Test func aNodeThatDropsToOneStructuralLinkStaysPinnedWhereItIs() throws {
        var deleted = try TwoSources()
        let deletedLink = deleted.map.links.first { $0.source == deleted.p2 && $0.target == deleted.x }!.id
        deleted.map.deleteLinks([deletedLink], places: [:])
        #expect(deleted.map.structuralSources(of: deleted.x) == [deleted.p1])
        #expect(deleted.map.nodes[deleted.x]?.position == TwoSources.xPlace)

        var demoted = try TwoSources()
        let demotedLink = demoted.map.links.first { $0.source == demoted.p2 && $0.target == demoted.x }!.id
        try demoted.map.setStructural(false, link: demotedLink, places: [:])
        #expect(demoted.map.structuralSources(of: demoted.x) == [demoted.p1])
        #expect(demoted.map.nodes[demoted.x]?.position == TwoSources.xPlace)
    }

    @Test func aNodeWhoseLastStructuralLinkLeavesTheStructureBecomesFreeWhereItIs() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let link = try #require(map.links.first).id
        try map.setStructural(false, link: link, places: [center: .zero, a: CGPoint(x: 20, y: 30)])
        #expect(map.structuralSources(of: a).isEmpty)
        #expect(map.link(link)?.isStructural == false)
        #expect(map.nodes[a]?.position == CGPoint(x: 20, y: 30))
    }

    @Test func aNodeWhoseLastStructuralLinkIsDeletedBecomesFreeWhereItIs() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let link = try #require(map.links.first).id
        map.deleteLinks([link], places: [center: .zero, a: CGPoint(x: 20, y: 30)])
        #expect(map.links.isEmpty)
        #expect(map.nodes[a]?.position == CGPoint(x: 20, y: 30))
    }

    @Test func markingANodeWithStructuralLinksAsCenterTurnsThemIntoRelationshipLinks() throws {
        var s = try TwoSources()
        s.map.markCenter(s.y, places: [s.y: CGPoint(x: 7, y: 8)])
        #expect(s.map.nodes[s.y]?.isCenter == true)
        #expect(s.map.structuralSources(of: s.y).isEmpty)
        #expect(s.map.links.contains { $0.source == s.p1 && $0.target == s.y && !$0.isStructural })
        #expect(s.map.nodes[s.y]?.position == CGPoint(x: 7, y: 8))
    }

    /// center → a → b, center → d, a → e and d → e are structural; b → d is a relationship link.
    private func diamond() throws -> (map: MindMap, center: NodeID, a: NodeID, b: NodeID, d: NodeID, e: NodeID) {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let b = map.tab(from: a)
        let d = map.tab(from: center)
        let e = map.tab(from: a)
        let shared = try map.drawLink(from: d, to: e)
        try map.setStructural(true, link: shared, places: [e: CGPoint(x: 1, y: 2)])
        try map.drawLink(from: b, to: d)
        return (map, center, a, b, d, e)
    }

    @Test func deletingANodeDeletesWhatIsReachableOnlyThroughIt() throws {
        var s = try diamond()
        s.map.deleteNodes([s.a])
        #expect(Set(s.map.nodes.keys) == [s.center, s.d, s.e])
        #expect(pairs(s.map) == [Pair(source: s.center, target: s.d), Pair(source: s.d, target: s.e)])
    }

    @Test func deletingSeveralNodesDeletesANodeWhoseSourcesAreAllDeleted() throws {
        var s = try diamond()
        s.map.deleteNodes([s.a, s.d])
        #expect(Set(s.map.nodes.keys) == [s.center])
        #expect(s.map.links.isEmpty)
    }

    @Test func titleAndColorsCanBeSet() throws {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let link = try #require(map.links.first).id
        let red = RGBAColor(red: 1, green: 0, blue: 0)
        map.setTitle("Payments", of: a)
        map.setStyle(NodeStyle(fill: red, text: red, border: red), of: a)
        map.setStyle(LinkStyle(color: red), ofLink: link)
        #expect(map.nodes[a]?.title == "Payments")
        #expect(map.nodes[a]?.style == NodeStyle(fill: red, text: red, border: red))
        #expect(map.link(link)?.style == LinkStyle(color: red))
    }

    @Test func aMarkerReplacesTheMarkerOfItsFamilyAndTogglesItself() {
        var map = MindMap()
        let node = map.addFreeNode(at: .zero)
        let red = Marker(id: "flag-red")!, blue = Marker(id: "flag-blue")!, star = Marker(id: "star-red")!

        map.toggleMarker(red, of: node)
        map.toggleMarker(star, of: node)
        map.toggleMarker(blue, of: node)
        #expect(map.nodes[node]?.markers == [star, blue])
        map.toggleMarker(blue, of: node)
        #expect(map.nodes[node]?.markers == [star])
    }

    @Test func anEmptyNoteOrWebAddressRemovesIt() {
        var map = MindMap()
        let node = map.addFreeNode(at: .zero)
        map.setNote("Due Friday", of: node)
        map.setWebAddress("https://example.com", of: node)
        #expect(map.nodes[node]?.note == "Due Friday")
        #expect(map.nodes[node]?.webAddress == "https://example.com")

        map.setNote("", of: node)
        map.setWebAddress("", of: node)
        #expect(map.nodes[node]?.note == nil)
        #expect(map.nodes[node]?.webAddress == nil)
    }

    @Test func runsOfTheSameFormatMergeAndEmptyRunsGo() {
        var map = MindMap()
        let node = map.addFreeNode(at: .zero)
        let bold = TextFormat(fontWeight: 700)
        map.setTitle([
            TitleRun(text: "Pay", format: bold), TitleRun(text: "", format: TextFormat(italic: true)),
            TitleRun(text: "ments", format: bold), TitleRun(text: " due"),
        ], of: node)

        #expect(map.nodes[node]?.title == "Payments due")
        #expect(map.nodes[node]?.titleRuns == [TitleRun(text: "Payments", format: bold), TitleRun(text: " due")])
    }

    @Test func foldingSetsAndClearsTheFoldedFlag() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.setFolded(true, node: center)
        #expect(map.nodes[center]?.isFolded == true)
        map.setFolded(false, node: center)
        #expect(map.nodes[center]?.isFolded == false)
    }

    @Test func onlyACenterNodeCanHaveACenterTitle() {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let before = map
        #expect(throws: EditRejection.centerTitleNeedsCenter) { try map.setCenterTitle("X", of: free) }
        #expect(map == before)
    }

    @Test func aNodeThatReceivesAStructuralLinkCannotChooseItsOwnTheme() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let a = map.tab(from: center)
        let before = map
        #expect(throws: EditRejection.ownThemeNeedsCenterOrFreeNode) {
            try map.setOwnTheme(flowTheme("dark", palette: nil, subColorFlows: true), of: a)
        }
        #expect(map == before)
    }

    @Test func onlyACenterOrAFreeNodeCanChooseTheMap() throws {
        var map = MindMap()
        let free = map.addFreeNode(at: .zero)
        let a = map.tab(from: free)
        let before = map
        #expect(throws: EditRejection.mapLayoutNeedsCenterOrFreeNode) {
            try map.setOwnLayout(.map(.balanced), of: a)
        }
        #expect(map == before)

        try map.setOwnLayout(.orgChart, of: a)
        try map.setOwnLayout(.map(.unbalanced(rightCount: 0)), of: free)
        #expect(map.nodes[a]?.ownLayout == .orgChart)
        #expect(map.nodes[free]?.ownLayout == .map(.unbalanced(rightCount: 0)))
    }

    @Test func aNodeFreedFromBelowAnOrgChartBecomesAnOrgChart() throws {
        var map = MindMap()
        let source = map.addFreeNode(at: .zero)
        try map.setOwnLayout(.orgChart, of: source)
        let a = map.tab(from: source)
        let link = try #require(map.links.first).id
        try map.setStructural(false, link: link, places: [source: .zero, a: CGPoint(x: 0, y: 60)])
        #expect(map.isFree(a))
        #expect(map.nodes[a]?.ownLayout == .orgChart)
    }

    @Test func aFreeNodeLosesTheLayoutItChoseWhenItReceivesAStructuralLink() throws {
        var map = MindMap()
        let source = map.addFreeNode(at: .zero)
        let free = map.addFreeNode(at: CGPoint(x: 300, y: 300))
        try map.setOwnLayout(.logicLeft, of: free)
        let link = try map.drawLink(from: source, to: free)
        try map.setStructural(true, link: link, places: [:])
        #expect(map.nodes[free]?.ownLayout == nil)
    }

    @Test func reorderingWithARightCountMakesTheSourceAnUnbalancedMap() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.markCenter(center, places: [:])
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        map.reorder(a, under: center, to: 1, rightCount: 0)
        #expect(map.structuralTargets(of: center) == [b, a])
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: 0)))
    }

    @Test func inAnUnbalancedMapWithEveryNodeOnTheRightANewLastNodeGoesRightToo() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        map.tab(from: center)
        map.nodes[center]!.ownLayout = .map(.unbalanced(rightCount: 1))
        map.tab(from: center)
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: 2)))
    }

    /// a stands on the right and b on the left. A node added after b joins the left, one
    /// added after a joins the right, and one that comes first goes right. Deleting a
    /// leaves b on the left.
    @Test func inAnUnbalancedMapANewNodeTakesTheSideOfTheNodeBeforeIt() {
        var map = MindMap()
        let center = map.addFreeNode(at: .zero)
        let pinned = map.tab(from: center)
        let a = map.tab(from: center)
        let b = map.tab(from: center)
        map.pin(pinned, at: CGPoint(x: 300, y: 300))
        map.nodes[center]!.ownLayout = .map(.unbalanced(rightCount: 1))

        let c = map.tab(from: center)
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: 1)))
        let d = map.enter(from: a, placeIfPinned: unused)
        #expect(map.structuralTargets(of: center) == [pinned, a, d, b, c])
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: 2)))
        map.unpin([pinned])
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: 3)))
        map.deleteNodes([a])
        #expect(map.nodes[center]?.ownLayout == .map(.unbalanced(rightCount: 2)))
    }
}
