<script setup>
import { ref, computed } from 'vue'
import { list } from '../../api'
import { inr, inrCompact } from '../../utils/currency'
import { fmtDateShort } from '../../utils/date'
import { useRouter } from 'vue-router'
import { useAuthStore } from '../../stores/auth'
import { useTour } from '../../composables/useTour'
import { useListRefresh } from '../../composables/useListRefresh'
import { useBusinessStore } from '../../stores/business'

const router    = useRouter()
const authStore = useAuthStore()
const bizStore  = useBusinessStore()

const { startTour, isTourSeen } = useTour('dashboard', [
  { target: '[data-tour="stat-cards"]',    title: 'Business Snapshot', text: 'Outstanding amounts, this month collections & expenses, and overdue alerts.' },
  { target: '[data-tour="revenue-chart"]', title: 'Revenue Trend',     text: 'Collections received over the last 6 months.' },
  { target: '[data-tour="quick-actions"]', title: 'Quick Actions',     text: 'Shortcuts to common tasks — one click away.' },
  { target: '[data-tour="recent-invoices"]',title: 'Recent Invoices',  text: 'Your latest bills with status.' },
])

const stats  = ref({
  total_outstanding: 0,
  pending_count: 0,
  total_paid_month: 0,
  total_expenses_month: 0,
  total_expenses_all: 0,
  overdue_count: 0,
  draft_count: 0,
  overdue_amount: 0,
})
const summary        = ref({ total_billed: 0, total_collected: 0, total_outstanding: 0, pending_count: 0 })
const recent         = ref([])
const overdue        = ref([])
const monthlyRevenue = ref([])
const loading        = ref(true)

// Phone home: what happened today
const todayStats = ref({ sold: 0, soldCount: 0, collected: 0, ready: false })

function ymd(d) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

function lateDays(due) {
  if (!due) return 0
  const d = new Date(String(due).slice(0, 10) + 'T00:00:00')
  if (isNaN(d)) return 0
  const now = new Date(); now.setHours(0, 0, 0, 0)
  return Math.max(0, Math.round((now - d) / 86400000))
}

async function loadToday() {
  const t = ymd(new Date())
  const range = { 'filter.from_date': t, 'filter.to_date': t, limit: 200 }
  const [iR, pR] = await Promise.allSettled([list('Invoice', range), list('Payment', range)])
  const invs = iR.status === 'fulfilled' ? (iR.value.data?.data || []) : []
  const pays = pR.status === 'fulfilled' ? (pR.value.data?.data || []) : []
  const billed = invs.filter(i => !['draft', 'cancelled'].includes(i.status))
  todayStats.value = {
    sold:      billed.reduce((sum, i) => sum + parseFloat(i.total || 0), 0),
    soldCount: billed.length,
    collected: pays.reduce((sum, p) => sum + parseFloat(p.amount || 0), 0),
    ready:     true,
  }
}

// Phone home: the few things that need the owner, most urgent first
const needsYou = computed(() => {
  const rows = [...overdue.value]
    .sort((a, b) => lateDays(b.due_date) - lateDays(a.due_date))
    .slice(0, 3)
    .map(inv => ({
      key:   'inv-' + inv.id,
      title: inv.client_name || 'Customer',
      text:  `${inr(inv.amount_due || 0)} · ${lateDays(inv.due_date)} day${lateDays(inv.due_date) === 1 ? '' : 's'} late`,
      tone:  'late',
      to:    `/invoices/${inv.id}`,
    }))
  if (stats.value.draft_count > 0) {
    rows.push({
      key:   'drafts',
      title: `${stats.value.draft_count} draft invoice${stats.value.draft_count === 1 ? '' : 's'}`,
      text:  'Not sent to the customer yet',
      tone:  'draft',
      to:    '/invoices?status=draft',
    })
  }
  return rows
})

