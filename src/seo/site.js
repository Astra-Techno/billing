// What search engines and AI answer engines read about the public website.
// The router uses this to set each page's head in the browser, and
// scripts/prerender.mjs uses it to write each public page as real HTML,
// because AI crawlers (ChatGPT, Claude, Perplexity) don't run JavaScript.

export const SITE_URL = 'https://billing.cloudkart24.com'
export const SITE_NAME = 'AI Billing'
export const OG_IMAGE = `${SITE_URL}/store-owners/kirana-owner.jpg`

export const WINDOWS_DOWNLOAD_URL = `${SITE_URL}/downloads/AI-Billing-Offline-Setup.exe`
export const ANDROID_APK_URL = 'https://github.com/Astra-Techno/billing/releases/latest/download/AI-Billing.apk'

// Public contact details. Each one shows on the Contact and Privacy pages and
// in the Organization structured data only once it is filled in.
export const COMPANY = {
  legalName: '',
  email: '',
  phone: '',
  whatsapp: '',
  address: '',
}

// Every page that should be indexed. The order is the sitemap order.
export const PUBLIC_PAGES = [
  {
    path: '/about',
    name: 'PublicHome',
    title: 'GST Billing Software for Indian Shops | AI Billing',
    description: 'GST billing and POS software for Indian shops: inventory, barcode billing, thermal printing, reports, an Android app and a Windows offline edition.',
    changefreq: 'weekly',
    priority: '1.0',
  },
  {
    path: '/help',
    name: 'Help',
    title: 'AI Billing Help | GST, POS, Stock & Invoice Guides',
    description: 'Free visual guides for AI Billing: GST setup, invoices, POS billing, inventory, purchases, reports, thermal printing and offline backup.',
    changefreq: 'weekly',
    priority: '0.8',
  },
  {
    path: '/contact',
    name: 'Contact',
    title: 'Contact AI Billing | GST Billing Software Support',
    description: 'How to reach the AI Billing team for a demo, the Counter Kit, offline licences or help with GST billing.',
    changefreq: 'monthly',
    priority: '0.5',
  },
  {
    path: '/privacy',
    name: 'Privacy',
    title: 'Privacy Policy | AI Billing',
    description: 'What data AI Billing keeps, why it keeps it, and how shop owners can get it exported or deleted.',
    changefreq: 'yearly',
    priority: '0.3',
  },
  {
    path: '/terms',
    name: 'Terms',
    title: 'Terms of Use | AI Billing',
    description: 'The terms for using AI Billing on the web, on Android and as the Windows offline edition.',
    changefreq: 'yearly',
    priority: '0.3',
  },
]

export const pageByPath = path => PUBLIC_PAGES.find(page => page.path === path.replace(/\/+$/, '') || (path === '/' && page.path === '/about'))
export const pageByName = name => PUBLIC_PAGES.find(page => page.name === name)

// The questions on the home page. The same list feeds the FAQPage structured
// data, so what Google and AI engines read always matches what people see.
export const FAQS = [
  { q: 'Will billing work without internet?', a: 'Yes. AI Billing Offline is Windows billing software for shops that need to continue during internet problems. Initial activation needs internet once, but everyday billing, customers, products, payments, stock, reports and thermal printing all continue offline.' },
  { q: 'Is there an Android app?', a: 'Yes. The AI Billing Android app lets you bill, take payments, scan barcodes and print receipts from your phone. It is not on the Play Store yet: download the APK from this website, open it on the phone and allow installs when Android asks.' },
  { q: 'Can I use the app without stock maintenance?', a: 'Yes. Choose "Billing Only" mode and stock is ignored completely. You can switch to "Warn" (show low-stock alerts) or "Strict" (block overselling) at any time from Settings.' },
  { q: 'Does it print on 58mm thermal paper?', a: 'Yes. Three print sizes: 58mm receipt, 80mm receipt and A4 full invoice. The Windows app supports direct SC588/PSF588 Bluetooth thermal printing. In the browser, standard print works with any connected printer.' },
  { q: 'Can I import my existing products?', a: 'Yes. Download a CSV template, fill in your product name, price, tax rate, SKU, HSN/SAC and opening stock, then upload. Location-specific stock and pricing are also supported during import.' },
  { q: 'What happens if the PC has a problem?', a: 'The offline edition includes manual and daily local backups with validated restore. Keep a recent backup copy on a separate USB drive. Your data can be restored to a fresh installation.' },
  { q: 'Can staff use separate logins?', a: 'Yes. Create staff accounts with four roles: Owner (full access), Admin (all except team management), Accountant (finance modules) or Staff (only assigned modules). Permissions control who can view, create, edit or delete in each section.' },
  { q: 'Can I use different GSTINs for different shops?', a: "Yes. Each shop/location can have its own GSTIN, state and address. Invoices from that shop automatically use the shop's GSTIN. GST returns can be filed separately per GSTIN." },
  { q: 'Does it support barcodes?', a: 'Yes. Add EAN-13, EAN-8 or CODE128 barcodes to products, or auto-generate them. Scan barcodes at the POS counter using your phone camera or a USB scanner. Print barcode label sheets for your products.' },
  { q: 'What reports are available?', a: 'Outstanding receivables, GST summary with input credit, profit & loss, expense breakdown by category, collection trends and aging analysis. All reports support date filtering and CSV export.' },
  { q: 'Is there a limit on invoices or products?', a: 'No hard limits in the application. You can create as many invoices, products, clients and transactions as your business needs.' },
]

