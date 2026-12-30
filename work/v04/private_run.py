"""One exclusive private launch, with a durable report input outside the game."""
import os
import re
import subprocess
import sys
import shutil
import stat
import uuid
from contextlib import contextmanager
from pathlib import Path

HERE = Path(__file__).resolve().parent
PRIVATE = HERE / "private"
EVIDENCE = HERE.parents[1] / "outputs/private-evidence"


def captures(pattern, here=None):
    local = here / "private" if here else PRIVATE
    for root in (EVIDENCE, local):
        for item in root.glob(pattern):
            folder = item.parent if item.name == "proof.json" else item
            if root == local or (folder / ".complete").is_file():
                yield item


def plain(path):
    if path.resolve() != path or path.lstat().st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        raise ValueError(f"Unsafe launch path {path}")


def export(folder, dest):
    # Preserve proof inputs (including Lua, GMP and XML), never the resource payload.
    dest.mkdir()
    for item in folder.rglob("*"):
        plain(item)
        rel = item.relative_to(folder)
        if item.is_dir():
            continue
        if len(rel.parts) > 1 and not (
            item.suffix.lower() in {".log", ".lua", ".gmp", ".repository"}
            or item.match("abyss_mix_*.txt")
        ):
            continue
        target = dest / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(item, target)


@contextmanager
def private_run(prefix="", smoke=False):
    if prefix not in ("", "0332_", "6612_"):
        raise ValueError(prefix)
    PRIVATE.mkdir(exist_ok=True)
    plain(PRIVATE)
    folder = PRIVATE / ("p0_" + prefix + uuid.uuid4().hex)
    folder.mkdir()
    identity = folder.stat()
    keep = os.environ.get("ABYSS_KEEP_PRIVATE") == "1"
    dest = EVIDENCE / folder.name
    completed = False
    try:
        yield folder, folder if keep else dest
        completed = True
    finally:
        if not keep:
            plain(PRIVATE)
            plain(folder)
            if not os.path.samestat(identity, folder.stat()):
                raise RuntimeError("Private directory replaced")
            # Successful smoke() has already exported its selected frames and logs.
            EVIDENCE.parent.mkdir(exist_ok=True)
            plain(EVIDENCE.parent)
            EVIDENCE.mkdir(exist_ok=True)
            plain(EVIDENCE)
            if smoke and completed:
                # Launcher-only checks return before the smoke report is written.
                sessions = list(folder.glob("*.session"))
                if sessions:
                    dest.mkdir()
                    for session in sessions:
                        plain(session)
                        shutil.copyfile(session, dest / session.name)
            else:
                export(folder, dest)
                if completed:
                    (dest / ".complete").touch(exist_ok=False)
            shutil.rmtree(folder)

def evidence_path(name, here=HERE):
    """Resolve an archived capture or a still-owned caller session."""
    if not re.fullmatch(r"p0_[A-Za-z0-9_-]+", name):
        raise ValueError(name)
    saved = here.parents[1] / "outputs/private-evidence" / name
    return saved if (saved / ".complete").is_file() else here / "private" / name


def capture_session(tag, here=HERE, env=None):
    """Use the child receipt, never the difference of two directory snapshots."""
    result = subprocess.run([sys.executable, "-B", "capture_9804.py", tag],
                            cwd=here, env=env, stdout=subprocess.PIPE)
    print(result.stdout.decode("utf8", errors="replace"), end="", flush=True)
    result.check_returncode()
    ident, = [line.removeprefix(b"CAPTURE_ID=").decode("ascii")
              for line in result.stdout.splitlines() if line.startswith(b"CAPTURE_ID=")]
    return evidence_path(ident, here)
