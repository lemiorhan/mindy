import Foundation
import Testing
@testable import MindyCore

/// A guide shaped as `Mindy/MapGuide.md` is: an intro and the core, the process, the map
/// types, and a section after them.
let sampleGuide = MapGuide(markdown: """
    # Guide

    Terms.

    ## Core

    1. Ask first.

    ## Process

    Steps.

    ## Map types

    Pick one.

    ### Subject

    Angles.

    ### Source summary

    Claims.

    ## Checklist

    1. Done.

    """)

private let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

private func text(_ path: String) throws -> String {
    try String(contentsOf: repository.appending(path: path), encoding: .utf8)
}

private func matches(of pattern: String, in text: String) throws -> [String] {
    let regex = try NSRegularExpression(pattern: pattern, options: .anchorsMatchLines)
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range(at: 1), in: text)!]) }
}

@Suite("Map guide")
struct MapGuideTests {
    @Test func everythingBeforeTheProcessGoesWithEverySessionAndTheUsersRulesAfterIt() {
        #expect(sampleGuide.core == "# Guide\n\nTerms.\n\n## Core\n\n1. Ask first.")
        #expect(sampleGuide.prompt(userRules: nil) == sampleGuide.core)
        #expect(sampleGuide.prompt(userRules: " \n") == sampleGuide.core)
        #expect(sampleGuide.prompt(userRules: "Use British spelling.\n")
            == "# Guide\n\nTerms.\n\n## Core\n\n1. Ask first.\n\n## The user's rules (MapRules.md)\n\nUse British spelling.")
    }

    @Test func theRestComesWithOneMapTypesSectionOrAllOfThem() {
        #expect(sampleGuide.mapTypes == ["subject", "source summary"])
        #expect(sampleGuide.detail(mapType: "Source summary")
            == "## Process\n\nSteps.\n\n## Map types\n\nPick one.\n\n### Source summary\n\nClaims.\n\n## Checklist\n\n1. Done.")
        #expect(sampleGuide.detail(mapType: nil)
            == "## Process\n\nSteps.\n\n## Map types\n\nPick one.\n\n### Subject\n\nAngles.\n\n### Source summary\n\nClaims.\n\n## Checklist\n\n1. Done.")
        #expect(sampleGuide.detail(mapType: "decision") == nil)
    }

    /// The app's guide has the parts the split relies on.
    @Test func theAppsGuideHasACoreAndEveryMapType() throws {
        let guide = MapGuide(markdown: try text("Mindy/MapGuide.md"))
        #expect(guide.core.hasSuffix("9. Send changes in as few tool calls as you can."))
        #expect(guide.mapTypes == ["subject", "learning", "brainstorm", "source summary", "decision", "problem analysis", "plan", "process"])
        #expect(guide.detail(mapType: "plan")?.hasPrefix("## Process") == true)
        #expect(guide.detail(mapType: "plan")?.contains("19. No large part you built is left unfolded. (R24)") == true)
    }

    /// The reasons (`docs/harita-ilkeleri.md`) and the rules Claude gets (`Mindy/MapGuide.md`)
    /// define the same codes, and every code either file names is defined.
    @Test func bothFilesDefineTheSameRuleCodesAndNameNoOther() throws {
        let reasons = try text("docs/harita-ilkeleri.md")
        let rules = try text("Mindy/MapGuide.md")
        let reasonCodes = try matches(of: #"^### ([RM]\d+)\."#, in: reasons)
        let ruleCodes = try matches(of: #"^- \*\*(R\d+)\.\*\*"#, in: rules) + matches(of: #"^### (M\d+)\."#, in: rules)
        #expect(reasonCodes.contains("R1") && reasonCodes.contains("M1"))
        #expect(Set(reasonCodes).count == reasonCodes.count)
        #expect(ruleCodes.sorted() == reasonCodes.sorted())
        for (name, file) in [("harita-ilkeleri.md", reasons), ("MapGuide.md", rules)] {
            let named = Set(try matches(of: #"\b([RM]\d+)\b"#, in: file))
            #expect(named.subtracting(reasonCodes).isEmpty, "\(name) names \(named.subtracting(reasonCodes).sorted())")
        }
    }
}
