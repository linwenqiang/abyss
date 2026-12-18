"""Local creative layer for the board. Project data never passes through this store."""
import hashlib
import io
import json
import math
import os
import re
import tempfile
from contextlib import contextmanager
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageOps


_ASSET = re.compile(r"board-images/([a-f0-9]{64})\.png")
_MAX_SIDE = 4096
_FORMATS = ("PNG", "JPEG", "WEBP", "GIF", "BMP", "TIFF")


class StoreConflict(OSError):
    """Another window has changed the board since this copy was loaded."""


def _read(path):
    if path.is_symlink():
        raise OSError(f"画板文件不能是链接：{path.name}")
    try:
        return path.read_bytes()
    except FileNotFoundError:
        return None


def _atomic(path, data):
    f = tempfile.NamedTemporaryFile(dir=path.parent, prefix=".studio-", delete=False)
    tmp = Path(f.name)
    try:
        with f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


@contextmanager
def _writer(path):
    # The OS releases this lock on process exit. Keep the lock file across saves
    # so two processes cannot accidentally lock two different file handles.
    if path.is_symlink():
        raise OSError("画板锁文件不能是链接")
    with path.open("a+b") as f:
        try:
            if os.name == "nt":
                import msvcrt
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            raise StoreConflict("另一个窗口正在保存画板，请稍后重试。") from exc
        yield


def _vector(value, length):
    return (isinstance(value, list) and len(value) == length
            and all(type(x) in (int, float) and abs(x) < 1e8 and math.isfinite(x) for x in value))


def _validate(state):
    if not isinstance(state, dict):
        raise ValueError("画板格式无效")
    positions = state.get("positions")
    if not isinstance(positions, dict) or not all(k and _vector(v, 2) for k, v in positions.items()):
        raise ValueError("画板位置无效")
    camera = state.get("camera")
    if camera is not None and (not _vector(camera, 3) or not 0.001 <= camera[0] <= 16):
        raise ValueError("画板视角无效")
    if not isinstance(state.get("objects"), list) or not isinstance(state.get("edges"), list):
        raise ValueError("缺少画板对象或连线")
    seen = set()
    for item in state["objects"]:
        if not isinstance(item, dict) or item.get("kind") not in ("note", "image"):
            raise ValueError("无法识别画板对象")
        key = item.get("key")
        if (not isinstance(key, str) or not key.startswith(item["kind"][0] + "-")
                or key in seen or key not in positions):
            raise ValueError("画板对象编号重复、无效或缺少位置")
        seen.add(key)
        if not isinstance(item.get("text"), str) or not isinstance(item.get("color", ""), str):
            raise ValueError("画板对象文字或颜色无效")
        if item["kind"] == "image":
            asset = item.get("asset")
            if not isinstance(asset, str) or not _ASSET.fullmatch(asset):
                raise ValueError("画板图片地址无效")
    # Retain connections to project cards temporarily absent from the live data.
    for edge in state["edges"]:
        if not isinstance(edge, list) or len(edge) != 2 or not all(isinstance(k, str) and k for k in edge):
            raise ValueError("画板连线无效")
    return state


def _decode(raw):
    state = _validate(json.loads(raw.decode("utf-8-sig")))
    state.setdefault("camera", None)
    state["legacy"] = False
    return state


