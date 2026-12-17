"""Build a millimetre-calibrated Blender collection from the public NMK sculpture data."""
import bpy, math, json, struct, sys, hashlib
import numpy as np
from pathlib import Path
from mathutils import Euler, Vector
data,maps,output=map(Path,sys.argv[-3:])
bpy.ops.wm.read_factory_settings(use_empty=True)
collection=bpy.context.scene
collection.name="00 · 七尊同尺"
catalog=json.loads(Path(__file__).with_name("museum.json").read_text())
credit="국립중앙박물관 · 韩国国立中央博物馆 | 공공누리 제1유형 KOGL Type 1"
notice=bpy.data.texts.new('造像来源与尺度.txt')
notice.write("问玄东方 · 造像鉴赏\n"+credit+"\nhttps://www.kogl.or.kr/info/licenseType1.do\n数字研究模型，以对应韩文三维资料页的通高校准。毫米制显示，坐标单位为米。实物复制请另向馆方申请。\n")
def scene_settings(scene,center,extent):
    scene.unit_settings.system='METRIC'
    scene.unit_settings.scale_length=1
    scene.unit_settings.length_unit='MILLIMETERS'
    scene.render.engine='CYCLES'
    scene.cycles.samples=20
    scene.cycles.use_denoising=True
    scene.render.resolution_x=1240
    scene.render.resolution_y=1000
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG'
    scene.world=bpy.data.worlds.new('暖灰背景')
    scene.world.color=(.102,.077,.056)
    cam=bpy.data.cameras.new('正交镜头')
    cam.type='ORTHO'
    cam.ortho_scale=extent
    cam.clip_start=.001
    eye=bpy.data.objects.new('正面 · '+scene.name,cam)
    eye.location=(0,-extent*2.3,center)
    eye.rotation_euler=(math.pi/2,0,0)
    scene.collection.objects.link(eye)
    scene.camera=eye
    for name,x,y,z,power in [('主光',-.8,-1.35,1.1,54),('柔光',1,-.8,.35,18),('轮廓',.32,.6,1.01,84)]:
        light=bpy.data.lights.new(name,'AREA')
        light.shape='DISK'
        light.energy=power*extent**2
        light.size=.95*extent
        obj=bpy.data.objects.new(name,light)
        obj.location=(x*extent,y*extent,z*extent+center)
        obj.rotation_euler=(Vector((0,0,center))-obj.location).to_track_quat('-Z','Y').to_euler()
        scene.collection.objects.link(obj)
