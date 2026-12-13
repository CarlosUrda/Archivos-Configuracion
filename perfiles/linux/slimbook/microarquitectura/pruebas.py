"""Small deterministic contract tests; no benchmarking."""
import json,subprocess,tempfile,unittest
from pathlib import Path
from topologia import mask,select
HERE=Path(__file__).resolve().parent
class Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory(prefix='slimbook-zen2-')
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.bin=Path(cls.tmp.name)/'micro'
        subprocess.run(['cc','-std=c17','-O2','-Wall','-Wextra','-Werror','-fno-if-conversion',
                        '-fno-if-conversion2','-fno-tree-vectorize',HERE/'micro.c','-o',cls.bin],check=True,timeout=10)
    def cli(self,mode,k,work,seed):
        return subprocess.run([self.bin,mode,str(k),str(work),str(seed)],capture_output=True,timeout=2)
    def observation(self,mode,k,work,seed):
        r=self.cli(mode,k,work,seed)
        self.assertEqual(r.returncode,0,r.stderr)
        return json.loads(r.stdout)
    def test_branches_same_semantics(self):
        a,b=(self.observation(m,1,3,101) for m in ('branch-block','branch-shuffle'))
        self.assertEqual(a['bytes'],1024)
        self.assertEqual(a['steps'],3072)
        self.assertEqual(a['checksum'],b['checksum'])
        self.assertEqual(a['stride_bytes'],1)
    def test_cycle_is_complete(self):
        for mode,k in [('chase-cycle',1),('chase-shuffle',1),('page-cycle',64),('page-shuffle',64)]:
            with self.subTest(mode=mode):
                a=self.observation(mode,k,1,101)
                b=self.observation(mode,k,a['entries'],101)
                self.assertEqual(b['checksum'],0)
                c=self.observation(mode,k,a['entries']+1,101)
                self.assertEqual(c['checksum'],a['checksum'])
    def test_limits(self):
        for a in [('invented',1,1,1),('branch-block',65536,1,1),('chase-cycle',1000000,1,1),
                  ('chase-cycle',1,-1,1),('chase-cycle',1,1,0),('chase-cycle',1,1,'18446744073709551616')]:
            with self.subTest(args=a):self.assertEqual(self.cli(*a).returncode,2)
    def test_smt_and_l3_affinity(self):
        with tempfile.TemporaryDirectory(prefix='slimbook-topology-') as name:
            p=Path(name)
            for c,s,l in [(0,'0,1','0-2'),(1,'0,1','0-2'),(2,'2','0-2'),(3,'3','3')]:
                base=p/f'cpu{c}'
                (base/'topology').mkdir(parents=True)
                (base/'topology/thread_siblings_list').write_text(s)
                (base/'cache/index0').mkdir(parents=True)
                (base/'cache/index0/level').write_text('3')
                (base/'cache/index0/shared_cpu_list').write_text(l)
            self.assertEqual(select(p,{0,1,2,3}),dict(smt=[0,1],cores_same_l3=[0,2],cross_l3=[0,3]))
            self.assertEqual(select(p,{2,3}),dict(smt=None,cores_same_l3=None,cross_l3=[2,3]))
            with self.assertRaises(ValueError):mask('6-1')
if __name__=='__main__':unittest.main()
