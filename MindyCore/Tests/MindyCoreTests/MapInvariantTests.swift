import CoreGraphics
import Testing
@testable import MindyCore

struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func below(_ bound: Int) -> Int {
        Int(next() % UInt64(bound))
    }

    mutating func pick<T>(_ items: [T]) -> T? {
        items.isEmpty ? nil : items[below(items.count)]
    }

    mutating func point() -> CGPoint {
        CGPoint(x: Double(below(2000)), y: Double(below(2000)))
    }
}

/// Counts of the situations the invariants are meant to survive. A run that
/// never reaches one of them proves nothing about it.
struct Events {
    var cycleRejections = 0
    var stepsEndingWithASharedNode = 0
    var entersOnASharedNode = 0
    var centersUnmarkedByAStructuralLink = 0
    var nodesFreedByLosingTheirLastLink = 0
    var deletesASharedNodeSurvived = 0
    var cascadingDeletes = 0
    var reorders = 0
    var linksGivenText = 0
    var textsDroppedByJoiningTheStructure = 0
}

private func sourceCounts(_ map: MindMap) -> [NodeID: Int] {
    var counts: [NodeID: Int] = [:]
    for link in map.links where link.isStructural {
        counts[link.target, default: 0] += 1
    }
    return counts
}

func randomEdit(_ map: inout MindMap, _ rng: inout SplitMix64, _ events: inout Events) throws(EditRejection) {
    let ids = map.nodes.keys.sorted { $0.value < $1.value }
    let places = Dictionary(uniqueKeysWithValues: ids.map { ($0, CGPoint(x: Double($0.value), y: -Double($0.value))) })
    guard let node = rng.pick(ids), let other = rng.pick(ids) else {
        map.addFreeNode(at: rng.point())
        return
    }
    let countsBefore = sourceCounts(map)
    switch rng.below(22) {
    case 0, 1:
        map.addFreeNode(at: rng.point())
    case 2, 3, 4:
        map.tab(from: node)
    case 5, 6:
        if countsBefore[node, default: 0] > 1 { events.entersOnASharedNode += 1 }
        map.enter(from: node, placeIfPinned: rng.point())
    case 7, 8, 9:
        let link = try map.drawLink(from: node, to: other)
        // Text on every other link draws no random number, so the maps other tests rely on stay the same.
        if link.value.isMultiple(of: 2) {
            try map.setText("text \(link.value)", ofLink: link)
            events.linksGivenText += 1
        }
    case 10, 11, 12:
        guard let link = rng.pick(map.links.filter { !$0.isStructural }) else { return }
        let targetWasCenter = map.nodes[link.target]!.isCenter
        try map.setStructural(true, link: link.id, places: places)
        if targetWasCenter { events.centersUnmarkedByAStructuralLink += 1 }
        if link.text != nil { events.textsDroppedByJoiningTheStructure += 1 }
    case 13:
        guard let link = rng.pick(map.links.filter(\.isStructural)) else { return }
        try map.setStructural(false, link: link.id, places: places)
        if sourceCounts(map)[link.target] == nil { events.nodesFreedByLosingTheirLastLink += 1 }
    case 14:
        guard let link = rng.pick(map.links) else { return }
        map.deleteLinks([link.id], places: places)
        if link.isStructural, sourceCounts(map)[link.target] == nil { events.nodesFreedByLosingTheirLastLink += 1 }
    case 15:
        map.markCenter(node, places: places)
    case 16:
        map.unmarkCenter(node)
    case 17:
        let seeds: Set = rng.below(2) == 0 ? [node] : [node, other]
        map.deleteNodes(seeds)
        if ids.count - map.nodes.count > seeds.count { events.cascadingDeletes += 1 }
        let countsAfter = sourceCounts(map)
        if countsAfter.contains(where: { $0.value < countsBefore[$0.key, default: 0] }) {
            events.deletesASharedNodeSurvived += 1
        }
    case 18:
        if rng.below(2) == 0 {
            map.pin(node, at: rng.point())
        } else {
            map.unpin([node, other])
        }
    case 19:
        guard let link = rng.pick(map.links.filter(\.isStructural)) else { return }
        let order = map.structuralTargets(of: link.source)
        map.reorder(link.target, under: link.source, to: rng.below(order.count))
        events.reorders += 1
    case 20:
        try map.setOwnTheme(rng.below(3) == 0 ? nil : flowThemes[rng.below(3)], of: node)
    default:
        if rng.below(2) == 0 {
            try map.setCenterTitle("title \(rng.below(5))", of: node)
        } else {
            map.setFolded(rng.below(2) == 0, node: node)
        }
    }
}

