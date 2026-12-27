"""Render the role markers on the actual game rigs in background Blender."""
from pathlib import Path
import bpy, math
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene
sc.render.engine='CYCLES'
sc.cycles.samples=2
sc.cycles.use_denoising=False
sc.render.film_transparent=True
sc.view_settings.view_transform='Standard'
sc.render.resolution_percentage=100
sc.render.resolution_x=400
sc.render.resolution_y=400
sc.render.image_settings.file_format='PNG'
sc.render.image_settings.color_mode='RGBA'
sc.render.fps=30
folder=Path('assets/source/3d/units/stronghold')
folder.mkdir(parents=True,exist_ok=True)
(folder/'.gdignore').touch()
bpy.ops.object.camera_add()
cam=bpy.context.object
cam.data.type='ORTHO'
cam.data.ortho_scale=1.47
cam.location=(2,-6,2.5)
cam.rotation_euler=(Vector((.08,0,.54))-cam.location).to_track_quat('-Z','Y').to_euler()
sc.camera=cam
for name in ['goblin_mender','goblin_drummer','shade_stalker','goblin_runner']:
    before=set(sc.objects)
    bpy.ops.import_scene.gltf(filepath=str(Path('assets/art/units3d',name+'.glb').resolve()))
    new=set(sc.objects)-before
    rig=next(o for o in new if o.type=='ARMATURE')
    anim=rig.animation_data
    for track in anim.nla_tracks:
        track.mute=True
    walk=next(a for a in bpy.data.actions if a.name.startswith(name+'_walk'))
    for i in range(5):
        anim.action=walk if i else None
        f=walk.frame_range[0]+(walk.frame_range[1]-walk.frame_range[0])*max(0,i-1)/4
        sc.frame_set(int(f),subframe=f-int(f))
        sc.render.filepath=str((folder/f'{name}_f{i:02d}.png').resolve())
        bpy.ops.render.render(write_still=True)
    for ob in new:
        bpy.data.objects.remove(ob,do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
