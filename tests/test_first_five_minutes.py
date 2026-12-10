import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


class FirstFiveMinutes(unittest.TestCase):
    def test_welcome_teaches_first_steps(self):
        game = (ROOT / "scripts/game/village_game.gd").read_text()
        self.assertIn("First steps: Zone", game)
        self.assertIn("paint a 2x2 field", game)
        self.assertIn("defences are hand-placed in Build", game)
        self.assertIn("sim.elapsed <= 0.0", game)

    def test_mentor_advice_names_the_next_tap(self):
        game = (ROOT / "scripts/game/village_game.gd").read_text()
        self.assertIn("func _mentor_how", game)
        self.assertIn("_zone_grown(first)", game)
        self.assertIn("open People to hire", game)

    def test_raid_pacing_comes_from_world_data(self):
        sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        world = json.loads((ROOT / "data/world.json").read_text())
        raids = world["homeRaids"]
        self.assertEqual(raids["firstCount"], 2)
        self.assertIn('raids.get("firstAt"', sim)
        self.assertIn('raids.get("interval"', sim)
        self.assertIn("raid_warning_seconds()", sim)
        self.assertNotIn("next_raid_at - 25", sim)

    def test_ambient_raids_wait_for_defense_lesson(self):
        sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.assertIn('"the-first-horn" not in completed_quests', sim)
        self.assertIn("elapsed < 600.0", sim)  # lesson first, but no idle deadlock

    def test_no_manner_typo(self):
        self.assertNotIn("Manner stands", (ROOT / "data/world.json").read_text())


if __name__ == "__main__":
    unittest.main()