scene_settings(collection,.46,2.42)
report=[]
ordered=[4358,1978,767,768,1255,1191,1256]
for j,key in enumerate(ordered):
    info=next(e for e in catalog if e['id']==key)
    name=info['name']
    blob=(data/(str(key)+'.raw')).read_bytes()
    offset=4+struct.unpack('<I',blob[:4])[0]
    meta=json.loads(blob[4:offset])
    n,m=meta['vertices'],meta['faces']
    v=np.frombuffer(blob,dtype='<f4',offset=offset,count=n*3).reshape(n,3)
    f=np.frombuffer(blob,dtype='<u4',offset=offset+n*12,count=m*3).reshape(m,3)
    relief=np.frombuffer(blob,dtype='u1',offset=offset+n*12+m*12,count=n)
    geo=bpy.data.meshes.new(name)
    geo.vertices.add(n);geo.vertices.foreach_set('co',v.ravel())
    geo.loops.add(m*3);geo.loops.foreach_set('vertex_index',f.ravel().astype(np.int32))
    geo.polygons.add(m);geo.polygons.foreach_set('loop_start',np.arange(0,m*3,3,dtype=np.int32))
    geo.update(calc_edges=True)
    geo.polygons.foreach_set('use_smooth',np.ones(m,dtype=bool))
    mat=bpy.data.materials.new(name+' · 材质')
    mat.use_nodes=True
    tree=mat.node_tree
    shader=tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value=.38
    shader.inputs['Metallic'].default_value=.55
    colors=np.ones((n,4),dtype=np.float32)
    colors[:,:3]=np.array([.92,.49,.116] if info['metal']=='金' else [.59,.29,.1])*((relief[:,None]/225.)**1.84)
    attrib=geo.color_attributes.new(name='金属起伏',type='FLOAT_COLOR',domain='POINT')
    attrib.data.foreach_set('color',colors.ravel())
    base=tree.nodes.new('ShaderNodeVertexColor')
    base.layer_name='金属起伏';base.location=(-390,0)
    tree.links.new(base.outputs['Color'],shader.inputs['Base Color'])
    geo.materials.append(mat)
    tex=maps/str(key)
    mapped=tex.exists()
    if mapped:
        source=next(tex.glob('*.obj'))
        photograph=next(tex.glob('*.jpg'))
        lines=source.read_bytes().splitlines()
        uv=np.array([[float(a) for a in l.split()[1:3]] for l in lines if l.startswith(b'vt ')],np.float32)
        triangles=[]
        for line in lines:
            if not line.startswith(b'f '):continue
            ids=[tuple(int(x)-1 for x in part.split(b'/')[:2]) for part in line.split()[1:]]
            triangles.extend([[ids[0],ids[k],ids[k+1]] for k in range(1,len(ids)-1)])
        ids=np.array(triangles)
        if not np.array_equal(ids[:,:,0],f):ids=ids[:,::-1,:]
        assert np.array_equal(ids[:,:,0],f)
        layer=geo.uv_layers.new(name="馆藏UV")
        corner=uv[ids[:,:,1]]
        layer.data.foreach_set('uv',corner.ravel())
        pic=bpy.data.images.load(str(photograph))
        pic.pack()
        image=tree.nodes.new('ShaderNodeTexImage')
        image.image=pic
        image.location=(-395,320)
        image.label="馆方原始色彩 · "+info['kr']
        tree.links.new(image.outputs['Color'],shader.inputs['Base Color'])
        shader.inputs['Metallic'].default_value=.23
        shader.inputs['Roughness'].default_value=.51
        tree.nodes.active=image
        pic.filepath='//'+photograph.name
        del triangles,ids,lines
    obj=bpy.data.objects.new(name,geo)
    obj['馆方三维记录']=info['url'];obj['署名']=credit
    obj['作品']=info['kr'];obj['通高_mm']=info['mm'];obj['出处编号']=info['code']
    obj['材质']='馆方贴图 · 内嵌' if mapped else '数字拟金 · 非实物原色'
    obj['转换']='统一换算为米，原始网格等比缩放，重新计算法线'
    if key==4358:obj['异文']='英文页 832 mm。采用三维记录 815 mm。'
    scene=bpy.data.scenes.new('%02d · '%(j+1)+name)
    scene.collection.objects.link(obj)
    h=info['mm']/1000
    scene_settings(scene,h*.5,h*1.52)
    group=obj.copy()
    group.location=([-.773,-.335,-.19,-.024,.134,.323,.761][j],0,0)
    collection.collection.objects.link(group)
    notice.write('\n'+name+' · '+info['kr']+' · '+str(info['mm'])+' mm\n'+obj['材质']+'\n'+info['url']+'\n')
    report.append(dict(id=key,title=name,object=obj.name,resource=info['url'],recordedMM=info['mm'],originalSpan=meta['sourceSpan'],vertices=n,faces=m,texture=mapped))
    print('SCULPT',name,n,m,mapped,flush=True)
bpy.context.window.scene=collection
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            view=area.spaces.active
            view.overlay.show_overlays=False
            view.shading.color_type='VERTEX';view.shading.light='STUDIO';view.shading.show_cavity=True
            r=view.region_3d
            r.view_distance=1.7;r.view_rotation=Euler((math.pi/2,0,0)).to_quaternion()
            r.view_location=(0,0,.452);r.view_perspective='ORTHO'
            view.clip_start=.001
# Apply the display convention after switching the active scene.
for scene in bpy.data.scenes:
    scene.unit_settings.length_unit='MILLIMETERS'
    scene.world.color=(.058,.039,.029)
    scene.render.resolution_x=1280
    scene.render.resolution_y=1560 if scene != collection else 754
    if scene!=collection:
        h=next(o['通高_mm'] for o in scene.objects if o.type=='MESH')/1000
        scene.camera.data.ortho_scale=h*1.18
collection.camera.data.ortho_scale=2.243
collection.camera.location.z=.432
print('length_unit',collection.unit_settings.length_unit,flush=True)
bpy.ops.wm.save_as_mainfile(filepath=str(output),compress=True)
output.with_suffix('.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
