import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class FarmingDepthTests(unittest.TestCase):
    def setUp(self):
        self.sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.game = (ROOT / "scripts/game/village_game.gd").read_text()
        self.fields = (ROOT / "scripts/game/village_fields.gd").read_text()

    def test_soil_loop(self):
        self.assertIn('const SOIL_TYPES: Array[String] = ["farm", "grove"]', self.sim)
        self.assertIn("rate *= soil_factor(b)", self.sim)
        # Tired soil thins the yield, never to nothing (cozy floor).
        self.assertIn("return 0.55 + 0.45 * soil_of(b)", self.sim)
        self.assertIn("func soil_state(b: Dictionary) -> Dictionary:", self.sim)
        # Old saves have no soil key and must read rich.
        self.assertIn('b.get("soil", 1.0)', self.sim)

    def test_compost_rotation_fallow(self):
        self.assertIn("func compost_active() -> bool:", self.sim)
        self.assertIn("func rotation_active() -> bool:", self.sim)
        self.assertIn("func set_fallow(id: int, resting: bool) -> bool:", self.sim)
        self.assertIn("sim.soil_state(b)", self.game)
        self.assertIn("Rest field (fallow)", self.game)
        # Tired soil is visible on the field itself, not only in the panel.
        self.assertIn("sim.soil_of(b)", self.fields)

    def test_harvest_festival_hook(self):
        self.assertIn("Harvest festival", self.sim)
        self.assertIn('"festival_at": festival_at', self.sim)


if __name__ == "__main__":
    unittest.main()
