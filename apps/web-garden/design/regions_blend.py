"""Build the editable regional collection and a common viewing scene.
Blender 5.x -b --factory-startup --python ... -- <processed> <Korean .blend> <output.blend>
"""
import bpy, numpy as np, math, json, struct, sys
from pathlib import Path
from mathutils import Vector,Euler
here=Path(__file__).resolve().parent
prepared,previous,destination=map(Path,sys.argv[-3:])
bpy.ops.wm.read_factory_settings(use_empty=True)
overview=bpy.context.scene
overview.name="00 · 七地造像 · 分格观览"
locations=['中国','日本','韩国','泰国','越南','印度','印度尼西亚']
info=json.loads((here/'region-sources.json').read_text())
earlier=json.loads((here/'museum.json').read_text())
for item in earlier:
    item.update(region=2,creator='韩国国立中央博物馆 · 국립중앙박물관',license='KOGL Type 1',modelURL=item['url'],modelTitle=item['kr'])
info=sorted(info+earlier,key=lambda d:d['region'])
with bpy.data.libraries.load(str(previous), link=False) as (src,out):
    out.meshes=[i['name'] for i in earlier]
korean={m.name:m for m in out.meshes}
assert len(korean)==7
lightworld=bpy.data.worlds.new('古铜与暖灰')
lightworld.color=(.055,.042,.033)
def setup(scene, center, extent,metric=True,ratio=1):
    scene.world=lightworld
    if metric:
        scene.unit_settings.system='METRIC'
        scene.unit_settings.scale_length=1
        scene.unit_settings.length_unit='MILLIMETERS'
    else:
        scene.unit_settings.system='NONE'
    scene.render.engine='CYCLES'
    scene.cycles.samples=16
    scene.cycles.use_denoising=True
    scene.render.resolution_percentage=100
    scene.render.resolution_x=1360
    scene.render.resolution_y=int(1360/ratio)
    camera=bpy.data.cameras.new(scene.name)
    obj=bpy.data.objects.new("正交 · "+scene.name,camera)
    obj.location=(0,-extent*3,center)
    obj.rotation_euler=(math.pi/2,0,0)
    camera.type='ORTHO'
    camera.ortho_scale=extent
    camera.clip_start=.0005
    camera.clip_end=max(100,extent*12)
    scene.collection.objects.link(obj);scene.camera=obj
    for label,x,y,z,power in [('柔光',-.8,-1.25,.84,42),('反光',.77,-1,.18,18),('轮廓',.33,.46,.85,51)]:
        source=bpy.data.lights.new(label,'AREA')
        source.shape='DISK';source.size=extent*.95;source.energy=extent**2*power
        lamp=bpy.data.objects.new(label,source)
        scene.collection.objects.link(lamp)
        lamp.location=(x*extent,y*extent,z*extent+center)
        lamp.rotation_euler=(Vector((0,0,center))-lamp.location).to_track_quat('-Z','Y').to_euler()
        lamp.hide_set(True) if scene==bpy.context.scene else None
    return obj
def make_surface(record):
    key=record['id']
    blob=(prepared/(str(key)+'.paint')).read_bytes()
    offset=struct.unpack('<I',blob[:4])[0]+4
    header=json.loads(blob[4:offset])
    n=header['vertices'];m=header['faces']
    vertices=np.frombuffer(blob,dtype='<f4',count=3*n,offset=offset)
    indices=np.frombuffer(blob,dtype='<i4',count=3*m,offset=offset+12*n)
    colors=np.frombuffer(blob,dtype='u1',count=3*n,offset=offset+12*(n+m)+n).reshape(n,3)
    mesh=bpy.data.meshes.new(record['name'])
    mesh.vertices.add(n)
    mesh.vertices.foreach_set("co",vertices)
    mesh.loops.add(m*3)
    mesh.loops.foreach_set("vertex_index",indices)
    mesh.polygons.add(m)
    mesh.polygons.foreach_set("loop_start",np.arange(0,m*3,3,dtype='i4'))
    mesh.update(calc_edges=True)
    mesh.polygons.foreach_set('use_smooth',np.ones(m,dtype=bool))
    attr=mesh.color_attributes.new(name='表面色',type='BYTE_COLOR',domain='POINT')
    rgb=np.ones((n,4),dtype='f')
    rgb[:,:3]=colors/255.
    attr.data.foreach_set('color_srgb',rgb.ravel())
    mat=bpy.data.materials.new(record['name']+' · 表面')
    mat.use_nodes=True
    tree=mat.node_tree
    shader=tree.nodes.get('Principled BSDF')
    shader.inputs['Metallic'].default_value=.41 if '铜' in record['metal'] else .05
    shader.inputs['Roughness'].default_value=.42 if '铜' in record['metal'] else .65
    vertex=tree.nodes.new('ShaderNodeVertexColor')
    vertex.layer_name='表面色';vertex.location=(-361,245)
    tree.links.new(vertex.outputs['Color'],shader.inputs['Base Color'])
    mesh.materials.append(mat)
    return mesh