const phoneActions = computed(() => [
  { label: 'New invoice', path: '/invoices/new', icon: 'M12 4v16m8-8H4' },
  { label: 'Quick sale',  path: '/pos',          icon: 'M3 3h2l.4 2M7 13h10l4-8H5.4M7 13L5.4 5M7 13l-2.3 2.3c-.6.6-.2 1.7.7 1.7H17m0 0a2 2 0 100 4 2 2 0 000-4zm-8 2a2 2 0 11-4 0 2 2 0 014 0z' },
  bizStore.isEnabled('expenses')
    ? { label: 'Add expense', path: '/expenses/new', icon: 'M17 9V7a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2m2 4h10a2 2 0 002-2v-6a2 2 0 00-2-2H9a2 2 0 00-2 2v6a2 2 0 002 2zm7-5a2 2 0 11-4 0 2 2 0 014 0z' }
    : { label: 'Add customer', path: '/clients/new', icon: 'M18 9v3m0 0v3m0-3h3m-3 0h-3m-2-5a4 4 0 11-8 0 4 4 0 018 0zM3 20a6 6 0 0112 0v1H3v-1z' },
])

const monthLabel = computed(() =>
  new Date().toLocaleDateString('en-IN', { month: 'short', year: 'numeric' })
)

const availableBalance = computed(() =>
  parseFloat(summary.value.total_collected || 0) - parseFloat(stats.value.total_expenses_all || 0)
)

