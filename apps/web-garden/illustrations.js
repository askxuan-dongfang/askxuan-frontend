import { regions, places, gardens } from './guide.js'

const palette = [
  ['#899eae', '#f3bf87', '#495d58', '#ad4936'],
  ['#715a78', '#f5cacf', '#464151', '#813947'],
  ['#7b9fb6', '#f4dcaa', '#266457', '#a94342'],
  ['#e58b68', '#ffd077', '#ac4925', '#753a24'],
  ['#54988a', '#ffdeb4', '#38655e', '#ac4536'],
  ['#a76677', '#f5c381', '#b15136', '#653342'],
  ['#516d85', '#f6d49a', '#384654', '#59616d'],
]
export function landscape(id) {
  const v = gardens[id],
    s = v.style
  const [sky, sun, roof, wall] = palette[s]
  let temple = ''
  const levels = [2, 1, 2, 3, 2, 5, 4][s]
  for (let i = 0; i < levels; i++) {
    const y = 51 - i * (s === 5 ? 6 : 10),
      w = (s === 5 ? 24 : 31) - i * (s === 5 ? 3 : 5)
    temple +=
      '<path fill="' + wall + '" d="M' + (92 - w * 0.68) + ' ' + y + 'h' + w * 1.36 + 'v10h-' + w * 1.36 + 'z"/>'
    temple +=
      '<path fill="' +
      roof +
      '" d="M' +
      (92 - w) +
      ' ' +
      y +
      'q' +
      w * 0.53 +
      ' ' +
      (s === 1 ? -6 : 2) +
      ' ' +
      w * 0.68 +
      ' -8h' +
      w * 0.64 +
      'q' +
      w * 0.34 +
      ' 8 ' +
      w * 0.68 +
      ' 8l-2 3H' +
      (94 - w) +
      'Z"/>'
    if (s === 5 || s === 6)
      temple += '<circle cx="92" cy="' + (y - 8) + '" r="' + w * 0.28 + '" fill="' + roof + '"/>'
  }
  return (
    '<svg class="land" viewBox="0 0 154 74" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><path fill="' +
    sky +
    '" d="M0 0H154V74H0z"/><circle cx="' +
    (40 + v.index * 36) +
    '" cy="26" r="16" fill="' +
    sun +
    '"/><path fill="' +
    roof +
    '" opacity=".39" d="M0 35 25 22 49 39 73 32 100 43 133 20 154 30V74H0Z"/><path fill="' +
    roof +
    '" opacity=".61" d="M0 49 20 43 66 55 116 48 154 29V74H0Z"/>' +
    temple +
    '<path stroke="' +
    sun +
    '" stroke-width="3" d="M81 55v9m7-9v9m8-9v9m7-9v9"/><path fill="' +
    roof +
    '" d="M0 55Q24 45 48 59T112 57L154 44V74H0Z"/><g fill="' +
    sun +
    '"><path d="M28 36q5-3 10 0l16 1q-10 2-36 0zM114 14h12l8 2h-28z"/><circle cx="63" cy="45" r="1.5"/><circle cx="118" cy="39" r="1.5"/></g></svg>'
  )
}
export function directory(site, occupancy, stamps) {
  return (
    '<div class="directory">' +
    regions
      .map(
        ([label, city], i) =>
          '<div class="terrace">' +
          landscape(i * 3) +
          '<h2>' +
          gardens[i * 3].country +
          '<small>' +
          city +
          '</small></h2><div>' +
          gardens
            .slice(i * 3, i * 3 + 3)
            .map((g, j) => {
              const id = i * 3 + j
              return (
                '<button data-act="site:' +
                id +
                '" ' +
                (id === site ? 'aria-current="true"' : '') +
                '>' +
                g.title +
                '<small>' +
                (id === site ? '在此' : occupancy[id] ? occupancy[id] + ' 人' : g.country + ' · ' + g.city) +
                '</small></button>'
              )
            })
            .join('') +
          '</div></div>',
      )
      .join('') +
    '</div>'
  )
}
export function wayfinder(region, me, seen) {
  const px = (x) => 188 + x * 9.41,
    py = (z) => 161 + z * 7.42
  const point = (p) => px(p.x) + ' ' + py(p.z)
  const nodes = places
    .filter((p) => !p.hidden)
    .map((p) => {
      const x = px(p.x),
        z = py(p.z)
      const color = seen.includes(p.id) ? '#f7aa69' : '#ebd3a0'
      let mark =
        p.id < 6
          ? '<path d="M-10 -1Q-5 -2 -2 -7H2Q5 -2 10 -1L7 1H-7Z M-6 2H6V8H-6Z"/><path fill="#28534b" d="M-1 3H1V8H-1Z"/>'
          : '<circle r="4.4" stroke="#61756d" stroke-width="1.65"/>'
      if (p.kind === 'pond')
        mark = '<ellipse rx="24" ry="13" fill="#47817e"/><path stroke="white" d="M-10 -1H6M-3 4h16"/>'
      return (
        '<g data-act="go:' +
        p.id +
        '" transform="translate(' +
        x +
        ' ' +
        z +
        ')" fill="' +
        color +
        '"><rect x="-21" y="-22" width="42" height="35" fill="transparent"/>' +
        mark +
        '<text y="' +
        (p.id === 5 ? 18 : -12) +
        '" text-anchor="middle">' +
        p.title +
        '</text></g>'
      )
    })
    .join('')
  return (
    '<svg id="mini" viewBox="0 0 376 332" aria-label="寺院游览地图"><rect width="376" height="332" fill="#253837"/><path d="M0 74 Q55 10 119 41T281 35L376 6V0H0ZM0 249Q42 231 93 287T201 311T376 264V340H0Z" fill="#294340"/><ellipse cx="188" cy="161" rx="171" ry="143" stroke="#ada17e" stroke-width="1.5" fill="none" stroke-dasharray="4 4"/><g fill="none" stroke="#697567" stroke-width="2.5" stroke-linecap="round"><path d="M' +
    [0, 1, 3, 11, 5, 12, 4, 2]
      .filter((i) => !places[i].hidden)
      .map((i) => point(places[i]))
      .join('L') +
    'Z"/>' +
    places
      .filter((p) => !p.hidden)
      .map((p) => '<path d="M188 161L' + point(p) + '"/>')
      .join('') +
    '</g>' +
    nodes +
    '<circle cx="' +
    px(me.x) +
    '" cy="' +
    py(me.z) +
    '" r="6" stroke="#fff" stroke-width="2.4" fill="#ff9862" pointer-events="none"/></svg>'
  )
}

