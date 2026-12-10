import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class ExplorationFindsTests(unittest.TestCase):
    def setUp(self):
        self.realm = (ROOT / "scripts/game/realm_map.gd").read_text()
        self.sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.life = (ROOT / "scripts/game/village_realm_life.gd").read_text()
        self.render = (ROOT / "scripts/game/village_realm.gd").read_text()

    def test_shrines_and_temples_seeded(self):
        for find_id in ("hearth_shrine", "grove_shrine", "stone_shrine",
                        "tide_shrine", "ember_temple", "moonwater_temple"):
            self.assertIn(f'"id": "{find_id}"', self.realm)
        self.assertIn("func _place_finds() -> void:", self.realm)
        self.assertIn("_place_finds()", self.realm)
        # Trees keep clear so a find is never buried in forest.
        self.assertIn("_near_find(x, z, 6.0)", self.realm)
        self.assertIn("func _realm_build_finds() -> void:", self.render)

    def test_blessings_wire_to_existing_systems(self):
        self.assertIn("const BLESSING_SECONDS: float = 1200.0", self.realm)
        self.assertIn("func offer_find(id: String) -> Dictionary:", self.realm)
        # Grove/tide bend regeneration; hearth/stone bend workplace output.
        self.assertIn("REGROW_SECONDS * 0.5 if blessing_active(\"grove\")", self.realm)
        self.assertIn("FISH_RECOVER_SECONDS * 0.5 if blessing_active(\"tide\")", self.realm)
        self.assertIn('blessing_factors.get("hearth", 1.0)', self.sim)
        self.assertIn('blessing_factors.get("stone", 1.0)', self.sim)
        self.assertIn("sim.relic_bonus = realm.relic_factor()", self.life)

    def test_relics_are_permanent_and_once(self):
        self.assertIn("func has_relic(relic: String) -> bool:", self.realm)
        self.assertIn('return 1.05 if has_relic("ember_relic") else 1.0', self.realm)
        self.assertIn('has_relic("moonwater_phial")', self.realm)

    def test_honest_state_and_additive_save(self):
        self.assertIn("func find_state(id: String) -> Dictionary:", self.realm)
        self.assertIn('"undiscovered"', self.realm)
        self.assertIn("func finds_readout() -> Dictionary:", self.realm)
        self.assertIn('"finds": {"found": finds_found.duplicate()', self.realm)
        self.assertIn('data.get("finds", {})', self.realm)
        self.assertIn('"realm_find":', self.life)
        self.assertIn("Leave Offering", self.life)


if __name__ == "__main__":
    unittest.main()
