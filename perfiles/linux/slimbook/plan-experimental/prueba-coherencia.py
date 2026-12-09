"""Contract checks only; no benchmark or host changes."""
import json,os,subprocess,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent
class Coherence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cpus=sorted(os.sched_getaffinity(0))
        if len(cpus)<2: raise unittest.SkipTest('dos CPU necesarias')
        cls.a,cls.b=map(str,cpus[:2])
        cls.tmp=tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.bin=Path(cls.tmp.name)/'coherencia'
        subprocess.run(['cc','-std=c17','-O2','-Wall','-Wextra','-Werror','-pthread',ROOT/'coherencia.c','-o',cls.bin],check=True,timeout=10)
    def check_mode(self,mode,expect):
        v=json.loads(subprocess.check_output([self.bin,mode,self.a,self.b,'8'],timeout=3))
        self.assertEqual(v['contadores'],expect)
        self.assertEqual(v['pasos'],16)
        self.assertGreater(v['ventana_ns'],0)
    def test_token(self):self.check_mode('token',[16,0])
    def test_false_share(self):self.check_mode('shared',[8,8])
    def test_padding(self):self.check_mode('padded',[8,8])
    def test_same_cpu(self):
        r=subprocess.run([self.bin,'token',self.a,self.a,'8'],capture_output=True,timeout=3)
        self.assertEqual(r.returncode,2)
if __name__=='__main__':unittest.main()
