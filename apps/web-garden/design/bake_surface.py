"""Blender geometry pass. Sample each sculpture's own unchanged UV material at the surface vertices."""
import bpy,sys,json
import numpy as np
from pathlib import Path
data=Path(sys.argv[-1])
for meta in json.loads(Path(bpy.data.filepath).with_suffix('.json').read_text()):
    if not meta['texture']:continue
    target=data/str(meta['id'])
    mesh=bpy.data.objects[meta['object']].data
    image=next(node for node in mesh.materials[0].node_tree.nodes if node.type=='TEX_IMAGE').image
    coords=np.empty(len(mesh.vertices)*3,'f')
    mesh.vertices.foreach_get('co',coords)
    xyz=coords.reshape(-1,3)
    idx=np.empty(len(mesh.loops),'i')
    mesh.loops.foreach_get('vertex_index',idx)
    idx=idx.reshape(-1,3)
    uv=np.empty(idx.size*2,'f')
    mesh.uv_layers.active.data.foreach_get('uv',uv)
    uv=uv.reshape(-1,3,2)
    # Preserve the triangle planes. Subdivision adds sampling sites for the supplied surface pigment.
    steps={1191:2,1255:1}.get(meta['id'],0)
    for k in range(steps):
        edges=np.stack([idx,np.roll(idx,-1,axis=1)],axis=2)
        pairs,back=np.unique(np.sort(edges.reshape(-1,2),axis=1),axis=0,return_inverse=True)
        ab,bc,ca=(len(xyz)+back.reshape(-1,3)).T
        xyz=np.concatenate([xyz,xyz[pairs].mean(axis=1)],axis=0)
        a,b,c=idx.T
        idx=np.concatenate([np.stack(face,axis=1) for face in ((a,ab,ca),(ab,b,bc),(ca,bc,c),(ab,bc,ca))]).astype('i')
        a,b,c=uv.transpose(1,0,2)
        ab,bc,ca=((uv+np.roll(uv,-1,axis=1))*.5).transpose(1,0,2)
        uv=np.concatenate([np.stack(face,axis=1) for face in ((a,ab,ca),(ab,b,bc),(ca,bc,c),(ab,bc,ca))])
    width,height=image.size[:]
    pixels=np.empty(width*height*4,dtype='f')
    image.pixels.foreach_get(pixels)
    samples=uv.reshape(-1,2)
    xx=(samples[:,0]*width).astype(int).clip(0,width-1)
    yy=(samples[:,1]*height).astype(int).clip(0,height-1)
    paint=pixels.reshape(-1,4)[xx+yy*width,:3]
    del pixels
    image.buffers_free()
    rgb=np.zeros((len(xyz),3),'f')
    np.add.at(rgb,idx.ravel(),paint)
    rgb/=np.maximum(1,np.bincount(idx.ravel(),minlength=len(xyz)))[:,None]
    np.savez(str(target)+'.surface.npz',xyz=xyz,triangles=idx,rgb=rgb)
    print('UV',target.name,len(xyz),len(idx),np.median(rgb,axis=0),flush=True)
