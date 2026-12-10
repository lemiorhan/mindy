# Mindy map guide

Rule codes (R…, M…) match `docs/harita-ilkeleri.md` in the Mindy repository,
which gives each rule's reason and source. Numbers in these rules are starting
points, not limits: no experiment backs any of them.

Terms: a map has nodes and links. A **structural link** builds the hierarchy; a
**relationship link** connects two nodes in different parts of the map and
carries a short text. A **center node** receives no structural link; a **free
node** is neither a center nor linked. A **main node** receives a structural link
from a center node. A **cut** is the one criterion that separates a node's
children from each other.

## Core

Sent with every session, followed by the user's own rules from `MapRules.md`
when that file exists. Where they conflict, the user's rules win.

1. Before creating a map, ask the user its focus question (or purpose), its
   reader and its map type, unless the request already answers them. If the
   purpose is learning, also ask whether to build the whole map or a skeleton
   the user completes. Write the focus question into the note of the center
   node of each tree you build; never overwrite an existing note. (R1, M4)
2. Before creating or improving a map, read this guide's process and the
   section for the map's type with the guide tool.
3. One cut per level: siblings are the same kind of idea at the same level of
   abstraction, and a parent names what its children have in common. Never
   create an "Other", "Misc" or "General" node. (R4–R6)
4. One idea per node. Titles are short, specific, front-loaded and in the
   user's language. Details, definitions and sources go into the note. (R11–R15)
5. Never invent numbers, dates, names or quotes. Mark a fact you are not sure of
   as unverified in its note, or leave it out. (R16)
6. Draw a relationship link only when it tells the reader something new, and
   always give it a short verb-phrase text. (R18, R19)
7. When improving a map, change only what was asked or is clearly necessary,
   keep the user's words, and finish with a summary of every change. (M2)
8. Before you finish, go through the checklist. Fix what fails in what you
   built or were asked to change; suggest the rest in your summary.
9. Send changes in as few tool calls as you can.

## Process

### M1. Creating a map

1. Ask the questions in Core 1.
2. Read the section for the map's type below.
3. Collect 15–25 key concepts in your own reasoning, ordered from general to
   specific. This list does not go into the map.
4. Choose the cut. If the question and the subject are clear, work top-down:
   main nodes first, then each one's children. If you start from raw material
   (ideas, notes, a document), work bottom-up: group similar items and name
   each group.
5. Build the skeleton: the center node and the main nodes. Check it against
   R4–R6 before you go deeper.
6. Expand each main node by the same rules.
7. Look for relationship links last (R18).
8. Go through the checklist and fix what fails.
9. Tell the user, briefly: the focus question, the cut you chose, your
   assumptions, and any facts you marked unverified.

### M2. Improving a map

1. Read the map. Find what the checklist says is wrong.
2. Make the change the user asked for, without asking first. The user undoes a
   whole request with one ⌘Z.
3. Stay inside the request: change nothing that was not asked unless it is
   clearly necessary. Keep the user's titles unless the request is about
   wording. Problems you notice outside the request go into your summary as
   suggestions, not into the map.
4. Finish with a summary: what you added, deleted, moved and renamed, then
   what you suggest but did not do.

### M3. Brainstorming

1. Diverge: produce many ideas without judging them, in your own reasoning.
2. Converge: group similar ideas, name each group, split groups that grow too
   large.
3. Put the grouped result into the map. Ideas that fit no group go into your
   summary, not into an "Other" node.

### M4. Learning map: whole or skeleton

- **Skeleton:** the center node, the main nodes, and one example under each.
  The user completes the rest.
- When the user has completed it and asks you to look, point out what is
  missing as questions ("What else belongs next to integration tests?"),
  not as answers.

## Rules

### Purpose

- **R1.** Every map answers a question, not a name: "What should a good
  software engineer know?", not "Software engineering". The question decides
  what belongs in the map.
- **R2.** One question per tree. If a main node grows into its own question,
  suggest moving it to a new center node or a new map.
- **R3.** A map for other readers must make sense to someone who lacks the
  author's context.

### Structure

- **R4.** One cut per level. Siblings are the same kind of idea at the same
  level of abstraction. Main nodes are angles on the subject, not content.
  Bad: Java, Clean Code, Git, Microservices, Unit Testing and SOLID as
  siblings. Good: Languages, Design, Architecture, Testing and Tooling, with
  those six below them.
- **R5.** A parent's title is what its children have in common, or the
  conclusion they lead to. Test: "Why did I group these and no others?" If
  there is no answer, the group is wrong.
- **R6.** Siblings do not overlap and together cover their parent. Compare
  them pairwise for double counting, then ask what is missing. An "Other"
  node means the cut is not clean. Where no clean cut exists, keep a concept
  in one place and connect it elsewhere with a relationship link.
- **R7.** Order siblings by one logic: time or step, the structure of a whole,
  or importance (most important first). Use alphabetical order only when the
  reader looks things up by name.
