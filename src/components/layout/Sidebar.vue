<script setup>
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useAuthStore } from '../../stores/auth'
import { useRole } from '../../composables/useRole'
import { useBusinessStore } from '../../stores/business'
import AdminMobileNav from './AdminMobileNav.vue'

const route = useRoute()
const router = useRouter()
const biz = useBusinessStore()
const auth  = useAuthStore()
const { can } = useRole()
const isActive = (to) => to === '/' ? route.path === '/' : route.path.startsWith(to)

const ICON = {
  home:     'M3 12l2-2m0 0l7-7 7 7M5 10v10a1 1 0 001 1h3m10-11l2 2m-2-2v10a1 1 0 01-1 1h-3m-6 0a1 1 0 001-1v-4a1 1 0 011-1h2a1 1 0 011 1v4a1 1 0 001 1m-6 0h6',
  invoice:  'M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z',
  people:   'M17 20h5v-2a3 3 0 00-5.356-1.857M17 20H7m10 0v-2c0-.656-.126-1.283-.356-1.857M7 20H2v-2a3 3 0 015.356-1.857M7 20v-2c0-.656.126-1.283.356-1.857m0 0a5.002 5.002 0 019.288 0M15 7a3 3 0 11-6 0 3 3 0 016 0z',
  menu:     'M4 6h16M4 12h16M4 18h16',
  pos:      'M3 3h18v14H3V3zm4 18h10m-5-4v4M7 8h4m-4 4h2m6-4h2m-2 4h2',
  quote:    'M8 7v8a2 2 0 002 2h6M8 7V5a2 2 0 012-2h4.586a1 1 0 01.707.293l4.414 4.414a1 1 0 01.293.707V15a2 2 0 01-2 2h-2M8 7H6a2 2 0 00-2 2v10a2 2 0 002 2h8a2 2 0 002-2v-2',
  expense:  'M17 9V7a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2m2 4h10a2 2 0 002-2v-6a2 2 0 00-2-2H9a2 2 0 00-2 2v6a2 2 0 002 2zm7-5a2 2 0 11-4 0 2 2 0 014 0z',
  addUser:  'M18 9v3m0 0v3m0-3h3m-3 0h-3m-2-5a4 4 0 11-8 0 4 4 0 018 0zM3 20a6 6 0 0112 0v1H3v-1z',
}

const allItems = [
  { to: '/',         label: 'Home',      icon: ICON.home },
  { to: '/invoices', label: 'Invoices',  icon: ICON.invoice, permission: 'invoices' },
  { new: true },
  { to: '/clients',  label: 'Customers', icon: ICON.people, permission: 'clients' },
  { to: '/more',     label: 'More',      icon: ICON.menu },
]
const items = computed(() => allItems.filter(item => !item.permission || can(item.permission)))

// "+ New" sheet: one place to start anything
const newOpen = ref(false)
const allNewItems = [
  { to: '/invoices/new', label: 'New invoice',          hint: 'GST or simple bill',      icon: ICON.invoice, permission: 'invoices.create' },
  { to: '/pos',          label: 'Quick sale',           hint: 'Counter billing',         icon: ICON.pos,     permission: 'invoices.create' },
  { to: '/quotes/new',   label: 'Quote',                hint: 'Estimate for a customer', icon: ICON.quote,   permission: 'quotes.create', feature: 'quotes' },
  { to: '/expenses/new', label: 'Expense',              hint: 'Rent, salary, purchases', icon: ICON.expense, permission: 'expenses.create', feature: 'expenses' },
  { to: '/clients/new',  label: 'Customer',             hint: 'Add a new customer',      icon: ICON.addUser, permission: 'clients.create' },
]
const newItems = computed(() => allNewItems.filter(i =>
  (!i.permission || can(i.permission)) && (!i.feature || biz.isEnabled(i.feature))
))
function openNew(to) {
  newOpen.value = false
  router.push(to)
}
watch(() => route.fullPath, () => { newOpen.value = false })

