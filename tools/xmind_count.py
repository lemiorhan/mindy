"""Counts the nodes, relationships and free nodes of every new-format XMind file in a folder.

Usage: python3 -I tools/xmind_count.py FOLDER

Prints JSON: {"relative/path.xmind": {"nodes": n, "relationships": r, "freeNodes": f}}. Mindy's
contract test compares its own import against these numbers, so this script must not share code
or logic with Mindy's reader. Every list under a topic's "children" is counted, not only the kinds
Mindy reads: a kind Mindy drops shows up as a mismatch instead of passing silently.
"""
import json
import pathlib
import sys
import zipfile


def count_sheet(sheet):
    nodes = free_nodes = 0
    pending = [(sheet["rootTopic"], False)]
    while pending:
        topic, is_detached = pending.pop()
        nodes += 1
        free_nodes += is_detached
        for kind, children in topic.get("children", {}).items():
            pending.extend((child, kind == "detached") for child in children)
    return nodes, len(sheet.get("relationships", [])), free_nodes


def count_file(path):
    with zipfile.ZipFile(path) as archive:
        sheets = json.loads(archive.read("content.json"))
    nodes, relationships, free_nodes = (sum(column) for column in zip(*map(count_sheet, sheets)))
    return {"nodes": nodes, "relationships": relationships, "freeNodes": free_nodes}


def new_format_files(folder):
    for path in sorted(folder.rglob("*.xmind")):
        if "conflicted copy" in path.name or not zipfile.is_zipfile(path):
            continue
        with zipfile.ZipFile(path) as archive:
            if "content.json" in archive.namelist():
                yield path


def main():
    folder = pathlib.Path(sys.argv[1])
    counts = {path.relative_to(folder).as_posix(): count_file(path) for path in new_format_files(folder)}
    json.dump(counts, sys.stdout, indent=2, sort_keys=True)
    print()


if __name__ == "__main__":
    main()
