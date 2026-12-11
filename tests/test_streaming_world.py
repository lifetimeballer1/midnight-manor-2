import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class StreamingWorldTests(unittest.TestCase):
    def setUp(self):
        self.realm = (ROOT / "scripts/game/realm_map.gd").read_text()
        self.render = (ROOT / "scripts/game/village_realm.gd").read_text()

    def test_seeded_outer_chunks(self):
        self.assertIn("const STREAM_HALF: float = 512.0", self.realm)
        self.assertIn("func outer_trees_in_chunk(chunk: Vector2i", self.realm)
        self.assertIn("func stream_wanted_chunks(focus: Vector2", self.realm)
        # Deterministic from seed + chunk, never from saved content.
        self.assertIn("rng.seed = seed_value * 104729 + chunk.x * 8191 + chunk.y * 271", self.realm)

    def test_delta_only_save(self):
        self.assertIn('"stream": stream_deltas.duplicate(true)', self.realm)
        self.assertIn('data.get("stream", {})', self.realm)
        self.assertIn("func fell_stream_tree(chunk: Vector2i, index: int) -> bool:", self.realm)
        # Lazy regrowth from elapsed time; distant chunks never simulate.
        self.assertIn("elapsed - float(felled[str(index)]) < REGROW_SECONDS", self.realm)

    def test_phone_budget_streaming(self):
        self.assertIn("const REALM_OUTER_CHUNKS_LOW: int = 12", self.render)
        self.assertIn("const REALM_OUTER_BUILDS_PER_POLL: int = 2", self.render)
        self.assertIn("func _realm_stream_outer(focus: Vector2", self.render)
        self.assertIn("_realm_stream_outer(focus, reach, force)", self.render)
        # Camera can pan into the streamed world.
        self.assertIn("const REALM_PAN: float = 384.0", self.render)


if __name__ == "__main__":
    unittest.main()
