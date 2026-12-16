<script setup>
import { ref, watch, onBeforeUnmount } from 'vue'
import { useRouter } from 'vue-router'
import HelpIcon from '../../components/HelpIcon.vue'
import ClientForm from './ClientForm.vue'
import { inr } from '../../utils/currency'
import { useTour } from '../../composables/useTour'
import { usePagedList } from '../../composables/usePagedList'
import { useRole } from '../../composables/useRole'

const { startTour, isTourSeen } = useTour('client-list', [
  { target: '[data-tour="client-search"]', title: 'Search Customers', text: 'Type a name or mobile number to quickly find a customer.' },
  { target: '[data-tour="client-add"]', title: 'Add Customer', text: 'Create a new customer record to use when making invoices.' },
  { target: '[data-tour="client-list"]', title: 'Customer List', text: 'Tap any customer to view their details, invoices, and outstanding balance.' },
])

const { can } = useRole()
const router  = useRouter()

// Persistent left panel collapse
const panelCollapsed = ref(localStorage.getItem('client_panel_collapsed') === '1')
function togglePanel() {
  panelCollapsed.value = !panelCollapsed.value
  localStorage.setItem('client_panel_collapsed', panelCollapsed.value ? '1' : '0')
}
window.addEventListener('billing:toggle-panel', togglePanel)
onBeforeUnmount(() => window.removeEventListener('billing:toggle-panel', togglePanel))

const { items: clients, loading, loadingMore, total, hasMore, search, onSearch, loadMore, reload } =
  usePagedList('Client', {
    scrollContainer: '#client-scroll',
    listRouteName: 'Clients',
    params: () => ({ 'filter.active': 1 }),
  })

// Start tour after first load
const unwatch = watch(loading, (v) => {
  if (!v) { setTimeout(() => { if (!isTourSeen()) startTour() }, 800); unwatch() }
})

const avatarColors = ['bg-blue-100 text-blue-700', 'bg-emerald-100 text-emerald-700', 'bg-purple-100 text-purple-700', 'bg-amber-100 text-amber-700', 'bg-pink-100 text-pink-700', 'bg-teal-100 text-teal-700']
const avatarColor  = (name) => avatarColors[(name?.charCodeAt(0) || 0) % avatarColors.length]
</script>