const ORG_ID = `${SITE_URL}/#organization`
const WEBSITE_ID = `${SITE_URL}/#website`
const SOFTWARE_ID = `${SITE_URL}/about#software`

export function organizationSchema() {
  const org = {
    '@type': 'Organization',
    '@id': ORG_ID,
    name: SITE_NAME,
    url: `${SITE_URL}/about`,
    logo: `${SITE_URL}/logo.png`,
  }
  if (COMPANY.legalName) org.legalName = COMPANY.legalName
  if (COMPANY.address) org.address = COMPANY.address
  if (COMPANY.email || COMPANY.phone) {
    org.contactPoint = [{
      '@type': 'ContactPoint',
      contactType: 'customer support',
      areaServed: 'IN',
      availableLanguage: ['English', 'Tamil'],
      ...(COMPANY.email ? { email: COMPANY.email } : {}),
      ...(COMPANY.phone ? { telephone: COMPANY.phone } : {}),
    }]
  }
  return org
}

export function softwareSchema() {
  return {
    '@type': 'SoftwareApplication',
    '@id': SOFTWARE_ID,
    name: SITE_NAME,
    url: `${SITE_URL}/about`,
    image: OG_IMAGE,
    applicationCategory: 'BusinessApplication',
    applicationSubCategory: 'GST billing and point of sale software',
    operatingSystem: 'Web, Android, Windows 10, Windows 11',
    downloadUrl: [ANDROID_APK_URL, WINDOWS_DOWNLOAD_URL],
    inLanguage: 'en-IN',
    countriesSupported: 'IN',
    screenshot: ['pos', 'invoices', 'inventory', 'gst-returns', 'reports'].map(name => `${SITE_URL}/screenshots/${name}.jpg`),
    description: 'GST billing, POS, inventory, barcode, thermal printing and business reporting software for Indian shops, available on the web, on Android and as a single-PC offline Windows edition.',
    featureList: [
      'GST invoices and bills of supply',
      'POS counter billing',
      'Inventory and multi-location stock',
      'Barcode scanning and label printing',
      '58mm, 80mm and A4 printing',
      'Offline Windows billing',
      'Android billing app',
      'GSTR-1 JSON export',
      'Customer balances and business reports',
    ],
    publisher: { '@id': ORG_ID },
  }
}

export function faqSchema() {
  return {
    '@type': 'FAQPage',
    '@id': `${SITE_URL}/about#faq`,
    mainEntity: FAQS.map(({ q, a }) => ({
      '@type': 'Question',
      name: q,
      acceptedAnswer: { '@type': 'Answer', text: a },
    })),
  }
}

// The JSON-LD graph for one public page.
export function structuredData(page) {
  const url = `${SITE_URL}${page.path}`
  const website = { '@type': 'WebSite', '@id': WEBSITE_ID, url: `${SITE_URL}/about`, name: SITE_NAME, inLanguage: 'en-IN', publisher: { '@id': ORG_ID } }
  const webpage = { '@type': 'WebPage', '@id': `${url}#webpage`, url, name: page.title, description: page.description, inLanguage: 'en-IN', isPartOf: { '@id': WEBSITE_ID }, about: { '@id': SOFTWARE_ID } }
  const graph = [organizationSchema(), website, webpage]
  if (page.path === '/about') graph.push(softwareSchema(), faqSchema())
  if (page.path !== '/about') {
    graph.push({
      '@type': 'BreadcrumbList',
      itemListElement: [
        { '@type': 'ListItem', position: 1, name: SITE_NAME, item: `${SITE_URL}/about` },
        { '@type': 'ListItem', position: 2, name: page.title.split(' | ')[0], item: url },
      ],
    })
  }
  return { '@context': 'https://schema.org', '@graph': graph }
}
