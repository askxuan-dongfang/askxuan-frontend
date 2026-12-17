"""Scale a whole open-licence mesh after removing documented background geometry."""
from pathlib import Path
import numpy as np, sys, json, struct, hashlib
from unpack import relief

def rotate(x,y,z):
    ax,ay,az=np.radians([x,y,z])
    a,b,c=np.cos([ax,ay,az])
    j,k,l=np.sin([ax,ay,az])
    return np.array([[c,-l,0],[l,c,0],[0,0,1]])@np.array([[b,0,k],[0,1,0],[-k,0,b]])@np.array([[1,0,0],[0,a,-j],[0,j,a]])
def extract(info,folder):
    src=info['key']
    asset=folder/'archive'/src
    if info.get('license')=='study':
        raw=asset.with_suffix('.study').read_bytes()
        n,count=struct.unpack('<II',raw[:8])
        v=np.frombuffer(raw,dtype='<f4',offset=8,count=n*3).reshape(-1,3).astype(float)
        f=np.frombuffer(raw,dtype='<u4',offset=8+n*12,count=count*3).reshape(-1,3)
        rgb=np.frombuffer(raw,dtype='u1',offset=8+(n+count)*12).reshape(-1,3)
    else:
        original=np.load(asset.with_suffix('.npz'))
        v=original['v']
        f=original['f']
        rgb=original['rgb']
    # Only the hilltop image and lotus, not the surrounding terrain, define the measurement.
    if src=='5eff064':
        center=np.array([27.78,15.73])
        mask=np.linalg.norm(v[:,:2]-center,axis=1)<4.67
        mask&=v[:,2]>=61.16
        f=f[mask[f].all(axis=1)]
    if src=='9192e59':
        # Local tangent frame along the masonry, independent of capture tilt.
        pts=v[v[:,1]>2.8]
        axes=np.linalg.eigh(np.cov(pts.T))[1]
        vertical=axes[:,1]
        x=-axes[:,2]
        y=np.cross(vertical,x)
        v=v@np.stack([x,y,vertical]).T
    if 'rotation' in info:
        v=v@rotate(*info['rotation']).T
    if 'trim' in info:
        mid=(v.min(axis=0)+v.max(axis=0))*.5
        basis=(v-mid)/np.ptp(v,axis=0)
        keep=np.ones(len(v),dtype=bool)
        for axis,lo,hi in info['trim']:
            keep&=(basis[:,axis]>=lo)&(basis[:,axis]<=hi)
        f=f[keep[f].all(axis=1)]
    ids,faces=np.unique(f.ravel(),return_inverse=True)
    v=v[ids]
    rgb=rgb[ids]
    f=faces.reshape(-1,3).astype('<u4')
    v[:,:2]-=(v.max(axis=0)[:2]+v.min(axis=0)[:2])*.5
    v[:,2]-=v[:,2].min()
    span=np.ptp(v,axis=0)
    if v.shape[0]<400 or span.min()<=0: raise ValueError(src)
    height=info.get('mm') or 1000
    v*=height/(1000*span[2])
    # Merge split UV seams by averaging their sampled colour before the mobile pass.
    unique,first,back=np.unique(v.round(7),axis=0,return_index=True,return_inverse=True)
    if len(unique)!=len(v):
        rgb=np.stack([np.bincount(back,weights=rgb[:,ch])/np.bincount(back) for ch in range(3)],1)
        rgb=np.clip(np.round(rgb),0,255).astype('u1')
        v=v[first]
        f=back[f].astype('<u4')
        f=f[(f[:,0]!=f[:,1])&(f[:,1]!=f[:,2])&(f[:,2]!=f[:,0])]
    valid=(np.linalg.norm(np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]),axis=1)>0)
    f=f[valid]
    ao=relief(v/(height/1000)*.55,f)
    rng=np.ptp(v,axis=0)
    return dict(info,vertices=len(v),faces=len(f),pigment=True,sourceExtent=span.tolist(),ratio=round(float(rng[0]/rng[2]),5),depthRatio=round(float(rng[1]/rng[2]),5)),v,f,rgb,ao
def store(folder,meta,v,f,rgb,ao):
    target=folder/'processed'/str(meta["id"])
    header=json.dumps(meta,ensure_ascii=False).encode()
    with target.with_suffix('.paint').open('wb') as stream:
        stream.write(struct.pack('<I',len(header)));stream.write(header)
        stream.write(v.astype('<f4').tobytes());stream.write(f.astype('<u4').tobytes());stream.write(ao.tobytes());stream.write(rgb.tobytes())
    target.with_suffix('.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2))
    print(meta['key'],meta['id'],meta['vertices'],meta['faces'],meta['ratio'],meta['depthRatio'],flush=True)

if __name__=='__main__':
    folder=Path(sys.argv[1])
    manifest=Path(sys.argv[2]) if len(sys.argv)>2 else Path(__file__).with_name('region-sources.json')
    for info in json.loads(manifest.read_text()):
        if len(sys.argv)>3 and info['key'] not in sys.argv[3:]: continue
        store(folder,*extract(info,folder))
