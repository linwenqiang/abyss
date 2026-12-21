"""Match private replay samples to actual building damage before copying a trial."""
import math
import re
from collections import Counter


def point(value):
    x, y = map(float, value.split(','))
    if not (math.isfinite(x) and math.isfinite(y)):
        raise ValueError('non-finite coordinate')
    return x, y


def verify_anchors(log, scene):
    expected = {'D6': ['default'], 'compare': ['stay', 'move']}[scene]
    sites, hits, deaths, totals = {}, {}, {}, {}
    counts = Counter()
    sampled = set()
    events = re.compile(r'\[(?:AbyssWall|AbyssV03)\] (SITE|HIT|FIXED|HIT_TOTAL) (.*)')
    for line_no, line in enumerate(log.splitlines(), 1):
        event = events.search(line)
        if not event:
            continue
        kind, payload = event.groups()
        try:
            fields = dict(token.split('=', 1) for token in payload.split())
            run = int(fields['round'])
            if run in totals and not (kind == 'FIXED' and fields['phase'] == 'settled'):
                raise ValueError('event after round total')
            if kind == 'HIT_TOTAL':
                if not counts[run] or int(fields['count']) != counts[run]:
                    raise ValueError('missing or inconsistent hit count')
                totals[run] = fields['scene']
                continue

            site = run, int(fields['target'])
            if kind == 'SITE':
                if site in sites or fields['kind'] not in ('wall', 'tower'):
                    raise ValueError('duplicate or unknown building')
                sites[site] = fields['kind'], point(fields['xy'])
                continue

            if site not in sites:
                raise ValueError('missing build coordinates; rerun the instrumented scene')
            building, origin = sites[site]
            if kind == 'HIT':
                counts[run] += 1
                key = run, counts[run]
                when = float(fields['t'])
                if not math.isfinite(when) or fields['lethal'] not in ('true', 'false'):
                    raise ValueError('invalid hit')
                # Simultaneous attacks are measured together before cleanup.
                # Only a zero-damage remainder may follow a lethal hit.
                if site in deaths and not (
                    when == deaths[site] and fields['lethal'] == 'false'
                    and all(float(fields[k]) == 0 for k in ('before', 'actual', 'after'))
                ):
                    raise ValueError('hit after destruction')
                hits[key] = site, when
                if fields['lethal'] == 'true':
                    deaths[site] = when
                continue

            key = run, int(fields['hit'])
            phase = fields['phase']
            if site in deaths and (phase != 'impact' or key[1] != counts[run]):
                raise ValueError('sample after destruction')
            if hits[key][0] != site or phase not in ('impact', 'settled') or (key, phase) in sampled:
                raise ValueError('wrong target, phase or duplicate sample')
            if phase == 'settled' and (key, 'impact') not in sampled:
                raise ValueError('missing impact')
            if (building == 'tower') != (fields['bow'] != '-'):
                raise ValueError('unexpected or missing bow')
            parts = ('body', 'bow') if building == 'tower' else ('body',)
            for part in parts:
                if math.dist(point(fields[part]), origin) >= 1:
                    raise ValueError(f'{part} displaced from {origin}')
            sampled.add((key, phase))
        except (KeyError, ValueError) as exc:
            raise ValueError(f'{scene} line {line_no}: {kind} {payload}: {exc}') from exc

    if list(totals.values()) != expected or set(counts) != set(totals):
        raise ValueError(f'{scene}: missing hit totals, rerun the instrumented scene')
    for key, (site, when) in hits.items():
        # The killing hit is sampled before cleanup. A second attacker can
        # destroy the same asset before its earlier delayed callback runs.
        for phase in ('impact', 'settled'):
            if phase == 'settled' and deaths.get(site, math.inf) - when <= .7 + .001:
                continue
            if (key, phase) not in sampled:
                raise ValueError(f'{scene} round/hit {key} target {site[1]}: missing {phase}')
    return len(hits)
