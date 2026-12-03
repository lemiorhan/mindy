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
ONE_TOPIC_COUNTS = {"nodes": 1, "relationships": 0, "freeNodes": 0}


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
                "relationships": [{"id": "r1", "end1Id": "a", "end2Id": "d"}, {"id": "r2", "end1Id": "c", "end2Id": "e"}],
            },
            {"id": "s2", "title": "Two", "rootTopic": topic("lone")},
        ]
        write_zip(self.folder / "map.xmind", {"content.json": json.dumps(sheets)})
        self.assertEqual(self.count(), {"map.xmind": {"nodes": 9, "relationships": 2, "freeNodes": 1}})

    def test_only_new_format_files_that_are_not_conflicted_copies_are_listed(self):
        write_zip(self.folder / "new.xmind", {"content.json": ONE_TOPIC, "content.xml": "<xmap-content/>"})
        write_zip(self.folder / "old.xmind", {"content.xml": "<xmap-content/>"})
        write_zip(self.folder / "new (Mac's conflicted copy 2024-01-01).xmind", {"content.json": ONE_TOPIC})
        write_zip(self.folder / "export.zip", {"content.json": ONE_TOPIC})
        (self.folder / "broken.xmind").write_text("not a zip")
        self.assertEqual(self.count(), {"new.xmind": ONE_TOPIC_COUNTS})

    def test_files_in_subfolders_are_listed_by_their_path_in_the_folder(self):
        write_zip(self.folder / "talks" / "2024" / "inner.xmind", {"content.json": ONE_TOPIC})
        self.assertEqual(self.count(), {"talks/2024/inner.xmind": ONE_TOPIC_COUNTS})


if __name__ == "__main__":
    unittest.main()
