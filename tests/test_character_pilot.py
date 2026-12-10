import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PILOT = ["builder", "farmer", "lumberjack", "archer", "warrior", "mason"]


class CharacterPilotTests(unittest.TestCase):
    def setUp(self):
        self.module = (ROOT / "scripts/game/village_characters.gd").read_text()
        self.game = (ROOT / "scripts/game/village_game.gd").read_text()
        self.catalog = json.loads((ROOT / "art/catalog.json").read_text())

    def test_pilot_six_have_specs_and_assets(self):
        assets = {a["asset"] for a in self.catalog["assets"]}
        for profession in PILOT:
            self.assertIn(f'"{profession}":', self.module)
            self.assertIn(f"char_{profession}", assets)

    def test_hood_colours_are_valid_hex_and_unique(self):
        hoods = re.findall(r'"hood": Color\("([0-9a-f]{6})"\)', self.module)
        self.assertEqual(len(hoods), len(PILOT))
        self.assertEqual(len(set(hoods)), len(PILOT))

    def test_dress_wired_for_friendly_actors_only(self):
        self.assertIn("characters.dress(spawned", self.game)
        spawn = self.game.split("characters.dress(spawned")[0]
        self.assertIn("else:", spawn.rsplit("if enemy_group:", 1)[1])

    def test_pilot_does_not_touch_glbs_or_clips(self):
        # Runtime dress layer only: no asset paths, no animation control.
        self.assertNotIn(".glb", self.module)
        self.assertNotIn("AnimationPlayer", self.module)
        self.assertIn("BoneAttachment3D", self.module)


if __name__ == "__main__":
    unittest.main()
