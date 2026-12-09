import io, sys, zipfile
from pathlib import Path
dest = Path(sys.argv[1])
jar = Path(__file__).resolve().parents[1] / 'Diagnostic/KeyProbe.jar'
def archive(name, entries):
    with zipfile.ZipFile(dest/name, 'w',zipfile.ZIP_DEFLATED) as z:
        for path, value in entries.items(): z.writestr(path,value)
# Exercise real archive handling, with two entry points, separate versions and a non-ASCII path.
with zipfile.ZipFile(jar) as z: contents={n:z.read(n) for n in z.namelist()}
mf='META-INF/MANIFEST.MF'
contents[mf]=contents[mf].replace(b'Version: 1.0.0', b'Version: 1.0.1').replace(b'MIDlet-1:',b'MIDlet-2: Second entry,,anpi.KeyProbe\r\nMIDlet-1:')
archive('other.jar',contents)
archive('collection.zip',{'Thư viện/first.jar':jar.read_bytes(),'Thư viện/second.jar':(dest/'other.jar').read_bytes()})
archive('bad.zip',{'../outside.jar':jar.read_bytes()})
archive('no-jar.zip',{'readme.txt':b'test'})
archive('bad.jar',{'bad.txt':b'test'})
