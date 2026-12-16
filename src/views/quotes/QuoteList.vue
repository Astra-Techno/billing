<script setup>
import { ref, onMounted, onBeforeUnmount } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { inr } from '../../utils/currency'
import { fmtDateShort } from '../../utils/date'
import HelpIcon from '../../components/HelpIcon.vue'
import QuoteForm from './QuoteForm.vue'
import { usePagedList } from '../../composables/usePagedList'
import { useRole } from '../../composables/useRole'

const { can } = useRole()
const route       = useRoute()
const router      = useRouter()
const showFilters = ref(false)

// Persistent left panel collapse
const panelCollapsed = ref(localStorage.getItem('quote_panel_collapsed') === '1')
function togglePanel() {
  panelCollapsed.value = !panelCollapsed.value
  localStorage.setItem('quote_panel_collapsed', panelCollapsed.value ? '1' : '0')
}
window.addEventListener('billing:toggle-panel', togglePanel)
onBeforeUnmount(() => window.removeEventListener('billing:toggle-panel', togglePanel))

const filter = ref({ status: '', from_date: '', to_date: '', preset: '', client_id: '', client_name: '' })

const { items: quotes, loading, loadingMore, total, hasMore, search, onSearch, loadMore, reload } = usePagedList('Quote', {
  limit: 50,
  params: () => {
    const p = { sort_by: 'q.created_at', sort_order: 'desc' }
    if (filter.value.status)    p['filter.status']    = filter.value.status
    if (filter.value.from_date) p['filter.from_date'] = filter.value.from_date
    if (filter.value.to_date)   p['filter.to_date']   = filter.value.to_date
    if (filter.value.client_id) p['filter.client_id'] = filter.value.client_id
    return p
  },
  listRouteName: 'Quotes',
  scrollContainer: '#quote-scroll',
})

async function load() { await reload() }

// ── Date presets ──────────────────────────────────────────────────────────────
const presets = [
  { label: 'Today',        value: 'today' },
  { label: 'This Week',    value: 'week' },
  { label: 'This Month',   value: 'month' },
  { label: 'Last Month',   value: 'last_month' },
  { label: 'This Quarter', value: 'quarter' },
  { label: 'This Year',    value: 'year' },
]

function fmt(d) { return d.toISOString().split('T')[0] }

function applyPreset(p) {
  const now = new Date()
  filter.value.preset = p
  showFilters.value = false
  if (p === 'today') {
    filter.value.from_date = fmt(now); filter.value.to_date = fmt(now)
  } else if (p === 'week') {
    const s = new Date(now); s.setDate(now.getDate() - now.getDay() + 1)
    filter.value.from_date = fmt(s); filter.value.to_date = fmt(now)
  } else if (p === 'month') {
    filter.value.from_date = fmt(new Date(now.getFullYear(), now.getMonth(), 1))
    filter.value.to_date = fmt(now)
  } else if (p === 'last_month') {
    filter.value.from_date = fmt(new Date(now.getFullYear(), now.getMonth() - 1, 1))
    filter.value.to_date = fmt(new Date(now.getFullYear(), now.getMonth(), 0))
  } else if (p === 'quarter') {
    const q = Math.floor(now.getMonth() / 3)
    filter.value.from_date = fmt(new Date(now.getFullYear(), q * 3, 1))
    filter.value.to_date = fmt(now)
  } else if (p === 'year') {
    filter.value.from_date = fmt(new Date(now.getFullYear(), 0, 1))
    filter.value.to_date = fmt(now)
  }
  reload()
}

function clearDate() {
  filter.value.preset = ''; filter.value.from_date = ''; filter.value.to_date = ''
  showFilters.value = false; reload()
}

const activeDateLabel = () => {
  if (filter.value.preset) return presets.find(p => p.value === filter.value.preset)?.label
  if (filter.value.from_date && filter.value.to_date) return `${filter.value.from_date} → ${filter.value.to_date}`
  return null
}

// ── Load ──────────────────────────────────────────────────────────────────────
function clearClientFilter() {
  filter.value.client_id = ''; filter.value.client_name = ''; reload()
}

function onQuoteClick(q) {
  router.push('/quotes/' + q.id)
}

onMounted(() => {
  if (route.query.client_id)   filter.value.client_id   = route.query.client_id
  if (route.query.client_name) filter.value.client_name = route.query.client_name
})

const tabs = [
  { label: 'All',       value: '' },
  { label: 'Draft',     value: 'draft' },
  { label: 'Sent',      value: 'sent' },
  { label: 'Accepted',  value: 'accepted' },
  { label: 'Converted', value: 'converted' },
]

const statusLabel = s => ({ draft: 'Draft', sent: 'Sent', accepted: 'Accepted', declined: 'Declined', expired: 'Expired', converted: 'Converted' }[s] || s)
const badgeClass  = s => ({ draft: 'badge-gray', sent: 'badge-blue', accepted: 'badge-green', declined: 'badge-red', expired: 'badge-yellow', converted: 'badge-green' }[s] || 'badge-gray')

