import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class ShaderAestheticTests(unittest.TestCase):
    def setUp(self):
        self.atmo = (ROOT / "scripts/game/village_atmosphere.gd").read_text()
        self.game = (ROOT / "scripts/game/village_game.gd").read_text()

    def test_single_grade_owner(self):
        self.assertIn("Single grade owner", self.atmo)
        self.assertNotIn("adjustment_enabled", self.game)
        self.assertNotIn("glow_enabled", self.game)

    def test_glow_quality_battery_gated(self):
        self.assertIn("env.glow_enabled = not low", self.atmo)
        self.assertIn('quality_level")) == "low"', self.atmo)
        self.assertIn('host.get("battery_saver")', self.atmo)
        self.assertIn("Atmosphere.apply(self, environment)", self.game)

    def test_vignette_readability_steps(self):
        self.assertIn("0.16 if low else (0.26 if lite else 0.38)", self.atmo)

    def test_warm_windows_cool_fog_kept(self):
        self.assertIn("Warm windows/lamps bloom against cool fog", self.atmo)
        self.assertIn('fog_light_color = Color("1d2a4a")', self.game)  # locked to sky horizon


if __name__ == "__main__":
    unittest.main()
