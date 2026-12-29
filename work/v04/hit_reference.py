"""Read only the accepted Native-9804 gameplay scripts from the pinned Git tree."""
import io, subprocess, zipfile
from pathlib import Path

def reference():
    data=subprocess.check_output(['git','archive','--format=zip','1d58cc5edb7bccd2f95835719bb63ee288f84566:work/v04/src'],cwd=Path(__file__).parents[2])
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        return {name:archive.read(name) for name in archive.namelist() if name.endswith('.lua')}
