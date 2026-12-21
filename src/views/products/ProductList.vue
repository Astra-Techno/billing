<script setup>
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import { task, all, list } from '../../api'
import { fetchAllPages, listPages } from '../../utils/paging'
import HelpIcon from '../../components/HelpIcon.vue'
import ProductForm from './ProductForm.vue'
import { inr } from '../../utils/currency'
import { useTour } from '../../composables/useTour'
import { usePagedList } from '../../composables/usePagedList'
import { useRole } from '../../composables/useRole'

const { startTour, isTourSeen } = useTour('product-list', [
  { target: '[data-tour="prod-search"]', title: 'Search Items', text: 'Search by name, HSN/SAC, SKU, or price. Filter by type using the dropdown.' },
  { target: '[data-tour="prod-add"]', title: 'Add Item', text: 'Create a new product or service that can be used in invoices.' },
  { target: '[data-tour="prod-list"]', title: 'Your Items', text: 'Tap any item to edit its name, price, or tax rate.' },
])

const { can } = useRole()
const router      = useRouter()
const route       = useRoute()
const taxRates    = ref([])
const deleteTarget = ref(null)
const deleting    = ref(false)
const typeFilter  = ref('')

// Persistent left panel collapse
const panelCollapsed = ref(localStorage.getItem('product_panel_collapsed') === '1')
function togglePanel() {
  panelCollapsed.value = !panelCollapsed.value
  localStorage.setItem('product_panel_collapsed', panelCollapsed.value ? '1' : '0')
}
window.addEventListener('billing:toggle-panel', togglePanel)
onBeforeUnmount(() => window.removeEventListener('billing:toggle-panel', togglePanel))

function listParams() {
  const p = { 'filter.active': 1, sort_by: 'p.name', sort_order: 'asc' }
  if (typeFilter.value) p['filter.type'] = typeFilter.value
  return p
}

const { items: products, loading, loadingMore, total, hasMore, search, onSearch, loadMore, reload } = usePagedList('Product', {
  limit: 50,
  params: listParams,
  listRouteName: 'Products',
  scrollContainer: '#product-scroll',
})

onMounted(async () => {
  try { taxRates.value = (await all('TaxRate')).data?.data || [] } catch {}
  setTimeout(() => { if (!isTourSeen()) startTour() }, 800)
})

watch(typeFilter, () => reload())

async function load() { await reload() }

const filteredProducts = () => products.value

function openAdd() {
  router.push('/products/new')
}

function onRowClick(p) {
  router.push(`/products/${p.id}/edit`)
}

async function confirmDelete() {
  deleting.value = true
  try {
    await task('Product', 'delete', { id: deleteTarget.value.id })
    deleteTarget.value = null
    await load()
  } catch { deleteTarget.value = null }
  finally { deleting.value = false }
}

function taxLabel(id) {
  const t = taxRates.value.find(t => t.id == id)
  return t ? `${t.name} (${t.rate}%)` : '—'
}

const typeColors = { product: 'bg-blue-100 text-blue-700', service: 'bg-purple-100 text-purple-700' }

// Every item that matches the search and filter, not only the pages
// scrolled into view: export and labels used to stop at the first 50.
const fetchingAll = ref(false)
async function allMatching() {
  if (!hasMore.value) return filteredProducts()
  fetchingAll.value = true
  try {
    const params = listParams()
    if (search.value) params['filter.search'] = `%${search.value}%`
    return await fetchAllPages(listPages(list, 'Product', params))
  } finally {
    fetchingAll.value = false
  }
}

