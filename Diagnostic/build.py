"""Build a diagnostic JAR containing only our MIDlet classes, never the API stubs."""
from pathlib import Path
import subprocess, tempfile, zipfile, shutil
here = Path(__file__).resolve().parent
stubs = here.parent / 'Vendor/Core/Tests/stubs'
compiler = ['javac'] if shutil.which('javac') else ['java','-m','jdk.compiler/com.sun.tools.javac.Main']
manifest = """Manifest-Version: 1.0
MIDlet-Name: AnPi Key Probe
MIDlet-Version: 1.0.0
MIDlet-Vendor: AnPi
MIDlet-1: Key Probe,,anpi.KeyProbe
MicroEdition-Configuration: CLDC-1.1
MicroEdition-Profile: MIDP-2.0

"""
with tempfile.TemporaryDirectory() as tmp:
    subprocess.run([*compiler,'-source','8','-target','8','-g:none','-sourcepath',str(stubs),
                    '-d',tmp,str(here/'KeyProbe.java')],check=True)
    with zipfile.ZipFile(here/'KeyProbe.jar','w',zipfile.ZIP_DEFLATED) as jar:
        jar.writestr('META-INF/MANIFEST.MF',manifest.replace('\n','\r\n'))
        for path in sorted((Path(tmp)/'anpi').glob('*.class')):
            jar.write(path,path.relative_to(tmp))