const showNavbar = computed(() => {
  return ['Dashboard', 'POS', 'Invoices', 'Quotes', 'Expenses', 'Products', 'Inventory', 'Locations', 'CreditNotes', 'PurchaseOrders', 'Purchases', 'DeliveryChallans', 'GstReturns', 'Reports', 'Settings', 'BillingCounters', 'Help', 'More', 'Clients', 'Payroll', 'StaffNew', 'StaffEdit', 'PayrollRun'].includes(route.name)
})

const showAdminNav = computed(() =>
  auth.isSuperAdmin && !auth.businessId &&
  ['AdminDashboard', 'AdminBusinesses', 'AdminUsers'].includes(route.name)
)
</script>

<template>
  <AdminMobileNav v-if="showAdminNav" />
  <template v-else-if="showNavbar">
    <nav class="fixed z-50 bottom-0 inset-x-0 lg:hidden safe-area-pb" aria-label="Main">
      <div class="mx-3 mb-2 bg-white rounded-2xl border border-gray-200 shadow-gpay-lg">
        <div class="flex items-stretch justify-around h-[3.75rem] px-1">
          <template v-for="item in items" :key="item.to || 'new'">
            <div v-if="item.new" class="flex-1 flex items-center justify-center">
              <button type="button" @click="newOpen = true" aria-label="Create new" aria-haspopup="dialog"
                class="w-12 h-12 -mt-5 rounded-2xl bg-primary-600 text-white flex items-center justify-center shadow-lg shadow-primary-600/30 active:scale-95 transition">
                <svg class="w-6 h-6" fill="none" stroke="currentColor" stroke-width="2.5" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" d="M12 5v14M5 12h14"/></svg>
              </button>
            </div>
            <RouterLink v-else
              :to="item.to"
              class="nav-item flex-1 flex flex-col items-center justify-center gap-0.5 min-w-0 relative"
              :class="{ active: isActive(item.to) }"
              :aria-current="isActive(item.to) ? 'page' : undefined"
            >
              <div class="icon-wrap p-1.5 rounded-xl transition-all duration-200">
                <svg class="w-[22px] h-[22px]" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24" aria-hidden="true">
                  <path stroke-linecap="round" stroke-linejoin="round" :d="item.icon" />
                </svg>
              </div>
              <span class="label text-[11px] font-semibold truncate max-w-full transition-colors duration-200">{{ item.label }}</span>
            </RouterLink>
          </template>
        </div>
      </div>
    </nav>

    <div v-if="newOpen" class="fixed inset-0 z-[60] lg:hidden flex items-end bg-black/40" @click.self="newOpen = false">
      <div role="dialog" aria-modal="true" aria-label="Create new" class="w-full bg-white rounded-t-2xl px-4 pt-3 pb-[calc(1rem+env(safe-area-inset-bottom))]">
        <div class="w-10 h-1 rounded-full bg-gray-300 mx-auto mb-3"></div>
        <p class="text-base font-bold text-gray-900 px-1 mb-2">Create new</p>
        <button v-for="n in newItems" :key="n.to" type="button" @click="openNew(n.to)"
          class="w-full flex items-center gap-3 px-2 py-2.5 rounded-xl text-left active:bg-gray-100">
          <span class="w-10 h-10 rounded-xl bg-primary-50 text-primary-600 flex items-center justify-center shrink-0">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" stroke-width="1.75" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" :d="n.icon" /></svg>
          </span>
          <span class="min-w-0">
            <span class="block text-[15px] font-semibold text-gray-900">{{ n.label }}</span>
            <span class="block text-sm text-gray-500">{{ n.hint }}</span>
          </span>
        </button>
        <button type="button" @click="newOpen = false" class="w-full min-h-[44px] mt-1 text-sm font-semibold text-gray-600">Close</button>
      </div>
    </div>
  </template>
</template>

<style scoped>
.nav-item .icon-wrap {
  color: #6b7280;
}
.nav-item .label {
  color: #6b7280;
}
.nav-item.active .icon-wrap {
  background: #eef2ff;
  color: #4f46e5;
}
.nav-item.active .label {
  color: #4f46e5;
}
.nav-item:not(.active):active .icon-wrap,
.nav-item:not(.active):hover .icon-wrap {
  background: #f3f4f6;
  color: #374151;
}
</style>
