<script setup>
import { ref, onMounted, watch } from 'vue'
import api, { task, all, item, list } from '../../api'
import { canUseWebSerial, sendWebSerial, testReceiptBytes } from '../../utils/thermalSerial'
import HelpIcon from '../../components/HelpIcon.vue'
import { useBusinessStore } from '../../stores/business'
import { useAuthStore } from '../../stores/auth'
import { useRole, PAGE_PERMISSIONS, ACTION_MODULES, ACTIONS } from '../../composables/useRole'
import { useTour } from '../../composables/useTour'

const { startTour, isTourSeen } = useTour('settings', [
  { target: '[data-tour="settings-tabs"]', title: 'Settings Tabs', text: 'Navigate between Business profile, Features, GST, Bank details, and more.' },
  { target: '[data-tour="settings-business"]', title: 'Business Info', text: 'Set your business name, address, and contact details shown on invoices.' },
  { target: '[data-tour="settings-features"]', title: 'Feature Toggles', text: 'Enable or disable modules like Expenses, Quotes, Payroll, and Reports.' },
])

const bizStore  = useBusinessStore()
const authStore = useAuthStore()
const { can }   = useRole()
const desktopMode = !!window.__BILLING_DESKTOP__

// Stock settings
const stockMode = ref('none')
const stockAdvanced = ref(false)
const stockSaving = ref(false)
async function loadStockSettings() {
  try {
    const res = await task('Inventory', 'overview', {})
    stockMode.value = res.data?.data?.settings?.inventory_mode || 'none'
    stockAdvanced.value = !!+(res.data?.data?.settings?.inventory_advanced || 0)
  } catch {}
}
async function saveStockSettings() {
  stockSaving.value = true
  try {
    await task('Inventory', 'saveSettings', { mode: stockMode.value, advanced: stockAdvanced.value })
    flash('Stock settings saved.')
  } catch (e) { error.value = e.response?.data?.message || 'Could not save stock settings.' }
  stockSaving.value = false
}
const webSerialAvailable = !desktopMode && canUseWebSerial()
const printerTestBusy = ref(false)
const printerTestMessage = ref('')
const printerTestError = ref('')

async function testThermalPrinter() {
  if (printerTestBusy.value) return
  printerTestBusy.value = true
  printerTestMessage.value = ''
  printerTestError.value = ''
  try {
    if (desktopMode) await api.post('desktop/thermal-test', {})
    else await sendWebSerial(testReceiptBytes())
    printerTestMessage.value = 'Test receipt sent to SC588.'
  } catch (error) {
    printerTestError.value = error.name === 'NotFoundError' ? 'No printer selected.' : (error.response?.data?.message || error.message || 'Printer test failed.')
  } finally {
    printerTestBusy.value = false
  }
}

const saving   = ref(false)
const loading  = ref(true)
const success  = ref('')
const error    = ref('')
const activeTab = ref('business')
const states   = ref([])

const tabs = [
  { key: 'business',  label: 'My Business',  icon: 'M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4' },
  { key: 'features',  label: 'Features',     icon: 'M4 6a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2V6zm10 0a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2V6zM4 16a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2H6a2 2 0 01-2-2v-2zm10 0a2 2 0 012-2h2a2 2 0 012 2v2a2 2 0 01-2 2h-2a2 2 0 01-2-2v-2z' },
  { key: 'gst',       label: 'GST Details',  icon: 'M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z' },
  { key: 'bank',      label: 'Payment Info', icon: 'M3 10h18M7 15h1m4 0h1m-7 4h12a3 3 0 003-3V8a3 3 0 00-3-3H6a3 3 0 00-3 3v8a3 3 0 003 3z' },
  { key: 'invoice',   label: 'Invoice settings',icon: 'M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z M15 12a3 3 0 11-6 0 3 3 0 016 0z' },
  { key: 'tax_rates', label: 'Tax Rates',    icon: 'M9 7h6m0 10v-3m-3 3h.01M9 17h.01M9 14h.01M12 14h.01M15 11h.01M12 11h.01M9 11h.01M7 21h10a2 2 0 002-2V5a2 2 0 00-2-2H7a2 2 0 00-2 2v14a2 2 0 002 2z' },
  ...(can('team') ? [{ key: 'team', label: 'Team', icon: 'M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0z' }] : []),
  { key: 'profile',   label: 'My Profile',   icon: 'M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z' },
  { key: 'password',  label: 'Password',     icon: 'M12 15v2m-6 4h12a2 2 0 002-2v-6a2 2 0 00-2-2H6a2 2 0 00-2 2v6a2 2 0 002 2zm10-10V7a4 4 0 00-8 0v4h8z' },
]

// Features toggles
const featureToggles = [
  { key: 'quotes',           label: 'Quotes / Estimates',  desc: 'Send price estimates to clients before creating invoices' },
  { key: 'expenses',         label: 'Expense Tracking',    desc: 'Record and categorize your business expenses' },
  { key: 'purchases',        label: 'Purchase Bills',      desc: 'Record supplier bills, post stock inward, and track payments' },
  { key: 'purchase_orders',  label: 'Purchase Orders',     desc: 'Create orders for your suppliers when buying goods' },
  { key: 'delivery_challans',label: 'Delivery Challans',   desc: 'Track goods shipped to clients with delivery proof' },
  { key: 'credit_notes',     label: 'Credit notes',desc: 'Issue refunds or additional charges against invoices' },
  { key: 'timesheets',       label: 'Timesheets',          desc: 'Log billable hours and track time spent on projects' },
  { key: 'gst_returns',      label: 'GST Returns',         desc: 'View GST filing summaries (GSTR-1, HSN, etc.)' },
  { key: 'reports',          label: 'Reports & Analytics',  desc: 'Revenue, ageing, P&L, and payment collection reports' },
  { key: 'payroll',          label: 'Payroll',              desc: 'Track staff salaries and generate monthly payslips' },
]

async function saveFeatures() {
  saving.value = true
  await bizStore.saveFeatures()
  saving.value = false
  flash('Features updated. Sidebar will refresh.')
}

// Team
const teamMembers   = ref([])
const teamLoading   = ref(false)
const teamError     = ref('')
const staffForm     = ref({ name: '', email: '', password: '', role: 'staff', permissions: [] })
const staffModal    = ref(false)
const creatingStaff = ref(false)
const roleChanging  = ref(null)
const removing      = ref(null)
const removeTarget  = ref(null)
const permEditTarget = ref(null)  // member being edited
const permEditPerms  = ref([])    // working copy of permissions
const permEditLocations = ref([]) // working copy of location_ids
const permSaving     = ref(false)
const allLocations   = ref([])    // all shops/godowns for this business

const ROLE_LABELS = { owner: 'Owner', admin: 'Admin', accountant: 'Accountant', staff: 'Staff' }
const ROLE_COLORS = {
  owner:       'bg-violet-100 text-violet-700',
  admin:       'bg-blue-100 text-blue-700',
  accountant:  'bg-amber-100 text-amber-700',
  staff:       'bg-gray-100 text-gray-600',
}

async function loadTeam() {
  teamLoading.value = true
  teamError.value   = ''
  try {
    const res = await task('Staff', 'list', {})
    teamMembers.value = res.data?.data?.members || []
  } catch (e) {
    teamError.value = e.response?.data?.message || 'Failed to load team.'
  }
  teamLoading.value = false
}

function onRoleChange() {
  if (staffForm.value.role === 'admin') {
    staffForm.value.permissions = []
  }
}

function openStaffModal() {
  staffForm.value = { name: '', email: '', password: '', role: 'staff', permissions: ['dashboard', 'invoices'] }
  teamError.value = ''
  staffModal.value = true
}

async function openPermEditor(member) {
  permEditTarget.value = member
  permEditPerms.value  = [...(member.permissions || [])]
  permEditLocations.value = [...(member.location_ids || [])]
  teamError.value = ''
  if (!allLocations.value.length) {
    try {
      const res = await task('Inventory', 'overview', {})
      allLocations.value = (res.data?.data?.locations || []).filter(l => l.active)
    } catch {}
  }
}

async function savePermissions() {
  if (!permEditTarget.value) return
  permSaving.value = true
  teamError.value = ''
  try {
    await task('Staff', 'updateRole', {
      user_id:      permEditTarget.value.id,
      role:         permEditTarget.value.role,
      permissions:  permEditPerms.value,
      location_ids: permEditLocations.value.length ? permEditLocations.value : null,
    })
    permEditTarget.value = null
    await loadTeam()
  } catch (e) {
    teamError.value = e.response?.data?.message || 'Failed to save permissions.'
  }
  permSaving.value = false
}

function togglePerm(arr, key) {
  const idx = arr.indexOf(key)
  if (idx >= 0) {
    arr.splice(idx, 1)
    // If unchecking a view perm, also remove its action perms
    if (!key.includes('.')) {
      const prefix = key + '.'
      for (let i = arr.length - 1; i >= 0; i--) {
        if (arr[i].startsWith(prefix)) arr.splice(i, 1)
      }
    }
  } else {
    arr.push(key)
    // If checking an action perm, auto-check view perm
    if (key.includes('.')) {
      const base = key.split('.')[0]
      if (!arr.includes(base)) arr.push(base)
    }
  }
}

function hasAction(module) {
  return ACTION_MODULES.includes(module)
}

async function createStaff() {
  if (!staffForm.value.name || !staffForm.value.email || !staffForm.value.password) return
  creatingStaff.value = true
  teamError.value = ''
  try {
    await task('Staff', 'create', staffForm.value)
    staffModal.value = false
    await loadTeam()
  } catch (e) {
    teamError.value = e.response?.data?.message || 'Failed to create staff account.'
  }
  creatingStaff.value = false
}

async function changeRole(member, newRole) {
  roleChanging.value = member.id
  try {
    const perms = newRole === 'admin' ? [] : (member.permissions || [])
    await task('Staff', 'updateRole', { user_id: member.id, role: newRole, permissions: perms })
    await loadTeam()
  } catch (e) {
    teamError.value = e.response?.data?.message || 'Failed to update role.'
  }
  roleChanging.value = null
}

async function confirmRemove() {
  removing.value = removeTarget.value
  try {
    await task('Staff', 'remove', { user_id: removeTarget.value })
    await loadTeam()
  } catch (e) {
    teamError.value = e.response?.data?.message || 'Failed to remove member.'
  }
  removing.value   = null
  removeTarget.value = null
}

const businessForm = ref({
  name: '', business_type: 'proprietorship', mobile: '', email: '', website: '',
  address_line1: '', address_line2: '', city: '', state_id: '', pincode: '',
})

const gstForm = ref({
  gstin: '', pan: '', cin: '',
})

// EWB credentials
const ewbForm           = ref({ ewb_username: '', ewb_password: '' })
const ewbPasswordSaved  = ref(false)
const ewbSaving         = ref(false)
const ewbSuccess        = ref('')
const ewbError          = ref('')
const ewbPasswordVisible = ref(false)

async function saveEwb() {
  ewbError.value   = ''
  ewbSuccess.value = ''
  ewbSaving.value  = true
  try {
    await task('Business', 'updateEwb', ewbForm.value)
    ewbPasswordSaved.value = ewbForm.value.ewb_username ? (ewbPasswordSaved.value || !!ewbForm.value.ewb_password) : false
    ewbForm.value.ewb_password = ''
    ewbSuccess.value = 'E-way Bill credentials saved.'
    setTimeout(() => { ewbSuccess.value = '' }, 3000)
  } catch (e) {
    ewbError.value = e.response?.data?.message || 'Failed to save.'
  } finally { ewbSaving.value = false }
}

const bankForm = ref({
  bank_name: '', bank_account_no: '', bank_ifsc: '', bank_account_name: '', upi_id: '',
})

// UPI QR image
const upiQrCurrent    = ref('')
const upiQrPreview    = ref('')
const upiQrUploading  = ref(false)
const upiQrFileInput  = ref(null)
const upiQrGenerated  = ref('')  // auto-generated from UPI ID via qrcode lib

function pickUpiQr() { upiQrFileInput.value?.click() }

async function onUpiQrFile(e) {
  const file = e.target.files?.[0]
  if (!file) return
  if (file.size > 2 * 1024 * 1024) { error.value = 'QR image must be under 2 MB.'; return }
  const reader = new FileReader()
  reader.onload = async (ev) => {
    upiQrPreview.value  = ev.target.result
    upiQrUploading.value = true
    try {
      const res = await task('Business', 'uploadUpiQr', { qr_image: ev.target.result })
      upiQrCurrent.value = res.data?.data?.upi_qr_image || ev.target.result
      upiQrPreview.value = ''
      flash('UPI QR image saved.')
    } catch (err) {
      error.value        = err.response?.data?.message || 'Upload failed.'
      upiQrPreview.value = ''
    }
    upiQrUploading.value = false
  }
  reader.readAsDataURL(file)
}

