#!/usr/bin/env python3
"""Regresiones breves del contrato, sin ejecutar el benchmark."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("patrones", Path(__file__).with_name("medir-patrones.py"))
p = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(p)

class Contract(unittest.TestCase):
    def test_scalar_partition_has_fixed_independent_seeds(self):
        self.assertEqual(p.scalar((31,0)), 0)
        self.assertEqual(p.scalar((31,3)), 97)
        self.assertNotEqual(p.scalar((31,3)), p.scalar((91,3)))

    def test_same_sum_is_required(self):
        out = {}
        p.record(out, "rows", 31, 4, 4)
        self.assertEqual(out, {"rows":[31]})
        with self.assertRaises(RuntimeError):
            p.record(out, "cols", 31, 5, 4)

    def test_choose_pair_requires_different_physical_core_shared_llc(self):
        def read(path):
            path = Path(path)
            cpu = next(c for c in path.parts if c.startswith("cpu") and c[3:].isdigit())
            if path.name=="coherency_line_size": return "64"
            if path.name=="shared_cpu_list": return "0-1,8,9"
            return "0,8" if cpu in ("cpu0","cpu8") else "1,9"
        with patch.object(p.os,"sched_getaffinity",return_value={0,8,9}), patch.object(p,"read",side_effect=read):
            self.assertEqual(p.choose_pair(), (0,9))
        with patch.object(p.os,"sched_getaffinity",return_value={0,8}), patch.object(p,"read",side_effect=read):
            with self.assertRaises(RuntimeError):
                p.choose_pair()

    def test_merge_sum_is_exact(self):
        values=(0,1,65_535,12,4,0)
        batches=(values[:2],values[2:4],values[4:])
        self.assertEqual(sum(map(p.sum_batch,batches)),sum(values))

if __name__=="__main__":
    unittest.main()