private func formsACycle(_ links: [Link]) -> Bool {
    var incoming: [NodeID: Int] = [:]
    var outgoing: [NodeID: [NodeID]] = [:]
    var ends: Set<NodeID> = []
    for link in links {
        incoming[link.target, default: 0] += 1
        outgoing[link.source, default: []].append(link.target)
        ends.formUnion([link.source, link.target])
    }
    var ready = ends.filter { incoming[$0, default: 0] == 0 }
    var removed = 0
    while let id = ready.popFirst() {
        removed += 1
        for target in outgoing[id, default: []] {
            incoming[target]! -= 1
            if incoming[target] == 0 { ready.insert(target) }
        }
    }
    return removed < ends.count
}

func brokenInvariants(_ map: MindMap) -> [String] {
    var broken: [String] = []
    let structural = map.links.filter(\.isStructural)
    for link in map.links {
        if map.nodes[link.source] == nil || map.nodes[link.target] == nil {
            broken.append("link \(link.id.value) has an end that is not in the map")
        }
        if link.source == link.target {
            broken.append("link \(link.id.value) goes from a node to itself")
        }
        if link.isStructural && link.text != nil {
            broken.append("structural link \(link.id.value) has text")
        }
    }
    var structuralPairs: Set<[Int]> = []
    for link in structural where !structuralPairs.insert([link.source.value, link.target.value]).inserted {
        broken.append("two structural links from \(link.source.value) to \(link.target.value)")
    }
    if formsACycle(structural) {
        broken.append("structural links form a cycle")
    }
    let counts = sourceCounts(map)
    for (id, node) in map.nodes {
        let sources = counts[id, default: 0]
        if node.isCenter && sources > 0 {
            broken.append("center \(id.value) receives a structural link")
        }
        if sources > 1 && node.position == nil {
            broken.append("node \(id.value) receives several structural links but is not pinned")
        }
        if sources == 0 && node.position == nil {
            broken.append("node \(id.value) receives no structural link but has no position")
        }
        if !node.isCenter && node.centerTitle != nil {
            broken.append("node \(id.value) is not a center but has a center title")
        }
        if sources > 0 && node.ownTheme != nil {
            broken.append("node \(id.value) receives a structural link but has its own theme")
        }
    }
    let used = Set(map.nodes.values.compactMap(\.ownTheme)).union([map.defaultTheme])
    if Set(map.themes.keys) != used {
        broken.append("the map carries themes \(map.themes.keys.map(\.value).sorted()) but uses \(used.map(\.value).sorted())")
    }
    return broken
}

/// Themes that differ in what the color flow reads: whether they have a palette, and
/// whether sub nodes take their source's color. One also has other gaps at every level.
let flowThemes = [
    flowTheme("plain", palette: nil, subColorFlows: true),
    flowTheme("two colors", palette: Palette(id: PaletteID("two"), name: "Two", colors: [
        RGBAColor(red: 1, green: 0, blue: 0), RGBAColor(red: 0, green: 0, blue: 1),
    ]), subColorFlows: false, gaps: [.center: (50, 35), .main: (26, 6), .sub: (20, 3), .free: (40, 16)]),
    flowTheme("mindy palette", palette: Theme.mindy.palette, subColorFlows: true),
]

func flowTheme(
    _ id: String, palette: Palette?, subColorFlows: Bool, gaps: [Level: (toTargets: Double, betweenTargets: Double)] = [:]
) -> Theme {
    var theme = Theme(
        id: ThemeID(id), name: id, background: Theme.mindy.background, palette: palette, center: Theme.mindy.center,
        main: Theme.mindy.main, sub: Theme.mindy.sub, free: Theme.mindy.free, relationship: Theme.mindy.relationship,
        taperedMainLinks: false
    )
    theme.sub.colorFlows = subColorFlows
    for (level, gap) in gaps {
        theme[level].gapToTargets = gap.toTargets
        theme[level].gapBetweenTargets = gap.betweenTargets
    }
    return theme
}

