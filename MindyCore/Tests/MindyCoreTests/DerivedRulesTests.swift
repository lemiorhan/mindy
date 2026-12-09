import CoreGraphics
import Testing
@testable import MindyCore

private let red = RGBAColor(red: 1, green: 0, blue: 0)
private let green = RGBAColor(red: 0, green: 1, blue: 0)
private let dark = flowTheme("dark", palette: nil, subColorFlows: true)
private let light = flowTheme("light", palette: nil, subColorFlows: true)

private func newCenter(_ map: inout MindMap) -> NodeID {
    let id = map.addFreeNode(at: .zero)
    map.markCenter(id, places: [:])
    return id
}

@discardableResult
private func connect(_ map: inout MindMap, _ source: NodeID, _ target: NodeID) throws -> LinkID {
    let link = try map.drawLink(from: source, to: target)
    try map.setStructural(true, link: link, places: [target: CGPoint(x: 7, y: 7)])
    return link
}

/// ADR 0002: Risk draws a link to Fraud, which sits in Payment's branch.
private struct PaymentRiskFraud {
    var map = MindMap()
    let center: NodeID
    let payment: NodeID
    let risk: NodeID
    let fraud: NodeID
    let paymentToFraud: LinkID
    let riskToFraud: LinkID

    init() throws {
        center = newCenter(&map)
        payment = map.tab(from: center)
        risk = map.tab(from: center)
        fraud = map.tab(from: payment)
        paymentToFraud = map.links.last!.id
        riskToFraud = try map.drawLink(from: risk, to: fraud)
    }
}

@Suite("Derived rules")
struct DerivedRulesTests {
    // MARK: ADR 0002

    @Test func aRelationshipLinkFromRiskLeavesFraudInPaymentsBranch() throws {
        var s = try PaymentRiskFraud()
        let flow = s.map.colorFlow()
        #expect(flow.nodes[s.fraud] == .palette(0))
        #expect(flow.links[s.riskToFraud] == .relationship)
        #expect(!s.map.isPinned(s.fraud))
        s.map.setFolded(true, node: s.payment)
        #expect(s.map.hiddenNodes() == [s.fraud])
    }

    @Test func aStructuralLinkFromRiskTakesFraudsColorPinsItAndKeepsItVisible() throws {
        var s = try PaymentRiskFraud()
        try s.map.setStructural(true, link: s.riskToFraud, places: [s.fraud: CGPoint(x: 3, y: 4)])
        let flow = s.map.colorFlow()
        #expect(flow.nodes[s.fraud] == .theme(.sub))
        #expect(flow.links[s.paymentToFraud] == .theme(.sub))
        #expect(flow.links[s.riskToFraud] == .theme(.sub))
        #expect(s.map.isPinned(s.fraud))
        s.map.setFolded(true, node: s.payment)
        #expect(s.map.hiddenNodes() == [])
    }

    // MARK: Level

