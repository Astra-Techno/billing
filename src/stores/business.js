import { defineStore } from 'pinia'
import { ref, computed } from 'vue'
import { item, task } from '../api/index'
import { useAuthStore } from './auth'

// Default features — core items always on, advanced off
const DEFAULT_FEATURES = {
  quotes: true,
  expenses: true,
  purchases: false,
  purchase_orders: false,
  delivery_challans: false,
  credit_notes: false,
  timesheets: false,
  gst_returns: true,
  reports: true,
  payroll: false,
}

// Dark mode only covers some screens so far (many pages, forms and printed
// bills still use light-only colours). Keep the switch hidden until every
// screen has dark styles, then set this to true.
export const DARK_MODE_READY = false

export const useBusinessStore = defineStore('business', () => {
  const logo     = ref('')
  const stateId  = ref(null)
  const features = ref({ ...DEFAULT_FEATURES })
  const darkModeReady = DARK_MODE_READY
  const darkMode = ref(darkModeReady && localStorage.getItem('darkMode') === 'true')
  const invoiceTemplate = ref(localStorage.getItem('invoiceTemplate') || 'classic')
  const invoicePaper = ref(localStorage.getItem('invoicePaper') || 'a4')

  function toggleDarkMode() {
    if (!darkModeReady) return
    darkMode.value = !darkMode.value
    localStorage.setItem('darkMode', darkMode.value)
    document.documentElement.classList.toggle('dark', darkMode.value)
  }

  function setInvoiceTemplate(t) {
    invoiceTemplate.value = t
    localStorage.setItem('invoiceTemplate', t)
  }

  function setInvoicePaper(paper) {
    invoicePaper.value = paper
    localStorage.setItem('invoicePaper', paper)
  }

  function initDarkMode() {
    // Also clears the half-dark look for anyone who turned it on earlier.
    document.documentElement.classList.toggle('dark', darkMode.value)
  }

  function setLogo(url) {
    logo.value = url || ''
  }

  function setStateId(id) {
    stateId.value = id ? parseInt(id) : null
  }

  function setFeatures(obj) {
    features.value = { ...DEFAULT_FEATURES, ...obj }
  }

  function isEnabled(key) {
    if (window.__BILLING_DESKTOP__) return true
    return features.value[key] !== false
  }

  let _loaded = false
  let _loading = null

  async function fetchBusiness(force = false) {
    try {
      const res = await item('Business')
      logo.value = res.data?.data?.logo || ''
      if (res.data?.data?.state_id) stateId.value = parseInt(res.data.data.state_id)
    } catch {}
  }

  async function loadFeatures(force = false) {
    try {
      const res = await task('Settings', 'get', {})
      const settings = res.data?.data || {}
      if (settings.features) {
        try {
          const parsed = JSON.parse(settings.features)
          features.value = { ...DEFAULT_FEATURES, ...parsed }
        } catch {}
      }
    } catch {}
  }

  async function ensureLoaded(force = false) {
    if (!useAuthStore().businessId) return
    if (_loaded && !force) return
    if (_loading && !force) return _loading
    _loading = Promise.all([fetchBusiness(force), loadFeatures(force)]).finally(() => {
      _loaded = true
      _loading = null
    })
    return _loading
  }

  async function saveFeatures() {
    try {
      await task('Settings', 'save', { settings: { features: JSON.stringify(features.value) } })
    } catch {}
  }

  return { logo, stateId, features, darkMode, darkModeReady, invoiceTemplate, invoicePaper, setLogo, setStateId, setFeatures, isEnabled, fetchBusiness, loadFeatures, ensureLoaded, saveFeatures, toggleDarkMode, initDarkMode, setInvoiceTemplate, setInvoicePaper }
})
