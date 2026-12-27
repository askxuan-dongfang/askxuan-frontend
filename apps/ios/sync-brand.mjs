import { mkdirSync, copyFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { join } from 'node:path'

const brand = fileURLToPath(new URL('../../packages/brand/assets',import.meta.url))
const resources = fileURLToPath(new URL('Resources/',import.meta.url))
const catalog = (path, contents={}) => {
  mkdirSync(path,{recursive:true})
  writeFileSync(join(path,'Contents.json'),JSON.stringify({...contents,info:{author:'xcode',version:1}},null,2)+'\n')
}
const dark = {appearances:[{appearance:'luminosity',value:'dark'}]}
for (const role of ['platform','temple']) {
  const root = join(resources,role+'.xcassets')
  catalog(root)
  for (const [folder,kind,extra] of [
    ['AppIcon.appiconset','icon',{platform:'ios',size:'1024x1024'}],
    ['Brand.imageset','logo',{scale:'3x'}],
  ]) {
    const dest = join(root,folder)
    const images = ['light','dark'].map(theme=>({
      idiom:'universal', ...extra, ...(theme==='dark'?dark:{}),
      filename:kind+'-'+role+'-'+theme+(kind==='icon'?'-1024':'')+'.png'
    }))
    if (kind === 'logo') {
      const name = role === 'platform' ? 'AskXuanAdmin' : 'AskXuanTemple'
      const mac = join(resources,'../../macos-admin/AskXuanAdmin',name+'.xcassets')
      catalog(mac)
      catalog(join(mac,folder),{images:images.map(image=>({...image,scale:'2x'}))})
      for (const {filename} of images) copyFileSync(join(brand,filename),join(mac,folder,filename))
    }
    catalog(dest,{images})
    for (const {filename} of images) copyFileSync(join(brand,filename),join(dest,filename))
  }
}
const common = join(resources,'Common.xcassets')
catalog(common)
for (const [name,day,night] of [['Paper','F8F6EF','151E20'],['Jade','216958','85D2BC'],['Ink','1B3935','F6EFDF']]) {
  catalog(join(common,name+'.colorset'),{colors:[day,night].map((hex,i) => ({
    idiom:'universal',...(i?dark:{}),
    color:{'color-space':'srgb',components:{red:'0x'+hex.slice(0,2),green:'0x'+hex.slice(2,4),blue:'0x'+hex.slice(4),alpha:'1.000'}}
  }))})
}
