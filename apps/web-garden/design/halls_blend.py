"""Editable virtual prayer studies. Run after node design/pack.mjs halls.bin --halls."""
import bpy, math, json, array, struct, sys
from mathutils import Vector

source, output = sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
overview = bpy.context.scene
overview.name='00 · 问玄虚拟祈福'
metal=bpy.data.materials.new('彩绘与贴金')
metal.use_nodes=True
shader=metal.node_tree.nodes.get('Principled BSDF')
shader.inputs['Metallic'].default_value=.34
shader.inputs['Roughness'].default_value=.38
vc=metal.node_tree.nodes.new('ShaderNodeVertexColor')
vc.layer_name='彩绘'
metal.node_tree.links.new(vc.outputs['Color'], shader.inputs['Base Color'])
def camera(scene,width,center):
    data=bpy.data.cameras.new('正视')
    data.type='ORTHO'
    data.ortho_scale=width
    obj=bpy.data.objects.new('正视',data)
    obj.location=(0,-width*1.8,center)
    obj.rotation_euler=(math.pi/2,0,0)
    scene.collection.objects.link(obj)
    scene.camera=obj
    scene.render.resolution_x=1728
    scene.render.resolution_y=1248
    scene.render.resolution_percentage=100
    scene.world=bpy.data.worlds.new('檀木')
    scene.world.color=(.066,.038,.024)
    scene.render.engine='CYCLES'
    scene.cycles.samples=6
    scene.cycles.max_bounces=2
    scene.cycles.use_denoising=True
    for x,z,p in [(-.34,.54,16),(.57,.26,9),(-.26,-.23,3)]:
        data=bpy.data.lights.new('柔光','AREA')
        data.size=width*.49
        data.energy=width**2*p
        light=bpy.data.objects.new('柔光',data)
        light.location=(x*width,-.58*width,z*width+center)
        light.rotation_euler=(Vector((0,0,center))-light.location).to_track_quat('-Z','Y').to_euler()
        scene.collection.objects.link(light)
camera(overview,18.5,0)
def values(code,n):
    a=array.array(code)
    a.fromfile(src,n)
    return a
index=0
with open(source,'rb') as src:
    while header:=src.read(4):
        size=struct.unpack('<I',header)[0]
        meta=json.loads(src.read(size))
        title=f"{index+1:02d} {meta['country']} · {meta['title']} · {meta['name']}"
        scene=bpy.data.scenes.new(title)
        scene['取材']=meta['reference']
        scene['殿堂资料']=meta['source']
        scene['说明']=meta['note']
        scene['依据']='照片参照' if meta.get('image') else '传统图式'
        xyz=values('f',3*meta['vertices'])
        rgba=values('f',4*meta['vertices'])
        ids=values('i',3*meta['faces'])
        height=max(xyz[2::3])
        camera(scene,max(3.22,height*1.63),height*.5)
        group=bpy.data.collections.new(title)
        overview.collection.children.link(group)
        pos=0
        for part in meta['parts']:
            n=part['count']
            offset=part['start']
            start=pos
            while pos<len(ids) and ids[pos]<offset+n:
                pos+=3
            tri=array.array('i',(i-offset for i in ids[start:pos]))
            assert min(tri)>=0 and max(tri)<n
            m=len(tri)//3
            name=meta['name'] if not part['side'] else ('画面左' if part['side']<0 else '画面右')
            mesh=bpy.data.meshes.new(title+' · '+name)
            mesh.vertices.add(n)
            mesh.vertices.foreach_set('co',xyz[offset*3:(offset+n)*3])
            mesh.loops.add(m*3)
            mesh.loops.foreach_set('vertex_index',tri)
            mesh.polygons.add(m)
            mesh.polygons.foreach_set('loop_start',range(0,m*3,3))
            mesh.update(calc_edges=True)
            mesh.polygons.foreach_set('use_smooth',[True]*m)
            attr=mesh.color_attributes.new(name='彩绘',type='FLOAT_COLOR',domain='POINT')
            attr.data.foreach_set('color',rgba[offset*4:(offset+n)*4])
            mesh.materials.append(metal)
            obj=bpy.data.objects.new(name,mesh)
            obj['依据']=meta['source']
            obj['图式']=part['id']
            scene.collection.objects.link(obj)
            copy=obj.copy()
            group.objects.link(copy)
            col=index%6-2.5+(1 if index>=18 else 0)
            copy.location=(col*3,0,(1.5-index//6)*2.78-1.12)
        assert pos==len(ids)
        index+=1
for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type=='VIEW_3D':
            area.spaces.active.region_3d.view_perspective='CAMERA'
            area.spaces.active.overlay.show_overlays=False
            area.spaces.active.shading.color_type='VERTEX'
            area.spaces.active.shading.show_cavity=True
bpy.ops.wm.save_as_mainfile(filepath=output,compress=True)
print('chapels',index,'meshes',len(bpy.data.meshes))
