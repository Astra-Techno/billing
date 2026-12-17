<script setup>
// Shared frame for the website's small text pages: contact, privacy and terms.
defineProps({ title: { type: String, required: true }, lede: { type: String, default: '' } })
const year = new Date().getFullYear()
</script>

<template>
  <div class="min-h-screen bg-white text-gray-900">
    <header class="border-b border-gray-200">
      <div class="max-w-4xl mx-auto h-[68px] px-4 sm:px-6 flex items-center gap-4">
        <a href="/about" class="flex items-center gap-3 font-black text-gray-950" aria-label="AI Billing home">
          <img src="/logo.png" alt="AI Billing" class="w-10 h-10 rounded-xl object-cover" />
          <span>AI Billing</span>
        </a>
        <nav class="ml-auto flex items-center gap-3 text-sm font-bold" aria-label="Website">
          <a href="/help" class="hidden sm:inline-flex px-3 py-2 text-gray-600 hover:text-primary-600">Help guides</a>
          <a href="/login" class="inline-flex px-3 py-2 text-gray-700 hover:text-primary-600">Login</a>
          <a href="/register" class="inline-flex rounded-xl bg-gray-950 px-4 py-2.5 text-white hover:bg-primary-700">Try free</a>
        </nav>
      </div>
    </header>

    <main class="max-w-3xl mx-auto px-4 sm:px-6 py-12 sm:py-16">
      <h1 class="text-3xl sm:text-4xl font-black tracking-tight text-gray-950">{{ title }}</h1>
      <p v-if="lede" class="mt-4 text-lg text-gray-600">{{ lede }}</p>
      <div class="info-body mt-10">
        <slot />
      </div>
    </main>

    <footer class="border-t border-gray-200 bg-gray-50">
      <div class="max-w-4xl mx-auto px-4 sm:px-6 py-8 flex flex-wrap gap-x-6 gap-y-2 text-sm text-gray-600">
        <span>© {{ year }} AI Billing</span>
        <a href="/about" class="hover:text-primary-600">Home</a>
        <a href="/help" class="hover:text-primary-600">Help guides</a>
        <a href="/contact" class="hover:text-primary-600">Contact</a>
        <a href="/privacy" class="hover:text-primary-600">Privacy policy</a>
        <a href="/terms" class="hover:text-primary-600">Terms of use</a>
      </div>
    </footer>
  </div>
</template>

<style scoped>
.info-body :deep(h2) { font-size: 1.25rem; font-weight: 800; color: #111827; margin: 2.25rem 0 0.75rem; }
.info-body :deep(p) { color: #374151; line-height: 1.75; margin: 0 0 1rem; }
.info-body :deep(ul) { list-style: disc; padding-left: 1.25rem; margin: 0 0 1rem; color: #374151; line-height: 1.75; }
.info-body :deep(a) { color: #1557e8; font-weight: 600; }
</style>
