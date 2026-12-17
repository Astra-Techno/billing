// Server-side entry used only by scripts/prerender.mjs at build time. It renders
// the public website pages to HTML so search engines and AI crawlers that
// don't run JavaScript can read them. The browser app never loads this file.
import { createSSRApp, h } from 'vue'
import { createPinia } from 'pinia'
import { createRouter, createMemoryHistory, RouterView } from 'vue-router'
import { renderToString } from 'vue/server-renderer'
import PublicHome from './views/public/PublicHome.vue'
import Help from './views/help/Help.vue'
import Contact from './views/public/Contact.vue'
import Privacy from './views/public/Privacy.vue'
import Terms from './views/public/Terms.vue'

export { PUBLIC_PAGES, structuredData, SITE_URL, OG_IMAGE } from './seo/site'

const components = { PublicHome, Help, Contact, Privacy, Terms }

export async function render(page) {
  const router = createRouter({
    history: createMemoryHistory(),
    routes: Object.entries(components).map(([name, component]) => ({
      path: name === page.name ? page.path : `/__${name}`, name, component,
    })),
  })
  const app = createSSRApp({ render: () => h(RouterView) })
  app.use(createPinia())
  app.use(router)
  await router.push(page.path)
  await router.isReady()
  return renderToString(app)
}
