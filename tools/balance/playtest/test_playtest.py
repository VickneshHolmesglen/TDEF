"""Regression checks for the real headless playtest and analysis."""
import unittest
import playtest as app


class AnalysisTests(unittest.TestCase):
    def test_wins_with_breaches_are_not_clean(self):
        result = app.summarize([case(2), case(0), case(4, "DEFEAT")])
        self.assertAlmostEqual(result["win_pct"], 66.67, places=2)
        self.assertAlmostEqual(result["clean_pct"], 33.33, places=2)
        self.assertEqual(result["leaks"], 6)

    def test_broken_ledger_is_rejected(self):
        row = case(1)
        row["balance"] = 999
        with self.assertRaises(ValueError):
            app.validate(row)

    def test_forced_clear_cannot_count_as_a_clean_clear(self):
        row = case(0)
        row["waves"][0]["forced"] = True
        self.assertEqual(app.summarize([row])["clean_pct"], 0)

    def test_paired_comparison_requires_matching_map(self):
        first, second = case(1), case(2)
        second["map"] = 42
        self.assertEqual(app.pairs([first], [second]), [])

    def test_skill_delta_is_paired_by_mission_and_seed(self):
        first, second = case(1), case(2)
        self.assertEqual(app.pairs([first], [second]), [(first, second)])

    def test_undefeated_timeout_is_invalid(self):
        with self.assertRaises(ValueError):
            app.validate(case(0, "TIMEOUT"))

    def test_defeat_is_not_credited_for_avoiding_late_spawns(self):
        control = dict(case(5), strategy="hero_only", build=[], skill="")
        treatment = dict(case(0, "DEFEAT"), strategy="skill_x", build=[], skill="x")
        result, = app.compare([control, treatment])
        self.assertEqual(result["net_wins"], -1)
        self.assertEqual(result["both_won"], 0)
        self.assertIsNone(result["avg_leaks_prevented"])

    def test_duplicate_trials_are_rejected(self):
        with self.assertRaises(ValueError):
            app.check_matrix([case(0), case(0)])

    def test_impossible_enemy_counts_are_rejected(self):
        row = case(1)
        row["waves"][0]["kills"] = 6
        with self.assertRaises(ValueError):
            app.validate(row)

    def test_rejected_seed_and_unknown_policy(self):
        for name, seed in (("missing", 1), ("archer", -1)):
            with self.assertRaises(ValueError):
                app.matrix(["the_gap"], [name], [seed])

    def test_boss_cleanup_is_not_counted_as_a_kill(self):
        row = case(1)
        row["waves"][0]["kills"] = 3
        app.validate(row)
        self.assertEqual(app.summarize([row])["other_removals"], 2)

    def test_coverage_keeps_missing_cases_distinct_from_zero(self):
        rows = [case(1), dict(case(0), seed=2), dict(case(4), mission="other", strategy="b")]
        first, second = app.coverage(rows)
        self.assertEqual(first["the_gap"], 50)
        self.assertIsNone(first["other"])
        self.assertEqual(second["other"], 0)

    def test_dashboard_covers_raw_results_without_javascript(self):
        row = dict(case(1), strategy="hero_only", build=[], skill="", purchases={})
        row["waves"][0].update(composition={"runner": 6}, escaped={"runner": 1})
        import tempfile
        from pathlib import Path
        from contextlib import redirect_stdout
        with tempfile.TemporaryDirectory() as folder, redirect_stdout(None):
            app.reports([row], Path(folder))
            text = (Path(folder) / "index.html").read_text(encoding="utf8")
            self.assertIn("Hero Only", text)
            self.assertIn("The Gap", text)
            self.assertIn("Runner", text)
            self.assertNotIn('href="#comparisons"', text)


def case(leaks, result="MISSION_COMPLETE"):
    return dict(mission="the_gap", strategy="a", seed=1, map=1, outcome=result,
                earned=50, spent=30, balance=20, hero_hp=40, hero_max=100, expected=1,
                waves=[dict(wave=1, spawn=6, leaks=leaks, boss_leaks=0, kills=6-leaks,
                            forced=False, seconds=15, peak=4, hero_damage=60,
                            casts={}, steps=100, p95_us=100, max_us=140)])


if __name__ == "__main__":
    unittest.main()
