#!/usr/bin/env python3
"""Regresiones del parser de perf; no arranca perf ni usa el host."""
from pathlib import Path
import runpy
import unittest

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

if __name__ == "__main__":
    unittest.main()
