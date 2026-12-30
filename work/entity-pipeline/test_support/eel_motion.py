"""Bake the stage-2 LumenEel bind hierarchy into Y3's dense native channels.

The neutral F0 of attack1 is a posed reference, so no mesh, weights or skeleton
are rewritten. Axes after export: +X forward, +Y up. Times are seconds.
"""
from pathlib import Path
import numpy as np
from scipy.spatial.transform import Rotation
from anim_tracks import Clip, pack, audit

SPINE = [f'Spine{i:02}' for i in range(1,15)]
CHAIN = ['Head','Throat',*SPINE,'Tail','Fin']


def smooth(t, start, end):
    x = np.clip((t-start)/(end-start),0,1)
    return x*x*(3-2*x)


def pulse(t, start, peak, end):
    return smooth(t,start,peak)*(1-smooth(t,peak,end))


def swim(clip,neutral,straighten=1):
    # Direction of each segment in the exported rest shape varies by over 170°.
    # Solve for the desired tangent, so the wave travels instead of tightening the coil.
    phase=4*np.pi*clip.times/clip.ms
    points=neutral.points()
    base,world={},{}
    arc=np.cumsum([0]+[np.linalg.norm(points[b][0]-points[a][0]) for a,b in zip(CHAIN,CHAIN[1:])])
    for key,bone in clip.bones.items():
        ref=neutral.bones[key]
        bone.pos[:]=ref.pos[0]
        bone.scale[:]=ref.scale[0]
        parent=bone.parent
        local=Rotation.from_quat(ref.q[0])
        base[key]=base[parent]*local if parent else local
        if key not in CHAIN:
            if key.startswith('Lure'):
                world[key]=world[parent]*local
            else:
                world[key]=base[key]
            bone.packed[:]=ref.packed[0]
            continue
        j=CHAIN.index(key)
        # Spine07 carries both half-chains, directed toward the head and toward the tail.
        a=max(0,min(j-1 if j<=8 else j,16))
        b=a+1
        delta=points[CHAIN[b]][0]-points[CHAIN[a]][0]
        rest=np.degrees(np.arctan2(delta[2],-delta[0]))
        s=(arc[a]+arc[b])/(2*arc[-1])
        wave=phase-2.30*np.pi*s
        yaw=(60+17*s**3)*np.cos(wave)-rest*straighten
        pitch=4*np.sin(wave+.7)
        roll=9*np.sin(wave)
        world[key]=Rotation.from_euler('yzx',np.column_stack((yaw,pitch,roll)),degrees=True)*base[key]
        bone.packed[:]=pack((world[parent].inv()*world[key]).as_quat())
        if key=='Spine07':
            offset=np.zeros((len(phase),3))
            offset[:,2]=-1.02*np.sin(phase-2.30*np.pi*arc[j]/arc[-1])-.14
            offset[:,1]=.09*np.sin(2*phase)
            bone.pos[:]+=world[parent].inv().apply(offset)/100
    return clip.data


def bake(folder, name, neutral):
    clip = Clip(folder/('attack1_x.anim' if name == 'attack1_x' else 'walk.anim'))
    if name=='walk':
        return swim(clip,neutral)
    t = clip.times/1000
    phase = 2*np.pi*t/t[-1]
    # Stage 2 kinematics.py F15/24 contract. Quantize contact to nearest native sample.
    hit = t[np.argmin(abs(t-15/24))]
    back = pulse(t,0,.46,hit)
    strike = pulse(t,.46,hit,.91)
    settle = pulse(t,hit,.91,t[-1])
    base, world = {}, {}
    for key,bone in clip.bones.items():
        ref = neutral.bones[key]
        bone.pos[:] = ref.pos[0]
        bone.scale[:] = ref.scale[0]
        local = Rotation.from_quat(ref.q[0])
        parent = bone.parent
        base[key] = base[parent]*local if parent else local
        if key not in CHAIN and not key.startswith('Lure'):
            bone.packed[:] = ref.packed[0]
            world[key] = base[key]
            continue
        j = CHAIN.index(key) if key in CHAIN else 0
        s = j/17
        # Tangent field evaluated in model space, not successive local Euler offsets.
        # Spine07 branches towards both ends. Preserve each original segment length.
        wave = phase - 2.35*np.pi*s
        if name == 'attack1_x':
            yaw = (-29*back+14*strike-8*settle)*np.sin(7.8*s+.4)
            pitch = (20*back-12*strike+7*settle)*np.cos(5*s)
            roll = (17*back-13*strike+6*settle)*np.cos(8*s)
        elif name == 'skill':
            yaw = 24*np.cos(2*wave)+5*np.sin(5*phase-4*s)
            pitch = (28+14*np.sin(2*phase)+3*np.sin(7*phase))*np.exp(-3*s)-10*np.sin(6*s)
            roll = 14*np.sin(2*wave+.7)
        else:
            recoil = pulse(t,0,.10,.38)-.35*pulse(t,.15,.38,.65)
            yaw,pitch,roll = 27*recoil*np.cos(5*s),-15*recoil,18*recoil
        if key.startswith('Lure'):
            side = 1 if 'LureL' in key else -1
            yaw = yaw+side*(12*np.sin(4*phase) if name=='skill' else 9*np.sin(phase))
        world[key] = Rotation.from_euler('yzx',np.column_stack((yaw,pitch,roll)),degrees=True)*base[key]
        bone.packed[:] = pack((world[parent].inv()*world[key]).as_quat())
        if key == 'Spine07':
            # Convert centre displacement to parent space, beneath Armature scale 100.
            delta = np.zeros((len(t),3))
            if name=='attack1_x':
                delta[:,0] = -.42*back+1.05*strike-.15*settle
                delta[:,1] = .17*back-.13*strike
            elif name=='skill':
                delta[:,1] = .17+.14*np.cos(2*phase)
                delta[:,2] = .29*np.sin(2*phase)
            else:
                delta[:,0] = -.22*recoil
            bone.pos[:] += world[parent].inv().apply(delta)/100
    return clip.data


def rebuild(folder):
    folder = Path(folder)
    neutral = Clip(folder/'attack1_x.anim')
    data = {name:bake(folder,name,neutral) for name in ('walk','attack1_x','skill','hurt')}
    for name,raw in data.items():
        (folder/(name+'.anim')).write_bytes(raw)
    result = audit(folder,'snake',.364,['skill'])
    if result['errors']:
        raise ValueError(result)
    return result