setup(overview,0,11.9,False,1.45)
overview.render.resolution_x=1740
overview.render.resolution_y=1200
categories={}
for j,name in enumerate(locations):
    group=bpy.data.collections.new('展列 · '+name)
    categories[j]=group
    overview.collection.children.link(group)
credits=bpy.data.texts.new('来源、比例与授权.txt')
credits.write('问玄东方 · 云端礼佛\n场景 00 仅为等格观览，逐件场景单独校准。比例展示没有实物尺寸。网页和 Blender 版做过取景、裁边、坐标变换、色彩取样与材质调整。\n')
report=[]
for j,r in enumerate(info):
    mesh=korean[r['name']] if r['region']==2 else make_surface(r)
    label=locations[r['region']]+' · '+r['name']
    measured=r.get('mm')
    status='仅比例' if not measured else ('参考通高' if r.get('approx') or r['license']=='study' else '著录通高')
    scene=bpy.data.scenes.new('%02d · '%(j+1)+label)
    ob=bpy.data.objects.new('本体 · '+r['name'],mesh)
    scene.collection.objects.link(ob)
    record={'item':r['id'],'region':locations[r['region']],'name':r['name'],'scene':scene.name,'status':status,'mm':measured,'vertices':len(mesh.vertices),'triangles':len(mesh.polygons)}
    report.append(record)
    for field,value in [('三维资料',r['creator']),('授权',r['license']),('原题',r['modelTitle']),('出处',r['modelURL']),('资料',r['url']),('尺寸说明',status),('精度',r.get('measureNote','馆方通高等比缩放')),('类型','照片与文献复原' if r['license']=='study' else '开放三维资料')]:
        ob[field]=value
    licenseURL={'CC0-1.0':'https://creativecommons.org/publicdomain/zero/1.0/','CC-BY-4.0':'https://creativecommons.org/licenses/by/4.0/','KOGL Type 1':'https://www.kogl.or.kr/info/licenseType1.do'}.get(r['license'],'')
    ob['许可链接']=licenseURL
    if measured: ob['参考通高_mm']=float(measured)
    h=(measured or 1000)/1000
    w=max(h,float(ob.dimensions.x))
    setup(scene,h/2,1.22*w,measured is not None)
    plate=ob.copy();plate.name='观览 · '+r['name'];group=categories[r['region']]
    group.objects.link(plate)
    fit=1.31/max(h,ob.dimensions.x)
    plate.scale=(fit,fit,fit)
    plate.location=((j%6-2.5)*1.93,0,(2-j//6)*1.55-fit*h/2)
    credits.write('\n'+scene.name+' · '+status+' '+(str(measured)+' mm' if measured else '')+'\n'+r['modelTitle']+' · '+r['creator']+' · '+r['license']+'\n'+r['modelURL']+'\n'+licenseURL+'\n'+r.get('measureNote','')+'\n')
    print('OPEN',j+1,r['id'],mesh.name,round(ob.dimensions.z,6),status,flush=True)
assert len(report)==30
for scene in bpy.data.scenes:
    if scene.unit_settings.system=='METRIC':scene.unit_settings.length_unit='MILLIMETERS'
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type!='VIEW_3D':continue
        view=area.spaces.active
        view.overlay.show_overlays=False
        view.shading.color_type='VERTEX'
        view.shading.light='STUDIO'
        view.shading.show_cavity=True
        view.region_3d.view_distance=8.4
        view.region_3d.view_rotation=Euler((math.pi/2,0,0)).to_quaternion()
        view.region_3d.view_location=(0,0,0)
        view.region_3d.view_perspective='ORTHO'
        view.clip_start=.0005
bpy.context.window.scene=overview
bpy.ops.wm.save_as_mainfile(filepath=str(destination),compress=True)
destination.with_suffix('.json').write_text(json.dumps(report,ensure_ascii=False,indent=2))
