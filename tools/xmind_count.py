"""Counts what every XMind file in a folder holds: nodes, relationships, the relationships with text,
free nodes, folded nodes, the nodes folding hides, images, web addresses, notes and markers.

Usage: python3 -I tools/xmind_count.py FOLDER

Prints JSON: {"relative/path.xmind": {"nodes": n, "relationships": r, ...}}. Both formats are
counted: content.json when the file has one, otherwise the XMind 8 content.xml. Mindy's contract
test compares its own import against these numbers, so this script must not share code or logic
with Mindy's reader. Every list under a topic's children is counted, not only the kinds Mindy
reads: a kind Mindy drops shows up as a mismatch instead of passing silently. Folding hides every
topic below a folded topic through attached children.
"""
import json
import pathlib
import re
import sys
import zipfile
from xml.etree import ElementTree

FIELDS = ("nodes", "relationships", "relationshipTexts", "freeNodes", "folded", "hidden", "images", "webAddresses", "notes", "markers")


def empty():
    return dict.fromkeys(FIELDS, 0)


def count_json_topic(topic, counts, is_free, is_hidden):
    counts["nodes"] += 1
    counts["freeNodes"] += is_free
    counts["hidden"] += is_hidden
    folded = topic.get("branch") == "folded"
    counts["folded"] += folded
    counts["images"] += "image" in topic
    counts["webAddresses"] += "href" in topic
    counts["notes"] += "notes" in topic
    counts["markers"] += len(topic.get("markers", []))
    for kind, children in topic.get("children", {}).items():
        for child in children:
            count_json_topic(child, counts, kind == "detached", is_hidden or (folded and kind != "detached"))


def count_json(text):
    counts = empty()
    for sheet in json.loads(text):
        count_json_topic(sheet["rootTopic"], counts, False, False)
        relationships = sheet.get("relationships", [])
        counts["relationships"] += len(relationships)
        counts["relationshipTexts"] += sum(bool(relationship.get("title")) for relationship in relationships)
    return counts


def local(name):
    return name.rsplit("}", 1)[-1]


def attribute(element, name):
    return next((value for key, value in element.attrib.items() if local(key) == name), None)


def count_xml_topic(topic, counts, is_free, is_hidden):
    counts["nodes"] += 1
    counts["freeNodes"] += is_free
    counts["hidden"] += is_hidden
    folded = topic.get("branch") == "folded"
    counts["folded"] += folded
    counts["webAddresses"] += attribute(topic, "href") is not None
    for part in topic:
        name = local(part.tag)
        counts["images"] += name == "img"
        counts["notes"] += name == "notes"
        if name == "marker-refs":
            counts["markers"] += sum(local(ref.tag) == "marker-ref" for ref in part)
        if name == "children":
            for group in part:
                kind = group.get("type")
                for child in group:
                    if local(child.tag) == "topic":
                        count_xml_topic(child, counts, kind == "detached", is_hidden or (folded and kind != "detached"))


def readable_xml(raw):
    """XML 1.0 forbids references to most control characters, and XMind 8 wrote some."""
    def keep(match):
        text = match.group(1)
        code = int(text[1:], 16) if text[0] in "xX" else int(text)
        return match.group(0) if code in (0x9, 0xA, 0xD) or code >= 0x20 else ""
    return re.sub(r"&#([xX][0-9a-fA-F]+|[0-9]+);", keep, raw.decode("utf-8"))


def count_xml(raw):
    counts = empty()
    for sheet in ElementTree.fromstring(readable_xml(raw)):
        if local(sheet.tag) != "sheet":
            continue
        for part in sheet:
            if local(part.tag) == "topic":
                count_xml_topic(part, counts, False, False)
            if local(part.tag) == "relationships":
                for relationship in part:
                    if local(relationship.tag) != "relationship":
                        continue
                    counts["relationships"] += 1
                    titles = [child for child in relationship if local(child.tag) == "title"]
                    counts["relationshipTexts"] += any("".join(title.itertext()) for title in titles)
    return counts


def count_file(path):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        if "content.json" in names:
            return count_json(archive.read("content.json"))
        return count_xml(archive.read("content.xml"))


def xmind_files(folder):
    for path in sorted(folder.rglob("*.xmind")):
        if "conflicted copy" in path.name or not zipfile.is_zipfile(path):
            continue
        with zipfile.ZipFile(path) as archive:
            names = archive.namelist()
            if "content.json" in names or "content.xml" in names:
                yield path


def main():
    folder = pathlib.Path(sys.argv[1])
    counts = {path.relative_to(folder).as_posix(): count_file(path) for path in xmind_files(folder)}
    json.dump(counts, sys.stdout, indent=2, sort_keys=True)
    print()


if __name__ == "__main__":
    main()
