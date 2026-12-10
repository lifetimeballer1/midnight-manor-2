import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class RegenerationTrioTests(unittest.TestCase):
    def setUp(self):
        self.realm = (ROOT / "scripts/game/realm_map.gd").read_text()
        self.sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.life = (ROOT / "scripts/game/village_realm_life.gd").read_text()
        self.game = (ROOT / "scripts/game/village_game.gd").read_text()

    def test_forest_resting_recovering_language(self):
        self.assertIn("func forest_state(pos: Vector2) -> Dictionary:", self.realm)
        self.assertIn('"state": "resting"', self.realm)
        self.assertIn('"state": "recovering"', self.realm)
        self.assertIn("Cleared for good", self.realm)
        # Sapling stage is visible recovery, not bare ground until regrow.
        self.assertIn("Sapling stage: recovery you can see", self.realm)
        self.assertIn("forest_state(at)", self.life)

    def test_fishing_stock_thins_and_recovers(self):
        self.assertIn("const FISH_DRAIN: float = 0.04", self.realm)
        self.assertIn("const FISH_RECOVER_SECONDS: float = 900.0", self.realm)
        self.assertIn("func fish_state(id: int) -> Dictionary:", self.realm)
        self.assertIn("overfished for now", self.realm)
        # Additive save delta with fallback for old saves.
        self.assertIn('"fish_stock": fish_stock.duplicate()', self.realm)
        self.assertIn('data.get("fish_stock", {})', self.realm)
        self.assertIn("fish_state(_realm_card_fish)", self.life)

    def test_mining_and_pond_stock(self):
        self.assertIn('"mine": 1200.0, "stone_quarry": 1200.0, "pond": 900.0', self.sim)
        self.assertIn("rate *= regen_factor(b)", self.sim)
        self.assertIn("func regen_state(b: Dictionary) -> Dictionary:", self.sim)
        # Old saves have no stock key and must read as full.
        self.assertIn('b.get("stock", 1.0)', self.sim)
        # Never zero yield: cozy floor.
        self.assertIn("return 0.35 + 0.65 * regen_stock(b)", self.sim)
        self.assertIn("sim.regen_state(b)", self.game)

    def test_shared_state_words(self):
        for word in ('"thriving"', '"recovering"', '"resting"'):
            self.assertIn(word, self.realm)
            self.assertIn(word, self.sim)


if __name__ == "__main__":
    unittest.main()
