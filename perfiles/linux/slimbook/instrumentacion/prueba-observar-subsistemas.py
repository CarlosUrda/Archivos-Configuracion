from pathlib import Path
import runpy,unittest
from unittest.mock import patch
obs=runpy.run_path(str(Path(__file__).with_name('observar-subsistemas.py')))
class Counters(unittest.TestCase):
    def test_reset_or_missing_is_unknown(self):
        self.assertEqual(obs['diff']({'a':5,'b':3,'c':2},{'a':3,'b':3,'d':7}),
                         {'a':None,'b':0,'d':None})
    def test_tcp(self):
        sample='Tcp: RetransSegs OutSegs\nTcp: 2 17\n'
        self.assertEqual(obs['snmp'](sample),{'RetransSegs':2,'OutSegs':17})
        self.assertEqual(obs['snmp']('Tcp: RetransSegs OutSegs\nTcp: 2\n'),{})
    def test_selected(self):
        self.assertEqual(obs['selected_pairs']('pgmajfault 8\npswpin 0\n',('pgmajfault','pswpin','pswpout')),
                         {'pgmajfault':8,'pswpin':0,'pswpout':None})
    def cpu_report(self, before, after):
        view=obs["cpu_view"]
        empty={"disks":{},"net":{},"tcp":{},"vm":{},"psi":{},"meminfo_KiB":{},
               "cgroup_controllers":None,"cgroup_subtree":None}
        with patch.dict(view.__globals__, {"read":lambda p:before}):
            a=dict(empty,cpus=view())
        with patch.dict(view.__globals__, {"read":lambda p:after}):
            b=dict(empty,cpus=view())
        return obs["report"](a,b,1)

    def test_iowait_regression_excludes_cpu_and_reports_coverage(self):
        result=self.cpu_report("cpu0 100 0 0 100 10 0 0 0\ncpu1 10 0 0 10 0 0 0 0",
                               "cpu0 110 0 0 100 5 0 0 0\ncpu1 20 0 0 20 0 0 0 0")
        self.assertEqual(result["cpu_busy_pct_mean"],50)
        self.assertEqual(result["cpu_coverage"],{"valid":1,"observed":2})

    def test_missing_stationary_and_idle_are_distinct(self):
        before="cpu0 100 0 0 100 10 0 0 0\ncpu1 10 0 0 10 0 0 0 0"
        result=self.cpu_report(before,"cpu0 100 0 0 101 10 0 0 0")
        self.assertEqual(result["cpu_busy_pct_max"],0)
        self.assertEqual(result["cpu_coverage"],{"valid":1,"observed":2})
        unchanged=self.cpu_report(before,before)
        self.assertIsNone(unchanged["cpu_busy_pct_mean"])
        self.assertEqual(unchanged["cpu_coverage"],{"valid":0,"observed":2})

    def test_invalid_cpu_in_both_samples_remains_observed(self):
        result=self.cpu_report("cpu0 100 0 0 100 10 0 0 0\ncpu1 bad 0 0 10 0 0 0 0",
                               "cpu0 110 0 0 110 10 0 0 0\ncpu1 bad 0 0 20 0 0 0 0")
        self.assertEqual(result["cpu_busy_pct_mean"],50)
        self.assertEqual(result["cpu_coverage"],{"valid":1,"observed":2})

if __name__=='__main__':unittest.main()
