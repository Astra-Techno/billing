<script setup>
// Right-hand pane on desktop when no invoice is open: where the money stands
// and what needs attention, instead of an empty "new invoice" form.
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import { list } from '../../api'
import { inr } from '../../utils/currency'
import { fmtDateShort } from '../../utils/date'
import { useRole } from '../../composables/useRole'
import { useListRefresh } from '../../composables/useListRefresh'

const router = useRouter()
const { can } = useRole()

const stats   = ref({})
const late    = ref([])
const loading = ref(true)
const failed  = ref(false)

function lateDays(due) {
  if (!due) return 0
  const d = new Date(String(due).slice(0, 10) + 'T00:00:00')
  if (isNaN(d)) return 0
  const now = new Date(); now.setHours(0, 0, 0, 0)
  return Math.max(0, Math.round((now - d) / 86400000))
}

async function load() {
  loading.value = true
  failed.value = false
  const [sR, oR] = await Promise.allSettled([
    list('Dashboard:stats'),
    list('Invoice:overdue', { limit: 6 }),
  ])
  if (sR.status === 'fulfilled') stats.value = sR.value.data?.data?.[0] || {}
  else failed.value = true
  late.value = oR.status === 'fulfilled' ? (oR.value.data?.data || []) : []
  loading.value = false
}

useListRefresh(load)

const lateTotal = computed(() => late.value.reduce((sum, i) => sum + parseFloat(i.amount_due || 0), 0))

const cards = computed(() => [
  { label: 'To collect',       value: inr(stats.value.total_outstanding || 0), note: `${stats.value.pending_count || 0} unpaid`, status: 'sent' },
  { label: 'Late',             value: String(stats.value.overdue_count || 0),  note: stats.value.overdue_count ? `${inr(lateTotal.value)}${late.value.length < stats.value.overdue_count ? '+' : ''} due` : 'Nothing late', status: 'overdue', tone: stats.value.overdue_count ? 'danger' : '' },
  { label: 'Drafts',           value: String(stats.value.draft_count || 0),    note: 'Not sent yet', status: 'draft' },
  { label: 'Collected this month', value: inr(stats.value.total_paid_month || 0), note: 'All payments', status: 'paid', tone: 'success' },
])

function showStatus(status) {
  router.push({ path: '/invoices', query: status ? { status } : {} })
}
</script>

<template>
  <div class="flex-1 overflow-y-auto bg-gray-50">
    <div class="max-w-3xl mx-auto px-8 py-8">
      <div class="flex items-start justify-between gap-4 mb-6">
        <div>
          <h1 class="text-xl font-semibold text-gray-900">Invoices</h1>
          <p class="text-sm text-gray-600 mt-1">Pick an invoice on the left, or start a new one.</p>
        </div>
        <button v-if="can('invoices.create')" type="button" @click="router.push('/invoices/new')"
          class="h-10 px-4 rounded-lg bg-primary-600 hover:bg-primary-700 text-white text-sm font-semibold flex items-center gap-2 shrink-0">
          <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2.5" d="M12 4v16m8-8H4"/></svg>
          New invoice
        </button>
      </div>

      <div v-if="!failed" class="grid grid-cols-2 xl:grid-cols-4 gap-3 mb-6">
        <button v-for="c in cards" :key="c.label" type="button" @click="showStatus(c.status)"
          class="text-left bg-white border border-gray-200 rounded-xl p-4 hover:border-primary-300 hover:shadow-sm transition">
          <p class="text-sm text-gray-600">{{ c.label }}</p>
          <p class="text-xl font-bold tabular-nums mt-1"
            :class="c.tone === 'danger' ? 'text-red-600' : c.tone === 'success' ? 'text-emerald-700' : 'text-gray-900'">
            {{ loading ? '…' : c.value }}
          </p>
          <p class="text-xs text-gray-500 mt-0.5">{{ c.note }}</p>
        </button>
      </div>

      <div class="bg-white border border-gray-200 rounded-xl overflow-hidden">
        <div class="flex items-center justify-between px-5 py-3.5 border-b border-gray-100">
          <h2 class="text-sm font-semibold text-gray-900">Late invoices</h2>
          <button v-if="late.length" type="button" @click="showStatus('overdue')" class="text-sm font-medium text-primary-600 hover:text-primary-700">Show all late</button>
        </div>
        <div v-if="loading" class="px-5 py-6 text-sm text-gray-500">Loading…</div>
        <p v-else-if="!late.length" class="px-5 py-6 text-sm text-gray-600">Nothing is late. Every unpaid invoice is still within its due date.</p>
        <button v-for="inv in late" v-else :key="inv.id" type="button" @click="router.push(`/invoices/${inv.id}`)"
          class="w-full flex items-center gap-4 px-5 py-3 text-left border-b last:border-b-0 border-gray-100 hover:bg-gray-50">
          <span class="flex-1 min-w-0">
            <span class="block text-sm font-medium text-gray-900 truncate">{{ inv.client_name || 'Customer' }}</span>
            <span class="block text-xs text-gray-500">{{ inv.number }} · due {{ fmtDateShort(inv.due_date) }}</span>
          </span>
          <span class="text-right shrink-0">
            <span class="block text-sm font-semibold text-gray-900 tabular-nums">{{ inr(inv.amount_due || 0) }}</span>
            <span class="block text-xs font-medium text-red-600">{{ lateDays(inv.due_date) }} day{{ lateDays(inv.due_date) === 1 ? '' : 's' }} late</span>
          </span>
        </button>
      </div>
    </div>
  </div>
</template>
