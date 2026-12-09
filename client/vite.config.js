import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// /api calls go to the Express server, so the browser only talks to one address.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: { '/api': 'http://localhost:3001' },
  },
});
