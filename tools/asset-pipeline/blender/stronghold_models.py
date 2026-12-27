"""Blender -b --factory-startup --python tools/asset-pipeline/blender/stronghold_models.py
Bake directional colour into the rigged meshes and fit role-specific equipment.
Append geometry to the skinned mesh without re-exporting animation or bind data.
"""
import bpy, json, struct, math
import numpy as np
from pathlib import Path
from mathutils import Matrix

ROOT = Path(__file__).resolve().parents[3]
RAW = ROOT / 'assets/source/3d/units'
OUT = ROOT / 'assets/art/units3d'

def parts(name):
    # Locations in the rig's Blender rest space, +X forward, Z up.
    def shape(x,y,z,radius,depth,paint,axis='Z',cap=None):
        rot = {'X':(0,math.pi/2,0),'Y':(math.pi/2,0,0),'Z':(0,0,0)}[axis]
        bpy.ops.mesh.primitive_cone_add(vertices=12,radius1=radius,radius2=radius if cap is None else cap,
            depth=depth,location=(x,y,z),rotation=rot)
        ob=bpy.context.object
        ob['paint']=paint
        return ob
    if name=='goblin_drummer':
        for pos,r,d,color in [(0,.192,.39,'903c22'),(-.19,.202,.032,'e2a042'),
                               (.19,.202,.032,'e2a042'),(.209,.18,.012,'f1ce90'),
                               (-.209,.18,.012,'f1ce90'),(0,.196,.036,'452d28')]:
            shape(-.108,pos,.64,r,d,color,'Y')
        for side in (-1,1):
            shape(-.108,.219*side,.64,.108,.009,'a54b23','Y')
            shape(-.108,.225*side,.64,.077,.01,'f7cd77','Y')
        for i in range(10):
            a=i*math.pi/5
            shape(-.108+.193*math.cos(a),0,.64+.193*math.sin(a),.009,.37,'f2c882','Y')
    if name=='goblin_mender':
        for z,r,h,col,top in [(.48,.125,.24,'70422d',.17),(.59,.18,.05,'d69645',.18),
                              (.64,.175,.07,'366d58',.11),(.655,.12,.02,'ead19c',.12)]:
            shape(-.105,0,z,r,h,col,cap=top)
        for y,k in [(-.105,.075),(0,.14),(.105,.045)]:
            shape(-.105,y,.675+k/2,.04,.08+k,'73d4a3')
            shape(-.105,y,.718+k,.048,.03,'edbd64')
            shape(-.105,y,.747+k,.028,.03,'77452a')
        for side in [-1,1]:
            shape(-.11,.17*side,.535,.067,.04,'f2e6bc','Y')
            shape(-.11,.194*side,.535,.037,.015,'42795e','Y')
    if name=='shade_stalker':
        for i in range(3):
            shape(-.06+i*.055,0,.60+i*.045,.19-i*.02,.15,'353652' if i!=1 else '515671','X',.14)
    return list(bpy.context.scene.objects)

def build(src,dst):
    data=src.read_bytes()
    n=struct.unpack_from('<I',data,12)[0]
    j=json.loads(data[20:20+n])
    binary=bytearray(data[28+n:28+n+j['buffers'][0]['byteLength']])
    def add(values,kind='VEC3',dtype='<f4'):
        a=np.ascontiguousarray(values,dtype=dtype)
        binary.extend(bytes(-len(binary)%4))
        j['bufferViews'].append(dict(buffer=0,byteOffset=len(binary),byteLength=a.nbytes,target=34962))
        binary.extend(a.tobytes())
        j['accessors'].append(dict(bufferView=len(j['bufferViews'])-1,componentType={'<f4':5126,'<u2':5123,'u1':5121}[dtype],
            count=len(a),type=kind,min=a.min(0).tolist(),max=a.max(0).tolist()))
        return len(j['accessors'])-1
    def read(index):
        a=j['accessors'][index]
        v=j['bufferViews'][a['bufferView']]
        assert a['componentType']==5126 and a['type']=='VEC3'
        return np.ndarray((a['count'],3),'<f4',binary,v.get('byteOffset',0)+a.get('byteOffset',0),
                          strides=(v.get('byteStride',12),4)).copy()
    for mesh in j['meshes']:
        for prim in mesh['primitives']:
            attr=prim['attributes']
            assert 'COLOR_0' not in attr
            norm=read(attr['NORMAL'])
            xyz=read(attr['POSITION'])
            level=np.clip(xyz[:,1:2]/1.6,0,1)
            dusk=np.clip((.35-norm@np.array([[-.46],[.79],[.38]]))*.72,0,1)
            color=1-dusk*np.array([.29,.20,.095])-(1-level)*np.array([.035,.042,.05])
            attr['COLOR_0']=add(np.column_stack((np.round(color*255),np.full(len(color),255))),'VEC4','u1')
            j['accessors'][-1]['normalized']=True
    objects=parts(src.stem)
    if objects:
        chest=next(i for i,node in enumerate(j['skins'][0]['joints']) if j['nodes'][node]['name']=='chest')
        pos,normal,tints=[],[],[]
        bpy.context.view_layer.update()
        for obj in objects:
            rgb=np.array([int(obj['paint'][k:k+2],16)/255 for k in (0,2,4)])**2.2
            mat=Matrix.Rotation(-math.pi/2,4,'X') @ obj.matrix_world
            obj.data.calc_loop_triangles()
            for tri in obj.data.loop_triangles:
                face=mat.to_3x3() @ tri.normal
                intensity=.45+.55*max(0,face.x*-.46+face.y*.79+face.z*.38)
                for v in tri.vertices:
                    pos.append(tuple(mat @ obj.data.vertices[v].co))
                    normal.append(tuple(face))
                    tints.append(rgb*intensity)
            bpy.data.objects.remove(obj,do_unlink=True)
        j['materials'].append(dict(name='Guild leather and brass',extensions={'KHR_materials_unlit':{}},
            pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=1)))
        a=dict(POSITION=add(pos),NORMAL=add(normal),COLOR_0=add(tints),
               JOINTS_0=add([[chest,0,0,0]]*len(pos),'VEC4','<u2'),
               WEIGHTS_0=add([[1,0,0,0]]*len(pos),'VEC4'))
        j['meshes'][0]['primitives'].append(dict(attributes=a,material=len(j['materials'])-1,mode=4))
    j['buffers'][0]['byteLength']=len(binary)
    binary.extend(bytes(-len(binary)%4))
    header=json.dumps(j,separators=(',',':')).encode()
    header+=b' '*(-len(header)%4)
    dst.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(header)+len(binary),len(header),b'JSON')+
                    header+struct.pack('<I4s',len(binary),b'BIN\0')+binary)
    print('Built',dst.name)

if __name__=='__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for folder,target in [('rigged',OUT),('gear',OUT/'gear')]:
        for path in sorted((RAW/folder).glob('*.glb')):
            build(path,target/path.name)
