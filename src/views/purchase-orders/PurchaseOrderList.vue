<script setup>
import { ref, onBeforeUnmount } from 'vue'
import { useRouter, useRoute } from 'vue-router'
import HelpIcon from '../../components/HelpIcon.vue'
import PurchaseOrderForm from './PurchaseOrderForm.vue'
import { inr } from '../../utils/currency'
import { fmtDateShort } from '../../utils/date'
import { usePagedList } from '../../composables/usePagedList'
import { useRole } from '../../composables/useRole'

const { can } = useRole()
const router      = useRouter()
const route       = useRoute()
const showFilters = ref(false)
const filter      = ref({ status: '' })

// Persistent left panel collapse
const panelCollapsed = ref(localStorage.getItem('po_panel_collapsed') === '1')
function togglePanel() {
  panelCollapsed.value = !panelCollapsed.value
  localStorage.setItem('po_panel_collapsed', panelCollapsed.value ? '1' : '0')
}
window.addEventListener('billing:toggle-panel', togglePanel)
onBeforeUnmount(() => window.removeEventListener('billing:toggle-panel', togglePanel))

const tabs = [
  { label: 'All',      value: '' },
  { label: 'Draft',    value: 'draft' },
  { label: 'Sent',     value: 'sent' },
  { label: 'Received', value: 'received' },
]

const badgeClass  = s => ({ draft: 'badge-gray', sent: 'badge-blue', received: 'badge-green', cancelled: 'badge-red' }[s] || 'badge-gray')
const statusLabel = s => ({ draft: 'Draft', sent: 'Sent', received: 'Received', cancelled: 'Cancelled' }[s] || s)

const avatarColors = ['bg-blue-100 text-blue-700', 'bg-emerald-100 text-emerald-700', 'bg-purple-100 text-purple-700', 'bg-amber-100 text-amber-700', 'bg-pink-100 text-pink-700']
const avatarColor  = name => avatarColors[(name?.charCodeAt(0) || 0) % avatarColors.length]

const { items: orders, loading, loadingMore, total, hasMore, search, onSearch, loadMore, reload } = usePagedList('PurchaseOrder', {
  limit: 50,
  params: () => {
    const p = { sort_by: 'po.created_at', sort_order: 'desc' }
    if (filter.value.status) p['filter.status'] = filter.value.status
    return p
  },
  listRouteName: 'PurchaseOrders',
  scrollContainer: '#po-scroll',
})

async function load() { await reload() }
</script>

