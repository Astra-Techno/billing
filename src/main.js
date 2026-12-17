import { createApp } from 'vue'
import { createPinia } from 'pinia'
import router from './router'
import App from './App.vue'
import './style.css'
import { installChunkReloadHandlers } from './utils/chunkReload'

installChunkReloadHandlers()

// The URL fragment is not sent to the Main PC. Keep this short-lived counter
// session only in the current app window, then remove it from the address.
if (window.location.hash.startsWith('#device=')) {
  const counterParams = new URLSearchParams(window.location.hash.slice(1))
  const device = counterParams.get('device')
  const session = counterParams.get('session')
  if (device && session) {
    sessionStorage.setItem('ai_billing_device_id', device)
    sessionStorage.setItem('ai_billing_device_session', session)
    history.replaceState(null, '', window.location.pathname + window.location.search)
  }
}

const app = createApp(App)
app.config.globalProperties.window = window
app.use(createPinia())
app.use(router)
// A public page served as pre-rendered HTML (see scripts/prerender.mjs) keeps
// showing that HTML until its route is ready, so mounting swaps it for the
// same page with no blank flash.
const root = document.getElementById('app')
if (root?.dataset.prerendered) router.isReady().catch(() => {}).finally(() => app.mount('#app'))
else app.mount('#app')

// Android WebView LTR fix — only run in WebView (CSS handles desktop)
;(function enforceLtrInputs() {
  const isWebView = document.documentElement.classList.contains('wv-android')
  if (!isWebView) return

  function applyLtr(el, force) {
    if (!el || !el.tagName) return
    const tag = el.tagName
    if (tag !== 'INPUT' && tag !== 'TEXTAREA' && tag !== 'SELECT') return
    if (!force &&
        el.getAttribute('dir') === 'ltr' &&
        el.style.getPropertyValue('unicode-bidi') === 'plaintext') return
    el.setAttribute('dir', 'ltr')
    el.setAttribute('lang', 'en')
    if (tag === 'INPUT') {
      const t = (el.getAttribute('type') || 'text').toLowerCase()
      if (t === 'email' || t === 'tel' || t === 'number' || t === 'password' || t === 'text') {
        el.setAttribute('inputmode', t === 'tel' ? 'tel' : t === 'email' ? 'email' : t === 'number' ? 'numeric' : 'text')
      }
    }
    el.style.setProperty('direction', 'ltr', 'important')
    el.style.setProperty('unicode-bidi', 'plaintext', 'important')
    el.style.setProperty('text-align', 'left', 'important')
    el.style.setProperty('writing-mode', 'horizontal-tb', 'important')
  }

  document.documentElement.setAttribute('dir', 'ltr')
  document.documentElement.setAttribute('lang', 'en')

  document.addEventListener('focusin', e => applyLtr(e.target, true), true)
  document.addEventListener('touchstart', e => {
    const el = e.target
    if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.tagName === 'SELECT')) {
      applyLtr(el, true)
    }
  }, { capture: true, passive: true })
})()
