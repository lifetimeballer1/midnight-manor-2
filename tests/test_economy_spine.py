import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class EconomySpineTests(unittest.TestCase):
    def setUp(self):
        self.sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.needs = (ROOT / "scripts/game/village_needs.gd").read_text()
        self.realm = (ROOT / "scripts/game/realm_map.gd").read_text()
        self.buildings = json.loads((ROOT / "data/buildings.json").read_text())
        self.world = json.loads((ROOT / "data/world.json").read_text())

    def test_staffing_matters(self):
        self.assertIn("const UNSTAFFED_RATE: float = 0.35", self.sim)
        self.assertIn("var hands: float = UNSTAFFED_RATE", self.sim)
        self.assertIn("crew_cap(b) - 1", self.sim)

    def test_early_rates_are_cozy_not_flooded(self):
        for kind in ("farm", "lumber", "mine"):
            self.assertEqual(self.buildings[kind]["rate"], 0.8, kind)
        for kind, spec in self.buildings.items():
            if spec.get("production"):
                self.assertLessEqual(spec["rate"], 1.0, kind)

    def test_starting_income_vs_meal_is_meaningful(self):
        # Staffed farm 0.8/s = 48/min; starting meal demand is a visible share,
        # not the old ~10% against 120/min.
        meal = self.world["townMeal"]
        demand_per_min = meal["foodPerVillager"] * 7 * 60 / meal["secondsPerDay"]
        farm_per_min = self.buildings["farm"]["rate"] * 60
        self.assertGreater(demand_per_min / farm_per_min, 0.2)
        self.assertLess(demand_per_min, farm_per_min)

    def test_clear_wood_is_reward_not_farm(self):
        self.assertIn("const CLEAR_WOOD: int = 12", self.realm)

    def test_needs_label_is_honest(self):
        self.assertIn("eats %d Food a meal", self.needs)
        self.assertIn("roundi(demand(sim))", self.needs)


if __name__ == "__main__":
    unittest.main()
