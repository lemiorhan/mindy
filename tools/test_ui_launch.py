import pathlib
import re
import unittest

UI_TESTS = pathlib.Path(__file__).parent.parent / "MindyUITests"
HELPER = UI_TESTS / "Launch.swift"

# Any of these starts the app without the helper's arguments, so the test would read and
# write the settings of the user's own Mindy.
OWN_LAUNCH = re.compile(r"\.launch\((?!library:)|\blaunchArguments\b|\blaunchEnvironment\b|\.activate\(\)|\.open\(")


def own_launches(text):
    return [text.count("\n", 0, match.start()) + 1 for match in OWN_LAUNCH.finditer(text)]


class UITestsLaunchThroughTheHelper(unittest.TestCase):
    def test_no_ui_test_starts_the_app_on_its_own(self):
        found = {
            path.name: own_launches(path.read_text())
            for path in sorted(UI_TESTS.glob("*.swift"))
            if path != HELPER
        }
        self.assertEqual({name: lines for name, lines in found.items() if lines}, {})

    def test_the_scan_reads_the_ui_tests_and_their_launches(self):
        tests = [path for path in UI_TESTS.glob("*.swift") if path != HELPER]
        self.assertIn("ToolbarTests.swift", [path.name for path in tests])
        self.assertTrue(all(".launch(library:" in path.read_text() for path in tests if path.name.endswith("Tests.swift")))

    def test_the_pattern_finds_the_helpers_own_launch(self):
        self.assertEqual(len(own_launches(HELPER.read_text())), 2)

    def test_the_pattern_finds_each_way_of_starting_the_app(self):
        lines = [
            "app.launch(library: x)",
            "app.launch()",
            "app.launchArguments = []",
            "app.launchEnvironment = [:]",
            "app.activate()",
            "app.open(url)",
        ]
        self.assertEqual(own_launches("\n".join(lines)), [2, 3, 4, 5, 6])


if __name__ == "__main__":
    unittest.main()
