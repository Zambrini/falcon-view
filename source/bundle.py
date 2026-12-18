"""Bundle the editable renderer, mix and validation code without render caches."""
from pathlib import Path
import zipfile
import os
from hashlib import sha256

base=Path(__file__).resolve().parent.parent
os.chdir(base)
entries=[Path(f) for f in ['Makefile','README.md','render.py','preview.sh']]
entries+=sorted(p for p in Path('source').iterdir() if p.suffix in {'.hpp','.mm','.cpp','.metal','.py'})
assert all(f.is_file() and not f.is_symlink() for f in entries)
assert all(f.resolve().is_relative_to(base) for f in entries)
Path('film').mkdir(exist_ok=True)
bundle=Path('film/Peregrine-source.zip')
with zipfile.ZipFile(bundle,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as z:
    for f in entries:
        z.write(f,'Peregrine/'+str(f))
with zipfile.ZipFile(bundle) as z:
    assert z.testzip() is None and len(z.namelist())==len(entries)
    assert all(z.read('Peregrine/'+str(f))==f.read_bytes() for f in entries)
print(bundle,len(entries),'files',bundle.stat().st_size,'bytes',sha256(bundle.read_bytes()).hexdigest())
