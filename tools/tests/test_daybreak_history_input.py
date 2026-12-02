"""Offline compatibility checks for the public price-history validator."""
import io
import os
import sys
import tempfile
import unittest
from unittest import mock
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import contribute  # noqa: E402
from seedlib import Reader  # noqa: E402


NOW = 1_800_000_000
SHARE = """GoonbergShareDB = {
  v = 1,
  built = 1800000000,
  realms = {
    [\"US PvP - Horde\"] = {
      items = {
        [123] = { h = { 1800000000, 2500, 4, 1 } },
      },
    },
  },
}
"""


class ContributeTests(unittest.TestCase):
    def check_share(self):
        with tempfile.TemporaryDirectory() as directory:
            path = os.path.join(directory, "GoonbergShare.lua")
            with open(path, "w", encoding="utf-8") as f:
                f.write(SHARE)
            return contribute.check(path, now=NOW)

    def test_addon_share_remains_accepted(self):
        summary = self.check_share()
        self.assertEqual(summary["US PvP - Horde"]["items"], 1)
        self.assertEqual(summary["US PvP - Horde"]["prices"], 1)

    def test_single_file_zip_remains_accepted(self):
        out = io.BytesIO()
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.writestr("GoonbergShare.lua", SHARE.encode())
            archive.writestr("__MACOSX/._GoonbergShare.lua", b"metadata")
        self.assertEqual(contribute.attachment_data(out.getvalue()), SHARE.encode())

    def test_extra_archive_member_is_rejected(self):
        out = io.BytesIO()
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.writestr("GoonbergShare.lua", SHARE.encode())
            archive.writestr("notes.txt", b"not part of the addon export")
        with self.assertRaises(contribute.Bad):
            contribute.attachment_data(out.getvalue())

    def test_reader_enforces_work_budgets(self):
        with self.assertRaises(ValueError):
            Reader("{1, 2}", max_tokens=4).value()
        with self.assertRaises(ValueError):
            Reader("{{1}}", max_depth=1).value()
        with self.assertRaises(ValueError):
            Reader('"ordinary"', max_token_length=5).value()

    def test_default_reader_keeps_saved_array_shape(self):
        self.assertEqual(Reader("{1, 2}").value(), {1: 1, 2: 2})

    def test_schema_point_budget_is_enforced(self):
        with mock.patch.object(contribute, "MAX_POINTS", 0):
            with self.assertRaises(contribute.Bad):
                self.check_share()


if __name__ == "__main__":
    unittest.main()
