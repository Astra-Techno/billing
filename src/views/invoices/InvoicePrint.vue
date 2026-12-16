<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import api, { item, list, task } from '../../api'
import { useAuthStore } from '../../stores/auth'
import { inr } from '../../utils/currency'
import { fmtDateShort } from '../../utils/date'
import { invoiceTypeLabel } from '../../utils/invoice'
import QRCode from 'qrcode'

const route    = useRoute()
const router   = useRouter()
const invoice  = ref(null)
const business = ref(null)
const items    = ref([])
const loading  = ref(true)
const error    = ref('')
const qrDataUrl = ref('')
const isMobile = /Android|iPhone|iPad|iPod/i.test(navigator.userAgent)
const isAndroidBluetooth = /Android/i.test(navigator.userAgent) && route.query.bluetooth === '1'

function triggerPrint() {
  window.print()
}
function goBack() { router.back() }

async function downloadPdf() {
  const base = import.meta.env.VITE_API_URL || '/api'
  const url = `${base}/invoice/${invoice.value.id}/pdf`
  try {
    const res = await fetch(url, {
      headers: { 'Authorization': 'Bearer ' + useAuthStore().token }
    })
    if (!res.ok) throw new Error('PDF failed')
    const blob = await res.blob()
    const now = new Date(), dd = String(now.getDate()).padStart(2,'0'), mm = String(now.getMonth()+1).padStart(2,'0'), yy = now.getFullYear(), hh = String(now.getHours()).padStart(2,'0'), mi = String(now.getMinutes()).padStart(2,'0')
    const pdfFile = new File([blob], `${(invoice.value.number || 'invoice-' + invoice.value.id).replace(/[/\\]/g, '-')}_${dd}-${mm}-${yy}_${hh}-${mi}.pdf`, { type: 'application/pdf' })
    if (isMobile && navigator.canShare && navigator.canShare({ files: [pdfFile] })) {
      await navigator.share({ files: [pdfFile], title: `Invoice ${invoice.value.number || ''}` })
      return
    }
    const blobUrl = URL.createObjectURL(blob)
    if (isMobile) {
      window.open(blobUrl, '_blank')
    } else {
      const a = document.createElement('a')
      a.href = blobUrl
      a.download = pdfFile.name
      a.click()
    }
    setTimeout(() => URL.revokeObjectURL(blobUrl), 10000)
  } catch { /* silent */ }
}

// Template: classic (default), modern, minimal
const tpl = computed(() => route.query.tpl || localStorage.getItem('invoiceTemplate') || 'classic')
const paper = computed(() => route.query.paper || localStorage.getItem('invoicePaper') || 'a4')
const isReceipt = computed(() => paper.value === 'thermal58' || paper.value === 'thermal80')
const effectiveTpl = computed(() => tpl.value)

// Effective seller GSTIN / address — location overrides business
const sellerGstin = computed(() => invoice.value?.location_gstin || business.value?.gstin || '')
const sellerAddress = computed(() => {
  if (invoice.value?.location_address) {
    return [invoice.value.location_address, invoice.value.location_city, invoice.value.location_state_name, invoice.value.location_pincode].filter(Boolean).join(', ')
  }
  return [business.value?.address_line1, business.value?.address_line2, business.value?.city, business.value?.state_name, business.value?.pincode].filter(Boolean).join(', ')
})

const clientAddressLines = computed(() => {
  const inv = invoice.value
  if (!inv) return []
  const lines = []
  if (inv.client_address1) lines.push(inv.client_address1)
  if (inv.client_address2) lines.push(inv.client_address2)
  const cityLine = [inv.client_city, inv.client_state_name].filter(Boolean).join(', ')
  const withPin = inv.client_pincode ? (cityLine ? `${cityLine} - ${inv.client_pincode}` : inv.client_pincode) : cityLine
  if (withPin) lines.push(withPin)
  return lines
})
const clientAddress = computed(() => clientAddressLines.value.join(', '))

// Print modes: normal, dc (delivery challan — no prices), proforma
const mode = computed(() => route.query.mode || 'normal')
const isDC = computed(() => mode.value === 'dc')
const isProforma = computed(() => mode.value === 'proforma')

const invoiceTitle = computed(() => {
  if (isDC.value) return 'Delivery Challan'
  if (isProforma.value) return 'Proforma Invoice'
  return invoiceTypeLabel(invoice.value?.invoice_type)
})

const isGst = computed(() => !isDC.value && invoice.value?.invoice_type !== 'bill_of_supply')
const hasItemDiscount = computed(() => items.value.some(it => parseFloat(it.discount_pct || 0) > 0))

// Print column visibility (loaded from business settings)
const pcol = ref({ serial: true, hsn: true, qty: true, unit: true, rate: true, discount: true, taxable: true, amount: true })

// Template style customization (loaded from business settings)
const ts = ref({
  primary_color: '', font: 'sans', logo_size: 56,
  show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true,
})
const tplStyleDefaults = {
  classic:     { primary_color: '#1e3a5f', font: 'sans', logo_size: 56 },
  modern:      { primary_color: '#1a5fd4', font: 'sans', logo_size: 48 },
  minimal:     { primary_color: '#111827', font: 'serif', logo_size: 40 },
  traditional: { primary_color: '#000000', font: 'sans', logo_size: 64 },
}
// Color helpers
function lightenHex(hex, amt) {
  let r = parseInt(hex.slice(1,3),16), g = parseInt(hex.slice(3,5),16), b = parseInt(hex.slice(5,7),16)
  r = Math.min(255, r + Math.round((255-r)*amt)); g = Math.min(255, g + Math.round((255-g)*amt)); b = Math.min(255, b + Math.round((255-b)*amt))
  return `#${r.toString(16).padStart(2,'0')}${g.toString(16).padStart(2,'0')}${b.toString(16).padStart(2,'0')}`
}
const pc = computed(() => ts.value.primary_color || '#1a5fd4')
const pcLight = computed(() => lightenHex(pc.value, 0.85))
const pcLighter = computed(() => lightenHex(pc.value, 0.92))
const pcGrad = computed(() => lightenHex(pc.value, 0.25))
const fontFamily = computed(() => {
  const f = ts.value.font
  if (f === 'serif') return "'Georgia', 'Times New Roman', serif"
  if (f === 'mono') return "'Courier New', monospace"
  return "-apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif"
})
const logoSz = computed(() => (ts.value.logo_size || 56) + 'px')

// Custom label helper — returns user-set label or the default
function lbl(key, fallback) { return ts.value[key] || fallback }

// Collect distinct GST rates for display in totals (e.g. "CGST @9%")
const gstRates = computed(() => {
  const rates = [...new Set(items.value.map(it => parseFloat(it.gst_rate || 0)).filter(r => r > 0))]
  if (rates.length === 1) return { single: true, rate: rates[0], half: rates[0] / 2 }
  return { single: false, rate: 0, half: 0 }
})
function cgstLabel() { return gstRates.value.single ? `CGST @${gstRates.value.half}%` : 'CGST' }
function sgstLabel() { return gstRates.value.single ? `SGST @${gstRates.value.half}%` : 'SGST' }
function igstLabel() { return gstRates.value.single ? `IGST @${gstRates.value.rate}%` : 'IGST' }

function fmtQty(v) { const n = parseFloat(v || 0); return n % 1 === 0 ? n.toLocaleString('en-IN') : parseFloat(n.toFixed(3)).toLocaleString('en-IN') }
function itemTaxable(it) {
  return parseFloat(it.quantity || 0) * parseFloat(it.unit_price || 0) * (1 - parseFloat(it.discount_pct || 0) / 100)
}
function itemAmount(it) {
  return itemTaxable(it) * (1 + parseFloat(it.gst_rate || 0) / 100)
}
const afterItemDiscount = computed(() => items.value.reduce((s, it) => s + itemTaxable(it), 0))
const itemDiscountTotal = computed(() => items.value.reduce((s, it) => {
  const g = parseFloat(it.quantity || 0) * parseFloat(it.unit_price || 0)
  return s + g * (parseFloat(it.discount_pct || 0) / 100)
}, 0))
const invoiceDiscountOnly = computed(() => parseFloat(invoice.value?.discount || 0) - itemDiscountTotal.value)

// HSN-wise tax summary table
const hsnSummary = computed(() => {
  const map = {}
  const st = invoice.value?.supply_type || 'intra'
  for (const it of items.value) {
    const hsn = it.hsn_sac || '—'
    const rate = parseFloat(it.gst_rate || 0)
    const key = `${hsn}_${rate}`
    if (!map[key]) map[key] = { hsn, rate, taxable: 0, cgst: 0, sgst: 0, igst: 0 }
    const taxable = itemTaxable(it)
    map[key].taxable += taxable
    if (st === 'inter') {
      map[key].igst += taxable * rate / 100
    } else {
      map[key].cgst += taxable * rate / 200
      map[key].sgst += taxable * rate / 200
    }
  }
  return Object.values(map)
})
const hsnTaxTotal = computed(() => hsnSummary.value.reduce((s, r) => s + r.cgst + r.sgst + r.igst, 0))

const ones = ['','One','Two','Three','Four','Five','Six','Seven','Eight','Nine',
  'Ten','Eleven','Twelve','Thirteen','Fourteen','Fifteen','Sixteen','Seventeen','Eighteen','Nineteen']
const tens = ['','','Twenty','Thirty','Forty','Fifty','Sixty','Seventy','Eighty','Ninety']
function toW(n) {
  if (!n) return ''
  if (n < 20) return ones[n] + ' '
  if (n < 100) return tens[Math.floor(n/10)] + ' ' + (ones[n%10] ? ones[n%10] + ' ' : '')
  if (n < 1000) return ones[Math.floor(n/100)] + ' Hundred ' + toW(n%100)
  if (n < 100000) return toW(Math.floor(n/1000)) + 'Thousand ' + toW(n%1000)
  if (n < 10000000) return toW(Math.floor(n/100000)) + 'Lakh ' + toW(n%100000)
  return toW(Math.floor(n/10000000)) + 'Crore ' + toW(n%10000000)
}
function amountInWords(amount) {
  const n = Math.round(+amount || 0)
  const p = Math.round(((+amount || 0) - Math.floor(+amount || 0)) * 100)
  let w = (toW(n) || 'Zero ').trim() + ' Rupees'
  if (p > 0) w += ' and ' + toW(p).trim() + ' Paise'
  return w + ' Only'
}