// ── CSV export ──────────────────────────────────────────────────────────────
async function exportCsv() {
  if (fetchingAll.value) return
  const rows = await allMatching()
  if (!rows.length) return
  const headers = ['Type', 'Name', 'POS Category', 'HSN/SAC', 'SKU', 'Barcode', 'Unit', 'Price', 'Discount Type', 'Discount', 'Tax Rate %', 'Description']
  const escape = v => `"${String(v ?? '').replace(/"/g, '""')}"`
  const lines = [
    headers.join(','),
    ...rows.map(r => [
      escape(r.type),
      escape(r.name),
      escape(r.pos_category || ''),
      escape(r.hsn_sac || ''),
      escape(r.sku || ''),
      escape(r.barcode || ''),
      escape(r.unit || ''),
      parseFloat(r.price || 0).toFixed(2),
      escape(r.discount_type || ''),
      parseFloat(r.discount_value || 0),
      r.gst_rate != null ? r.gst_rate : '',
      escape(r.description || ''),
    ].join(','))
  ]
  const blob = new Blob([lines.join('\n')], { type: 'text/csv;charset=utf-8;' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = `products-${new Date().toISOString().split('T')[0]}.csv`
  a.click()
  URL.revokeObjectURL(url)
}

// ── CSV import ──────────────────────────────────────────────────────────────
const showImportModal = ref(false)
const importFile      = ref(null)
const importing       = ref(false)
const importResult    = ref(null)
const importError     = ref('')
const importLocations = ref([])
const importLocationId = ref('')

async function openImportModal() {
  showImportModal.value = true
  try {
    const res = await task('Product', 'loadForm', {})
    importLocations.value = res.data?.data?.locations || []
    if (!importLocationId.value && importLocations.value.length) {
      const def = importLocations.value.find(l => +l.is_default)
      importLocationId.value = def ? def.id : importLocations.value[0].id
    }
  } catch { /* locations optional */ }
}

function downloadTemplate() {
  const headers = 'Type,Name,POS Category,HSN/SAC,SKU,Barcode,Unit,Price,Includes GST,Discount Type,Discount,Purchase Price,MRP,Tax Rate %,Track Stock,Low Stock Alert,Purchase Unit,Unit Conversion,Batch Tracking,Expiry Tracking,Serial Tracking,Status,Description,Stock,Shop Price,Shop GST %'
  const sample1 = 'product,Tea Packet 250g,Grocery,0902,TEA-001,8901030000001,Nos,100.00,yes,percent,5,80.00,120.00,18,yes,10,Box,12,no,yes,no,active,Assam CTC Black Tea,50,105.00,'
  const sample2 = 'product,Paracetamol 500mg,Pharmacy,3004,MED-001,8901030000002,Strip,25.00,no,percent,0,18.00,30.00,12,yes,50,Box,10,yes,yes,no,active,Pain relief tablets,100,,0'
  const sample3 = 'service,Consulting,Services,9983,SRV-001,,Hrs,1000.00,no,percent,0,,,18,no,0,Hrs,1,no,no,no,active,Hourly IT Consulting,,,'
  const blob = new Blob([headers + '\n' + sample1 + '\n' + sample2 + '\n' + sample3 + '\n'], { type: 'text/csv;charset=utf-8;' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = 'product-import-template.csv'
  a.click()
  URL.revokeObjectURL(url)
}

function onFileChange(e) {
  importFile.value = e.target.files?.[0] || null
  importResult.value = null
  importError.value = ''
}

async function doImport() {
  if (!importFile.value) return
  importing.value = true
  importResult.value = null
  importError.value = ''
  try {
    const text = await importFile.value.text()
    const payload = { csv: text }
    if (importLocationId.value) payload.location_id = importLocationId.value
    const { data } = await task('Product', 'import', payload)
    if (!data.success) { importError.value = data.message; importing.value = false; return }
    importResult.value = data.data
    await load()
  } catch (e) {
    importError.value = e.response?.data?.message || 'Import failed.'
  }
  importing.value = false
}

function closeImportModal() {
  showImportModal.value = false
  importFile.value = null
  importResult.value = null
  importError.value = ''
  importLocationId.value = ''
}

// ── Bulk barcode print ────────────────────────────────────────────────────
async function printBarcodes() {
  if (fetchingAll.value) return
  // Open the window before the wait, or the browser treats it as a pop-up.
  const w = window.open('', '_blank')
  if (!w) return
  const rows = (await allMatching()).filter(p => p.barcode)
  if (!rows.length) { w.close(); return }
  if (!rows.length) return
  const JsBarcode = (await import('jsbarcode')).default
  const labels = rows.map(p => {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg')
    try {
      JsBarcode(svg, p.barcode, {
        format: p.barcode.length === 13 ? 'EAN13' : p.barcode.length === 8 ? 'EAN8' : 'CODE128',
        width: 1.8, height: 40, displayValue: true, fontSize: 10, margin: 2,
      })
    } catch { return '' }
    return `<div class="label"><p class="name">${p.name}</p>${svg.outerHTML}<p class="price">₹${parseFloat(p.price||0).toFixed(2)}</p></div>`
  }).filter(Boolean)
  if (!labels.length) { w.close(); return }
  w.document.write(`<!DOCTYPE html><html><head><title>Barcode Labels</title><style>*{margin:0;padding:0;box-sizing:border-box}body{font-family:sans-serif;padding:4mm}.grid{display:flex;flex-wrap:wrap;gap:2mm}.label{width:48mm;border:0.5px dashed #ccc;padding:2mm;text-align:center;page-break-inside:avoid}.name{font-size:8px;font-weight:700;margin-bottom:1mm;overflow:hidden;white-space:nowrap;text-overflow:ellipsis}.price{font-size:9px;font-weight:700;margin-top:1mm}svg{max-width:100%;height:auto}@media print{.label{border-color:#eee}}</style></head><body><div class="grid">${labels.join('')}</div></body></html>`)
  w.document.close()
  w.onafterprint = () => w.close()
  setTimeout(() => w.print(), 400)
}

</script>

<template>
  <div class="flex flex-col lg:flex-row h-full min-h-0 w-full overflow-hidden">
    
    <!-- Left Pane: List -->
    <div id="c3-left-panel" :class="[
      'split-pane-left transition-all duration-300 relative z-30 h-full',
      $route.name !== 'Products' ? 'hidden lg:flex' : '',
      panelCollapsed && $route.name !== 'Products' ? 'lg:!w-0 lg:!min-w-0 lg:overflow-hidden lg:!p-0 lg:!border-0' : ''
    ]">
      
      <!-- Top Sticky Header Area -->
      <div class="px-5 py-4 border-b border-gray-200/60 bg-white/60 backdrop-blur-md sticky top-0 z-10">
        <!-- Header & Actions -->
        <div class="flex justify-between items-center mb-4">
            <h2 class="font-bold text-gray-900 text-sm tracking-tight flex items-center gap-2">Items <HelpIcon section="products" class="w-3.5 h-3.5" />
              <button @click="startTour()" class="text-[10px] font-bold text-primary-500 hover:text-primary-700 ml-1" title="Take a tour">Tour</button>
            </h2>
            <div class="flex gap-1.5">
                <!-- Print Barcodes -->
                <button @click="printBarcodes" :disabled="fetchingAll" title="Print barcode labels" aria-label="Print barcode labels" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
                    <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" d="M3 7V5a2 2 0 012-2h2m10 0h2a2 2 0 012 2v2m0 10v2a2 2 0 01-2 2h-2M5 21H3a2 2 0 01-2-2v-2m5-4h8m-4-4v8"/></svg>
                </button>
                <!-- Import -->
                <button v-if="can('products.create')" @click="openImportModal()" title="Import CSV" aria-label="Import CSV" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
                    <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M4 16v2a2 2 0 002 2h12a2 2 0 002-2v-2M7 10l5 5 5-5M12 15V3"/></svg>
                </button>
                <!-- Export -->
                <button @click="exportCsv" :disabled="fetchingAll" title="Export CSV" aria-label="Export CSV" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
                    <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M4 16v2a2 2 0 002 2h12a2 2 0 002-2v-2M7 14l5-5 5 5M12 9v12"/></svg>
                </button>
                <!-- New Product -->
                <button v-if="can('products.create')" @click="openAdd" data-tour="prod-add" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
                    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M12 4v16m8-8H4"/></svg>
                </button>
            </div>
        </div>

        <!-- Search & Filter -->
        <div class="mb-2 space-y-2 animate-fade-in-up">
            <div class="flex gap-2">
                <input :value="search" @input="onSearch($event.target.value)" type="text" data-tour="prod-search"
                  class="flex-1 bg-white border border-gray-200 shadow-sm text-gray-900 text-xs font-semibold rounded-lg focus:ring-2 focus:ring-primary-500/20 focus:border-primary-500 block px-3 py-2 transition-all min-w-0"
                  placeholder="Search name, HSN, SKU, price..." />
                  
                <div class="shrink-0 w-24 relative">
                  <select v-model="typeFilter" class="w-full h-full bg-white border border-gray-200 shadow-sm text-gray-700 text-[11px] rounded-lg focus:ring-2 focus:ring-primary-500/20 focus:border-primary-500 pl-2.5 pr-6 appearance-none cursor-pointer font-bold transition-all">
                    <option value="">All</option>
                    <option value="product">Products</option>
                    <option value="service">Services</option>
                  </select>
                  <svg class="w-3 h-3 text-gray-400 absolute right-2 top-1/2 -translate-y-1/2 pointer-events-none" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M19 9l-7 7-7-7"/></svg>
                </div>
            </div>
        </div>
      </div>

      <!-- Scrollable List -->
      <div id="product-scroll" class="flex-1 overflow-y-auto px-3 py-3 space-y-1.5 custom-scrollbar min-h-0" data-tour="prod-list">

          <div v-if="loading" class="space-y-1.5">
            <div v-for="i in 6" :key="i" class="p-4 rounded-xl border border-gray-100 bg-white/40 animate-pulse flex justify-between items-center gap-3">
              <div class="w-8 h-8 rounded-lg bg-gray-200 shrink-0"></div>
              <div class="space-y-2 flex-1"><div class="h-3.5 bg-gray-200 rounded w-24"></div><div class="h-2.5 bg-gray-100 rounded w-16"></div></div>
              <div class="h-3.5 bg-gray-200 rounded w-16 shrink-0"></div>
            </div>
          </div>

          <div v-else-if="!filteredProducts().length" class="p-8 text-center">
            <div class="w-12 h-12 rounded-full bg-gray-100 flex items-center justify-center mx-auto mb-3">
              <svg class="w-5 h-5 text-gray-400" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M20 7l-8-4-8 4m16 0l-8 4m8-4v10l-8 4m0-10L4 7m8 4v10M4 7v10l8 4"/></svg>
            </div>
            <p class="font-bold text-gray-900 text-[13px]">No items found</p>
            <p class="text-[11px] text-gray-500 mt-1">Add a product or service to get started</p>
          </div>

          <div v-else v-for="(p, idx) in filteredProducts()" :key="p.id"
            class="p-4 rounded-xl border cursor-pointer transition-all group relative overflow-hidden list-item-1"
            :style="{ animationDelay: (idx * 0.05) + 's' }"
            :class="[
              $route.params.id == p.id ? 'bg-white border-gray-200 shadow-[0_2px_8px_rgba(0,0,0,0.03)]' : 'border-transparent hover:border-gray-200/60 hover:bg-white hover:shadow-[0_2px_8px_rgba(0,0,0,0.02)]'
            ]"
            @click="onRowClick(p)">
            
            <!-- Active Indicator Line -->
            <div v-if="$route.params.id == p.id" class="absolute left-0 top-0 bottom-0 w-[3px] bg-gray-900 rounded-l-xl"></div>
            
            <div class="flex gap-3 items-center">
                <div class="w-9 h-9 rounded-lg flex items-center justify-center font-bold text-xs border shrink-0 group-hover:scale-105 transition-transform" 
                     :class="p.type === 'service' ? 'bg-purple-50 text-purple-600 border-purple-100' : 'bg-blue-50 text-blue-600 border-blue-100'">
                  {{ p.type === 'service' ? 'S' : 'P' }}
                </div>
                <div class="flex-1 min-w-0">
                    <div class="flex justify-between items-start mb-0.5">
                        <span class="text-[14px] font-bold truncate pr-2 tracking-tight transition-colors"
                              :class="$route.params.id == p.id ? 'text-primary-600' : 'text-gray-900 group-hover:text-primary-600'">
                              {{ p.name }}
                        </span>
                        <span class="text-[13px] font-bold tabular-nums text-gray-900 shrink-0">
                              {{ inr(p.price) }}
                        </span>
                    </div>
                    <div class="flex justify-between items-center mt-1">
                        <span class="text-[11px] font-medium text-gray-500 truncate pr-2 flex items-center gap-1.5">
                            <span v-if="p.hsn_sac" class="font-mono text-gray-400">{{ p.hsn_sac }}</span>
                            <span v-if="p.hsn_sac" class="text-gray-300">•</span>
                            <span>{{ p.unit }}</span>
                        </span>
                        
                        <span class="text-[10px] font-bold px-1.5 py-0.5 rounded tracking-wider flex items-center shrink-0 bg-gray-100 text-gray-500">
                            {{ taxLabel(p.tax_rate_id) }}
                        </span>
                    </div>
                </div>
                <button v-if="can('products.delete')" @click.stop="deleteTarget = p"
                  class="opacity-0 group-hover:opacity-100 absolute top-2 right-2 w-7 h-7 rounded-lg bg-red-50 hover:bg-red-100 text-red-400 hover:text-red-600 flex items-center justify-center transition-all"
                  title="Delete" aria-label="Delete">
                  <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16"/></svg>
                </button>
            </div>
          </div>

          <!-- Load more / total info -->
          <div v-if="!loading && products.length" class="py-3 text-center">
            <button v-if="hasMore" @click="loadMore" :disabled="loadingMore"
              class="px-4 py-2 text-xs font-bold text-primary-600 hover:text-primary-700 bg-primary-50 hover:bg-primary-100 rounded-lg transition-colors disabled:opacity-50">
              {{ loadingMore ? 'Loading…' : `Load more (${products.length} of ${total})` }}
            </button>
            <p v-else class="text-[11px] text-gray-400 font-medium">Showing all {{ total }} items</p>
          </div>
      </div>
    </div>

    <!-- Right Pane: Detail/Form wrapper -->
    <div id="c3-right-view" class="split-pane-right relative z-20 hidden lg:flex" :class="$route.name !== 'Products' ? '!flex' : ''">
      <!-- Panel toggle handle — sits on the left edge, vertically centered -->
      <button v-if="$route.name !== 'Products'" @click.stop="togglePanel" title="Toggle list" aria-label="Show or hide the list"
        class="hidden lg:flex absolute top-1/2 -translate-y-1/2 -left-5 z-40 w-5 h-14 items-center justify-center rounded-r-md bg-gray-200 hover:bg-primary-100 text-gray-500 hover:text-primary-600 transition-all shadow-sm border border-l-0 border-gray-300">
        <svg class="w-3 h-3 transition-transform" :class="panelCollapsed ? 'rotate-180' : ''" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7" />
        </svg>
      </button>
      <router-view v-slot="{ Component }">
        <component v-if="Component" :is="Component" :key="$route.fullPath" @refresh="load" />
        <ProductForm v-else :key="'default-new'" @refresh="load" />
      </router-view>
    </div>

    <!-- Import CSV Modal -->
    <div v-if="showImportModal" class="fixed inset-0 z-50 flex items-center justify-center p-4 bg-gray-900/40 backdrop-blur-sm">
      <div class="bg-white rounded-2xl w-full max-w-xl shadow-2xl p-6 space-y-4 border border-gray-100 animate-fade-in-up">
        <h3 class="font-bold text-[16px] text-gray-900 tracking-tight">Import Products from CSV</h3>

        <div v-if="!importResult" class="space-y-3">
          <p class="text-[12px] text-gray-500">
            All fields in Product Edit are supported:
            <span class="font-mono text-[11px] text-gray-700 block mt-1 bg-gray-50 p-2 rounded-lg border border-gray-200/60 leading-relaxed">Type, Name, POS Category, HSN/SAC, SKU, Barcode, Unit, Price, Includes GST, Discount Type, Discount, Purchase Price, MRP, Tax Rate %, Track Stock, Low Stock Alert, Purchase Unit, Unit Conversion, Batch Tracking, Expiry Tracking, Serial Tracking, Status, Description, Stock, Shop Price, Shop GST %</span>
          </p>
          <p class="text-[11px] text-gray-400">Existing products matched by Name will be updated. New products will be created. Blank optional columns keep their default or existing values.</p>
          <button @click="downloadTemplate" class="text-[12px] font-bold text-primary-500 hover:text-primary-700 underline underline-offset-2">Download sample template</button>

          <div v-if="importLocations.length" class="space-y-1">
            <label class="text-[12px] font-bold text-gray-700">Import to Shop / Godown</label>
            <select v-model="importLocationId" class="w-full text-sm border border-gray-200 rounded-xl px-3 py-2 bg-white focus:ring-2 focus:ring-primary-500 focus:border-primary-500">
              <option value="">No shop (skip stock & shop price)</option>
              <option v-for="loc in importLocations" :key="loc.id" :value="loc.id">
                {{ loc.name }}{{ +loc.is_default ? ' (Default)' : '' }}
              </option>
            </select>
          </div>

          <div class="border-2 border-dashed border-gray-200 rounded-xl p-4 text-center">
            <input type="file" accept=".csv,text/csv" @change="onFileChange" class="text-xs w-full file:mr-3 file:py-1.5 file:px-3 file:rounded-lg file:border-0 file:text-xs file:font-bold file:bg-primary-50 file:text-primary-600 hover:file:bg-primary-100 cursor-pointer" />
          </div>

          <p v-if="importError" class="text-[12px] text-red-600 font-bold">{{ importError }}</p>

          <div class="flex gap-2.5 mt-2">
            <button @click="closeImportModal" class="flex-1 px-4 py-2.5 bg-gray-100 hover:bg-gray-200 rounded-xl text-[13px] font-bold text-gray-700 transition-colors" :disabled="importing">Cancel</button>
            <button @click="doImport" :disabled="!importFile || importing" class="flex-1 px-4 py-2.5 bg-primary-600 hover:bg-primary-700 text-white shadow-md shadow-primary-600/20 border border-primary-600 rounded-xl text-[13px] font-bold transition-all disabled:opacity-60 flex justify-center items-center">
              {{ importing ? 'Importing…' : 'Import' }}
            </button>
          </div>
        </div>

        <div v-else class="space-y-3">
          <div class="bg-green-50 border border-green-200 rounded-xl p-3 text-[12px] text-green-800">
            <p class="font-bold">Import complete</p>
            <p class="mt-1">
              Created: <span class="font-bold">{{ importResult.created }}</span>
              &nbsp; Updated: <span class="font-bold">{{ importResult.updated }}</span>
            </p>
          </div>
          <ul v-if="importResult.errors?.length" class="text-[11px] text-red-600 space-y-0.5 max-h-32 overflow-y-auto">
            <li v-for="(err, i) in importResult.errors" :key="i">Row {{ err.row }}: {{ err.message }}</li>
          </ul>
          <button @click="closeImportModal" class="w-full px-4 py-2.5 bg-gray-100 hover:bg-gray-200 rounded-xl text-[13px] font-bold text-gray-700 transition-colors">Close</button>
        </div>
      </div>
    </div>

    <!-- Delete confirm -->
    <div v-if="deleteTarget && can('products.delete')" class="fixed inset-0 z-50 flex items-center justify-center p-4 bg-gray-900/40 backdrop-blur-sm">
      <div class="bg-white rounded-2xl w-full max-w-sm shadow-2xl p-6 space-y-4 border border-gray-100 animate-fade-in-up">
        <h3 class="font-bold text-[16px] text-gray-900 tracking-tight">Delete "{{ deleteTarget.name }}"?</h3>
        <p class="text-[13px] text-gray-500">This cannot be undone. Any bills using this item will keep their data.</p>
        <div class="flex gap-2.5 mt-2">
          <button @click="deleteTarget = null" class="flex-1 px-4 py-2.5 bg-gray-100 hover:bg-gray-200 rounded-xl text-[13px] font-bold text-gray-700 transition-colors" :disabled="deleting">Cancel</button>
          <button @click="confirmDelete" :disabled="deleting" class="flex-1 px-4 py-2.5 bg-red-600 hover:bg-red-700 text-white shadow-md shadow-red-600/20 border border-red-600 rounded-xl text-[13px] font-bold transition-all disabled:opacity-60 flex justify-center items-center">
            {{ deleting ? 'Deleting…' : 'Delete' }}
          </button>
        </div>
      </div>
    </div>
  </div>
</template>
