import json
import pathlib
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile
import zlib

import xmind_anonymize as anonymizer

SCRIPT = pathlib.Path(__file__).with_name("xmind_anonymize.py")


def xid(number):
    return f"{number:026d}"


SHEET, ROOT, RISK_1, RISK_2, LINES, LOOSE, RELATION, STYLE, THEME = map(xid, range(1, 10))

HREF = "https://intranet.example.com/payments"


def original_content(root_style=None, attached_titles=("Risk Review", "Risk Review", "Line one\nLine two")):
    return [{
        "id": SHEET, "class": "sheet", "title": "Quarterly Plan",
        "rootTopic": {
            "id": ROOT, "class": "topic", "title": "Payment Service Ödeme",
            "structureClass": "org.xmind.ui.logic.right",
            "style": {"id": STYLE, "properties": {"svg:fill": "#FF0000", "fo:font-family": "Open Sans", **(root_style or {})}},
            "href": HREF,
            "notes": {"plain": {"content": "Call the bank on Monday"}},
            "unknownField": "Secret Roadmap Item",
            "children": {
                "attached": [
                    {"id": topic_id, "class": "topic", "title": title}
                    for topic_id, title in zip((RISK_1, RISK_2, LINES), attached_titles)
                ],
                "detached": [{"id": LOOSE, "class": "topic", "title": "Loose Thought", "position": {"x": 10.5, "y": -20}}],
            },
        },
        "relationships": [{"id": RELATION, "end1Id": RISK_1, "end2Id": LOOSE, "title": "depends on vendor"}],
    }]


METADATA = {
    "creator": {"name": "Vana", "version": "24.01.14362"},
    "dataStructureVersion": "2",
    "layoutEngineVersion": "3",
    "activeSheetId": SHEET,
    "modifier": "Jane Example",
}


def png_chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def png(rows):
    height, width = len(rows), len(rows[0])
    pixels = b"".join(b"\x00" + b"".join(bytes(pixel) for pixel in row) for row in rows)
    return (b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + png_chunk(b"IDAT", zlib.compress(pixels)) + png_chunk(b"IEND", b""))


def png_pixels(data):
    """Width, height and the set of RGB pixels of an 8-bit RGB PNG with no row filters."""
    chunks, offset = {}, 8
    while offset < len(data):
        length, kind = struct.unpack(">I4s", data[offset:offset + 8])
        chunks[kind] = chunks.get(kind, b"") + data[offset + 8:offset + 8 + length]
        offset += 12 + length
    width, height, depth, color = struct.unpack(">IIBB", chunks[b"IHDR"][:10])
    assert (depth, color) == (8, 2)
    raw = zlib.decompress(chunks[b"IDAT"])
    stride = 1 + 3 * width
    rows = [raw[start:start + stride] for start in range(0, len(raw), stride)]
    assert all(row[0] == 0 for row in rows)
    return width, height, {row[i:i + 3] for row in rows for i in range(1, stride, 3)}


THUMBNAIL = png([[(255, 0, 0), (0, 255, 0), (0, 0, 255)], [(9, 9, 9), (200, 100, 50), (0, 0, 0)]])


def write_zip(path, entries):
    with zipfile.ZipFile(path, "w") as archive:
        for name, data in entries.items():
            archive.writestr(name, data)


def write_original(path, content=None):
    write_zip(path, {
        "content.json": json.dumps(content or original_content()),
        "content.xml": "<xmap-content><notice>Placeholder notice</notice></xmap-content>",
        "metadata.json": json.dumps(METADATA),
        "manifest.json": json.dumps({"file-entries": {"content.json": {}, "resources/holiday-photo.png": {}}}),
        "Thumbnails/thumbnail.png": THUMBNAIL,
        "resources/holiday-photo.png": b"photo",
        f"Revisions/{SHEET}/revisions.xml": '<revisions><revision creator-name="Jane Example"/></revisions>',
    })


class AnonymizerTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = pathlib.Path(directory.name)
        self.original = self.directory / "original.xmind"
        self.fixture = self.directory / "fixture.xmind"
        write_original(self.original)
        anonymizer.anonymize(self.original, self.fixture)

    def read_json(self, name, path=None):
        with zipfile.ZipFile(path or self.fixture) as archive:
            return json.loads(archive.read(name))

    def planted(self, entries):
        """A copy of the fixture with `entries` added or replaced."""
        path = self.directory / "planted.xmind"
        with zipfile.ZipFile(self.fixture) as fixture:
            kept = {name: fixture.read(name) for name in fixture.namelist() if name not in entries}
        write_zip(path, {**kept, **entries})
        return path

    def planted_title(self, title, ensure_ascii=False):
        content = self.read_json("content.json")
        content[0]["rootTopic"]["children"]["attached"][2]["title"] = title
        return self.planted({"content.json": json.dumps(content, ensure_ascii=ensure_ascii)})

    def test_fake_text_keeps_the_length_whitespace_and_letter_case_of_the_original(self):
        root = self.read_json("content.json")[0]["rootTopic"]
        self.assertRegex(root["title"], r"\A[A-Z][a-z]{6} [A-Z][a-z]{6} [A-Z][a-z]{4}\Z")
        self.assertRegex(root["children"]["attached"][2]["title"], r"\A[A-Z][a-z]{3} [a-z]{3}\n[A-Z][a-z]{3} [a-z]{3}\Z")
        self.assertRegex(root["href"], rf"\A[a-z]{{{len(HREF)}}}\Z")

    def test_the_same_text_twice_gets_two_different_fakes(self):
        first, second, _ = (topic["title"] for topic in self.read_json("content.json")[0]["rootTopic"]["children"]["attached"])
        self.assertRegex(first, r"\A[A-Z][a-z]{3} [A-Z][a-z]{5}\Z")
        self.assertRegex(second, r"\A[A-Z][a-z]{3} [A-Z][a-z]{5}\Z")
        self.assertNotEqual(first, second)

    def test_a_fake_never_contains_an_original_text(self):
        fake = anonymizer.Faker({"e", "t", "a"})("x" * 40)
        self.assertRegex(fake, r"\A[a-z]{40}\Z")
        self.assertEqual(set(fake) & {"e", "t", "a"}, set())

    def test_the_same_original_gives_the_same_bytes(self):
        again = self.directory / "again.xmind"
        anonymizer.anonymize(self.original, again)
        self.assertEqual(self.fixture.read_bytes(), again.read_bytes())

    def test_structure_style_and_positions_are_kept(self):
        sheet = self.read_json("content.json")[0]
        root = sheet["rootTopic"]
        self.assertEqual((sheet["id"], sheet["class"]), (SHEET, "sheet"))
        self.assertEqual((root["id"], root["class"]), (ROOT, "topic"))
        self.assertEqual(root["structureClass"], "org.xmind.ui.logic.right")
        self.assertEqual(root["style"], {"id": STYLE, "properties": {"svg:fill": "#FF0000", "fo:font-family": "Open Sans"}})
        self.assertEqual([topic["id"] for topic in root["children"]["attached"]], [RISK_1, RISK_2, LINES])
        self.assertEqual(root["children"]["detached"][0]["position"], {"x": 10.5, "y": -20})
        relationship = sheet["relationships"][0]
        self.assertEqual((relationship["id"], relationship["end1Id"], relationship["end2Id"]), (RELATION, RISK_1, LOOSE))
        metadata = self.read_json("metadata.json")
        self.assertEqual(metadata["creator"], {"name": "Vana", "version": "24.01.14362"})
        self.assertEqual(metadata["activeSheetId"], SHEET)

    def test_text_and_fields_the_script_does_not_know_are_faked(self):
        sheet = self.read_json("content.json")[0]
        root = sheet["rootTopic"]
        faked = {
            "Quarterly Plan": sheet["title"],
            "Secret Roadmap Item": root["unknownField"],
            HREF: root["href"],
            "Call the bank on Monday": root["notes"]["plain"]["content"],
            "Loose Thought": root["children"]["detached"][0]["title"],
            "depends on vendor": sheet["relationships"][0]["title"],
            "Jane Example": self.read_json("metadata.json")["modifier"],
        }
        for original, fake in faked.items():
            with self.subTest(original=original):
                self.assertNotEqual(fake, original)
                self.assertEqual(len(fake), len(original))

    def test_only_the_entries_the_script_writes_are_kept_and_the_manifest_lists_them(self):
        with zipfile.ZipFile(self.fixture) as fixture:
            self.assertEqual(
                sorted(fixture.namelist()),
                ["Thumbnails/thumbnail.png", "content.json", "manifest.json", "metadata.json"],
            )
        self.assertEqual(
            self.read_json("manifest.json"),
            {"file-entries": {"Thumbnails/thumbnail.png": {}, "content.json": {}, "metadata.json": {}}},
        )

    def test_the_thumbnail_becomes_one_color_at_the_same_size(self):
        with zipfile.ZipFile(self.fixture) as fixture:
            width, height, pixels = png_pixels(fixture.read("Thumbnails/thumbnail.png"))
        self.assertEqual((width, height), (3, 2))
        self.assertEqual(len(pixels), 1)

    def test_a_fixture_without_original_text_passes_the_leak_check(self):
        anonymizer.check(self.original, self.fixture)

    def test_an_original_title_planted_in_the_fixture_fails_the_leak_check_without_printing_it(self):
        with self.assertRaises(anonymizer.LeakCheckError) as caught:
            anonymizer.check(self.original, self.planted_title("see Payment Service Ödeme here"))
        self.assertIn("content.json: topic.title", str(caught.exception))
        self.assertNotIn("Payment", str(caught.exception))

    def test_an_original_title_planted_with_json_escapes_fails_the_leak_check(self):
        planted = self.planted_title("Payment Service Ödeme", ensure_ascii=True)
        with zipfile.ZipFile(planted) as fixture:
            self.assertNotIn("Ödeme".encode(), fixture.read("content.json"))
        with self.assertRaises(anonymizer.LeakCheckError):
            anonymizer.check(self.original, planted)

    def test_an_original_text_in_an_xml_attribute_fails_the_leak_check(self):
        planted = self.planted({"content.xml": '<xmap-content><topic note="was Risk Review"/></xmap-content>'})
        with self.assertRaises(anonymizer.LeakCheckError) as caught:
            anonymizer.check(self.original, planted)
        self.assertIn("content.xml", str(caught.exception))

    def test_an_original_text_in_a_zip_entry_name_fails_the_leak_check(self):
        planted = self.planted({"resources/Risk Review.png": b"x"})
        with self.assertRaises(anonymizer.LeakCheckError) as caught:
            anonymizer.check(self.original, planted)
        self.assertIn("zip entry name", str(caught.exception))

    def test_the_leak_check_fails_when_the_original_has_no_text_to_search_for(self):
        bare = self.directory / "bare.xmind"
        write_zip(bare, {"content.json": json.dumps(
            [{"id": SHEET, "class": "sheet", "title": "Ab", "rootTopic": {"id": ROOT, "class": "topic", "title": "Cd"}}]
        )})
        fixture = self.directory / "bare-fixture.xmind"
        anonymizer.anonymize(bare, fixture)
        with self.assertRaisesRegex(anonymizer.LeakCheckError, "no text to search"):
            anonymizer.check(bare, fixture)

    def test_texts_shorter_than_min_leak_length_are_not_searched(self):
        write_original(self.original, original_content(attached_titles=("Xyz", "Abcd", "Line one\nLine two")))
        anonymizer.anonymize(self.original, self.fixture)
        anonymizer.check(self.original, self.planted_title("Xyz"))
        with self.assertRaises(anonymizer.LeakCheckError):
            anonymizer.check(self.original, self.planted_title("Abcd"))

    def test_a_kept_value_that_is_not_xmind_vocabulary_deletes_the_fixture(self):
        original = self.directory / "font.xmind"
        fixture = self.directory / "font-fixture.xmind"
        write_original(original, original_content(root_style={"fo:font-family": "Quarterly Revenue Plan"}))
        result = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), str(original), str(fixture)], capture_output=True, text=True
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(fixture.exists())
        self.assertIn("topic.style.properties.fo:font-family", result.stderr)
        self.assertNotIn("Quarterly Revenue Plan", result.stderr)