@lru_cache(maxsize=128)
def _verify_png(path, size, mtime_ns):
    if size > 80 * 1024 * 1024:
        raise OSError("画板图片缓存过大")
    with path.open("rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != path.stem:
            raise OSError("画板图片已损坏，请重新导入原图。")
        f.seek(0)
        with Image.open(f, formats=("PNG",)) as im:
            if max(im.size) > _MAX_SIDE:
                raise OSError("画板图片尺寸过大")
            im.verify()


class Store:
    def __init__(self, base: Path):
        self.base = Path(base).resolve()
        self.file = self.base / "board-studio.json"
        self.backup = self.file.with_suffix(".json.bak")
        self.old = self.base / "board-layout.json"
        self.warning = ""
        self._loaded = False

    def load(self):
        """Read only. A broken private board must never be replaced by a blank one."""
        self.warning = ""
        self._loaded = False
        self._recovered = self._migrating = False
        empty = dict(positions={}, camera=None, objects=[], edges=[], legacy=False)
        try:
            self._raw = _read(self.file)
            if self._raw is not None:
                try:
                    result = _decode(self._raw)
                    self._loaded = True
                    return result
                except (ValueError, RecursionError):
                    pass
            self._bak = _read(self.backup)
            if self._bak is not None:
                result = _decode(self._bak)
                self.warning = "画板文件缺失或损坏，已从上次备份恢复。"
                self._recovered = self._loaded = True
                return result
            if self._raw is not None:
                raise ValueError("画板文件损坏且没有备份")
            self._old = _read(self.old)
        except (OSError, ValueError, RecursionError) as exc:
            self.warning = f"无法读取个人画板，已暂停保存。{exc}"
            return empty

        self._migrating = self._loaded = True
        if self._old is not None:
            try:
                old = json.loads(self._old.decode("utf-8-sig"))
                if not isinstance(old, dict):
                    raise ValueError()
                positions = old.get("positions", old)
                if not isinstance(positions, dict):
                    raise ValueError()
                empty["positions"] = {k: v for k, v in positions.items() if k and _vector(v, 2)}
                camera = old.get("camera")
                if camera is not None and _vector(camera, 3) and 0.18 <= camera[0] <= 2.2:
                    empty["camera"] = camera
                empty["legacy"] = True
                if len(empty["positions"]) != len(positions) or camera != empty["camera"]:
                    raise ValueError()
            except (ValueError, RecursionError):
                self.warning = "旧版布局部分或全部无效，已保留可读取的位置和旧文件。"
        return empty

    def save(self, state):
        if not self._loaded:
            raise OSError(self.warning or "请先读取画板再保存。")
        try:
            data = json.dumps(dict(state, legacy=False), ensure_ascii=False, allow_nan=False).encode("utf-8")
            _decode(data)
        except (ValueError, TypeError, RecursionError) as exc:
            raise OSError(f"画板未保存，数据格式错误。{exc}") from exc
        self.base.mkdir(parents=True, exist_ok=True)
        with _writer(self.base / "board-studio.lock"):
            if (_read(self.file) != self._raw
                    or (self._migrating and _read(self.old) != self._old)
                    or ((self._recovered or self._migrating) and _read(self.backup) != self._bak)):
                raise StoreConflict("另一窗口已更改画板，未覆盖其内容。请保留当前编辑并重新打开画板。")
            if self._raw == data:
                return
            if self._raw is not None:
                if self._recovered:
                    # Preserve the unreadable original for manual recovery.
                    suffix = hashlib.sha256(self._raw).hexdigest()[:16]
                    _atomic(self.file.with_suffix(f".{suffix}.broken"), self._raw)
                else:
                    _atomic(self.backup, self._raw)
            _atomic(self.file, data)
            self._raw = data
            self.warning = ""
            if self._migrating:
                # Never expose an uncommitted first edit through load's backup fallback.
                try:
                    _atomic(self.backup, data)
                except OSError as exc:
                    self.warning = f"画板已保存，首次备份未完成。{exc}"
            self._migrating = self._recovered = False

    def _cache_path(self, rel):
        if not isinstance(rel, str) or not _ASSET.fullmatch(rel):
            raise OSError("无效的画板图片路径")
        path = self.base / rel
        if path.is_symlink() or path.parent.is_symlink() or path.resolve() != path:
            raise OSError("画板图片路径不允许重定向")
        return path

    def image_path(self, rel):
        path = self._cache_path(rel)
        stat = path.stat()
        try:
            _verify_png(path, stat.st_size, stat.st_mtime_ns)
        except (ValueError, SyntaxError, Image.DecompressionBombError) as exc:
            raise OSError("画板图片缓存无法读取，请重新导入。") from exc
        return path

    def import_image(self, path):
        """Keep a bounded, correctly oriented still image independent of its source."""
        try:
            with Image.open(Path(path), formats=_FORMATS) as source:
                if source.width * source.height > 48_000_000:
                    raise ValueError("图片超过 4800 万像素，请缩小后再导入。")
                source.thumbnail((_MAX_SIDE, _MAX_SIDE), Image.Resampling.LANCZOS)
                image = ImageOps.exif_transpose(source).convert("RGBA")
                image.info.clear()
                buf = io.BytesIO()
                image.save(buf, "PNG")
                data = buf.getvalue()
        except (OSError, ValueError, SyntaxError, Image.DecompressionBombError) as exc:
            raise OSError(f"图片导入失败。{exc}") from exc
        digest = hashlib.sha256(data).hexdigest()
        rel = f"board-images/{digest}.png"
        dest = self._cache_path(rel)
        dest.parent.mkdir(parents=True, exist_ok=True)
        try:
            self.image_path(rel)
        except OSError:
            _atomic(dest, data)
        return rel
