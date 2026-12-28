import { defineConfig } from "vite";
import elm from "vite-plugin-elm";

export default defineConfig({
  root: import.meta.dirname,
  plugins: [elm()],
  server: { port: 8093, strictPort: true, fs: { allow: [".."] } },
});
