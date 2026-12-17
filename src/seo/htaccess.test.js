import { describe, it, expect } from 'vitest'
import { readFileSync } from 'node:fs'
import { PUBLIC_PAGES, FAQS, structuredData, pageByName } from './site'

const htaccess = readFileSync(new URL('../../public/.htaccess', import.meta.url), 'utf8')
const routerSource = readFileSync(new URL('../router/index.js', import.meta.url), 'utf8')

const appRule = htaccess.match(/RewriteRule \^\(([^)]*)\)\(\/\.\*\)\?\$ index\.html/)
const allowed = new Set(appRule[1].split('|'))
const prerenderRule = htaccess.match(/RewriteRule \^\(([^)]*)\)\/\?\$ prerender\/\$1\.html/)

describe('server rules', () => {
  it('send every app route to the app, so no screen turns into a 404 on reload', () => {
    const firstSegments = [...routerSource.matchAll(/path:\s*'([^']*)'/g)]
      .map(([, p]) => p.replace(/^\//, '').split('/')[0])
      .filter(segment => !segment.startsWith(':'))
    const missing = [...new Set(firstSegments)].filter(segment => !allowed.has(segment))
    expect(missing).toEqual([])
  })

  it('serve a pre-rendered file for every public page', () => {
    const served = prerenderRule[1].split('|').sort()
    expect(served).toEqual(PUBLIC_PAGES.map(page => page.path.slice(1)).sort())
  })

  it('give every public page a router route', () => {
    for (const page of PUBLIC_PAGES) expect(routerSource).toContain(`path: '${page.path}', name: '${page.name}'`)
  })
})

describe('structured data', () => {
  it('puts every home page question in the FAQ markup', () => {
    const graph = structuredData(pageByName('PublicHome'))['@graph']
    const faq = graph.find(node => node['@type'] === 'FAQPage')
    expect(faq.mainEntity.map(q => q.name)).toEqual(FAQS.map(f => f.q))
  })

  it('lists Android for the app and gives other pages breadcrumbs', () => {
    const home = structuredData(pageByName('PublicHome'))['@graph']
    expect(home.find(node => node['@type'] === 'SoftwareApplication').operatingSystem).toContain('Android')
    const help = structuredData(pageByName('Help'))['@graph']
    expect(help.some(node => node['@type'] === 'BreadcrumbList')).toBe(true)
    expect(help.some(node => node['@type'] === 'FAQPage')).toBe(false)
  })

  it('keeps titles and descriptions within search result length', () => {
    for (const page of PUBLIC_PAGES) {
      expect(page.title.length).toBeLessThanOrEqual(60)
      expect(page.description.length).toBeLessThanOrEqual(160)
    }
  })
})
