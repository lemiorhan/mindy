import json
import pathlib
import subprocess
import sys
import tempfile
import unittest
import zipfile

SCRIPT = pathlib.Path(__file__).with_name("xmind_count.py")
FIXTURES = pathlib.Path(__file__).parent.parent / "MindyCore" / "Tests" / "MindyCoreTests" / "Fixtures"


def topic(title, **children):
    found = {"id": title, "title": title}
    if children:
        found["children"] = children
    return found


def write_zip(path, entries):
    path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(path, "w") as archive:
        for name, text in entries.items():
            archive.writestr(name, text)


ONE_TOPIC = json.dumps([{"id": "s", "title": "S", "rootTopic": topic("root")}])
NOTHING = {"relationships": 0, "relationshipTexts": 0, "freeNodes": 0, "folded": 0, "hidden": 0, "images": 0, "webAddresses": 0, "notes": 0, "markers": 0}
ONE_TOPIC_COUNTS = {**NOTHING, "nodes": 1}

ONE_XML_TOPIC = (
    '<?xml version="1.0" encoding="UTF-8"?><xmap-content xmlns="urn:xmind:xmap:xmlns:content:2.0">'
    '<sheet id="s"><topic id="root"><title>Root</title></topic></sheet></xmap-content>'
)

# Two sheets. The first: Root has A (folded, holding B, which holds C) and D attached, and E
# detached; E holds F. A has an image, B a web address, D a note and two markers. A title has a
# reference to the NUL character, which XML 1.0 forbids. Of the two relationships, one has text
# and one an empty title. The second sheet: a lone root.
XML_SHEETS = """<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<xmap-content xmlns="urn:xmind:xmap:xmlns:content:2.0" xmlns:fo="http://www.w3.org/1999/XSL/Format"
 xmlns:svg="http://www.w3.org/2000/svg" xmlns:xhtml="http://www.w3.org/1999/xhtml" xmlns:xlink="http://www.w3.org/1999/xlink" version="2.0">
<sheet id="s1"><topic id="root"><title>Root&#0;</title><children>
  <topics type="attached">
    <topic id="a" branch="folded"><title>A</title><xhtml:img svg:height="20" svg:width="30" xhtml:src="xap:attachments/a.png"/>
      <children><topics type="attached"><topic id="b" xlink:href="https://example.com"><title>B</title>
        <children><topics type="attached"><topic id="c"><title>C</title></topic></topics></children></topic></topics></children>
    </topic>
    <topic id="d"><title>D</title><notes><plain>note</plain></notes>
      <marker-refs><marker-ref marker-id="priority-1"/><marker-ref marker-id="smiley-laugh"/></marker-refs></topic>
  </topics>
  <topics type="detached"><topic id="e"><title>E</title><position svg:x="10" svg:y="20"/>
    <children><topics type="attached"><topic id="f"><title>F</title></topic></topics></children></topic></topics>
</children></topic>
<relationships><relationship end1="a" end2="d" id="r1"><title>uses</title></relationship><relationship end1="c" end2="e" id="r2"><title></title></relationship></relationships>
<title>Sheet 1</title></sheet>
<sheet id="s2"><topic id="lone"><title>Lone</title></topic><title>Sheet 2</title></sheet>
</xmap-content>"""


class CounterTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.folder = pathlib.Path(directory.name)

    def count(self, folder=None):
        result = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), str(folder or self.folder)], capture_output=True, text=True, check=True
        )
        return json.loads(result.stdout)

    def test_the_fixture_counts_file_is_what_the_counter_prints_for_the_fixtures(self):
        stored = json.loads((FIXTURES / "counts.json").read_text())
        self.assertTrue(stored)
        self.assertEqual(self.count(FIXTURES), stored)

    def test_every_kind_of_child_is_a_node_and_only_detached_children_are_free(self):
        sheets = [
            {
                "id": "s1", "title": "One",
                "rootTopic": topic(
                    "root",
                    attached=[topic("a"), topic("b", attached=[topic("c")])],
                    detached=[topic("d", attached=[topic("e")])],
                    summary=[topic("s")],
                    callout=[topic("k")],
                ),
                "relationships": [
                    {"id": "r1", "end1Id": "a", "end2Id": "d", "title": "uses"},
                    {"id": "r2", "end1Id": "c", "end2Id": "e", "title": ""},
                    {"id": "r3", "end1Id": "b", "end2Id": "a"},
                ],
            },
            {"id": "s2", "title": "Two", "rootTopic": topic("lone")},
        ]
        write_zip(self.folder / "map.xmind", {"content.json": json.dumps(sheets)})
        self.assertEqual(self.count(), {"map.xmind": {**NOTHING, "nodes": 9, "relationships": 3, "relationshipTexts": 1, "freeNodes": 1}})

    def test_folding_hides_every_attached_topic_below_and_contents_are_counted_per_topic(self):
        folded = topic("a", attached=[topic("b", attached=[topic("c")])])
        folded["branch"] = "folded"
        folded["image"] = {"src": "xap:resources/a.png"}
        inner = topic("i", attached=[topic("j")])
        inner["branch"] = "folded"
        folded["children"]["attached"][0]["children"]["attached"].append(inner)
        noted = topic("d")
        noted.update(href="https://example.com", notes={"plain": {"content": "n"}}, markers=[{"markerId": "priority-1"}, {"markerId": "x"}])
        root = topic("root", attached=[folded, noted], detached=[topic("e", attached=[topic("f")])])
        root["branch"] = "folded"
        write_zip(self.folder / "map.xmind", {"content.json": json.dumps([{"id": "s", "title": "S", "rootTopic": root}])})
        self.assertEqual(self.count(), {"map.xmind": {
            "nodes": 9, "relationships": 0, "relationshipTexts": 0, "freeNodes": 1, "folded": 3, "hidden": 6, "images": 1, "webAddresses": 1,
            "notes": 1, "markers": 2,
        }})

    def test_an_xmind_8_file_is_counted_from_its_content_xml(self):
        write_zip(self.folder / "old.xmind", {"content.xml": XML_SHEETS})
        self.assertEqual(self.count(), {"old.xmind": {
            "nodes": 8, "relationships": 2, "relationshipTexts": 1, "freeNodes": 1, "folded": 1, "hidden": 2, "images": 1, "webAddresses": 1,
            "notes": 1, "markers": 2,
        }})

    def test_files_of_both_formats_that_are_not_conflicted_copies_are_listed(self):
        write_zip(self.folder / "new.xmind", {"content.json": ONE_TOPIC, "content.xml": "not read"})
        write_zip(self.folder / "old.xmind", {"content.xml": ONE_XML_TOPIC})
        write_zip(self.folder / "neither.xmind", {"meta.xml": "<meta/>"})
        write_zip(self.folder / "new (Mac's conflicted copy 2024-01-01).xmind", {"content.json": ONE_TOPIC})
        write_zip(self.folder / "export.zip", {"content.json": ONE_TOPIC})
        (self.folder / "broken.xmind").write_text("not a zip")
        self.assertEqual(self.count(), {"new.xmind": ONE_TOPIC_COUNTS, "old.xmind": ONE_TOPIC_COUNTS})

    def test_files_in_subfolders_are_listed_by_their_path_in_the_folder(self):
        write_zip(self.folder / "talks" / "2024" / "inner.xmind", {"content.json": ONE_TOPIC})
        self.assertEqual(self.count(), {"talks/2024/inner.xmind": ONE_TOPIC_COUNTS})


if __name__ == "__main__":
    unittest.main()
