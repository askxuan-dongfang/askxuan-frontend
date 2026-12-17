"""Import licensed GLBs with Blender. Export transformed geometry and base-colour samples for the viewer."""
import bpy, numpy as np, json, struct, sys, hashlib
from pathlib import Path

root=Path(sys.argv[sys.argv.index('--')+1])
for key in sys.argv[sys.argv.index('--')+2:]:
    asset=root/'src'/(key+'.glb')
    with asset.open('rb') as src:
        magic,version,size,n,tag=struct.unpack('<4sIII4s',src.read(20))
        assert magic==b'glTF' and size==asset.stat().st_size and version==2 and tag==b'JSON'
        descriptor=json.loads(src.read(n))
    author=descriptor['asset']['extras']
    assert author['license'].split()[0] in ('CC0-1.0','CC-BY-4.0')
    assert author['source'].split('-')[-1].startswith(key)
    assert all(not e.get('uri') or e['uri'].startswith('data:') for t in ('images','buffers') for e in descriptor.get(t,[]))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(asset),import_pack_images=True)
    bpy.context.view_layer.update()
    parts=[]
    xyz=[];faces=[];paint=[];start=0
    images={}
    for obj in bpy.context.scene.objects:
        if obj.type!='MESH': continue
        mesh=obj.data
        n=len(mesh.vertices)
        if n<12:continue
        mesh.calc_loop_triangles()
        v=np.empty(n*3,'f');mesh.vertices.foreach_get('co',v)
        matrix=np.asarray(obj.matrix_world,dtype=np.float64)
        world=v.reshape(-1,3)@matrix[:3,:3].T+matrix[:3,3]
        triangles=np.empty(3*len(mesh.loop_triangles),'i')
        mesh.loop_triangles.foreach_get('vertices',triangles)
        triangles=triangles.reshape(-1,3)
        if np.linalg.det(matrix[:3,:3])<0:triangles=triangles[:,::-1]
        mat=mesh.materials[0]
        tex=[node for node in mat.node_tree.nodes if node.type=='TEX_IMAGE' and node.image and node.image.colorspace_settings.name=='sRGB']
        if not tex or not mesh.uv_layers.active:
            colors=mesh.color_attributes.active_color
            col=np.tile(np.array([137,125,105],dtype="u1"),(n,1))
            if colors and colors.domain=='POINT':
                rgba=np.empty(n*4,'f')
                colors.data.foreach_get("color",rgba)
                col=(np.clip(rgba.reshape(-1,4)[:,:3],0,1)**(1/2.2)*255).astype("u1")
            xyz.append(world);paint.append(col);faces.append(triangles+start);start+=n
            parts.append([obj.name,n,len(triangles)])
            continue
        image=tex[0].image
        if image.name not in images:
            w,h=image.size
            pix=np.empty(w*h*4,dtype=np.float32)
            image.pixels.foreach_get(pix)
            images[image.name]=np.rint(np.clip(pix.reshape(-1,4)[:,:3],0,1)*255).astype('u1').reshape(h,w,3)
            del pix
            image.buffers_free()
        pixels=images[image.name]
        h,w=pixels.shape[:2]
        uv=np.empty(len(mesh.loops)*2,'f')
        mesh.uv_layers.active.data.foreach_get('uv',uv)
        uv=uv.reshape(-1,2)
        uv=(uv%1.0)*[w-1,h-1]
        idx=np.empty(len(mesh.loops),'i')
        mesh.loops.foreach_get('vertex_index',idx)
        uv=(uv+.5).astype('i')
        c=pixels[uv[:,1],uv[:,0]].astype('f')
        col=np.zeros((n,3),'f')
        np.add.at(col,idx,c)
        col/=np.maximum(1,np.bincount(idx,minlength=n))[:,None]
        xyz.append(world)
        paint.append(np.clip(col+.5,0,255).astype('u1'))
        faces.append(triangles+start)
        start+=n
        parts.append([obj.name,n,len(triangles)])
    pts=np.concatenate(xyz)
    print('DATA',key,len(pts),np.round(pts.min(0),5),np.round(np.ptp(pts,axis=0),5),len(parts),flush=True)
    np.savez(root/'archive'/(key+'.npz'),v=pts,f=np.concatenate(faces),rgb=np.concatenate(paint))
    info=dict(author,sha256=hashlib.sha256(asset.read_bytes()).hexdigest(),size=size,vertexCount=len(pts),faces=sum(len(x) for x in faces),extent=np.ptp(pts,axis=0).tolist())
    (root/'archive'/(key+'.json')).write_text(json.dumps(info,indent=2,ensure_ascii=False))
