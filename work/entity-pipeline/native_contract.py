"""Mandatory preflight before tag-based capability selection."""
from pathlib import Path
from hashlib import sha256

SECTIONS = {
    "goal": ("observable", "counterexample"),
    "evidence": ("prototype", "sdk", "engine", "runtime"),
    "authority": ("owner", "duplicates"),
    "sync": ("scope", "clock", "sender", "replay"),
    "cleanup": ("host", "exit", "rollback"),
    "comparison": ("scene", "baseline", "native", "hybrid", "decision"),
}


def check_native(review, root=None):
    if not isinstance(review, dict):
        raise ValueError("missing native review")
    for name, fields in SECTIONS.items():
        section = review.get(name)
        for field in fields:
            value = section.get(field) if isinstance(section, dict) else None
            if not isinstance(value, str) or value.strip().lower() in {"", "todo", "tbd", "待填", "未知", "-"}:
                raise ValueError(f"native.{name}.{field}")
    if review["sync"]["scope"] not in ("single", "multiplayer"):
        raise ValueError("native.sync.scope")
    decision = review["comparison"]["decision"]
    if decision == "candidate":
        return decision
    if decision not in ("native", "hybrid") or root is None:
        raise ValueError("native evidence needed")
    if not isinstance(review.get("proof"), dict):
        raise ValueError("missing proof")
    for variant in ("baseline", "native", "hybrid"):
        attachment = review.get("proof", {}).get(variant)
        if not isinstance(attachment, dict) or not isinstance(attachment.get("path"), str):
            raise ValueError("missing proof for " + variant)
        path = (root / attachment["path"]).resolve()
        if (Path(attachment["path"]).is_absolute() or not path.is_relative_to(root.resolve()) or not path.is_file() or not path.stat().st_size
                or sha256(path.read_bytes()).hexdigest() != attachment.get("sha256")):
            raise ValueError("invalid proof for " + variant)
    return decision
