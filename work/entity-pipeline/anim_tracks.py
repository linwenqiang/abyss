"""Y3 CHAR::ANIM v2 dense tracks. Units after hierarchy evaluation are metres."""
from dataclasses import dataclass
from pathlib import Path
import struct
import hashlib
import numpy as np
from scipy.spatial.transform import Rotation
from scipy.spatial.distance import pdist


def unpack(q):
    # Largest-positive quaternion component omitted, remaining three cyclically ordered.
    xyz = np.stack([(((q >> b) & 1048575) / 524287.5 - 1) / np.sqrt(2)
                    for b in (40, 20, 0)], axis=1)
    rem = 1 - (xyz * xyz).sum(axis=1)
    if np.any(q >> 60 > 3) or np.any(rem < .2499):
        raise ValueError("invalid quaternion")
    v = np.column_stack((xyz, np.sqrt(rem)))
    return np.take_along_axis(v, (np.arange(4) + 3 - (q >> 60).astype(int)[:, None]) % 4, axis=1)


def pack(q):
    largest = np.abs(q).argmax(axis=1)
    values = np.take_along_axis(q, (largest[:, None] + [1, 2, 3]) % 4, axis=1)
    values *= np.sign(q[np.arange(len(q)), largest])[:, None]
    a, b, c = np.rint((values * np.sqrt(2) + 1) * 524287.5).astype(np.uint64).T
    return (largest.astype(np.uint64) << 60) | (a << 40) | (b << 20) | c


@dataclass
class Bone:
    parent: str | None
    scale: np.ndarray
    pos: np.ndarray
    packed: np.ndarray

    @property
    def q(self):
        return unpack(self.packed)

    def span(self):
        q = self.q
        return float(np.degrees(2*np.arccos(np.clip(abs(q @ q.T).min(), 0, 1))))


class Clip:
    def __init__(self, path):
        d = self.data = bytearray(Path(path).read_bytes())
        if len(d) < 36 or d[4:16] != b'CHAR::ANIM\x02\x00':
            raise ValueError("unsupported anim")
        count, self.ms = struct.unpack_from('<II', d, 16)
        if not 1 <= count <= 512 or not 0 < self.ms <= 65535:
            raise ValueError("bad header")
        self.bones = {}
        self.times = None
        offset = 36

        def channel(rotation=False):
            nonlocal offset
            size = 3 if rotation else 4
            width = 2 if rotation else 4
            n = int.from_bytes(d[offset:offset+width], 'little')
            if not 2 <= n <= 4096 or (rotation and d[offset+2:offset+3] != b'R'):
                raise ValueError('invalid or sparse track')
            offset += size
            a = np.frombuffer(d, '<u2,<u8' if rotation else '<u2,(3,)<f4', n, offset)
            offset += a.nbytes
            t = a['f0'].astype(int)
            if self.times is None:
                if t[0] or t[-1] != self.ms or np.any(np.diff(t) <= 0):
                    raise ValueError('invalid frame times')
                self.times = t
            if not np.array_equal(t, self.times) or not np.isfinite(a['f1']).all():
                raise ValueError('inconsistent animation track')
            return a['f1']

        for i in range(count):
            if offset >= len(d):
                raise ValueError('truncated anim')
            length = d[offset]
            name = d[offset+1:offset+1+length].decode()
            offset += 1 + length
            parent = int.from_bytes(d[offset:offset+2], 'little')
            offset += 2
            if not name or name in self.bones or (parent >= i if i else parent != 65535):
                raise ValueError('invalid hierarchy')
            bone = Bone(list(self.bones)[parent] if i else None, channel(), channel(), channel(True))
            unpack(bone.packed)
            self.bones[name] = bone

    def points(self):
        transforms, points = {}, {}
        for name, b in self.bones.items():
            m = Rotation.from_quat(b.q).as_matrix() * b.scale[:, None, :]
            p = b.pos.astype(float)
            if b.parent:
                parent = transforms[b.parent]
                p = points[b.parent] + (parent @ p[:, :, None])[:, :, 0]
                m = parent @ m
            transforms[name], points[name] = m, p
        return points


def screen(points, scale):
    # Centre-plane estimate. camera02 nominal FOV 35°, pitch 69°, 2560x1440.
    x, y, z = points.T
    pitch = np.radians(69)
    return np.column_stack((x, z*np.sin(pitch)+y*np.cos(pitch))) * (
        scale*100*720 / (5500*np.tan(np.radians(17.5))))


SNAKE_MAX_PX = 32


