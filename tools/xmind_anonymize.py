"""Turns a real XMind file into a fixture that keeps its structure and style but none of its text.

Usage: python3 -I tools/xmind_anonymize.py ORIGINAL.xmind FIXTURE.xmind

The rules come from docs/plan.md, "Doğrulama yaklaşımı":
- A string survives only when its path matches ALLOWED_PATHS. Every other string becomes fake text
  of the same length, with its whitespace and letter case in place, so a field this script does not
  know is faked too. Numbers and booleans are kept.
- The fixture keeps only the zip entries this script writes. `Thumbnails/thumbnail.png`, in either
  format, and every image a topic shows become solid images of the same size, and the images get
  neutral names, since a file name is content too. Any other thumbnail is not written.
- The runs of an attributedTitle that spell their title are cut from the title's fake text, so they
  still spell it and Mindy still reads their format.
- The leak check does not trust ALLOWED_PATHS. It collects every text of the original and fails if
  one of them appears in the fixture. It skips texts shorter than MIN_LEAK_LENGTH and texts that are
  XMind's own vocabulary (is_vocabulary), so a kept value outside that vocabulary fails the check.
- JSON object keys are neither faked nor searched.

An XMind 8 file (content.xml and styles.xml, no content.json) follows the same rules: an attribute
survives only when KEPT_ATTRIBUTES names it, element text only in KEPT_TEXT, and every other value is
faked. The attributes that name a person or a time (DROPPED_ATTRIBUTES) are removed, and so is
meta.xml.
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
    r"topic\.markers\[\]\.markerId",
    r"topic\.attributedTitle\[\]\.fo:[a-z-]+",
    r"topic\.extensions\[\]\.(provider|content\[\]\.(name|content))",
    r"relationship\.(id|end1Id|end2Id)",
    r"metadata\.(creator\.name|creator\.version|dataStructureVersion|layoutEngineVersion|activeSheetId)",
)]

CONTENT_NAMESPACE = "urn:xmind:xmap:xmlns:content:2.0"
STYLES_NAMESPACE = "urn:xmind:xmap:xmlns:style:2.0"
PREFIXES = {
    "fo": "http://www.w3.org/1999/XSL/Format",
    "svg": "http://www.w3.org/2000/svg",
    "xhtml": "http://www.w3.org/1999/xhtml",
    "xlink": "http://www.w3.org/1999/xlink",
}

KEPT_ATTRIBUTES = {
    "xmap-content": {"version"},
    "sheet": {"id", "theme", "style-id"},
    "topic": {"id", "branch", "structure-class", "style-id", "class"},
    "topics": {"type"},
    "title": {"width"},
    "position": {"x", "y"},
    "relationship": {"id", "end1", "end2", "style-id"},
    "control-point": {"index", "amount", "angle"},
    "extension": {"provider"},
    "marker-ref": {"marker-id"},
    "img": {"width", "height", "align"},
    "numbering": {"number-format", "prepending-numbers", "number-depth", "number-separator"},
    "xmap-styles": {"version"},
    "style": {"id", "type"},
    "default-style": {"style-id", "style-family"},
}
KEPT_TEXT = {"right-number"}
DROPPED_ATTRIBUTES = {"modified-by", "timestamp"}

THUMBNAIL = "Thumbnails/thumbnail.png"

STANDARD_ENTRIES = {
    "content.json", "content.xml", "metadata.json", "manifest.json", "Thumbnails/", THUMBNAIL,
    "Thumbnails/thumbnail.jpg", "META-INF/manifest.xml", "meta.xml", "styles.xml", "resources/",
    "attachments/",
}

KNOWN_WORDS = {
    "actived", "attached", "bold", "boundary", "brainy.defaultGenre.simple", "calloutTopic", "card",
    "center", "centralTopic", "column", "columns", "dash", "detached", "expiredTopic", "fixed",
    "floatingTopic", "folded", "free", "gradient", "handdrawn-solid", "hidden", "href",
    "importantTopic", "inactived", "inherited", "italic", "label", "left", "line-through",
    "mainTopic", "manual", "map", "minorTopic", "none", "normal", "note", "overlap", "relationship",
    "right", "right-number", "sheet", "solid", "subTopic", "summary", "summaryTopic", "tapered",
    "task", "theme", "topic", "underline", "Vana", "xminddefaultthemeid2014",
}

KNOWN_FONTS = {
    "Aller Display", "Apple Color Emoji", "Avenir Next", "Clear Sans Medium", "Comic Sans MS",
    "Georgia", "Helvetica", "Helvetica Neue", "Hiragino Sans", "Lobster", "Microsoft JhengHei",
    "Microsoft YaHei", "Montserrat", "NeverMind", "Noto Color Emoji", "Nunito Sans", "Open Sans",
    "PingFang SC", "Raleway", "Roboto Mono", "Segoe UI Emoji", "Segoe UI Symbol", "Tahoma",
    "TrasandinaW03-Bold", "TrasandinaW03-Medium", "Verdana", "sans-serif",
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
    r"(priority|task|flag|star|smiley|tag|people|arrow|symbol|month|week|half|other|celebration)-[a-z0-9-]+",
    r"\$(NULL|none)\$[a-z]*",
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


def parse_xml(data):
    """XML 1.0 forbids references to most control characters, and XMind 8 wrote some: they go."""
    def keep(match):
        text = match.group(1)
        code = int(text[1:], 16) if text[0] in "xX" else int(text)
        return match.group(0) if code in (0x9, 0xA, 0xD) or code >= 0x20 else ""
    return ElementTree.fromstring(re.sub(r"&#([xX][0-9a-fA-F]+|[0-9]+);", keep, data.decode("utf-8")))


def local(name):
    return name.rsplit("}", 1)[-1]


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
            for element in parse_xml(archive.read(name)).iter():
                values = (element.text, element.tail, *element.attrib.values())
                found.extend((f"{name}: <{element.tag}>", value) for value in values if value)
    return found


def fit_runs(original, faked):
    """Cuts the runs of every title they spell from the title's fake, which keeps each length."""
    if isinstance(original, dict):
        runs = original.get("attributedTitle")
        if isinstance(runs, list) and runs and "".join(run.get("text", "") for run in runs) == original.get("title"):
            start = 0
            for run, fake_run in zip(runs, faked["attributedTitle"]):
                fake_run["text"] = faked["title"][start:start + len(run.get("text", ""))]
                start += len(run.get("text", ""))
        for key, value in original.items():
            fit_runs(value, faked[key])
    elif isinstance(original, list):
        for value, fake_value in zip(original, faked):
            fit_runs(value, fake_value)


