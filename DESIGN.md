---
name: Mindy landing site
description: The public landing page for Mindy, a free mind mapping app for the Mac, printed as a star-atlas plate.
colors:
  paper: "#f2f5fb"
  paper-2: "#e6ebf6"
  ink: "#172057"
  ink-2: "#4a5283"
  rule: "rgb(23 32 87 / 0.6)"
  hair: "rgb(23 32 87 / 0.16)"
  grid: "rgb(23 32 87 / 0.085)"
  axis: "rgb(23 32 87 / 0.2)"
  accent: "#2f5fb3"
  select: "rgb(217 184 41 / 0.4)"
  field-paper: "#10153a"
  field-paper-2: "#1a2050"
  field-ink: "#e8ebf8"
  field-ink-2: "#a9b0d6"
  field-rule: "rgb(232 235 248 / 0.55)"
  field-hair: "rgb(232 235 248 / 0.16)"
  field-grid: "rgb(232 235 248 / 0.075)"
  field-axis: "rgb(232 235 248 / 0.2)"
  field-accent: "#7db6f2"
  field-select: "rgb(217 184 41 / 0.45)"
  branch-red: "#e3574d"
  branch-orange: "#f29938"
  branch-yellow: "#d9b829"
  branch-green: "#45ad73"
  branch-blue: "#4585d9"
typography:
  display:
    fontFamily: "Archivo, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(2.4rem, 5.6vw, 4.6rem)"
    fontWeight: 650
    lineHeight: 1
    letterSpacing: "-0.03em"
    fontVariation: "'wdth' 112"
  headline:
    fontFamily: "Archivo, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(2rem, 3.6vw, 3rem)"
    fontWeight: 640
    lineHeight: 1.05
    letterSpacing: "-0.022em"
    fontVariation: "'wdth' 112"
  title:
    fontFamily: "Archivo, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.3rem"
    fontWeight: 620
    letterSpacing: "-0.01em"
    fontVariation: "'wdth' 112"
  body:
    fontFamily: "Archivo, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 400
    lineHeight: 1.6
    fontFeature: "'tnum'"
  label:
    fontFamily: "Archivo, ui-sans-serif, system-ui, sans-serif"
    fontSize: "0.74rem"
    fontWeight: 560
    letterSpacing: "0.16em"
    fontVariation: "'wdth' 125"
  wordmark:
    fontFamily: "Archivo, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.05rem"
    fontWeight: 700
    letterSpacing: "0.06em"
    fontVariation: "'wdth' 125"
  mono:
    fontFamily: "ui-monospace, SF Mono, Menlo, monospace"
    fontSize: "0.86rem"
    lineHeight: 1.5
rounded:
  none: "0"
  key: "2px"
spacing:
  gutter: "clamp(18px, 4vw, 56px)"
  measure: "64ch"
  block: "clamp(5rem, 10vw, 8.5rem)"
  split-gap: "clamp(2rem, 5vw, 5rem)"
  prose: "1.05rem"
components:
  copy-command:
    backgroundColor: "{colors.paper-2}"
    textColor: "{colors.ink}"
    typography: "{typography.mono}"
    rounded: "{rounded.none}"
    padding: "0.7rem 0.85rem"
  copy-button-hover:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.paper}"
  pass-button:
    backgroundColor: "transparent"
    textColor: "{colors.ink-2}"
    rounded: "{rounded.none}"
    padding: "0.3rem 0.65rem"
    height: "2.25rem"
  pass-button-pressed:
    backgroundColor: "{colors.paper-2}"
    textColor: "{colors.ink}"
  cartouche:
    backgroundColor: "{colors.paper}"
    textColor: "{colors.ink}"
    typography: "{typography.display}"
    rounded: "{rounded.none}"
  keycap:
    textColor: "{colors.ink}"
    rounded: "{rounded.key}"
    padding: "0.05em 0.45em"
  nav-link:
    textColor: "{colors.ink-2}"
    typography: "{typography.label}"
  nav-link-hover:
    textColor: "{colors.ink}"
---

# Design System: Mindy landing site