// Draw a local souvenir from the current 3D fitting pose. No private profile fields are printed.
export function makePortrait(studio, site, count) {
  const g = gardens[site]
  const [sky, sun, roof, wall] = palette[g.style]
  const canvas = document.createElement('canvas')
  canvas.width = 960
  canvas.height = 1280
  const c = canvas.getContext('2d')
  const label = (text, x, y, font, color, align = 'left') => {
    c.font = font
    c.textAlign = align
    c.fillStyle = color
    c.fillText(text, x, y)
  }
  c.fillStyle = '#faf6e9'
  c.fillRect(0, 0, 960, 1280)
  c.strokeStyle = '#c3aa79'
  c.lineWidth = 2
  c.strokeRect(24, 24, 912, 1232)
  const grad = c.createLinearGradient(0, 90, 0, 995)
  grad.addColorStop(0, sky)
  grad.addColorStop(0.83, '#eee0be')
  c.save()
  c.beginPath()
  c.roundRect(53, 53, 854, 944, 13)
  c.clip()
  c.fillStyle = grad
  c.fillRect(53, 53, 854, 944)
  c.fillStyle = sun
  c.beginPath()
  c.arc(702, 275, 132, 0, Math.PI * 2)
  c.fill()
  for (let j = 0; j < 4; j++) {
    c.fillStyle = roof
    c.globalAlpha = 0.17 + j * 0.13
    c.beginPath()
    c.moveTo(44, 1040)
    for (let x = 44; x <= 925; x += 13) {
      const h = 505 + j * 126 + 105 * Math.sin(x * 0.008 + g.index * 0.7 + j * 1.7) + 16 * Math.cos(x * 0.032 + j)
      c.lineTo(x, h)
    }
    c.lineTo(930, 1040)
    c.fill()
  }
  c.globalAlpha = 1
  for (const side of [-1, 1]) {
    c.save()
    c.translate(480 + side * 308, 832)
    c.fillStyle = wall
    c.fillRect(-45, -96, 90, 97)
    for (let n = -1; n < 2; n++) {
      c.fillStyle = sun
      c.fillRect(-6 + 23 * n, -82, 12, 61)
    }
    for (let k = 0; k < [2, 1, 2, 3, 2, 5, 4][g.style]; k++) {
      const y = -93 - k * 35,
        r = 98 - k * 13
      c.fillStyle = roof
      c.beginPath()
      c.moveTo(-r, y)
      c.quadraticCurveTo(-r * 0.41, y + 7, 0, y - 56)
      c.quadraticCurveTo(r * 0.41, y + 7, r, y)
      c.lineTo(r - 13, y + 10)
      c.lineTo(-r + 13, y + 10)
      c.fill()
      c.fillStyle = sun
      c.fillRect(-r + 14, y + 8, r * 2 - 28, 3)
    }
    c.restore()
  }
  c.fillStyle = roof
  c.beginPath()
  c.ellipse(480, 990, 699, 163, 0, 0, Math.PI * 2)
  c.fill()
  for (let j = 0; j < 32; j++) {
    const x = 100 + ((j * 131) % 732),
      y = 125 + ((j * 161 + site * 28) % 656)
    if ((x > 250 && x < 686) || (x < 275 && y < 226) || (x > 691 && y < 159)) continue
    c.save()
    c.translate(x, y)
    c.rotate(j * 0.71)
    c.fillStyle = '#f9dc9c'
    c.beginPath()
    c.ellipse(0, 0, 3 + (j % 3), 8, 0, 0, Math.PI * 2)
    c.fill()
    c.restore()
  }
  c.strokeStyle = '#e2bf77'
  c.beginPath()
  c.ellipse(480, 871, 196, 38, 0, 0, Math.PI * 2)
  c.stroke()
  const { shot, eye, backdrop } = studio
  shot.render(backdrop, eye)
  c.drawImage(shot.domElement, 135, 222, 690, 712)
  label('云 岫', 94, 149, '600 48px "Songti SC",serif', '#fff8e3')
  label('山 间 游 记', 98, 189, '24px system-ui', '#fff9e7')
  label('NO. ' + String(site + 1).padStart(2, '0'), 857, 136, '25px monospace', '#fff8e3', 'right')
  c.restore()
  label(g.title, 76, 1104, '600 65px "Songti SC",serif', '#253f36')
  label(g.city + '   /   ' + g.theme, 79, 1175, '34px "Songti SC",serif', '#80542f')
  label('到访  ' + count + ' / 15  处', 873, 1103, '27px system-ui', '#294d41', 'right')
  label(
    new Date().toLocaleDateString('sv-SE', { timeZone: g.zone }),
    873,
    1171,
    '30px monospace',
    '#7d6a4a',
    'right',
  )
  return canvas.toDataURL('image/png')
}
