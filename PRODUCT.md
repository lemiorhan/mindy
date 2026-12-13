# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

The product itself is a native macOS app. This record serves the project's
web surfaces, starting with the landing page.

## Stack

Static HTML and CSS in `site/`, no framework and no build step, like the
author's dirstato site. A GitHub Actions workflow deploys `site/` to GitHub
Pages at https://lemiorhanergin.com/mindy/ (the repository's Pages source is
already set to workflow). `docs/` holds Turkish internal documents and is not
published.

## Users

People on a Mac who think in mind maps: many come from XMind or are looking
for a free alternative to it. They arrive from GitHub, the Homebrew tap or a
link, and decide quickly whether to install. People who already use Claude
Code are a second audience: for them the terminal panel is a reason to try
Mindy, but the page leads with the map.

## Product Purpose

Mindy is a free-form mind mapping app for the Mac, open source under the MIT
License. It treats a mind map as a graph, opens XMind files, saves its own
simple file format, and is written in native Swift with AppKit and Core
Animation. Success (inferred, unconfirmed): a visitor installs it with one
Homebrew command and opens an existing XMind map in it.

## Positioning

A map is a graph, not a tree. Any node can link to any other node, and each
link decides whether it shapes the map (a structural link: layout, folding,
color flow and levels follow it) or only connects two ideas (a relationship
link, which changes nothing else). Structural links never form a loop. One
infinite canvas holds as many central nodes and free nodes as you like.

## Operating Context

- Keyboard-driven editing: Tab adds a node the selected node links to,
  Return adds a sibling, typing replaces the title.
- Opens `.xmind` files in both the current format and XMind 8; the original
  is never changed, saving writes a `.mindy` file, and Mindy reports what it
  skipped.
- An optional terminal panel beside the map. If Claude Code is installed, it
  starts there with tools to read and change the map (`read_map`,
  `change_map`, `read_guide`); everything Claude changes in one request is
  one undo step.

## Capabilities and Constraints

- macOS 27 or later. Interface in English.
- Install: `brew install --cask lemiorhan/mindy/mindy` (no `brew trust`
  needed), or download `Mindy-<version>.zip` from the latest GitHub release,
  or build from source (Xcode 27.1, Swift 6.4, XcodeGen).
- Not notarized by Apple; the app is signed ad hoc. The cask removes the
  quarantine flag after installing. A browser download keeps the flag, and
  `xattr -dr com.apple.quarantine /Applications/Mindy.app` removes it.
  Notarization is planned for later (decision of 2026-12-08).
- Layouts: Map (balanced or unbalanced), Logic Right, Logic Left, Org Chart.
- Content: images, notes, web addresses, markers, rich text in titles, text
  on relationship links.
- Style: colors for fill, text, border, links and canvas; color flow from a
  palette; themes and palettes in a style library; Dark Mode turns a light
  canvas dark while files and exports keep their colors.
- Export to PNG and PDF, of the whole map or the selection.
- `.mindy` is a zip holding `map.json` and `images/`.
- Current release 0.1.0 (2026-12-13).

## Brand Commitments

- The name is capitalized: Mindy.
- Icon: `assets/icon.svg`, an indigo-to-violet rounded tile with a white
  central pill and four colored nodes (`#FFB547`, `#4FD1A5`, `#FF6B8A`,
  `#5AB8FF`) on curved links. The README uses it; the site must show it.
- Voice (inferred from the README, unconfirmed): plain, factual, no hype.
- XMind is a trademark of its owner; Mindy is not affiliated with or
  endorsed by XMind. This line goes wherever XMind is named prominently.
- Confirmed 2026-12-13: the landing page states the missing notarization
  and what the cask does about it, in the install section. The README's
  "Mindy is young, expect rough edges" note stays in the README and is not
  on the landing page.

## Evidence on Hand

- The README's feature list and keyboard table, and CHANGELOG 0.1.0.
- The real app, installed from the cask, for screenshots of a sample map
  made for the site.
- A real Claude Code session in Mindy's terminal panel, approved by the user
  on 2026-12-13 for a screenshot.
- Absent, and not to be fabricated: testimonials, user or download counts,
  star counts, press, comparisons with XMind or other apps, staged Claude
  transcripts. Maps from the author's XMind archive hold business content
  and never appear on the site.

## Product Principles

Inferred from the README and the interview answers, unconfirmed:

- The map is a graph: structure and relationship are two kinds of the same
  link, and the user decides which.
- Your files stay yours: XMind originals are never changed, and Mindy says
  what it could not import.
- Native and quiet: a real Mac app with the system's own sidebar, toolbar
  and inspector.
- Claude is optional: without Claude Code the panel is an ordinary terminal.
