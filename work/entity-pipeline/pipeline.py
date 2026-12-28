"""Offline plan inspection. No engine or production imports."""
import json
from native_contract import check_native
from copy import deepcopy
from dataclasses import dataclass
from typing import Callable


@dataclass(frozen=True)
class Plugin:
    id: str
    requires: set[str]
    owners: tuple[str, ...]
    check: Callable[[dict, dict], str | None]
    criteria_keys: tuple[str, ...] = ()


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def names(values):
    return all(isinstance(x, str) and x.strip() for x in values)


def inspect_plan(plan, pool, *, evidence_root=None):
    if not isinstance(plan, dict) or not isinstance(plan.get("intent"), dict):
        raise ValueError("missing intent")
    decision = check_native(plan.get("native_review"), evidence_root)
    intent, tracks = plan["intent"], plan.get("tracks")
    if intent.get("kind") not in ("monster", "construct", "meme_skill", "map_scene"):
        raise ValueError("unknown kind")
    if not names(intent.get(k) for k in ("id", "role", "signal")):
        raise ValueError("missing id, role or signal")
    criteria, tags = intent.get("criteria"), intent.get("tags")
    if not isinstance(criteria, dict) or not criteria:
        raise ValueError("missing criteria")
    if not isinstance(tags, list) or not tags or not names(tags) or len(set(tags)) != len(tags):
        raise ValueError("invalid tags")
    if not isinstance(tracks, dict) or not all(
        isinstance(tracks.get(k), dict) and tracks[k] for k in ("form", "behavior", "feedback")
    ):
        raise ValueError("missing production track")

    registry = {}
    for p in pool:
        if (not names([p.id]) or p.id in registry or not p.requires or not names(p.requires)
                or not p.owners or not set(p.owners) <= {"form", "behavior", "feedback"}):
            raise ValueError(f"invalid or duplicate plugin: {p.id}")
        registry[p.id] = p
    selected = [p for p in registry.values() if p.requires <= set(tags)]
    uncovered = set(tags).difference(*(p.requires for p in selected))
    if uncovered:
        raise ValueError(f"unverified capabilities: {sorted(uncovered)}")
    orphaned = set(criteria).difference(*(p.criteria_keys for p in selected))
    if orphaned:
        raise ValueError(f"unverified criteria: {sorted(orphaned)}")

    failures = []
    for p in selected:
        try:
            reason = p.check(deepcopy(criteria), deepcopy(tracks))
        except (KeyError, TypeError, ValueError, OverflowError) as exc:
            reason = f"invalid or missing input: {exc}"
        if reason is not None:
            failures.append(dict(plugin=p.id, owners=p.owners, reason=reason))
    return dict(scope="offline", native=decision, id=intent["id"], selected=[p.id for p in selected],
                failures=failures)
