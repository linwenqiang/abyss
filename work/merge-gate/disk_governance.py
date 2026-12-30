"""Read-only by default. Only retired, individually released sessions are eligible."""
import argparse
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import time

ROOT = Path(r"F:\AIspace\来自深渊")
TREES = ("v13-track1-abyss-visuals", "tiamat", "basslet",
         "v14a-combat-fx-spike", "first-construct-switch", "v12-y3-verify-system-rd")
AGE = 7 * 86400


def allowed():
    for tree in TREES:
        yield ROOT / tree / ("work/y3-verify/runs" if tree == TREES[-1] else "work/v04/private")


def plain(path):
    return path.resolve(strict=True) == path and not any(
        p.lstat().st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT
        for p in (path, *path.parents))


def measure(path):
    total, newest, safe = 0, path.stat().st_mtime, True
    for f in os.scandir(path):
        meta = f.stat(follow_symlinks=False)
        if meta.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            raise ValueError(f"拒绝链接 {f.path}")
        if f.name.casefold() in {".git", "outputs", "备份", "docs", "research", "report.html"}:
            safe = False
        if f.is_dir():
            size, stamp, ok = measure(Path(f.path))
            safe &= ok
        else:
            size, stamp = meta.st_size, meta.st_mtime
        total += size
        newest = max(newest, stamp)
    return total, newest, safe


def eligible(path):
    if path.parent not in allowed() or not re.fullmatch(r"p0_(?:[0-9a-f]{16}|[0-9a-f]{32})", path.name):
        return False
    if not plain(path) or not path.is_dir():
        return False
    tree = path.parents[3]
    marker = path.parent / ".retired-sessions"
    if not marker.is_file() or not plain(marker) or tree in (Path.cwd(), *Path.cwd().parents):
        return False
    def git(*args):
        return subprocess.check_output(["git", "--no-optional-locks", "-C", tree, *args]).strip()
    if Path(os.fsdecode(git("rev-parse", "--show-toplevel"))) != tree:
        return False
    gitdir = Path(os.fsdecode(git("rev-parse", "--absolute-git-dir")))
    if not gitdir.is_absolute() or (gitdir / "locked").exists():
        return False
    release = git("rev-parse", "HEAD").decode() + " " + path.name
    if release not in marker.read_text("utf8").splitlines():
        return False
    if git("ls-files", "--", path.relative_to(tree).as_posix()):
        return False
    if git("-c", "core.fsmonitor=false", "status", "--porcelain"):
        return False
    _, newest, safe = measure(path)
    if not safe or newest > time.time() - AGE:
        return False
    listing = subprocess.check_output(["tasklist.exe", "/FO", "CSV", "/NH"],
                                      creationflags=subprocess.CREATE_NO_WINDOW).lower()
    return b'"system"' in listing and not any(
        name in listing for name in (b"game_x64h", b"y3", b'"probe.exe"'))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--apply", action="store_true")
    parser.add_argument("--confirm", action="store_true")
    args = parser.parse_args(argv)
    if args.apply != args.confirm:
        parser.error("删除必须同时提供 --apply --confirm")
    total = reclaim = 0
    print("APPLY" if args.apply else "DRY RUN")
    for base in allowed():
        if not base.exists():
            print("不存在", base)
            continue
        if not plain(base):
            raise ValueError(base)
        size = measure(base)[0]
        total += size
        print(f"{size / 1e9:.2f} GB ({size} B) {base}")
        for path in sorted(base.glob("p0_*")):
            if not plain(path) or not path.is_dir():
                continue
            identity = path.stat()
            size = measure(path)[0]
            ok = eligible(path)
            print("待回收" if ok else "保护", f"{size / 1e9:.2f} GB ({size} B)", path)
            if ok:
                reclaim += size
                if args.apply:
                    if not eligible(path) or not os.path.samestat(identity, path.stat()):
                        raise RuntimeError(f"状态变化 {path}")
                    shutil.rmtree(path)
    print(f"白名单逻辑总量 {total / 1e9:.2f} GB，符合回收条件 {reclaim / 1e9:.2f} GB")


if __name__ == "__main__":
    main()
