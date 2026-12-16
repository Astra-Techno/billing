<script setup>
import { computed } from 'vue'
import { useAuthStore } from '../../stores/auth'
import { useRouter } from 'vue-router'
import { useRole } from '../../composables/useRole'
import { useBusinessStore } from '../../stores/business'
import HelpIcon from '../../components/HelpIcon.vue'

const auth    = useAuthStore()
const bizStore = useBusinessStore()
const router  = useRouter()
const { can } = useRole()

const bizSlug = computed(() => {
  const biz = auth.businesses?.find(b => b.id == auth.businessId)
  return biz?.slug || null
})

const allNavRaw = [
  { group: 'Sales', name: 'POS counter', to: '/pos', perm: 'invoices.create', icon: 'M3 3h18v14H3V3zm4 18h10m-5-4v4M7 8h4m-4 4h2m6-4h2m-2 4h2' },
  { group: 'Sales', name: 'Quotes', to: '/quotes', perm: 'quotes', feat: 'quotes', icon: 'M8 7v8a2 2 0 002 2h6M8 7V5a2 2 0 012-2h4.586a1 1 0 01.707.293l4.414 4.414a1 1 0 01.293.707V15a2 2 0 01-2 2h-2M8 7H6a2 2 0 00-2 2v10a2 2 0 002 2h8a2 2 0 002-2v-2' },
  { group: 'Sales', name: 'Delivery challans', to: '/delivery-challans', perm: 'delivery_challans', feat: 'delivery_challans', icon: 'M8 7h12m0 0l-4-4m4 4l-4 4m0 6H4m0 0l4 4m-4-4l4-4' },
  { group: 'Sales', name: 'Credit notes', to: '/credit-notes', perm: 'credit_notes', feat: 'credit_notes', icon: 'M9 14l6-6m-5.5.5h.01m4.99 5h.01M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16l3.5-2 3.5 2 3.5-2 3.5 2z' },
  { group: 'Buying', name: 'Purchase bills', to: '/purchases', perm: 'purchases', feat: 'purchases', icon: 'M3 3h2l.4 2M7 13h10l4-8H5.4M7 13L5.4 5M7 13l-2.293 2.293c-.63.63-.184 1.707.707 1.707H17m0 0a2 2 0 100 4 2 2 0 000-4zm-8 2a2 2 0 100 4 2 2 0 000-4z' },
  { group: 'Buying', name: 'Purchase orders', to: '/purchase-orders', perm: 'purchase_orders', feat: 'purchase_orders', icon: 'M9 5H7a2 2 0 00-2 2v12a2 2 0 002 2h10a2 2 0 002-2V7a2 2 0 00-2-2h-2M9 5a2 2 0 002 2h2a2 2 0 002-2M9 5a2 2 0 012-2h2a2 2 0 012 2' },
  { group: 'Buying', name: 'Purchase returns', to: '/purchase-returns', perm: 'purchases', feat: 'purchases', icon: 'M3 10h10a8 8 0 018 8v2M3 10l6 6m-6-6l6-6' },
  { group: 'Money', name: 'Expenses', to: '/expenses', perm: 'expenses', feat: 'expenses', icon: 'M17 9V7a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2m2 4h10a2 2 0 002-2v-6a2 2 0 00-2-2H9a2 2 0 00-2 2v6a2 2 0 002 2zm7-5a2 2 0 11-4 0 2 2 0 014 0z' },
  { group: 'Money', name: 'Payroll', to: '/payroll', perm: 'payroll', feat: 'payroll', icon: 'M12 8c-1.657 0-3 .895-3 2s1.343 2 3 2 3 .895 3 2-1.343 2-3 2m0-8c1.11 0 2.08.402 2.599 1M12 8V7m0 1v8m0 0v1m0-1c-1.11 0-2.08-.402-2.599-1M21 12a9 9 0 11-18 0 9 9 0 0118 0z' },
  { group: 'Money', name: 'Timesheets', to: '/timesheets', perm: 'timesheets', feat: 'timesheets', icon: 'M12 6v6h4.5m4.5 0a9 9 0 11-18 0 9 9 0 0118 0z' },
  { group: 'Stock', name: 'Products', to: '/products', perm: 'products', icon: 'M20 7l-8-4-8 4m16 0l-8 4m8-4v10l-8 4m0-10L4 7m8 4v10M4 7v10l8 4' },
  { group: 'Stock', name: 'Stock', to: '/inventory', perm: 'inventory', icon: 'M5 8h14M5 8a2 2 0 110-4h14a2 2 0 110 4M5 8v10a2 2 0 002 2h10a2 2 0 002-2V8m-9 4h4' },
  { group: 'Stock', name: 'Shops and godowns', to: '/locations', perm: 'inventory', icon: 'M19 21V5a2 2 0 00-2-2H7a2 2 0 00-2 2v16m14 0h2m-2 0h-5m-9 0H3m2 0h5M9 7h1m-1 4h1m4-4h1m-1 4h1m-5 10v-5a1 1 0 011-1h2a1 1 0 011 1v5m-4 0h4' },
  { group: 'Reports and GST', name: 'Reports', to: '/reports', perm: 'reports', feat: 'reports', icon: 'M9 19v-6a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2a2 2 0 002-2zm0 0V9a2 2 0 012-2h2a2 2 0 012 2v10m-6 0a2 2 0 002 2h2a2 2 0 002-2m0 0V5a2 2 0 012-2h2a2 2 0 012 2v14a2 2 0 01-2 2h-2a2 2 0 01-2-2z' },
  { group: 'Reports and GST', name: 'GST returns', to: '/gst-returns', perm: 'gst', feat: 'gst_returns', icon: 'M9 17v-2m3 2v-4m3 4v-6m2 10H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z' },
  { group: 'Business', name: 'Settings', to: '/settings', perm: 'settings', icon: 'M10.325 4.317c.426-1.756 2.924-1.756 3.35 0a1.724 1.724 0 002.573 1.066c1.543-.94 3.31.826 2.37 2.37a1.724 1.724 0 001.065 2.572c1.756.426 1.756 2.924 0 3.35a1.724 1.724 0 00-1.066 2.573c.94 1.543-.826 3.31-2.37 2.37a1.724 1.724 0 00-2.572 1.065c-.426 1.756-2.924 1.756-3.35 0a1.724 1.724 0 00-2.573-1.066c-1.543.94-3.31-.826-2.37-2.37a1.724 1.724 0 00-1.065-2.572c-1.756-.426-1.756-2.924 0-3.35a1.724 1.724 0 001.066-2.573c-.94-1.543.826-3.31 2.37-2.37.996.608 2.296.07 2.572-1.065z M15 12a3 3 0 11-6 0 3 3 0 016 0z' },
]
const allNav = computed(() => allNavRaw.filter(n =>
  (!n.perm || can(n.perm)) && (!n.feat || bizStore.isEnabled(n.feat))
))
const navGroups = computed(() => {
  const out = []
  for (const n of allNav.value) {
    let g = out.find(x => x.name === n.group)
    if (!g) out.push(g = { name: n.group, items: [] })
    g.items.push(n)
  }
  return out
})

