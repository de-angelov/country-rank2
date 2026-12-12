import { reactRouter } from "@react-router/dev/vite";
import tailwindcss from "@tailwindcss/vite";
import tsconfigPaths from "vite-tsconfig-paths";
import { defineConfig } from "vitest/config";
import { funkscriptPlugin } from "funkscript/vite";

export default defineConfig(({ mode }) => ({
  test: { include: ["tests/**/*.test.{fun,funx}"], fileParallelism: false },
  esbuild: {
    include: /\.[jt]sx?$|\.funx?$/,
    loader: "tsx",
  },
  plugins: [
    funkscriptPlugin(mode === "production" || mode === "test" ? {} : { types: {} }),
    {
      name: "reject-server-modules-in-client",
      apply: "build",
      generateBundle(_options, bundle) {
        if (this.environment.name !== "client") return;
        for (const output of Object.values(bundle)) {
          if (output.type !== "chunk") continue;
          const serverModules = Object.keys(output.modules).filter((id) =>
            /\.server\.(?:[cm]?[jt]sx?|funx?)(?:\?|$)/.test(id),
          );
          if (serverModules.length) {
            this.error(`Server modules in client chunk ${output.fileName}: ${serverModules.join(", ")}`);
          }
        }
      },
    },
    tailwindcss(),
    reactRouter(),
    tsconfigPaths(),
  ],
}));
