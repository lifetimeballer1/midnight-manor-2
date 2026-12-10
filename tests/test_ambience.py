import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def fog_density(day_blend, rain):
    # Mirror of village_ambience.gd fog_density() for behaviour checks.
    b = min(1.0, max(0.0, day_blend))
    golden = max(0.0, 1.0 - ((b - 0.38) / 0.38) ** 2)
    t = min(1.0, max(0.0, b / 0.35))
    night = 1.0 - t * t * (3.0 - 2.0 * t)
    density = 0.12 + 0.75 * golden + 0.45 * night
    return min(1.25, max(0.0, density * (1.0 + 0.5 * min(1.0, max(0.0, rain)))))


class AmbienceTests(unittest.TestCase):
    def setUp(self):
        self.module = (ROOT / "scripts/game/village_ambience.gd").read_text()
        self.game = (ROOT / "scripts/game/village_game.gd").read_text()

    def test_wired_into_game(self):
        self.assertIn('preload("res://scripts/game/village_ambience.gd")', self.game)
        self.assertIn("ambience.setup(self)", self.game)

    def test_fog_heaviest_at_golden_hour_thin_at_noon(self):
        self.assertGreater(fog_density(0.38, 0.0), fog_density(0.0, 0.0))
        self.assertGreater(fog_density(0.0, 0.0), fog_density(1.0, 0.0))
        self.assertLess(fog_density(1.0, 0.0), 0.2)

    def test_rain_thickens_fog(self):
        self.assertGreater(fog_density(0.38, 1.0), fog_density(0.38, 0.0))

    def test_quality_and_battery_gated(self):
        self.assertIn("_quality_lite", self.module)
        self.assertIn("battery_saver", self.module)
        self.assertIn("FOG_COUNT_LITE", self.module)
        self.assertIn("FIREFLY_COUNT_LITE", self.module)

    def test_audio_respects_sound_switch(self):
        self.assertIn("game.sound", self.module)
        self.assertIn('"SFX"', self.module)

    def test_no_gameplay_or_save_writes(self):
        for forbidden in ("sim.", "save", "buildings", "units"):
            # Reads of sim.paused are fine; writes are not.
            self.assertIsNone(re.search(rf"{re.escape(forbidden)}\w*\s*=[^=]", self.module))


if __name__ == "__main__":
    unittest.main()
