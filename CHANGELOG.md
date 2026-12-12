# Changelog

All notable changes to Mindy are written down here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-12-12

The first version.

### Added

- Mind maps as graphs: structural links shape the map, relationship links only connect.
- One infinite canvas with several central nodes and free nodes.
- Map (balanced and unbalanced), Logic Right, Logic Left and Org Chart layouts, applied
  live, with reordering and pinning by dragging.
- Dragging shows the map as it will be when the node is dropped, and several selected
  nodes can be dragged together.
- A selection rectangle: drag on an empty spot of the canvas to select the nodes it touches.
- Folding, undo up to 100 steps.
- Images, notes, web addresses, markers, and rich text in titles.
- Text on relationship links.
- Colors for fill, text, border, links and background; color flow; themes and palettes in a
  style library. Each map decides whether its main nodes take their colors from a palette.
- Dark Mode: the canvas follows the Mac's appearance. Files and exports keep their colors.
- Search in titles and notes, a list of central nodes, and a minimap.
- Import of XMind files, both the current format and XMind 8, with a report of what was
  skipped.
- Export to PNG and PDF, of the whole map or the selection.
- A customizable toolbar, zoom commands, and keyboard shortcuts that can be changed in
  Settings.
- A terminal panel beside the map. If Claude Code is installed, it starts there with tools
  to read and change the map, and each request is one undo step.
