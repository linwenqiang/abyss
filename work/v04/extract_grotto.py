"""Run in Blender 4.3.2 background with Abyss_4200.blend. Never saves the source."""
from pathlib import Path
import bpy
import numpy as np

out = Path(__file__).parent/'private'
out.mkdir(exist_ok=True)
for o in bpy.context.scene.objects:
    if o.type!='MESH' or 'Pigment' not in o.data.attributes:
        continue
    group=int(o.name[:2])
    m=o.data
    m.calc_loop_triangles()
    source=len(m.loop_triangles)
    target={1:12100,2:8000,3:19300,4:23680,5:20100,6:13500,7:2205,8:5900}[group]
    if source>target:
        mod=o.modifiers.new('Game silhouettes','DECIMATE')
        mod.ratio=target/source
        mod.use_collapse_triangulate=True
        m=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        m.calc_loop_triangles()
    def read(items,attr,channels=3,kind='f'):
        arr=np.empty(len(items)*channels,dtype=kind)
        items.foreach_get(attr,arr)
        return arr.reshape(-1,channels)
    v=read(m.vertices,'co')
    t=read(m.loop_triangles,'vertices',3,'i')
    def color(key):
        return read(m.color_attributes[key].data,'color',4)[:,:3]
    np.savez(out/f'grotto{group}.npz',v=v,t=t,n=read(m.vertices,'normal'),
             pigment=color('Pigment'),glow=color('Lumen'))
    print(o.name,source,len(t),v.min(0),v.max(0))