@Test func randomEditsKeepTheMapInvariants() {
    var events = Events()
    for seed in UInt64(1)...300 {
        var rng = SplitMix64(seed: seed)
        var map = MindMap()
        for step in 0..<150 {
            let before = map
            do {
                try randomEdit(&map, &rng, &events)
            } catch {
                if error == .wouldCreateCycle { events.cycleRejections += 1 }
                #expect(map == before, "seed \(seed), step \(step): the rejected edit \(error) changed the map")
            }
            if sourceCounts(map).values.contains(where: { $0 > 1 }) {
                events.stepsEndingWithASharedNode += 1
            }
            let broken = brokenInvariants(map)
            guard broken.isEmpty else {
                Issue.record("seed \(seed), step \(step): \(broken)")
                return
            }
        }
    }
    #expect(events.cycleRejections > 0)
    #expect(events.stepsEndingWithASharedNode > 0)
    #expect(events.entersOnASharedNode > 0)
    #expect(events.centersUnmarkedByAStructuralLink > 0)
    #expect(events.nodesFreedByLosingTheirLastLink > 0)
    #expect(events.deletesASharedNodeSurvived > 0)
    #expect(events.cascadingDeletes > 0)
    #expect(events.linksGivenText > 0)
    #expect(events.textsDroppedByJoiningTheStructure > 0)
}

/// Which side of its unbalanced map each main node is laid out on, keyed by the map's root.
private func sidesInUnbalancedMaps(_ map: MindMap) -> [NodeID: [NodeID: Bool]] {
    let places = map.places(sizes: map.nodes.mapValues { _ in CGSize(width: 60, height: 20) })
    var sides: [NodeID: [NodeID: Bool]] = [:]
    for (id, node) in map.nodes where map.structuralSources(of: id).isEmpty {
        guard case .map(.unbalanced)? = node.ownLayout, let root = places[id] else { continue }
        for target in map.structuralTargets(of: id) where map.nodes[target]!.position == nil {
            guard let place = places[target] else { continue }
            sides[id, default: [:]][target] = place.x > root.x
        }
    }
    return sides
}

/// In an unbalanced map no main node changes side unless it is dragged there
/// (docs/kararlar.md, "Yerleşim"). The drag is a reorder, so a step that reorders is
/// not checked.
@Test func randomEditsKeepEveryMainNodeOfAnUnbalancedMapOnItsSide() {
    var events = Events()
    var stacksChanged = 0
    var keptOnTheLeft = 0
    var keptOnTheRight = 0
    for seed in UInt64(1)...100 {
        var rng = SplitMix64(seed: seed)
        var extra = SplitMix64(seed: seed &+ 3_000_000)
        var map = MindMap()
        for step in 0..<150 {
            if extra.below(3) == 0, let id = extra.pick(map.nodes.keys.sorted { $0.value < $1.value }) {
                try? map.setOwnLayout(.map(.unbalanced(rightCount: Int(extra.below(4)))), of: id)
            }
            let before = sidesInUnbalancedMaps(map)
            let reorders = events.reorders
            try? randomEdit(&map, &rng, &events)
            guard events.reorders == reorders else { continue }
            let after = sidesInUnbalancedMaps(map)
            for (root, old) in before {
                guard let new = after[root] else { continue }
                let changed = Set(new.keys) != Set(old.keys)
                if changed { stacksChanged += 1 }
                for (node, wasRight) in old {
                    guard let isRight = new[node] else { continue }
                    guard isRight == wasRight else {
                        Issue.record("seed \(seed), step \(step): node \(node.value) moved to the other side of node \(root.value)")
                        return
                    }
                    if changed, isRight { keptOnTheRight += 1 }
                    if changed, !isRight { keptOnTheLeft += 1 }
                }
            }
        }
    }
    #expect(stacksChanged > 0)
    #expect(keptOnTheLeft > 0)
    #expect(keptOnTheRight > 0)
}

/// Counts of the situations the derived rules are checked against.
private struct DerivedEvents {
    var foldsHidingSeveralNodes = 0
    var nodesKeptVisibleByAnotherPath = 0
    var sharedNodesChecked = 0
    var paletteNodesChecked = 0
    var nodesWithAChosenTheme = 0
    var nodesWhoseThemeStopsTheFlow = 0
    var mainNodesWithoutAPalette = 0
}