PHOTO = png([[(10, 20, 30), (40, 50, 60), (70, 80, 90), (1, 2, 3)]] * 3)


def content_with_contents():
    """Bold spells "Make it bold" in two runs; Loose runs spell something else than the title."""
    return [{
        "id": SHEET, "class": "sheet", "title": "Quarterly Plan",
        "rootTopic": {
            "id": ROOT, "title": "Payment Service", "markers": [{"markerId": "priority-1"}],
            "image": {"src": "xap:resources/holiday-photo.png", "width": 40, "height": 30},
            "children": {"attached": [
                {"id": RISK_1, "title": "Make it bold", "attributedTitle": [
                    {"text": "Make it "}, {"text": "bold", "fo:font-weight": "700", "fo:color": "#FF0000"},
                ]},
                {"id": RISK_2, "title": "Other title", "attributedTitle": [{"text": "Stale words", "fo:font-weight": "700"}]},
            ]},
        },
    }]


class ContentTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = pathlib.Path(directory.name)
        self.original = self.directory / "original.xmind"
        self.fixture = self.directory / "fixture.xmind"
        write_zip(self.original, {
            "content.json": json.dumps(content_with_contents()),
            "Thumbnails/thumbnail.png": THUMBNAIL,
            "resources/": b"",
            "resources/holiday-photo.png": PHOTO,
        })
        anonymizer.anonymize(self.original, self.fixture)
        with zipfile.ZipFile(self.fixture) as fixture:
            self.names = sorted(fixture.namelist())
            self.root = json.loads(fixture.read("content.json"))[0]["rootTopic"]
            self.image = fixture.read("resources/image-1.png") if "resources/image-1.png" in self.names else None

    def test_an_image_gets_a_neutral_name_and_becomes_one_color_at_its_size(self):
        self.assertEqual(self.names, ["Thumbnails/thumbnail.png", "content.json", "manifest.json", "resources/image-1.png"])
        self.assertEqual(self.root["image"], {"src": "xap:resources/image-1.png", "width": 40, "height": 30})
        width, height, pixels = png_pixels(self.image)
        self.assertEqual((width, height, len(pixels)), (4, 3, 1))

    def test_runs_that_spell_their_title_still_spell_its_fake_and_keep_their_format(self):
        bold, other = self.root["children"]["attached"]
        self.assertNotEqual(bold["title"], "Make it bold")
        self.assertEqual("".join(run["text"] for run in bold["attributedTitle"]), bold["title"])
        self.assertEqual([len(run["text"]) for run in bold["attributedTitle"]], [8, 4])
        self.assertEqual(bold["attributedTitle"][1]["fo:font-weight"], "700")
        self.assertEqual(bold["attributedTitle"][1]["fo:color"], "#FF0000")
        self.assertNotEqual(other["attributedTitle"][0]["text"], "Stale words")
        self.assertEqual(len(other["attributedTitle"][0]["text"]), len("Stale words"))

    def test_a_marker_id_is_kept(self):
        self.assertEqual(self.root["markers"], [{"markerId": "priority-1"}])

    def test_the_fixture_passes_the_leak_check(self):
        anonymizer.check(self.original, self.fixture)


