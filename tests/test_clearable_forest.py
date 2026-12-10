import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class ClearableForestTests(unittest.TestCase):
    def setUp(self):
        self.realm = (ROOT / "scripts/game/realm_map.gd").read_text()
        self.life = (ROOT / "scripts/game/village_realm_life.gd").read_text()
        self.view = (ROOT / "scripts/game/village_realm.gd").read_text()

    def test_cleared_state_and_guards(self):
        for token in ("var cleared: Dictionary", "func clear_reason", "func clear_tile",
                      "river_distance(pos.x, pos.y) < RIVER_BANK", "SITE_CORE",
                      "Too deep in the forest"):
            self.assertIn(token, self.realm)

    def test_trees_skip_cleared_and_show_stump(self):
        self.assertIn('cleared.has(key)', self.realm)
        self.assertIn('"kind": 7', self.realm)
        self.assertIn("stump.commit()", self.view)
        self.assertIn("cleared_revision", self.view)

    def test_regrowth_only_outside_claim(self):
        self.assertIn("REGROW_SECONDS", self.realm)
        self.assertIn('owner_at(centre.x, centre.y) != "home"', self.realm)
        self.assertIn("forest_regrown", self.life)

    def test_save_is_additive_delta(self):
        self.assertIn('"cleared": felled', self.realm)
        self.assertIn('data.get("cleared", [])', self.realm)
        self.assertIn("CLEAR_MAX", self.realm)

    def test_lumberjack_job_and_wood(self):
        for token in ("Clear Forest", "CLEAR_JOBS_MAX", "char_lumberjack",
                      'sim._bank("wood"', "Buy Deed", "realm.buy_deed"):
            self.assertIn(token, self.life)


if __name__ == "__main__":
    unittest.main()
