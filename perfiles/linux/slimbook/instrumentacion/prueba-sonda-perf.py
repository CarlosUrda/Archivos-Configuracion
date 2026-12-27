#!/usr/bin/env python3
"""Regresiones del parser de perf; no arranca perf ni usa el host."""
from pathlib import Path
import runpy
import unittest
from unittest.mock import patch

s = runpy.run_path(str(Path(__file__).with_name("sonda-perf.py")))

class ParseTests(unittest.TestCase):
    def test_zero_counter_and_not_counted_are_distinct(self):
        rows = s["parse_perf"]("0;;cpu-migrations:u;33;100.00;;\n"
                               "<not counted>;;cycles:u;0;0.00;;\n")
        self.assertEqual([x["value"] for x in rows], ["0","<not counted>"])

    def test_decimal_and_runtime_columns(self):
        row, = s["parse_perf"]("1.13;msec;task-clock:u;1132335;100.00;;")
        self.assertEqual((row["value"], row["unit"], row["counter_runtime_ns"],
                          row["counter_running_percent"]),
                         ("1.13","msec","1132335","100.00"))

    def test_diagnostics_are_not_private_output(self):
        self.assertEqual(s["parse_perf"]("Error: relación local\nuser;/ruta/sintetica;foo"), [])
        self.assertEqual(s["classify"]("Invalid event (msr/aperf/u) in per-thread mode"), "not_per_thread")
        self.assertEqual(s["classify"]("sys_perf_event_open: Invalid argument"), "invalid_argument")
        self.assertEqual(s["classify"]("Access to performance monitoring is limited"), "permission_or_policy")

    def test_config_uses_allowlist_and_does_not_conflate_missing(self):
        cfg = s["cfg"]('CONFIG_HZ=1000\n# CONFIG_PREEMPT_DYNAMIC is not set\n'
                       'CONFIG_CMDLINE="private"')
        self.assertEqual((cfg["CONFIG_HZ"],cfg["CONFIG_PREEMPT_DYNAMIC"],cfg["CONFIG_SCHED_PDS"]),
                         ("1000","n",None))
        self.assertNotIn("CONFIG_CMDLINE", cfg)

    def probe_output(self, data, events="cycles:u", returncode=0):
        with patch.object(s["os"], "access", return_value=True), patch.object(
            s["subprocess"], "run", return_value=s["subprocess"].CompletedProcess(
                [], returncode, stderr=data)
        ):
            return s["probe"]("mock-perf", events)

    def test_positive_runtime_and_finite_bounded_coverage(self):
        for runtime, percent in [("0", "100"), ("bad", "100"), ("5", "bad"),
                                 ("5", "nan"), ("5", "inf"), ("5", "0"), ("5", "101")]:
            with self.subTest(runtime=runtime, percent=percent):
                result = self.probe_output(f"0;;cycles:u;{runtime};{percent};;")
                self.assertEqual(result["result"], "uncounted_or_unsupported")
                self.assertIsNone(result["minimum_running_percent"])

    def test_zero_counter_and_low_coverage_remain_valid(self):
        result = self.probe_output("0;;cycles:u;100;12.5;;")
        self.assertEqual(result["result"], "counted")
        self.assertEqual(result["rows"][0]["value"], "0")
        self.assertEqual(result["minimum_running_percent"], 12.5)
        self.assertEqual(self.probe_output("<not counted>;;cycles:u;0;0;;")["result"],
                         "uncounted_or_unsupported")

    def test_duplicates_missing_and_canonical_aliases(self):
        alias = "4;;msr/aperf/u;50;100;;"
        self.assertEqual(self.probe_output(alias, "msr/aperf/")["result"], "counted")
        self.assertNotEqual(self.probe_output(alias + "\n" + alias, "msr/aperf/")["result"], "counted")
        self.assertNotEqual(self.probe_output(alias, "msr/aperf/,msr/mperf/")["result"], "counted")
        self.assertNotEqual(self.probe_output(alias, "msr/aperf/", 1)["result"], "counted")

    def test_identifiable_duplicate_with_invalid_value_counts(self):
        result = self.probe_output("0;;cycles:u;100;100;;\nredacted-fixture;;cycles:u;100;100;;")
        self.assertEqual(result["result"], "uncounted_or_unsupported")
        self.assertIsNone(result["minimum_running_percent"])
        self.assertEqual(len(result["rows"]), 2)
        self.assertNotIn("redacted-fixture", repr(result))

if __name__ == "__main__":
    unittest.main()
