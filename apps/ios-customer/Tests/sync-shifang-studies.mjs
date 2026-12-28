// Run with Node 22+ after npm ci in web-garden. Read only the offline museum
// catalog and released hall LOD. The history collection is distinct from live halls.
import { readFileSync, writeFileSync } from 'node:fs'
import { deflateRawSync } from 'node:zlib'
import { historyVolumes } from '../../web-garden/history-volumes.js'
import { decodeSurface, countries, museumCredit, licenseURL } from '../../web-garden/bronze.js'

const garden = new URL('../../web-garden/', import.meta.url)
const bundle = new URL('../DongFangApp/Resources/', import.meta.url)
const descriptions = readFileSync(new URL('museum-view.js',garden),'utf8')
const labels = Object.fromEntries([...descriptions.matchAll(/^\s+(\d+): \['([^']+)', '([^']+)'\]/gm)].map(([,id,name,desc])=>[id,{name,desc}]))
const pieces = [], blocks = []
let offset = 0
for (const work of historyVolumes.flat()) {
  const { id, region, mm, era, metal, code, kr, url, modelURL, reference, modelTitle, approx, relief } = work
  const bytes = readFileSync(new URL('bronzes/' + id + '-hall.bin', garden))
  const geo = await decodeSurface(work,bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength))
  const {normal,position,finish,relief:shading} = geo.attributes
  const count = position.count, triangles = geo.index.array
  if (count >= 65536 || triangles.length%3 || triangles.some(index=>index>=count)) throw Error('Invalid geometry: '+id)
  // Compact the positions into three normalized 16-bit coordinates and the
  // normal into signed bytes. The original physical proportions are preserved.
  const block = Buffer.alloc(count*12 + triangles.byteLength)
  const scale = (mm || 1000) / 1000
  const across = work.key ? bytes.readUInt32LE(24)/1024 : 1
  const tint = metal === '金' ? [235,178,89] : [192,142,80]
  for (let i=0; i<count; i++) {
    const p=i*12
    for (let k=0;k<3;k++) {
      const unit=position.array[i*3+k]/scale
      const value=k===1 ? Math.round(unit*65535) : Math.round(unit*65535/across+32767)
      block.writeUInt16LE(value,p+k*2)
      block[p+6+k] = Math.max(0, Math.min(255, Math.round((work.key || ![767,768,1978].includes(id)
        ? finish.array[3*i+k] : tint[k]) * (0.74+0.26*shading.getX(i)))))
      block.writeInt8(Math.round(normal.getComponent(i,k)*127),p+9+k)
    }
  }
  Buffer.from(triangles.buffer,triangles.byteOffset,triangles.byteLength).copy(block,count*12)
  const zipped=deflateRawSync(block,{level:9})
  const license = region===2 ? 'KOGL Type 1' : work.license
  const creator = region===2 ? museumCredit : license==='study' ? '问玄·十方 · 历史造型习作' : work.credit || work.creator
  const licenseURLForEntry = region===2 ? licenseURL : license==='CC0-1.0' ? 'https://creativecommons.org/publicdomain/zero/1.0/'
    : license==='CC-BY-4.0' ? 'https://creativecommons.org/licenses/by/4.0/' : undefined
  if (!license || !creator || !url || !countries[region]) throw Error('Missing provenance: '+id)
  pieces.push({id,region:countries[region],name:labels[id]?.name || work.name,original:kr || modelTitle,
    era,metal,code,mm,approx,relief,desc:labels[id]?.desc || work.desc,creator,license,url,
    modelURL:reference || modelURL,licenseURL:licenseURLForEntry,
    measureNote:work.measureNote || (id===4358 ? '馆方英文页另列 83.2 厘米。' : undefined),
    count,indices:triangles.length,across,offset,length:zipped.length})
  blocks.push(zipped)
  offset+=zipped.length
  geo.dispose()
}
for (const [file,data] of [['ShifangStudies.json',Buffer.from(JSON.stringify(pieces,null,2)+'\n')],['ShifangStudies.mesh',Buffer.concat(blocks)]]) {
  const path=new URL(file,bundle)
  if (process.argv.includes('--check')) {
    if (!data.equals(readFileSync(path))) throw Error(file+' is not current')
  } else writeFileSync(path,data)
}
console.log('Historical collection:',countries.length,'regions,',pieces.length,'studies,',offset,'bytes')
