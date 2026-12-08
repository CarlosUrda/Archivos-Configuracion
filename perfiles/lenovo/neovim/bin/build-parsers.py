"""Reproduce the exact grammar source set; lock updates are explicit."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile


def digest(path):
    with path.open('rb') as f:
        from hashlib import file_digest
        return file_digest(f,'sha256').hexdigest()


def get_url(url, rev):
    if not re.fullmatch(r'[a-f0-9]{40}', rev):
        raise ValueError('revisión de gramática inválida')
    git = re.fullmatch(r'https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?', url)
    if git:
        return f'https://codeload.github.com/{git[1]}/tar.gz/{rev}'
    if url == 'https://gitlab.com/WhyNotHugo/tree-sitter-jsonc.git':
        return f'https://gitlab.com/WhyNotHugo/tree-sitter-jsonc/-/archive/{rev}/tree-sitter-jsonc-{rev}.tar.gz'
    raise ValueError(f'procedencia no autorizada: {url}')


def relative(s):
    path=Path(s)
    if path.is_absolute() or '..' in path.parts:
        raise ValueError(f'ruta de fuentes no autorizada: {s}')
    return path


def run(argv, cwd):
    subprocess.run(argv,cwd=cwd,check=True)


def process(pair, output=None, windows_compiler=None, curl="curl"):
    lang,s=pair
    if not re.fullmatch(r'[a-z0-9_]+',lang):
        raise ValueError('nombre de gramática inválido')
    with tempfile.TemporaryDirectory(prefix='nvim-parser-') as name:
        wd=Path(name)
        archive=wd/'src.tar.gz'
        run([curl,'-q','-fsSL','--retry','2','--max-time','90',
             get_url(s['url'],s['revision']),'-o',str(archive)],wd)
        actual_archive=digest(archive)
        if output is not None and actual_archive!=s.get('archive_sha256'):
            raise ValueError(f'{lang}: hash del archivo de fuentes no coincide')
        with tarfile.open(archive,mode='r:gz') as package:
            # tarfile's data filter rejects escape, devices and external links.
            roots={relative(m.name).parts[0] for m in package.getmembers() if relative(m.name).parts}
            if len(roots)!=1:
                raise ValueError(f'{lang}: se esperaba un único árbol de fuentes')
            root=wd/roots.pop()
            package.extractall(wd,filter='data')
        src=root/relative(s.get('location',''))
        sources=src/'src'
        hashes={f.relative_to(src).as_posix():digest(f) for f in sorted(sources.rglob('*')) if f.is_file() and not f.is_symlink()}
        if not hashes or not set(s['files']) <= set(hashes):
            raise ValueError(f'{lang}: fuentes de compilación ausentes')
        if output is None:
            return lang,{**s,'archive_sha256':actual_archive,'source_sha256':hashes}
        if hashes!=s.get('source_sha256'):
            raise ValueError(f'{lang}: inventario de fuentes no coincide')
        objs=[]
        for i,file in enumerate(s['files']):
            obj=wd/f'{i}.o'
            objs.append(str(obj))
            if windows_compiler:
                argv = [windows_compiler]
                if file.endswith(('.cc','.cpp')):
                    argv += ['--driver-mode=g++']
                run([*argv,'--target=x86_64-w64-windows-gnu','-O2','-Isrc','-c',str(relative(file)),'-o',str(obj)],src)
            else:
                run(['c++' if file.endswith(('.cc','.cpp')) else 'cc','-O2','-fPIC','-Isrc','-c',str(relative(file)),'-o',str(obj)],src)
        out = wd/('out.dll' if windows_compiler else 'out.so')
        if windows_compiler:
            run([windows_compiler,'--driver-mode=g++','--target=x86_64-w64-windows-gnu','-shared','-static',
                '-Wl,--export-all-symbols',*objs,'-o',str(out)],src)
        else:
            run(['c++','-shared',*objs,'-o',str(out)],src)
        # Unique staging file in the destination filesystem.
        with tempfile.NamedTemporaryFile(dir=output,prefix=f'.{lang}-',delete=False) as tmp:
            tmp.write(out.read_bytes())
            staged=Path(tmp.name)
        staged.replace(output/(lang+('.dll' if windows_compiler else '.so')))
        return lang, s


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('lock',type=Path)
    parser.add_argument('destination',type=Path)
    parser.add_argument('--actualizar-huellas',action='store_true',
                        help='Genera un lock nuevo deliberadamente; nunca compila ni sustituye el pin de origen')
    parser.add_argument('--windows-compiler',type=Path,help='Clang LLVM-MinGW explícito, destino x64 PE/COFF')
    parser.add_argument('--curl',type=Path,help='curl explícito para el aprovisionamiento Windows')
    a=parser.parse_args()
    for path in (a.windows_compiler, a.curl):
        if path is not None and (not path.is_absolute() or not path.is_file()):
            parser.error('las herramientas explícitas deben ser ficheros absolutos')

    pins=json.loads(a.lock.read_text())
    output=None if a.actualizar_huellas else a.destination.resolve()
    if output is not None:
        output.mkdir(parents=True,exist_ok=True)
    hashed={}
    with ThreadPoolExecutor(max_workers=2) as pool:
        for lang,row in pool.map(lambda x:process(x,output,str(a.windows_compiler) if a.windows_compiler else None, str(a.curl) if a.curl else 'curl'),sorted(pins.items())):
            print(lang,flush=True)
            hashed[lang]=row
    if a.actualizar_huellas:
        with a.destination.open('x') as out:
            json.dump(hashed,out,sort_keys=True,indent=2)
            out.write('\n')


if __name__=='__main__':
    main()
