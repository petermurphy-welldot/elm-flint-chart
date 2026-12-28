import { defineConfig } from "vite";
import elm from "vite-plugin-elm";

export default defineConfig({
  root: import.meta.dirname,
  plugins: [elm()],
  server: { port: 5173, strictPort: true },
});