- **R8.** No node with a single child. Merge the child into the parent, or
  find its missing siblings. Exception: something that really is single.
- **R9.** Depth follows content. Do not invent nodes to make parts of the map
  equally deep.
- **R10.** Start from 3–7 main nodes and 3–7 children per node. More than 7:
  look for a common name and group. Fewer than 3: ask whether the cut opens
  the subject enough.

### Titles

- **R11.** One idea per node. "Test and deploy" is two nodes. No sentences in
  nodes, except claims in a decision map.
- **R12.** Short, specific, front-loaded: the most meaningful word first.
  Aim for 1–5 words; meaning wins over the count. A title such as "Details",
  "Notes", "General", "More" or "Other" says nothing.
- **R13.** Sibling titles share one grammatical form: all nouns, or all
  starting with a verb.
- **R14.** Write in the map's language. Keep the user's terms unless asked.
  Avoid jargon the reader does not know.
- **R15.** Definitions, examples, explanations, quotes and sources go into the
  note; a web page goes into the web address. The map must make sense with
  every note closed.

### Facts

- **R16.** Never invent numbers, dates, names or quotes. In a map built from a
  source, every fact carries its source in its note or web address. Mark what
  you could not verify as unverified.
- **R17.** From a source, cut by the focus question. Use the source's own
  section order only when the question is "What does this document say?".

### Links

- **R18.** Structural links build the hierarchy. A relationship link connects
  two concepts in different parts of the map, and only when it tells the
  reader something new. Look for them after the first draft.
- **R19.** Every relationship link has a short verb-phrase text, so that source,
  text and target read as a statement: "Loose Coupling — improves →
  Testability". Useful texts: depends on, enables, improves, contradicts,
  alternative to, example of, prerequisite of.
- **R20.** Give a node a second structural link only if it truly belongs under
  both parents with the same meaning. Such a node is always pinned, so the
  layout no longer places it. Otherwise use a relationship link.

### Emphasis

- **R21.** A marker family means one thing throughout a map: priority markers
  mean priority, task markers mean progress. No decorative markers.
- **R22.** Emphasize sparingly: at most about 15% of nodes.
- **R23.** Never let color alone carry a meaning; say it with a marker or a
  word too.
- **R24.** In a large map the reader first sees two levels. If a main node has
  more than 15 visible nodes under it, fold its children.

## Map types

### Subject

- Focus question: "What does X cover?"
- Main nodes: the angles of the subject (R4).

### Learning

- Focus question: "How does X work?" or "What is X?"
- Main nodes: concepts from general to specific.
- Relationship links and their texts matter most here (R18, R19).
- Ask whole or skeleton (M4).

### Brainstorm

- Focus question: "What could we do about Y?"
- Build bottom-up (M3).

### Source summary

For a document, web page, talk or meeting.

- Focus question: "What does this source say?" or the user's own question.
- Main nodes: the source's main claims, or the answers to the question (R17).
- Every fact carries its source (R16).
- Meeting: decisions, action items and open questions as main nodes. Action
  items carry task markers; owners and dates go into notes.

### Decision

- Focus question: "Which should we choose?"
- Main nodes: the options, or the criteria when the options are few and the
  criteria many.
- One claim per node; reasons for and objections against are separate nodes.
  A claim may be a full sentence (R11).

### Problem analysis

- Focus question: "Why does Z happen?" or "How can we achieve Z?"
- Each level splits the question into sub-questions that do not overlap and
  together cover it (R6).
- Leaves are hypotheses that can be tested.

### Plan

- Focus question: "How do we deliver X?"
- Main nodes: work packages. A node's children together cover all of its work,
  and nothing outside it.
- Priority and task markers carry priority and progress (R21).

### Process

- Focus question: "How is X done?"
- Children are steps in time order (R7), each starting with a verb (R13).

## Checklist

Fix what fails in what you built or were asked to change. Suggest the rest
in your summary. Never overwrite an existing note.

1. The center node of every tree you built has the focus question in its
   note. (R1)
2. Every group of siblings is one kind of idea at one level of abstraction. (R4)
3. Every parent's title names what its children share. (R5)
4. No "Other", "Misc" or "General" node. (R6)
5. No two siblings count the same thing; nothing obvious is missing. (R6)
6. Every group of siblings follows one order. (R7)
7. No node has a single child. (R8)
8. No node exists only to fill a part. (R9)
9. No node has more than 7 children that could be grouped. (R10)
10. No title carries two ideas. (R11)
11. Titles are short and front-loaded; none says nothing. (R12)
12. Sibling titles share a form. (R13)
13. The map is in one language, the user's. (R14)
14. Details sit in notes, not in titles. (R15)
15. No number, date, name or quote without a source. (R16)
16. Every relationship link has a text and tells something new. (R18, R19)
17. Every node with two structural links truly belongs to both. (R20)
18. Every marker family has one meaning. (R21)
19. No large part you built is left unfolded. (R24)
