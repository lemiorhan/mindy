"""Turns a real XMind file into a fixture that keeps its structure and style but none of its text.

Usage: python3 -I tools/xmind_anonymize.py ORIGINAL.xmind FIXTURE.xmind

The rules come from docs/plan.md, "Doğrulama yaklaşımı":
- A string survives only when its path matches ALLOWED_PATHS. Every other string becomes fake text
  of the same length, with its whitespace and letter case in place, so a field this script does not
  know is faked too. Numbers and booleans are kept.
- The fixture keeps only the zip entries this script writes. The thumbnail becomes a solid image of
  the same size.
- The leak check does not trust ALLOWED_PATHS. It collects every text of the original and fails if
  one of them appears in the fixture. It skips texts shorter than MIN_LEAK_LENGTH and texts that are
  XMind's own vocabulary (is_vocabulary), so a kept value outside that vocabulary fails the check.
- JSON object keys are neither faked nor searched.

Only the new format (content.json) is supported.
"""
import itertools
import json
import pathlib
import random
import re
import string
import struct
import sys
import zipfile
import zlib
from xml.etree import ElementTree

MIN_LEAK_LENGTH = 4

ALLOWED_PATHS = [re.compile(pattern) for pattern in (
    r"sheet\.(id|class|revisionId|topicPositioning|topicOverlapping|coreVersion)",
    r"sheet\.arrangeableLayerOrder\[\]",
    r"sheet\.settings\.infoItems/infoItem\[\]\.(mode|type)",
    r"sheet\.extensions\[\]\.(provider|content\.(centralTopic|mainTopic))",
    r"sheet\.theme\.(id|skeletonThemeId)",
    r"sheet\.theme\.[^.]+\.(id|styleId|type|properties\.[^.]+)",
    r"(sheet|topic|relationship)\.style\.(id|type|properties\.[^.]+)",
    r"topic\.(id|class|structureClass|branch)",
    r"topic\.extensions\[\]\.(provider|content\[\]\.(name|content))",
    r"relationship\.(id|end1Id|end2Id)",
    r"metadata\.(creator\.name|creator\.version|dataStructureVersion|layoutEngineVersion|activeSheetId)",
)]

THUMBNAIL = "Thumbnails/thumbnail.png"

STANDARD_ENTRIES = {
    "content.json", "content.xml", "metadata.json", "manifest.json", "Thumbnails/", THUMBNAIL,
    "Thumbnails/thumbnail.jpg", "META-INF/manifest.xml", "meta.xml", "styles.xml",
}

KNOWN_WORDS = {
    "actived", "bold", "boundary", "card", "center", "column", "columns", "dash", "fixed", "folded",
    "free", "gradient", "handdrawn-solid", "hidden", "href", "inactived", "inherited", "italic",
    "label", "left", "line-through", "manual", "map", "minorTopic", "none", "normal", "note",
    "overlap", "relationship", "right", "right-number", "sheet", "solid", "summary", "tapered",
    "task", "topic", "Vana",
}

KNOWN_FONTS = {
    "Aller Display", "Apple Color Emoji", "Avenir Next", "Clear Sans Medium", "Georgia",
    "Hiragino Sans", "Microsoft JhengHei", "Microsoft YaHei", "Montserrat", "NeverMind",
    "Noto Color Emoji", "Nunito Sans", "Open Sans", "PingFang SC", "Raleway", "Roboto Mono",
    "Segoe UI Emoji", "Segoe UI Symbol", "TrasandinaW03-Bold", "TrasandinaW03-Medium", "Verdana",
    "sans-serif",
}

HEX_COLOR = r"#[0-9A-Fa-f]{3,8}"

VOCABULARY = [re.compile(pattern) for pattern in (
    HEX_COLOR,
    rf"{HEX_COLOR}( {HEX_COLOR})+",
    r"org\.xmind\.[\w.\-]+",
    r"-?\d*\.?\d+(pt|px|%)?",
    r"\d+(\.\d+)+",
    r"(CUSTOM-)?[0-9a-z]{26}",
    r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
)]

JSON_ROOTS = {"content.json": "content", "metadata.json": "metadata"}


class LeakCheckError(Exception):
    pass


def child_path(path, key):
    if path == "sheet" and key == "rootTopic":
        return "topic"
    return f"{path}.{key}"


def element_path(path):
    if path == "content":
        return "sheet"
    if path == "sheet.relationships":
        return "relationship"
    if re.fullmatch(r"topic\.children\.[^.]+", path):
        return "topic"
    return f"{path}[]"


