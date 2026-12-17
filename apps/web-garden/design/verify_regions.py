"""Reopen a delivered file in Blender and measure it independently of its mesh-building code."""
from pathlib import Path
import bpy, json, sys
p=Path(bpy.data.filepath)
data=json.loads(p.with_suffix('.json').read_text())
scenes=bpy.data.scenes
assert len(scenes)==31 and len(data)==30 and len(bpy.data.meshes)==30
for part in data:
    scene=scenes[part['scene']]
    meshes=[o for o in scene.objects if o.type=='MESH']
    assert len(meshes)==1
    obj=meshes[0]
    assert tuple(obj.scale)==(1,1,1)
    assert len(obj.data.polygons)==part['triangles']
    assert len(obj.data.color_attributes)>=1
    assert obj['授权'] and obj['出处'].startswith('https://')
    if part['mm']:
        assert scene.unit_settings.system=='METRIC' and scene.unit_settings.length_unit=='MILLIMETERS'
        part['measured_mm']=round(obj.dimensions.z*1000,5)
        assert abs(part['measured_mm']-part['mm'])<.001, part
    else:
        assert scene.unit_settings.system=='NONE'
    print('VERIFIED',part['name'],part.get('measured_mm','unitless'))
assert len([i for i in bpy.data.images if i.packed_file])>=4
p.with_name('validated.json').write_text(json.dumps(data,ensure_ascii=False,indent=2))
if '--render-study' in sys.argv:
    sc=scenes[0]
    sc.render.filepath=str(p.with_name('overview.png'))
    sc.cycles.samples=8
    bpy.ops.render.render(write_still=True,scene=sc.name)
