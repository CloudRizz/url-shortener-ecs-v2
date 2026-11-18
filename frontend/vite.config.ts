import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [react()],

  server: {
    proxy: {
      // Forward frontend shortening requests to FastAPI.
      // The browser stays on localhost:5173.
      '/shorten': {
        target: 'http://localhost:8080',
        changeOrigin: true,
      },
    },
  },
})