private func brokenDerivedRules(_ map: MindMap, _ events: inout DerivedEvents) -> [String] {
    var broken: [String] = []
    let flow = map.colorFlow()
    let themes = map.resolvedThemes()
    let levels = map.levels()
    events.nodesWithAChosenTheme += themes.count
    if Set(map.levels().keys) != Set(map.nodes.keys) {
        broken.append("levels do not cover every node")
    }
    if Set(flow.nodes.keys) != Set(map.nodes.keys) {
        broken.append("the color flow does not cover every node")
    }
    if Set(flow.links.keys) != Set(map.links.map(\.id)) {
        broken.append("the color flow does not cover every link")
    }
    for (id, node) in map.nodes {
        let sources = map.structuralSources(of: id)
        let theme = map.themes[themes[id] ?? map.defaultTheme]!
        let level = levels[id]!
        if sources.count > 1 {
            events.sharedNodesChecked += 1
            let expected: FlowColor = node.color.map { .own($0) } ?? .theme(level)
            if flow.nodes[id] != expected {
                broken.append("node \(id.value) receives several structural links but has \(String(describing: flow.nodes[id]))")
            }
        }
        if sources.count == 1, node.color == nil, level == .sub, !theme.sub.colorFlows {
            events.nodesWhoseThemeStopsTheFlow += 1
            if flow.nodes[id] != .theme(.sub) {
                broken.append("node \(id.value) has \(String(describing: flow.nodes[id])) though its theme's sub nodes take no color from their source")
            }
        }
        if level == .main, node.color == nil, sources.count == 1, theme.palette == nil {
            events.mainNodesWithoutAPalette += 1
            if flow.nodes[id] != .theme(.main) {
                broken.append("main node \(id.value) has \(String(describing: flow.nodes[id])) though its theme has no palette")
            }
        }
        if case .palette = flow.nodes[id] {
            events.paletteNodesChecked += 1
            if sources.count != 1 || themes[id] != themes[sources[0]] {
                broken.append("node \(id.value) has a palette color but not the theme of a single source")
            }
        }
    }

    var unfolded = map
    for id in map.nodes.keys {
        unfolded.setFolded(false, node: id)
    }
    for id in unfolded.nodes.keys {
        var folded = unfolded
        folded.setFolded(true, node: id)
        let hidden = folded.hiddenNodes()
        var deleted = unfolded
        deleted.deleteNodes([id])
        let removed = Set(unfolded.nodes.keys).subtracting(deleted.nodes.keys)
        if hidden.contains(id) || removed != hidden.union([id]) {
            broken.append("folding \(id.value) hides \(hidden.map(\.value).sorted()) but deleting it removes \(removed.map(\.value).sorted())")
        }
        if hidden.count > 1 {
            events.foldsHidingSeveralNodes += 1
        }
        if unfolded.structuralTargets(of: id).contains(where: { !hidden.contains($0) }) {
            events.nodesKeptVisibleByAnotherPath += 1
        }
    }
    return broken
}

/// Node colors and the map's theme come from a second generator, so the edits are the
/// same as in the test above.
@Test func randomEditsKeepTheDerivedRulesWhenOnlyOneNodeIsFolded() {
    var events = Events()
    var derived = DerivedEvents()
    for seed in UInt64(1)...100 {
        var rng = SplitMix64(seed: seed)
        var paint = SplitMix64(seed: seed &+ 1_000_000)
        var map = MindMap()
        for step in 0..<150 {
            try? randomEdit(&map, &rng, &events)
            if paint.below(4) == 0, let id = paint.pick(map.nodes.keys.sorted { $0.value < $1.value }) {
                map.setColor(paint.below(2) == 0 ? nil : RGBAColor(red: 1, green: 0, blue: 0), of: id)
            }
            if paint.below(10) == 0 {
                map.setDefaultTheme(paint.pick(flowThemes + [.mindy])!)
            }
            guard step % 5 == 4 else { continue }
            let broken = brokenDerivedRules(map, &derived)
            guard broken.isEmpty else {
                Issue.record("seed \(seed), step \(step): \(broken)")
                return
            }
        }
    }
    #expect(derived.foldsHidingSeveralNodes > 0)
    #expect(derived.nodesKeptVisibleByAnotherPath > 0)
    #expect(derived.sharedNodesChecked > 0)
    #expect(derived.paletteNodesChecked > 0)
    #expect(derived.nodesWithAChosenTheme > 0)
    #expect(derived.nodesWhoseThemeStopsTheFlow > 0)
    #expect(derived.mainNodesWithoutAPalette > 0)
}