onMounted(async () => {
  document.body.className = `paper-${paper.value}`
  // Roll height comes from the Windows printer driver; CSS sets only the content width.
  const sizes = { a4: 'A4', a3: 'A3', thermal80: 'auto', thermal58: 'auto' }
  const style = document.createElement('style')
  style.textContent = `@page { size: ${sizes[paper.value] || 'A4'}; margin: ${isReceipt.value ? '0' : '10mm'}; }`
  document.head.appendChild(style)
  try {
    const id = route.params.id
    const [invRes, itmRes, bizRes, setRes] = await Promise.all([
      item('Invoice', { id }),
      list('Invoice:items', { invoice_id: id }),
      item('Business'),
      task('Settings', 'get', {}).catch(() => ({ data: { data: {} } })),
    ])
    invoice.value  = invRes.data?.data
    items.value    = itmRes.data?.data || []
    business.value = bizRes.data?.data || null
    // Apply print column settings
    const s = setRes.data?.data || {}
    if (s.print_columns) {
      const pcc = typeof s.print_columns === 'string' ? JSON.parse(s.print_columns) : s.print_columns
      Object.assign(pcol.value, pcc)
    }
    // Apply template style
    if (s.template_style) {
      const allStyles = typeof s.template_style === 'string' ? JSON.parse(s.template_style) : s.template_style
      const tplId = tpl.value || 'classic'
      const defaults = tplStyleDefaults[tplId] || tplStyleDefaults.classic
      const saved = allStyles[tplId] || {}
      Object.assign(ts.value, { primary_color: defaults.primary_color, font: 'sans', logo_size: 56, show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true }, defaults, saved)
    } else {
      const tplId = tpl.value || 'classic'
      const defaults = tplStyleDefaults[tplId] || tplStyleDefaults.classic
      Object.assign(ts.value, { show_signature: true, show_bank: true, show_notes: true, show_terms: true, show_words: true, show_qr: true }, defaults)
    }

    if (invoice.value?.number) {
      const now = new Date()
      const dd = String(now.getDate()).padStart(2,'0'), mm = String(now.getMonth()+1).padStart(2,'0'), yy = now.getFullYear()
      const hh = String(now.getHours()).padStart(2,'0'), mi = String(now.getMinutes()).padStart(2,'0')
      document.title = `${invoice.value.number}_${dd}-${mm}-${yy}_${hh}-${mi}`
    }

    if (business.value?.upi_id && invoice.value) {
      const due = parseFloat(invoice.value.amount_due || 0)
      const upiStr = `upi://pay?pa=${encodeURIComponent(business.value.upi_id)}&pn=${encodeURIComponent(business.value.name || '')}&am=${due > 0 ? due.toFixed(2) : ''}&cu=INR&tn=${encodeURIComponent(invoice.value.number)}`
      try {
        qrDataUrl.value = await QRCode.toDataURL(upiStr, { width: 96, margin: 1, color: { dark: '#111827', light: '#ffffff' } })
      } catch {}
    }
  } catch (e) {
    error.value = 'Could not load invoice. Please ensure you are logged in.'
    loading.value = false
    return
  }
  loading.value = false
  // Auto-print on desktop; on Android Bluetooth auto-trigger print dialog too
  if (!/Android|iPhone|iPad|iPod/i.test(navigator.userAgent) || isAndroidBluetooth) {
    setTimeout(() => triggerPrint(), 300)
  }
})
</script>

