import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class MoonlitKaykitTests(unittest.TestCase):
    def test_kaykit_licenses_present_cc0(self):
        for pack in ("forest", "halloween", "adventurers"):
            lic = ROOT / "assets/kaykit" / pack / "LICENSE.txt"
            self.assertTrue(lic.exists(), pack)
            self.assertIn("CC0", lic.read_text())

    def test_only_used_models_included(self):
        files = [p for p in (ROOT / "assets/kaykit").rglob("*") if p.is_file()]
        # Nature (23 files) + character slice: 6 models, 2 rig libraries,
        # extracted textures and .import sidecars. Still only used models.
        self.assertLess(len(files), 60)
        total = sum(p.stat().st_size for p in files)
        self.assertLess(total, 5_000_000)

    def test_nature_shapes_use_kaykit_with_remap(self):
        realm = (ROOT / "scripts/game/village_realm.gd").read_text()
        for model in ("tree_pine_orange_large.gltf", "Tree_2_A_Color1.gltf",
                      "Rock_1_A_Color1.gltf", "Bush_1_A_Color1.gltf",
                      "tree_dead_large.gltf"):
            self.assertIn(model, realm)
        self.assertIn("_moonlit_remap", realm)

    def test_moonlit_grade_and_fog(self):
        atmo = (ROOT / "scripts/game/village_atmosphere.gd").read_text()
        polish = (ROOT / "scripts/game/village_polish.gd").read_text()
        self.assertIn("adjustment_saturation = 0.88", atmo)
        self.assertIn("HAZE_BEGIN_NIGHT: float = 68.0", polish)


if __name__ == "__main__":
    unittest.main()
