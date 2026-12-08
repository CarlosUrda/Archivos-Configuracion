"""Revisión de los rechazos del verificador, sin tráfico ni compilación ajena."""
import importlib.util
import io
from pathlib import Path
import shutil
import tarfile
import tempfile
import unittest
from unittest.mock import patch

spec=importlib.util.spec_from_file_location('build',Path(__file__).resolve().parents[1]/'bin/build-parsers.py')
build=importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


class GrammarGuard(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.archive=self.root/'pin.tar.gz'
        with tarfile.open(self.archive,'w:gz') as f:
            data=b'/* grammar test fixture */'
            item=tarfile.TarInfo('fixture/src/parser.c')
            item.size=len(data)
            f.addfile(item,io.BytesIO(data))
        self.pin={'url':'https://github.com/synthetic/grammar.git','revision':'a'*40,
                  'files':['src/parser.c'],'archive_sha256':build.digest(self.archive)}
        self.calls=[]
        self.out=self.root/'out'
        self.out.mkdir()
        def execute(argv,cwd):
            self.calls.append(argv[0])
            assert argv[0]=='curl', 'compilación inesperada'
            shutil.copyfile(self.archive,argv[-1])
        self.use=patch.object(build,'run',side_effect=execute)
        self.use.start()
        self.addCleanup(self.use.stop)

    def test_hash_inexacto_rechaza_antes_de_extraer(self):
        self.pin['archive_sha256']='0'*64
        with self.assertRaisesRegex(ValueError,'hash del archivo'):
            build.process(('demo',self.pin),self.out)
        self.assertEqual(self.calls,['curl'])
        self.assertEqual(list(self.out.iterdir()),[])

    def test_archivo_valido_pero_fuente_no_conciliada(self):
        self.pin['source_sha256']={'src/parser.c':'0'*64}
        with self.assertRaisesRegex(ValueError,'inventario'):
            build.process(('demo',self.pin),self.out)
        self.assertEqual(self.calls,['curl'])
        self.assertEqual(list(self.out.iterdir()),[])


if __name__=='__main__':
    unittest.main(verbosity=2)
