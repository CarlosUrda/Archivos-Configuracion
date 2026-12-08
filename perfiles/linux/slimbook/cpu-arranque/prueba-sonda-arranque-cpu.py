#!/usr/bin/env python3
"""Regresiones sintéticas de clasificación y no publicación de datos incidentales."""
import runpy
import unittest
from pathlib import Path

s = runpy.run_path(str(Path(__file__).with_name("sonda-arranque-cpu.py")))

class ParseTests(unittest.TestCase):
    def test_arg_parser_allowlist_no_partial_match(self):
        actual = s["matching_args"](
            'BOOT_IMAGE=/privado/vmlinuz root=UUID=privado audit=0 '
            'amd_pstate=disable echo=amd_pstate=active amd_pstate=guided'
        )
        self.assertEqual(actual, ["audit=0", "amd_pstate=disable", "amd_pstate=guided"])

    def test_grub_state_no_assumption_about_missing_or_old(self):
        self.assertIsNone(s["boot_state"](None))
        self.assertEqual(s["boot_state"]("# GRUB Environment Block\n###"), {})
        self.assertEqual(s["boot_state"]("# GRUB Environment Block\nrecordfail=1\nsaved_entry=privado"), {"recordfail":"1"})

    def test_distinct_timeout_branches(self):
        source = """if [ "${recordfail}" = 1 ] ; then
  set timeout=30
else
  if [ x$feature_timeout_style = xy ] ; then
    set timeout_style=menu
    set timeout=3
"""
        self.assertEqual(s["timer_branches"](source), {
            "recordfail_seconds":"30", "normal_style":"menu", "normal_seconds":"3"
        })
        self.assertIsNone(s["timer_branches"]("set timeout=30"))

if __name__ == "__main__":
    unittest.main()