class Images:
    """Gives each image a topic shows a neutral name and a solid stand-in of its size."""

    def __init__(self, original):
        self.original = original
        self.names = {}
        self.entries = {}

    def renamed(self, source):
        prefix, _, path = source.partition(":")
        if prefix != "xap" or path not in self.original.namelist():
            return None
        if path not in self.names:
            folder = path.rsplit("/", 1)[0]
            self.names[path] = f"{folder}/image-{len(self.names) + 1}.png"
            self.entries[self.names[path]] = solid_png(*png_size(self.original.read(path)))
        return "xap:" + self.names[path]


def anonymize_xml(data, fake, images):
    root = parse_xml(data)
    for element in root.iter():
        tag = local(element.tag)
        for key in list(element.attrib):
            name = local(key)
            if name in DROPPED_ATTRIBUTES:
                del element.attrib[key]
            elif tag == "img" and name == "src":
                element.attrib[key] = images.renamed(element.attrib[key]) or fake(element.attrib[key])
            elif name not in KEPT_ATTRIBUTES.get(tag, set()) and not tag.endswith("-properties"):
                element.attrib[key] = fake(element.attrib[key])
        if element.text and tag not in KEPT_TEXT:
            element.text = fake(element.text)
        if element.tail:
            element.tail = fake(element.tail)
    ElementTree.register_namespace("", STYLES_NAMESPACE if local(root.tag) == "xmap-styles" else CONTENT_NAMESPACE)
    for prefix, uri in PREFIXES.items():
        ElementTree.register_namespace(prefix, uri)
    return ElementTree.tostring(root, encoding="UTF-8", xml_declaration=True)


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
        raise ValueError("an image is not a PNG")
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

        images = Images(original)

        def keep_or_fake(path, value):
            if path == "topic.image.src":
                return images.renamed(value) or fake(value)
            return value if is_allowed(path) else fake(value)

        entries = {}
        if "content.json" in names:
            for name in ("content.json", "metadata.json"):
                if name in names:
                    source = json.loads(original.read(name))
                    document = rewrite(source, JSON_ROOTS[name], keep_or_fake)
                    fit_runs(source, document)
                    entries[name] = json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode()
        else:
            for name in ("content.xml", "styles.xml"):
                if name in names:
                    entries[name] = anonymize_xml(original.read(name), fake, images)
        if THUMBNAIL in names:
            entries[THUMBNAIL] = solid_png(*png_size(original.read(THUMBNAIL)))
        entries.update(images.entries)
    if "content.json" in entries:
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
