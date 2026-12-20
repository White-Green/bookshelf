import { svelte } from '@sveltejs/vite-plugin-svelte'
import { defineConfig } from 'vite'
import { demoApi } from './demo/api.ts'

export default defineConfig(({ mode }) => {
  const demo = mode === 'demo'
  const proxy = demo ? undefined : { '^/api(?:/|$)': 'http://127.0.0.1:8080' }
  return {
    plugins: [svelte(), demo && demoApi()],
    publicDir: demo ? 'demo/public' : false,
    server: { host: '127.0.0.1', port: 5173, strictPort: true, proxy },
    preview: { proxy },
  }
})
