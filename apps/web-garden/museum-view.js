import { display } from './directory.js'
import { regionalHalls } from './temples.js'
import { historyVolumes } from './history-volumes.js'
import { loadAltar, studio } from './altar-model.js'
import * as T from 'three'
import { countries, unitHeight, metalFor, getSurface, museumCredit, licenseURL } from './bronze.js'

const displaySize = (m, small = false) => {
  if (!m.mm) return '比例展示'
  const unit = m.mm >= 3000 ? 1000 : 10
  return (
    (m.approx ? '约 ' : '') +
    Number((m.mm / unit).toFixed(3)) +
    (small ? (unit === 10 ? ' cm' : ' m') : unit === 10 ? ' 厘米' : ' 米')
  )
}
const titleFor = (item) => objects[item.id]?.[0] || item.name
const objects = {
  4358: ['日月冠思惟像', '顺着垂落的衣带看向莲台。右腿搭在左膝上，指尖轻触面颊，身体微微前倾。'],
  1256: ['三山冠思惟像', '简洁的三峰宝冠下，双眼微垂。转到侧面，可以看清上身的前倾与膝前的衣褶。'],
  767: ['金制如来坐像', '绕到背面，观察舟形背光与透雕纹样。坐像与同组立像出土于庆州九黄洞。'],
  768: ['金制如来立像', '宽阔的镂空背光收束在头顶。衣摆在双足两侧展开，落在双层莲座上。'],
  1978: ['观音菩萨立像', '宝冠中央有一尊小小的化佛。留意手中的净瓶，以及从两侧垂落的帔帛。'],
  1255: ['观音菩萨坐像', '头戴高冠，端坐莲台。转向侧面，观察冠饰的层次和背后的发髻。'],
  1191: ['药师佛立像', '一手屈臂持药器，另一侧衣袖垂落。在侧光下看袈裟从肩到足的走向。'],
}
const icons = {
  close: 'M5 5l14 14M5 19L19 5',
  minus: 'M5 12h14',
  plus: 'M5 12h14M12 5v14',
  back: 'M10 6l-6 6 6 6M5 12h14',
  next: 'M14 6l6 6-6 6M19 12H5',
  home: 'M3 4v6h6M4 10a8 8 0 1 1 .65 6',
  list: 'M4 6h16M4 12h16M4 18h16',
  spin: 'M7 9L3 13l4 4M3 13c0-7 18-7 18 0 0 3-4 5-9 5M12 3v18',
}
function icon(name, label) {
  return (
    '<button type="button" data-op="' +
    name +
    '" aria-label="' +
    label +
    '" title="' +
    label +
    '"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="' +
    icons[name] +
    '"/></svg></button>'
  )
}
export function openMuseum(id = 4358, standalone = false, visit) {
  const devotional = typeof id === 'string'
  const areas = devotional ? regionalHalls : historyVolumes
  let region = areas.findIndex((area) => area.some((m) => m.id === id))
  if (region < 0) region = 0
  let catalog = areas[region]
  const modal = document.createElement('dialog')
  modal.id = 'bronzeView'
  modal.setAttribute('aria-label', devotional ? '各地殿堂' : '造像史册')
  modal.classList.toggle('devotional', devotional)
  modal.innerHTML = `<div class="bv-shell">
   <div class="bv-stage">
    <div class="bv-halo"></div>
    <div class="bv-head"><div><em>玄</em>问玄·十方<span></span>${devotional ? '各地殿堂' : '造像史册'}</div>${standalone ? '' : icon('close', devotional ? '返回礼佛' : '关闭史册')}</div>
    <div class="bv-index"></div>
    <div class="bv-status" role="status"></div>
    <div class="bv-scale"><i></i><span></span><i></i></div>
    <div class="bv-toolbar">${icon('minus', '缩小')}${icon('plus', '放大')}${icon('spin', '转到背面')}${icon('home', '恢复正面')}<button data-op="face">面部</button></div>
   </div>
   <section class="bv-panel">
    <div class="bv-areas" role="group" aria-label="选择地区">${(devotional && display.areas.length ? display.areas.map(a=>a.title) : countries).map((name, i) => '<button data-area="' + i + '">' + name + '</button>').join('')}</div>
    <div class="bv-overline"><span class="bv-number"></span><span class="bv-origin"></span></div>
    <div class="bv-row"><div><h1></h1><div class="bv-size"></div></div><div class="bv-arrows">${icon('back', '上一尊')}${icon('next', '下一尊')}</div></div>
    <p class="bv-intro"></p>${devotional && visit ? '<button class="bv-visit" data-op="visit">前往此殿</button>' : ''}
    <div class="bv-list"></div>
    <div class="bv-foot"><div class="bv-credit"></div><div class="bv-sources"><a target="_blank" rel="noreferrer" class="bv-link"></a><a target="_blank" rel="noreferrer" class="bv-mesh"></a><a target="_blank" rel="noreferrer" class="bv-rights"></a></div><div class="bv-notice"></div></div>
   </section>
  </div>`
  document.body.append(modal)
  modal.showModal()
  const $ = (s) => modal.querySelector(s)
  const stage = $('.bv-stage'),
    status = $('.bv-status')
  const scene = new T.Scene(),
    camera = new T.OrthographicCamera(-1, 1, 1, -1, 0.0005, 8)
  const canvas = document.createElement('canvas')
  canvas.setAttribute('aria-label', '立体造像，拖动旋转，双指缩放')
  canvas.tabIndex = 0
  const context = canvas.getContext('webgl2', { alpha: true, antialias: true })
  if (!context) {
    status.textContent = '设备不支持 WebGL 2，请在支持 3D 的浏览器中打开。'
    modal.querySelector('[data-op=close]')?.addEventListener('click', () => {
      modal.close()
      modal.remove()
    })
    return
  }
  const renderer = new T.WebGLRenderer({ canvas, context, antialias: true, alpha: true })
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2))
  stage.prepend(canvas)
  let selected = 0,
    object,
    angle = 0,
    pitch = 0.045,
    zoom = 1,
    focus = 0.5,
    shift = 0,
    request
  const points = new Map()
  let frame
  function draw() {
    if (object && frame == null) frame = requestAnimationFrame(paint)
  }
  function paint() {
    frame = undefined
    if (!object) return
    const width = stage.clientWidth,
      height = stage.clientHeight
    const aspect = width / height
    const unit = devotional ? object.geometry.boundingBox.max.y : unitHeight(catalog[selected])
    const bounds = object.geometry.boundingBox
    const ratio = (bounds.max.x - bounds.min.x) / unit
    const depth = (bounds.max.z - bounds.min.z) / unit
    const space = Math.max(0.94, Math.hypot(ratio, depth) * (devotional ? 1.095 : 1.22))
    const full = (unit * Math.max(1.31, space / aspect, 1 / Math.max(0.48, 1 - 133 / height))) / zoom
    const wide = full * aspect * 0.5
    Object.assign(camera, {
      left: -wide + shift * unit,
      right: wide + shift * unit,
      top: full / 2,
      bottom: -full / 2,
      near: unit * 0.001,
      far: unit * 10,
    })
    camera.position.set(
      Math.sin(angle) * Math.cos(pitch) * unit * 2.7,
      focus * unit + Math.sin(pitch) * unit * 2.7,
      Math.cos(angle) * Math.cos(pitch) * unit * 2.7,
    )
    camera.lookAt(0, focus * unit, 0)
    camera.updateProjectionMatrix()
    const ruler = $('.bv-scale')
    ruler.style.height = (height * unit) / full + 'px'
    ruler.hidden = !catalog[selected].mm || zoom > 1.1 || Math.abs(pitch) > 0.16
    stage.classList.toggle('bv-closeup', zoom > 1.8)
    renderer.render(scene, camera)
  }
  function resize() {
    renderer.setSize(stage.clientWidth, stage.clientHeight, false)
    draw()
  }
  const resizeObserver = new ResizeObserver(resize)
  resizeObserver.observe(stage)
  function clear() {
    if (!object) return
    scene.remove(object)
    object.geometry.dispose()
    if (!devotional) object.material.dispose()
    object = null
  }
  function normal() {
    angle = 0
    pitch = 0.035
    zoom = 1
    shift = 0
    focus = 0.5
    draw()
  }
  function adjust(value) {
    zoom = T.MathUtils.clamp(value, 1, 5.2)
    if (zoom === 1) {
      focus = 0.5
      shift = 0
    }
    draw()
  }
  async function show(next) {
    request?.abort()
    const controller = (request = new AbortController())
    selected = (next + catalog.length) % catalog.length
    const entry = catalog[selected],
      num = String(selected + 1).padStart(2, '0')
    clear()
    renderer.clear()
    delete canvas.dataset.sculpture
    delete canvas.dataset.edition
    delete canvas.dataset.exhibit
    status.textContent = '正在载入造像…'
    $('.bv-scale').hidden = true
    modal.classList.toggle('wide-recline', entry.study === 'reclining')
    $('.bv-number').textContent = num + ' / ' + String(catalog.length).padStart(2, '0')
    if (devotional) {
      $('.bv-index').textContent = entry.title
      $('.bv-origin').textContent = entry.tradition
      $('.bv-row h1').textContent = entry.name
      $('.bv-size').textContent = entry.title + ' · 虚拟祈福'
      $('.bv-intro').textContent = entry.note
      $('.bv-credit').textContent =
        '造像依据 · ' + entry.city + ' ' + entry.reference + ' · ' + (entry.image ? '照片参照' : '图式创作')
      $('.bv-link').hidden = !entry.source
      $('.bv-link').href = entry.source||''

      $('.bv-link').textContent = '殿堂资料 ↗'
      $('.bv-mesh').hidden = entry.referenceURL === entry.source
      $('.bv-mesh').href = entry.referenceURL||''
      $('.bv-mesh').textContent = '背景资料 ↗'
      $('.bv-rights').hidden = true
      $('.bv-notice').textContent = '问玄原创示意，未按实物测绘。'
    } else {
      $('.bv-index').textContent = entry.code
      $('.bv-origin').textContent = entry.era
      $('.bv-row h1').textContent = titleFor(entry)
      $('.bv-size').textContent = entry.metal + '　·　' + (entry.mm ? '通高 ' : '') + displaySize(entry)
      $('.bv-scale span').textContent = displaySize(entry, true)
      $('.bv-intro').textContent = objects[entry.id]?.[1] || entry.desc
      const korea = entry.region === 2,
        study = entry.license === 'study'
      $('.bv-credit').textContent = korea
        ? '三维数据 · ' + museumCredit
        : study
          ? '照片造型习作 · 问玄·十方'
          : '三维数据 · ' + (entry.credit || entry.creator)
      $('.bv-link').href = entry.url
      $('.bv-link').textContent = korea
        ? entry.kr + ' ↗'
        : study
          ? '参考资料 ↗'
          : entry.url === entry.modelURL
            ? '原模型 ↗'
            : '藏品资料 ↗'
      const extra = $('.bv-mesh')
      extra.hidden = !entry.reference && (!entry.modelURL || entry.url === entry.modelURL)
      extra.href = entry.reference || entry.modelURL || entry.url
      extra.textContent = study ? '照片资料 ↗' : '原模型 ↗'
      const rights = $('.bv-rights')
      rights.hidden = study
      rights.textContent = korea ? 'KOGL 第 1 类' : entry.license === 'CC0-1.0' ? 'CC0 1.0' : 'CC BY 4.0'
      rights.href = korea
        ? licenseURL
        : entry.license === 'CC0-1.0'
          ? 'https://creativecommons.org/publicdomain/zero/1.0/'
          : 'https://creativecommons.org/licenses/by/4.0/'
      $('.bv-notice').textContent = korea
        ? ([767, 768, 1978].includes(entry.id)
            ? '按馆方通高校准，金属颜色为数字重绘。'
            : '按馆方通高校准，材质取样自原模型。') + (entry.id === 4358 ? '馆方英文页另列 83.2 厘米。' : '')
        : entry.measureNote || '按馆藏通高校准，网页使用轻量网格与采样色。'
      if (!korea && !study && entry.license === 'CC-BY-4.0') $('.bv-notice').textContent += ' 已调整网格及颜色。'
    }
    if (!entry.mm) $('.bv-scale').hidden = true
    $('[data-op=face]').textContent = entry.relief ? '细节' : '面部'
    modal
      .querySelectorAll('[data-area]')
      .forEach((button, i) => button.setAttribute('aria-pressed', String(i === region)))
    const list = $('.bv-list')
    if (list.dataset.area !== String(region)) {
      list.dataset.area = region
      list.innerHTML = catalog
        .map(
          (piece, j) =>
            '<button type="button" data-idx="' +
            j +
            '"><span>' +
            String(j + 1).padStart(2, '0') +
            '</span>' +
            (devotional ? piece.title : titleFor(piece)) +
            '<small>' +
            (devotional ? piece.name : displaySize(piece, true)) +
            '</small></button>',
        )
        .join('')
    }
    modal.querySelectorAll('[data-idx]').forEach((e, j) => e.setAttribute('aria-pressed', String(j === selected)))
    const selectedRow = list.children[selected]
    if (selectedRow && list.clientHeight) {
      if (
        selectedRow.offsetTop < list.scrollTop ||
        selectedRow.offsetTop + selectedRow.offsetHeight > list.scrollTop + list.clientHeight
      )
        selectedRow.scrollIntoView({ block: 'nearest', behavior: 'instant' })
    }
    $('.bv-panel').scrollTop = 0
    if (devotional) {
      const sculpture = await loadAltar(entry.model ?? entry.study, 'detail', controller.signal)
      if (!sculpture) {if(!controller.signal.aborted)status.textContent='模型暂时不可用';return}
      object = sculpture
      scene.add(object)
      canvas.dataset.sculpture = entry.study
      canvas.dataset.edition = object.userData.edition || 'fallback'
      status.textContent = ''
      if (!object.userData.edition) $('.bv-notice').textContent = '当前为简化造像，点选殿名可重试。'
      normal()
      resize()
      return
    }
    const surface = await getSurface(entry, 'detail', controller.signal).catch(() => null)
    if (controller.signal.aborted) {
      surface?.dispose()
      return
    }
    if (!surface) {
      status.textContent = '加载失败，请点作品名重试。'
      return
    }
    object = new T.Mesh(surface, entry.sculpted ? studio.clone() : metalFor(entry))
    scene.add(object)
    canvas.dataset.exhibit = String(entry.id)
    status.textContent = ''
    normal()
    resize()
  }
  modal.addEventListener('click', (e) => {
    const btn = e.target.closest('button')
    if (!btn) return
    if (!object && ['face', 'spin', 'plus', 'minus', 'home'].includes(btn.dataset.op)) return
    if (btn.dataset.area !== undefined) {
      region = Number(btn.dataset.area)
      catalog = areas[region]
      show(0)
      return
    }
    if (btn.dataset.idx !== undefined) {
      show(Number(btn.dataset.idx))
      return
    }
    switch (btn.dataset.op) {
      case 'visit':
        if (!devotional || !visit) return
        modal.close()
        visit(catalog[selected])
        break
      case 'close':
        modal.close()
        break
      case 'back':
        show(selected - 1)
        break
      case 'next':
        show(selected + 1)
        break
      case 'home':
        normal()
        break
      case 'face':
        angle = 0
        pitch = 0.01
        const chosen = catalog[selected]
        if (devotional) {
          const face = object.userData.face
          shift = face.x
          focus = face.y
          zoom = face.zoom
          draw()
          break
        }
        shift = chosen.focusX ?? 0
        focus =
          chosen.focus ??
          { 767: 0.715, 768: 0.674, 1191: 0.87, 1978: 0.81, 4358: 0.815, 1256: 0.86, 1255: 0.735 }[
            catalog[selected].id
          ]
        zoom = chosen.relief ? 2.12 : 3.1
        draw()
        break
      case 'spin':
        angle += Math.PI
        shift = 0
        draw()
        break
      case 'plus':
        adjust(zoom * 1.34)
        break
      case 'minus':
        adjust(zoom / 1.34)
        break
    }
  })
  modal.addEventListener('keydown', (e) => {
    e.stopPropagation()
    if (e.key === 'Escape' && standalone) e.preventDefault()
    if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
      e.preventDefault()
      angle += e.key === 'ArrowLeft' ? 0.19 : -0.19
      draw()
    }
    if (e.key === '+' || e.key === '-') adjust(zoom * (e.key === '+' ? 1.14 : 1 / 1.14))
  })
  canvas.onwheel = (e) => {
    e.preventDefault()
    adjust(zoom * Math.exp(-e.deltaY * 0.0017))
  }
  const span = () => {
    const [a, b] = points.values()
    return Math.hypot(a.clientX - b.clientX, a.clientY - b.clientY)
  }
  canvas.onpointerdown = (e) => {
    canvas.setPointerCapture(e.pointerId)
    points.set(e.pointerId, e)
  }
  canvas.onpointermove = (e) => {
    const p = points.get(e.pointerId)
    if (!p) return
    const dist = points.size === 2 ? span() : 0
    points.set(e.pointerId, e)
    if (dist > 0) {
      adjust((zoom * span()) / dist)
      return
    }
    const dy = e.clientY - p.clientY
    angle -= (e.clientX - p.clientX) * 0.009
    if (zoom > 1.1 && (e.shiftKey || (devotional && e.pointerType === 'touch'))) {
      angle += (e.clientX - p.clientX) * 0.009
      shift -= (e.clientX - p.clientX) / stage.clientWidth / zoom
    }
    if (zoom > 1.1) focus = T.MathUtils.clamp(focus + ((dy / stage.clientHeight) * 1.31) / zoom, 0.025, 0.975)
    else pitch = T.MathUtils.clamp(pitch + dy * 0.005, -0.62, 0.62)
    draw()
  }
  canvas.onpointercancel = canvas.onpointerup = (e) => points.delete(e.pointerId)
  canvas.ondblclick = normal
  modal.oncancel = (e) => {
    if (standalone) e.preventDefault()
  }
  modal.onclose = () => {
    request.abort()
    if (frame != null) cancelAnimationFrame(frame)
    resizeObserver.disconnect()
    clear()
    renderer.dispose()
    renderer.forceContextLoss()
    modal.remove()
  }
  show(
    Math.max(
      0,
      catalog.findIndex((m) => m.id === id),
    ),
  )
}
