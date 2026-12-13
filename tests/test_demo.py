import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
import demo  # noqa: E402


class CompareTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name) / "logs"
        shutil.copytree(demo.ROOT / "milestone-0" / "expected", self.folder)
        self.target = self.folder / "A1_seize_wins.json"

    def problem(self):
        return dict(demo.compare(self.folder))["A1_seize_wins"]

    def change(self, edit):
        data = json.loads(self.target.read_text(encoding="utf-8"))
        edit(data)
        self.target.write_text(json.dumps(data), encoding="utf-8")

    def test_matching_logs_pass_even_with_different_spacing(self):
        self.change(lambda data: None)
        self.assertEqual([p for _, p in demo.compare(self.folder) if p], [])

    def test_wrong_value_is_located(self):
        self.change(lambda data: data["log"][0].update(turn=2))
        self.assertIn("/log/0/turn", self.problem())

    def test_decimal_is_not_a_whole_number(self):
        self.change(lambda data: data["log"][0].update(turn=1.0))
        self.assertIn("/log/0/turn", self.problem())

    def test_missing_event_fails(self):
        self.change(lambda data: data["log"].pop())
        self.assertIsNotNone(self.problem())

    def test_missing_and_broken_files_fail(self):
        self.target.write_text("{", encoding="utf-8")
        self.assertIn("not valid JSON", self.problem())
        self.target.unlink()
        self.assertEqual(self.problem(), "no log found")


class KitTests(unittest.TestCase):
    def test_frozen_files_match(self):
        self.assertEqual(demo.check_kit(), [])

    def test_changed_missing_and_extra_files_are_reported(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            shutil.copy(demo.ROOT / demo.MANIFEST, root)
            shutil.copytree(demo.ROOT / "milestone-0", root / "milestone-0")
            (root / "milestone-0/specification.md").write_text("edited", encoding="utf-8")
            (root / "milestone-0/preview.png").unlink()
            (root / "milestone-0/extra.txt").write_text("x", encoding="utf-8")
            self.assertEqual(
                demo.check_kit(root),
                [
                    "missing: milestone-0/preview.png",
                    "not part of the frozen set: milestone-0/extra.txt",
                    "changed: milestone-0/specification.md",
                ],
            )


if __name__ == "__main__":
    unittest.main()