<template>
  <div class="print-page">
    <div v-if="loading" class="flex items-center justify-center min-h-screen">
      <div class="w-8 h-8 border-4 border-blue-100 border-t-blue-600 rounded-full animate-spin"></div>
    </div>
    <div v-else-if="error" class="flex items-center justify-center min-h-screen text-red-600 text-sm p-8 text-center">{{ error }}</div>

    <!-- ════════════════════════════════════════════════════════════════ -->
    <!-- TEMPLATE: CLASSIC                                               -->
    <!-- ════════════════════════════════════════════════════════════════ -->
    <div v-else-if="invoice && isReceipt" class="receipt-doc">
      <header class="receipt-header">
        <img v-if="business?.logo" :src="business.logo" alt="" class="receipt-logo" />
        <h1>{{ business?.name || invoice.business_name }}</h1>
        <p v-if="invoice.location_address || business?.address_line1">{{ invoice.location_address ? [invoice.location_address, invoice.location_city, invoice.location_state_name, invoice.location_pincode].filter(Boolean).join(', ') : [business.address_line1, business.address_line2, business.city, business.state_name, business.pincode].filter(Boolean).join(', ') }}</p>
        <p v-if="business?.mobile">Tel: {{ business.mobile }}</p>
        <p v-if="invoice.location_gstin || business?.gstin">GSTIN: {{ invoice.location_gstin || business.gstin }}</p>
      </header>
      <div class="receipt-rule"></div>
      <p class="receipt-title">{{ invoiceTitle }}</p>
      <div class="receipt-pair"><span>No.</span><strong>{{ invoice.number || 'DRAFT' }}</strong></div>
      <div class="receipt-pair"><span>Date</span><span>{{ fmtDateShort(invoice.issue_date) }}</span></div>
      <div v-if="!isDC" class="receipt-pair"><span>Due</span><span>{{ fmtDateShort(invoice.due_date) }}</span></div>
      <div class="receipt-rule"></div>
      <p>Bill to: <strong>{{ invoice.client_name || 'Walk-in Customer' }}</strong></p>
      <p v-if="invoice.client_gstin">Customer GSTIN: {{ invoice.client_gstin }}</p>
      <p v-if="clientAddress">{{ clientAddress }}</p>
      <p v-if="invoice.client_mobile">Mobile: {{ invoice.client_mobile }}</p>
      <div class="receipt-rule"></div>
      <div v-for="(it, idx) in items" :key="it.id || idx" class="receipt-item">
        <strong>{{ idx + 1 }}. {{ it.description }}</strong>
        <p v-if="it.hsn_sac || (isGst && Number(it.gst_rate))"><span v-if="it.hsn_sac">HSN/SAC: {{ it.hsn_sac }}</span><span v-if="it.hsn_sac && isGst && Number(it.gst_rate)"> · </span><span v-if="isGst && Number(it.gst_rate)">GST {{ it.gst_rate }}%</span></p>
        <div class="receipt-pair"><span>{{ fmtQty(it.quantity) }} {{ it.unit || 'Nos' }}<template v-if="!isDC"> × {{ inr(it.unit_price) }}</template></span><strong v-if="!isDC">{{ inr(it.total) }}</strong></div>
      </div>
      <div class="receipt-rule"></div>
      <template v-if="isDC"><div class="receipt-pair"><strong>Total Qty</strong><strong>{{ items.reduce((sum, it) => sum + Number(it.quantity || 0), 0) }}</strong></div></template>
      <template v-else>
        <div class="receipt-pair"><span>Subtotal</span><span>{{ inr(afterItemDiscount) }}</span></div>
        <div v-if="invoiceDiscountOnly > 0" class="receipt-pair"><span>Discount</span><span>-{{ inr(invoiceDiscountOnly) }}</span></div>
        <div v-if="Number(invoice.cgst_total)" class="receipt-pair"><span>{{ cgstLabel() }}</span><span>{{ inr(invoice.cgst_total) }}</span></div>
        <div v-if="Number(invoice.sgst_total)" class="receipt-pair"><span>{{ sgstLabel() }}</span><span>{{ inr(invoice.sgst_total) }}</span></div>
        <div v-if="Number(invoice.igst_total)" class="receipt-pair"><span>{{ igstLabel() }}</span><span>{{ inr(invoice.igst_total) }}</span></div>
        <div class="receipt-rule"></div>
        <div class="receipt-pair receipt-total"><strong>NET Amount</strong><strong>{{ inr(invoice.total) }}</strong></div>
        <div v-if="Number(invoice.amount_paid)" class="receipt-pair"><span>Paid</span><span>{{ inr(invoice.amount_paid) }}</span></div>
        <div v-if="Number(invoice.amount_due)" class="receipt-pair"><strong>Balance Due</strong><strong>{{ inr(invoice.amount_due) }}</strong></div>
      </template>
      <div class="receipt-rule"></div>
      <p v-if="business?.upi_id">UPI: {{ business.upi_id }}</p>
      <img v-if="qrDataUrl && !isDC && Number(invoice.amount_due) > 0" :src="qrDataUrl" alt="UPI payment QR" class="receipt-qr" />
      <p v-if="invoice.notes || business?.invoice_notes">{{ invoice.notes || business.invoice_notes }}</p>
      <p v-if="isProforma">Proforma only — not a tax invoice</p>
      <p class="receipt-thanks">Thank you!</p>
    </div>
    <div v-else-if="invoice && effectiveTpl === 'classic'" class="invoice-doc" :style="{ fontFamily: fontFamily }">
      <!-- Title row -->
      <div class="flex items-center justify-between mb-4 pb-3 border-b-2" :style="{ borderColor: pc }">
        <p class="text-2xl font-black uppercase tracking-widest" :style="{ color: pc }">{{ invoiceTitle }}</p>
        <p class="text-base font-bold text-gray-700">{{ invoice.number || 'DRAFT' }}</p>
      </div>

      <!-- Business info -->
      <div class="flex items-start gap-3 mb-4 pb-3 border-b border-gray-200">
        <img v-if="business?.logo" :src="business.logo" :style="{ width: logoSz, height: logoSz, objectFit: 'contain', borderRadius: '8px', border: '1px solid #f3f4f6', flexShrink: 0 }" alt="logo" />
        <div>
          <p class="text-base font-bold text-gray-900">{{ business?.name || invoice.business_name }}</p>
          <p v-if="business?.address_line1" class="text-xs text-gray-600">{{ business.address_line1 }}<span v-if="business.address_line2">, {{ business.address_line2 }}</span></p>
          <p v-if="business?.city" class="text-xs text-gray-600">{{ [business?.city, business?.state_name, business?.pincode].filter(Boolean).join(', ') }}</p>
          <p v-if="business?.mobile || business?.email" class="text-xs text-gray-600">{{ [business?.mobile, business?.email].filter(Boolean).join(' · ') }}</p>
          <p v-if="sellerGstin" class="text-xs text-gray-600 font-mono">GSTIN: {{ sellerGstin }}</p>
        </div>
      </div>

      <!-- Custom Header Text -->
      <div v-if="ts.custom_header" class="mb-3 text-center">
        <p class="text-xs text-gray-600 italic">{{ ts.custom_header }}</p>
      </div>

      <!-- Bill To + Invoice Details -->
      <div class="grid grid-cols-2 gap-4 mb-4 pb-3 border-b border-gray-200">
        <div>
          <p class="text-[11px] font-bold text-gray-700 uppercase tracking-widest mb-1">{{ lbl('label_bill_to', 'Bill To') }}</p>
          <p class="font-bold text-gray-900 text-sm">{{ invoice.client_name || 'Walk-in Customer' }}</p>
          <p v-if="invoice.client_company" class="text-xs text-gray-600">{{ invoice.client_company }}</p>
          <p v-if="invoice.client_gstin" class="text-xs text-gray-600 font-mono">GSTIN: {{ invoice.client_gstin }}</p>
          <p v-for="(line, li) in clientAddressLines" :key="li" class="text-xs text-gray-600">{{ line }}</p>
          <p v-if="invoice.client_mobile" class="text-xs text-gray-600">Mob: {{ invoice.client_mobile }}</p>
        </div>
        <div>
          <p class="text-[11px] font-bold text-gray-700 uppercase tracking-widest mb-1">{{ isDC ? 'Challan Details' : lbl('label_invoice_details', 'Invoice Details') }}</p>
          <table class="text-xs w-full">
            <tr><td class="text-gray-700 pb-1 pr-3">{{ isDC ? 'Ref Invoice' : 'Invoice No' }}</td><td class="font-semibold text-gray-800">{{ invoice.number || 'DRAFT' }}</td></tr>
            <tr><td class="text-gray-700 pb-1 pr-3">{{ isDC ? 'Challan Date' : 'Invoice Date' }}</td><td class="font-medium text-gray-700">{{ fmtDateShort(invoice.issue_date) }}</td></tr>
            <tr v-if="!isDC"><td class="text-gray-700 pb-1 pr-3">Due Date</td><td class="font-medium text-gray-700">{{ fmtDateShort(invoice.due_date) }}</td></tr>
            <tr><td class="text-gray-700 pr-3">Place of Supply</td><td class="font-medium text-gray-700">{{ invoice.place_of_supply_name || invoice.supply_type }}</td></tr>
          </table>
        </div>
      </div>

      <!-- Items -->
      <table class="w-full text-xs mb-4">
        <thead>
          <tr :style="{ background: pc, color: '#fff' }">
            <th v-if="pcol.serial" class="px-1.5 py-1 text-left font-semibold w-6">#</th>
            <th class="px-1.5 py-1 text-left font-semibold">{{ lbl('label_description', 'Description') }}</th>
            <th v-if="pcol.hsn" class="px-1.5 py-1 text-center font-semibold">{{ lbl('label_hsn', 'HSN/SAC') }}</th>
            <th v-if="pcol.qty" class="px-1.5 py-1 text-right font-semibold">{{ lbl('label_qty', 'Qty') }}</th>
            <th v-if="pcol.unit" class="px-1.5 py-1 text-center font-semibold">{{ lbl('label_unit', 'Unit') }}</th>
            <th v-if="pcol.rate && !isDC" class="px-1.5 py-1 text-right font-semibold">{{ lbl('label_rate', 'Rate') }}</th>
            <th v-if="pcol.discount && hasItemDiscount && !isDC" class="px-1.5 py-1 text-right font-semibold">{{ lbl('label_discount', 'Disc%') }}</th>
            <th v-if="pcol.taxable && !isDC" class="px-1.5 py-1 text-right font-semibold">{{ lbl('label_taxable', 'Taxable') }}</th>
            <th v-if="pcol.amount && !isDC" class="px-1.5 py-1 text-right font-semibold">{{ lbl('label_amount', 'Amount') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(it, idx) in items" :key="it.id" class="border-b border-gray-100">
            <td v-if="pcol.serial" class="px-1.5 py-1 text-gray-700">{{ idx + 1 }}</td>
            <td class="px-1.5 py-1 font-medium text-gray-800">{{ it.description }}</td>
            <td v-if="pcol.hsn" class="px-1.5 py-1 text-center font-mono text-gray-600">{{ it.hsn_sac || '—' }}</td>
            <td v-if="pcol.qty" class="px-1.5 py-1 text-right text-gray-700">{{ fmtQty(it.quantity) }}</td>
            <td v-if="pcol.unit" class="px-1.5 py-1 text-center text-gray-700">{{ it.unit || 'Nos' }}</td>
            <td v-if="pcol.rate && !isDC" class="px-1.5 py-1 text-right text-gray-700">{{ inr(it.unit_price) }}</td>
            <td v-if="pcol.discount && hasItemDiscount && !isDC" class="px-1.5 py-1 text-right text-green-700">{{ parseFloat(it.discount_pct || 0) > 0 ? it.discount_pct + '%' : '—' }}</td>
            <td v-if="pcol.taxable && !isDC" class="px-1.5 py-1 text-right text-gray-700">{{ inr(itemTaxable(it)) }}</td>
            <td v-if="pcol.amount && !isDC" class="px-1.5 py-1 text-right font-semibold text-gray-900">{{ inr(itemTaxable(it)) }}</td>
          </tr>
        </tbody>
      </table>

      <!-- Proforma / DC disclaimers -->
      <div v-if="isProforma" class="mb-4 px-3 py-2 border-2 border-dashed border-amber-400 bg-amber-50 text-center">
        <p class="text-xs font-bold text-amber-700 uppercase tracking-wider">This is not a tax invoice — for reference only</p>
      </div>
      <div v-if="isDC" class="mb-4 pb-4 border-b border-gray-200 text-right">
        <p class="text-sm text-gray-600">Total Items: <span class="font-bold text-gray-900">{{ items.length }}</span></p>
        <p class="text-sm text-gray-600">Total Quantity: <span class="font-bold text-gray-900">{{ fmtQty(items.reduce((s, it) => s + parseFloat(it.quantity || 0), 0)) }}</span></p>
      </div>

      <!-- Totals -->
      <div v-if="!isDC" class="flex gap-6 mb-4 pb-4 border-b border-gray-200">
        <div v-if="ts.show_words" class="flex-1">
          <p class="text-[11px] font-bold text-gray-700 uppercase tracking-widest mb-1">{{ lbl('label_amount_words', 'Amount in Words') }}</p>
          <p class="text-sm font-medium text-gray-700 italic">{{ amountInWords(invoice.total) }}</p>
        </div>
        <div v-else class="flex-1"></div>
        <div class="w-52 space-y-1 text-xs">
          <div class="flex justify-between text-gray-600 font-semibold"><span>{{ lbl('label_subtotal', 'Subtotal') }}</span><span>{{ inr(afterItemDiscount) }}</span></div>
          <div v-if="invoiceDiscountOnly > 0" class="flex justify-between text-green-700"><span>Discount</span><span>-{{ inr(invoiceDiscountOnly) }}</span></div>
          <div v-if="invoice.cgst_total > 0" class="flex justify-between text-gray-600"><span>{{ cgstLabel() }}</span><span>{{ inr(invoice.cgst_total) }}</span></div>
          <div v-if="invoice.sgst_total > 0" class="flex justify-between text-gray-600"><span>{{ sgstLabel() }}</span><span>{{ inr(invoice.sgst_total) }}</span></div>
          <div v-if="invoice.igst_total > 0" class="flex justify-between text-gray-600"><span>{{ igstLabel() }}</span><span>{{ inr(invoice.igst_total) }}</span></div>
          <div class="flex justify-between font-bold text-sm text-gray-900 border-t border-gray-300 pt-1"><span>{{ lbl('label_net_amount', 'NET Amount') }}</span><span>{{ inr(invoice.total) }}</span></div>
          <div v-if="invoice.amount_paid > 0" class="flex justify-between text-green-700"><span>Paid</span><span>{{ inr(invoice.amount_paid) }}</span></div>
          <div v-if="invoice.amount_due > 0" class="flex justify-between font-bold text-red-600 border-t border-gray-300 pt-1"><span>{{ lbl('label_balance_due', 'Balance Due') }}</span><span>{{ inr(invoice.amount_due) }}</span></div>
        </div>
      </div>

      <!-- HSN-wise Tax Summary (Classic) -->
      <div v-if="!isDC && hsnSummary.length > 0 && (invoice.cgst_total > 0 || invoice.sgst_total > 0 || invoice.igst_total > 0)" class="mb-4 pb-4 border-b border-gray-200">
        <table style="width: 100%; border-collapse: collapse; font-size: 11px;">
          <thead>
            <tr :style="{ background: pcLight }">
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; font-weight: 600;">HSN/SAC</th>
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right; font-weight: 600;">Taxable Value</th>
              <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: center; font-weight: 600;">Central Tax</th>
              <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: center; font-weight: 600;">State Tax</th>
              <th v-if="invoice.supply_type === 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: center; font-weight: 600;">Integrated Tax</th>
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right; font-weight: 600;">Total Tax</th>
            </tr>
            <tr :style="{ background: pcLighter }">
              <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: center; font-size: 11px;">Rate</th>
              <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: right; font-size: 11px;">Amount</th>
              <template v-if="invoice.supply_type !== 'inter'">
                <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: center; font-size: 11px;">Rate</th>
                <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: right; font-size: 11px;">Amount</th>
              </template>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in hsnSummary" :key="row.hsn + '_' + row.rate">
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; font-family: monospace;">{{ row.hsn }}</td>
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.taxable) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate / 2 }}%</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.cgst) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate / 2 }}%</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.sgst) }}</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate }}%</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.igst) }}</td>
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right; font-weight: 600;">{{ inr(row.cgst + row.sgst + row.igst) }}</td>
            </tr>
            <tr style="font-weight: 700;">
              <td style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;" colspan="2">Total</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db;"></td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.cgst, 0)) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db;"></td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.sgst, 0)) }}</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db;"></td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.igst, 0)) }}</td>
              <td style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnTaxTotal) }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Custom Footer -->
      <div v-if="ts.custom_footer" class="mb-4 text-center">
        <p class="text-xs text-gray-600 italic">{{ ts.custom_footer }}</p>
      </div>

      <!-- Bank + Notes -->
      <div class="grid grid-cols-2 gap-6 mb-6">
        <div v-if="ts.show_bank && !isDC && (business?.bank_name || business?.upi_id)">
          <p class="text-[11px] font-bold text-gray-700 uppercase tracking-widest mb-1">{{ lbl('label_payment_details', 'Payment Details') }}</p>
          <div class="flex gap-4 items-start">
            <div class="space-y-0.5 text-xs flex-1">
              <div v-if="business.bank_name" class="flex gap-2"><span class="text-gray-700 w-16 shrink-0">Bank</span><span>{{ business.bank_name }}</span></div>
              <div v-if="business.bank_account_no" class="flex gap-2"><span class="text-gray-700 w-16 shrink-0">A/C No</span><span class="font-mono">{{ business.bank_account_no }}</span></div>
              <div v-if="business.bank_ifsc" class="flex gap-2"><span class="text-gray-700 w-16 shrink-0">IFSC</span><span class="font-mono">{{ business.bank_ifsc }}</span></div>
              <div v-if="business.upi_id" class="flex gap-2"><span class="text-gray-700 w-16 shrink-0">UPI ID</span><span class="font-mono">{{ business.upi_id }}</span></div>
            </div>
            <div v-if="ts.show_qr && qrDataUrl && invoice?.amount_due > 0" class="shrink-0 text-center">
              <img :src="qrDataUrl" class="w-20 h-20 border border-gray-200 rounded" alt="UPI QR" />
              <p class="text-[11px] text-gray-700 mt-0.5">Scan to Pay</p>
            </div>
          </div>
        </div>
        <div>
          <div v-if="ts.show_notes && (invoice.notes || business?.invoice_notes)" class="mb-2">
            <p class="text-[11px] font-bold text-gray-700 uppercase tracking-widest mb-0.5">{{ lbl('label_notes', 'Notes') }}</p>
            <p class="text-xs text-gray-600">{{ invoice.notes || business?.invoice_notes }}</p>
          </div>
          <div v-if="ts.show_terms && (invoice.terms || business?.invoice_terms)">
            <p class="text-[11px] font-bold text-gray-700 uppercase tracking-widest mb-0.5">{{ lbl('label_terms', 'Terms') }}</p>
            <p class="text-xs text-gray-600">{{ invoice.terms || business?.invoice_terms }}</p>
          </div>
        </div>
      </div>

      <!-- Signature -->
      <div v-if="ts.show_signature" class="grid grid-cols-2 gap-8 mt-8">
        <div class="text-center"><div class="border-t border-gray-400 pt-2 mt-12"><p class="text-xs font-semibold text-gray-600">{{ lbl('label_customer_sig', 'Customer Signature') }}</p></div></div>
        <div class="text-center"><div class="border-t border-gray-400 pt-2 mt-12"><p class="text-xs font-semibold text-gray-600">{{ lbl('label_auth_sig', 'Authorised Signatory') }}</p></div></div>
      </div>
    </div>

    <!-- ════════════════════════════════════════════════════════════════ -->
    <!-- TEMPLATE: MODERN                                                -->
    <!-- ════════════════════════════════════════════════════════════════ -->
    <div v-else-if="invoice && effectiveTpl === 'modern'" class="invoice-doc" :style="{ fontFamily: fontFamily }">
      <!-- Accent header bar -->
      <div :style="{ background: `linear-gradient(135deg, ${pc}, ${pcGrad})`, padding: '20px 24px', borderRadius: '8px 8px 0 0', margin: '-20px -20px 0 -20px', color: 'white', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }">
        <div>
          <p style="font-size: 22px; font-weight: 800; letter-spacing: 0.05em; text-transform: uppercase;">{{ invoiceTitle }}</p>
          <p style="font-size: 12px; opacity: 0.8; margin-top: 2px;">{{ invoice.number || 'DRAFT' }}</p>
        </div>
        <div style="text-align: right;">
          <img v-if="business?.logo" :src="business.logo" :style="{ width: logoSz, height: logoSz, objectFit: 'contain', borderRadius: '8px', border: '2px solid rgba(255,255,255,0.3)' }" alt="logo" />
        </div>
      </div>

      <!-- Custom Header Text -->
      <div v-if="ts.custom_header" style="text-align: center; padding: 6px 0; margin-top: 12px;">
        <p :style="{ fontSize: '11px', color: pc, fontStyle: 'italic' }">{{ ts.custom_header }}</p>
      </div>

      <!-- Business + Client row -->
      <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 24px; margin: 20px 0; padding-bottom: 16px; border-bottom: 2px solid #eef2f7;">
        <div>
          <p style="font-size: 15px; font-weight: 700; color: #111827;">{{ business?.name || invoice.business_name }}</p>
          <p v-if="business?.address_line1" style="font-size: 11px; color: #4b5563; margin-top: 2px;">{{ business.address_line1 }}<span v-if="business.address_line2">, {{ business.address_line2 }}</span></p>
          <p v-if="business?.city" style="font-size: 11px; color: #4b5563;">{{ [business?.city, business?.state_name, business?.pincode].filter(Boolean).join(', ') }}</p>
          <p v-if="business?.mobile || business?.email" style="font-size: 11px; color: #4b5563;">{{ [business?.mobile, business?.email].filter(Boolean).join(' · ') }}</p>
          <p v-if="sellerGstin" style="font-size: 11px; color: #4b5563; font-family: monospace;">GSTIN: {{ sellerGstin }}</p>
        </div>
        <div :style="{ background: pcLighter, borderRadius: '10px', padding: '12px 16px' }">
          <p :style="{ fontSize: '10px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.08em', marginBottom: '6px' }">{{ lbl('label_bill_to', 'Bill To') }}</p>
          <p style="font-size: 14px; font-weight: 700; color: #111827;">{{ invoice.client_name || 'Walk-in Customer' }}</p>
          <p v-if="invoice.client_company" style="font-size: 11px; color: #4b5563;">{{ invoice.client_company }}</p>
          <p v-if="invoice.client_gstin" style="font-size: 11px; color: #4b5563; font-family: monospace;">GSTIN: {{ invoice.client_gstin }}</p>
          <p v-for="(line, li) in clientAddressLines" :key="li" style="font-size: 11px; color: #4b5563;">{{ line }}</p>
          <p v-if="invoice.client_mobile" style="font-size: 11px; color: #4b5563;">{{ invoice.client_mobile }}</p>
        </div>
      </div>

      <!-- Invoice meta pills -->
      <div style="display: flex; gap: 12px; margin-bottom: 16px; flex-wrap: wrap;">
        <div :style="{ background: pcLight, borderRadius: '8px', padding: '8px 14px', flex: 1, minWidth: '120px' }">
          <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em' }">Invoice Date</p>
          <p style="font-size: 13px; font-weight: 600; color: #111827; margin-top: 2px;">{{ fmtDateShort(invoice.issue_date) }}</p>
        </div>
        <div v-if="!isDC" :style="{ background: pcLight, borderRadius: '8px', padding: '8px 14px', flex: 1, minWidth: '120px' }">
          <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em' }">Due Date</p>
          <p style="font-size: 13px; font-weight: 600; color: #111827; margin-top: 2px;">{{ fmtDateShort(invoice.due_date) }}</p>
        </div>
        <div :style="{ background: pcLight, borderRadius: '8px', padding: '8px 14px', flex: 1, minWidth: '120px' }">
          <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em' }">Place of Supply</p>
          <p style="font-size: 13px; font-weight: 600; color: #111827; margin-top: 2px;">{{ invoice.place_of_supply_name || invoice.supply_type }}</p>
        </div>
      </div>

      <!-- Items -->
      <table style="width: 100%; border-collapse: collapse; margin-bottom: 16px; font-size: 11px;">
        <thead>
          <tr :style="{ background: `linear-gradient(135deg, ${pc}, ${pcGrad})`, color: 'white' }">
            <th v-if="pcol.serial" style="padding: 6px 6px; text-align: left; font-weight: 600; border-radius: 6px 0 0 0;">#</th>
            <th style="padding: 6px 6px; text-align: left; font-weight: 600;">{{ lbl('label_description', 'Description') }}</th>
            <th v-if="pcol.hsn" style="padding: 6px 6px; text-align: center; font-weight: 600;">{{ lbl('label_hsn', 'HSN') }}</th>
            <th v-if="pcol.qty" style="padding: 6px 6px; text-align: right; font-weight: 600;">{{ lbl('label_qty', 'Qty') }}</th>
            <th v-if="pcol.unit" style="padding: 6px 6px; text-align: center; font-weight: 600;">{{ lbl('label_unit', 'Unit') }}</th>
            <th v-if="pcol.rate && !isDC" style="padding: 6px 6px; text-align: right; font-weight: 600;">{{ lbl('label_rate', 'Rate') }}</th>
            <th v-if="pcol.discount && hasItemDiscount && !isDC" style="padding: 6px 6px; text-align: right; font-weight: 600;">{{ lbl('label_discount', 'Disc%') }}</th>
            <th v-if="pcol.amount && !isDC" style="padding: 6px 6px; text-align: right; font-weight: 600; border-radius: 0 6px 0 0;">{{ lbl('label_amount', 'Amount') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(it, idx) in items" :key="it.id" :style="{ background: idx % 2 === 0 ? pcLighter : 'white' }">
            <td v-if="pcol.serial" style="padding: 4px 6px; color: #374151;">{{ idx + 1 }}</td>
            <td style="padding: 4px 6px; font-weight: 600; color: #1f2937;">{{ it.description }}</td>
            <td v-if="pcol.hsn" style="padding: 4px 6px; text-align: center; font-family: monospace; color: #4b5563;">{{ it.hsn_sac || '—' }}</td>
            <td v-if="pcol.qty" style="padding: 4px 6px; text-align: right; color: #374151;">{{ fmtQty(it.quantity) }}</td>
            <td v-if="pcol.unit" style="padding: 4px 6px; text-align: center; color: #374151;">{{ it.unit || 'Nos' }}</td>
            <td v-if="pcol.rate && !isDC" style="padding: 4px 6px; text-align: right; color: #374151;">{{ inr(it.unit_price) }}</td>
            <td v-if="pcol.discount && hasItemDiscount && !isDC" style="padding: 4px 6px; text-align: right; color: #15803d;">{{ parseFloat(it.discount_pct || 0) > 0 ? it.discount_pct + '%' : '—' }}</td>
            <td v-if="pcol.amount && !isDC" style="padding: 4px 6px; text-align: right; font-weight: 700; color: #111827;">{{ inr(itemTaxable(it)) }}</td>
          </tr>
        </tbody>
      </table>

      <!-- Proforma / DC -->
      <div v-if="isProforma" style="margin-bottom: 16px; padding: 8px 12px; border: 2px dashed #f59e0b; background: #fffbeb; text-align: center; border-radius: 8px;">
        <p style="font-size: 11px; font-weight: 700; color: #b45309; text-transform: uppercase; letter-spacing: 0.08em;">This is not a tax invoice — for reference only</p>
      </div>
      <div v-if="isDC" style="margin-bottom: 16px; padding-bottom: 16px; border-bottom: 1px solid #e5e7eb; text-align: right;">
        <p style="font-size: 13px; color: #4b5563;">Total Items: <span style="font-weight: 700; color: #111827;">{{ items.length }}</span></p>
        <p style="font-size: 13px; color: #4b5563;">Total Qty: <span style="font-weight: 700; color: #111827;">{{ fmtQty(items.reduce((s, it) => s + parseFloat(it.quantity || 0), 0)) }}</span></p>
      </div>

      <!-- Totals -->
      <div v-if="!isDC" style="display: flex; gap: 24px; margin-bottom: 16px; padding-bottom: 16px; border-bottom: 2px solid #eef2f7;">
        <div v-if="ts.show_words" style="flex: 1;">
          <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em', marginBottom: '4px' }">{{ lbl('label_amount_words', 'Amount in Words') }}</p>
          <p style="font-size: 12px; font-weight: 500; color: #374151; font-style: italic;">{{ amountInWords(invoice.total) }}</p>
        </div>
        <div v-else style="flex: 1;"></div>
        <div style="width: 220px;">
          <div style="display: flex; justify-content: space-between; padding: 3px 0; font-size: 12px; color: #4b5563; font-weight: 600;"><span>{{ lbl('label_subtotal', 'Subtotal') }}</span><span>{{ inr(afterItemDiscount) }}</span></div>
          <div v-if="invoiceDiscountOnly > 0" style="display: flex; justify-content: space-between; padding: 3px 0; font-size: 12px; color: #15803d;"><span>Discount</span><span>-{{ inr(invoiceDiscountOnly) }}</span></div>
          <div v-if="invoice.cgst_total > 0" style="display: flex; justify-content: space-between; padding: 3px 0; font-size: 12px; color: #4b5563;"><span>{{ cgstLabel() }}</span><span>{{ inr(invoice.cgst_total) }}</span></div>
          <div v-if="invoice.sgst_total > 0" style="display: flex; justify-content: space-between; padding: 3px 0; font-size: 12px; color: #4b5563;"><span>{{ sgstLabel() }}</span><span>{{ inr(invoice.sgst_total) }}</span></div>
          <div v-if="invoice.igst_total > 0" style="display: flex; justify-content: space-between; padding: 3px 0; font-size: 12px; color: #4b5563;"><span>{{ igstLabel() }}</span><span>{{ inr(invoice.igst_total) }}</span></div>
          <div :style="{ display: 'flex', justifyContent: 'space-between', padding: '8px 12px', marginTop: '4px', fontSize: '14px', fontWeight: 700, color: 'white', background: `linear-gradient(135deg, ${pc}, ${pcGrad})`, borderRadius: '6px' }"><span>{{ lbl('label_net_amount', 'NET Amount') }}</span><span>{{ inr(invoice.total) }}</span></div>
          <div v-if="invoice.amount_paid > 0" style="display: flex; justify-content: space-between; padding: 3px 0; font-size: 12px; color: #15803d; margin-top: 4px;"><span>Paid</span><span>{{ inr(invoice.amount_paid) }}</span></div>
          <div v-if="invoice.amount_due > 0" style="display: flex; justify-content: space-between; padding: 4px 0; font-size: 13px; font-weight: 700; color: #dc2626; border-top: 1px solid #e5e7eb; margin-top: 4px;"><span>{{ lbl('label_balance_due', 'Balance Due') }}</span><span>{{ inr(invoice.amount_due) }}</span></div>
        </div>
      </div>

      <!-- HSN-wise Tax Summary (Modern) -->
      <div v-if="!isDC && hsnSummary.length > 0 && (invoice.cgst_total > 0 || invoice.sgst_total > 0 || invoice.igst_total > 0)" style="margin-bottom: 16px; padding-bottom: 16px; border-bottom: 2px solid #eef2f7;">
        <table style="width: 100%; border-collapse: collapse; font-size: 11px;">
          <thead>
            <tr :style="{ background: pcLight }">
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; font-weight: 600;">HSN/SAC</th>
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right; font-weight: 600;">Taxable Value</th>
              <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: center; font-weight: 600;">Central Tax</th>
              <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: center; font-weight: 600;">State Tax</th>
              <th v-if="invoice.supply_type === 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: center; font-weight: 600;">Integrated Tax</th>
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right; font-weight: 600;">Total Tax</th>
            </tr>
            <tr :style="{ background: pcLighter }">
              <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: center; font-size: 11px;">Rate</th>
              <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: right; font-size: 11px;">Amount</th>
              <template v-if="invoice.supply_type !== 'inter'">
                <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: center; font-size: 11px;">Rate</th>
                <th style="padding: 3px 8px; border: 1px solid #d1d5db; text-align: right; font-size: 11px;">Amount</th>
              </template>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in hsnSummary" :key="row.hsn + '_' + row.rate">
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; font-family: monospace;">{{ row.hsn }}</td>
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.taxable) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate / 2 }}%</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.cgst) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate / 2 }}%</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.sgst) }}</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate }}%</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.igst) }}</td>
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right; font-weight: 600;">{{ inr(row.cgst + row.sgst + row.igst) }}</td>
            </tr>
            <tr style="font-weight: 700;">
              <td style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;" colspan="2">Total</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db;"></td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.cgst, 0)) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db;"></td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.sgst, 0)) }}</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db;"></td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.igst, 0)) }}</td>
              <td style="padding: 4px 8px; border: 1px solid #d1d5db; text-align: right;">{{ inr(hsnTaxTotal) }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Custom Footer -->
      <div v-if="ts.custom_footer" style="text-align: center; margin-bottom: 12px;">
        <p style="font-size: 11px; color: #4b5563; font-style: italic;">{{ ts.custom_footer }}</p>
      </div>

      <!-- Bank + Notes -->
      <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 24px; margin-bottom: 24px;">
        <div v-if="ts.show_bank && !isDC && (business?.bank_name || business?.upi_id)">
          <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em', marginBottom: '4px' }">{{ lbl('label_payment_details', 'Payment Details') }}</p>
          <div style="display: flex; gap: 16px; align-items: flex-start;">
            <div style="flex: 1;">
              <div v-if="business.bank_name" style="font-size: 11px; color: #4b5563; padding: 2px 0;"><span style="color: #374151; display: inline-block; width: 48px;">Bank</span> {{ business.bank_name }}</div>
              <div v-if="business.bank_account_no" style="font-size: 11px; color: #4b5563; padding: 2px 0; font-family: monospace;"><span style="color: #374151; display: inline-block; width: 48px; font-family: sans-serif;">A/C</span> {{ business.bank_account_no }}</div>
              <div v-if="business.bank_ifsc" style="font-size: 11px; color: #4b5563; padding: 2px 0; font-family: monospace;"><span style="color: #374151; display: inline-block; width: 48px; font-family: sans-serif;">IFSC</span> {{ business.bank_ifsc }}</div>
              <div v-if="business.upi_id" style="font-size: 11px; color: #4b5563; padding: 2px 0; font-family: monospace;"><span style="color: #374151; display: inline-block; width: 48px; font-family: sans-serif;">UPI</span> {{ business.upi_id }}</div>
            </div>
            <div v-if="ts.show_qr && qrDataUrl && invoice?.amount_due > 0" style="text-align: center;">
              <img :src="qrDataUrl" style="width: 72px; height: 72px; border: 1px solid #e5e7eb; border-radius: 6px;" alt="UPI QR" />
              <p style="font-size: 11px; color: #374151; margin-top: 2px;">Scan to Pay</p>
            </div>
          </div>
        </div>
        <div>
          <div v-if="ts.show_notes && (invoice.notes || business?.invoice_notes)" style="margin-bottom: 8px;">
            <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em', marginBottom: '2px' }">{{ lbl('label_notes', 'Notes') }}</p>
            <p style="font-size: 11px; color: #4b5563;">{{ invoice.notes || business?.invoice_notes }}</p>
          </div>
          <div v-if="ts.show_terms && (invoice.terms || business?.invoice_terms)">
            <p :style="{ fontSize: '9px', fontWeight: 700, color: pc, textTransform: 'uppercase', letterSpacing: '0.1em', marginBottom: '2px' }">{{ lbl('label_terms', 'Terms') }}</p>
            <p style="font-size: 11px; color: #4b5563;">{{ invoice.terms || business?.invoice_terms }}</p>
          </div>
        </div>
      </div>

      <!-- Signature -->
      <div v-if="ts.show_signature" style="display: grid; grid-template-columns: 1fr 1fr; gap: 32px; margin-top: 32px;">
        <div style="text-align: center;"><div style="border-top: 1px solid #9ca3af; padding-top: 8px; margin-top: 48px;"><p style="font-size: 11px; font-weight: 600; color: #4b5563;">{{ lbl('label_customer_sig', 'Customer Signature') }}</p></div></div>
        <div style="text-align: center;"><div style="border-top: 1px solid #9ca3af; padding-top: 8px; margin-top: 48px;"><p style="font-size: 11px; font-weight: 600; color: #4b5563;">{{ lbl('label_auth_sig', 'Authorised Signatory') }}</p></div></div>
      </div>
    </div>

    <!-- ════════════════════════════════════════════════════════════════ -->
    <!-- TEMPLATE: MINIMAL                                               -->
    <!-- ════════════════════════════════════════════════════════════════ -->
    <div v-else-if="invoice && effectiveTpl === 'minimal'" class="invoice-doc" :style="{ fontFamily: fontFamily }">
      <!-- Clean header -->
      <div style="display: flex; justify-content: space-between; align-items: flex-start; margin-bottom: 32px;">
        <div>
          <div style="display: flex; align-items: center; gap: 12px;">
            <img v-if="business?.logo" :src="business.logo" :style="{ width: logoSz, height: logoSz, objectFit: 'contain' }" alt="logo" />
            <p style="font-size: 20px; font-weight: 700; color: #111827; letter-spacing: -0.02em;">{{ business?.name || invoice.business_name }}</p>
          </div>
          <p v-if="sellerAddress" style="font-size: 11px; color: #374151; margin-top: 4px;">{{ sellerAddress }}</p>
          <p v-if="business?.mobile || business?.email" style="font-size: 11px; color: #374151;">{{ [business?.mobile, business?.email].filter(Boolean).join(' · ') }}</p>
          <p v-if="sellerGstin" style="font-size: 11px; color: #374151; font-family: monospace;">GSTIN: {{ sellerGstin }}</p>
        </div>
        <div style="text-align: right;">
          <p :style="{ fontSize: '28px', fontWeight: 300, color: pc, letterSpacing: '-0.02em', textTransform: 'uppercase' }">{{ invoiceTitle }}</p>
          <p style="font-size: 12px; color: #374151; margin-top: 4px; font-family: monospace;">{{ invoice.number || 'DRAFT' }}</p>
        </div>
      </div>

      <!-- Custom Header Text -->
      <div v-if="ts.custom_header" style="text-align: center; margin-bottom: 8px;">
        <p style="font-size: 11px; color: #374151; font-style: italic;">{{ ts.custom_header }}</p>
      </div>

      <!-- Thin line -->
      <div style="height: 1px; background: #e5e7eb; margin-bottom: 24px;"></div>

      <!-- Client + Details -->
      <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 40px; margin-bottom: 24px;">
        <div>
          <p style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em; margin-bottom: 8px;">{{ lbl('label_bill_to', 'Billed To') }}</p>
          <p style="font-size: 15px; font-weight: 600; color: #111827;">{{ invoice.client_name || 'Walk-in Customer' }}</p>
          <p v-if="invoice.client_company" style="font-size: 12px; color: #4b5563; margin-top: 2px;">{{ invoice.client_company }}</p>
          <p v-if="invoice.client_gstin" style="font-size: 11px; color: #374151; font-family: monospace; margin-top: 4px;">GSTIN: {{ invoice.client_gstin }}</p>
          <p v-for="(line, li) in clientAddressLines" :key="li" :style="{ fontSize: '11px', color: '#9ca3af', marginTop: li === 0 ? '2px' : '0' }">{{ line }}</p>
          <p v-if="invoice.client_mobile" style="font-size: 11px; color: #374151; margin-top: 2px;">{{ invoice.client_mobile }}</p>
        </div>
        <div style="text-align: right;">
          <div style="margin-bottom: 8px;"><span style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">Date</span><br/><span style="font-size: 13px; color: #111827;">{{ fmtDateShort(invoice.issue_date) }}</span></div>
          <div v-if="!isDC" style="margin-bottom: 8px;"><span style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">Due</span><br/><span style="font-size: 13px; color: #111827;">{{ fmtDateShort(invoice.due_date) }}</span></div>
          <div><span style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">Supply</span><br/><span style="font-size: 13px; color: #111827;">{{ invoice.place_of_supply_name || invoice.supply_type }}</span></div>
        </div>
      </div>

      <!-- Items — clean table -->
      <table style="width: 100%; border-collapse: collapse; margin-bottom: 16px; font-family: -apple-system, sans-serif; font-size: 11px;">
        <thead>
          <tr :style="{ borderBottom: `2px solid ${pc}` }">
            <th style="padding: 5px 0; text-align: left; font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">{{ lbl('label_description', 'Description') }}</th>
            <th v-if="pcol.hsn" style="padding: 5px 0; text-align: center; font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">{{ lbl('label_hsn', 'HSN') }}</th>
            <th v-if="pcol.qty" style="padding: 5px 0; text-align: right; font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">{{ lbl('label_qty', 'Qty') }}</th>
            <th v-if="pcol.rate && !isDC" style="padding: 5px 0; text-align: right; font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">{{ lbl('label_rate', 'Rate') }}</th>
            <th v-if="pcol.discount && hasItemDiscount && !isDC" style="padding: 5px 0; text-align: right; font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">{{ lbl('label_discount', 'Disc%') }}</th>
            <th v-if="pcol.amount && !isDC" style="padding: 5px 0; text-align: right; font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em;">{{ lbl('label_amount', 'Amount') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(it, idx) in items" :key="it.id" style="border-bottom: 1px solid #f3f4f6;">
            <td style="padding: 5px 0;">
              <span style="font-weight: 500; color: #111827;">{{ it.description }}</span>
              <span v-if="pcol.unit && it.unit && it.unit !== 'Nos'" style="font-size: 11px; color: #374151; margin-left: 6px;">{{ it.unit }}</span>
            </td>
            <td v-if="pcol.hsn" style="padding: 5px 0; text-align: center; font-family: monospace; color: #374151;">{{ it.hsn_sac || '—' }}</td>
            <td v-if="pcol.qty" style="padding: 5px 0; text-align: right; color: #374151;">{{ fmtQty(it.quantity) }}</td>
            <td v-if="pcol.rate && !isDC" style="padding: 5px 0; text-align: right; color: #374151;">{{ inr(it.unit_price) }}</td>
            <td v-if="pcol.discount && hasItemDiscount && !isDC" style="padding: 5px 0; text-align: right; color: #15803d;">{{ parseFloat(it.discount_pct || 0) > 0 ? it.discount_pct + '%' : '—' }}</td>
            <td v-if="pcol.amount && !isDC" style="padding: 5px 0; text-align: right; font-weight: 600; color: #111827;">{{ inr(itemTaxable(it)) }}</td>
          </tr>
        </tbody>
      </table>

      <!-- Proforma / DC -->
      <div v-if="isProforma" style="margin-bottom: 16px; padding: 10px; border: 1px solid #f59e0b; text-align: center;">
        <p style="font-size: 11px; font-weight: 600; color: #b45309; text-transform: uppercase; letter-spacing: 0.1em;">This is not a tax invoice — for reference only</p>
      </div>
      <div v-if="isDC" style="margin-bottom: 20px; text-align: right;">
        <p style="font-size: 12px; color: #4b5563;">Total Items: <strong>{{ items.length }}</strong> · Total Qty: <strong>{{ fmtQty(items.reduce((s, it) => s + parseFloat(it.quantity || 0), 0)) }}</strong></p>
      </div>

      <!-- Totals — right aligned, minimal -->
      <div v-if="!isDC" style="display: flex; gap: 24px; margin-bottom: 24px;">
        <div v-if="ts.show_words" style="flex: 1;">
          <p style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em; margin-bottom: 4px;">{{ lbl('label_amount_words', 'Amount in Words') }}</p>
          <p style="font-size: 12px; color: #4b5563; font-style: italic;">{{ amountInWords(invoice.total) }}</p>
        </div>
        <div v-else style="flex: 1;"></div>
        <div :style="{ width: '200px', borderTop: `2px solid ${pc}`, paddingTop: '8px' }">
          <div style="display: flex; justify-content: space-between; padding: 2px 0; font-size: 12px; color: #4b5563; font-weight: 600;"><span>{{ lbl('label_subtotal', 'Subtotal') }}</span><span>{{ inr(afterItemDiscount) }}</span></div>
          <div v-if="invoiceDiscountOnly > 0" style="display: flex; justify-content: space-between; padding: 2px 0; font-size: 12px; color: #15803d;"><span>Discount</span><span>-{{ inr(invoiceDiscountOnly) }}</span></div>
          <div v-if="invoice.cgst_total > 0" style="display: flex; justify-content: space-between; padding: 2px 0; font-size: 12px; color: #4b5563;"><span>{{ cgstLabel() }}</span><span>{{ inr(invoice.cgst_total) }}</span></div>
          <div v-if="invoice.sgst_total > 0" style="display: flex; justify-content: space-between; padding: 2px 0; font-size: 12px; color: #4b5563;"><span>{{ sgstLabel() }}</span><span>{{ inr(invoice.sgst_total) }}</span></div>
          <div v-if="invoice.igst_total > 0" style="display: flex; justify-content: space-between; padding: 2px 0; font-size: 12px; color: #4b5563;"><span>{{ igstLabel() }}</span><span>{{ inr(invoice.igst_total) }}</span></div>
          <div :style="{ display: 'flex', justifyContent: 'space-between', padding: '8px 0 4px', fontSize: '18px', fontWeight: 700, color: pc, borderTop: `2px solid ${pc}`, marginTop: '4px' }"><span>{{ lbl('label_net_amount', 'NET Amount') }}</span><span>{{ inr(invoice.total) }}</span></div>
          <div v-if="invoice.amount_paid > 0" style="display: flex; justify-content: space-between; padding: 2px 0; font-size: 12px; color: #15803d;"><span>Paid</span><span>{{ inr(invoice.amount_paid) }}</span></div>
          <div v-if="invoice.amount_due > 0" style="display: flex; justify-content: space-between; padding: 4px 0; font-size: 14px; font-weight: 700; color: #dc2626;"><span>{{ lbl('label_balance_due', 'Balance Due') }}</span><span>{{ inr(invoice.amount_due) }}</span></div>
        </div>
      </div>

      <!-- HSN-wise Tax Summary (Minimal) -->
      <div v-if="!isDC && hsnSummary.length > 0 && (invoice.cgst_total > 0 || invoice.sgst_total > 0 || invoice.igst_total > 0)" style="margin-bottom: 16px; padding-bottom: 16px; border-bottom: 1px solid #e5e7eb;">
        <table style="width: 100%; border-collapse: collapse; font-size: 11px;">
          <thead>
            <tr style="background: #f9fafb;">
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #e5e7eb; font-weight: 600;">HSN/SAC</th>
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right; font-weight: 600;">Taxable Value</th>
              <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: center; font-weight: 600;">Central Tax</th>
              <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: center; font-weight: 600;">State Tax</th>
              <th v-if="invoice.supply_type === 'inter'" colspan="2" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: center; font-weight: 600;">Integrated Tax</th>
              <th rowspan="2" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right; font-weight: 600;">Total Tax</th>
            </tr>
            <tr style="background: #f9fafb;">
              <th style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">Rate</th>
              <th style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right; font-size: 11px;">Amount</th>
              <template v-if="invoice.supply_type !== 'inter'">
                <th style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">Rate</th>
                <th style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right; font-size: 11px;">Amount</th>
              </template>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in hsnSummary" :key="row.hsn + '_' + row.rate">
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; font-family: monospace;">{{ row.hsn }}</td>
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.taxable) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate / 2 }}%</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.cgst) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate / 2 }}%</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.sgst) }}</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: center; font-size: 11px;">{{ row.rate }}%</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(row.igst) }}</td>
              <td style="padding: 3px 8px; border: 1px solid #e5e7eb; text-align: right; font-weight: 600;">{{ inr(row.cgst + row.sgst + row.igst) }}</td>
            </tr>
            <tr style="font-weight: 700;">
              <td style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right;" colspan="2">Total</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #e5e7eb;"></td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.cgst, 0)) }}</td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #e5e7eb;"></td>
              <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.sgst, 0)) }}</td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border: 1px solid #e5e7eb;"></td>
              <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(hsnSummary.reduce((s,r) => s + r.igst, 0)) }}</td>
              <td style="padding: 4px 8px; border: 1px solid #e5e7eb; text-align: right;">{{ inr(hsnTaxTotal) }}</td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Custom Footer -->
      <div v-if="ts.custom_footer" style="text-align: center; margin-bottom: 16px;">
        <p style="font-size: 11px; color: #374151; font-style: italic;">{{ ts.custom_footer }}</p>
      </div>

      <!-- Bank + Notes -->
      <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 40px; margin-bottom: 32px;">
        <div v-if="ts.show_bank && !isDC && (business?.bank_name || business?.upi_id)">
          <p style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em; margin-bottom: 6px;">{{ lbl('label_payment_details', 'Payment Details') }}</p>
          <div style="display: flex; gap: 16px; align-items: flex-start;">
            <div style="flex: 1; font-size: 11px; color: #4b5563; line-height: 1.8;">
              <div v-if="business.bank_name">{{ business.bank_name }}</div>
              <div v-if="business.bank_account_no" style="font-family: monospace;">A/C: {{ business.bank_account_no }}</div>
              <div v-if="business.bank_ifsc" style="font-family: monospace;">IFSC: {{ business.bank_ifsc }}</div>
              <div v-if="business.upi_id" style="font-family: monospace;">UPI: {{ business.upi_id }}</div>
            </div>
            <div v-if="ts.show_qr && qrDataUrl && invoice?.amount_due > 0" style="text-align: center;">
              <img :src="qrDataUrl" style="width: 64px; height: 64px; border: 1px solid #e5e7eb;" alt="QR" />
              <p style="font-size: 11px; color: #374151; margin-top: 2px;">Scan to Pay</p>
            </div>
          </div>
        </div>
        <div>
          <div v-if="ts.show_notes && (invoice.notes || business?.invoice_notes)" style="margin-bottom: 8px;">
            <p style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em; margin-bottom: 2px;">{{ lbl('label_notes', 'Notes') }}</p>
            <p style="font-size: 11px; color: #4b5563;">{{ invoice.notes || business?.invoice_notes }}</p>
          </div>
          <div v-if="ts.show_terms && (invoice.terms || business?.invoice_terms)">
            <p style="font-size: 11px; font-weight: 600; color: #374151; text-transform: uppercase; letter-spacing: 0.15em; margin-bottom: 2px;">{{ lbl('label_terms', 'Terms') }}</p>
            <p style="font-size: 11px; color: #4b5563;">{{ invoice.terms || business?.invoice_terms }}</p>
          </div>
        </div>
      </div>

      <!-- Signature — minimal -->
      <div v-if="ts.show_signature" style="display: grid; grid-template-columns: 1fr 1fr; gap: 40px; margin-top: 40px;">
        <div style="text-align: center;"><div style="border-top: 1px solid #d1d5db; padding-top: 8px; margin-top: 48px;"><p style="font-size: 11px; color: #374151;">{{ lbl('label_customer_sig', 'Customer Signature') }}</p></div></div>
        <div style="text-align: center;"><div style="border-top: 1px solid #d1d5db; padding-top: 8px; margin-top: 48px;"><p style="font-size: 11px; color: #374151;">{{ lbl('label_auth_sig', 'Authorised Signatory') }}</p></div></div>
      </div>
    </div>

    <!-- ════════════════════════════════════════════════════════════════ -->
    <!-- TEMPLATE: TRADITIONAL (bordered table format)                   -->
    <!-- ════════════════════════════════════════════════════════════════ -->
    <div v-else-if="invoice && effectiveTpl === 'traditional'" class="invoice-doc trad trad-page" :style="{ fontFamily: fontFamily }">
      <!-- Company Header -->
      <table class="trad-full" :style="{ borderBottom: `2px solid ${pc}` }">
        <tr>
          <td style="padding: 8px 12px;">
            <div style="display: flex; align-items: center; gap: 12px;">
              <img v-if="business?.logo" :src="business.logo" :style="{ width: logoSz, height: logoSz, objectFit: 'contain', flexShrink: 0 }" alt="logo" />
              <div style="flex: 1; text-align: center;">
                <p style="font-size: 20px; font-weight: 900; font-style: italic; color: #000; letter-spacing: 0.02em;">{{ business?.name || invoice.business_name }}</p>
                <p v-if="business?.address_line1" style="font-size: 11px; color: #333;">{{ business.address_line1 }}<span v-if="business.address_line2">, {{ business.address_line2 }}</span></p>
                <p v-if="business?.city" style="font-size: 11px; color: #333;">{{ [business?.city, business?.state_name, business?.pincode].filter(Boolean).join(' - ') }}<span v-if="business?.state_name"> {{ business.state_name }} Dt.</span></p>
                <p v-if="sellerGstin" style="font-size: 12px; font-weight: 700; color: #000;">GST IN : {{ sellerGstin }}</p>
                <p v-if="business?.mobile || business?.email" style="font-size: 11px; color: #333;">
                  <span v-if="business?.mobile">Phone : {{ business.mobile }}</span>
                  <span v-if="business?.mobile && business?.email"> &nbsp; </span>
                  <span v-if="business?.email">Email : {{ business.email }}</span>
                </p>
              </div>
            </div>
          </td>
        </tr>
      </table>

      <!-- Custom Header Text -->
      <div v-if="ts.custom_header" style="text-align: center; padding: 4px 0;">
        <p style="font-size: 11px; color: #555; font-style: italic;">{{ ts.custom_header }}</p>
      </div>

      <!-- Invoice Title -->
      <div :style="{ textAlign: 'center', padding: '4px 0', borderBottom: `1px solid ${pc}` }">
        <p :style="{ fontSize: '18px', fontWeight: 800, letterSpacing: '0.1em', color: pc }">{{ invoiceTitle.toUpperCase() }}</p>
      </div>

      <!-- To + Invoice Details -->
      <table class="trad-full">
        <tr>
          <td style="padding: 10px 12px; vertical-align: top; width: 55%; border-right: 1px solid #000; border-bottom: 1px solid #000;">
            <p style="font-size: 12px; font-weight: 700;">{{ lbl('label_bill_to', 'To') }}</p>
            <p style="font-size: 14px; font-weight: 700; margin-top: 4px;">{{ invoice.client_name || 'Walk-in Customer' }}</p>
            <p v-if="invoice.client_company" style="font-size: 12px;">{{ invoice.client_company }}</p>
            <p v-if="invoice.client_gstin" style="font-size: 11px; margin-top: 2px;">GSTIN: {{ invoice.client_gstin }}</p>
            <p v-for="(line, li) in clientAddressLines" :key="li" style="font-size: 11px;">{{ line }}</p>
            <p v-if="invoice.client_mobile" style="font-size: 11px;">Mob: {{ invoice.client_mobile }}</p>
          </td>
          <td style="padding: 10px 12px; vertical-align: top; border-bottom: 1px solid #000;">
            <table style="width: 100%; font-size: 12px;">
              <tr><td style="padding: 3px 0; font-weight: 600;">Invoice No</td><td style="padding: 3px 0;">: {{ invoice.number || 'DRAFT' }}</td></tr>
              <tr><td style="padding: 3px 0; font-weight: 600;">Date</td><td style="padding: 3px 0;">: {{ fmtDateShort(invoice.issue_date) }}</td></tr>
              <tr v-if="!isDC"><td style="padding: 3px 0; font-weight: 600;">Due Dt</td><td style="padding: 3px 0;">: {{ fmtDateShort(invoice.due_date) }}</td></tr>
              <tr><td style="padding: 3px 0; font-weight: 600;">Supply</td><td style="padding: 3px 0;">: {{ invoice.place_of_supply_name || invoice.supply_type }}</td></tr>
            </table>
          </td>
        </tr>
      </table>

      <!-- Items Table (flex-grow to push footer down) -->
      <div class="trad-items-wrap">
      <table class="trad-full trad-items">
        <thead>
          <tr>
            <th v-if="pcol.serial" style="width: 40px;">S.No</th>
            <th style="text-align: left;">{{ lbl('label_description', 'Product Name') }}</th>
            <th v-if="pcol.hsn">{{ lbl('label_hsn', 'HSN Code') }}</th>
            <th v-if="pcol.unit">{{ lbl('label_unit', 'Per UOM') }}</th>
            <th v-if="pcol.rate && !isDC" style="text-align: right;">{{ lbl('label_rate', 'Rate') }}</th>
            <th v-if="pcol.discount && hasItemDiscount && !isDC" style="text-align: right;">{{ lbl('label_discount', 'Disc%') }}</th>
            <th v-if="pcol.qty" style="text-align: right;">{{ lbl('label_qty', 'Qty') }}</th>
            <th v-if="pcol.amount && !isDC" style="text-align: right;">{{ lbl('label_amount', 'Amount') }}</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="(it, idx) in items" :key="it.id">
            <td v-if="pcol.serial" style="text-align: center;">{{ idx + 1 }}</td>
            <td style="text-align: left; font-weight: 500;">{{ it.description }}</td>
            <td v-if="pcol.hsn" style="text-align: center; font-family: monospace; font-size: 11px;">{{ it.hsn_sac || '' }}</td>
            <td v-if="pcol.unit" style="text-align: center;">{{ it.unit || 'Nos' }}</td>
            <td v-if="pcol.rate && !isDC" style="text-align: right;">{{ inr(it.unit_price) }}</td>
            <td v-if="pcol.discount && hasItemDiscount && !isDC" style="text-align: right; color: #15803d;">{{ parseFloat(it.discount_pct || 0) > 0 ? it.discount_pct + '%' : '—' }}</td>
            <td v-if="pcol.qty" style="text-align: right;">{{ fmtQty(it.quantity) }}</td>
            <td v-if="pcol.amount && !isDC" style="text-align: right; font-weight: 600;">{{ inr(itemTaxable(it)) }}</td>
          </tr>
          <!-- Spacer row fills remaining height -->
          <tr class="trad-spacer-row"><td :colspan="[pcol.serial,true,pcol.hsn,pcol.unit,pcol.rate&&!isDC,pcol.discount&&hasItemDiscount&&!isDC,pcol.qty,pcol.amount&&!isDC].filter(Boolean).length">&nbsp;</td></tr>
        </tbody>
      </table>
      </div>

      <!-- Transport + Totals row -->
      <table v-if="!isDC" class="trad-full" :style="{ borderTop: `2px solid ${pc}` }">
        <tr>
          <td style="width: 55%; padding: 4px 10px; vertical-align: top; border-right: 1px solid #000; font-size: 11px;">
            <div style="display: flex; gap: 6px;"><span style="font-weight: 600; min-width: 70px;">No.of.Bdl</span><span>:</span></div>
            <div style="display: flex; gap: 6px;"><span style="font-weight: 600; min-width: 70px;">Transport</span><span>:</span></div>
            <div style="display: flex; gap: 6px;"><span style="font-weight: 600; min-width: 70px;">Vehicle No</span><span>:</span></div>
            <div style="display: flex; gap: 6px;"><span style="font-weight: 600; min-width: 70px;">L.R. No</span><span>:</span></div>
          </td>
          <td style="padding: 0; vertical-align: top;">
            <table style="width: 100%; font-size: 11px; border-collapse: collapse;">
              <tr style="border-bottom: 1px solid #ddd;"><td style="padding: 2px 8px;">Total</td><td style="padding: 2px 8px; text-align: right; font-weight: 600;">{{ inr(afterItemDiscount) }}</td></tr>
              <tr v-if="invoiceDiscountOnly > 0" style="border-bottom: 1px solid #ddd;"><td style="padding: 2px 8px;">Discount</td><td style="padding: 2px 8px; text-align: right;">-{{ inr(invoiceDiscountOnly) }}</td></tr>
              <tr v-if="invoice.sgst_total > 0" style="border-bottom: 1px solid #ddd;"><td style="padding: 2px 8px;">{{ sgstLabel() }}</td><td style="padding: 2px 8px; text-align: right;">{{ inr(invoice.sgst_total) }}</td></tr>
              <tr v-if="invoice.cgst_total > 0" style="border-bottom: 1px solid #ddd;"><td style="padding: 2px 8px;">{{ cgstLabel() }}</td><td style="padding: 2px 8px; text-align: right;">{{ inr(invoice.cgst_total) }}</td></tr>
              <tr v-if="invoice.igst_total > 0" style="border-bottom: 1px solid #ddd;"><td style="padding: 2px 8px;">{{ igstLabel() }}</td><td style="padding: 2px 8px; text-align: right;">{{ inr(invoice.igst_total) }}</td></tr>
              <tr style="border-bottom: 1px solid #ddd;"><td style="padding: 2px 8px;">Round-off</td><td style="padding: 2px 8px; text-align: right;">{{ inr(Math.round(parseFloat(invoice.total||0)) - parseFloat(invoice.total||0)) }}</td></tr>
            </table>
          </td>
        </tr>
      </table>

      <!-- Amount in words + NET AMOUNT -->
      <table v-if="!isDC && ts.show_words" class="trad-full" :style="{ borderTop: `2px solid ${pc}` }">
        <tr>
          <td style="width: 55%; padding: 4px 10px; font-size: 11px; border-right: 1px solid #000;">
            <span style="font-weight: 700;">RS.</span> {{ amountInWords(invoice.total) }}
          </td>
          <td style="padding: 4px 10px; text-align: right;">
            <span :style="{ fontSize: '10px', fontWeight: 700, background: pc, color: '#fff', padding: '2px 8px' }">{{ lbl('label_net_amount', 'NET-AMOUNT') }}</span>
            <p style="font-size: 16px; font-weight: 900; margin-top: 2px;">{{ inr(Math.round(parseFloat(invoice.total||0))) }}</p>
            <div v-if="invoice.amount_paid > 0" style="font-size: 11px; color: #15803d; margin-top: 1px;">Paid: {{ inr(invoice.amount_paid) }}</div>
            <div v-if="invoice.amount_due > 0" style="font-size: 12px; font-weight: 800; color: #dc2626; margin-top: 1px;">{{ lbl('label_balance_due', 'Balance Due') }}: {{ inr(invoice.amount_due) }}</div>
          </td>
        </tr>
      </table>

      <!-- HSN-wise Tax Summary -->
      <table v-if="!isDC && hsnSummary.length > 0 && (invoice.cgst_total > 0 || invoice.sgst_total > 0 || invoice.igst_total > 0)" class="trad-full" :style="{ borderTop: `2px solid ${pc}` }">
        <thead>
          <tr style="background: #f3f4f6;">
            <th rowspan="2" style="padding: 4px 8px; font-size: 11px; border-right: 1px solid #000; border-bottom: 1px solid #000;">HSN/SAC</th>
            <th rowspan="2" style="padding: 4px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-bottom: 1px solid #000;">Taxable Value</th>
            <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; font-size: 11px; text-align: center; border-right: 1px solid #000; border-bottom: 1px solid #000;">Central Tax</th>
            <th v-if="invoice.supply_type !== 'inter'" colspan="2" style="padding: 4px 8px; font-size: 11px; text-align: center; border-right: 1px solid #000; border-bottom: 1px solid #000;">State Tax</th>
            <th v-if="invoice.supply_type === 'inter'" colspan="2" style="padding: 4px 8px; font-size: 11px; text-align: center; border-right: 1px solid #000; border-bottom: 1px solid #000;">Integrated Tax</th>
            <th rowspan="2" style="padding: 4px 8px; font-size: 11px; text-align: right; border-bottom: 1px solid #000;">Total Tax</th>
          </tr>
          <tr style="background: #f3f4f6;">
            <th style="padding: 3px 8px; font-size: 11px; text-align: center; border-right: 1px solid #ddd; border-bottom: 1px solid #000;">Rate</th>
            <th style="padding: 3px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-bottom: 1px solid #000;">Amount</th>
            <template v-if="invoice.supply_type !== 'inter'">
              <th style="padding: 3px 8px; font-size: 11px; text-align: center; border-right: 1px solid #ddd; border-bottom: 1px solid #000;">Rate</th>
              <th style="padding: 3px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-bottom: 1px solid #000;">Amount</th>
            </template>
          </tr>
        </thead>
        <tbody>
          <tr v-for="row in hsnSummary" :key="row.hsn + '_' + row.rate" style="border-bottom: 1px solid #ddd;">
            <td style="padding: 3px 8px; font-size: 11px; font-family: monospace; border-right: 1px solid #000;">{{ row.hsn }}</td>
            <td style="padding: 3px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000;">{{ inr(row.taxable) }}</td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; font-size: 11px; text-align: center; border-right: 1px solid #ddd;">{{ row.rate / 2 }}%</td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000;">{{ inr(row.cgst) }}</td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; font-size: 11px; text-align: center; border-right: 1px solid #ddd;">{{ row.rate / 2 }}%</td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 3px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000;">{{ inr(row.sgst) }}</td>
            <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; font-size: 11px; text-align: center; border-right: 1px solid #ddd;">{{ row.rate }}%</td>
            <td v-if="invoice.supply_type === 'inter'" style="padding: 3px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000;">{{ inr(row.igst) }}</td>
            <td style="padding: 3px 8px; font-size: 11px; text-align: right; font-weight: 600;">{{ inr(row.cgst + row.sgst + row.igst) }}</td>
          </tr>
          <tr style="background: #f9fafb; font-weight: 700;">
            <td style="padding: 4px 8px; font-size: 11px; border-right: 1px solid #000; border-top: 1px solid #000;">Total</td>
            <td style="padding: 4px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-top: 1px solid #000;">{{ inr(afterItemDiscount) }}</td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border-right: 1px solid #ddd; border-top: 1px solid #000;"></td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-top: 1px solid #000;">{{ inr(invoice.cgst_total) }}</td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; border-right: 1px solid #ddd; border-top: 1px solid #000;"></td>
            <td v-if="invoice.supply_type !== 'inter'" style="padding: 4px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-top: 1px solid #000;">{{ inr(invoice.sgst_total) }}</td>
            <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; border-right: 1px solid #ddd; border-top: 1px solid #000;"></td>
            <td v-if="invoice.supply_type === 'inter'" style="padding: 4px 8px; font-size: 11px; text-align: right; border-right: 1px solid #000; border-top: 1px solid #000;">{{ inr(invoice.igst_total) }}</td>
            <td style="padding: 4px 8px; font-size: 11px; text-align: right; border-top: 1px solid #000;">{{ inr(hsnTaxTotal) }}</td>
          </tr>
        </tbody>
      </table>
      <div v-if="!isDC && hsnTaxTotal > 0" style="padding: 3px 12px; font-size: 11px; border-top: 1px solid #ddd;">
        <span style="font-weight: 600;">Tax Amount (in words) :</span> INR {{ amountInWords(hsnTaxTotal) }} Only
      </div>

      <!-- Bank Details -->
      <div v-if="ts.show_bank && !isDC && (business?.bank_name || business?.upi_id)" :style="{ borderTop: `1px solid ${pc}`, padding: '4px 10px', textAlign: 'center' }">
        <p style="font-size: 12px; font-weight: 800; margin-bottom: 3px;">Company's Bank Details</p>
        <div style="display: flex; justify-content: center; gap: 24px; font-size: 11px;">
          <div style="text-align: left;">
            <div v-if="business?.bank_account_holder || business?.name"><span style="font-weight: 600;">A/C Holder's Name</span> : {{ business?.bank_account_holder || business?.name }}</div>
            <div v-if="business?.bank_account_no"><span style="font-weight: 600;">A/C No</span> : {{ business.bank_account_no }}</div>
          </div>
          <div style="text-align: left;">
            <div v-if="business?.bank_name"><span style="font-weight: 600;">Bank Name</span> : {{ business.bank_name }}</div>
            <div v-if="business?.bank_ifsc"><span style="font-weight: 600;">IFSC/Branch</span> : {{ business.bank_ifsc }}</div>
          </div>
        </div>
        <div v-if="ts.show_qr && qrDataUrl && invoice?.amount_due > 0" style="margin-top: 8px;">
          <img :src="qrDataUrl" style="width: 72px; height: 72px; margin: 0 auto; border: 1px solid #ddd;" alt="UPI QR" />
          <p style="font-size: 11px; color: #666;">Scan to Pay via UPI</p>
        </div>
      </div>

      <!-- Signatures -->
      <table v-if="ts.show_signature" class="trad-full" :style="{ borderTop: `2px solid ${pc}` }">
        <tr>
          <td :style="{ width: '33%', padding: '6px 10px', verticalAlign: 'bottom', height: '50px', borderRight: `1px solid ${pc}` }">
            <div :style="{ borderTop: `1px solid ${pc}`, paddingTop: '2px', textAlign: 'center', fontSize: '10px', fontWeight: 600 }">Receiver's Signature</div>
          </td>
          <td :style="{ width: '34%', padding: '6px 10px', verticalAlign: 'bottom', borderRight: `1px solid ${pc}` }">
            <div :style="{ borderTop: `1px solid ${pc}`, paddingTop: '2px', textAlign: 'center', fontSize: '10px', fontWeight: 600 }">Checked by</div>
          </td>
          <td style="width: 33%; padding: 6px 10px; vertical-align: top; text-align: right;">
            <p style="font-size: 12px; font-weight: 700; font-style: italic;">For {{ business?.name || invoice.business_name }}</p>
            <div style="height: 30px;"></div>
            <p style="font-size: 11px; font-weight: 600; text-align: right;">{{ lbl('label_auth_sig', 'Authorised Signatory') }}</p>
          </td>
        </tr>
      </table>

      <!-- Terms -->
      <div v-if="ts.show_terms" :style="{ borderTop: `1px solid ${pc}`, padding: '3px 10px' }">
        <p style="font-size: 11px; font-weight: 700;">Terms & Conditions</p>
        <p v-if="invoice.terms || business?.invoice_terms" style="font-size: 11px; color: #333; margin-top: 1px;">{{ invoice.terms || business?.invoice_terms }}</p>
      </div>

      <!-- Footer -->
      <div style="border-top: 1px solid #000; padding: 6px; text-align: center;">
        <p style="font-size: 11px; font-style: italic; color: #666;">{{ ts.custom_footer || 'This is a Computer Generated Invoice' }}</p>
      </div>
    </div>

    <!-- Mobile action bar (hidden when printing) -->
    <div v-if="!loading && !error && invoice && isAndroidBluetooth" class="no-print fixed bottom-16 left-4 right-4 z-[99] mx-auto max-w-lg rounded-lg border border-blue-200 bg-blue-50 p-4 text-sm text-blue-950 shadow-lg">
      To print on the paired PSF588, install a 58mm ESC/POS Bluetooth print service, enable it in Android Settings &gt; Printing, and add the printer there. Then tap Print below and select PSF588. Bluetooth pairing alone does not add it to Android's print list.
    </div>
    <div v-if="!loading && !error && invoice" class="print-actions no-print">
      <button @click="goBack" class="print-action-btn">Back</button>
      <button @click="triggerPrint" class="print-action-btn print-action-primary">Print</button>
      <button @click="downloadPdf" class="print-action-btn">PDF</button>
    </div>
  </div>
