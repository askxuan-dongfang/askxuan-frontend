"""Transfer the UV colour samples from the Blender studies to the two web mesh levels."""
import json,struct,sys
from pathlib import Path
import numpy as np
from unpack import relief

target=Path(sys.argv[1])
for f in target.glob('*.surface.npz'):
    key=f.name.split('.')[0]
    meta=json.loads((target/(key+'.json')).read_text())
    data=np.load(f)
    v=data['xyz'].astype('f4')
    idx=data['triangles'].astype('u4')
    rgb=np.clip(data['rgb']*255+.5,0,255).astype('u1')
    ao=relief(v,idx)
    meta.update(vertices=len(v),faces=len(idx),pigment=True)
    header=json.dumps(meta,ensure_ascii=False).encode()
    with (target/(key+'.paint')).open('wb') as stream:
        stream.write(struct.pack('<I',len(header)));stream.write(header)
        stream.write(v.tobytes());stream.write(idx.tobytes());stream.write(ao.tobytes());stream.write(rgb.tobytes())