async function removeUpiQr() {
  upiQrUploading.value = true
  try {
    await task('Business', 'removeUpiQr', {})
    upiQrCurrent.value = ''
    flash('UPI QR image removed.')
  } catch {}
  upiQrUploading.value = false
}

async function genUpiQr() {
  const id = bankForm.value.upi_id?.trim()
  if (!id) { upiQrGenerated.value = ''; return }
  try {
    const QRCode = (await import('qrcode')).default
    const upiStr = `upi://pay?pa=${encodeURIComponent(id)}&cu=INR`
    upiQrGenerated.value = await QRCode.toDataURL(upiStr, { width: 120, margin: 1 })
  } catch { upiQrGenerated.value = '' }
}

const invoiceForm = ref({
  invoice_prefix: 'INV', quote_prefix: 'QTE', draft_invoice_number_enabled: false, invoice_notes: '', invoice_terms: '',
})
// Print column visibility — all ON by default
const printColumns = ref({
  serial: true, hsn: true, qty: true, unit: true, rate: true, discount: true, taxable: true, amount: true,
})
const printColumnLabels = {
  serial: '#', hsn: 'HSN / SAC', qty: 'Quantity', unit: 'Unit', rate: 'Rate', discount: 'Discount %', taxable: 'Taxable', amount: 'Amount',
}
const printColSaving = ref(false)
async function savePrintColumns() {
  printColSaving.value = true
  try {
    await task('Settings', 'save', { settings: { print_columns: printColumns.value } })
    flash('Print column settings saved.')
  } catch (e) { error.value = e.response?.data?.message || 'Could not save print settings.' }
  printColSaving.value = false
}

// Template style customization
const tplStyleDefaults = {
  classic:     { primary_color: '#1e3a5f', font: 'sans', logo_size: 56, show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true },
  modern:      { primary_color: '#1a5fd4', font: 'sans', logo_size: 48, show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true },
  minimal:     { primary_color: '#111827', font: 'serif', logo_size: 40, show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true },
  traditional: { primary_color: '#000000', font: 'sans', logo_size: 64, show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true },
}
const tplStyle = ref({})
const tplEditTarget = ref(null) // which template is being edited
const tplStyleSaving = ref(false)
const FONT_OPTIONS = [
  { id: 'sans', label: 'Sans-serif (Default)' },
  { id: 'serif', label: 'Serif (Elegant)' },
  { id: 'mono', label: 'Monospace (Technical)' },
]
const SECTION_TOGGLES = [
  { key: 'show_signature', label: 'Signature Block' },
  { key: 'show_bank', label: 'Bank / Payment Details' },
  { key: 'show_notes', label: 'Notes' },
  { key: 'show_terms', label: 'Terms & Conditions' },
  { key: 'show_words', label: 'Amount in Words' },
  { key: 'show_qr', label: 'UPI QR Code' },
]
const COLOR_PRESETS = ['#1a5fd4','#1e3a5f','#111827','#0d9488','#7c3aed','#dc2626','#ea580c','#059669','#4f46e5','#be185d','#000000']

// Customizable text labels — empty means use default
const LABEL_FIELDS = [
  { key: 'label_bill_to', label: 'Bill To heading', placeholder: 'Bill To' },
  { key: 'label_invoice_details', label: 'Invoice Details heading', placeholder: 'Invoice Details' },
  { key: 'label_description', label: 'Column: Description', placeholder: 'Description' },
  { key: 'label_hsn', label: 'Column: HSN/SAC', placeholder: 'HSN/SAC' },
  { key: 'label_qty', label: 'Column: Qty', placeholder: 'Qty' },
  { key: 'label_unit', label: 'Column: Unit', placeholder: 'Unit' },
  { key: 'label_rate', label: 'Column: Rate', placeholder: 'Rate' },
  { key: 'label_discount', label: 'Column: Disc%', placeholder: 'Disc%' },
  { key: 'label_taxable', label: 'Column: Taxable', placeholder: 'Taxable' },
  { key: 'label_amount', label: 'Column: Amount', placeholder: 'Amount' },
  { key: 'label_subtotal', label: 'Subtotal', placeholder: 'Subtotal' },
  { key: 'label_net_amount', label: 'NET Amount', placeholder: 'NET Amount' },
  { key: 'label_balance_due', label: 'Balance Due', placeholder: 'Balance Due' },
  { key: 'label_amount_words', label: 'Amount in Words heading', placeholder: 'Amount in Words' },
  { key: 'label_payment_details', label: 'Payment Details heading', placeholder: 'Payment Details' },
  { key: 'label_notes', label: 'Notes heading', placeholder: 'Notes' },
  { key: 'label_terms', label: 'Terms heading', placeholder: 'Terms' },
  { key: 'label_customer_sig', label: 'Customer Signature', placeholder: 'Customer Signature' },
  { key: 'label_auth_sig', label: 'Authorised Signatory', placeholder: 'Authorised Signatory' },
]
const TEXT_FIELDS = [
  { key: 'custom_header', label: 'Custom Header Text', placeholder: 'e.g. "Your trusted partner since 2010"', multiline: false },
  { key: 'custom_footer', label: 'Custom Footer Text', placeholder: 'e.g. "Thank you for your business!"', multiline: false },
]
function openTplEditor(tplId) {
  tplEditTarget.value = tplId
  if (!tplStyle.value[tplId]) tplStyle.value[tplId] = { ...tplStyleDefaults[tplId] }
}
function closeTplEditor() { tplEditTarget.value = null }
async function saveTplStyle() {
  tplStyleSaving.value = true
  try {
    // Strip internal UI flags (like _showLabels) before saving
    const toSave = {}
    for (const [tid, style] of Object.entries(tplStyle.value)) {
      const clean = { ...style }
      delete clean._showLabels
      toSave[tid] = clean
    }
    await task('Settings', 'save', { settings: { template_style: toSave, print_columns: printColumns.value } })
    flash('Template style saved.')
    closeTplEditor()
  } catch (e) { error.value = e.response?.data?.message || 'Could not save template style.' }
  tplStyleSaving.value = false
}
function resetTplStyle() {
  if (tplEditTarget.value) {
    tplStyle.value[tplEditTarget.value] = { ...tplStyleDefaults[tplEditTarget.value], _showLabels: false }
  }
}
const sequences = ref({
  invoice:     { prefix: 'INV', next_number: '', padding: 4 },
  quote:       { prefix: 'QTE', next_number: '', padding: 4 },
  credit_note: { prefix: 'CN',  next_number: '', padding: 4 },
  po:          { prefix: 'PO',  next_number: '', padding: 4 },
  dc:          { prefix: 'DC',  next_number: '', padding: 4 },
  pi:          { prefix: 'PI',  next_number: '', padding: 4 },
  pr:          { prefix: 'PR',  next_number: '', padding: 4 },
})
const seqSaving = ref(false)

// Tax Rates
const taxRates       = ref([])
const taxModal       = ref(false)
const taxSaving      = ref(false)
const taxError       = ref('')
const taxEditingId   = ref(null)
const taxDeleteTarget = ref(null)
const taxDeleting    = ref(false)
const blankTaxForm   = () => ({ name: '', rate: '', is_default: false })
const taxForm        = ref(blankTaxForm())

// Profile
const profileForm    = ref({ name: authStore.user?.name || '', mobile: authStore.user?.mobile || '' })
const profileSaving  = ref(false)
const profileSuccess = ref('')
const profileError   = ref('')

async function saveProfile() {
  profileError.value   = ''
  profileSuccess.value = ''
  if (!profileForm.value.name.trim()) return (profileError.value = 'Name is required.')
  profileSaving.value = true
  try {
    const res = await task('Auth', 'updateProfile', profileForm.value)
    const updated = res.data?.data
    if (updated) {
      authStore.user = { ...authStore.user, ...updated }
      localStorage.setItem('user', JSON.stringify(authStore.user))
    }
    profileSuccess.value = 'Profile updated successfully.'
  } catch (e) {
    profileError.value = e.response?.data?.message || 'Failed to update profile.'
  } finally {
    profileSaving.value = false
  }
}

// Password
const pwForm = ref({ current_password: '', password: '', password_confirmation: '' })
const pwSaving = ref(false)
const pwSuccess = ref('')
const pwError   = ref('')

// Business card
const bizSlug       = ref('')
const cardCopied    = ref(false)
const cardUrl       = () => `${window.location.origin}/shop/${bizSlug.value}`

function shareCardWhatsApp() {
  const msg = `Hi! Here's my digital business card:\n${cardUrl()}`
  window.open(`https://wa.me/?text=${encodeURIComponent(msg)}`, '_blank')
}
async function copyCardLink() {
  await navigator.clipboard.writeText(cardUrl())
  cardCopied.value = true
  setTimeout(() => cardCopied.value = false, 2000)
}

// Logo
const currentLogo  = ref('')
const logoPreview  = ref('')
const logoUploading = ref(false)
const logoFileInput = ref(null)

function pickLogo() { logoFileInput.value?.click() }

function onLogoFile(e) {
  const file = e.target.files?.[0]
  if (!file) return
  if (file.size > 2 * 1024 * 1024) { error.value = 'Logo must be under 2 MB.'; return }
  const reader = new FileReader()
  reader.onload = async (ev) => {
    logoPreview.value = ev.target.result
    logoUploading.value = true
    error.value = ''
    try {
      const res = await task('Business', 'uploadLogo', { logo: ev.target.result })
      currentLogo.value = res.data?.data?.logo || ev.target.result
      bizStore.setLogo(currentLogo.value)
      logoPreview.value = ''
      flash('Company logo saved.')
    } catch (err) {
      error.value = err.response?.data?.message || 'Logo upload failed.'
      logoPreview.value = ''
    }
    logoUploading.value = false
  }
  reader.readAsDataURL(file)
  e.target.value = ''
}

async function removeLogo() {
  logoUploading.value = true
  try {
    await task('Business', 'removeLogo', {})
    currentLogo.value = ''
    bizStore.setLogo('')
    flash('Logo removed.')
  } catch {}
  logoUploading.value = false
}

const businessTypes = [
  { value: 'proprietorship', label: 'Proprietorship / Individual' },
  { value: 'partnership',    label: 'Partnership Firm' },
  { value: 'llp',            label: 'LLP' },
  { value: 'private_ltd',    label: 'Private Limited' },
  { value: 'public_ltd',     label: 'Public Limited' },
  { value: 'trust',          label: 'Trust / NGO' },
  { value: 'society',        label: 'Society' },
  { value: 'other',          label: 'Other' },
]

onMounted(async () => {
  loading.value = true
  try {
    const [sRes, bizRes, trRes] = await Promise.all([all('IndianState'), item('Business'), list('TaxRate')])
    taxRates.value = trRes.data?.data || []
    states.value = sRes.data?.data || []

    const biz = bizRes.data?.data || {}
    businessForm.value.name          = biz.name          || ''
    businessForm.value.business_type = biz.business_type || 'proprietorship'
    businessForm.value.mobile        = biz.mobile        || ''
    businessForm.value.email        = biz.email        || ''
    businessForm.value.website      = biz.website      || ''
    businessForm.value.address_line1 = biz.address_line1 || ''
    businessForm.value.address_line2 = biz.address_line2 || ''
    businessForm.value.city         = biz.city         || ''
    businessForm.value.state_id     = biz.state_id     || ''
    businessForm.value.pincode      = biz.pincode      || ''
    bizStore.setStateId(biz.state_id)

    gstForm.value.gstin = biz.gstin || ''
    gstForm.value.pan   = biz.pan   || ''
    gstForm.value.cin   = biz.cin   || ''

    bankForm.value.bank_name         = biz.bank_name         || ''
    bankForm.value.bank_account_no   = biz.bank_account_no   || ''
    bankForm.value.bank_ifsc         = biz.bank_ifsc         || ''
    bankForm.value.bank_account_name = biz.bank_account_name || ''
    bankForm.value.upi_id            = biz.upi_id            || ''
    upiQrCurrent.value               = biz.upi_qr_image      || ''
    if (biz.upi_id) genUpiQr()

    invoiceForm.value.invoice_prefix = biz.invoice_prefix || 'INV'
    invoiceForm.value.quote_prefix   = biz.quote_prefix   || 'QTE'
    invoiceForm.value.draft_invoice_number_enabled = !!+biz.draft_invoice_number_enabled
    invoiceForm.value.invoice_notes  = biz.invoice_notes  || ''
    invoiceForm.value.invoice_terms  = biz.invoice_terms  || ''

    ewbForm.value.ewb_username = biz.ewb_username || ''
    ewbForm.value.ewb_password = ''
    ewbPasswordSaved.value     = !!Number(biz.ewb_password_set)

    currentLogo.value = biz.logo || ''
    bizSlug.value     = biz.slug || ''
    bizStore.setLogo(biz.logo || '')  // sync TopBar avatar
    await bizStore.loadFeatures()
    await loadStockSettings()
    // Load print column settings
    try {
      const setRes = await task('Settings', 'get', {})
      const s = setRes.data?.data || {}
      if (s.print_columns) {
        const pc = typeof s.print_columns === 'string' ? JSON.parse(s.print_columns) : s.print_columns
        Object.assign(printColumns.value, pc)
      }
      if (s.template_style) {
        const ts = typeof s.template_style === 'string' ? JSON.parse(s.template_style) : s.template_style
        // Merge saved styles with defaults for each template
        for (const tid of Object.keys(tplStyleDefaults)) {
          tplStyle.value[tid] = { ...tplStyleDefaults[tid], ...(ts[tid] || {}) }
        }
      } else {
        for (const tid of Object.keys(tplStyleDefaults)) {
          tplStyle.value[tid] = { ...tplStyleDefaults[tid] }
        }
      }
    } catch {}
    // Load current sequences
    try {
      const seqRes = await task('Sequence', 'list', {})
      const data = seqRes.data?.data || {}
      for (const t of Object.keys(sequences.value)) {
        if (data[t]) {
          sequences.value[t].prefix      = data[t].prefix
          sequences.value[t].next_number = data[t].next_number
          sequences.value[t].padding     = data[t].padding
        }
      }
    } catch {}
  } catch {}
  loading.value = false
  setTimeout(() => { if (!isTourSeen()) startTour() }, 800)
})

