from pathlib import Path
import tempfile,subprocess
here=Path(__file__).resolve().parent
lua=next((Path.home()/'.vscode/extensions').glob('actboy168.lua-debug-*/runtime/win32-x64/lua54/lua.exe'))
with tempfile.TemporaryDirectory(dir=here) as folder:
    paths=[]
    for ver,n in [('3','6612'),('4','8406')]:
        p=Path(folder)/f'V0.{ver}/Y3-Abyss-V0{ver}/Native-{n}/AbyssV0{ver}_{n}/maps/EntryMap/script'
        p.mkdir(parents=True)
        paths.append(p)
    subprocess.run([lua,'camera_test.lua',*paths],cwd=here,check=True)
    subprocess.run([lua,'south_test.lua'],cwd=here,check=True)
    subprocess.run([lua,'registry_test.lua'],cwd=here,check=True)
