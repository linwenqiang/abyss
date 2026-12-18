"""Build only. No game, editor, window or elevation is requested here."""
from hashlib import file_digest
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
QA = ROOT / "qa2"
MAP = ROOT / "Art02B"
LEVEL = "128806564327450019242886388006699687737"
CSC = Path(r"C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe")
GAME = Path(r"E:\y3\games\2.0\game\Engine\Binaries\Win64\Game_x64h.exe")
GAME_HASH = "E0EA7374EBF15DA0C45BF7572B66B8B60F9C988035ED1A065A2E22B0F920D6ED"
EXE = QA / "Y3-Art02B-Capture.exe"
HASH = QA / "Art02B.hash"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def safe(path):
    info = path.lstat()
    require(not info.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT, f"link: {path}")
    # The inbox Windows compiler also has a WinSxS link. Map files must be independent.
    require(stat.S_ISDIR(info.st_mode) or (stat.S_ISREG(info.st_mode) and (path == CSC or info.st_nlink == 1)),
            f"unexpected file type or hard link: {path}")
    return info


def safe_tree(path):
    for parent in reversed(path.parents):
        safe(parent)
    safe(path)


def digest(path):
    safe(path)
    with path.open("rb") as file:
        return file_digest(file, "sha256").hexdigest().upper()


def manifest(root):
    safe_tree(root)
    todo, files = [root], {}
    while todo:
        for entry in todo.pop().iterdir():
            if stat.S_ISDIR(safe(entry).st_mode):
                todo.append(entry)
            else:
                name = str(entry.relative_to(root))
                require(not any(c in name for c in "\r\n:"), "unsupported filename")
                files[name] = digest(entry)
    require(json.loads((root / "header.project").read_text(encoding="utf-8-sig"))["entry_map"]
            == {"id": int(LEVEL), "name": "EntryMap"}, "wrong entry map")
    require(r"maps\EntryMap\script\main.lua" in files and
            f"maps\\EntryMap\\{LEVEL}.gmp" in files, "missing playtest entry")
    require(not any((root / "maps/EntryMap/script/.log").iterdir()), "old game logs")
    return "".join(f"{files[name]} {name}\n" for name in sorted(files)).encode("utf-8")


def compile_launcher(folder):
    env = dict(os.environ, TEMP=str(folder), TMP=str(folder))
    subprocess.run([str(CSC), "/nologo", "/warnaserror+", "/target:winexe", "/platform:x64",
                    "/optimize+", "/resource:Art02B.hash,Art02B", "/out:" + EXE.name,
                    str(QA / "Capture.cs")], cwd=folder, env=env, check=True)


def main():
    require(len(sys.argv) == 1 and Path(__file__).absolute() == QA / "build.py", "fixed build only")
    for p in [QA / "build.py", QA / "Capture.cs", CSC, GAME]:
        safe_tree(p)
    require(digest(GAME) == GAME_HASH, "engine changed")
    for p in [QA / "session.log", QA / "Art02B.txt"]:
        require(not os.path.lexists(p), f"prior capture: {p}")
    for p in [HASH, EXE]:
        if os.path.lexists(p):
            safe(p)
    data = manifest(MAP)
    with tempfile.TemporaryDirectory(dir=QA) as scratch:
        folder = Path(scratch)
        (folder / HASH.name).write_bytes(data)
        compile_launcher(folder)
        require(data == manifest(MAP), "map changed during build")
        for p in [HASH, EXE]:
            (folder / p.name).replace(p)
    print("Art02B files", data.count(b"\n"))
    for p in [QA / "Capture.cs", HASH, EXE]:
        print(p.name, digest(p))


if __name__ == "__main__":
    main()

