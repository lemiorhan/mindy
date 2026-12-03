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


SHEET, ROOT, RISK_1, RISK_2, LINES, LOOSE, RELATION, STYLE = map(xid, range(1, 9))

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


if __name__ == "__main__":
    unittest.main()
