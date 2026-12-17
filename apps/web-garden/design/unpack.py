"""Convert museum-published geometry into upright metric study meshes. No texture resampling."""
import io, json, zipfile, re, hashlib, struct, sys
from pathlib import Path
import numpy as np

def geometry(archive):
    files = archive.namelist()
    for name in files:
        if name.lower().endswith('.ply'):
            blob=archive.read(name)
            header,marker,_=blob[:4096].partition(b'end_header')
            if not marker or b'property float x' not in header: continue
            n,m=map(int,re.findall(rb'element (?:vertex|face) (\d+)',header))
            endian='>' if b'binary_big_endian' in header else '<'
            start=blob.index(b'\n',len(header))+1
            if n*12+m*13+start!=len(blob): continue
            vertices=np.frombuffer(blob,dtype=endian+'f4',offset=start,count=n*3).reshape(n,3)
            facets=np.frombuffer(blob,dtype=[('n','u1'),('t',endian+'i4',(3,))],offset=start+n*12,count=m)
            if not (facets['n']==3).all():continue
            return vertices.astype(float),facets['t'].astype('i4'),name
    for name in files:
        if name.lower().endswith('.obj'):
            raw=archive.read(name)
            verts=np.array([[float(n) for n in line.split()[1:4]] for line in raw.splitlines() if line.startswith(b'v ')])
            faces=[]
            for line in raw.splitlines():
                if not line.startswith(b'f '):continue
                ids=[int(part.split(b'/')[0])-1 for part in line.split()[1:]]
                faces.extend([ids[0],ids[j],ids[j+1]] for j in range(1,len(ids)-1))
            return verts,np.array(faces,dtype='i4'),name
    for name in files:
        if name.lower().endswith('.zip'):
            with zipfile.ZipFile(io.BytesIO(archive.read(name))) as inner:
                return geometry(inner)
    raise ValueError('No supported source surface')

def relief(v,f):
    # Colour in the recesses of a fold. Do not displace the actual surface.
    raw=v[f[:,0]]
    a=np.cross(v[f[:,1]]-raw,v[f[:,2]]-raw)
    if (raw*a).sum()<0:
        f[:]=f[:,::-1].copy()
        a=-a
    n=np.zeros_like(v)
    for j in range(3):np.add.at(n,f[:,j],a)
    n/=np.maximum(1e-12,np.linalg.norm(n,axis=1)[:,None])
    edges=np.concatenate([f[:,[i,(i+1)%3]] for i in range(3)])
    origin,dest=edges.T
    count=np.maximum(1,np.bincount(origin,minlength=len(v)))[:,None]
    sm=v.copy()
    result=np.zeros(len(v))
    for i in range(10):
        avg=np.zeros_like(v)
        np.add.at(avg,origin,sm[dest])
        sm=.31*sm+.69*(avg/count)
        if i in (1,9):
            result+=np.tanh(((sm-v)*n).sum(axis=1)*1400)/2
    return np.clip(208-102*result,84,255).astype('u1')

def convert(info,source,out):
    key=str(info['id'])
    with zipfile.ZipFile(source) as archive:
        if archive.testzip() is not None: raise ValueError('ZIP CRC error')
        v,f,member=geometry(archive)
    if not np.isfinite(v).all() or f.min()<0 or f.max()>=len(v):raise ValueError('Invalid source geometry')
    if member.lower().endswith(".obj") and np.ptp(v,axis=0).argmax()==1:
        v=v[:,[0,2,1]]*[1,-1,1]
    span=np.ptp(v,axis=0)
    print(key,len(v),len(f),member,span.round(4))
    if span.argmax()!=2:
        raise ValueError("Confirm the object's upright axis before scaling")
    v[:,:2]-=(v.max(axis=0)[:2]+v.min(axis=0)[:2])/2
    v[:,2]-=v[:,2].min()
    v*=info['mm']/1000/span[2]
    if info.get('yaw'):
        a=np.radians(info['yaw'])
        v[:,:2]=v[:,:2]@np.array([[np.cos(a),np.sin(a)],[-np.sin(a),np.cos(a)]])
    v=(v.astype('<f4')).astype(float)
    ao=relief(v,f)
    meta=dict(info,sha256=hashlib.sha256(source.read_bytes()).hexdigest(),origin=member,
        vertices=len(v),faces=len(f),sourceSpan=span.tolist(),boundsMM=(np.ptp(v,axis=0)*1000).round(5).tolist())
    with (out/(key+'.raw')).open('wb') as file:
        header=json.dumps(meta,ensure_ascii=False).encode()
        file.write(struct.pack('<I',len(header)));file.write(header)
        file.write(v.astype('<f4').tobytes());file.write(f.astype('<u4').tobytes());file.write(ao.tobytes())
    (out/(key+'.json')).write_text(json.dumps(meta,ensure_ascii=False,indent=2))

if __name__=='__main__':
    source,out=map(Path,sys.argv[1:3]);out.mkdir(exist_ok=True)
    for info in json.loads(Path(__file__).with_name('museum.json').read_text()):
        key=str(info['id'])
        if sys.argv[3:] and key not in sys.argv[3:]:continue
        convert(info,source/(key+'.zip'),out)
