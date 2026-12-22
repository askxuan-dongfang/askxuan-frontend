import { watchShake } from '../../packages/casting/motion.ts'
import { playCue, setSound, soundEnabled, unlockSound } from '../../packages/casting/sound.ts'
import { label } from './labels.js'

// The moving slip is a decoration. The number is drawn exactly once in pages.js.
function jar() {
  const sticks = [-27,-19,-12,-6,0,6,12,19,27].map((angle, i) =>
    '<g transform="rotate(' + angle + ' 120 129) translate(0 ' + [11,3,14,6,-5,9,0,12,7][i] + ')">' +
    '<g class="' + (i === 4 ? 'oracle-lead' : 'oracle-reed') + '">' +
    '<rect x="115" y="30" width="10" height="112" rx="4" fill="url(#reed)" stroke="#82552d" stroke-width=".8"/>' +
    '<rect x="116" y="31" width="8" height="15" rx="3" fill="#ac3929"/>' +
    '<path d="M117 42h6m-6 7h6m-3 6v23" stroke="#efd18e"/></g></g>'
  ).join('')
  return `<svg class="oracle-jar" viewBox="0 0 240 200" aria-hidden="true">
    <defs>
      <linearGradient id="reed"><stop stop-color="#d19d59"/><stop offset=".4" stop-color="#ffe3a6"/><stop offset="1" stop-color="#cc8f46"/></linearGradient>
      <linearGradient id="lacquer"><stop stop-color="#621f18"/><stop offset=".18" stop-color="#a84127"/><stop offset=".5" stop-color="#c25332"/><stop offset=".83" stop-color="#92311f"/><stop offset="1" stop-color="#551b12"/></linearGradient>
    </defs>
    <circle cx="120" cy="100" r="86" fill="#ebdfc8" opacity=".53"/>
    <circle cx="120" cy="100" r="80" stroke="#b89b63" stroke-opacity=".48" fill="none"/>
    <g fill="none" stroke="#ae8142" stroke-linecap="round">
      <path d="M17 98h26a7 7 0 1 1-7 7h32m-48 6h23M175 87h35a6 6 0 1 0-6-6h-18m16 12h23"/>
      <path d="m67 38 3 5 5 3-5 3-3 5-3-5-5-3 5-3zm113 96 2 4 4 2-4 2-2 4-2-4-4-2 4-2z" fill="#ddbb76"/>
    </g>
    <ellipse cx="120" cy="185" rx="55" ry="6" fill="#76492c" opacity=".15"/>
    <g class="oracle-cup">
      <ellipse cx="120" cy="89" rx="43" ry="9" fill="#471f1b" stroke="#cc9652" stroke-width="3"/>
      ${sticks}
      <path d="M77 89q43 15 86 0l-5 88q-38 16-76 0Z" fill="url(#lacquer)" stroke="#622918" stroke-width="1.5"/>
      <path d="M78 94q42 15 84 0m-83 6q41 15 82 0m-79 69q38 15 76 0m-76 6q38 15 76 0" fill="none" stroke="#f1c779" stroke-width="2"/>
      <path d="M120 110l24 27-24 27-24-27z" fill="#843023" stroke="#edc47b"/>
      <path d="M120 116l18 21-18 21-18-21z" fill="none" stroke="#d99c51"/>
      <path d="M120 149q-12-13 0-24 12 11 0 24zm0 0q-13-3-14-14 10 2 14 14zm0 0q13-3 14-14-10 2-14 14z" fill="#f1ca81"/>
    </g>
  </svg>`
}

export function oracleControls() {
  return jar() + `<div class="oracle-choices">
    <button type="button" class="oracle-arm" aria-pressed="false">
      <svg aria-hidden="true" viewBox="0 0 24 24"><g transform="rotate(18 12 12)"><rect x="7" y="3" width="10" height="18" rx="2"/><path d="M11 18h2"/></g><path d="M4 6 2 11m18 7 2-5"/></svg>
      <span></span>
    </button>
    <button type="button" class="oracle-audio">
      <svg aria-hidden="true" viewBox="0 0 24 24"><path d="M11 4 5.5 9H2.8v6h2.7l5.5 5Z"/>
        <path class="audible" d="M15 8a6 6 0 0 1 0 8M18 5a10 10 0 0 1 0 14"/><path class="muted" d="m15 9 6 6m0-6-6 6"/></svg>
      <span></span>
    </button>
    </div><small class="oracle-status" role="status"></small>
    <div class="oracle-actions">
      <button type="button" class="oracle-blocks" data-act="blocks">只掷筊</button>
      <button type="button" class="primary oracle-cast">摇一支签</button>
    </div>`
}

export function mountOracle(root, local, complete) {
  const t = text => label(text, local.lang)
  const arm = root.querySelector('.oracle-arm')
  const sound = root.querySelector('.oracle-audio')
  const cast = root.querySelector('.oracle-cast')
  const hint = root.querySelector('.oracle-status')
  const status = {
    off:'',
    asking:'请允许访问运动传感器',
    waiting:'正在等待传感器',
    ready:'轻摇手机一次，抽出一支签',
    denied:'未获授权，请点按钮抽签',
    unavailable:'未检测到动作，请点按钮抽签',
  }
  let active = false
  let drawing = false
  let timer
  function renderSound() {
    sound.setAttribute('aria-pressed', String(soundEnabled()))
    sound.querySelector('span').textContent = t(soundEnabled() ? '音效开' : '音效关')
  }
  function render(state) {
    active = ['asking','waiting','ready'].includes(state)
    arm.setAttribute('aria-pressed', String(active))
    arm.querySelector('span').textContent = t(active ? '关闭摇一摇' : '开启摇一摇')
    hint.textContent = t(status[state])
  }
  const sensor = watchShake(() => draw(true), render)
  function draw(animate) {
    if (drawing || !root.isConnected || !root.closest('dialog')?.open) return
    drawing = true
    sensor.stop()
    const topic = cast.form.elements.topic.value
    for (const control of root.querySelectorAll('button,select,textarea')) control.disabled = true
    playCue('bamboo',local.volume / 100)
    const moving = animate && !local.still && !matchMedia('(prefers-reduced-motion: reduce)').matches
    root.classList.toggle('casting',moving)
    hint.textContent = t('正在出签')
    timer = setTimeout(() => {
      if (root.isConnected && root.closest('dialog')?.open) complete(topic,moving)
    },moving ? 480 : 0)
  }
  const question = root.querySelector('[name=question]')
  question.oninput = () => {
    question.style.height = 'auto'
    question.style.height = question.scrollHeight + 2 + 'px'
  }
  // Localized placeholders may wrap on small screens. Use the same sizing as an entered question.
  question.oninput()
  render('off')
  renderSound()
  arm.onclick = () => {
    if (active) sensor.stop()
    else {
      unlockSound()
      void sensor.start()
    }
  }
  sound.onclick = () => {
    setSound(!soundEnabled())
    renderSound()
  }
  cast.onclick = event => {
    unlockSound()
    draw(event.detail > 0)
  }
  return {
    draw,
    dispose() {
      clearTimeout(timer)
      sensor.stop()
    },
  }
}
