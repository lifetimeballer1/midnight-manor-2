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
        self.professions = sorted(
            a["asset"].removeprefix("char_")
            for a in self.catalog["assets"]
            if a["asset"].startswith("char_")
        )

    def test_pilot_six_have_specs_and_assets(self):
        assets = {a["asset"] for a in self.catalog["assets"]}
        for profession in PILOT:
            self.assertIn(f'"{profession}":', self.module)
            self.assertIn(f"char_{profession}", assets)

    def test_every_profession_has_a_spec(self):
        # Looks pass 2 rollout: all catalogued char_* professions dressed.
        self.assertEqual(len(self.professions), 37)
        for profession in self.professions:
            self.assertIn(f'"{profession}":', self.module, profession)

    def test_hood_colours_are_valid_hex_and_unique(self):
        hoods = re.findall(r'"hood": Color\("([0-9a-f]{6})"\)', self.module)
        self.assertEqual(len(hoods), len(self.professions))
        self.assertEqual(len(set(hoods)), len(self.professions))

    def test_every_prop_has_a_builder_case(self):
        props = set(re.findall(r'"prop": "([a-z]+)"', self.module))
        for prop in props:
            self.assertIn(f'"{prop}":', self.module.split("_add_back_prop", 1)[1], prop)

    def test_dress_wired_for_friendly_actors_only(self):
        self.assertIn("characters.dress(spawned", self.game)
        spawn = self.game.split("characters.dress(spawned")[0]
        self.assertIn("else:", spawn.rsplit("if enemy_group:", 1)[1])

    def test_dress_wired_at_friendly_spawn_sites(self):
        sites = {
            "scripts/game/village_realm.gd": 2,       # walkers + fisher
            "scripts/game/village_zoning.gd": 1,      # town walkers
            "scripts/game/village_realm_life.gd": 2,  # travellers + clearing lumberjack
            "scripts/game/village_defenses.gd": 1,    # tower sentry
            "scripts/game/frontier_battle.gd": 1,     # army only
            "scripts/game/neighbour_raid.gd": 1,      # army only
        }
        for path, count in sites.items():
            text = (ROOT / path).read_text()
            self.assertEqual(text.count("characters.dress("), count, path)
        # Sentry scale is preserved through the dress, not overwritten.
        defenses = (ROOT / "scripts/game/village_defenses.gd").read_text()
        self.assertIn('characters.dress(sentry, "archer", DEF_SENTRY_SCALE)', defenses)

    def test_kaykit_models_and_clips_wired(self):
        # KayKit unification: models + Rig_Medium clips, back props kept,
        # bolted-on hood/cloak dress layer retired.
        self.assertIn("assets/kaykit/adventurers/", self.module)
        self.assertIn("AnimationPlayer", self.module)
        self.assertIn("BoneAttachment3D", self.module)
        self.assertNotIn("hybrid_dressed", self.module)
        self.assertIn("characters.spawn", self.game)

    def test_not_everybody_hooded(self):
        import re as _re
        hooded = _re.findall(r'"(\w+)": \{[^}]*"model": "Rogue_Hooded"', self.module)
        self.assertLessEqual(len(hooded), 6, hooded)
        for profession in ("ranger", "scout", "woodward"):
            self.assertIn(profession, hooded)

    def test_every_profession_has_a_model(self):
        import re as _re
        models = _re.findall(r'"model": "(\w+)"', self.module)
        self.assertEqual(len(models), len(self.professions))
        self.assertLessEqual(set(models),
            {"Barbarian", "Knight", "Mage", "Ranger", "Rogue", "Rogue_Hooded"})


class TerrainLooksTests(unittest.TestCase):
    def setUp(self):
        self.realm = (ROOT / "scripts/game/realm_map.gd").read_text()

    def test_hills_fade_from_buildable_box_not_radius(self):
        self.assertIn("HOME_BOX", self.realm)
        self.assertIn("func home_calm", self.realm)
        self.assertIn("home_calm(x, z)", self.realm)

    def test_wooded_ring_near_home(self):
        self.assertIn("wooded ring", self.realm)
        self.assertIn("SCENERY_CLEAR: Vector2 = Vector2(44.0, 40.0)", self.realm)


if __name__ == "__main__":
    unittest.main()
