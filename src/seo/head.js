import { SITE_URL, OG_IMAGE, pageByName } from './site'

function setMeta(attr, key, content) {
  let el = document.head.querySelector(`meta[${attr}="${key}"]`)
  if (!el) {
    el = document.createElement('meta')
    el.setAttribute(attr, key)
    document.head.appendChild(el)
  }
  el.setAttribute('content', content)
}

function setCanonical(href) {
  let el = document.head.querySelector('link[rel="canonical"]')
  if (!href) { el?.remove(); return }
  if (!el) {
    el = document.createElement('link')
    el.setAttribute('rel', 'canonical')
    document.head.appendChild(el)
  }
  el.setAttribute('href', href)
}

// Public pages get their own title, description and canonical link. Every
// other screen (login, the app itself) is marked noindex, so a search engine
// that renders it doesn't list it.
export function applyHead(route) {
  if (typeof document === 'undefined') return
  const page = pageByName(route.name)
  // A shop's public business card belongs to that shop: leave it indexable,
  // with no canonical pointing at our home page.
  if (route.name === 'ShopCard') {
    setMeta('name', 'robots', 'index, follow')
    setCanonical(null)
    return
  }
  if (!page) {
    setMeta('name', 'robots', 'noindex, follow')
    setCanonical(null)
    return
  }
  const url = `${SITE_URL}${page.path}`
  document.title = page.title
  setMeta('name', 'robots', 'index, follow, max-image-preview:large, max-snippet:-1, max-video-preview:-1')
  setMeta('name', 'description', page.description)
  setMeta('property', 'og:title', page.title)
  setMeta('property', 'og:description', page.description)
  setMeta('property', 'og:url', url)
  setMeta('property', 'og:image', OG_IMAGE)
  setMeta('name', 'twitter:title', page.title)
  setMeta('name', 'twitter:description', page.description)
  setCanonical(url)
}