</template>

<style>
* { box-sizing: border-box; margin: 0; padding: 0; }
body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; background: white; color: #111; }
.print-page { max-width: 210mm; margin: 0 auto; padding: 20px; padding-bottom: 80px; }
.invoice-doc { background: white; }
body.paper-a3 .print-page { max-width: 297mm; }
body.paper-thermal80 .print-page { width: 80mm; padding: 2mm 3mm; }
body.paper-thermal58 .print-page { width: 58mm; padding: 2mm 3mm; }
.receipt-doc { width: 100%; color: #000; background: #fff; font: 11px/1.35 Arial, sans-serif; overflow-wrap: anywhere; }
.receipt-doc h1 { font-size: 15px; line-height: 1.15; font-weight: 800; margin: 0 0 1mm; }
.receipt-doc p { margin: 1mm 0; }
.receipt-header, .receipt-title, .receipt-thanks { text-align: center; }
.receipt-logo { display: block; max-width: 16mm; max-height: 16mm; object-fit: contain; margin: 0 auto 1mm; }
.receipt-title { font-size: 12px; font-weight: 800; text-transform: uppercase; margin: 1mm 0; }
.receipt-rule { border-top: 1px dashed #000; margin: 2mm 0; }
.receipt-pair { display: flex; justify-content: space-between; align-items: baseline; gap: 2mm; }
.receipt-pair > :last-child { text-align: right; }
.receipt-item { padding: 1.5mm 0; border-bottom: 1px dotted #666; break-inside: avoid; }
.receipt-item > strong { display: block; }
.receipt-item p { font-size: 11px; }
.receipt-total { font-size: 15px; font-weight: 800; }
.receipt-qr { display: block; width: 22mm; height: 22mm; margin: 2mm auto; image-rendering: pixelated; }
.receipt-thanks { font-weight: 700; margin: 3mm 0 5mm !important; }
/* Traditional template */
.trad-page { display: flex; flex-direction: column; min-height: calc(100vh - 40px); }
.trad-items-wrap { flex: 1; display: flex; flex-direction: column; }
.trad-items-wrap .trad-items { flex: 1; }
@media print { .trad-page { min-height: 100%; } }
.trad { border: 2px solid #000; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif; color: #000; }
.trad-full { width: 100%; border-collapse: collapse; }
.trad-full td, .trad-full th { border: none; }
.trad-items th { padding: 5px 4px; font-size: 11px; font-weight: 700; border-bottom: 2px solid #000; border-right: 1px solid #ccc; text-align: center; background: #f9f9f9; }
.trad-items th:last-child { border-right: none; }
.trad-items td { padding: 4px; font-size: 11px; border-bottom: 1px solid #eee; border-right: 1px solid #eee; }
.trad-items td:last-child { border-right: none; }
.trad-items tbody tr:last-child td { border-bottom: none; }
.trad-spacer-row td { padding: 0; height: 100%; }
/* Mobile action bar */
.print-actions { position: fixed; bottom: 0; left: 0; right: 0; display: flex; gap: 8px; padding: 12px 16px; background: #1f2937; z-index: 100; }
.print-action-btn { flex: 1; padding: 10px 0; border: 1px solid rgba(255,255,255,0.2); border-radius: 10px; background: rgba(255,255,255,0.1); color: white; font-size: 14px; font-weight: 600; cursor: pointer; }
.print-action-btn:active { opacity: 0.7; }
.print-action-primary { background: rgb(var(--brand-600)); border-color: rgb(var(--brand-600)); }
@media print {
  .no-print { display: none !important; }
  html, body { width: 100%; height: auto; margin: 0; padding: 0; }
  .print-page { max-width: 100%; width: 100%; padding: 0; padding-bottom: 0; margin: 0; }
  body.paper-thermal58 .print-page { width: 58mm; padding: 2mm 3mm; }
  body.paper-thermal80 .print-page { width: 80mm; padding: 2mm 3mm; }
  /* Multi-page print support */
  .invoice-doc { overflow: visible !important; height: auto !important; }
  .invoice-doc table { page-break-inside: auto; }
  .invoice-doc tr { page-break-inside: avoid; page-break-after: auto; }
  .invoice-doc thead { display: table-header-group; }
  .invoice-doc tfoot { display: table-footer-group; }
  .invoice-doc .grid { break-inside: avoid; }
  .invoice-doc .border-b { break-inside: avoid; }
  /* Compact print rows */
  .invoice-doc table td, .invoice-doc table th { line-height: 1.2; }
  .trad-items td { padding: 3px 4px !important; }
  .trad-items th { padding: 4px 4px !important; }
}
.flex { display: flex; }
.grid { display: grid; }
.grid-cols-2 { grid-template-columns: 1fr 1fr; }
.gap-4 { gap: 1rem; }
.gap-6 { gap: 1.5rem; }
.gap-3 { gap: 0.75rem; }
.gap-2 { gap: 0.5rem; }
.gap-8 { gap: 2rem; }
.items-center { align-items: center; }
.items-start { align-items: flex-start; }
.justify-between { justify-content: space-between; }
.text-left { text-align: left; }
.text-right { text-align: right; }
.text-center { text-align: center; }
.font-mono { font-family: monospace; }
.font-bold { font-weight: 700; }
.font-semibold { font-weight: 600; }
.font-medium { font-weight: 500; }
.font-black { font-weight: 900; }
.text-xs { font-size: 0.75rem; }
.text-sm { font-size: 0.875rem; }
.text-base { font-size: 1rem; }
.text-2xl { font-size: 1.5rem; }
.uppercase { text-transform: uppercase; }
.tracking-widest { letter-spacing: 0.1em; }
.italic { font-style: italic; }
.min-h-screen { min-height: 100vh; }
.shrink-0 { flex-shrink: 0; }
.flex-1 { flex: 1; }
.w-7 { width: 1.75rem; }
.w-8 { width: 2rem; }
.w-12 { width: 3rem; }
.w-20 { width: 5rem; }
.w-52 { width: 13rem; }
.h-8 { height: 2rem; }
.h-12 { height: 3rem; }
.h-20 { height: 5rem; }
.mb-1 { margin-bottom: 0.25rem; }
.mb-2 { margin-bottom: 0.5rem; }
.mb-4 { margin-bottom: 1rem; }
.mb-6 { margin-bottom: 1.5rem; }
.mt-1 { margin-top: 0.25rem; }
.mt-4 { margin-top: 1rem; }
.mt-8 { margin-top: 2rem; }
.mt-12 { margin-top: 3rem; }
.p-8 { padding: 2rem; }
.px-2 { padding-left: 0.5rem; padding-right: 0.5rem; }
.px-3 { padding-left: 0.75rem; padding-right: 0.75rem; }
.py-2 { padding-top: 0.5rem; padding-bottom: 0.5rem; }
.pb-3 { padding-bottom: 0.75rem; }
.pb-4 { padding-bottom: 1rem; }
.pt-1 { padding-top: 0.25rem; }
.pt-2 { padding-top: 0.5rem; }
.pr-3 { padding-right: 0.75rem; }
.pb-1 { padding-bottom: 0.25rem; }
.space-y-0\.5 > * + * { margin-top: 0.125rem; }
.space-y-1 > * + * { margin-top: 0.25rem; }
.border-b { border-bottom: 1px solid; }
.border-b-2 { border-bottom: 2px solid; }
.border-t { border-top: 1px solid; }
.border-gray-100 { border-color: #f3f4f6; }
.border-gray-200 { border-color: #e5e7eb; }
.border-gray-300 { border-color: #d1d5db; }
.border-gray-400 { border-color: #9ca3af; }
.border-gray-800 { border-color: #1f2937; }
.bg-gray-800 { background-color: #1f2937; }
.bg-amber-50 { background-color: #fffbeb; }
.border-amber-400 { border-color: #fbbf24; }
.text-white { color: white; }
.text-gray-400 { color: #9ca3af; }
.text-gray-500 { color: #6b7280; }
.text-gray-600 { color: #4b5563; }
.text-gray-700 { color: #374151; }
.text-gray-800 { color: #1f2937; }
.text-gray-900 { color: #111827; }
.text-blue-800 { color: #1e40af; }
.text-green-700 { color: #15803d; }
.text-red-500 { color: #ef4444; }
.text-red-600 { color: #dc2626; }
.text-amber-700 { color: #b45309; }
.rounded-lg { border-radius: 0.5rem; }
.border { border: 1px solid #e5e7eb; }
.object-contain { object-fit: contain; }
table { width: 100%; border-collapse: collapse; }
.animate-spin { animation: spin 1s linear infinite; }
@keyframes spin { from { transform: rotate(0deg); } to { transform: rotate(360deg); } }
.w-full { width: 100%; }
</style>