This file records the design of the public landing site in `site/` only (https://lemiorhanergin.com/mindy/). It is not the design of the Mindy app; the app's product decisions live in `docs/`.

## Overview

**Creative North Star: "The Sky Atlas"**

The site is a printed star-atlas plate of a Mindy map. Several trees sit on one chart, linked within and across, so a map reads as a graph before a word is read. Everything else on the page is the atlas's apparatus around that plate: a cartouche for the title, a legend box for the controls and the install line, a key to symbols, catalogue lists, and neat-line frames for the screenshots. The page has two editions that follow the Mac's appearance through `prefers-color-scheme`: the desk edition, cool blue-white chart paper with deep-indigo ink, and the field edition, the icon's deep indigo ground with pale ink.

Density is that of a printed reference sheet: hairline rules carry all structure, type does the hierarchy, and colour is rare. Chroma appears only in Mindy's branch colours, and only as solid structural lines and node dots in drawings of maps. Relationship links are dashed boundary lines carrying their verb text in spaced capitals. Surfaces are flat paper; there are no cards, shadows, glows or rounded boxes.

The page refuses the Mac-app landing default: a centred icon, a floating window screenshot with a shadow, a grid of feature cards.

**Key Characteristics:**
- One full-width plate fills the first viewport, with the cartouche set into its upper-left sky and the legend in its lower right.
- Two editions from one set of custom properties; the branch colours stay the same in both.
- Hairlines, double neat-lines and tick rulers instead of boxes and fills.
- Archivo's width axis does the voice: expanded for headings and capitals, normal for reading.
- One ink pass on load, then nothing moves unless the visitor acts.

## Colors

Two inks on one paper per edition, with chroma reserved for the map itself.

### Primary
- **Deep Atlas Indigo** (`ink`; `field-ink` Pale Chart Ink in the field edition): all headings, body text, neat-lines, the cartouche and legend borders, node dots and central-node frames.

### Secondary
- **Faded Indigo** (`ink-2`; `field-ink-2`): ledes, captions, secondary table columns, nav links at rest, leaf names and relationship lines on the plate.
- **Chart Blue** (`accent`; `field-accent` in the field edition): link underlines, the focus ring, the caret, and a relationship link under hover or focus. It is never a fill.

### Tertiary
- **Branch colours** (`branch-red`, `branch-orange`, `branch-yellow`, `branch-green`, `branch-blue`): Mindy's palette, used only as structural link strokes and node dots inside map drawings (the plate, the key, the layout figures). They are inline in the SVG markup, not custom properties, and are the same in both editions.
- **Selection Gold** (`select`; `field-select`): text selection and the focus halo on a relationship link's hit area.

### Neutral
- **Chart Paper** (`paper`; `field-paper` Indigo Night): page ground, plate field, cartouche and legend fill, the sticky top line.
- **Pressed Paper** (`paper-2`; `field-paper-2`): the command well and the pressed pass button. The only tonal step.
- **Rule** (`rule`): command borders, block-head rules and tick rulers, copy-button divider, screenshot neat-lines.
- **Hairline** (`hair`): table and list row rules, footer rule, the top line's border once stuck, pass buttons at rest.
- **Grid** and **Axis** (`grid`, `axis`): the plate's coordinate grid and its zero axes.

### Named Rules
**The Map Owns the Colour Rule.** Branch colours appear only where a map is drawn, as lines and dots. Text, controls, rules and backgrounds stay in ink and paper.

**The Two Editions Rule.** Every interface colour is a custom property with a desk value and a field value. A new colour that has no field value is not part of the system.

## Typography

**Display Font:** Archivo (variable, self-hosted `fonts/archivo.woff2`, weight 100-900, width 62-125%), falling back to `ui-sans-serif, system-ui, sans-serif`
**Body Font:** Archivo
**Label/Mono Font:** `ui-monospace, "SF Mono", Menlo, monospace` for commands, file names and code only

**Character:** One grotesque played across its width axis: expanded (112-125%) for headings, names and capitals, like an atlas's engraved lettering; normal width for reading. Figures are tabular throughout, so coordinates and keys line up.

### Hierarchy
- **Display** (650, `clamp(2.4rem, 5.6vw, 4.6rem)`, 1): the closing statement. The cartouche headline uses the same weight at plate scale (`4.25cqw`, 1.02, -0.025em), stepping to `clamp(2.3rem, 8.4cqw, 3.6rem)` when the plate is narrow.
- **Headline** (640, `clamp(2rem, 3.6vw, 3rem)`, 1.05, max 22ch): each section's heading.
- **Title** (620, 1.25-1.3rem): sub-headings inside prose and the install steps.
- **Body** (400, 1.125rem, 1.6, max 64ch): prose. Captions and secondary text step down to 0.9-0.95rem in Faded Indigo.
- **Label** (560, 0.74rem, 0.16em, uppercase, width 125%): the top nav, table and list captions, layout names. Central-node names and verb text on the plate use the same spaced, expanded capitals.

### Plate Label Scale
Names and figures inside the plate SVG are a separate scale, in SVG user units, not part of the page ramp. The plate's viewBox is 1540 units wide and scales with its container, so the rendered size is units × container width / 1540. The stacked plate (container 980px or narrower) raises the scale so labels stay legible as the plate shrinks.

| Role | Weight, width | Wide plate | Stacked plate |
|---|---|---|---|
| Central-node name | 680, 125%, capitals | 13 | 13 |
| Main-node name | 600, 104% | 15 | 16 |
| Leaf name (Faded Indigo) | 400 | 13 | 15 |
| Free-node name | 500 | 13 | 15 |
| Relationship verb | 600, 118%, 0.16em, capitals | 9.5 | 12.5 |
| Margin figure (Faded Indigo) | 400, 112%, tabular | 11 | 13 |

Every name and verb is knocked out of the grid with a paper halo drawn behind the fill (`paint-order: stroke`, paper stroke, round joins; 3 units on names and on the key's symbol text, 4 on verbs). The one exception: while a relationship link has keyboard focus, the node-name halos turn transparent so they do not punch holes in the focus band. Leaf names sit beside their dot, anchored away from the parent (start where the branch grows rightward, end where it grows leftward), never centred on it.

### Named Rules
**The Width Axis Rule.** Hierarchy is weight plus width, not size alone: headings sit at width 112%, capitals at 125%, body at 100%.

**The Plate Units Rule.** Labels inside the plate are sized in SVG user units from the Plate Label Scale and carry the paper halo, except node names while a relationship link has keyboard focus; page type tokens never apply inside the plate.

**The Caption, Not Kicker Rule.** Spaced capitals label a plate, a table or a list (a caption in the atlas sense). They never sit above a section heading as an eyebrow.

## Layout

Sections sit in a centred column (max 1280px; the top line and hero go to 1520px) with a fluid gutter (`clamp(18px, 4vw, 56px)`). Section spacing is generous (`clamp(5rem, 10vw, 8.5rem)` above each block; more above the close), so each section reads as its own sheet.

Most sections are a two-column split, prose against a figure, at 5:7, alternating sides (7:5 with the prose second). Below 900px they stack, prose first. The wide split carries the full-window app screenshots. Above 900px the heading runs across the block, the prose sits beneath it in two columns (gap `clamp(2rem, 5vw, 5rem)`, paragraphs never split across columns), and the figure spans the whole block below. At 900px and narrower it is a plain single column with prose at its measure. Prose holds a 64ch measure with 1.05rem between paragraphs.

The hero plate is a container (`container: plate`). Above 980px the cartouche and legend are absolutely placed inside the plate and sized in `cqw`. At 980px and narrower the plate stacks inside one frame: the frame takes the double ink border and `clamp(0.9rem, 3cqw, 1.5rem)` padding, the cartouche and legend drop their own borders, and 1px rule hairlines separate the parts. Between 700 and 980px the order is cartouche, plate, legend, with the legend in two columns. Below 700px the legend comes right after the cartouche, before the plate, and the plate scrolls sideways with a minimum width (760px, 860px on phones) and a pan hint, opening scrolled to where the relationship links leave the brewer tree (the script derives the scroll position from the links' left edge).

Install steps run in three columns, one below 960px. The layout figures run two-up, one below 520px. The XMind catalogue flows into balanced columns.

## Elevation & Depth

The system is flat. There are no box-shadows anywhere; depth is printed, not lit. Layering is expressed by paper sitting on paper: the cartouche and legend fill with `paper` and knock out the grid behind them, and the sticky top line fills with `paper` and gains a hairline once the page scrolls. The one tonal step is `paper-2` for wells and the pressed state.

### Named Rules
**The Printed Depth Rule.** Things stand apart by a border (hairline, rule, or double neat-line) and a paper fill, never by a shadow or glow.

## Shapes

Square corners everywhere (0). The only radius is the keycap's 2px, with a 2px bottom border to read as a key. Frames come in three weights: the 1px hairline for rows, the 1px rule for commands and block heads, and the double line for the cartouche, the legend, the stacked plate frame and screenshot prints, echoing the plate's own outer and inner neat-lines (1.8 and 0.7 strokes). The double line is 4px, 3px on 1x screens, set once in the `--double` custom property: WebKit draws a 4px double border as a solid 4px line at 1x (3, 5 and 6px stay double), while at 2x 4px renders double. Every double border uses `var(--double) double`, never a literal width. Block heads carry a tick ruler: a 7px band of 1px ticks every 20px over the first 120px of the top rule, like the degree ticks on the plate border.

## Components

### Command and Copy Button
The install line, set like a terminal entry in a printed well.
- **Shape:** square, 1px rule border, `paper-2` fill.
- **Content:** monospace code with a non-selectable `$ ` prompt in Faded Indigo; long commands wrap below 520px.
- **Copy button:** separated by a 1px rule, Archivo 600 at 0.8rem, width 112%, with a 15px line icon. Hover inverts to ink ground and paper text (160ms). On copy it swaps to a done label for 1.8s and announces through a live region; if the clipboard is refused it selects the text and says so.

### Pass Control
The signature interaction: three toggle buttons (Structure, Relationships, Both) that fade the other pass of the plate to 0.1 opacity (320ms).
- **Rest:** transparent, hairline border, Faded Indigo, 560 weight, min height 2.25rem, with a 26x10px line sample of the link kind.
- **Hover:** rule border, ink text.
- **Pressed (`aria-pressed`):** ink border, `paper-2` fill, ink text.
- **Readout:** below the buttons, a live line. At rest it shows the pressed button's note, which says what that pass shows. A hovered or focused relationship link replaces it with a sentence, the two node names in 620 weight.
- **Structure mode:** relationship links leave the tab order and stop taking the pointer, so nothing hidden can be reached.

### Cartouche and Legend
The plate's title and key boxes: `paper` fill, double ink border (4px, 3px on 1x screens), no radius. The cartouche holds the headline, the lede and the facts line; the legend holds the pass control, the readout and the brew command. On the stacked plate the boxes lose their borders and become bands of one framed sheet, separated by 1px rule hairlines.

### Plate
The hero SVG: coordinate grid hairlines, zero axes, tabular margin figures, an outer and inner neat-line with ticks. Structural links are solid branch-colour strokes (2.6 for main, 1.4 for leaves); relationship links are 1.3 dashed Faded Indigo lines (7 5) with an arrowhead and spaced-capital verb text. Hover or focus turns a relationship link Chart Blue at 2px. Central nodes are double-ruled frames; free nodes are open circles; node dots are magnitude-sized. All labels follow the Plate Label Scale (Typography), paper halo included.

### Print Frame
Screenshots of the real app sit in a print: 8px paper mat inside a double rule (4px, 3px on 1x screens), caption below in Faded Indigo at 0.92rem, max 64ch.

### Key and Lists
The key to symbols, the shortcut table and the XMind catalogue are ruled tables and lists: hairline row rules top and bottom, no fills or zebra stripes, the row header in 500-620 weight, the description in Faded Indigo. Below 600px the key becomes a two-column grid per row with the symbol spanning two lines.

### Navigation
A sticky top line: the icon wordmark (30px icon, 700 weight, width 125%, 0.06em, uppercase) on the left, the section index in spaced capitals on the right. Nav links rest in Faded Indigo without underline; hover goes to ink with a Chart Blue underline. Below 760px only the links marked to keep remain. A skip link appears on focus as an ink block.

### Links and Focus
Body links inherit ink colour with a 1px Chart Blue underline offset 0.22em, thickening to 2px on hover. Every focusable element shows a 2px Chart Blue outline offset 3px.

## Do's and Don'ts

### Do:
- **Do** draw every interface colour from the custom properties, with both a desk and a field value.
- **Do** keep branch colours inside map drawings, as solid structural strokes and node dots only.
- **Do** frame raised things with a paper fill and a hairline, rule or double neat-line (`var(--double)`: 4px, 3px on 1x screens).
- **Do** set headings at Archivo width 112% and spaced capitals at width 125%, 0.16em tracking.
- **Do** show the real app in a print frame with an honest caption.
- **Do** knock every plate label out of the grid with a paper halo (dropped from node names while a relationship link has keyboard focus), and anchor leaf names beside their dot, away from the parent.
- **Do** keep motion to one ink pass on load (`cubic-bezier(0.16, 1, 0.3, 1)`), and draw the plate complete under reduced motion.

### Don't:
- **Don't** use box-shadows, glows or rounded boxes; the only radius is the keycap's 2px.
- **Don't** build feature cards or a card grid; sections are prose beside a figure on open paper.
- **Don't** float a window screenshot with a shadow.
- **Don't** put spaced capitals above a section heading as an eyebrow; they caption plates, tables and lists.
- **Don't** fill text, buttons or backgrounds with a branch colour.
