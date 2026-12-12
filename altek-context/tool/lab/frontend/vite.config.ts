import { fileURLToPath, URL } from "node:url";
import tailwindcss from "@tailwindcss/vite";
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";
import pkg from "@altek/ui/package.json" with { type: "json" };

// The four consumer steps of standards/ui-kit-consumption.md. Step 1 is here: the kit stays out of
// the optimizer, its dependencies are named into it.
export default defineConfig({
  plugins: [react(), tailwindcss()],
  resolve: { alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) } },
  optimizeDeps: {
    exclude: ["@altek/ui"],
    include: Object.keys(pkg.dependencies ?? {}),
  },
  server: { port: 3199, strictPort: true },
  preview: { port: 3199, strictPort: true },
});
