#!/usr/bin/env python3
"""Regresión de admisión con montajes sintéticos; no ejecuta Git ni escribe fixtures."""
import importlib.util
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("medir_git",Path(__file__).with_name("medir-git-sintetico.py"))
bench = importlib.util.module_from_spec(spec)
assert spec.loader
spec.loader.exec_module(bench)

class AdmissionTests(unittest.TestCase):
    def test_only_ext4_nvme_rw(self):
        with tempfile.TemporaryDirectory() as dest:
            for info in ("ext4 /dev/nvme0n1p2 ro,noatime","fuseblk /dev/sda rw",
                         "ext4 /dev/sda rw","tmpfs tmpfs rw","ext4 /dev/nvme0n1p2 rw,rw rw"):
                with self.subTest(info=info), patch.object(bench.subprocess,"check_output",return_value=info):
                    with self.assertRaises(ValueError):
                        bench.run(dest)
                    self.assertEqual(list(Path(dest).iterdir()),[])

    def test_requires_available_margin(self):
        with tempfile.TemporaryDirectory() as dest, patch.object(bench.subprocess,"check_output",return_value="ext4 /dev/nvme0n1p2 rw"), patch.object(bench.os,"statvfs",return_value=SimpleNamespace(f_bavail=1,f_frsize=4096)):
            with self.assertRaisesRegex(ValueError,"256 MiB"):
                bench.checked_dir(dest)
            self.assertEqual(list(Path(dest).iterdir()),[])

    def test_qualified_directory(self):
        with tempfile.TemporaryDirectory() as dest, patch.object(bench.subprocess,"check_output",return_value="ext4 /dev/nvme0n1p2 rw"), patch.object(bench.os,"statvfs",return_value=SimpleNamespace(f_bavail=65536,f_frsize=4096)):
            self.assertEqual(bench.checked_dir(dest),Path(dest))

if __name__=="__main__":
    unittest.main()