def rewrite(value, path, replace):
    """Returns a copy of `value` in which every string is replaced by replace(path, string)."""
    if isinstance(value, dict):
        return {key: rewrite(inner, child_path(path, key), replace) for key, inner in value.items()}
    if isinstance(value, list):
        return [rewrite(inner, element_path(path), replace) for inner in value]
    if isinstance(value, str):
        return replace(path, value)
    return value


def is_allowed(path):
    return any(pattern.fullmatch(path) for pattern in ALLOWED_PATHS)


def is_vocabulary(text):
    text = text.strip()
    if text in KNOWN_WORDS or text in STANDARD_ENTRIES:
        return True
    if any(pattern.fullmatch(text) for pattern in VOCABULARY):
        return True
    return all(font.strip().strip("'\"") in KNOWN_FONTS for font in text.split(","))


def texts(archive):
    """Every decoded text in a zip, with where it was found."""
    found = []
    for name in archive.namelist():
        found.append(("zip entry name", name))
        if name.endswith(".json"):
            def collect(path, value, name=name):
                found.append((f"{name}: {path}", value))
                return value
            rewrite(json.loads(archive.read(name)), JSON_ROOTS.get(name, name), collect)
        elif name.endswith(".xml"):
            for element in ElementTree.fromstring(archive.read(name)).iter():
                values = (element.text, element.tail, *element.attrib.values())
                found.extend((f"{name}: <{element.tag}>", value) for value in values if value)
    return found


def searched_texts(archive):
    return {text for _, text in texts(archive) if len(text) >= MIN_LEAK_LENGTH and not is_vocabulary(text)}


class Faker:
    """Fake text that is deterministic and contains no original text.

    Two strings get the same fake only when 100 attempts found no unused one.
    """

    def __init__(self, originals):
        self.originals = originals
        self.used = set()
        self.count = 0

    def __call__(self, original):
        if not original.strip():
            return original
        self.count += 1
        for attempt in itertools.count():
            rng = random.Random(f"{self.count}:{attempt}")
            text = "".join(
                character if character.isspace()
                else rng.choice(string.ascii_uppercase if character.isupper() else string.ascii_lowercase)
                for character in original
            )
            if any(found in text for found in self.originals):
                continue
            if text in self.used and attempt < 100:
                continue
            self.used.add(text)
            return text


def png_size(data):
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError("the thumbnail is not a PNG")
    return struct.unpack(">II", data[16:24])


def solid_png(width, height):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    row = b"\x00" + b"\xcc\xcc\xcc" * width
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(row * height, 9)) + chunk(b"IEND", b""))


def anonymize(original_path, fixture_path):
    with zipfile.ZipFile(original_path) as original:
        names = original.namelist()
        fake = Faker(searched_texts(original))

        def keep_or_fake(path, value):
            return value if is_allowed(path) else fake(value)

        entries = {}
        for name in ("content.json", "metadata.json"):
            if name in names:
                document = rewrite(json.loads(original.read(name)), JSON_ROOTS[name], keep_or_fake)
                entries[name] = json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode()
        if THUMBNAIL in names:
            entries[THUMBNAIL] = solid_png(*png_size(original.read(THUMBNAIL)))
    manifest = {"file-entries": {name: {} for name in sorted(entries)}}
    entries["manifest.json"] = json.dumps(manifest, separators=(",", ":")).encode()
    with zipfile.ZipFile(fixture_path, "w") as fixture:
        for name, data in entries.items():
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            fixture.writestr(info, data)


def check(original_path, fixture_path):
    """Raises LeakCheckError if a text of the original appears in the fixture, or if there was nothing to search."""
    with zipfile.ZipFile(original_path) as original:
        searched = searched_texts(original)
    if not searched:
        raise LeakCheckError("The leak check found no text to search for in the original.")
    with zipfile.ZipFile(fixture_path) as fixture:
        targets = [(where, text) for where, text in texts(fixture) if not is_vocabulary(text)]
    leaks = sorted({where for where, text in targets if any(found in text for found in searched)})
    if leaks:
        raise LeakCheckError("Original text found in: " + "; ".join(leaks))


def main():
    original, fixture = map(pathlib.Path, sys.argv[1:3])
    anonymize(original, fixture)
    try:
        check(original, fixture)
    except LeakCheckError as error:
        fixture.unlink()
        sys.exit(f"{error} The fixture was deleted.")
    print(f"{fixture}: no original text found.")


if __name__ == "__main__":
    main()
