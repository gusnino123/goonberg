import os
import subprocess
import unittest
from unittest import mock

from tools import build_loot


PIN = "1" * 40
HERE = os.path.dirname(os.path.abspath(__file__))
BUNDLED_LOOT = os.path.join(HERE, "..", "..", "Loot", "Data.lua")
DATA_LUA = r'''
local _, NS = ...
NS.Floors = {
  [389] = { "Ragefire Chasm" },
}
NS.Dungeons = {
  Ragefire = {
    key = "Ragefire",
    instance = 389,
    bosses = {
      { npc = 11520, name = "Taragaman the Hungerer", items = { 14149, 14148 } },
    },
  },
}
NS.ItemStatus = {
  [14149] = "verified",
}
NS.BossNames = {
  [11520] = 'Taragaman the Hungerer',
}
'''


class LuaDataParserTests(unittest.TestCase):
    def test_shipped_assignment_order_is_literal_data(self):
        assignments = build_loot.parse_namespace_tables(DATA_LUA)
        dungeon = assignments["Dungeons"]["Ragefire"]
        boss = dungeon["bosses"][1]

        self.assertEqual(assignments["Floors"][389][1], "Ragefire Chasm")
        self.assertEqual((dungeon["key"], dungeon["instance"]), ("Ragefire", 389))
        self.assertEqual((boss["npc"], boss["name"], boss["items"][1]),
                         (11520, "Taragaman the Hungerer", 14149))
        self.assertEqual(assignments["ItemStatus"][14149], "verified")
        self.assertEqual(assignments["BossNames"][11520], "Taragaman the Hungerer")

    def test_nonliteral_supplier_statement_is_rejected(self):
        with self.assertRaises(build_loot.LuaDataError):
            build_loot.parse_dungeons(DATA_LUA + "refresh_metadata()\n")


class GenerationTests(unittest.TestCase):
    def test_missing_optional_fields_keep_supported_output(self):
        output, counts = build_loot.build_output(
            DATA_LUA, None, PIN + " 2026-11-13", built=0)
        loot_data = build_loot.parse_namespace_tables(output)["LootData"]
        dungeon = loot_data["dungeons"][1]
        boss = dungeon["bosses"][1]

        self.assertEqual((dungeon["key"], dungeon["levels"], dungeon["status"]),
                         ("Ragefire", None, ""))
        self.assertEqual((boss[1], boss[2], boss[3][1], boss[4]),
                         (11520, "Taragaman the Hungerer", 14149, {}))
        self.assertEqual(counts[0], 1)

    def test_default_output_matches_bundled_dungeons(self):
        with open(BUNDLED_LOOT, encoding="utf-8") as bundled_file:
            bundled = bundled_file.read()

        self.assertEqual(len(build_loot.dungeon_keys_from_output(bundled)), 29)
        build_loot.compare_default_dungeons(bundled, bundled)
        changed = bundled.replace('key = "HallOfThanes"', 'key = "OtherDungeon"', 1)
        with self.assertRaises(build_loot.LuaDataError):
            build_loot.compare_default_dungeons(changed, bundled)


class SourcePinTests(unittest.TestCase):
    @mock.patch.object(build_loot, "_git_text", return_value="2" * 40 + "\n")
    def test_checkout_must_match_reviewed_commit(self, git_text):
        with self.assertRaises(build_loot.SourcePinError):
            build_loot.pinned_sources("/checkout", PIN)

        git_text.assert_called_once_with(
            "/checkout", "rev-parse", "--verify", "HEAD^{commit}")

    @mock.patch.object(build_loot, "_git_text")
    def test_pinned_blobs_keep_supported_data(self, git_text):
        extras = '[{"slug":"ragefirechasm","bosses":[]}]'
        git_text.side_effect = [PIN + "\n", PIN + " 2026-11-13\n", DATA_LUA, extras]

        data_lua, extras_json, revision = build_loot.pinned_sources("/checkout", PIN)

        self.assertEqual(data_lua, DATA_LUA)
        self.assertEqual(extras_json, extras)
        self.assertEqual(revision, PIN + " 2026-11-13")
        self.assertEqual(git_text.call_args_list, [
            mock.call("/checkout", "rev-parse", "--verify", "HEAD^{commit}"),
            mock.call("/checkout", "show", "-s", "--format=%H %cs", PIN),
            mock.call("/checkout", "show", PIN + ":Data.lua"),
            mock.call("/checkout", "show", PIN + ":tools/foreverchanges.json"),
        ])

    @mock.patch.object(build_loot, "_git_text")
    def test_missing_optional_extras_remains_supported(self, git_text):
        git_text.side_effect = [
            PIN + "\n",
            PIN + " 2026-11-13\n",
            DATA_LUA,
            subprocess.CalledProcessError(128, ["git", "show"]),
        ]

        _, extras_json, _ = build_loot.pinned_sources("/checkout", PIN)

        self.assertIsNone(extras_json)

    @mock.patch.object(build_loot, "main")
    def test_one_argument_cli_uses_shipped_pin(self, main):
        self.assertEqual(build_loot.cli(["/checkout"]), 0)
        main.assert_called_once_with(
            "/checkout", build_loot.DEFAULT_DUNGEON_CODEX_COMMIT)


if __name__ == "__main__":
    unittest.main()
