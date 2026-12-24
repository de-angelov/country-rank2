// Generate .funkscript/types type views for `funkscript tsc` and editors.
// The Vite plugin skips this during production builds, so run it explicitly
// before type-checking.
import console from "node:console";
import process from "node:process";
import { TypeView } from "../node_modules/funkscript/dist/plugins/type-view.js";

const typeView = new TypeView(process.cwd(), {
  include: ["app"],
  outDir: ".funkscript/types",
});

await typeView.generate();
console.log("Generated .funkscript/types");