watch(activeTab, (tab) => { if (tab === 'team' && can('team')) loadTeam() })

function flash(msg) {
  success.value = msg
  error.value = ''
  setTimeout(() => { success.value = '' }, 3000)
}

async function saveBusiness() {
  if (!businessForm.value.state_id) return (error.value = 'State is required for GST billing. Please select your business state.')
  saving.value = true
  error.value  = ''
  try {
    await task('Business', 'updateProfile', businessForm.value)
    bizStore.setStateId(businessForm.value.state_id)
    flash('Business profile saved.')
  } catch (e) {
    error.value = e.response?.data?.message || 'Failed to save.'
  } finally { saving.value = false }
}

async function saveGst() {
  saving.value = true
  error.value  = ''
  try {
    await task('Business', 'updateGst', gstForm.value)
    flash('GST details saved.')
  } catch (e) {
    error.value = e.response?.data?.message || 'Failed to save.'
  } finally { saving.value = false }
}

async function saveBank() {
  saving.value = true
  error.value  = ''
  try {
    await task('Business', 'updateBank', bankForm.value)
    flash('Bank details saved.')
  } catch (e) {
    error.value = e.response?.data?.message || 'Failed to save.'
  } finally { saving.value = false }
}

async function loadTaxRates() {
  const res = await list('TaxRate')
  taxRates.value = res.data?.data || []
}

function openAddTax() {
  taxEditingId.value = null
  taxForm.value = blankTaxForm()
  taxError.value = ''
  taxModal.value = true
}

function openEditTax(t) {
  taxEditingId.value = t.id
  taxForm.value = { name: t.name, rate: t.rate, is_default: !!t.is_default }
  taxError.value = ''
  taxModal.value = true
}

async function saveTax() {
  taxError.value = ''
  if (!taxForm.value.name || !taxForm.value.rate) return (taxError.value = 'Name and rate are required.')
  taxSaving.value = true
  try {
    if (taxEditingId.value) {
      await task('TaxRate', 'update', { ...taxForm.value, id: taxEditingId.value })
    } else {
      await task('TaxRate', 'create', taxForm.value)
    }
    taxModal.value = false
    await loadTaxRates()
  } catch (e) {
    taxError.value = e.response?.data?.message || 'Failed to save tax rate.'
  } finally { taxSaving.value = false }
}

async function setDefaultTax(id) {
  try {
    await task('TaxRate', 'setDefault', { id })
    await loadTaxRates()
  } catch {}
}

async function confirmDeleteTax() {
  taxDeleting.value = true
  try {
    await task('TaxRate', 'delete', { id: taxDeleteTarget.value.id })
    taxDeleteTarget.value = null
    await loadTaxRates()
  } catch {
    taxDeleteTarget.value = null
  } finally { taxDeleting.value = false }
}

async function changePassword() {
  pwError.value = ''
  pwSuccess.value = ''
  if (!pwForm.value.current_password || !pwForm.value.password) return (pwError.value = 'All fields are required.')
  if (pwForm.value.password !== pwForm.value.password_confirmation) return (pwError.value = 'New passwords do not match.')
  pwSaving.value = true
  try {
    await task('Auth', 'changePassword', pwForm.value)
    pwSuccess.value = 'Password changed successfully.'
    pwForm.value = { current_password: '', password: '', password_confirmation: '' }
  } catch (e) {
    pwError.value = e.response?.data?.message || 'Failed to change password.'
  } finally { pwSaving.value = false }
}

async function saveInvoice() {
  saving.value = true
  error.value  = ''
  try {
    await task('Business', 'updateProfile', {
      name:           businessForm.value.name,
      mobile:         businessForm.value.mobile,
      invoice_prefix: invoiceForm.value.invoice_prefix,
      quote_prefix:   invoiceForm.value.quote_prefix,
      draft_invoice_number_enabled: invoiceForm.value.draft_invoice_number_enabled,
      invoice_notes:  invoiceForm.value.invoice_notes,
      invoice_terms:  invoiceForm.value.invoice_terms,
    })
    flash('Invoice settings saved.')
  } catch (e) {
    error.value = e.response?.data?.message || 'Failed to save.'
  } finally { saving.value = false }
}

async function saveSequences() {
  seqSaving.value = true
  error.value = ''
  try {
    const types = Object.keys(sequences.value)
    for (const t of types) {
      const s = sequences.value[t]
      if (!s.next_number && !s.prefix) continue
      await task('Sequence', 'update', {
        type: t,
        prefix: s.prefix,
        padding: s.padding || 4,
        ...(s.next_number ? { next_number: parseInt(s.next_number) } : {}),
      })
    }
    flash('Number sequences updated.')
  } catch (e) {
    error.value = e.response?.data?.message || 'Failed to save sequences.'
  } finally { seqSaving.value = false }
}
</script>

