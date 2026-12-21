"""Run with Blender in background mode. Import only the mesh data produced by pack.mjs."""
import bpy, math, json, array, struct, sys
from mathutils import Euler, Vector
source, output = sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
overview = bpy.context.scene
overview.name = '00 · 造像与香客'
regions = {}
palette = {}
exhibited = {}
def mat_for(name,shine,rough):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    shader=nodes.get('Principled BSDF')
    shader.inputs['Metallic'].default_value=shine
    shader.inputs['Roughness'].default_value=rough
    vertex=nodes.new('ShaderNodeVertexColor')
    vertex.layer_name='彩绘'
    mat.node_tree.links.new(vertex.outputs['Color'],shader.inputs['Base Color'])
    return mat
metals=mat_for('鎏金彩塑',.47,.36)
fabric=mat_for('衣饰与肌理',.05,.66)
def camera(scene):
    data=bpy.data.cameras.new('正视')
    obj=bpy.data.objects.new('正视',data)
    obj.location=(0,-26,0)
    obj.rotation_euler=(math.pi/2,0,0)
    data.type='ORTHO'
    data.ortho_scale=17.8
    scene.collection.objects.link(obj)
    scene.camera=obj
    scene.render.resolution_x=1920
    scene.render.resolution_y=1152
    scene.render.resolution_percentage=100
    scene.world=bpy.data.worlds.new('问玄·十方')
    scene.world.color=(.13,.1,.076)
    for x,z,p in [(-6,5,2400),(7,4,1450),(0,-3,650)]:
        lamp=bpy.data.lights.new('柔光','AREA')
        lamp.energy=p
        lamp.size=7
        light=bpy.data.objects.new('柔光',lamp)
        light.location=(x,-7,z)
        light.rotation_euler=(Vector((0,0,0))-light.location).to_track_quat('-Z','Y').to_euler()
        scene.collection.objects.link(light)
    scene.render.engine='BLENDER_WORKBENCH'
    shade=scene.display.shading
    shade.color_type='VERTEX'
    shade.light='STUDIO'
    shade.show_cavity=True
    shade.show_specular_highlight=True
camera(overview)
def values(code,n):
    out=array.array(code)
    out.fromfile(src,n)
    return out
with open(source,'rb') as src:
    while frame:=src.read(4):
        meta=json.loads(src.read(struct.unpack('<I',frame)[0]))
        n,m=meta['vertices'],meta['faces']
        coords=values('f',3*n)
        colors=values('f',4*n)
        index=values('i',3*m)
        key=meta['key']
        title=meta['temple']+' · '+meta['hall']+' · '+meta['name']
        mesh=bpy.data.meshes.new(title)
        mesh.vertices.add(n)
        mesh.vertices.foreach_set('co',coords)
        mesh.loops.add(m*3)
        mesh.loops.foreach_set('vertex_index',index)
        mesh.polygons.add(m)
        mesh.polygons.foreach_set('loop_start',range(0,m*3,3))
        mesh.update(calc_edges=True)
        mesh.polygons.foreach_set('use_smooth',[True]*m)
        attr=mesh.color_attributes.new(name='彩绘',type='FLOAT_COLOR',domain='POINT')
        attr.data.foreach_set('color',colors)
        mesh.materials.append(fabric if key>=17 else metals)
        if key not in exhibited:
            obj=bpy.data.objects.new('%02d '%(key+1)+meta['name'],mesh)
            exhibited[key]=obj
            overview.collection.objects.link(obj)
            obj.location=((key%6-2.5)*2.81,0,(1.5-key//6)*2.6-1.04)
        if key>=17:continue
        if meta['style'] not in regions:
            scene=bpy.data.scenes.new('%02d · '%(1+meta['style'])+meta['country'])
            regions[meta['style']]=scene
            camera(scene)
        scene=regions[meta['style']]
        if meta['site'] not in palette:
            group=bpy.data.collections.new(meta['temple'])
            palette[meta['site']]=group
            scene.collection.children.link(group)
        group=palette[meta['site']]
        obj=bpy.data.objects.new(title,mesh)
        obj.location=((len(group.objects)-2.5)*2.81,0,(1-meta['site']%3)*2.73-1.04)
        group.objects.link(obj)
assert len(exhibited)==24 and len(regions)==7 and len(palette)==21
# Plate studies stay linked to their regional sculptures. Only the presentation plinths are Blender-specific.
study=bpy.data.scenes.new('08 · 造像研习 · 中式坐佛与庆州思惟像')
camera(study)
study.camera.data.ortho_scale=6.24
for index,key in enumerate((0,12)):
    obj=bpy.data.objects.new('研习 · '+exhibited[key].name,exhibited[key].data)
    study.collection.objects.link(obj)
    obj.location=((index-.5)*2.78,0,-1.03)
    for level in range(3):
        w=1.03-level*.063
        depth=.676-level*.046
        z=-1.29+.086*level
        name='可调莲台 · '+str(key)+' · '+str(level)
        # Cubic bevelled rectangular plinths retain live modifiers for an artist.
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata([(x*w,y*depth,h*.046) for h in [-1,1] for x,y in [(-1,-1),(1,-1),(1,1),(-1,1)]],[],[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
        mesh.update()
        foot=bpy.data.objects.new(name,mesh)
        foot.location=(obj.location.x,0,z)
        study.collection.objects.link(foot)
        bevel=foot.modifiers.new('圆角','BEVEL')
        bevel.width=.021
        bevel.segments=4
        color=mesh.color_attributes.new(name='彩绘',type='FLOAT_COLOR',domain='POINT')
        color.data.foreach_set('color',([.32,.113,.051,1] if level!=1 else [.8,.426,.096,1])*8)
        mesh.materials.append(metals)

for screen in bpy.data.screens:
    for area in screen.areas:
        if area.type!='VIEW_3D':continue
        view=area.spaces.active
        view.overlay.show_overlays=False
        view.shading.color_type='VERTEX'
        view.shading.light='STUDIO'
        view.shading.show_cavity=True
        r=view.region_3d
        r.view_distance=12.6
        r.view_rotation=Euler((math.pi/2,0,0)).to_quaternion()
        r.view_location=(0,0,0)
        r.view_perspective='ORTHO'
bpy.context.window.scene=overview
print('BUDDHA_LIBRARY',len(bpy.data.meshes),'meshes',len(bpy.data.scenes),'scenes')
bpy.ops.wm.save_as_mainfile(filepath=output,compress=True)
