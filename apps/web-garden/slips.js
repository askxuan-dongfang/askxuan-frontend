// Daily slips contain only published text. Personal notes are never sent in a URL.
import { lines } from './guide.js'

export function slipAction(index, places) {
  const [, , target] = lines[index]
  if (target === 3) return 'book'
  if (target === 4) return 'memory'
  if (target === 5) return 'meditate'
  if (target === 13 && index === 16) return 'gardens'
  return 'go:' + (places[target]?.hidden ? 0 : target)
}

export function drawSlipCard(index, locationName) {
  const canvas = document.createElement('canvas')
  canvas.width = 960
  canvas.height = 1240
  const ctx = canvas.getContext('2d')
  const wash = ctx.createLinearGradient(0, 0, 790, 1240)
  wash.addColorStop(0, '#193e39')
  wash.addColorStop(1, '#101f26')
  ctx.fillStyle = wash
  ctx.fillRect(0, 0, 960, 1240)
  ctx.strokeStyle = '#b79d64'
  ctx.lineWidth = 2
  ctx.strokeRect(50, 50, 860, 1140)
  ctx.strokeStyle = '#baa66e66'
  ctx.strokeRect(64, 64, 832, 1112)
  ctx.fillStyle = '#f9dda5'
  ctx.textAlign = 'center'
  ctx.font = '500 32px serif'
  ctx.fillText('问 玄 东 方     ·     每 日 一 签', 480, 152)
  ctx.save()
  ctx.translate(480, 540)
  const halo = ctx.createRadialGradient(0, -66, 2, 0, -75, 300)
  halo.addColorStop(0, '#ffa6326b')
  halo.addColorStop(1, '#d7892900')
  ctx.fillStyle = halo
  ctx.fillRect(-300, -374, 600, 600)
  ctx.strokeStyle = '#ecca8d80'
  for (const r of [186, 196]) {
    ctx.beginPath()
    ctx.arc(0, -88, r, 0, 2 * Math.PI)
    ctx.stroke()
  }
  for (const m of [-4, 4, -3, 3, -2, 2, -1, 1, 0]) {
    ctx.save()
    ctx.rotate(m * 0.335)
    const length = 216 - Math.abs(m) * 6
    ctx.beginPath()
    ctx.moveTo(0, 0)
    ctx.bezierCurveTo(-86, -64, -38, -142, 0, -length)
    ctx.bezierCurveTo(38, -142, 86, -64, 0, 0)
    const leaf = ctx.createLinearGradient(0, 0, 0, -length)
    leaf.addColorStop(0, '#305554')
    leaf.addColorStop(1, m === 0 ? '#faebc5' : '#9b8153')
    ctx.fillStyle = leaf
    ctx.fill()
    ctx.strokeStyle = '#edcf8b'
    ctx.stroke()
    ctx.beginPath()
    ctx.moveTo(0, -5)
    ctx.lineTo(0, -length + 12)
    ctx.stroke()
    ctx.restore()
  }
  ctx.restore()
  const phrases = lines[index][0].replace(/[。！]$/, '').split(/[，、]/)
  ctx.font = '500 58px serif'
  ctx.fillStyle = '#f8eed3'
  for (const [i, s] of phrases.entries()) ctx.fillText(s, 480, 733 + (i - (phrases.length - 1) / 2) * 90, 755)
  ctx.font = '34px serif'
  ctx.fillStyle = '#dcc9a4'
  ctx.fillText(lines[index][1], 480, 948, 755)
  ctx.fillStyle = '#e4bb73'
  ctx.fillRect(437, 1028, 86, 2)
  ctx.fillText(locationName, 480, 1104)
  return canvas
}