<template>
  <!-- Mobile: stack, Desktop: unified panel card -->
  <div class="flex flex-col lg:flex-row w-full lg:h-full lg:min-h-0 lg:bg-white lg:rounded-xl lg:border lg:border-gray-200 lg:shadow-soft lg:overflow-hidden">

    <!-- LEFT PANE: Tab nav -->
    <div class="shrink-0 w-full lg:w-52 lg:border-r lg:border-gray-200 lg:bg-gray-50 lg:flex lg:flex-col lg:h-full lg:min-h-0">

      <!-- Desktop heading -->
      <div class="hidden lg:block px-4 pt-5 pb-3 border-b border-gray-200">
        <p class="text-xs font-bold text-gray-400 uppercase tracking-wider">Settings</p>
      </div>

      <RouterLink v-if="['owner','admin'].includes(authStore.role)" to="/settings/billing-counters"
        class="mx-2 mt-2 flex items-center gap-2.5 px-3 py-2.5 rounded-lg bg-indigo-50 border border-indigo-100 text-indigo-700 text-[13px] font-semibold hover:bg-indigo-100 transition-colors">
        <svg class="w-4 h-4 shrink-0" fill="none" stroke="currentColor" stroke-width="1.8" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M4 5h16v11H4zM8 20h8m-4-4v4M8 9h2m4 0h2"/></svg>
        Billing Counters
      </RouterLink>

      <!-- Mobile: horizontal scroll tabs -->
      <!-- Desktop: vertical tab list -->
      <div data-tour="settings-tabs" class="flex lg:flex-col gap-0.5 bg-gray-100 lg:bg-transparent p-1.5 lg:p-2 rounded-xl lg:rounded-none overflow-x-auto lg:overflow-y-auto no-scrollbar pb-2 lg:pb-6 lg:flex-1">
        <button v-for="t in tabs" :key="t.key" @click="activeTab = t.key"
          class="flex items-center gap-2.5 px-3 py-2 rounded-lg text-[13px] font-medium transition-all text-left whitespace-nowrap lg:whitespace-normal shrink-0 lg:w-full"
          :class="activeTab === t.key
            ? 'bg-white lg:bg-white text-primary-700 shadow-soft border border-gray-200'
            : 'text-gray-500 hover:text-gray-800 hover:bg-white/70 lg:hover:bg-white'">
          <svg class="w-[15px] h-[15px] shrink-0 hidden lg:block" :class="activeTab === t.key ? 'text-primary-600' : 'text-gray-400'" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24">
            <path stroke-linecap="round" stroke-linejoin="round" :d="t.icon" />
          </svg>
          {{ t.label }}
        </button>
      </div>
    </div>

    <!-- RIGHT PANE: Content -->
    <div class="flex-1 w-full flex flex-col lg:h-full lg:min-h-0 lg:overflow-y-auto hide-scrollbar pb-20 lg:pb-0">

      <!-- Mobile title -->
      <div class="lg:hidden mb-4 shrink-0">
        <h1 class="page-title flex items-center gap-2">Settings <HelpIcon section="settings" /></h1>
      </div>

      <div v-if="loading" class="p-10 text-center text-gray-400 text-sm">Loading…</div>

      <!-- Success / Error banners -->
      <div class="lg:px-6 lg:pt-5 shrink-0">
        <div v-if="success" class="text-sm text-success-700 bg-success-50 rounded-xl px-4 py-3 border border-success-200 mb-4 shadow-sm">{{ success }}</div>
        <div v-if="error"   class="text-sm text-danger-600 bg-danger-50 rounded-xl px-4 py-3 border border-danger-200 mb-4 shadow-sm">{{ error }}</div>
      </div>

      <!-- Active Tab Content Wrapper -->
      <div class="w-full max-w-3xl lg:px-6 lg:pt-2 lg:pb-8 pb-10">
        
        <!-- Business Profile -->
    <template v-if="!loading && activeTab === 'business'">

      <!-- Digital Business Card Banner -->
      <div v-if="bizSlug && !desktopMode" class="bg-white border border-gray-200 rounded-xl p-4 shadow-soft mb-5">
        <div class="flex items-center gap-3">
          <div class="w-9 h-9 rounded-xl flex items-center justify-center shrink-0" style="background: linear-gradient(135deg, rgb(var(--brand-500)), rgb(var(--brand-600)));">
            <svg class="w-4.5 h-4.5 text-white" style="width:18px;height:18px" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" d="M10 6H5a2 2 0 00-2 2v9a2 2 0 002 2h14a2 2 0 002-2V8a2 2 0 00-2-2h-5m-4 0V5a2 2 0 114 0v1m-4 0a2 2 0 104 0m-5 8a2 2 0 100-4 2 2 0 000 4zm0 0c1.306 0 2.417.835 2.83 2M9 14a3.001 3.001 0 00-2.83 2M15 11h3m-3 4h2"/>
            </svg>
          </div>
          <div class="flex-1 min-w-0">
            <p class="text-sm font-semibold text-gray-900">Digital Business Card</p>
            <p class="text-xs text-gray-400 truncate">/shop/{{ bizSlug }}</p>
          </div>
          <a :href="`/shop/${bizSlug}`" target="_blank"
            class="shrink-0 px-3 py-1.5 bg-primary-50 hover:bg-primary-100 text-primary-700 text-xs font-semibold rounded-lg border border-primary-200 transition-all">
            Preview
          </a>
        </div>
        <div class="flex gap-2 mt-3">
          <button @click="shareCardWhatsApp"
            class="flex-1 flex items-center justify-center gap-2 py-2 bg-[#25D366] hover:bg-[#1db954] active:scale-95 text-white font-semibold rounded-lg text-xs transition-all">
            <svg class="w-3.5 h-3.5" fill="currentColor" viewBox="0 0 24 24"><path d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413z"/></svg>
            Share on WhatsApp
          </button>
          <button @click="copyCardLink"
            class="flex items-center gap-1.5 px-4 py-2 bg-gray-50 hover:bg-gray-100 active:scale-95 text-gray-700 font-semibold rounded-lg text-xs border border-gray-200 transition-all">
            <svg v-if="!cardCopied" class="w-3.5 h-3.5 text-gray-500" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M8 16H6a2 2 0 01-2-2V6a2 2 0 012-2h8a2 2 0 012 2v2m-6 12h8a2 2 0 002-2v-8a2 2 0 00-2-2h-8a2 2 0 00-2 2v8a2 2 0 002 2z"/></svg>
            <svg v-else class="w-3.5 h-3.5 text-emerald-500" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M5 13l4 4L19 7"/></svg>
            {{ cardCopied ? 'Copied!' : 'Copy Link' }}
          </button>
        </div>
      </div>

      <!-- Company Logo + Business Profile merged into one card -->
      <div class="card card-body space-y-4" data-tour="settings-business">

        <!-- Logo row -->
        <div class="flex items-center gap-4 pb-5 border-b border-gray-100">
          <div class="w-16 h-16 rounded-xl border-2 border-dashed border-gray-200 bg-gray-50 flex items-center justify-center overflow-hidden shrink-0">
            <img v-if="currentLogo || logoPreview" :src="logoPreview || currentLogo"
              class="w-full h-full object-contain p-1" alt="Company logo" />
            <svg v-else class="w-7 h-7 text-gray-300" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5" d="M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4"/>
            </svg>
          </div>
          <div class="flex-1 min-w-0">
            <p class="text-sm font-semibold text-gray-800">Company Logo</p>
            <p class="text-xs text-gray-400 mt-0.5">PNG, JPG, GIF or WebP · Max 2 MB</p>
            <div class="flex gap-2 mt-2">
              <button type="button" @click="pickLogo" :disabled="logoUploading" class="btn-primary btn-sm">
                <svg v-if="logoUploading" class="w-3.5 h-3.5 animate-spin" fill="none" viewBox="0 0 24 24"><circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"/><path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"/></svg>
                {{ logoUploading ? 'Uploading…' : (currentLogo ? 'Change' : 'Upload') }}
              </button>
              <button v-if="currentLogo" type="button" @click="removeLogo" :disabled="logoUploading"
                class="btn-outline btn-sm text-red-500 border-red-200 hover:bg-red-50">Remove</button>
            </div>
          </div>
          <input ref="logoFileInput" type="file" accept="image/png,image/jpeg,image/gif,image/webp"
            class="hidden" @change="onLogoFile" />
        </div>

        <h2 class="text-sm font-bold text-gray-700">Business Profile</h2>
        <div>
          <label class="form-label">Business Name *</label>
          <input v-model="businessForm.name" type="text" class="form-input" placeholder="Your Business Name" />
        </div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div>
            <label class="form-label">Business Type</label>
            <select v-model="businessForm.business_type" class="form-select">
              <option v-for="bt in businessTypes" :key="bt.value" :value="bt.value">{{ bt.label }}</option>
            </select>
          </div>
          <div>
            <label class="form-label">Mobile</label>
            <input v-model="businessForm.mobile" type="tel" class="form-input" placeholder="+91 98765 43210" />
          </div>
          <div>
            <label class="form-label">Email</label>
            <input v-model="businessForm.email" type="email" class="form-input" placeholder="you@business.com" />
          </div>
          <div>
            <label class="form-label">Website</label>
            <input v-model="businessForm.website" type="url" class="form-input" placeholder="https://yourbusiness.com" />
          </div>
        </div>
        <label class="flex items-start justify-between gap-4 rounded-xl border border-gray-200 p-4 cursor-pointer">
          <span><span class="block text-sm font-semibold text-gray-800">Assign bill number to draft invoices</span><span class="block text-xs text-gray-500 mt-1">Off is recommended. Drafts will show “Number pending” and receive the next official number only when sent or paid.</span></span>
          <input v-model="invoiceForm.draft_invoice_number_enabled" type="checkbox" class="mt-1 h-5 w-5 rounded border-gray-300 text-primary-600 focus:ring-primary-500" />
        </label>
        <h3 class="text-sm font-semibold text-gray-700 pt-2">Business Address <span class="text-gray-400 font-normal">(printed on bills)</span></h3>
        <div>
          <label class="form-label">Street / Shop Number</label>
          <input v-model="businessForm.address_line1" type="text" class="form-input" placeholder="e.g. Shop 12, Main Market" />
        </div>
        <div>
          <label class="form-label">Area / Locality</label>
          <input v-model="businessForm.address_line2" type="text" class="form-input" placeholder="e.g. Gandhi Road, Near Bus Stand" />
        </div>
        <div class="grid sm:grid-cols-3 gap-4">
          <div>
            <label class="form-label">City</label>
            <input v-model="businessForm.city" type="text" class="form-input" placeholder="City" />
          </div>
          <div>
            <label class="form-label">State <span class="text-red-500">*</span></label>
            <select v-model="businessForm.state_id" class="form-select" :class="{ 'border-red-400': !businessForm.state_id }">
              <option value="">Select State</option>
              <option v-for="s in states" :key="s.id" :value="s.id">{{ s.name }}</option>
            </select>
          </div>
          <div>
            <label class="form-label">Pincode</label>
            <input v-model="businessForm.pincode" type="text" class="form-input" placeholder="600001" maxlength="6" />
          </div>
        </div>
        <div class="pt-2">
          <button @click="saveBusiness" :disabled="saving" class="btn-primary w-full sm:w-auto">
            {{ saving ? 'Saving…' : 'Save Business Profile' }}
          </button>
        </div>
      </div>
    </template>

    <!-- Features -->
    <template v-if="!loading && activeTab === 'features'">

      <!-- Template Style Editor (full page, replaces template list) -->
      <div v-if="tplEditTarget" class="space-y-4">
        <!-- Header with back button -->
        <div class="card card-body !p-4">
          <div class="flex items-center gap-3">
            <button @click="closeTplEditor" class="w-8 h-8 rounded-lg border border-gray-200 dark:border-slate-600 flex items-center justify-center text-gray-500 hover:bg-gray-50 dark:hover:bg-slate-700 transition">
              <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7"/></svg>
            </button>
            <div class="flex-1">
              <h3 class="text-sm font-bold text-ink dark:text-white">Edit {{ { classic:'Classic', modern:'Modern', minimal:'Minimal', traditional:'Traditional' }[tplEditTarget] }} Template</h3>
              <p class="text-xs text-google-muted">Customise colors, fonts, columns, labels and text</p>
            </div>
            <button @click="resetTplStyle" class="text-xs text-gray-500 hover:text-gray-700 dark:text-slate-400 mr-2">Reset</button>
            <button @click="saveTplStyle" :disabled="tplStyleSaving" class="btn-primary btn-sm">{{ tplStyleSaving ? 'Saving…' : 'Save Style' }}</button>
          </div>
        </div>

        <!-- Primary Color -->
        <div class="card card-body !p-5">
          <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-3">Primary Color</label>
          <div class="flex items-center gap-3 flex-wrap">
            <div v-for="c in COLOR_PRESETS" :key="c"
              @click="tplStyle[tplEditTarget].primary_color = c"
              class="w-8 h-8 rounded-full cursor-pointer border-2 transition-all hover:scale-110"
              :class="tplStyle[tplEditTarget].primary_color === c ? 'border-gray-900 dark:border-white ring-2 ring-offset-1 ring-gray-400' : 'border-gray-200'"
              :style="{ background: c }"></div>
            <label class="relative w-8 h-8 rounded-full cursor-pointer border-2 border-dashed border-gray-300 flex items-center justify-center overflow-hidden hover:border-gray-400" title="Custom color">
              <svg class="w-4 h-4 text-gray-400" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M12 4v16m8-8H4"/></svg>
              <input type="color" :value="tplStyle[tplEditTarget].primary_color" @input="tplStyle[tplEditTarget].primary_color = $event.target.value" class="absolute inset-0 opacity-0 cursor-pointer" />
            </label>
          </div>
          <div class="flex items-center gap-2 mt-3">
            <div class="w-6 h-6 rounded border" :style="{ background: tplStyle[tplEditTarget].primary_color }"></div>
            <span class="text-xs font-mono text-gray-500">{{ tplStyle[tplEditTarget].primary_color }}</span>
          </div>
        </div>

        <!-- Font & Logo -->
        <div class="card card-body !p-5 space-y-5">
          <div>
            <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-2">Font Style</label>
            <div class="grid grid-cols-3 gap-2">
              <button v-for="f in FONT_OPTIONS" :key="f.id" @click="tplStyle[tplEditTarget].font = f.id"
                class="px-3 py-2.5 rounded-lg border-2 text-xs font-medium transition-all"
                :class="tplStyle[tplEditTarget].font === f.id ? 'border-primary-500 bg-primary-50 text-primary-700' : 'border-gray-200 text-gray-600 hover:border-gray-300'"
                :style="{ fontFamily: f.id === 'serif' ? 'Georgia, serif' : f.id === 'mono' ? 'monospace' : 'inherit' }">
                {{ f.label }}
              </button>
            </div>
          </div>
          <div>
            <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-2">Logo Size</label>
            <div class="flex items-center gap-3">
              <input type="range" v-model.number="tplStyle[tplEditTarget].logo_size" min="24" max="96" step="4" class="flex-1 accent-primary-500" />
              <span class="text-xs text-gray-500 w-10 text-right">{{ tplStyle[tplEditTarget].logo_size }}px</span>
            </div>
            <div class="flex gap-2 mt-1">
              <button v-for="s in [{v:32,l:'S'},{v:48,l:'M'},{v:64,l:'L'},{v:80,l:'XL'}]" :key="s.v" @click="tplStyle[tplEditTarget].logo_size = s.v"
                class="px-2.5 py-1 rounded text-[10px] font-bold border transition"
                :class="tplStyle[tplEditTarget].logo_size === s.v ? 'border-primary-500 bg-primary-50 text-primary-700' : 'border-gray-200 text-gray-500'">{{ s.l }}</button>
            </div>
          </div>
        </div>

        <!-- Sections & Columns -->
        <div class="card card-body !p-5 space-y-5">
          <div>
            <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-2">Show / Hide Sections</label>
            <div class="grid grid-cols-2 gap-2">
              <label v-for="s in SECTION_TOGGLES" :key="s.key" class="flex items-center gap-2 text-sm text-gray-700 dark:text-slate-300 cursor-pointer rounded-lg border border-gray-100 dark:border-slate-600 px-3 py-2.5 transition hover:bg-gray-50">
                <input v-model="tplStyle[tplEditTarget][s.key]" type="checkbox" class="h-4 w-4 rounded border-gray-300 text-primary-600 focus:ring-primary-500" />
                {{ s.label }}
              </label>
            </div>
          </div>
          <div>
            <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-2">Columns</label>
            <div class="grid grid-cols-2 gap-2">
              <label v-for="(lbl, col) in printColumnLabels" :key="col" class="flex items-center gap-2 text-sm text-gray-700 dark:text-slate-300 cursor-pointer rounded-lg border border-gray-100 dark:border-slate-600 px-3 py-2.5 transition hover:bg-gray-50">
                <input v-model="printColumns[col]" type="checkbox" class="h-4 w-4 rounded border-gray-300 text-primary-600 focus:ring-primary-500" />
                {{ lbl }}
              </label>
            </div>
          </div>
        </div>

        <!-- Rename Labels -->
        <div class="card card-body !p-5">
          <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-3">Rename Labels</label>
          <p class="text-xs text-google-muted mb-3">Change the text that appears on printed invoices. Leave empty to use the default.</p>
          <div class="space-y-2">
            <div v-for="f in LABEL_FIELDS" :key="f.key" class="flex items-center gap-3">
              <label class="text-xs text-gray-500 w-40 shrink-0 truncate" :title="f.label">{{ f.label }}</label>
              <input v-model="tplStyle[tplEditTarget][f.key]" type="text" :placeholder="f.placeholder"
                class="flex-1 text-sm border border-gray-200 dark:border-slate-600 rounded-lg px-3 py-2 bg-white dark:bg-slate-700 text-gray-800 dark:text-white focus:ring-1 focus:ring-primary-500 focus:border-primary-500" />
            </div>
          </div>
        </div>

        <!-- Custom Text -->
        <div class="card card-body !p-5">
          <label class="text-sm font-semibold text-gray-700 dark:text-slate-300 block mb-3">Custom Text</label>
          <div class="space-y-3">
            <div v-for="f in TEXT_FIELDS" :key="f.key">
              <label class="text-xs text-gray-500 block mb-1">{{ f.label }}</label>
              <input v-model="tplStyle[tplEditTarget][f.key]" type="text" :placeholder="f.placeholder"
                class="w-full text-sm border border-gray-200 dark:border-slate-600 rounded-lg px-3 py-2 bg-white dark:bg-slate-700 text-gray-800 dark:text-white focus:ring-1 focus:ring-primary-500 focus:border-primary-500" />
            </div>
          </div>
        </div>

        <!-- Bottom save bar -->
        <div class="card card-body !p-4 flex items-center justify-between">
          <button @click="closeTplEditor" class="text-sm text-gray-600 hover:text-gray-800 dark:text-slate-400 flex items-center gap-1">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7"/></svg>
            Back to Templates
          </button>
          <button @click="saveTplStyle" :disabled="tplStyleSaving" class="btn-primary btn-sm">{{ tplStyleSaving ? 'Saving…' : 'Save Style' }}</button>
        </div>
      </div>

      <!-- Invoice Template List (shown when not editing) -->
      <div v-if="!tplEditTarget" class="card card-body !p-5 space-y-4 mb-4">
        <div>
          <h3 class="text-sm font-bold text-ink dark:text-white">Invoice Template</h3>
          <p class="text-xs text-google-muted mt-0.5">Choose how your printed invoices look — click Edit to customise</p>
        </div>
        <div class="grid grid-cols-2 sm:grid-cols-4 gap-3">
          <div v-for="t in [
            { id: 'classic', name: 'Classic', desc: 'Traditional business style' },
            { id: 'modern', name: 'Modern', desc: 'Clean with accent colors' },
            { id: 'minimal', name: 'Minimal', desc: 'Simple & elegant' },
            { id: 'traditional', name: 'Traditional', desc: 'Bordered table format' },
          ]" :key="t.id"
            class="relative rounded-xl border-2 transition-all text-left"
            :class="bizStore.invoiceTemplate === t.id
              ? 'border-primary-500 bg-primary-50 dark:bg-primary-900/20 ring-2 ring-primary-200'
              : 'border-gray-200 dark:border-slate-600 hover:border-gray-300'"
          >
            <button @click="bizStore.setInvoiceTemplate(t.id)" class="w-full p-3 pb-0 text-left">
              <div class="w-full aspect-[3/4] rounded-lg mb-2 overflow-hidden border border-gray-100 dark:border-slate-600 bg-white">
                <div v-if="t.id === 'classic'" class="p-2 h-full flex flex-col">
                  <div class="h-1 w-12 rounded mb-1" :style="{ background: tplStyle.classic?.primary_color || '#1e3a5f' }"></div>
                  <div class="h-0.5 w-full mb-1.5" :style="{ background: tplStyle.classic?.primary_color || '#1e3a5f' }"></div>
                  <div class="flex gap-1 mb-1.5"><div class="h-1 w-6 bg-gray-200 rounded"></div><div class="h-1 w-6 bg-gray-200 rounded"></div></div>
                  <div class="flex-1 space-y-0.5">
                    <div class="h-2 w-full rounded-sm" :style="{ background: tplStyle.classic?.primary_color || '#1e3a5f' }"></div>
                    <div class="h-1.5 w-full bg-gray-100 rounded-sm"></div>
                    <div class="h-1.5 w-full bg-gray-100 rounded-sm"></div>
                    <div class="h-1.5 w-3/4 bg-gray-100 rounded-sm"></div>
                  </div>
                  <div class="h-1 w-8 rounded ml-auto mt-1" :style="{ background: tplStyle.classic?.primary_color || '#1e3a5f' }"></div>
                </div>
                <div v-if="t.id === 'modern'" class="h-full flex flex-col">
                  <div class="h-3" :style="{ background: tplStyle.modern?.primary_color || '#1a5fd4' }"></div>
                  <div class="p-2 flex-1 flex flex-col">
                    <div class="flex gap-1 mb-1.5"><div class="h-1 w-6 rounded" :style="{ background: (tplStyle.modern?.primary_color || '#1a5fd4') + '30' }"></div><div class="h-1 w-6 bg-gray-100 rounded"></div></div>
                    <div class="flex-1 space-y-0.5">
                      <div class="h-2 w-full rounded-sm" :style="{ background: tplStyle.modern?.primary_color || '#1a5fd4' }"></div>
                      <div class="h-1.5 w-full rounded-sm" :style="{ background: (tplStyle.modern?.primary_color || '#1a5fd4') + '15' }"></div>
                      <div class="h-1.5 w-full bg-gray-50 rounded-sm"></div>
                      <div class="h-1.5 w-3/4 rounded-sm" :style="{ background: (tplStyle.modern?.primary_color || '#1a5fd4') + '15' }"></div>
                    </div>
                    <div class="h-1 w-8 rounded ml-auto mt-1" :style="{ background: tplStyle.modern?.primary_color || '#1a5fd4' }"></div>
                  </div>
                </div>
                <div v-if="t.id === 'minimal'" class="p-2 h-full flex flex-col">
                  <div class="h-1 w-10 mb-1.5" :style="{ background: tplStyle.minimal?.primary_color || '#111827' }"></div>
                  <div class="flex gap-1 mb-1.5"><div class="h-0.5 w-6 bg-gray-200 rounded"></div><div class="h-0.5 w-6 bg-gray-200 rounded"></div></div>
                  <div class="border-t border-gray-200 pt-1 flex-1 space-y-0.5">
                    <div class="h-1.5 w-full bg-gray-100 rounded-sm"></div>
                    <div class="h-1.5 w-full bg-gray-50 rounded-sm"></div>
                    <div class="h-1.5 w-3/4 bg-gray-100 rounded-sm"></div>
                  </div>
                  <div class="border-t border-gray-200 pt-1 mt-1"><div class="h-1 w-8 rounded ml-auto" :style="{ background: tplStyle.minimal?.primary_color || '#111827' }"></div></div>
                </div>
                <div v-if="t.id === 'traditional'" class="p-1.5 h-full flex flex-col border bg-white" :style="{ borderColor: tplStyle.traditional?.primary_color || '#000' }">
                  <div class="text-center mb-1"><div class="h-1 w-10 rounded mx-auto" :style="{ background: tplStyle.traditional?.primary_color || '#000' }"></div><div class="h-0.5 w-6 bg-gray-300 rounded mx-auto mt-0.5"></div></div>
                  <div class="h-0.5 mb-1" :style="{ background: tplStyle.traditional?.primary_color || '#000' }"></div>
                  <div class="flex-1 border border-gray-400">
                    <div class="h-2 w-full bg-gray-100 border-b border-gray-400"></div>
                    <div class="space-y-px p-0.5">
                      <div class="h-1.5 w-full border-b border-gray-200"></div>
                      <div class="h-1.5 w-full border-b border-gray-200"></div>
                      <div class="h-1.5 w-3/4 border-b border-gray-200"></div>
                    </div>
                  </div>
                  <div class="h-0.5 mt-1" :style="{ background: tplStyle.traditional?.primary_color || '#000' }"></div>
                  <div class="flex justify-between mt-0.5"><div class="h-1 w-5 bg-gray-300 rounded"></div><div class="h-1 w-8 rounded" :style="{ background: tplStyle.traditional?.primary_color || '#000' }"></div></div>
                </div>
              </div>
            </button>
            <div class="px-3 pb-3">
              <p class="text-xs font-bold text-ink dark:text-white">{{ t.name }}</p>
              <p class="text-[10px] text-google-muted leading-tight">{{ t.desc }}</p>
              <button @click.stop="openTplEditor(t.id)" class="mt-1.5 text-[10px] font-semibold text-primary-600 hover:text-primary-700 flex items-center gap-1">
                <svg class="w-3 h-3" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M11 5H6a2 2 0 00-2 2v11a2 2 0 002 2h11a2 2 0 002-2v-5m-1.414-9.414a2 2 0 112.828 2.828L11.828 15H9v-2.828l8.586-8.586z"/></svg>
                Edit Style
              </button>
            </div>
            <div v-if="bizStore.invoiceTemplate === t.id" class="absolute top-2 right-2 w-5 h-5 rounded-full bg-primary-500 flex items-center justify-center">
              <svg class="w-3 h-3 text-white" fill="none" stroke="currentColor" stroke-width="3" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M5 13l4 4L19 7"/></svg>
            </div>
          </div>
        </div>
      </div>

      <div v-if="!tplEditTarget" class="card card-body !p-5 space-y-4 mb-4">
        <div>
          <h3 class="text-sm font-bold text-ink dark:text-white">Printer & Paper</h3>
          <p class="text-xs text-google-muted mt-0.5">Set the layout used by the Print button</p>
        </div>
        <div class="grid grid-cols-2 sm:grid-cols-4 gap-2">
          <button v-for="paper in [
            { id: 'a4', name: 'A4', desc: 'Standard invoice' },
            { id: 'a3', name: 'A3', desc: 'Large-format sheet' },
            { id: 'thermal80', name: '80mm', desc: 'Thermal receipt' },
            { id: 'thermal58', name: '58mm', desc: 'SC588 / compact receipt' },
          ]" :key="paper.id" @click="bizStore.setInvoicePaper(paper.id)"
            class="rounded-xl border-2 p-3 text-left transition"
            :class="bizStore.invoicePaper === paper.id ? 'border-primary-500 bg-primary-50 dark:bg-primary-900/20' : 'border-gray-200 dark:border-slate-600'">
            <p class="text-xs font-bold text-ink dark:text-white">{{ paper.name }}</p>
            <p class="text-[10px] text-google-muted">{{ paper.desc }}</p>
          </button>
        </div>
        <p v-if="bizStore.invoicePaper === 'thermal58'" class="text-xs text-google-muted">On Windows, pair SC588/PSF588 in Bluetooth settings, then use Bluetooth SC588 on an invoice. In Edge/Chrome, choose PSF588 when prompted; the COM port number varies by PC. On Android, use Print 58mm with a compatible Bluetooth print service; Chrome cannot send directly to this Bluetooth Classic printer. On iPhone, the Bluetooth Print app must be installed with Browser Print enabled.</p>
        <div v-if="desktopMode || webSerialAvailable" class="flex flex-wrap items-center gap-3">
          <button type="button" @click="testThermalPrinter" :disabled="printerTestBusy" class="rounded-lg bg-primary-500 px-3 py-2 text-xs font-semibold text-white hover:bg-primary-600 disabled:opacity-60">{{ printerTestBusy ? 'Testing…' : 'Test SC588 printer' }}</button>
          <span v-if="printerTestMessage" class="text-xs text-green-700">{{ printerTestMessage }}</span>
          <span v-if="printerTestError" class="text-xs text-red-600">{{ printerTestError }}</span>
        </div>
      </div>

      <!-- Dark Mode Toggle (hidden until every screen supports dark mode) -->
      <div v-if="!tplEditTarget && bizStore.darkModeReady" class="card card-body mb-4">
        <div class="flex items-center justify-between">
          <div class="flex-1 min-w-0 pr-4">
            <div class="font-semibold text-sm text-gray-800 dark:text-slate-200">Dark Mode</div>
            <div class="text-xs text-gray-500 dark:text-slate-400 mt-0.5">Switch between light and dark appearance</div>
          </div>
          <label class="relative inline-flex items-center cursor-pointer shrink-0">
            <input type="checkbox" :checked="bizStore.darkMode" @change="bizStore.toggleDarkMode()" class="sr-only peer">
            <div class="w-10 h-5 bg-gray-200 peer-focus:outline-none rounded-full peer peer-checked:after:translate-x-full peer-checked:after:border-white after:content-[''] after:absolute after:top-[2px] after:left-[2px] after:bg-white after:border-gray-300 after:border after:rounded-full after:h-4 after:w-4 after:transition-all peer-checked:bg-primary-600"></div>
          </label>
        </div>
      </div>

      <div v-if="!tplEditTarget" class="card card-body space-y-1" data-tour="settings-features">
        <h2 class="text-lg font-bold text-gray-800 mb-1">Enable Features</h2>
        <p class="text-sm text-gray-500 mb-4">Turn on only what you need. You can always enable more later.</p>

        <div v-for="ft in featureToggles" :key="ft.key"
          class="flex items-center justify-between py-3 border-b border-gray-100 last:border-0">
          <div class="flex-1 min-w-0 pr-4">
            <div class="font-semibold text-sm text-gray-800">{{ ft.label }}</div>
            <div class="text-xs text-gray-500 mt-0.5">{{ ft.desc }}</div>
          </div>
          <label class="relative inline-flex items-center cursor-pointer shrink-0">
            <input type="checkbox" v-model="bizStore.features[ft.key]" class="sr-only peer">
            <div class="w-10 h-5 bg-gray-200 peer-focus:outline-none rounded-full peer peer-checked:after:translate-x-full peer-checked:after:border-white after:content-[''] after:absolute after:top-[2px] after:left-[2px] after:bg-white after:border-gray-300 after:border after:rounded-full after:h-4 after:w-4 after:transition-all peer-checked:bg-primary-600"></div>
          </label>
        </div>

        <div class="pt-4">
          <button @click="saveFeatures" :disabled="saving" class="btn-primary btn-sm">
            {{ saving ? 'Saving…' : 'Save Features' }}
          </button>
        </div>
      </div>

      <!-- Stock Settings -->
      <div v-if="!tplEditTarget" class="card card-body !p-5 space-y-4 mt-4">
        <div>
          <h3 class="text-sm font-bold text-ink dark:text-white">Stock Management</h3>
          <p class="text-xs text-google-muted mt-0.5">Choose how stock works for this business</p>
        </div>
        <label v-for="m in [
          { id: 'none', name: 'Billing only', desc: 'Do not reduce or check stock. Best for services or shops maintaining stock elsewhere.' },
          { id: 'warn', name: 'Show stock', desc: 'Maintain stock and warn the cashier, but allow a sale when stock is short.' },
          { id: 'strict', name: 'Control stock', desc: 'Maintain stock and stop billing above the available quantity.' },
        ]" :key="m.id" class="flex cursor-pointer gap-3 rounded-xl border-2 p-4 transition-all"
          :class="stockMode === m.id ? 'border-primary-500 bg-primary-50 dark:bg-primary-900/20' : 'border-gray-200 dark:border-slate-600'">
          <input v-model="stockMode" type="radio" :value="m.id" class="mt-0.5" />
          <div>
            <p class="text-sm font-bold text-gray-800 dark:text-slate-200">{{ m.name }}</p>
            <p class="text-xs text-gray-500 dark:text-slate-400 mt-0.5">{{ m.desc }}</p>
          </div>
        </label>
        <label class="flex gap-3 rounded-xl border-2 p-4 transition-all cursor-pointer"
          :class="stockAdvanced ? 'border-primary-500 bg-primary-50 dark:bg-primary-900/20' : 'border-gray-200 dark:border-slate-600'">
          <input v-model="stockAdvanced" type="checkbox" class="mt-0.5" />
          <div>
            <p class="text-sm font-bold text-gray-800 dark:text-slate-200">Show advanced trade fields</p>
            <p class="text-xs text-gray-500 dark:text-slate-400 mt-0.5">Batch, expiry and serial / IMEI fields for medical, food and electronics shops.</p>
          </div>
        </label>
        <button @click="saveStockSettings" :disabled="stockSaving" class="btn-primary btn-sm">
          {{ stockSaving ? 'Saving…' : 'Save Stock Settings' }}
        </button>
      </div>
    </template>

    <!-- GST & Tax -->
    <template v-if="!loading && activeTab === 'gst'">
      <div class="card card-body space-y-4">
        <div>
          <h2 class="section-title mb-0">GST Registration Details</h2>
          <p class="text-xs text-gray-400 mt-0.5">This appears on all your bills for GST compliance</p>
        </div>
        <div>
          <label class="form-label">Your GST Number (GSTIN)</label>
          <input v-model="gstForm.gstin" type="text" class="form-input font-mono uppercase" placeholder="e.g. 27AABCU9603R1Z6" maxlength="15" style="text-transform:uppercase" />
          <p class="text-xs text-gray-400 mt-1">15-character number from your GST registration certificate</p>
        </div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div>
            <label class="form-label">PAN Number</label>
            <input v-model="gstForm.pan" type="text" class="form-input font-mono uppercase" placeholder="e.g. AABCU9603R" maxlength="10" style="text-transform:uppercase" />
          </div>
          <div>
            <label class="form-label">CIN <span class="text-gray-400 font-normal">(companies only)</span></label>
            <input v-model="gstForm.cin" type="text" class="form-input" placeholder="U74999MH2022PTC000000" />
          </div>
        </div>
        <div class="pt-2">
          <button @click="saveGst" :disabled="saving" class="btn-primary w-full sm:w-auto">
            {{ saving ? 'Saving…' : 'Save GST Details' }}
          </button>
        </div>
      </div>
    </template>

    <!-- E-way Bill credentials (inside GST tab) -->
    <div v-if="!loading && activeTab === 'gst'" class="card card-body space-y-4 mt-4">
      <div>
        <div class="flex items-center gap-2">
          <div class="w-7 h-7 rounded-lg bg-indigo-50 flex items-center justify-center shrink-0">
            <svg class="w-4 h-4 text-indigo-600" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" d="M9 12l2 2 4-4m5.618-4.016A11.955 11.955 0 0112 2.944a11.955 11.955 0 01-8.618 3.04A12.02 12.02 0 003 9c0 5.591 3.824 10.29 9 11.622 5.176-1.332 9-6.03 9-11.622 0-1.042-.133-2.052-.382-3.016z"/>
            </svg>
          </div>
          <h2 class="section-title mb-0">E-way Bill Portal Login</h2>
        </div>
        <p class="text-xs text-gray-400 mt-1.5">
          Your login credentials for <span class="font-medium text-gray-600">ewaybillgst.gov.in</span> — the government EWB portal. Same username and password you use to log in there.
        </p>
      </div>

      <!-- Info banner -->
      <div class="flex items-start gap-3 bg-blue-50 border border-blue-100 rounded-xl px-4 py-3">
        <svg class="w-4 h-4 text-blue-500 mt-0.5 shrink-0" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" d="M13 16h-1v-4h-1m1-4h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z"/>
        </svg>
        <p class="text-xs text-blue-700 leading-relaxed">
          No new registration needed. If you're GST registered, you already have an EWB portal login. If not, register free at <span class="font-semibold">ewaybillgst.gov.in</span> using your GSTIN.
        </p>
      </div>

      <div>
        <label class="form-label">EWB Portal Username</label>
        <input v-model="ewbForm.ewb_username" type="text" class="form-input" placeholder="Your username on ewaybillgst.gov.in" autocomplete="off" />
      </div>
      <div>
        <label class="form-label">EWB Portal Password</label>
        <div class="relative">
          <input v-model="ewbForm.ewb_password" :type="ewbPasswordVisible ? 'text' : 'password'"
            class="form-input pr-10" :placeholder="ewbPasswordSaved ? 'Saved. Leave blank to keep it' : 'Your password'" autocomplete="new-password" />
          <button type="button" @click="ewbPasswordVisible = !ewbPasswordVisible"
            class="absolute right-3 top-1/2 -translate-y-1/2 text-gray-400 hover:text-gray-600">
            <svg v-if="!ewbPasswordVisible" class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" d="M15 12a3 3 0 11-6 0 3 3 0 016 0z"/><path stroke-linecap="round" stroke-linejoin="round" d="M2.458 12C3.732 7.943 7.523 5 12 5c4.478 0 8.268 2.943 9.542 7-1.274 4.057-5.064 7-9.542 7-4.477 0-8.268-2.943-9.542-7z"/>
            </svg>
            <svg v-else class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" d="M13.875 18.825A10.05 10.05 0 0112 19c-4.478 0-8.268-2.943-9.543-7a9.97 9.97 0 011.563-3.029m5.858.908a3 3 0 114.243 4.243M9.878 9.878l4.242 4.242M9.88 9.88l-3.29-3.29m7.532 7.532l3.29 3.29M3 3l3.59 3.59m0 0A9.953 9.953 0 0112 5c4.478 0 8.268 2.943 9.543 7a10.025 10.025 0 01-4.132 5.411m0 0L21 21"/>
            </svg>
          </button>
        </div>
        <p class="text-xs text-gray-400 mt-1">Stored securely. Used only to generate E-way Bills on your behalf.</p>
      </div>

      <div v-if="ewbSuccess" class="text-sm text-success-700 bg-success-50 rounded-lg px-4 py-3 border border-success-200">{{ ewbSuccess }}</div>
      <div v-if="ewbError"   class="text-sm text-danger-600 bg-danger-50 rounded-lg px-4 py-3">{{ ewbError }}</div>

      <div class="pt-1">
        <button @click="saveEwb" :disabled="ewbSaving" class="btn-primary w-full sm:w-auto">
          {{ ewbSaving ? 'Saving…' : 'Save EWB Credentials' }}
        </button>
      </div>
    </div>

    <!-- Bank & UPI -->
    <template v-if="!loading && activeTab === 'bank'">

      <!-- UPI Payment (prominent — most shops only need this) -->
      <div class="card card-body space-y-4">
        <div>
          <h2 class="section-title mb-0">UPI Payment</h2>
          <p class="text-xs text-gray-400 mt-0.5">Customers scan your QR or use your UPI ID to pay directly from their phone</p>
        </div>

        <!-- UPI ID + live QR preview -->
        <div class="flex flex-col sm:flex-row gap-4 items-start">
          <div class="flex-1 space-y-2">
            <label class="form-label">UPI ID</label>
            <input v-model="bankForm.upi_id" @blur="genUpiQr" type="text" class="form-input" placeholder="yourname@okaxis, 9876543210@upi" />
            <p class="text-xs text-gray-400">Your UPI handle — shown on every invoice &amp; printed bill</p>
          </div>
          <!-- Auto-generated QR preview -->
          <div v-if="upiQrGenerated" class="shrink-0 text-center">
            <p class="text-xs text-gray-400 mb-1 font-medium">Preview</p>
            <img :src="upiQrGenerated" class="w-24 h-24 border border-gray-200 rounded-xl" alt="UPI QR preview" />
            <p class="text-[10px] text-gray-400 mt-1">Generated from UPI ID</p>
          </div>
        </div>

        <!-- UPI QR image upload -->
        <div class="border-t border-gray-100 pt-4">
          <p class="text-sm font-semibold text-gray-700 mb-1">Upload Your Bank QR Code <span class="font-normal text-gray-400">(optional)</span></p>
          <p class="text-xs text-gray-400 mb-3">If your bank gave you a printed QR code (PhonePe/GPay merchant QR), upload it here — it replaces the auto-generated one on invoices</p>

          <!-- Has uploaded QR -->
          <div v-if="upiQrCurrent" class="flex items-center gap-4">
            <img :src="upiQrCurrent" class="w-20 h-20 border border-gray-200 rounded-xl object-contain" alt="UPI QR" />
            <div class="space-y-2">
              <p class="text-xs text-emerald-600 font-semibold">QR code uploaded</p>
              <button @click="pickUpiQr" class="text-xs font-medium text-primary-600 hover:text-primary-700 block">Replace image</button>
              <button @click="removeUpiQr" :disabled="upiQrUploading" class="text-xs font-medium text-red-500 hover:text-red-600 block">Remove</button>
            </div>
          </div>

          <!-- No QR yet — upload zone -->
          <div v-else>
            <button @click="pickUpiQr" :disabled="upiQrUploading"
              class="flex items-center gap-3 border-2 border-dashed border-gray-200 rounded-xl px-5 py-4 w-full sm:w-auto hover:border-primary-300 hover:bg-primary-50 transition-colors text-left">
              <div class="w-10 h-10 rounded-full bg-gray-100 flex items-center justify-center shrink-0">
                <svg v-if="!upiQrUploading" class="w-5 h-5 text-gray-400" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24">
                  <path stroke-linecap="round" stroke-linejoin="round" d="M4 16v1a3 3 0 003 3h10a3 3 0 003-3v-1m-4-8l-4-4m0 0L8 8m4-4v12"/>
                </svg>
                <svg v-else class="w-5 h-5 text-primary-400 animate-spin" fill="none" viewBox="0 0 24 24">
                  <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"/>
                  <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"/>
                </svg>
              </div>
              <div>
                <p class="text-sm font-semibold text-gray-700">{{ upiQrUploading ? 'Uploading…' : 'Upload QR Image' }}</p>
                <p class="text-xs text-gray-400">PNG or JPEG, max 2 MB</p>
              </div>
            </button>
          </div>
          <input ref="upiQrFileInput" type="file" accept="image/png,image/jpeg,image/jpg" class="hidden" @change="onUpiQrFile" />
        </div>

        <div class="pt-2">
          <button @click="saveBank" :disabled="saving" class="btn-primary w-full sm:w-auto">
            {{ saving ? 'Saving…' : 'Save UPI Details' }}
          </button>
        </div>
      </div>

      <!-- Bank Account (secondary — for NEFT/cheque customers) -->
      <div class="card card-body space-y-4">
        <div>
          <h2 class="section-title mb-0">Bank Account</h2>
          <p class="text-xs text-gray-400 mt-0.5">For customers who pay via NEFT, RTGS, or cheque — printed on invoices</p>
        </div>
        <div class="grid sm:grid-cols-2 gap-4">
          <div>
            <label class="form-label">Bank Name</label>
            <input v-model="bankForm.bank_name" type="text" class="form-input" placeholder="State Bank of India" />
          </div>
          <div>
            <label class="form-label">Account Number</label>
            <input v-model="bankForm.bank_account_no" type="text" class="form-input" placeholder="0000000000000" />
          </div>
          <div>
            <label class="form-label">IFSC Code</label>
            <input v-model="bankForm.bank_ifsc" type="text" class="form-input" placeholder="SBIN0001234" maxlength="11" style="text-transform:uppercase" />
          </div>
          <div>
            <label class="form-label">Account Holder Name</label>
            <input v-model="bankForm.bank_account_name" type="text" class="form-input" placeholder="Name as per bank records" />
          </div>
        </div>
        <div>
          <button @click="saveBank" :disabled="saving" class="btn-primary w-full sm:w-auto">
            {{ saving ? 'Saving…' : 'Save Bank Details' }}
          </button>
        </div>
      </div>

    </template>

    <!-- Invoice Settings -->
    <template v-if="!loading && activeTab === 'invoice'">
      <div class="card card-body space-y-4">
        <div>
          <h2 class="section-title mb-0">Bill Numbering</h2>
          <p class="text-xs text-gray-400 mt-0.5">The short code that appears at the start of every bill or quotation number</p>
        </div>
        <div class="overflow-x-auto">
          <table class="w-full text-sm">
            <thead>
              <tr class="text-left text-gray-500 border-b">
                <th class="py-2 pr-3 font-medium">Document</th>
                <th class="py-2 pr-3 font-medium">Prefix</th>
                <th class="py-2 pr-3 font-medium">Next Number</th>
                <th class="py-2 font-medium">Preview</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(label, type) in { invoice: 'Invoice', quote: 'Quote', credit_note: 'Credit Note', po: 'Purchase Order', dc: 'Delivery Challan', pi: 'Purchase Bill', pr: 'Purchase Return' }" :key="type" class="border-b border-gray-100">
                <td class="py-2.5 pr-3 text-gray-700">{{ label }}</td>
                <td class="py-2.5 pr-3"><input v-model="sequences[type].prefix" type="text" class="form-input w-20 text-center uppercase" /></td>
                <td class="py-2.5 pr-3"><input v-model.number="sequences[type].next_number" type="number" min="1" class="form-input w-24" placeholder="1" /></td>
                <td class="py-2.5 text-gray-400 text-xs font-mono">{{ sequences[type].prefix }}/{{ new Date().getFullYear() }}-{{ String(new Date().getFullYear()+1).slice(2) }}/{{ String(sequences[type].next_number || 1).padStart(sequences[type].padding || 4, '0') }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <p class="text-xs text-gray-400">Set "Next Number" to continue from your previous billing software. e.g. if your last bill was #500, set next number to 501.</p>
        <div>
          <button @click="saveSequences" :disabled="seqSaving" class="btn-primary w-full sm:w-auto">
            {{ seqSaving ? 'Saving…' : 'Save Number Settings' }}
          </button>
        </div>
        <div>
          <h2 class="section-title mb-0 pt-2">Default message on invoices</h2>
          <p class="text-xs text-gray-400 mt-0.5">These are pre-filled every time you create a new bill</p>
        </div>
        <div>
          <label class="form-label">Message to Customer <span class="text-gray-400 font-normal">(printed at bottom)</span></label>
          <textarea v-model="invoiceForm.invoice_notes" rows="3" class="form-textarea" placeholder="e.g. Thank you for your business!"></textarea>
        </div>
        <div>
          <label class="form-label">Terms & Conditions</label>
          <textarea v-model="invoiceForm.invoice_terms" rows="3" class="form-textarea" placeholder="e.g. Payment due within 30 days."></textarea>
        </div>
        <div class="pt-2">
          <button @click="saveInvoice" :disabled="saving" class="btn-primary w-full sm:w-auto">
            {{ saving ? 'Saving…' : 'Save invoice settings' }}
          </button>
        </div>
        <div class="pt-4 border-t border-gray-100">
          <h2 class="section-title mb-0">Invoice Print Columns</h2>
          <p class="text-xs text-gray-400 mt-0.5">Choose which columns appear on your printed invoices and PDFs</p>
        </div>
        <div class="grid grid-cols-2 sm:grid-cols-4 gap-3">
          <label v-for="(label, key) in printColumnLabels" :key="key" class="flex items-center gap-2 text-sm text-gray-700 cursor-pointer">
            <input v-model="printColumns[key]" type="checkbox" class="h-4 w-4 rounded border-gray-300 text-primary-600 focus:ring-primary-500" />
            {{ label }}
          </label>
        </div>
        <div class="pt-2">
          <button @click="savePrintColumns" :disabled="printColSaving" class="btn-primary w-full sm:w-auto">
            {{ printColSaving ? 'Saving…' : 'Save Print Settings' }}
          </button>
        </div>
      </div>
    </template>

    <!-- Tax Rates -->
    <template v-if="!loading && activeTab === 'tax_rates'">
      <div class="card">
        <div class="px-5 py-4 border-b border-gray-100 flex items-center justify-between">
          <h2 class="section-title mb-0">Tax Rates</h2>
          <button @click="openAddTax" class="btn-primary btn-sm">+ Add Rate</button>
        </div>
        <div v-if="!taxRates.length" class="p-8 text-center text-gray-400 text-sm">No tax rates defined</div>
        <div v-else class="divide-y divide-gray-100">
          <div v-for="t in taxRates" :key="t.id" class="flex items-center justify-between px-5 py-3">
            <div>
              <p class="font-medium text-gray-800">{{ t.name }}</p>
              <p class="text-xs text-gray-400">{{ t.rate }}%</p>
            </div>
            <div class="flex items-center gap-3">
              <button v-if="!t.is_default" @click="setDefaultTax(t.id)"
                class="text-xs text-primary-600 hover:underline">Set Default</button>
              <span v-else class="text-xs text-success-600 font-medium">Default</span>
              <button @click="openEditTax(t)" class="text-gray-400 hover:text-primary-600 p-1">
                <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M11 5H6a2 2 0 00-2 2v11a2 2 0 002 2h11a2 2 0 002-2v-5m-1.414-9.414a2 2 0 112.828 2.828L11.828 15H9v-2.828l8.586-8.586z"/></svg>
              </button>
              <button @click="taxDeleteTarget = t" class="text-gray-400 hover:text-danger-600 p-1">
                <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16"/></svg>
              </button>
            </div>
          </div>
        </div>
      </div>

      <!-- Tax Rate modal -->
      <div v-if="taxModal" class="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/40">
        <div class="bg-white rounded-2xl w-full max-w-sm shadow-xl">
          <div class="px-5 py-4 border-b border-gray-100 flex items-center justify-between">
            <h3 class="font-semibold text-gray-800">{{ taxEditingId ? 'Edit Tax Rate' : 'Add Tax Rate' }}</h3>
            <button @click="taxModal = false" class="text-gray-400 hover:text-gray-600">✕</button>
          </div>
          <div class="p-5 space-y-4">
            <div>
              <label class="form-label">Name *</label>
              <input v-model="taxForm.name" type="text" class="form-input" placeholder="e.g. GST 18%" />
            </div>
            <div>
              <label class="form-label">Rate (%) *</label>
              <input v-model="taxForm.rate" type="number" min="0" max="100" step="0.01" class="form-input" placeholder="18" />
            </div>
            <div class="flex items-center gap-3">
              <button type="button" @click="taxForm.is_default = !taxForm.is_default"
                class="relative inline-flex h-6 w-11 items-center rounded-full transition-colors"
                :class="taxForm.is_default ? 'bg-primary-600' : 'bg-gray-200'">
                <span class="inline-block h-4 w-4 transform rounded-full bg-white shadow transition-transform"
                  :class="taxForm.is_default ? 'translate-x-6' : 'translate-x-1'"></span>
              </button>
              <span class="text-sm text-gray-600">Set as default</span>
            </div>
            <div v-if="taxError" class="text-sm text-danger-500 bg-danger-50 rounded-lg px-3 py-2">{{ taxError }}</div>
          </div>
          <div class="px-5 pb-5 flex gap-3">
            <button @click="taxModal = false" class="btn-outline flex-1">Cancel</button>
            <button @click="saveTax" :disabled="taxSaving" class="btn-primary flex-1">
              {{ taxSaving ? 'Saving…' : taxEditingId ? 'Update' : 'Add Rate' }}
            </button>
          </div>
        </div>
      </div>

      <!-- Tax delete confirm -->
      <div v-if="taxDeleteTarget" class="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/40">
        <div class="bg-white rounded-2xl w-full max-w-sm shadow-xl p-6 space-y-4">
          <h3 class="font-semibold text-gray-900">Delete Tax Rate?</h3>
          <p class="text-sm text-gray-600">Delete <strong>{{ taxDeleteTarget.name }}</strong>?</p>
          <div class="flex gap-3">
            <button @click="taxDeleteTarget = null" class="btn-outline flex-1" :disabled="taxDeleting">Cancel</button>
            <button @click="confirmDeleteTax" :disabled="taxDeleting" class="btn-primary flex-1 bg-danger-600 hover:bg-danger-700 border-danger-600">
              {{ taxDeleting ? 'Deleting…' : 'Delete' }}
            </button>
          </div>
        </div>
      </div>
    </template>

    <!-- Team -->
    <template v-if="!loading && activeTab === 'team'">
      <div class="space-y-4">

        <!-- Header -->
        <div class="flex items-center justify-between">
          <div>
            <h2 class="section-title mb-0">Team Members</h2>
            <p class="text-xs text-gray-400 mt-0.5">Manage who has access to this business</p>
          </div>
          <button v-if="can('team')" @click="openStaffModal"
            class="btn btn-primary flex items-center gap-2 text-sm">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M12 4v16m8-8H4"/></svg>
            Add Staff
          </button>
        </div>

        <div v-if="teamError" class="text-sm text-danger-600 bg-danger-50 rounded-xl px-4 py-3 border border-danger-200">{{ teamError }}</div>

        <!-- Members List -->
        <div class="card border-0 overflow-hidden">
          <div v-if="teamLoading" class="p-8 text-center text-gray-400 text-sm">Loading...</div>
          <div v-else class="divide-y divide-gray-50">
            <div v-for="m in teamMembers" :key="m.id" class="flex items-center gap-4 px-5 py-4">
              <div class="w-10 h-10 rounded-full bg-primary-50 flex items-center justify-center shrink-0 text-primary-700 font-extrabold text-sm">
                {{ m.name?.charAt(0)?.toUpperCase() }}
              </div>
              <div class="flex-1 min-w-0">
                <p class="font-bold text-gray-900 text-sm truncate">{{ m.name }}</p>
                <p class="text-xs text-gray-500 truncate">{{ m.email }}</p>
              </div>
              <!-- Role badge / selector -->
              <span v-if="m.role === 'owner'"
                class="text-[10px] font-extrabold uppercase px-2.5 py-1 rounded-full tracking-wider"
                :class="ROLE_COLORS[m.role]">
                {{ ROLE_LABELS[m.role] }}
              </span>
              <template v-else-if="can('team')">
                <select :value="m.role"
                  :disabled="roleChanging === m.id"
                  @change="changeRole(m, $event.target.value)"
                  class="text-xs font-bold rounded-xl border border-gray-100 px-2 py-1.5 bg-gray-50 focus:outline-none focus:ring-2 focus:ring-primary-300 cursor-pointer">
                  <option value="admin">Admin</option>
                  <option value="accountant">Accountant</option>
                  <option value="staff">Staff</option>
                </select>
                <!-- Permissions button (not for admin — they have full access) -->
                <button v-if="m.role !== 'admin'" @click="openPermEditor(m)"
                  class="text-[10px] font-bold text-primary-600 hover:text-primary-700 bg-primary-50 hover:bg-primary-100 px-2.5 py-1.5 rounded-lg transition-colors whitespace-nowrap"
                  title="Edit permissions">
                  Permissions
                </button>
              </template>
              <span v-else class="text-[10px] font-extrabold uppercase px-2.5 py-1 rounded-full tracking-wider" :class="ROLE_COLORS[m.role]">
                {{ ROLE_LABELS[m.role] }}
              </span>
              <!-- Remove button -->
              <button v-if="can('team') && m.role !== 'owner'"
                @click="removeTarget = m.id"
                class="ml-1 w-8 h-8 rounded-full hover:bg-red-50 flex items-center justify-center text-gray-300 hover:text-red-500 transition-colors shrink-0">
                <svg class="w-4 h-4" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M6 18L18 6M6 6l12 12"/></svg>
              </button>
            </div>
            <div v-if="!teamLoading && !teamMembers.length" class="p-8 text-center text-gray-400 text-sm">No members found.</div>
          </div>
        </div>

        <!-- Role Reference Card -->
        <div class="card card-body bg-gray-50 border-gray-100">
          <p class="text-xs font-bold text-gray-600 mb-3">Role Guide</p>
          <div class="space-y-2 text-xs text-gray-600">
            <div class="flex items-start gap-2"><span class="font-bold text-violet-700 w-20 shrink-0">Owner</span><span>Full access to everything. Cannot be removed or changed.</span></div>
            <div class="flex items-start gap-2"><span class="font-bold text-blue-700 w-20 shrink-0">Admin</span><span>Full access. Can manage staff. Cannot delete business.</span></div>
            <div class="flex items-start gap-2"><span class="font-bold text-amber-700 w-20 shrink-0">Accountant</span><span>Custom permissions. Owner configures which pages and actions are allowed.</span></div>
            <div class="flex items-start gap-2"><span class="font-bold text-gray-600 w-20 shrink-0">Staff</span><span>Custom permissions. Owner configures which pages and actions are allowed.</span></div>
          </div>
        </div>
      </div>

      <!-- Create Staff Modal -->
      <div v-if="staffModal" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4 backdrop-blur-sm">
        <div class="bg-white rounded-2xl shadow-xl max-w-lg w-full max-h-[90vh] flex flex-col overflow-hidden">
          <div class="px-6 pt-5 pb-3 border-b border-gray-100">
            <h3 class="text-lg font-extrabold text-gray-900">Add Staff Member</h3>
          </div>
          <div class="px-6 py-4 space-y-4 overflow-y-auto flex-1">
            <div class="grid grid-cols-2 gap-3">
              <div class="col-span-2 sm:col-span-1">
                <label class="form-label">Full Name</label>
                <input v-model="staffForm.name" type="text" class="form-input" placeholder="Staff name" />
              </div>
              <div class="col-span-2 sm:col-span-1">
                <label class="form-label">Role</label>
                <select v-model="staffForm.role" class="form-input" @change="onRoleChange">
                  <option value="admin">Admin - full access</option>
                  <option value="accountant">Accountant</option>
                  <option value="staff">Staff</option>
                </select>
              </div>
            </div>
            <div>
              <label class="form-label">Email (Login ID)</label>
              <input v-model="staffForm.email" type="email" class="form-input" placeholder="staff@example.com" />
            </div>
            <div>
              <label class="form-label">Password</label>
              <input v-model="staffForm.password" type="text" class="form-input" placeholder="Min 6 characters" />
            </div>
            <!-- Permission matrix for non-admin roles -->
            <div v-if="staffForm.role !== 'admin'">
              <label class="form-label mb-2">Permissions</label>
              <div class="bg-gray-50 rounded-xl p-3 overflow-x-auto">
                <table class="w-full text-xs">
                  <thead>
                    <tr class="text-gray-500">
                      <th class="text-left py-1.5 pr-3 font-semibold">Module</th>
                      <th class="text-center py-1.5 px-2 font-semibold w-14">View</th>
                      <th class="text-center py-1.5 px-2 font-semibold w-14">Create</th>
                      <th class="text-center py-1.5 px-2 font-semibold w-14">Edit</th>
                      <th class="text-center py-1.5 px-2 font-semibold w-14">Delete</th>
                    </tr>
                  </thead>
                  <tbody>
                    <tr v-for="p in PAGE_PERMISSIONS" :key="p.key" class="border-t border-gray-100/80 hover:bg-white">
                      <td class="py-1.5 pr-3 text-gray-700 font-medium">{{ p.label }}</td>
                      <td class="text-center py-1.5 px-2">
                        <input type="checkbox" :checked="staffForm.permissions.includes(p.key)"
                          @change="togglePerm(staffForm.permissions, p.key)"
                          class="w-3.5 h-3.5 rounded border-gray-300 text-primary-600 focus:ring-primary-500 cursor-pointer" />
                      </td>
                      <template v-if="hasAction(p.key)">
                        <td v-for="a in ACTIONS" :key="a.key" class="text-center py-1.5 px-2">
                          <input type="checkbox"
                            :checked="staffForm.permissions.includes(p.key + '.' + a.key)"
                            :disabled="!staffForm.permissions.includes(p.key)"
                            @change="togglePerm(staffForm.permissions, p.key + '.' + a.key)"
                            class="w-3.5 h-3.5 rounded border-gray-300 text-primary-600 focus:ring-primary-500 cursor-pointer disabled:opacity-30" />
                        </td>
                      </template>
                      <template v-else>
                        <td colspan="3" class="text-center py-1.5 px-2 text-gray-300 text-[10px]">-</td>
                      </template>
                    </tr>
                  </tbody>
                </table>
              </div>
            </div>
            <div v-if="teamError" class="text-sm text-danger-600 bg-danger-50 rounded-lg px-3 py-2">{{ teamError }}</div>
          </div>
          <div class="px-6 py-4 border-t border-gray-100 flex gap-3">
            <button @click="staffModal = false" class="btn bg-gray-100 text-gray-700 hover:bg-gray-200 flex-1 border-0">Cancel</button>
            <button @click="createStaff" :disabled="creatingStaff || !staffForm.name || !staffForm.email || !staffForm.password" class="btn btn-primary flex-1">
              {{ creatingStaff ? 'Creating...' : 'Create Account' }}
            </button>
          </div>
        </div>
      </div>

      <!-- Edit Permissions Modal -->
      <div v-if="permEditTarget" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4 backdrop-blur-sm">
        <div class="bg-white rounded-2xl shadow-xl max-w-lg w-full max-h-[90vh] flex flex-col overflow-hidden">
          <div class="px-6 pt-5 pb-3 border-b border-gray-100">
            <h3 class="text-lg font-extrabold text-gray-900">Permissions - {{ permEditTarget.name }}</h3>
            <p class="text-xs text-gray-500 mt-1">{{ permEditTarget.email }} · {{ ROLE_LABELS[permEditTarget.role] }}</p>
          </div>
          <div class="px-6 py-4 overflow-y-auto flex-1">
            <div class="bg-gray-50 rounded-xl p-3 overflow-x-auto">
              <table class="w-full text-xs">
                <thead>
                  <tr class="text-gray-500">
                    <th class="text-left py-1.5 pr-3 font-semibold">Module</th>
                    <th class="text-center py-1.5 px-2 font-semibold w-14">View</th>
                    <th class="text-center py-1.5 px-2 font-semibold w-14">Create</th>
                    <th class="text-center py-1.5 px-2 font-semibold w-14">Edit</th>
                    <th class="text-center py-1.5 px-2 font-semibold w-14">Delete</th>
                  </tr>
                </thead>
                <tbody>
                  <tr v-for="p in PAGE_PERMISSIONS" :key="p.key" class="border-t border-gray-100/80 hover:bg-white">
                    <td class="py-1.5 pr-3 text-gray-700 font-medium">{{ p.label }}</td>
                    <td class="text-center py-1.5 px-2">
                      <input type="checkbox" :checked="permEditPerms.includes(p.key)"
                        @change="togglePerm(permEditPerms, p.key)"
                        class="w-3.5 h-3.5 rounded border-gray-300 text-primary-600 focus:ring-primary-500 cursor-pointer" />
                    </td>
                    <template v-if="hasAction(p.key)">
                      <td v-for="a in ACTIONS" :key="a.key" class="text-center py-1.5 px-2">
                        <input type="checkbox"
                          :checked="permEditPerms.includes(p.key + '.' + a.key)"
                          :disabled="!permEditPerms.includes(p.key)"
                          @change="togglePerm(permEditPerms, p.key + '.' + a.key)"
                          class="w-3.5 h-3.5 rounded border-gray-300 text-primary-600 focus:ring-primary-500 cursor-pointer disabled:opacity-30" />
                      </td>
                    </template>
                    <template v-else>
                      <td colspan="3" class="text-center py-1.5 px-2 text-gray-300 text-[10px]">-</td>
                    </template>
                  </tr>
                </tbody>
              </table>
            </div>
            <!-- Shop/Location Assignment -->
            <div v-if="allLocations.length > 1" class="mt-4">
              <h4 class="text-xs font-bold text-gray-700 mb-2">Assigned Shops</h4>
              <p class="text-[10px] text-gray-400 mb-2">Leave all unchecked to allow access to all shops.</p>
              <div class="bg-gray-50 rounded-xl p-3 flex flex-wrap gap-2">
                <label v-for="loc in allLocations" :key="loc.id" class="flex items-center gap-1.5 bg-white rounded-lg px-3 py-1.5 border border-gray-100 cursor-pointer hover:border-primary-300 text-xs"
                  :class="permEditLocations.includes(loc.id) ? 'border-primary-400 bg-primary-50' : ''">
                  <input type="checkbox" :checked="permEditLocations.includes(loc.id)"
                    @change="permEditLocations.includes(loc.id) ? permEditLocations.splice(permEditLocations.indexOf(loc.id), 1) : permEditLocations.push(loc.id)"
                    class="w-3.5 h-3.5 rounded border-gray-300 text-primary-600 focus:ring-primary-500 cursor-pointer" />
                  <span class="font-medium text-gray-700">{{ loc.name }}</span>
                  <span class="text-[10px] text-gray-400 capitalize">{{ loc.type }}</span>
                </label>
              </div>
            </div>
            <div v-if="teamError" class="text-sm text-danger-600 bg-danger-50 rounded-lg px-3 py-2 mt-3">{{ teamError }}</div>
          </div>
          <div class="px-6 py-4 border-t border-gray-100 flex gap-3">
            <button @click="permEditTarget = null" class="btn bg-gray-100 text-gray-700 hover:bg-gray-200 flex-1 border-0">Cancel</button>
            <button @click="savePermissions" :disabled="permSaving" class="btn btn-primary flex-1">
              {{ permSaving ? 'Saving...' : 'Save Permissions' }}
            </button>
          </div>
        </div>
      </div>

      <!-- Remove confirmation -->
      <div v-if="removeTarget" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4 backdrop-blur-sm">
        <div class="bg-white rounded-2xl shadow-xl max-w-sm w-full p-6 space-y-4 text-center">
          <h3 class="text-lg font-extrabold text-gray-900">Remove Member?</h3>
          <p class="text-sm text-gray-500">They will lose access to this business immediately.</p>
          <div class="flex gap-3 pt-2">
            <button @click="removeTarget = null" class="btn bg-gray-100 text-gray-700 hover:bg-gray-200 flex-1 border-0" :disabled="!!removing">Cancel</button>
            <button @click="confirmRemove" class="btn bg-danger-600 text-white hover:bg-danger-700 flex-1 border-0" :disabled="!!removing">
              {{ removing ? 'Removing...' : 'Remove' }}
            </button>
          </div>
        </div>
      </div>
    </template>

    <!-- My Profile -->
    <template v-if="!loading && activeTab === 'profile'">
      <div class="card card-body space-y-4">
        <div>
          <h2 class="section-title mb-0">My Profile</h2>
          <p class="text-xs text-gray-400 mt-0.5">Update your personal name and contact number</p>
        </div>
        <div>
          <label class="form-label">Full Name *</label>
          <input v-model="profileForm.name" type="text" class="form-input" placeholder="Your full name" />
        </div>
        <div>
          <label class="form-label">Mobile <span class="text-gray-400 font-normal">(optional)</span></label>
          <input v-model="profileForm.mobile" type="tel" class="form-input" placeholder="e.g. 9876543210" />
        </div>
        <div>
          <label class="form-label">Email</label>
          <input :value="authStore.user?.email" type="email" class="form-input bg-gray-50 text-gray-400 cursor-not-allowed" disabled />
          <p class="text-[11px] text-gray-400 mt-1">Email cannot be changed here. Contact support if needed.</p>
        </div>
        <div v-if="profileSuccess" class="text-sm text-success-700 bg-success-50 rounded-lg px-4 py-3 border border-success-200">{{ profileSuccess }}</div>
        <div v-if="profileError"   class="text-sm text-danger-600 bg-danger-50 rounded-lg px-4 py-3">{{ profileError }}</div>
        <div class="pt-2">
          <button @click="saveProfile" :disabled="profileSaving" class="btn-primary w-full sm:w-auto">
            {{ profileSaving ? 'Saving…' : 'Save Profile' }}
          </button>
        </div>
      </div>
    </template>

    <!-- Password -->
    <template v-if="!loading && activeTab === 'password'">
      <div class="card card-body space-y-4">
        <div>
          <h2 class="section-title mb-0">Change Your Password</h2>
          <p class="text-xs text-gray-400 mt-0.5">Keep your account secure by using a strong password</p>
        </div>
        <div>
          <label class="form-label">Your Current Password</label>
          <input v-model="pwForm.current_password" type="password" class="form-input" placeholder="Enter your current password" />
        </div>
        <div>
          <label class="form-label">New Password</label>
          <input v-model="pwForm.password" type="password" class="form-input" placeholder="At least 8 characters" />
        </div>
        <div>
          <label class="form-label">Confirm New Password</label>
          <input v-model="pwForm.password_confirmation" type="password" class="form-input" placeholder="Type the new password again" />
        </div>
        <div v-if="pwSuccess" class="text-sm text-success-700 bg-success-50 rounded-lg px-4 py-3 border border-success-200">{{ pwSuccess }}</div>
        <div v-if="pwError"   class="text-sm text-danger-600 bg-danger-50 rounded-lg px-4 py-3">{{ pwError }}</div>
        <div class="pt-2">
          <button @click="changePassword" :disabled="pwSaving" class="btn-primary w-full sm:w-auto">
            {{ pwSaving ? 'Changing…' : 'Update Password' }}
          </button>
        </div>
      </div>
    </template>
      </div> <!-- End Active Tab Content Wrapper -->
    </div> <!-- End Right Pane -->
  </div>
</template>
