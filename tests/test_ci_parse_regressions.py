import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


class CiParseRegressions(unittest.TestCase):
    def test_no_reserved_set_identifier(self):
        # `set` is a GDScript keyword (property setter); using it as a local
        # variable name is a parse error that cascaded through
        # village_zoning -> village_warfare and timed out 27 CI suites.
        for path in (ROOT / "scripts").rglob("*.gd"):
            text = path.read_text()
            self.assertIsNone(
                re.search(r"\bvar set\b|\bset\[|\bset\.has\(", text),
                f"reserved identifier 'set' used as variable in {path}",
            )

    def test_projectile_flight_carries_leftover_tick_time(self):
        # A coarse tick must not swallow projectile travel time, or a
        # ranged strike scheduled and ticked in one 1s step never lands
        # (test_campaign_actions enemy-archer assertion).
        sim = (ROOT / "scripts/game/village_sim.gd").read_text()
        self.assertIn('PROJECTILE_SPEED) + float(strike["t"])', sim)


if __name__ == "__main__":
    unittest.main()
