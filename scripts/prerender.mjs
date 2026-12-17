// Runs after `vite build` (see the build script in package.json). Writes each
// public website page as complete HTML into public_html/prerender/, with its
// own title, description, canonical link and structured data, and rewrites
// public_html/sitemap.xml. public_html/.htaccess serves these files for
// /about, /help, /contact, /privacy and /terms; the Vue app then takes over
// in the browser exactly as before.
import { build } from 'vite'
import { readFile, writeFile, mkdir, rm } from 'node:fs/promises'
import { fileURLToPath, pathToFileURL } from 'node:url'
import path from 'node:path'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const outDir = path.join(root, 'public_html')
const ssrDir = path.join(root, 'node_modules', '.prerender')

const escapeHtml = s => String(s).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/>/g, '&gt;')

// 1. Build the server-side render bundle.
await rm(ssrDir, { recursive: true, force: true })
await build({
  root,
  logLevel: 'warn',
  configFile: path.join(root, 'vite.config.js'),
  build: { ssr: 'src/entry-prerender.js', outDir: ssrDir, emptyOutDir: true, manifest: false, ssrManifest: false },
})

// 2. The components read browser storage when they start; give them an empty one.
const memoryStorage = () => { const m = new Map(); return { getItem: k => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: k => m.delete(k), clear: () => m.clear() } }
globalThis.window ??= globalThis
globalThis.localStorage ??= memoryStorage()
globalThis.sessionStorage ??= memoryStorage()

const ssr = await import(pathToFileURL(path.join(ssrDir, 'entry-prerender.js')).href)
const { PUBLIC_PAGES, structuredData, SITE_URL, OG_IMAGE, render } = ssr

// 3. The client build's manifest says which CSS each page's code needs, so the
//    page is styled before any JavaScript runs.
const manifest = JSON.parse(await readFile(path.join(outDir, '.vite', 'manifest.json'), 'utf8'))
const sourceFor = { PublicHome: 'src/views/public/PublicHome.vue', Help: 'src/views/help/Help.vue', Contact: 'src/views/public/Contact.vue', Privacy: 'src/views/public/Privacy.vue', Terms: 'src/views/public/Terms.vue' }
function cssFor(entryKey, seen = new Set()) {
  const entry = manifest[entryKey]
  if (!entry || seen.has(entryKey)) return []
  seen.add(entryKey)
  return [...(entry.css || []), ...(entry.imports || []).flatMap(key => cssFor(key, seen))]
}

const shell = await readFile(path.join(outDir, 'index.html'), 'utf8')
if (!shell.includes('<div id="app"></div>')) throw new Error('public_html/index.html has no empty <div id="app"></div> to fill.')

function pageHtml(page, body) {
  const url = `${SITE_URL}${page.path}`
  const css = [...new Set(cssFor(sourceFor[page.name]))].filter(file => !shell.includes(`/${file}`)).map(file => `    <link rel="stylesheet" href="/${file}" />`).join('\n')
  const head = [
    `<title>${escapeHtml(page.title)}</title>`,
    `<meta name="description" content="${escapeHtml(page.description)}" />`,
    `<link rel="canonical" href="${url}" />`,
    `<meta property="og:title" content="${escapeHtml(page.title)}" />`,
    `<meta property="og:description" content="${escapeHtml(page.description)}" />`,
    `<meta property="og:url" content="${url}" />`,
    `<meta property="og:image" content="${OG_IMAGE}" />`,
    `<meta name="twitter:title" content="${escapeHtml(page.title)}" />`,
    `<meta name="twitter:description" content="${escapeHtml(page.description)}" />`,
    `<script type="application/ld+json">${JSON.stringify(structuredData(page)).replace(/</g, '\\u003c')}</script>`,
  ].map(line => `    ${line}`).join('\n')

  let html = shell
    // Tags each page sets for itself are taken out of the shared shell first.
    .replace(/\s*<title>[\s\S]*?<\/title>/, '')
    .replace(/\s*<meta name="description"[^>]*>/, '')
    .replace(/\s*<link rel="canonical"[^>]*>/, '')
    .replace(/\s*<meta property="og:(title|description|url|image)"[^>]*>/g, '')
    .replace(/\s*<meta name="twitter:(title|description)"[^>]*>/g, '')
    .replace(/\s*<script type="application\/ld\+json">[\s\S]*?<\/script>/, '')
    .replace(/<meta name="robots"[^>]*>/, '<meta name="robots" content="index, follow, max-image-preview:large, max-snippet:-1, max-video-preview:-1" />')
  html = html.replace('</head>', `${head}\n${css}\n  </head>`)
  return html.replace('<div id="app"></div>', `<div id="app" data-prerendered="${page.name}">${body}</div>`)
}

// 4. Render and write every public page.
const prerenderDir = path.join(outDir, 'prerender')
await rm(prerenderDir, { recursive: true, force: true })
await mkdir(prerenderDir, { recursive: true })
for (const page of PUBLIC_PAGES) {
  const body = await render(page)
  if (body.length < 500) throw new Error(`Prerendered ${page.path} is almost empty.`)
  const file = path.join(prerenderDir, `${page.path.slice(1)}.html`)
  await writeFile(file, pageHtml(page, body))
  console.log(`prerendered ${page.path} -> ${path.relative(root, file)} (${Math.round(body.length / 1024)} KB of HTML)`)
}

// 5. The sitemap lists every public page.
const today = new Date().toISOString().slice(0, 10)
const images = ['kirana-owner', 'textile-owner', 'hardware-owner']
const captions = { 'kirana-owner': 'GST billing software for an Indian kirana shop counter', 'textile-owner': 'Billing and inventory software for an Indian textile shop', 'hardware-owner': 'POS and stock software for an Indian hardware shop' }
const sitemap = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"
        xmlns:image="http://www.google.com/schemas/sitemap-image/1.1">
${PUBLIC_PAGES.map(page => `  <url>
    <loc>${SITE_URL}${page.path}</loc>
    <lastmod>${today}</lastmod>
    <changefreq>${page.changefreq}</changefreq>
    <priority>${page.priority}</priority>${page.path === '/about' ? images.map(name => `
    <image:image>
      <image:loc>${SITE_URL}/store-owners/${name}.jpg</image:loc>
      <image:caption>${captions[name]}</image:caption>
    </image:image>`).join('') : ''}
  </url>`).join('\n')}
</urlset>
`
await writeFile(path.join(outDir, 'sitemap.xml'), sitemap)
await rm(ssrDir, { recursive: true, force: true })
console.log(`sitemap.xml lists ${PUBLIC_PAGES.length} pages`)
