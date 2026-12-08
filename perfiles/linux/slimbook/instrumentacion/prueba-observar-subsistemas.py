from pathlib import Path
import runpy,unittest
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
if __name__=='__main__':unittest.main()