const chartMonths = computed(() => {
  const months = []
  const now = new Date()
  for (let i = 5; i >= 0; i--) {
    const d   = new Date(now.getFullYear(), now.getMonth() - i, 1)
    const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`
    months.push({ key, label: d.toLocaleString('default', { month: 'short' }) })
  }
  const revenueMap = Object.fromEntries(monthlyRevenue.value.map(r => [r.month, parseFloat(r.collected || 0)]))
  const withData   = months.map(m => ({ ...m, value: revenueMap[m.key] || 0 }))
  const max        = Math.max(...withData.map(m => m.value), 1)
  return withData.map(m => ({ ...m, pct: Math.max(4, Math.round((m.value / max) * 100)) }))
})

const chartSixMonthTotal = computed(() =>
  chartMonths.value.reduce((sum, m) => sum + m.value, 0)
)

async function load() {
  loading.value = true
  try {
    const [sR, sumR, rR, oR, mR] = await Promise.all([
      list('Dashboard:stats'),
      list('Dashboard:summary'),
      list('Invoice', { sort_by: 'i.created_at', sort_order: 'desc', limit: 8 }),
      list('Invoice:overdue', { limit: 10 }),
      list('Dashboard:monthlyRevenue'),
    ])
    stats.value   = sR.data?.data?.[0] || {}
    summary.value = sumR.data?.data?.[0] || {}
    recent.value  = rR.data?.data || []
    overdue.value = oR.data?.data || []
    monthlyRevenue.value = mR.data?.data || []
    stats.value.overdue_amount = overdue.value.reduce((sum, inv) => sum + parseFloat(inv.amount_due || 0), 0)
  } catch {}
  loadToday().catch(() => {})
  loading.value = false
  setTimeout(() => { if (!isTourSeen() && !loading.value) startTour() }, 800)
}

useListRefresh(load)

const statusConfig = {
  paid:      { label: 'Paid',     cls: 'badge-green'  },
  sent:      { label: 'Sent',     cls: 'badge-blue'   },
  draft:     { label: 'Draft',    cls: 'badge-gray'   },
  overdue:   { label: 'Overdue',  cls: 'badge-red'    },
  partial:   { label: 'Partial',  cls: 'badge-yellow' },
  cancelled: { label: 'Cancelled',     cls: 'badge-gray'   },
}

const firstName = computed(() => authStore.user?.name?.split(' ')[0] || 'there')

const quickActions = [
  { label: 'New Invoice',  path: '/invoices/new', color: 'bg-indigo-500',  icon: 'M12 4v16m8-8H4' },
  { label: 'New Quote',    path: '/quotes/new',   color: 'bg-violet-500',  icon: 'M12 4v16m8-8H4' },
  { label: 'Add customer', path: '/clients/new',  color: 'bg-cyan-500',    icon: 'M12 4v16m8-8H4' },
  { label: 'Add Expense',  path: '/expenses/new', color: 'bg-rose-500',    icon: 'M12 4v16m8-8H4' },
]
</script>

<template>
  <div class="gpay-screen overflow-y-auto custom-scrollbar">
    <div class="max-w-[1280px] mx-auto w-full px-4 py-5 lg:px-8 lg:py-7 animate-doc">

      <!-- ── Header ── -->
      <div class="mb-6 flex items-center justify-between">
        <div>
          <p class="text-xs font-bold text-primary-600 uppercase tracking-widest mb-0.5">Welcome back</p>
          <h1 class="text-2xl font-bold text-gray-900 tracking-tight">{{ firstName }}</h1>
        </div>
        <span class="hidden sm:block text-xs font-medium text-gray-400 bg-white border border-gray-200 px-3 py-1.5 rounded-lg shadow-soft">
          {{ new Date().toLocaleDateString('en-IN', { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric' }) }}
        </span>
      </div>

      <!-- ── Mobile hero ── -->
      <div class="lg:hidden mb-4" role="link" tabindex="0"
        @click="router.push(stats.overdue_count > 0 ? '/invoices?status=overdue' : '/invoices?status=sent')"
        @keydown.enter="router.push(stats.overdue_count > 0 ? '/invoices?status=overdue' : '/invoices?status=sent')">
        <div class="gpay-hero-balance">
          <div class="relative z-10">
            <div class="flex items-start justify-between">
              <p class="text-white/90 text-sm font-medium">To collect</p>
              <span v-if="stats.overdue_count > 0"
                class="text-xs font-semibold bg-white/20 px-2.5 py-1 rounded-full">
                {{ stats.overdue_count }} late
              </span>
            </div>
            <p class="text-3xl font-bold text-white mt-2 tabular-nums">{{ inr(stats.total_outstanding || 0) }}</p>
            <p class="text-white/80 text-sm mt-1">
              {{ stats.pending_count || 0 }} unpaid invoice{{ stats.pending_count === 1 ? '' : 's' }}
            </p>
            <div class="flex gap-6 mt-4 pt-4 border-t border-white/15">
              <div>
                <p class="text-white/80 text-xs font-medium">Collected in {{ monthLabel }}</p>
                <p class="text-lg font-bold text-white tabular-nums mt-0.5">{{ inrCompact(stats.total_paid_month || 0) }}</p>
              </div>
              <div>
                <p class="text-white/80 text-xs font-medium">Spent in {{ monthLabel }}</p>
                <p class="text-lg font-bold text-white tabular-nums mt-0.5">{{ inrCompact(stats.total_expenses_month || 0) }}</p>
              </div>
            </div>
          </div>
        </div>
      </div>

      <!-- ── Phone: today ── -->
      <div class="lg:hidden grid grid-cols-2 gap-3 mb-4">
        <div class="bg-white border border-gray-200 rounded-xl p-4">
          <p class="text-sm text-gray-600">Sold today</p>
          <p class="text-xl font-bold text-gray-900 tabular-nums mt-1">{{ todayStats.ready ? inr(todayStats.sold) : '…' }}</p>
          <p class="text-xs text-gray-500 mt-0.5">{{ todayStats.soldCount }} bill{{ todayStats.soldCount === 1 ? '' : 's' }}</p>
        </div>
        <div class="bg-white border border-gray-200 rounded-xl p-4">
          <p class="text-sm text-gray-600">Collected today</p>
          <p class="text-xl font-bold text-emerald-700 tabular-nums mt-1">{{ todayStats.ready ? inr(todayStats.collected) : '…' }}</p>
          <p class="text-xs text-gray-500 mt-0.5">Cash, UPI and bank</p>
        </div>
      </div>

      <!-- ── Phone: three main actions ── -->
      <div class="lg:hidden grid grid-cols-3 gap-2 mb-5">
        <button v-for="a in phoneActions" :key="a.path" type="button" @click="router.push(a.path)"
          class="min-h-[72px] rounded-xl bg-white border border-gray-200 flex flex-col items-center justify-center gap-1.5 active:bg-primary-50">
          <span class="w-9 h-9 rounded-full bg-primary-50 text-primary-600 flex items-center justify-center">
            <svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" :d="a.icon"/></svg>
          </span>
          <span class="text-[13px] font-semibold text-gray-800">{{ a.label }}</span>
        </button>
      </div>

      <!-- ── Phone: needs you ── -->
      <div v-if="!loading" class="lg:hidden mb-5">
        <h2 class="text-base font-semibold text-gray-900 mb-2">Needs you</h2>
        <div v-if="needsYou.length" class="bg-white border border-gray-200 rounded-xl divide-y divide-gray-100 overflow-hidden">
          <button v-for="row in needsYou" :key="row.key" type="button" @click="router.push(row.to)"
            class="w-full min-h-[56px] px-4 py-3 flex items-center gap-3 text-left active:bg-gray-50">
            <span class="w-2.5 h-2.5 rounded-full shrink-0" :class="row.tone === 'late' ? 'bg-red-500' : 'bg-amber-400'"></span>
            <span class="flex-1 min-w-0">
              <span class="block text-[15px] font-medium text-gray-900 truncate">{{ row.title }}</span>
              <span class="block text-sm" :class="row.tone === 'late' ? 'text-red-600' : 'text-gray-600'">{{ row.text }}</span>
            </span>
            <svg class="w-4 h-4 text-gray-400 shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7"/></svg>
          </button>
        </div>
        <p v-else class="bg-white border border-gray-200 rounded-xl px-4 py-4 text-sm text-gray-600">Nothing is late and there are no drafts. You're all caught up.</p>
      </div>

      <!-- ── Stat cards (desktop; the phone uses the blocks above) ── -->
      <div class="hidden lg:grid lg:grid-cols-4 gap-3 lg:gap-4 mb-5" data-tour="stat-cards">

        <!-- Outstanding -->
        <div class="bg-white border border-gray-200 rounded-xl p-4 shadow-soft cursor-pointer hover:border-indigo-200 hover:shadow-gpay transition-all"
          @click="router.push('/invoices?status=sent')">
          <div class="flex items-center justify-between mb-3">
            <p class="text-xs font-semibold text-gray-500 uppercase tracking-wide">Outstanding</p>
            <div class="w-8 h-8 rounded-lg bg-indigo-50 flex items-center justify-center">
              <svg class="w-4 h-4 text-indigo-600" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 8v4l3 3m6-3a9 9 0 11-18 0 9 9 0 0118 0z"/>
              </svg>
            </div>
          </div>
          <p v-if="loading" class="skeleton h-7 w-24 rounded"></p>
          <p v-else class="text-xl lg:text-2xl font-bold text-gray-900 tabular-nums tracking-tight">{{ inrCompact(stats.total_outstanding || 0) }}</p>
          <p class="text-xs text-gray-400 mt-1">
            {{ stats.pending_count || 0 }} unpaid invoice{{ stats.pending_count === 1 ? '' : 's' }}
          </p>
        </div>

        <!-- Collected this month -->
        <div class="bg-white border border-gray-200 rounded-xl p-4 shadow-soft cursor-pointer hover:border-emerald-200 hover:shadow-gpay transition-all"
          @click="router.push('/invoices?status=paid')">
          <div class="flex items-center justify-between mb-3">
            <p class="text-xs font-semibold text-gray-500 uppercase tracking-wide">Collected</p>
            <div class="w-8 h-8 rounded-lg bg-emerald-50 flex items-center justify-center">
              <svg class="w-4 h-4 text-emerald-600" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 12l2 2 4-4m6 2a9 9 0 11-18 0 9 9 0 0118 0z"/>
              </svg>
            </div>
          </div>
          <p v-if="loading" class="skeleton h-7 w-24 rounded"></p>
          <p v-else class="text-xl lg:text-2xl font-bold text-gray-900 tabular-nums tracking-tight">{{ inrCompact(stats.total_paid_month || 0) }}</p>
          <p class="text-xs text-gray-400 mt-1">payments in {{ monthLabel }}</p>
        </div>

        <!-- Expenses this month -->
        <div class="bg-white border border-gray-200 rounded-xl p-4 shadow-soft cursor-pointer hover:border-rose-200 hover:shadow-gpay transition-all"
          @click="router.push('/expenses')">
          <div class="flex items-center justify-between mb-3">
            <p class="text-xs font-semibold text-gray-500 uppercase tracking-wide">Expenses</p>
            <div class="w-8 h-8 rounded-lg bg-rose-50 flex items-center justify-center">
              <svg class="w-4 h-4 text-rose-600" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M17 9V7a2 2 0 00-2-2H5a2 2 0 00-2 2v6a2 2 0 002 2h2m2 4h10a2 2 0 002-2v-6a2 2 0 00-2-2H9a2 2 0 00-2 2v6a2 2 0 002 2zm7-5a2 2 0 11-4 0 2 2 0 014 0z"/>
              </svg>
            </div>
          </div>
          <p v-if="loading" class="skeleton h-7 w-24 rounded"></p>
          <p v-else class="text-xl lg:text-2xl font-bold text-gray-900 tabular-nums tracking-tight">{{ inrCompact(stats.total_expenses_month || 0) }}</p>
          <p class="text-xs text-gray-400 mt-1">spent in {{ monthLabel }}</p>
        </div>

        <!-- Overdue -->
        <div class="bg-white border border-gray-200 rounded-xl p-4 shadow-soft cursor-pointer hover:border-red-200 hover:shadow-gpay transition-all"
          @click="router.push('/invoices?status=overdue')">
          <div class="flex items-center justify-between mb-3">
            <p class="text-xs font-semibold text-gray-500 uppercase tracking-wide">Overdue</p>
            <div class="w-8 h-8 rounded-lg flex items-center justify-center"
              :class="stats.overdue_count > 0 ? 'bg-red-50' : 'bg-gray-50'">
              <svg class="w-4 h-4" :class="stats.overdue_count > 0 ? 'text-red-500' : 'text-gray-400'" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 9v2m0 4h.01M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z"/>
              </svg>
            </div>
          </div>
          <p v-if="loading" class="skeleton h-7 w-24 rounded"></p>
          <p v-else class="text-xl lg:text-2xl font-bold tabular-nums tracking-tight"
            :class="stats.overdue_count > 0 ? 'text-red-600' : 'text-gray-900'">
            {{ stats.overdue_count || 0 }}
          </p>
          <p class="text-xs text-gray-400 mt-1">
            {{ stats.overdue_count > 0 ? inrCompact(stats.overdue_amount || 0) + ' overdue' : 'all clear' }}
          </p>
        </div>
      </div>

      <!-- Draft hint -->
      <div v-if="!loading && stats.draft_count > 0"
        class="mb-4 hidden lg:flex items-center justify-between gap-3 px-4 py-3 rounded-xl bg-amber-50 border border-amber-100 cursor-pointer hover:bg-amber-100/80 transition-colors"
        @click="router.push('/invoices?status=draft')">
        <p class="text-sm text-amber-800">
          <span class="font-semibold">{{ stats.draft_count }} draft invoice{{ stats.draft_count === 1 ? '' : 's' }}</span>
          waiting to be sent
        </p>
        <span class="text-xs font-semibold text-amber-700 shrink-0">Review →</span>
      </div>

      <!-- ── Main grid: Chart + Quick actions ── -->
      <div class="grid grid-cols-1 lg:grid-cols-3 gap-4 mb-4">

        <!-- Revenue chart -->
        <div class="lg:col-span-2 bg-white border border-gray-200 rounded-xl p-5 shadow-soft" data-tour="revenue-chart">
          <div class="flex items-center justify-between mb-1">
            <div>
              <p class="text-sm font-semibold text-gray-900">Collections Trend</p>
              <p class="text-xs text-gray-400 mt-0.5">Payments received — last 6 months</p>
            </div>
            <span class="text-xs font-semibold text-primary-600 bg-primary-50 px-2.5 py-1 rounded-full tabular-nums">
              {{ inrCompact(chartSixMonthTotal) }} · 6 mo
            </span>
          </div>
          <p class="text-[11px] text-gray-400 mb-4">
            Lifetime collected: {{ inrCompact(summary.total_collected || 0) }}
          </p>
          <div class="flex items-end gap-2" role="img" :aria-label="'Payments received, last 6 months: ' + chartMonths.map(m => m.label + ' ' + inrCompact(m.value)).join(', ')">
            <template v-for="month in chartMonths" :key="month.key">
              <div class="flex-1 flex flex-col items-center gap-1.5 group">
                <p class="text-[10px] font-bold text-gray-500 opacity-0 group-hover:opacity-100 transition-opacity tabular-nums">
                  {{ inrCompact(month.value) }}
                </p>
                <!-- Fixed-height track so the bar's percentage height has something to measure against -->
                <div class="w-full h-24 flex items-end">
                  <div class="w-full rounded-md transition-all duration-300 group-hover:opacity-90"
                    :style="{ height: month.pct + '%', background: month.pct > 60 ? 'linear-gradient(180deg, #6366f1, #4f46e5)' : month.pct > 30 ? 'linear-gradient(180deg, #818cf8, #6366f1)' : '#e0e7ff' }">
                  </div>
                </div>
                <p class="text-[11px] font-medium text-gray-400">{{ month.label }}</p>
              </div>
            </template>
          </div>
        </div>

        <!-- Quick actions -->
        <div class="hidden lg:block bg-white border border-gray-200 rounded-xl p-5 shadow-soft" data-tour="quick-actions">
          <p class="text-sm font-semibold text-gray-900 mb-4">Quick Actions</p>
          <div class="space-y-2">
            <button v-for="action in quickActions" :key="action.path"
              @click="router.push(action.path)"
              class="w-full flex items-center gap-3 px-3 py-2.5 rounded-xl bg-gray-50 hover:bg-primary-50 hover:border-primary-200 border border-transparent transition-all text-left group">
              <div class="w-8 h-8 rounded-lg flex items-center justify-center text-white shrink-0"
                :class="action.color">
                <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                  <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" :d="action.icon"/>
                </svg>
              </div>
              <span class="text-sm font-medium text-gray-700 group-hover:text-primary-700">{{ action.label }}</span>
              <svg class="w-4 h-4 text-gray-300 group-hover:text-primary-400 ml-auto shrink-0" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M9 5l7 7-7 7"/>
              </svg>
            </button>
          </div>

          <!-- Available balance -->
          <div class="mt-4 p-3 rounded-xl border"
            :class="availableBalance >= 0 ? 'bg-emerald-50 border-emerald-100' : 'bg-red-50 border-red-100'">
            <p class="text-[10px] font-bold uppercase tracking-wide mb-1"
              :class="availableBalance >= 0 ? 'text-emerald-600' : 'text-red-600'">
              Collected minus expenses
            </p>
            <p class="text-lg font-bold tabular-nums"
              :class="availableBalance >= 0 ? 'text-emerald-700' : 'text-red-700'">
              {{ inr(availableBalance) }}
            </p>
            <p class="text-[11px] mt-0.5"
              :class="availableBalance >= 0 ? 'text-emerald-500' : 'text-red-500'">
              All payments received less all expenses. This is not your bank balance.
            </p>
          </div>
        </div>
      </div>

      <!-- ── Recent invoices ── -->
      <div class="bg-white border border-gray-200 rounded-xl shadow-soft overflow-hidden" data-tour="recent-invoices">
        <div class="flex items-center justify-between px-5 py-4 border-b border-gray-100">
          <p class="text-sm font-semibold text-gray-900">Recent Invoices</p>
          <button @click="router.push('/invoices')"
            class="text-xs font-semibold text-primary-600 hover:text-primary-700 transition-colors">
            View all →
          </button>
        </div>

        <!-- Loading -->
        <div v-if="loading" class="p-5 space-y-3">
          <div v-for="i in 4" :key="i" class="flex items-center gap-4">
            <div class="skeleton w-8 h-8 rounded-full"></div>
            <div class="flex-1 space-y-1.5">
              <div class="skeleton h-3 w-32 rounded"></div>
              <div class="skeleton h-2.5 w-20 rounded"></div>
            </div>
            <div class="skeleton h-3 w-16 rounded"></div>
          </div>
        </div>

        <!-- Empty -->
        <div v-else-if="recent.length === 0" class="flex flex-col items-center justify-center py-12 text-center">
          <div class="w-12 h-12 bg-gray-100 rounded-2xl flex items-center justify-center mb-3">
            <svg class="w-6 h-6 text-gray-400" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="1.5" d="M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"/>
            </svg>
          </div>
          <p class="text-sm font-semibold text-gray-700">No invoices yet</p>
          <p class="text-xs text-gray-400 mt-1">Create your first invoice to get started</p>
          <button @click="router.push('/invoices/new')"
            class="mt-4 btn-primary btn-sm">
            Create Invoice
          </button>
        </div>

        <!-- Table -->
        <div v-else class="overflow-x-auto">
          <table class="w-full">
            <thead>
              <tr class="bg-gray-50 border-b border-gray-100">
                <th class="px-5 py-2.5 text-left text-[11px] font-bold text-gray-400 uppercase tracking-wider">Invoice</th>
                <th class="px-4 py-2.5 text-left text-[11px] font-bold text-gray-400 uppercase tracking-wider hidden sm:table-cell">Customer</th>
                <th class="px-4 py-2.5 text-left text-[11px] font-bold text-gray-400 uppercase tracking-wider hidden md:table-cell">Date</th>
                <th class="px-4 py-2.5 text-right text-[11px] font-bold text-gray-400 uppercase tracking-wider">Amount</th>
                <th class="px-5 py-2.5 text-center text-[11px] font-bold text-gray-400 uppercase tracking-wider">Status</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-gray-50">
              <tr v-for="inv in recent" :key="inv.id"
                class="hover:bg-gray-50/80 cursor-pointer transition-colors"
                @click="router.push('/invoices/' + inv.id)">
                <td class="px-5 py-3">
                  <div class="flex items-center gap-3">
                    <div class="w-8 h-8 rounded-lg bg-primary-50 flex items-center justify-center shrink-0">
                      <svg class="w-4 h-4 text-primary-500" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                        <path stroke-linecap="round" stroke-linejoin="round" stroke-width="1.75" d="M9 12h6m-6 4h6m2 5H7a2 2 0 01-2-2V5a2 2 0 012-2h5.586a1 1 0 01.707.293l5.414 5.414a1 1 0 01.293.707V19a2 2 0 01-2 2z"/>
                      </svg>
                    </div>
                    <span class="text-sm font-semibold text-gray-800">{{ inv.number || '#' + inv.id }}</span>
                  </div>
                </td>
                <td class="px-4 py-3 hidden sm:table-cell">
                  <span class="text-sm text-gray-600 truncate max-w-[140px] block">{{ inv.client_name || '—' }}</span>
                </td>
                <td class="px-4 py-3 hidden md:table-cell">
                  <span class="text-sm text-gray-400">{{ fmtDateShort(inv.issue_date) }}</span>
                </td>
                <td class="px-4 py-3 text-right">
                  <span class="text-sm font-semibold text-gray-900 tabular-nums">{{ inr(inv.total || 0) }}</span>
                </td>
                <td class="px-5 py-3 text-center">
                  <span :class="(statusConfig[inv.status] || statusConfig.draft).cls" class="badge">
                    {{ (statusConfig[inv.status] || statusConfig.draft).label }}
                  </span>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <div class="h-6"></div>
    </div>

  </div>
</template>