const avatarColors = ['bg-amber-100 text-amber-700', 'bg-blue-100 text-blue-700', 'bg-emerald-100 text-emerald-700', 'bg-purple-100 text-purple-700', 'bg-pink-100 text-pink-700']
const avatarColor  = name => avatarColors[(name?.charCodeAt(0) || 0) % avatarColors.length]
</script>

<template>
  <div class="flex flex-col lg:flex-row h-full min-h-0 w-full overflow-hidden">
    
    <!-- Left Pane: List -->
    <div id="c3-left-panel" :class="[
      'split-pane-left transition-all duration-300 relative z-30 h-full',
      $route.name !== 'Quotes' ? 'hidden lg:flex' : '',
      panelCollapsed && $route.name !== 'Quotes' ? 'lg:!w-0 lg:!min-w-0 lg:overflow-hidden lg:!p-0 lg:!border-0' : ''
    ]">
      
      <!-- Top Sticky Header Area -->
      <div class="px-5 py-4 border-b border-gray-200/60 bg-white/60 backdrop-blur-md sticky top-0 z-10">
        <!-- Header & Actions -->
        <div class="flex justify-between items-center mb-4">
            <h2 class="font-bold text-gray-900 text-sm tracking-tight flex items-center gap-2">Quotations <HelpIcon section="quotes" class="w-3.5 h-3.5" /></h2>
            <div class="flex gap-2">
                <!-- Search Toggle -->
                <button @click="showFilters = !showFilters" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center transition-all" :class="showFilters ? 'text-primary-600 border-primary-200 bg-primary-50' : 'text-gray-600'">
                    <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"/></svg>
                </button>
                <!-- New Quote -->
                <button v-if="can('quotes.create')" @click="router.push('/quotes/new')" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
                    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M12 4v16m8-8H4"/></svg>
                </button>
            </div>
        </div>

        <!-- Search / Filter Expansion -->
        <div v-show="showFilters" class="mb-4 space-y-2 animate-fade-in-up">
            <input :value="search" @input="onSearch($event.target.value)" type="text"
              class="w-full bg-white border border-gray-200 shadow-sm text-gray-900 text-xs font-semibold rounded-lg focus:ring-2 focus:ring-primary-500/20 focus:border-primary-500 block px-3 py-2 transition-all"
              placeholder="Search no., customer, mobile, amount..." />
            
            <div class="flex gap-2 items-center">
              <input v-model="filter.from_date" type="date" class="w-full bg-white border border-gray-200 shadow-sm text-gray-900 text-[11px] font-semibold rounded-lg px-2 py-1.5 focus:border-primary-500 transition-all" @change="filter.preset = ''; reload()" />
              <span class="text-gray-400 text-[10px] font-bold uppercase">to</span>
              <input v-model="filter.to_date" type="date" class="w-full bg-white border border-gray-200 shadow-sm text-gray-900 text-[11px] font-semibold rounded-lg px-2 py-1.5 focus:border-primary-500 transition-all" @change="filter.preset = ''; reload()" />
            </div>
        </div>

        <!-- Active client filter chip -->
        <div v-if="filter.client_id" class="flex items-center gap-1.5 bg-primary-50 border border-primary-100 rounded-lg px-3 py-1.5 mb-2">
          <svg class="w-3 h-3 text-primary-500 shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M16 7a4 4 0 11-8 0 4 4 0 018 0zM12 14a7 7 0 00-7 7h14a7 7 0 00-7-7z"/></svg>
          <span class="text-[11px] font-bold text-primary-700 flex-1 truncate">{{ filter.client_name || 'Customer filter active' }}</span>
          <button @click="clearClientFilter" class="text-primary-400 hover:text-primary-700 ml-1">
            <svg class="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M6 18L18 6M6 6l12 12"/></svg>
          </button>
        </div>

        <!-- Status Tabs -->
        <div class="flex gap-1 bg-gray-100/80 p-1 rounded-[10px] ring-1 ring-inset ring-gray-200/50 overflow-x-auto hide-scrollbar">
            <button v-for="t in tabs.slice(0, 4)" :key="t.value"
              @click="filter.status = t.value; reload()"
              class="flex-1 text-[11px] font-semibold rounded-md py-1.5 transition-all whitespace-nowrap px-2"
              :class="filter.status === t.value ? 'bg-white shadow-sm text-gray-900 font-bold' : 'text-gray-500 hover:text-gray-700'">
              {{ t.label }}
            </button>
        </div>
      </div>

      <!-- Scrollable List -->
      <div id="quote-scroll" class="flex-1 overflow-y-auto px-3 py-3 space-y-1.5 custom-scrollbar min-h-0">
          
          <div v-if="loading" class="space-y-1.5">
            <div v-for="i in 6" :key="i" class="p-4 rounded-xl border border-gray-100 bg-white/40 animate-pulse flex justify-between">
              <div class="space-y-2"><div class="h-3.5 bg-gray-200 rounded w-24"></div><div class="h-2.5 bg-gray-100 rounded w-16"></div></div>
              <div class="h-3.5 bg-gray-200 rounded w-16"></div>
            </div>
          </div>

          <div v-else-if="!quotes.length" class="p-8 text-center">
            <div class="w-12 h-12 rounded-full bg-gray-100 flex items-center justify-center mx-auto mb-3">
              <svg class="w-5 h-5 text-gray-400" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M8 7v8a2 2 0 002 2h6M8 7V5a2 2 0 012-2h4.586a1 1 0 01.707.293l4.414 4.414a1 1 0 01.293.707V15a2 2 0 01-2 2h-2M8 7H6a2 2 0 00-2 2v10a2 2 0 002 2h8a2 2 0 002-2v-2"/></svg>
            </div>
            <p class="font-bold text-gray-900 text-[13px]">No quotations found</p>
            <p class="text-[11px] text-gray-500 mt-1">Create a quote to get started</p>
          </div>

          <div v-else v-for="(q, idx) in quotes" :key="q.id"
            class="p-4 rounded-xl border cursor-pointer transition-all group relative overflow-hidden list-item-1"
            :style="{ animationDelay: (idx * 0.05) + 's' }"
            :class="[
              $route.params.id == q.id ? 'bg-white border-gray-200 shadow-[0_2px_8px_rgba(0,0,0,0.03)]' : 'border-transparent hover:border-gray-200/60 hover:bg-white hover:shadow-[0_2px_8px_rgba(0,0,0,0.02)]'
            ]"
            @click="onQuoteClick(q)">
            
            <!-- Active Indicator Line -->
            <div v-if="$route.params.id == q.id" class="absolute left-0 top-0 bottom-0 w-[3px] bg-gray-900 rounded-l-xl"></div>
            
            <div class="flex gap-3">
                <div class="flex-1 min-w-0">
                    <div class="flex justify-between items-start mb-0.5">
                        <span class="text-[14px] font-bold truncate pr-2 tracking-tight transition-colors"
                              :class="$route.params.id == q.id ? 'text-primary-600' : 'text-gray-900 group-hover:text-primary-600'">
                              {{ q.client_name }}
                        </span>
                        <span class="text-[14px] font-bold tabular-nums text-gray-900 shrink-0">
                              {{ inr(q.total) }}
                        </span>
                    </div>
                    <div class="flex justify-between items-center mt-1.5">
                        <span class="text-[12px] font-semibold text-gray-400 truncate pr-2">
                            {{ q.number }} • {{ fmtDateShort(q.issue_date) }}
                        </span>
                        
                        <span class="text-[10px] font-bold px-2 py-0.5 rounded-[5px] tracking-wider flex items-center border shrink-0"
                              :class="{
                                  'text-emerald-600 bg-emerald-50 border-emerald-100': q.status === 'accepted' || q.status === 'converted',
                                  'text-gray-600 bg-gray-100 border-gray-200/60': q.status === 'draft',
                                  'text-blue-600 bg-blue-50 border-blue-100': q.status === 'sent',
                                  'text-red-600 bg-red-50 border-red-100': q.status === 'declined',
                                  'text-amber-600 bg-amber-50 border-amber-100': q.status === 'expired',
                              }">
                            {{ statusLabel(q.status).toUpperCase() }}
                        </span>
                    </div>
                </div>
            </div>
          </div>

          <!-- Load more / total info -->
          <div v-if="!loading && quotes.length" class="py-3 text-center">
            <button v-if="hasMore" @click="loadMore" :disabled="loadingMore"
              class="px-4 py-2 text-xs font-bold text-primary-600 hover:text-primary-700 bg-primary-50 hover:bg-primary-100 rounded-lg transition-colors disabled:opacity-50">
              {{ loadingMore ? 'Loading…' : `Load more (${quotes.length} of ${total})` }}
            </button>
            <p v-else class="text-[11px] text-gray-400 font-medium">Showing all {{ total }} quotations</p>
          </div>
      </div>
    </div>

    <!-- Right Pane: Detail/Form wrapper -->
    <div id="c3-right-view" class="split-pane-right relative z-20 hidden lg:flex" :class="$route.name !== 'Quotes' ? '!flex' : ''">
      <!-- Panel toggle handle — sits on the left edge, vertically centered -->
      <button v-if="$route.name !== 'Quotes'" @click.stop="togglePanel" title="Toggle list" aria-label="Show or hide the list"
        class="hidden lg:flex absolute top-1/2 -translate-y-1/2 -left-5 z-40 w-5 h-14 items-center justify-center rounded-r-md bg-gray-200 hover:bg-primary-100 text-gray-500 hover:text-primary-600 transition-all shadow-sm border border-l-0 border-gray-300">
        <svg class="w-3 h-3 transition-transform" :class="panelCollapsed ? 'rotate-180' : ''" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7" />
        </svg>
      </button>
      <router-view v-slot="{ Component }">
        <component v-if="Component" :is="Component" :key="$route.fullPath" @refresh="reload" />
        <QuoteForm v-else :key="'default-new'" @refresh="reload" />
      </router-view>
    </div>
  </div>
</template>
