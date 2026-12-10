import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class CombatFeelTests(unittest.TestCase):
    def setUp(self):
        self.fx = (ROOT / "scripts/game/village_combat_fx.gd").read_text()
        self.sim = (ROOT / "scripts/game/village_sim.gd").read_text()

    def test_weapon_tagged_hits(self):
        self.assertEqual(self.sim.count('"weapon": "arrow" if bool(strike["ranged"]) else "sword"'), 2)

    def test_only_weapon_hits_bleed(self):
        self.assertIn('weapon != "arrow" and weapon != "sword"', self.fx)
        self.assertIn("func _blood_hit", self.fx)

    def test_small_not_gory(self):
        self.assertIn("BLOOD_COUNT: int = 6", self.fx)
        self.assertIn("SPOT_ALPHA: float = 0.4", self.fx)

    def test_quality_battery_gated(self):
        self.assertIn('quality_level() == "low"', self.fx)
        self.assertIn("_quality_lite() or battery_saver", self.fx)
        self.assertIn("_effect_budget_open()", self.fx)


if __name__ == "__main__":
    unittest.main()
