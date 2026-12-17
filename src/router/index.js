import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import { useBusinessStore } from '../stores/business'
import { isChunkLoadError, reloadForStaleChunk } from '../utils/chunkReload'
import { applyHead } from '../seo/head'

const routes = [
  // Public website — accessible without an account
  { path: '/about', name: 'PublicHome', component: () => import('../views/public/PublicHome.vue') },
  { path: '/help', name: 'Help', component: () => import('../views/help/Help.vue') },
  { path: '/contact', name: 'Contact', component: () => import('../views/public/Contact.vue') },
  { path: '/privacy', name: 'Privacy', component: () => import('../views/public/Privacy.vue') },
  { path: '/terms', name: 'Terms', component: () => import('../views/public/Terms.vue') },

  // Auth
  { path: '/login',    name: 'Login',    component: () => import('../views/auth/Login.vue'),    meta: { guest: true } },
  { path: '/register', name: 'Register', component: () => import('../views/auth/Register.vue'), meta: { guest: true } },
  { path: '/activation', name: 'Activation', component: () => import('../views/auth/Activation.vue'), meta: { auth: true, desktop: true } },

  // App (authenticated)
  {
    path: '/',
    component: () => import('../components/layout/AppLayout.vue'),
    meta: { auth: true },
    children: [
      { path: '',          name: 'Dashboard',     component: () => import('../views/dashboard/Dashboard.vue') },
      { path: 'pos',       name: 'POS',           component: () => import('../views/pos/PosCounter.vue'), meta: { permission: 'invoices', action: 'create' } },
      {
        path: 'clients',   name: 'Clients',       component: () => import('../views/clients/ClientList.vue'), meta: { permission: 'clients' },
        children: [
          { path: 'new',            name: 'ClientNew',       component: () => import('../views/clients/ClientForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',       name: 'ClientEdit',      component: () => import('../views/clients/ClientForm.vue'), meta: { action: 'edit' } },
          { path: ':id/statement',  name: 'ClientStatement', component: () => import('../views/clients/CustomerStatement.vue') },
          { path: ':id',            name: 'ClientView',      component: () => import('../views/clients/ClientDetail.vue') },
        ]
      },
      {
        path: 'invoices',         name: 'Invoices',     component: () => import('../views/invoices/InvoiceList.vue'), meta: { permission: 'invoices' },
        children: [
          { path: 'new',     name: 'InvoiceNew',   component: () => import('../views/invoices/InvoiceForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',name: 'InvoiceEdit',  component: () => import('../views/invoices/InvoiceForm.vue'), meta: { action: 'edit' } },
          { path: ':id',     name: 'InvoiceView',  component: () => import('../views/invoices/InvoiceDetail.vue') },
        ]
      },
      {
        path: 'quotes',           name: 'Quotes',       component: () => import('../views/quotes/QuoteList.vue'), meta: { permission: 'quotes', feature: 'quotes' },
        children: [
          { path: 'new',       name: 'QuoteNew',     component: () => import('../views/quotes/QuoteForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',  name: 'QuoteEdit',    component: () => import('../views/quotes/QuoteForm.vue'), meta: { action: 'edit' } },
          { path: ':id',       name: 'QuoteView',    component: () => import('../views/quotes/QuoteDetail.vue') },
        ]
      },
      {
        path: 'expenses',         name: 'Expenses',     component: () => import('../views/expenses/ExpenseList.vue'), meta: { permission: 'expenses', feature: 'expenses' },
        children: [
          { path: 'new',     name: 'ExpenseNew',   component: () => import('../views/expenses/ExpenseForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',name: 'ExpenseEdit',  component: () => import('../views/expenses/ExpenseForm.vue'), meta: { action: 'edit' } },
        ]
      },
      {
        path: 'payroll', name: 'Payroll', component: () => import('../views/payroll/StaffList.vue'), meta: { permission: 'payroll', feature: 'payroll' },
        children: [
          { path: 'staff/new',       name: 'StaffNew',    component: () => import('../views/payroll/StaffForm.vue'), meta: { action: 'create' } },
          { path: 'staff/:id/edit',  name: 'StaffEdit',   component: () => import('../views/payroll/StaffForm.vue'), meta: { action: 'edit' } },
          { path: 'run',             name: 'PayrollRun',  component: () => import('../views/payroll/PayrollRun.vue') },
        ]
      },
      {
        path: 'products',         name: 'Products',     component: () => import('../views/products/ProductList.vue'), meta: { permission: 'products' },
        children: [
          { path: 'new',     name: 'ProductNew',   component: () => import('../views/products/ProductForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',name: 'ProductEdit',  component: () => import('../views/products/ProductForm.vue'), meta: { action: 'edit' } },
        ]
      },
      { path: 'inventory', name: 'Inventory', component: () => import('../views/inventory/Inventory.vue'), meta: { permission: 'inventory' } },
      { path: 'locations', name: 'Locations', component: () => import('../views/inventory/Locations.vue'), meta: { permission: 'inventory' } },
      {
        path: 'credit-notes',     name: 'CreditNotes',  component: () => import('../views/credit-notes/CreditNoteList.vue'), meta: { permission: 'credit_notes', feature: 'credit_notes' },
        children: [
          { path: 'new',     name: 'CreditNoteNew',   component: () => import('../views/credit-notes/CreditNoteForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',name: 'CreditNoteEdit',  component: () => import('../views/credit-notes/CreditNoteForm.vue'), meta: { action: 'edit' } },
        ]
      },
      {
        path: 'purchase-orders',  name: 'PurchaseOrders', component: () => import('../views/purchase-orders/PurchaseOrderList.vue'), meta: { permission: 'purchase_orders', feature: 'purchase_orders' },
        children: [
          { path: 'new',       name: 'PurchaseOrderNew',    component: () => import('../views/purchase-orders/PurchaseOrderForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',  name: 'PurchaseOrderEdit',   component: () => import('../views/purchase-orders/PurchaseOrderForm.vue'), meta: { action: 'edit' } },
          { path: ':id',       name: 'PurchaseOrderView',   component: () => import('../views/purchase-orders/PurchaseOrderDetail.vue') },
        ]
      },
      {
        path: 'purchases', name: 'Purchases', component: () => import('../views/purchases/PurchaseInvoiceList.vue'), meta: { permission: 'purchases', feature: 'purchases' },
        children: [
          { path: 'new',       name: 'PurchaseNew',  component: () => import('../views/purchases/PurchaseInvoiceForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',  name: 'PurchaseEdit', component: () => import('../views/purchases/PurchaseInvoiceForm.vue'), meta: { action: 'edit' } },
          { path: ':id',       name: 'PurchaseView', component: () => import('../views/purchases/PurchaseInvoiceDetail.vue') },
        ]
      },
      {
        path: 'purchase-returns', name: 'PurchaseReturns', component: () => import('../views/purchase-returns/PurchaseReturnList.vue'), meta: { permission: 'purchases', feature: 'purchases' },
        children: [
          { path: 'new',       name: 'PurchaseReturnNew',  component: () => import('../views/purchase-returns/PurchaseReturnForm.vue'), meta: { action: 'create' } },
          { path: ':id',       name: 'PurchaseReturnView', component: () => import('../views/purchase-returns/PurchaseReturnDetail.vue') },
        ]
      },
      {
        path: 'delivery-challans', name: 'DeliveryChallans', component: () => import('../views/delivery-challans/DeliveryChallanList.vue'), meta: { permission: 'delivery_challans', feature: 'delivery_challans' },
        children: [
          { path: 'new',       name: 'DeliveryChallanNew',  component: () => import('../views/delivery-challans/DeliveryChallanForm.vue'), meta: { action: 'create' } },
          { path: ':id/edit',  name: 'DeliveryChallanEdit', component: () => import('../views/delivery-challans/DeliveryChallanForm.vue'), meta: { action: 'edit' } },
          { path: ':id',       name: 'DeliveryChallanView', component: () => import('../views/delivery-challans/DeliveryChallanDetail.vue') },
        ]
      },
      { path: 'timesheets',        name: 'Timesheets',    component: () => import('../views/timesheets/TimesheetList.vue'), meta: { permission: 'timesheets', feature: 'timesheets' } },
      { path: 'gst-returns',      name: 'GstReturns',   component: () => import('../views/gst/GstReturns.vue'), meta: { permission: 'gst', feature: 'gst_returns' } },
      { path: 'reports',          name: 'Reports',      component: () => import('../views/reports/Reports.vue'), meta: { permission: 'reports', feature: 'reports' } },
      { path: 'settings',         name: 'Settings',     component: () => import('../views/settings/Settings.vue'), meta: { permission: 'settings' } },
      { path: 'settings/billing-counters', name: 'BillingCounters', component: () => import('../views/settings/BillingCounters.vue'), meta: { permission: 'settings', roles: ['owner', 'admin'] } },
      { path: 'offline-backups', name: 'OfflineBackups', component: () => import('../views/settings/OfflineBackups.vue'), meta: { permission: 'settings', desktop: true } },
      { path: 'more',             name: 'More',         component: () => import('../views/more/More.vue') },

      // Super admin routes (restricted)
      { path: 'admin',           name: 'AdminDashboard',  component: () => import('../views/admin/AdminDashboard.vue'),  meta: { superAdmin: true } },
      { path: 'admin/businesses',name: 'AdminBusinesses', component: () => import('../views/admin/AdminBusinesses.vue'), meta: { superAdmin: true } },
      { path: 'admin/users',     name: 'AdminUsers',      component: () => import('../views/admin/AdminUsers.vue'),      meta: { superAdmin: true } },
      { path: 'admin/desktop-licenses', name: 'AdminDesktopLicenses', component: () => import('../views/admin/AdminDesktopLicenses.vue'), meta: { superAdmin: true } },
    ],
  },

  // Print views (standalone, no AppLayout chrome)
  { path: '/print/invoice/:id', name: 'InvoicePrint', component: () => import('../views/invoices/InvoicePrint.vue'), meta: { auth: true } },

  // Public digital business card — no auth required
  { path: '/shop/:slug', name: 'ShopCard', component: () => import('../views/shop/ShopCard.vue') },

  // Staff invite acceptance — accessible logged-in or out
  { path: '/accept-invite/:token', name: 'AcceptInvite', component: () => import('../views/auth/AcceptInvite.vue') },

  { path: '/:pathMatch(.*)*', redirect: '/' },
]

// Import permission checker
import { useRole } from '../composables/useRole'

const router = createRouter({
  history: createWebHistory(),
  routes,
  scrollBehavior: (to) => to.hash ? { el: to.hash, behavior: 'smooth', top: 72 } : { top: 0 },
})

// Guards
router.beforeEach(async (to) => {
  const auth = useAuthStore()
  if (to.meta.desktop && !window.__BILLING_DESKTOP__) return { name: 'Dashboard' }
  if (window.__BILLING_DESKTOP__ && !auth.isLoggedIn && !['Register', 'Login'].includes(to.name)) {
    const response = await fetch('/desktop-info')
    if (!response.ok) throw new Error('Local billing service unavailable.')
    if ((await response.json()).needs_setup) return { name: 'Register' }
  }
  // The cloud home page is the public website for signed-out visitors.
  if (!window.__BILLING_DESKTOP__ && to.name === 'Dashboard' && !auth.isLoggedIn) return { name: 'PublicHome' }
  if (to.meta.auth  && !auth.isLoggedIn)                           return { name: 'Login' }
  if (to.meta.guest && auth.isLoggedIn)                            return auth.isSuperAdmin && !auth.businessId ? { name: 'AdminDashboard' } : { name: 'Dashboard' }
  if (to.meta.superAdmin && !auth.isSuperAdmin)                    return { name: 'Dashboard' }
  if (to.meta.roles && !to.meta.roles.includes(auth.role))         return { name: 'Dashboard' }
  // Super admin with no business trying to access regular pages → send to admin
  if (auth.isSuperAdmin && !auth.businessId && !to.meta.superAdmin) return { name: 'AdminDashboard' }
  if (window.__BILLING_DESKTOP__ && auth.isLoggedIn && !['Activation','OfflineBackups'].includes(to.name)) {
    const response = await fetch('/api/task/DesktopLicense/localStatus', { headers: { Authorization: `Bearer ${auth.token}`, 'X-Business-ID': String(auth.businessId) } })
    const result = response.ok ? await response.json() : null
    if (!result?.data?.active) return { name: 'Activation' }
  }

  // Feature toggle check: redirect if module is disabled for this business
  if (auth.isLoggedIn && auth.businessId) {
    const feature = to.matched.find(r => r.meta.feature)?.meta.feature
    if (feature) {
      const biz = useBusinessStore()
      if (!biz.isEnabled(feature)) return { name: 'Dashboard' }
    }
  }

  // Permission-based page access: check module + action from matched route chain
  const permission = to.matched.find(r => r.meta.permission)?.meta.permission
  if (permission && auth.isLoggedIn && auth.role) {
    const { can } = useRole()
    // Check page-level view access
    if (!can(permission)) return { name: 'Dashboard' }
    // Check action-level access (create/edit) if the child route specifies one
    const action = to.meta.action
    if (action && !can(`${permission}.${action}`)) return { name: 'Dashboard' }
  }
})

// Each public page sets its own title, description and canonical link.
router.afterEach((to) => { if (!window.__BILLING_DESKTOP__) applyHead(to) })

router.onError((error) => {
  if (isChunkLoadError(error)) reloadForStaleChunk()
})

export default router