async function logout() {
  try { await import('../../api').then(m => m.task('Auth', 'logout')) } catch {}
  auth.logout()
  router.push('/login')
}
</script>

<template>
  <div class="gpay-screen"><div class="max-w-5xl mx-auto w-full px-4 py-4 lg:px-6 lg:py-6 lg:flex lg:flex-row lg:gap-8 pb-8">

    <div class="lg:w-80 shrink-0">
      <h1 class="page-title flex items-center gap-2 lg:hidden">Account <HelpIcon section="menu" class="w-4 h-4 opacity-60" /></h1>

      <div class="mt-4 lg:mt-0 card-premium p-5 relative overflow-hidden">
        <div class="absolute -right-8 -top-8 w-32 h-32 bg-primary-400/20 rounded-full blur-2xl pointer-events-none"></div>
        <div class="relative flex items-center gap-4">
          <div class="w-[4.5rem] h-[4.5rem] rounded-2xl bg-gradient-to-br from-primary-500 to-primary-800 flex items-center justify-center text-white text-2xl font-bold shadow-premium ring-4 ring-white shrink-0">
            {{ auth.user?.name?.charAt(0) }}
          </div>
          <div class="min-w-0 flex-1">
            <h2 class="text-xl font-bold text-ink truncate">{{ auth.user?.name }}</h2>
            <p class="text-sm text-google-muted truncate mt-0.5">{{ auth.user?.email }}</p>
            <p v-if="bizStore.business?.name" class="text-xs font-semibold text-primary-600 mt-2 truncate">{{ bizStore.business.name }}</p>
            <span v-if="auth.role && auth.role !== 'owner'" class="inline-block mt-2 badge badge-gray">{{ auth.role }}</span>
          </div>
        </div>
        <div class="flex gap-2 mt-5 relative">
          <RouterLink v-if="can('settings')" to="/settings" class="btn-primary btn-sm flex-1 text-center">Settings</RouterLink>
          <RouterLink v-if="bizSlug" :to="`/shop/${bizSlug}`" target="_blank" class="btn-outline btn-sm flex-1 text-center">Card</RouterLink>
        </div>
      </div>
    </div>

    <div class="flex-1 mt-4 lg:mt-0">
      <div v-for="g in navGroups" :key="g.name" class="gpay-section-card lg:!mx-0 mb-3">
        <p class="text-sm font-semibold text-gray-600 px-4 pt-3 pb-1">{{ g.name }}</p>
        <RouterLink
          v-for="item in g.items"
          :key="item.name"
          :to="item.to"
          class="gpay-activity-row border-b border-google-divider/50 last:border-0 hover:bg-primary-50/30"
        >
          <div class="w-10 h-10 rounded-xl bg-primary-50 text-primary-600 flex items-center justify-center shrink-0">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24" aria-hidden="true">
              <path stroke-linecap="round" stroke-linejoin="round" :d="item.icon" />
            </svg>
          </div>
          <span class="text-[15px] font-semibold text-ink flex-1">{{ item.name }}</span>
          <svg class="w-5 h-5 text-gray-400 shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7"/></svg>
        </RouterLink>
      </div>

      <div class="gpay-section-card lg:!mx-0">
        <RouterLink to="/help" class="gpay-activity-row border-b border-google-divider/50 hover:bg-primary-50/30">
          <div class="gpay-action-tile-icon !w-11 !h-11 !rounded-xl !bg-gradient-to-br from-sky-400 to-blue-600 shrink-0">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" d="M8.228 9c.549-1.165 2.03-2 3.772-2 2.21 0 4 1.343 4 3 0 1.4-1.278 2.575-3.006 2.907-.542.104-.994.54-.994 1.093m0 3h.01M21 12a9 9 0 11-18 0 9 9 0 0118 0z"/>
            </svg>
          </div>
          <div class="flex-1">
            <p class="text-[15px] font-semibold text-ink">Help & Support</p>
            <p class="text-xs text-google-muted">Guides and FAQs</p>
          </div>
          <svg class="w-5 h-5 text-google-muted/60 shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7"/></svg>
        </RouterLink>

        <button type="button" @click="logout" class="gpay-activity-row w-full text-left text-red-600 hover:bg-red-50/50">
          <div class="gpay-action-tile-icon !w-11 !h-11 !rounded-xl !bg-gradient-to-br from-red-500 to-rose-600 shrink-0">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="2" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" d="M17 16l4-4m0 0l-4-4m4 4H7m6 4v1a3 3 0 01-3 3H6a3 3 0 01-3-3V7a3 3 0 013-3h4a3 3 0 013 3v1"/>
            </svg>
          </div>
          <span class="text-[15px] font-semibold">Sign out</span>
        </button>
      </div>
    </div>
  </div>
  </div>
</template>
