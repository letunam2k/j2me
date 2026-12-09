"""Compile the same interpreter on Linux for the host integration check."""
import concurrent.futures, os, pathlib, subprocess, sys
root = pathlib.Path(__file__).resolve().parents[1]
core = root / 'Vendor/Core'
out = pathlib.Path(sys.argv[1]).resolve()
out.mkdir(parents=True, exist_ok=True)
def compile_one(p):
    obj = out / ('_'.join(p.relative_to(core/'src').parts) + '.o')
    if not obj.exists() or p.stat().st_mtime > obj.stat().st_mtime:
        temp = obj.with_suffix('.tmp')
        subprocess.run(['g++', '-std=c++23', '-O0', '-g0', '-fPIC', '-pthread',
                        '-DPHONEME_ENABLE_DECODED_EXECUTION=1', '-I'+str(core/'include'),
                        '-c', p, '-o', temp], check=True)
        temp.replace(obj)
    return obj
with concurrent.futures.ThreadPoolExecutor(max_workers=int(os.getenv('JOBS','3'))) as pool:
    objs = list(pool.map(compile_one, sorted((core/'src').rglob('*.cpp'))))
subprocess.run(['g++', '-shared','-Wl,-z,defs','-pthread',*objs,'-lz','-o',out/'libanpi.so'],check=True)