XML_CONTENT = """<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<xmap-content xmlns="urn:xmind:xmap:xmlns:content:2.0" xmlns:fo="http://www.w3.org/1999/XSL/Format"
 xmlns:svg="http://www.w3.org/2000/svg" xmlns:xhtml="http://www.w3.org/1999/xhtml" xmlns:xlink="http://www.w3.org/1999/xlink"
 modified-by="Jane Example" timestamp="1503058545540" version="2.0">
<sheet id="s1" theme="{THEME}" timestamp="1503058545540"><topic id="{ROOT}" structure-class="org.xmind.ui.map.unbalanced" modified-by="Jane Example">
<title svg:width="120">Payment Service&#0; Ödeme</title>
<children><topics type="attached">
<topic id="a" branch="folded" style-id="st1" xlink:href="https://intranet.example.com/payments"><title>Risk Review</title>
<xhtml:img svg:height="30" svg:width="40" xhtml:src="xap:attachments/holiday-photo.png"/>
<notes><plain>Call the bank on Monday</plain><html><xhtml:p>Call <xhtml:span style-id="st1">the bank</xhtml:span> on Monday</xhtml:p></html></notes>
<marker-refs><marker-ref marker-id="priority-1"/></marker-refs></topic>
</topics><topics type="detached"><topic id="b"><title>Loose Thought</title><position svg:x="10" svg:y="-20"/></topic></topics></children>
<extensions><extension provider="org.xmind.ui.map.unbalanced"><content><right-number>2</right-number></content></extension></extensions>
</topic><relationships><relationship end1="a" end2="b" id="r1"><title>depends on vendor</title></relationship></relationships>
<title>Quarterly Plan</title></sheet></xmap-content>""".replace("{THEME}", THEME).replace("{ROOT}", ROOT)

