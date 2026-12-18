import * as T from 'three'

// Geometry stays flat along the walking surface. The inlay and the individual joints share one texture.
export function stoneWalk(root, steps, night, style) {
  const canvas = document.createElement('canvas')
  canvas.width = 512
  canvas.height = 2048
  const ctx = canvas.getContext('2d')
  const stoneTypes = [
    ['#ccc8be', '#c9c5bd', '#d4d0c7', '#d0ccc2'],
    ['#ccc7bb', '#ddd8ca', '#d2c9bd', '#cfc7c0'],
    ['#bebfc1', '#c6c8c8', '#cccbc9', '#d0d2d3'],
    ['#dad4cc', '#d7d3cb', '#e3dbd5', '#dfd9d1'],
    ['#c9b197', '#c9b8ac', '#d3c3ac', '#dcc3b2'],
    ['#c78767', '#d69876', '#db9d7e', '#ce8866'],
    ['#848992', '#818490', '#878b90', '#838387'],
  ]
  const colors = night ? ['#a6a4b5', '#b0aeba', '#a7a4b4', '#b7b3bf'] : stoneTypes[style]
  ctx.fillStyle = '#918d83'
  ctx.fillRect(0, 0, 512, 2048)
  for (let row = 0; row < 16; row++) {
    for (let col = 0; col < 2; col++) {
      const x = 42 + 214 * col,
        y = 128 * row
      ctx.fillStyle = colors[(row * 3 + col + Math.floor(row / 3)) % 4]
      ctx.fillRect(x + 1, y + 1, 212, 126)
      ctx.fillStyle = '#fffef541'
      ctx.fillRect(x + 2, y + 1, 209, 2)
      ctx.fillStyle = '#4c4e5517'
      ctx.fillRect(x + 1, y + 124, 211, 3)
    }
    for (const x of [0, 470]) {
      ctx.fillStyle = ['#8f9089', '#896450', '#557771', '#ac8652', '#884c3a', '#884c36', '#545c65'][style]
      ctx.fillRect(x, row * 128, 42, 126)
      ctx.fillStyle = '#d8c8a3'
      ctx.fillRect(x + 9, row * 128, 2, 127)
      ctx.fillRect(x + 31, row * 128, 2, 127)
      ctx.save()
      ctx.translate(x + 21, row * 128 + 64)
      ctx.rotate(Math.PI / 4)
      ctx.fillRect(-5, -5, 10, 10)
      ctx.restore()
    }
  }
  ctx.translate(256, ((-2 - steps) * 2048) / 19.2)
  for (const r of [148, 140, 111]) {
    ctx.beginPath()
    ctx.arc(0, 0, r, 0, 2 * Math.PI)
    if (r === 148) {
      ctx.fillStyle = colors[0]
      ctx.fill()
    }
    ctx.lineWidth = r === 140 ? 2.5 : 4
    ctx.strokeStyle = style === 6 ? '#cfc5a6' : '#968573'
    ctx.stroke()
  }
  for (let i = 0; i < 16; i++) {
    ctx.rotate(Math.PI / 8)
    ctx.beginPath()
    ctx.moveTo(0, -100)
    ctx.quadraticCurveTo(21, -72, 0, -23)
    ctx.quadraticCurveTo(-21, -72, 0, -100)
    ctx.fillStyle =
      i % 2 ? ['#b2a489', '#ac8d76', '#729085', '#bb9659', '#bd7e5f', '#9a4f34', '#d4aa6f'][style] : '#e3dac6'
    ctx.fill()
    ctx.beginPath()
    ctx.arc(0, -125, 3, 0, 2 * Math.PI)
    ctx.fillStyle = '#8a8274'
    ctx.fill()
  }
  const map = new T.CanvasTexture(canvas)
  map.colorSpace = T.SRGBColorSpace
  map.anisotropy = 4
  const stone = new T.Mesh(new T.PlaneGeometry(4.8, 19.2), new T.MeshStandardMaterial({ map, roughness: 0.96 }))
  stone.receiveShadow = true
  stone.rotation.x = -Math.PI / 2
  stone.position.set(0, 0.008, steps + 9.6)
  root.add(stone)
}

export function sanctuaryLight(hall) {
  const canvas = document.createElement('canvas')
  canvas.width = canvas.height = 384
  const c = canvas.getContext('2d')
  c.translate(192, 192)
  const field = c.createRadialGradient(0, -18, 6, 0, -18, 208)
  field.addColorStop(0, '#f6a655')
  field.addColorStop(0.38, '#a85429')
  field.addColorStop(0.78, '#633123')
  field.addColorStop(1, '#562422')
  c.fillStyle = field
  c.fillRect(-192, -192, 384, 384)
  c.strokeStyle = '#ffce78aa'
  for (const r of [110, 119, 164, 172]) {
    c.lineWidth = r === 164 ? 3 : 1.7
    c.beginPath()
    c.arc(0, 0, r, 0, Math.PI * 2)
    c.stroke()
  }
  for (let j = 0; j < 32; j++) {
    c.rotate(Math.PI / 16)
    c.beginPath()
    c.moveTo(0, -158)
    c.quadraticCurveTo(21, -133, 0, -119)
    c.quadraticCurveTo(-21, -133, 0, -158)
    c.fillStyle = j % 2 ? '#ffc76849' : '#ffe39573'
    c.fill()
    c.beginPath()
    c.arc(0, -139, 2, 0, Math.PI * 2)
    c.fillStyle = '#fff0ad'
    c.fill()
  }
  const map = new T.CanvasTexture(canvas)
  map.colorSpace = T.SRGBColorSpace
  const panel = new T.Mesh(new T.PlaneGeometry(2.64, 2.58), new T.MeshBasicMaterial({ map }))
  panel.position.set(0, 2.417, -1.5)
  hall.add(panel)
}
