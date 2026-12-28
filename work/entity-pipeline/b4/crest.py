"""Blender background export. A curling ridge with split foam tips."""
import bpy, math, sys
from pathlib import Path
out = Path(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)
verts, faces, uv = [], [], []
for k in range(3):
    base = len(verts)
    for i in range(49):
        t = i/48
        y = (t-.5)*3.2
        amp = math.sin(math.pi*t)**.45 * (.82+.17*math.cos(25*t+k)+.09*math.sin(47*t))
        for j in range(7):
            f = j/6
            x = .21*math.cos(t*11+k)-.35*k+.35*(f*f-f*.3)
            verts.append((x,y,.04+amp*(1.02-.24*k)*f))
            uv.append((t,f))
            if i*j:
                n = len(verts)-1
                faces.append((n-8,n-1,n,n-7))
# A second bank curls back down so the ridge reads from either side.
for k in range(3):
    base=k*343
    for i in range(48):
        a=base+i*7
        faces.append((a,a+6,a+13,a+7))
mesh=bpy.data.meshes.new("FrostCrest")
mesh.from_pydata(verts,[],faces)
layer=mesh.uv_layers.new()
for loop in mesh.loops:
    layer.data[loop.index].uv=uv[loop.vertex_index]
obj=bpy.data.objects.new("FrostCrest",mesh)
bpy.context.collection.objects.link(obj)
obj.data.materials.append(bpy.data.materials.new("ColdFoam"))
bpy.ops.export_scene.fbx(filepath=str(out/'FrostCrest.fbx'),use_tspace=True,bake_anim=False,use_triangles=True)
