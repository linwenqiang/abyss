"""Capability-specific interfaces and assertions for the example pool."""
from math import isfinite

from pipeline import Plugin


def number(source, key, *, positive=False):
    value = source[key]
    if type(value) not in (int, float) or not isfinite(value) or value < 0 or (positive and value == 0):
        raise ValueError(f"{key}={value!r}")
    return value


def collision(c, t):
    delta = abs(number(t["form"], "footprint_radius", positive=True)
                - number(t["behavior"], "collision_radius", positive=True))
    limit = number(c, "radius_delta_max")
    if delta > limit:
        return f"radius delta {delta} > {limit}"


def facing(c, t):
    target = number(t["behavior"], "target_deg")
    actual = number(t["feedback"], "facing_deg")
    limit = number(c, "angle_max_deg")
    if max(target, actual) >= 360 or limit > 180:
        return "invalid angle range"
    error = abs((actual - target + 180) % 360 - 180)
    if error > limit:
        return f"facing error {error}° > {limit}°"


def warning(c, t):
    lead = number(t["behavior"], "impact_ms") - number(t["feedback"], "warning_ms")
    minimum = number(c, "warning_min_ms", positive=True)
    if lead < minimum:
        return f"warning lead {lead} ms < {minimum} ms"


def clips(c, t):
    available = t["form"]["clips"]
    if not isinstance(available, list) or not {"hit", "death"} <= set(available):
        return "expected hit and death clips"


def phases(c, t):
    expected = c["phases"]
    if (not isinstance(expected, list) or len(expected) < 2
            or not all(isinstance(x, str) and x.strip() for x in expected)
            or len(set(expected)) != len(expected)):
        return "invalid phase sequence"
    if expected != t["behavior"]["phases"] or expected != t["feedback"]["phase_cues"]:
        return f"expected phase and cue order {expected}"


def native_body(c, t):
    # Readbacks are sampled after model scale, not inferred from editor fields.
    observed = t["behavior"]["native_bodies"]
    required = c["native_radii"]
    if not isinstance(observed, dict) or not isinstance(required, dict) or not required or required.keys()!=observed.keys():
        return "missing runtime prototype"
    for key in required:
        expected = number(required, key, positive=True)
        actual = number(observed, key, positive=True)
        if abs(expected - actual) > expected * .1:
            return "runtime radius outside tolerance for " + key


def animation(c, t):
    # audit owns both raw span limits. Never compare the rounded report values.
    from anim_tracks import audit
    form = t["form"]
    try:
        skills = t.get("behavior", {}).get("skill_clips", [])
        if not isinstance(skills, list) or any(s not in c["required_clips"] for s in skills):
            return "undeclared skill clip"
        if c["rig"] in ("snake", "long_body") and 'skill' not in c['required_clips']:
            return "missing eel skill requirement"
        rig = "snake" if c["rig"] == "long_body" else c["rig"]
        report = audit(form["anim_dir"], rig, number(form, "scale", positive=True),
                       c["required_clips"])
    except OSError as exc:
        return str(exc)
    if report["errors"]:
        return ", ".join(report["errors"])


POOL = (
    Plugin("native-animation", {"animated"}, ("form",), animation, ("rig", "required_clips")),
    Plugin("native-body-readback", {"native_body"}, ("form","behavior"), native_body, ("native_radii",)),
    Plugin("collision", {"solid"}, ("form", "behavior"), collision, ("radius_delta_max",)),
    Plugin("facing", {"wall_attack"}, ("behavior", "feedback"), facing, ("angle_max_deg",)),
    Plugin("warning", {"telegraph"}, ("behavior", "feedback"), warning, ("warning_min_ms",)),
    Plugin("clips", {"mortal"}, ("form",), clips),
    Plugin("phases", {"phase_change"}, ("behavior", "feedback"), phases, ("phases",)),
)
