from io import StringIO
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch


main = runpy.run_path(Path(__file__).resolve().parents[1] / "home/packages/audit.py")["main"]


class PackageAudit(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "laptop.txt"
        self.path.write_text("missing\ntool-bin\n")
        self.settings = {
            "profile": "laptop",
            "checkout": str(self.path),
            "expected": self.path.read_text(),
            "nix": ["git", "tool", "tool-bin", "other"],
            "aliases": {"tool-bin": ["tool", "other"]},
            "exceptions": {"tool-bin": {"other": "Required by host tools"}, "git": {"git": " "}},
        }

    def audit(self, packages="tool-bin\ngit\nextra\n", answer="y", interactive=True):
        with (
            patch("subprocess.check_output", return_value=packages),
            patch("sys.stdin.isatty", return_value=interactive),
            patch("sys.stdout", new_callable=StringIO) as output,
            patch.object(output, "isatty", return_value=True),
            patch("builtins.input", side_effect=answer if callable(answer) else [answer]) as prompt,
        ):
            self.assertEqual(main(self.settings), 0)
        return output.getvalue(), prompt

    def test_drift_and_duplicates_are_independent(self):
        output, prompt = self.audit()
        self.assertIn("Missing explicit packages:\n  - missing", output)
        self.assertIn("Undeclared explicit packages:\n  - extra\n  - git", output)
        self.assertRegex(output, r"Arch +Home Manager\n  git +git\n  tool-bin +tool\n  tool-bin +tool-bin")
        self.assertIn("Differences to review: 6", output)
        prompt.assert_called_once()
        self.assertIn("(y/N)", prompt.call_args.args[0])
        self.assertEqual(self.path.read_text(), "extra\ngit\nmissing\ntool-bin\n")

    def test_default_decline_and_non_interactive_runs_preserve_manifest(self):
        for answer in ("", "n", "anything", EOFError()):
            self.audit(answer=answer)
        _, prompt = self.audit(interactive=False)
        prompt.assert_not_called()
        self.assertEqual(self.path.read_text(), self.settings["expected"])

    def test_checkout_edits_are_not_overwritten(self):
        def edit_while_prompting(_):
            self.path.write_text("local-edit\n")
            return "y"

        self.audit(answer=edit_while_prompting)
        _, prompt = self.audit()
        prompt.assert_not_called()
        self.assertEqual(self.path.read_text(), "local-edit\n")

    def test_no_drift_or_implicit_suffix_matching(self):
        self.settings.update(nix=["tool"], aliases={})
        output, prompt = self.audit(self.settings["expected"])
        prompt.assert_not_called()
        self.assertIn("Differences to review: 0", output)


if __name__ == "__main__":
    unittest.main()
