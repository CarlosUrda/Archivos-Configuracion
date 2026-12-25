#!/usr/bin/env python3
"""Regresiones sintéticas de clasificación y no publicación de datos incidentales."""
import contextlib
import io
import json
import runpy
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

s = runpy.run_path(str(Path(__file__).with_name("sonda-arranque-cpu.py")))

class ParseTests(unittest.TestCase):
    def test_arg_parser_allowlist_no_partial_match(self):
        actual = s["matching_args"](
            'BOOT_IMAGE=/privado/vmlinuz root=UUID=privado audit=0 '
            'amd_pstate=disable echo=amd_pstate=active amd_pstate=guided'
        )
        self.assertEqual(actual, ["audit=0", "amd_pstate=disable", "amd_pstate=guided"])

    def test_missing_empty_and_legible_sources(self):
        for source in (None, '', ' \n'):
            with self.subTest(source=source):
                for key in ('matching_args', 'build_arguments', 'grub_arguments'):
                    self.assertIsNone(s[key](source))
                self.assertIsNone(s['compiled'](source, 'CONFIG_X86_AMD_PSTATE'))
        self.assertEqual(s['matching_args']('quiet'), [])
        self.assertEqual(s['grub_arguments']('linux /boot/vmlinuz quiet'), [])
        self.assertEqual(s['build_arguments']('CONFIG_CMDLINE=""'), [])
        self.assertIsNone(s['build_arguments']('# CONFIG_CMDLINE is not set'))

    def test_symbols_explicit_disabled_and_unobserved(self):
        key = 'CONFIG_X86_AMD_PSTATE'
        self.assertIsNone(s['compiled']('CONFIG_OTHER=y', key))
        self.assertIsNone(s['compiled'](key+'=bad', key))
        self.assertIsNone(s['compiled'](key+'=y\n# '+key+' is not set', key))
        self.assertIs(s['compiled']('# '+key+' is not set', key), False)
        self.assertIs(s['compiled'](key+'=n', key), False)
        self.assertIs(s['compiled'](key+'=y', key), True)
        self.assertIs(s['compiled'](key+'=m', key), True)

    def test_other_parameter_quoting_and_real_kconfig(self):
        raw = 'foo="audit=0 amd_pstate=active" quiet'
        self.assertEqual(s['matching_args'](raw), [])
        self.assertEqual(s['matching_args'](raw+' audit=1'), ['audit=1'])
        self.assertIsNone(s['matching_args']('foo="audit=0'))
        self.assertEqual(s['grub_arguments']('linuxefi /boot/vmlinuz '+raw+' audit=1'), ['audit=1'])
        self.assertEqual(s['build_arguments'](
            r'CONFIG_CMDLINE="foo=\\\"audit=0 amd_pstate=active\\\" quiet amd_pstate=disable audit=1"'),
            ['amd_pstate=disable', 'audit=1'])
        self.assertEqual(s['build_arguments'](
            'CONFIG_CMDLINE="amd_pstate=disable audit=0 intel_pstate=disable split_lock_detect=off"'),
            ['amd_pstate=disable', 'audit=0', 'intel_pstate=disable', 'split_lock_detect=off'])
        self.assertIsNone(s['build_arguments']('CONFIG_CMDLINE="quiet'))

    def test_main_synthetic_provenance(self):
        main = s['main']
        g = main.__globals__
        for source, cmdline, expected in (
            (None, None, (None, None, None, None)),
            ('', '', (None, None, None, None)),
            ('# CONFIG_X86_AMD_PSTATE is not set\n# CONFIG_CMDLINE_OVERRIDE is not set\n'
             'CONFIG_CMDLINE=""', 'quiet', ([], [], False, False)),
            ('CONFIG_X86_AMD_PSTATE=y\nCONFIG_CMDLINE_OVERRIDE=y\n'
             'CONFIG_CMDLINE="amd_pstate=disable"', 'foo="amd_pstate=active" audit=0',
             (['amd_pstate=disable'], ['audit=0'], True, True)),
        ):
            with self.subTest(source=source):
                files = {'/boot/config-synth': source, '/proc/cmdline': cmdline}
                mocks = dict(txt=files.get, cpufreq=lambda: [], daemon_log=lambda: None,
                             service_state=lambda _: None, os=SimpleNamespace(
                                 uname=lambda: SimpleNamespace(release='synth')))
                out = io.StringIO()
                with patch.dict(g, mocks), contextlib.redirect_stdout(out):
                    main()
                args = json.loads(out.getvalue())['arguments']
                self.assertEqual(tuple(args[k] for k in ('build_arguments',
                    'effective_arguments', 'amd_pstate_compiled', 'cmdline_override')), expected)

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
