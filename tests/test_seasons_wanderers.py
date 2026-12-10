import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class SeasonsWanderersTests(unittest.TestCase):
    def setUp(self):
        self.seasons = (ROOT / "scripts/game/village_seasons.gd").read_text()
        self.sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.game = (ROOT / "scripts/game/village_game.gd").read_text()

    def test_deepenings_not_generic_seasons(self):
        for phase in ('"high_autumn"', '"deep_autumn"', '"first_snow"', '"thaw"'):
            self.assertIn(phase, self.seasons)
        self.assertIn("func label() -> String:", self.seasons)
        self.assertIn("rate *= seasons.food_multiplier()", self.sim)
        self.assertIn("sim.seasons.label()", self.game)

    def test_wanderer_cast_v1(self):
        self.assertIn('"tinker"', self.seasons)
        self.assertIn('"hedge_witch"', self.seasons)
        self.assertIn("func greet(sim) -> bool:", self.seasons)
        self.assertIn("one exchange per visit", (ROOT / "tests/test_seasons_wanderers.gd").read_text())
        self.assertIn("_greet_wanderer", self.game)

    def test_named_villagers_with_traits(self):
        self.assertIn('"name": Seasons.name_for(unit_id)', self.sim)
        self.assertIn("func trait_factor(sim, building: Dictionary) -> float:", self.seasons)
        self.assertIn("rate *= seasons.trait_factor(self, b)", self.sim)
        self.assertIn("Trait: ", self.game)

    def test_additive_save(self):
        self.assertIn('"seasons": seasons.state()', self.sim)
        self.assertIn('seasons.restore(data.get("seasons"))', self.sim)
        self.assertIn("old saves predate the deepening year", self.seasons)
        self.assertIn("seasons.ensure_names(units)", self.sim)


if __name__ == "__main__":
    unittest.main()
