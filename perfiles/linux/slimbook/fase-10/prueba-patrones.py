#!/usr/bin/env python3
"""Regresiones breves del contrato, sin ejecutar el benchmark."""
import importlib.util
from pathlib import Path
from tempfile import TemporaryDirectory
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

    def test_merge_sum_is_exact(self):
        values=(0,1,65_535,12,4,0)
        batches=(values[:2],values[2:4],values[4:])
        self.assertEqual(sum(map(p.sum_batch,batches)),sum(values))

class Topology(unittest.TestCase):
    def choose(self, affinity, rows):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            for cpu, (siblings, caches) in rows.items():
                base = root / f"cpu{cpu}"
                topology = base / "topology"
                topology.mkdir(parents=True)
                (topology / "thread_siblings_list").write_text(siblings)
                for number, (level, shared, line) in caches.items():
                    index = base / "cache" / f"index{number}"
                    index.mkdir(parents=True)
                    for key, value in zip(
                        ("level", "shared_cpu_list", "coherency_line_size"),
                        (level, shared, line),
                    ):
                        if value is not None:
                            (index / key).write_text(value)
            with patch.object(p.os, "sched_getaffinity", return_value=affinity):
                return p.choose_pair(root)

    def test_original_pair_and_no_smt_pair(self):
        cache = {3: ("3", "0-1,8,9", "64")}
        rows = {0: ("0,8", cache), 8: ("0,8", cache), 9: ("1,9", cache)}
        self.assertEqual(self.choose({0, 8, 9}, rows), (0, 9))
        with self.assertRaises(RuntimeError):
            self.choose({0, 8}, rows)

    def test_l3_index_may_differ_by_cpu_and_masks_are_normalized(self):
        rows = {0: ("0,8", {2: ("3", "0-1,8-9", "64")}),
                1: ("1,9", {5: ("3", "9,8,1,0", "64")})}
        self.assertEqual(self.choose({0, 1}, rows), (0, 1))

    def test_shared_non_l3_index_does_not_hide_separate_l3(self):
        shared = ("4", "0-1", "64")
        rows = {0: ("0", {3: shared, 5: ("3", "0", "64")}),
                1: ("1", {3: shared, 5: ("3", "1", "64")})}
        with self.assertRaises(RuntimeError):
            self.choose({0, 1}, rows)

    def test_incomplete_or_inconsistent_evidence(self):
        cases = {
            "sin L3": ("1", {3: ("4", "0-1", "64")}),
            "nivel ausente": ("1", {3: (None, "0-1", "64")}),
            "línea no acreditada": ("1", {3: ("3", "0-1", None)}),
            "línea distinta": ("1", {3: ("3", "0-1", "128")}),
            "L3 no incluye CPU": ("1", {3: ("3", "0,8", "64")}),
            "máscara L3 malformada": ("1", {3: ("3", "1-0", "64")}),
            "dominio solapado distinto": ("1", {3: ("3", "0-1,8-9", "64")}),
            "siblings sin la propia CPU": ("8", {3: ("3", "0-1,8", "64")}),
            "siblings solapados": ("1,8", {3: ("3", "0-1,8", "64")}),
            "siblings fuera del dominio": ("1,9", {3: ("3", "0-1,8", "64")}),
            "dos L3 contradictorios": ("1", {2: ("3", "0-1,8", "64"),
                                           3: ("3", "1", "64")}),
        }
        for case, peer in cases.items():
            with self.subTest(case=case), self.assertRaises(RuntimeError):
                self.choose({0, 1}, {0: ("0,8", {3: ("3", "0-1,8", "64")}), 1: peer})

    def test_invalid_cpu_does_not_prevent_later_valid_pair(self):
        cache = {3: ("3", "1-2", "64")}
        self.assertEqual(self.choose({0, 1, 2}, {1: ("1", cache), 2: ("2", cache)}), (1, 2))

if __name__=="__main__":
    unittest.main()