<template>
  <div class="flex flex-col lg:flex-row h-full min-h-0 w-full overflow-hidden">

    <!-- Left Pane -->
    <div id="c3-left-panel" :class="[
      'split-pane-left transition-all duration-300 relative z-30 h-full',
      $route.name !== 'PurchaseOrders' ? 'hidden lg:flex' : '',
      panelCollapsed && $route.name !== 'PurchaseOrders' ? 'lg:!w-0 lg:!min-w-0 lg:overflow-hidden lg:!p-0 lg:!border-0' : ''
    ]">

      <!-- Sticky Header -->
      <div class="px-5 py-4 border-b border-gray-200/60 bg-white/60 backdrop-blur-md sticky top-0 z-10">
        <div class="flex justify-between items-center mb-4">
          <h2 class="font-bold text-gray-900 text-sm tracking-tight flex items-center gap-2">Purchase Orders <HelpIcon section="purchase-orders" class="w-3.5 h-3.5" /></h2>
          <div class="flex gap-2">
            <button @click="showFilters = !showFilters"
              class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center transition-all"
              :class="showFilters ? 'text-primary-600 border-primary-200 bg-primary-50' : 'text-gray-600'">
              <svg class="w-3.5 h-3.5" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M21 21l-6-6m2-5a7 7 0 11-14 0 7 7 0 0114 0z"/></svg>
            </button>
            <RouterLink v-if="can('purchase_orders.create')" to="/purchase-orders/new"
              class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
              <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M12 4v16m8-8H4"/></svg>
            </RouterLink>
          </div>
        </div>

        <!-- Search -->
        <div v-show="showFilters" class="mb-3 animate-fade-in-up">
          <input :value="search" @input="onSearch($event.target.value)" type="text"
            class="w-full bg-white border border-gray-200 shadow-sm text-gray-900 text-xs font-semibold rounded-lg focus:ring-2 focus:ring-primary-500/20 focus:border-primary-500 block px-3 py-2 transition-all"
            placeholder="Search no., supplier, mobile, amount…" />
        </div>

        <!-- Status Tabs -->
        <div class="flex gap-1 bg-gray-100/80 p-1 rounded-[10px] ring-1 ring-inset ring-gray-200/50 overflow-x-auto hide-scrollbar">
          <button v-for="t in tabs" :key="t.value"
            @click="filter.status = t.value; reload()"
            class="flex-1 text-[11px] font-semibold rounded-md py-1.5 transition-all whitespace-nowrap px-2"
            :class="filter.status === t.value ? 'bg-white shadow-sm text-gray-900 font-bold' : 'text-gray-500 hover:text-gray-700'">
            {{ t.label }}
          </button>
        </div>
      </div>

      <!-- Scrollable List -->
      <div id="po-scroll" class="flex-1 overflow-y-auto px-3 py-3 space-y-1.5 custom-scrollbar min-h-0">

        <div v-if="loading" class="space-y-1.5">
          <div v-for="i in 5" :key="i" class="p-4 rounded-xl border border-gray-100 bg-white/40 animate-pulse flex justify-between items-center gap-3">
            <div class="w-8 h-8 rounded-lg bg-gray-200 shrink-0"></div>
            <div class="space-y-2 flex-1"><div class="h-3.5 bg-gray-200 rounded w-24"></div><div class="h-2.5 bg-gray-100 rounded w-16"></div></div>
            <div class="h-3.5 bg-gray-200 rounded w-16 shrink-0"></div>
          </div>
        </div>

        <div v-else-if="!orders.length" class="p-8 text-center">
          <div class="w-12 h-12 rounded-full bg-gray-100 flex items-center justify-center mx-auto mb-3">
            <svg class="w-5 h-5 text-gray-400" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2"/></svg>
          </div>
          <p class="font-bold text-gray-900 text-[13px]">No purchase orders yet</p>
          <p class="text-[11px] text-gray-500 mt-1">Raise POs to your suppliers</p>
          <RouterLink to="/purchase-orders/new" class="btn bg-primary-600 text-white hover:bg-primary-700 shadow-gpay rounded-full px-5 py-2 mt-4 inline-flex items-center gap-2 font-bold text-xs">New PO</RouterLink>
        </div>

        <div v-else>
          <div v-for="(po, idx) in orders" :key="po.id"
            class="p-4 rounded-xl border cursor-pointer transition-all group relative overflow-hidden list-item-1"
            :style="{ animationDelay: (idx * 0.05) + 's' }"
            :class="[$route.params.id == po.id ? 'bg-white border-gray-200 shadow-[0_2px_8px_rgba(0,0,0,0.03)]' : 'border-transparent hover:border-gray-200/60 hover:bg-white hover:shadow-[0_2px_8px_rgba(0,0,0,0.02)]']"
            @click="router.push('/purchase-orders/' + po.id)">
            <div v-if="$route.params.id == po.id" class="absolute left-0 top-0 bottom-0 w-[3px] bg-gray-900 rounded-l-xl"></div>
            <div class="flex gap-3 items-center">
              <div class="w-9 h-9 rounded-lg flex items-center justify-center font-bold text-xs border shrink-0 group-hover:scale-105 transition-transform"
                :class="avatarColor(po.supplier_name)">
                {{ po.supplier_name?.charAt(0)?.toUpperCase() || 'S' }}
              </div>
              <div class="flex-1 min-w-0">
                <div class="flex items-center justify-between gap-1 mb-0.5">
                  <p class="font-bold text-gray-900 text-[13px] truncate">{{ po.supplier_name || 'Unknown Supplier' }}</p>
                  <p class="font-bold text-gray-900 text-[13px] shrink-0 tabular-nums">{{ inr(po.total) }}</p>
                </div>
                <div class="flex items-center justify-between">
                  <p class="text-[11px] text-gray-500">{{ po.number }} · {{ fmtDateShort(po.order_date) }}</p>
                  <span :class="badgeClass(po.status)" class="text-[10px]">{{ statusLabel(po.status) }}</span>
                </div>
              </div>
            </div>
          </div>

          <!-- Load more / total info -->
          <div class="py-3 text-center">
            <button v-if="hasMore" @click="loadMore" :disabled="loadingMore"
              class="px-4 py-2 text-xs font-bold text-primary-600 hover:text-primary-700 bg-primary-50 hover:bg-primary-100 rounded-lg transition-colors disabled:opacity-50">
              {{ loadingMore ? 'Loading…' : `Load more (${orders.length} of ${total})` }}
            </button>
            <p v-else class="text-[11px] text-gray-400 font-medium">Showing all {{ total }} orders</p>
          </div>
        </div>
      </div>
    </div>

    <!-- Right Pane -->
    <div id="c3-right-view" class="split-pane-right relative z-20 hidden lg:flex" :class="$route.name !== 'PurchaseOrders' ? '!flex' : ''">
      <!-- Panel toggle handle — sits on the left edge, vertically centered -->
      <button v-if="$route.name !== 'PurchaseOrders'" @click.stop="togglePanel" title="Toggle list" aria-label="Show or hide the list"
        class="hidden lg:flex absolute top-1/2 -translate-y-1/2 -left-5 z-40 w-5 h-14 items-center justify-center rounded-r-md bg-gray-200 hover:bg-primary-100 text-gray-500 hover:text-primary-600 transition-all shadow-sm border border-l-0 border-gray-300">
        <svg class="w-3 h-3 transition-transform" :class="panelCollapsed ? 'rotate-180' : ''" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7" />
        </svg>
      </button>
      <router-view v-slot="{ Component }">
        <component v-if="Component" :is="Component" :key="$route.fullPath" @refresh="load" />
        <PurchaseOrderForm v-else :key="'default-new'" @refresh="load" />
      </router-view>
    </div>

  </div>
</template>