def audit(folder, rig, scale, required):
    if not np.isfinite(scale) or scale <= 0 or rig not in ('snake', 'human', 'beast'):
        raise ValueError("invalid scale or rig")
    folder = Path(folder)
    errors, metrics, clips = [], {}, {}
    if not isinstance(required, list) or not required or not all(
            isinstance(x, str) and x.isidentifier() for x in required):
        raise ValueError('supply attack, hit, death and skill clip names')
    names = set(required) | {'walk', 'idle1', 'die', 'hurt', 'attack_x' if rig == 'human' else 'attack1_x'}
    if rig == 'human':
        names.add('build')
    seen = {}
    for name in sorted(names):
        path = folder / (name + '.anim')
        if not path.is_file():
            errors.append('missing ' + name)
            continue
        clip = clips[name] = Clip(path)
        sig = tuple((k, b.parent) for k, b in clip.bones.items())
        if sig != tuple((k,b.parent) for k,b in next(iter(clips.values())).bones.items()):
            raise ValueError('incompatible hierarchy')
        fingerprint = hashlib.sha256(b''.join(b.packed.tobytes()+b.pos.tobytes()+b.scale.tobytes()
                                              for b in clip.bones.values())).digest()
        if fingerprint in seen:
            errors.append('duplicate ' + name + '/' + seen[fingerprint])
        seen[fingerprint] = name
        if all(b.span() < .1 and np.ptp(b.pos,axis=0).max() < 1e-6 and
               np.ptp(b.scale,axis=0).max() < .001 for b in list(clip.bones.values())[2:]):
            errors.append('static ' + name)
    if 'walk' in clips:
        walk = clips['walk']
        points = walk.points()
        if 'Root' not in points:
            raise ValueError('missing Root')
        def minimum(k, value, threshold):
            metrics[k] = round(float(value), 4)
            if value < threshold:
                errors.append(f'{k} < {threshold}')
        if rig == 'snake':
            tracks = {k:screen(v-points['Root'], scale) for k,v in points.items()
                      if k not in ('Armature','Root')}
            raw = [screen(v,scale) for k,v in points.items() if k not in ('Armature','Root')]
            metrics['world_step_px'] = round(float(np.median([
                np.linalg.norm(np.diff(v,axis=0),axis=1) for v in raw])),4)
            for key, limit in [('Head',7), ('Fin',12)]:
                span = pdist(tracks[key]).max()
                minimum(key+'_px', span, limit)
                if span > SNAKE_MAX_PX:
                    errors.append(f'{key}_px > {SNAKE_MAX_PX}')
            metrics['median_step_px'] = round(float(np.median([
                np.linalg.norm(np.diff(v,axis=0),axis=1) for v in tracks.values()])), 4)
            # Root removal alone cannot catch a rigid sideways swing. Measure the
            # dominant travelling mode on a complete cycle (omit the repeated end).
            chain = ['Head','Throat']+[f'Spine{i:02}' for i in range(1,15)]+['Tail','Fin']
            wave = np.stack([(points[k]-points['Root'])[:-1,2] for k in chain])
            if wave.shape[1]<8:
                raise ValueError('too few walk samples')
            spectrum = np.fft.rfft(wave, axis=1)[:,1:]
            mode = np.abs(spectrum).sum(axis=0).argmax()
            lag = np.diff(np.unwrap(np.angle(spectrum[:,mode])))
            minimum('phase_progress',np.mean(lag < -np.radians(3)),.75)
            minimum('phase_travel_deg',-np.degrees(lag.sum()),240)
            if 'attack1_x' in clips:
                spine = [clips['attack1_x'].bones[f'Spine{i:02}'] for i in range(1,15)]
                minimum('attack_spine_fraction', sum(b.span()>=10 for b in spine)/len(spine), .5)
        if rig == 'human':
            minimum('hip_cm',np.ptp((points['Hip']-points['Root'])[:,1])*scale*100,5)
            for key,limit in [('Hip',8),('Chest',10),('ShinL',35),('ShinR',35),
                              ('ElbowL',10),('ElbowR',10)]:
                bone = walk.bones[key]
                # Walk hip yaw is about local up, not roll or forward lean.
                angle = bone.span()
                if key == 'Hip':
                    facing = Rotation.from_quat(bone.q).apply([0,0,1])
                    angle = np.degrees(np.ptp(np.unwrap(np.arctan2(facing[:,0],facing[:,2]))))
                minimum(key+'_deg',angle,limit)
    return {'metrics':metrics, 'errors':errors}
