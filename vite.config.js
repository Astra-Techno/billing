import { defineConfig } from 'vite'
import vue from '@vitejs/plugin-vue'

// https://vite.dev/config/
export default defineConfig({
  plugins: [vue()],
  build: {
    outDir: 'public_html',
    // scripts/prerender.mjs reads this to link each public page's CSS.
    manifest: true,
  },
  server: {
    proxy: {
      '/billing/api': {
        target: 'http://localhost',
        changeOrigin: true,
      },
    },
  },
  preview: {
    proxy: {
      '/billing/api': {
        target: 'http://localhost',
        changeOrigin: true,
      },
    },
  },
  test: {
    environment: 'node',
    include: ['src/**/*.test.js'],
  },
})
