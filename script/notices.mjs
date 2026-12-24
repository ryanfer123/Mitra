// Include dependency license texts alongside the separately bundled runtime and renderer notices.
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";

const seen = new Set();
for (const dir of ["helper", "panel"]) {
  const lock = JSON.parse(readFileSync(join(dir, "package-lock.json"), "utf8"));
  for (const [path, info] of Object.entries(lock.packages)) {
    const folder = join(dir, path);
    if (!path || info.dev || !existsSync(folder)) continue;
    const name = path.split("node_modules/").pop() + "@" + info.version;
    if (seen.has(name)) continue;
    seen.add(name);
    console.log("\n" + name, info.license || "");
    for (const file of readdirSync(folder).sort()) {
      if (/^(licen[sc]e|copying|notice)(\.[a-z]+)?$/i.test(file)) {
        console.log(readFileSync(join(folder, file), "utf8"));
      }
    }
  }
}