XML_STYLES = """<?xml version="1.0" encoding="UTF-8" standalone="no"?>
<xmap-styles xmlns="urn:xmind:xmap:xmlns:style:2.0" xmlns:fo="http://www.w3.org/1999/XSL/Format" xmlns:svg="http://www.w3.org/2000/svg" version="2.0">
<styles><style id="st1" type="topic"><topic-properties svg:fill="#123456" fo:font-family="Open Sans"/></style></styles>
<master-styles><style id="{THEME}" name="Secret Board Theme" type="theme"><theme-properties>
<default-style style-family="centralTopic" style-id="st1"/></theme-properties></style></master-styles></xmap-styles>""".replace("{THEME}", THEME)


class XMind8Tests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.directory = pathlib.Path(directory.name)
        self.original = self.directory / "original.xmind"
        self.fixture = self.directory / "fixture.xmind"
        write_zip(self.original, {
            "content.xml": XML_CONTENT,
            "styles.xml": XML_STYLES,
            "meta.xml": '<meta><Author><Name>Jane Example</Name></Author></meta>',
            "META-INF/manifest.xml": "<manifest/>",
            "Thumbnails/thumbnail.png": THUMBNAIL,
            "attachments/": b"",
            "attachments/holiday-photo.png": PHOTO,
            "Revisions/r/rev-1.xml": "<xmap-content><title>Old Secret Title</title></xmap-content>",
        })
        anonymizer.anonymize(self.original, self.fixture)
        with zipfile.ZipFile(self.fixture) as fixture:
            self.names = sorted(fixture.namelist())
            self.content = anonymizer.parse_xml(fixture.read("content.xml"))
            self.styles = anonymizer.parse_xml(fixture.read("styles.xml"))

    def elements(self, root, name):
        return [element for element in root.iter() if anonymizer.local(element.tag) == name]

    def attributes(self, element):
        return {anonymizer.local(key): value for key, value in element.attrib.items()}

    def test_only_the_content_its_styles_the_thumbnail_and_the_images_are_kept(self):
        self.assertEqual(self.names, ["Thumbnails/thumbnail.png", "attachments/image-1.png", "content.xml", "styles.xml"])

    def test_structure_positions_markers_and_style_are_kept_and_names_and_times_dropped(self):
        topics = {self.attributes(topic)["id"]: self.attributes(topic) for topic in self.elements(self.content, "topic")}
        self.assertEqual(topics[ROOT], {"id": ROOT, "structure-class": "org.xmind.ui.map.unbalanced"})
        self.assertEqual({key: value for key, value in topics["a"].items() if key != "href"},
                         {"id": "a", "branch": "folded", "style-id": "st1"})
        self.assertEqual(self.attributes(self.elements(self.content, "position")[0]), {"x": "10", "y": "-20"})
        self.assertEqual(self.attributes(self.elements(self.content, "marker-ref")[0]), {"marker-id": "priority-1"})
        self.assertEqual(self.elements(self.content, "right-number")[0].text, "2")
        self.assertEqual(self.attributes(self.elements(self.content, "img")[0]),
                         {"width": "40", "height": "30", "src": "xap:attachments/image-1.png"})
        self.assertEqual(self.attributes(self.elements(self.content, "relationship")[0]), {"id": "r1", "end1": "a", "end2": "b"})
        self.assertEqual(self.attributes(self.elements(self.styles, "topic-properties")[0]),
                         {"fill": "#123456", "font-family": "Open Sans"})
        self.assertEqual(self.attributes(self.elements(self.styles, "default-style")[0]),
                         {"style-family": "centralTopic", "style-id": "st1"})
        self.assertNotIn("modified-by", self.attributes(self.content))

    def test_text_links_and_theme_names_are_faked_at_their_length(self):
        titles = [title.text for title in self.elements(self.content, "title")]
        originals = ["Payment Service Ödeme", "Risk Review", "Loose Thought", "depends on vendor", "Quarterly Plan"]
        self.assertEqual([len(title) for title in titles], [len(title) for title in originals])
        self.assertEqual(set(titles) & set(originals), set())
        href = self.attributes(self.elements(self.content, "topic")[1])["href"]
        self.assertRegex(href, rf"\A[a-z]{{{len('https://intranet.example.com/payments')}}}\Z")
        self.assertNotEqual(self.elements(self.content, "plain")[0].text, "Call the bank on Monday")
        self.assertRegex(self.attributes(self.elements(self.styles, "style")[1])["name"], r"\A[A-Z][a-z]{5} [A-Z][a-z]{4} [A-Z][a-z]{4}\Z")

    def test_the_fixture_passes_the_leak_check(self):
        anonymizer.check(self.original, self.fixture)


if __name__ == "__main__":
    unittest.main()