<template>
  <div class="flex flex-col lg:flex-row h-full min-h-0 w-full overflow-hidden">

    <!-- Left Pane: List -->
    <div id="c3-left-panel" :class="[
      'split-pane-left transition-all duration-300 relative z-30 h-full',
      $route.name !== 'Clients' ? 'hidden lg:flex' : '',
      panelCollapsed && $route.name !== 'Clients' ? 'lg:!w-0 lg:!min-w-0 lg:overflow-hidden lg:!p-0 lg:!border-0' : ''
    ]">
      
      <div class="px-4 py-3 border-b border-google-divider bg-white sticky top-0 z-10">
        <!-- Header & Actions -->
        <div class="flex justify-between items-center mb-4">
            <h2 class="font-medium text-google-text text-base flex items-center gap-2">Customers <HelpIcon section="customers" class="w-4 h-4" />
              <button @click="startTour()" class="text-[10px] font-bold text-primary-500 hover:text-primary-700 ml-1" title="Take a tour">Tour</button>
            </h2>
            <div class="flex gap-2">
                <!-- Search Toggle (Using inline expansion for clients) -->
                <!-- New Customer -->
                <button v-if="can('clients.create')" @click="router.push('/clients/new')" data-tour="client-add" class="w-7 h-7 bg-white border border-gray-200/80 shadow-sm hover:shadow hover:border-gray-300 rounded-lg flex items-center justify-center text-gray-600 transition-all">
                    <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M12 4v16m8-8H4"/></svg>
                </button>
            </div>
        </div>

        <!-- Search -->
        <div class="mb-2 space-y-2 animate-fade-in-up">
            <input v-model="search" @input="onSearch(search)" type="text"
              class="gpay-list-search" data-tour="client-search"
              placeholder="Search name, company, mobile, GSTIN..." />
        </div>
      </div>

      <!-- Scrollable List -->
      <div id="client-scroll" class="flex-1 overflow-y-auto px-3 py-3 space-y-1.5 custom-scrollbar min-h-0" data-tour="client-list">

          <div v-if="loading" class="space-y-1.5">
            <div v-for="i in 6" :key="i" class="p-4 rounded-xl border border-gray-100 bg-white/40 animate-pulse flex items-center gap-3">
              <div class="w-10 h-10 rounded-full bg-gray-200 shrink-0"></div>
              <div class="space-y-2 flex-1"><div class="h-3.5 bg-gray-200 rounded w-24"></div><div class="h-2.5 bg-gray-100 rounded w-16"></div></div>
            </div>
          </div>

          <div v-else-if="!clients.length" class="p-8 text-center">
            <div class="w-12 h-12 rounded-full bg-gray-100 flex items-center justify-center mx-auto mb-3">
              <svg class="w-5 h-5 text-gray-400" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0z"/></svg>
            </div>
            <p class="font-bold text-gray-900 text-[13px]">No customers found</p>
            <p class="text-[11px] text-gray-500 mt-1">Add a customer to get started</p>
          </div>

          <div v-else v-for="(c, idx) in clients" :key="c.id"
            class="p-4 rounded-xl border cursor-pointer transition-all group relative overflow-hidden list-item-1"
            :style="{ animationDelay: (idx * 0.05) + 's' }"
            :class="[
              $route.params.id == c.id ? 'bg-white border-gray-200 shadow-[0_2px_8px_rgba(0,0,0,0.03)]' : 'border-transparent hover:border-gray-200/60 hover:bg-white hover:shadow-[0_2px_8px_rgba(0,0,0,0.02)]'
            ]"
            @click="router.push(`/clients/${c.id}`)">
            
            <!-- Active Indicator Line -->
            <div v-if="$route.params.id == c.id" class="absolute left-0 top-0 bottom-0 w-[3px] bg-primary-600 rounded-l-xl"></div>
            
            <div class="flex gap-3 items-center">
                <div class="w-10 h-10 rounded-[10px] flex items-center justify-center font-bold text-sm border group-hover:scale-105 transition-transform shrink-0" :class="avatarColor(c.name)">
                  {{ c.name?.charAt(0)?.toUpperCase() }}
                </div>
                
                <div class="flex-1 min-w-0">
                    <div class="flex justify-between items-start mb-0.5">
                        <span class="text-[14px] font-bold truncate pr-2 tracking-tight transition-colors"
                              :class="$route.params.id == c.id ? 'text-primary-600' : 'text-gray-900 group-hover:text-primary-600'">
                              {{ c.name }}
                        </span>
                        <span v-if="parseFloat(c.outstanding_balance) > 0" class="text-[11px] font-bold text-red-600 tabular-nums bg-red-50 px-1.5 py-0.5 rounded border border-red-100 shrink-0">
                              {{ inr(c.outstanding_balance) }}
                        </span>
                    </div>
                    <div class="flex items-center gap-1.5 flex-wrap">
                        <span v-if="c.mobile" class="text-[11px] font-semibold text-gray-500">{{ c.mobile }}</span>
                        <span v-if="c.mobile && c.city" class="text-gray-300 text-[10px]">•</span>
                        <span v-if="c.city" class="text-[11px] text-gray-400">{{ c.city }}</span>
                    </div>
                </div>
            </div>
          </div>

          <!-- Pagination footer -->
          <div v-if="loadingMore" class="py-3 text-center">
            <span class="text-xs text-gray-400 animate-pulse">Loading more...</span>
          </div>
          <div v-else-if="!loading && clients.length && hasMore" class="py-3 text-center">
            <button @click="loadMore" class="text-xs text-primary-600 hover:text-primary-700 font-semibold">
              Load more ({{ clients.length }} of {{ total }})
            </button>
          </div>
          <div v-else-if="!loading && clients.length && !hasMore" class="py-3 text-center">
            <span class="text-[11px] text-gray-400">Showing all {{ total }}</span>
          </div>
      </div>
    </div>

    <!-- Right Pane: Detail/Form wrapper -->
    <div id="c3-right-view" class="split-pane-right relative z-20 hidden lg:flex" :class="$route.name !== 'Clients' ? '!flex' : ''">
      <!-- Panel toggle handle — sits on the left edge, vertically centered -->
      <button v-if="$route.name !== 'Clients'" @click.stop="togglePanel" title="Toggle list" aria-label="Show or hide the list"
        class="hidden lg:flex absolute top-1/2 -translate-y-1/2 -left-5 z-40 w-5 h-14 items-center justify-center rounded-r-md bg-gray-200 hover:bg-primary-100 text-gray-500 hover:text-primary-600 transition-all shadow-sm border border-l-0 border-gray-300">
        <svg class="w-3 h-3 transition-transform" :class="panelCollapsed ? 'rotate-180' : ''" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24">
          <path stroke-linecap="round" stroke-linejoin="round" d="M15 19l-7-7 7-7" />
        </svg>
      </button>
      <router-view v-slot="{ Component }">
        <component v-if="Component" :is="Component" :key="$route.fullPath" @refresh="reload" />
        <ClientForm v-else :key="'default-new'" @refresh="reload" />
      </router-view>
    </div>
  </div>
</template>
