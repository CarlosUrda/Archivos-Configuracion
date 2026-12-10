import io
import json
from pathlib import Path
import subprocess
import sys
import unittest

from generar_fixture import cabecera, encode, presentado, rows
from presentacion import analyze, nominal_refresh_matches

HERE = Path(__file__).resolve().parent


class PresentacionTests(unittest.TestCase):
    def run_sample(self, values):
        return analyze(io.BytesIO(encode(values)))

    def test_fixed_mode_kwin_zero_sequences_and_gaps(self):
        rep = self.run_sample(rows())
        self.assertEqual(rep["counts"], dict(rows=9, presented=7, discarded=1,
                                             discarded_target=1, ambiguas=1, otra_salida=0, sin_salida=0))
        self.assertEqual(rep["interval_count"], 3)
        self.assertEqual(rep["intervals"], {"p50_ms": 6.0, "p95_ms": 12.0, "p99_ms": 12.0})
        self.assertEqual(rep["nominal_late_intervals_proxy"], 1)
        self.assertEqual(rep["submit_to_present"]["p99_ms"], 2)

    def test_variable_or_unknown_clocks(self):
        rep = self.run_sample([cabecera(fixed_refresh=False, submit_clock_matches=False),
                               presentado(1, 25, submit_ns=10**9, flags=["variable_rate"]),
                               presentado(2, 42, submit_ns=10**9)])
        self.assertIsNone(rep["nominal_late_intervals_proxy"])
        self.assertIsNone(rep["submit_to_present"])
        self.assertEqual(rep["intervals"]["p99_ms"], 17)

    def test_non_target_and_missing_output_not_in_intervals(self):
        rep = self.run_sample([cabecera(), presentado(1, 10, outputs=["EXT"]),
                               presentado(2, 16, outputs=[]), presentado(3, 24)])
        self.assertEqual(rep["counts"]["otra_salida"], 1)
        self.assertEqual(rep["counts"]["sin_salida"], 1)
        self.assertIsNone(rep["intervals"])
        self.assertIsNone(rep["nominal_late_intervals_proxy"])

    def test_epoch_breaks_two_unambiguous_output_segments(self):
        rep = self.run_sample([cabecera(), presentado(1, 10),
                               presentado(2, 50, output_epoch=2)])
        self.assertEqual(rep["interval_count"], 0)

    def test_165_to_60_keeps_intervals_but_suppresses_nominal_proxy(self):
        rep = self.run_sample([cabecera(),
            presentado(1, 100, presented_ns=100000000, refresh_ns=6060606),
            presentado(2, 106, presented_ns=106060606, refresh_ns=6060606),
            presentado(3, 200, presented_ns=200000000, refresh_ns=16666667, output_epoch=1),
            presentado(4, 216, presented_ns=216666667, refresh_ns=16666667, output_epoch=1)])
        self.assertEqual(rep["interval_count"], 2)
        self.assertEqual(rep["intervals"], {"p50_ms": 6.060606, "p95_ms": 16.666667, "p99_ms": 16.666667})
        self.assertIsNone(rep["nominal_late_intervals_proxy"])

    def test_epoch_without_frequency_change_keeps_nominal_evidence(self):
        rep = self.run_sample([cabecera(), presentado(1, 10, flags=[]),
            presentado(2, 16, flags=[]), presentado(3, 50, output_epoch=1, flags=[]),
            presentado(4, 62, output_epoch=1, flags=[])])
        self.assertEqual(rep["interval_count"], 2)
        self.assertEqual(rep["nominal_late_intervals_proxy"], 1)

    def test_unknown_feedback_is_not_a_mode_change_and_only_suppresses_proxy(self):
        rep = self.run_sample([cabecera(), presentado(1, 10, flags=[], refresh_ns=0),
                               presentado(2, 16, flags=[]), presentado(3, 28, flags=[])])
        self.assertEqual(rep["interval_count"], 2)
        self.assertIsNone(rep["nominal_late_intervals_proxy"])

    def test_foreign_feedback_does_not_determine_target_nominal(self):
        rep = self.run_sample([cabecera(), presentado(1, 10, outputs=["EXT"], refresh_ns=16666667),
                               presentado(2, 20), presentado(3, 26)])
        self.assertEqual(rep["nominal_late_intervals_proxy"], 0)

    def test_period_representation_boundaries(self):
        self.assertTrue(nominal_refresh_matches(16666667, 60000))
        self.assertTrue(nominal_refresh_matches(16666805, 60000))
        self.assertFalse(nominal_refresh_matches(16666809, 60000))
        self.assertFalse(nominal_refresh_matches(16666667, 165000))
        self.assertFalse(nominal_refresh_matches(0, 165000))

    def test_invalid_fixtures(self):
        cases = [
            [cabecera(schema=True), presentado(1, 10)],
            [cabecera(output="/ruta/sintetica")],
            [cabecera(), presentado(1, 10, flags=["variable_rate"])],
            [cabecera(), presentado(1, 10, flags=["vsync", "vsync"])],
            [cabecera(), presentado(1, 10, outputs=["LCD", "LCD"])],
            [cabecera(), presentado(2, 10)],
            [cabecera(), presentado(1, 10, submit_ns=20_000_000)],
            [cabecera(), presentado(1, 10, output_epoch=2), presentado(2, 11)],
            [cabecera(), presentado(1, 10, presented_ns=20_000_000), presentado(2, 12)],
            [cabecera(), presentado(1, 10, outputs=[])],
            [cabecera(), presentado(1, 10, outputs=["LCD", "EXT"])],
            [cabecera(), presentado(1, 10, private_path="irrelevant")],
            [cabecera(), presentado(1, 10, seq=1 << 64)],
        ]
        for number, case in enumerate(cases, 1):
            with self.subTest(case=number), self.assertRaises(ValueError):
                self.run_sample(case)

    def test_extra_large_and_duplicate_json_fields(self):
        for line in (b" " * 4097, b'{"a":1,"a":2}\n'):
            with self.assertRaises(ValueError):
                analyze(io.BytesIO(line))

    def test_tagged_mode_keeps_submit_and_presentation_intervals_distinct(self):
        values = rows()
        values[0].update(pacing="frame", max_pending_feedbacks=3)
        rep = self.run_sample(values)
        self.assertEqual(rep["pacing"], "frame")
        self.assertEqual(rep["max_pending_feedbacks"], 3)
        self.assertEqual(rep["attributed_submit_interval_count"], 5)
        self.assertEqual(rep["interval_count"], 3)
        self.assertEqual(rep["attributed_submit_intervals"]["p95_ms"], 12.0)

    def test_rejects_bad_pacing_or_queue_depth(self):
        for fields in ({"pacing": "frame"}, {"max_pending_feedbacks": 2},
                       {"pacing": "custom", "max_pending_feedbacks": 1},
                       {"pacing": "feedback", "max_pending_feedbacks": 2},
                       {"pacing": "frame", "max_pending_feedbacks": 4}):
            values = rows()
            values[0].update(fields)
            with self.subTest(fields=fields), self.assertRaises(ValueError):
                self.run_sample(values)

    def test_pacing_composes_with_corrected_nominal_and_epochs(self):
        for pacing, peak in (("feedback", 1), ("frame", 3)):
            for change in (False, True):
                with self.subTest(pacing=pacing, change=change):
                    period = 16_666_667 if change else 6_060_606
                    values = [cabecera(),
                        presentado(1, 100, presented_ns=100_000_000, refresh_ns=6_060_606),
                        presentado(2, 106, presented_ns=106_060_606, refresh_ns=6_060_606),
                        presentado(3, 200, presented_ns=200_000_000, refresh_ns=period, output_epoch=1),
                        presentado(4, 206, presented_ns=200_000_000+period, refresh_ns=period, output_epoch=1)]
                    original = self.run_sample(values)
                    values[0].update(pacing=pacing, max_pending_feedbacks=peak)
                    report = self.run_sample(values)
                    self.assertEqual(report["attributed_submit_interval_count"], 2)
                    self.assertEqual(report["interval_count"], 2)
                    self.assertEqual(report["nominal_late_intervals_proxy"], None if change else 0)
                    self.assertEqual({key: report[key] for key in original}, original)

    def test_peak_cannot_exceed_resolved_commits(self):
        for size in (1, 2, 3, 4):
            with self.subTest(size=size):
                values = [cabecera()] + [presentado(n, n*10) for n in range(1, size+1)]
                original = self.run_sample(values)
                self.assertNotIn("max_pending_feedbacks", original)
                values[0].update(pacing="frame", max_pending_feedbacks=3)
                if size < 3:
                    with self.assertRaisesRegex(ValueError, "commits resueltos"):
                        self.run_sample(values)
                else:
                    report = self.run_sample(values)
                    self.assertEqual(report["max_pending_feedbacks"], 3)
                    self.assertEqual({k: report[k] for k in original}, original)

    def test_command_line_artificial_fixture(self):
        run = subprocess.run([sys.executable, "-B", str(HERE / "presentacion.py"),
                              str(HERE / "prueba-presentacion.jsonl")],
                             capture_output=True, check=True, text=True)
        self.assertEqual(json.loads(run.stdout)["interval_count"], 3)
        self.assertFalse(run.stderr)


if __name__ == "__main__":
    unittest.main()