    @Test func levelsFollowTheDistanceFromTheCenter() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        let d = map.tab(from: b)
        #expect(map.levels() == [c: .center, a: .main, b: .sub, d: .sub])
    }

    @Test func aFreeNodeAndWhatIsUnderItAreFreeAndSub() {
        var map = MindMap()
        let f = map.addFreeNode(at: .zero)
        let a = map.tab(from: f)
        let b = map.tab(from: a)
        #expect(map.levels() == [f: .free, a: .sub, b: .sub])
    }

    @Test func theNearerOfTwoDistancesToACenterCounts() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let x = map.tab(from: a)
        try connect(&map, c, x)
        #expect(map.levels()[x] == .main)
    }

    @Test func theDistanceToTheNearestOfSeveralCentersCounts() throws {
        var map = MindMap()
        let c1 = newCenter(&map)
        let c2 = newCenter(&map)
        let a = map.tab(from: c1)
        let x = map.tab(from: a)
        try connect(&map, c2, x)
        #expect(map.levels()[x] == .main)
    }

    @Test func aNodeUnderAFreeNodeIsMainWhenACenterAlsoGivesItALink() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let f = map.addFreeNode(at: .zero)
        let y = map.tab(from: f)
        try connect(&map, c, y)
        let a = map.tab(from: c)
        let z = map.tab(from: f)
        try connect(&map, a, z)
        #expect(map.levels()[y] == .main)
        #expect(map.levels()[z] == .sub)
    }

    @Test func relationshipLinksChangeNeitherLevelNorTheme() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        let f = map.addFreeNode(at: .zero)
        try map.setOwnTheme(dark, of: f)
        try map.drawLink(from: c, to: b)
        try map.drawLink(from: f, to: b)
        #expect(map.levels()[b] == .sub)
        #expect(map.resolvedThemes()[b] == nil)
    }

    // MARK: Folding

    @Test func foldingHidesWhatIsReachableOnlyThroughTheNode() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        map.tab(from: c)
        let b = map.tab(from: a)
        let d = map.tab(from: b)
        map.setFolded(true, node: a)
        #expect(map.hiddenNodes() == [b, d])
    }

    @Test func aNodeReachableThroughAnotherOpenPathStaysVisible() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        let x = map.tab(from: a)
        let onlyUnderA = map.tab(from: a)
        try connect(&map, b, x)
        map.setFolded(true, node: a)
        #expect(map.hiddenNodes() == [onlyUnderA])
    }

    @Test func aNodeWhoseOtherSourceIsUnderTheFoldedNodeIsHidden() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let y = map.tab(from: a)
        let z = map.tab(from: y)
        try connect(&map, a, z)
        map.setFolded(true, node: a)
        #expect(map.hiddenNodes() == [y, z])
    }

    @Test func aNodeWhoseOtherPathRunsThroughASecondFoldedNodeIsHidden() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        let x = map.tab(from: a)
        try connect(&map, b, x)
        map.setFolded(true, node: a)
        map.setFolded(true, node: b)
        #expect(map.hiddenNodes() == [x])
    }

    @Test func foldingACenterHidesEverythingUnderIt() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        map.addFreeNode(at: .zero)
        map.setFolded(true, node: c)
        #expect(map.hiddenNodes() == [a, b])
    }

    @Test func unfoldingShowsTheNodesAgain() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        map.tab(from: a)
        map.setFolded(true, node: a)
        map.setFolded(false, node: a)
        #expect(map.hiddenNodes() == [])
    }

    // MARK: Color flow

    @Test func mainNodesTakePaletteColorsInTheirOrder() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        let d = map.tab(from: c)
        let flow = map.colorFlow()
        #expect(flow.nodes == [c: .theme(.center), a: .palette(0), b: .palette(1), d: .palette(2)])
    }

    /// Mindy's theme has a palette, and its main level does not let colors flow.
    @Test func theMapsSettingDecidesWhetherMainNodesTakePaletteColors() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        #expect(map.colorFlow().nodes == [c: .theme(.center), a: .palette(0), b: .palette(0)])

        map.setMainNodesUsePalette(false)
        #expect(map.colorFlow().nodes == [c: .theme(.center), a: .theme(.main), b: .theme(.main)])

        map.setDefaultTheme(dark)
        map.setMainNodesUsePalette(nil)
        #expect(map.colorFlow().nodes == [c: .theme(.center), a: .theme(.main), b: .theme(.main)])

        map.setMainNodesUsePalette(true)
        #expect(map.colorFlow().nodes == [c: .theme(.center), a: .palette(0), b: .palette(0)])
        #expect(map.looks().nodes[a]?.color == RGBAColor(red: 0.89, green: 0.34, blue: 0.3))
    }

    @Test func reorderingChangesTheMainNodesPaletteColor() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        map.reorder(b, under: c, to: 0)
        let flow = map.colorFlow()
        #expect(flow.nodes[a] == .palette(1))
        #expect(flow.nodes[b] == .palette(0))
    }

    @Test func aNodeWithoutItsOwnColorTakesTheColorOfItsSource() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        let d = map.tab(from: b)
        let flow = map.colorFlow()
        #expect(flow.nodes[b] == .palette(0))
        #expect(flow.nodes[d] == .palette(0))
    }

    @Test func aNodesOwnColorWinsAndFlowsOn() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        let d = map.tab(from: b)
        map.setColor(green, of: b)
        let flow = map.colorFlow()
        #expect(flow.nodes[a] == .palette(0))
        #expect(flow.nodes[b] == .own(green))
        #expect(flow.nodes[d] == .own(green))
    }

    @Test func aFillTextOrBorderChosenByHandIsNotTheNodesColor() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        map.setStyle(NodeStyle(fill: red, text: red, border: red), of: a)
        let flow = map.colorFlow()
        #expect(flow.nodes[a] == .palette(0))
        #expect(flow.nodes[b] == .palette(0))
    }

    @Test func aSubNodeTakesTheThemesColorWhenItsThemeStopsTheFlow() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        let d = map.tab(from: b)
        map.setColor(green, of: b)
        try map.setOwnTheme(flowTheme("still", palette: nil, subColorFlows: false), of: c)
        let flow = map.colorFlow()
        #expect(flow.nodes == [c: .theme(.center), a: .theme(.main), b: .own(green), d: .theme(.sub)])
    }

    @Test func mainNodesTakeTheThemesColorWhenTheThemeHasNoPalette() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        try map.setOwnTheme(dark, of: c)
        let flow = map.colorFlow()
        #expect(flow.nodes[a] == .theme(.main))
        #expect(flow.nodes[b] == .theme(.main))
    }

    @Test func aCentersOwnColorDoesNotFlowToItsMainNodes() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        map.setColor(red, of: c)
        let flow = map.colorFlow()
        #expect(flow.nodes[c] == .own(red))
        #expect(flow.nodes[a] == .palette(0))
    }

    @Test func aNodeWithSeveralSourcesTakesNoColorAndNeitherDoesWhatIsUnderIt() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        let x = map.tab(from: a)
        try connect(&map, b, x)
        let under = map.tab(from: x)
        let flow = map.colorFlow()
        #expect(flow.nodes[x] == .theme(.sub))
        #expect(flow.nodes[under] == .theme(.sub))
    }

    @Test func aNodeWithSeveralSourcesKeepsItsOwnColor() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        let x = map.tab(from: a)
        try connect(&map, b, x)
        map.setColor(red, of: x)
        #expect(map.colorFlow().nodes[x] == .own(red))
    }

    @Test func aMainNodeWithSeveralSourcesKeepsItsPlaceInThePalette() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let x = map.tab(from: c)
        let b = map.tab(from: c)
        try connect(&map, a, x)
        let flow = map.colorFlow()
        #expect(flow.nodes[x] == .theme(.main))
        #expect(flow.nodes[b] == .palette(2))
    }

    @Test func aFreeNodeTakesTheThemeColorAndPassesItOn() {
        var map = MindMap()
        let f = map.addFreeNode(at: .zero)
        let a = map.tab(from: f)
        let g = map.addFreeNode(at: .zero)
        let b = map.tab(from: g)
        map.setColor(red, of: g)
        let flow = map.colorFlow()
        #expect(flow.nodes == [f: .theme(.free), a: .theme(.free), g: .own(red), b: .own(red)])
    }

    @Test func aStructuralLinkTakesTheColorOfTheNodeAtItsEnd() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let toA = map.links.last!.id
        map.setColor(red, of: c)
        map.tab(from: a)
        let toB = map.links.last!.id
        map.setColor(green, of: a)
        let flow = map.colorFlow()
        #expect(flow.links[toA] == .own(green))
        #expect(flow.links[toB] == .own(green))
        map.setColor(nil, of: a)
        #expect(map.colorFlow().links[toA] == .palette(0))
    }

    @Test func aRelationshipLinkTakesTheThemeColor() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        map.setColor(red, of: b)
        let link = try map.drawLink(from: a, to: b)
        #expect(map.colorFlow().links[link] == .relationship)
    }

    @Test func aLinksOwnColorWins() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let structural = map.links.last!.id
        let b = map.tab(from: c)
        let relationship = try map.drawLink(from: a, to: b)
        map.setStyle(LinkStyle(color: green), ofLink: structural)
        map.setStyle(LinkStyle(color: red), ofLink: relationship)
        let flow = map.colorFlow()
        #expect(flow.links[structural] == .own(green))
        #expect(flow.links[relationship] == .own(red))
    }

    // MARK: Theme

    @Test func withNoChosenThemeEveryNodeUsesTheDefault() {
        var map = MindMap()
        let c = newCenter(&map)
        map.tab(from: c)
        map.addFreeNode(at: .zero)
        #expect(map.resolvedThemes() == [:])
    }

    @Test func aNodeUsesTheThemeChosenByTheNodeItIsReachedFrom() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: a)
        let f = map.addFreeNode(at: .zero)
        let d = map.tab(from: f)
        map.addFreeNode(at: .zero)
        try map.setOwnTheme(dark, of: c)
        try map.setOwnTheme(light, of: f)
        #expect(map.resolvedThemes() == [
            c: ThemeID("dark"), a: ThemeID("dark"), b: ThemeID("dark"),
            f: ThemeID("light"), d: ThemeID("light"),
        ])
    }

    @Test func aNodeReachedFromTwoNodesThatChoseDifferentThemesUsesTheDefault() throws {
        var map = MindMap()
        let c1 = newCenter(&map)
        let c2 = newCenter(&map)
        let x = map.tab(from: c1)
        try connect(&map, c2, x)
        try map.setOwnTheme(dark, of: c1)
        try map.setOwnTheme(light, of: c2)
        #expect(map.resolvedThemes()[x] == nil)
    }

    @Test func aNodeReachedFromANodeThatChoseTheMapsThemeAndOneThatChoseAnotherUsesTheMapsTheme() throws {
        var map = MindMap()
        let c1 = newCenter(&map)
        let c2 = newCenter(&map)
        let x = map.tab(from: c2)
        let y = map.tab(from: x)
        try connect(&map, c1, x)
        try map.setOwnTheme(.mindy, of: c1)
        try map.setOwnTheme(dark, of: c2)
        #expect(map.resolvedThemes() == [c2: ThemeID("dark")])
        #expect(map.resolvedThemes()[y] == nil)
    }

    @Test func aNodeReachedFromTwoNodesThatChoseTheSameThemeUsesThatTheme() throws {
        var map = MindMap()
        let c1 = newCenter(&map)
        let c2 = newCenter(&map)
        let x = map.tab(from: c1)
        try connect(&map, c2, x)
        try map.setOwnTheme(dark, of: c1)
        try map.setOwnTheme(dark, of: c2)
        #expect(map.resolvedThemes()[x] == ThemeID("dark"))
    }

    @Test func aNodeAlsoReachedFromANodeWithoutAChosenThemeUsesTheChosenOne() throws {
        var map = MindMap()
        let c1 = newCenter(&map)
        let c2 = newCenter(&map)
        let x = map.tab(from: c1)
        try connect(&map, c2, x)
        try map.setOwnTheme(dark, of: c1)
        #expect(map.resolvedThemes()[x] == ThemeID("dark"))
    }

    @Test func aFreeNodeThatLosesItsThemeByJoiningTakesTheThemeOfWhatItJoined() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let f = map.addFreeNode(at: .zero)
        let under = map.tab(from: f)
        try map.setOwnTheme(dark, of: c)
        try map.setOwnTheme(light, of: f)
        try connect(&map, c, f)
        #expect(map.resolvedThemes()[f] == ThemeID("dark"))
        #expect(map.resolvedThemes()[under] == ThemeID("dark"))
    }

    // MARK: Pinning, free nodes and siblings

    @Test func aNodeInTheLayoutIsNotPinnedUntilItIsPlaced() {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        #expect(!map.isPinned(a))
        map.pin(a, at: CGPoint(x: 9, y: 9))
        #expect(map.isPinned(a))
    }

    @Test func aNodeWithSeveralSourcesIsPinned() throws {
        var s = try PaymentRiskFraud()
        try s.map.setStructural(true, link: s.riskToFraud, places: [s.fraud: CGPoint(x: 3, y: 4)])
        #expect(s.map.isPinned(s.fraud))
    }

    @Test func centerAndFreeNodesAreNotPinned() {
        var map = MindMap()
        let c = newCenter(&map)
        let f = map.addFreeNode(at: CGPoint(x: 9, y: 9))
        #expect(!map.isPinned(c))
        #expect(!map.isPinned(f))
    }

    @Test func onlyANodeWithNoStructuralLinksThatIsNotACenterIsFree() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let f = map.addFreeNode(at: .zero)
        #expect(map.isFree(f))
        #expect(!map.isFree(c))
        #expect(!map.isFree(a))
    }

    @Test func siblingsReceiveLinksFromExactlyTheSameNodes() throws {
        var map = MindMap()
        let c = newCenter(&map)
        let a = map.tab(from: c)
        let b = map.tab(from: c)
        let x = map.tab(from: c)
        let y = map.tab(from: a)
        try connect(&map, a, x)
        try connect(&map, c, y)
        #expect(map.siblings(of: b) == [a])
        #expect(map.siblings(of: x) == [y])
        #expect(map.siblings(of: y) == [x])
    }

    @Test func centerAndFreeNodesHaveNoSiblings() {
        var map = MindMap()
        let c = newCenter(&map)
        let f = map.addFreeNode(at: .zero)
        #expect(map.siblings(of: c) == [])
        #expect(map.siblings(of: f) == [])
    }
}
