#!/usr/bin/env node
// Mirrors link check.
// Local (default): every relative src/href in docs/index.html exists under
// docs/, and no root-absolute asset paths (they break mirror URLs).
// --live [config]: also fetch every URL in examples/mirrors.json (or the
// given config) and require HTTP 200. A mirror whose Pages is not enabled
// yet will 404 here — that is the signal to flip Settings -> Pages.
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";

const htmlPath = process.argv.find((a) => a.endsWith(".html")) ?? "docs/index.html";
const docsDir = htmlPath.replace(/\/index\.html$/, "");
const html = readFileSync(htmlPath, "utf8");
let bad = 0;

for (const [, ref] of html.matchAll(/(?:src|href)="(\.\/[^"#]+)"/g)) {
  if (!existsSync(join(docsDir, ref))) {
    console.error(`missing local: ${ref}`);
    bad++;
  }
}
if (/(?:src|href)="\/(assets|src)\//.test(html)) {
  console.error("root-absolute asset path breaks mirror URLs; use relative base './'");
  bad++;
}

if (process.argv.includes("--live")) {
  const cfgPath =
    process.argv.find((a) => a.endsWith(".json")) ?? "examples/mirrors.json";
  const cfg = JSON.parse(readFileSync(cfgPath, "utf8"));
  const sites = [cfg.canonical, ...(cfg.mirrors ?? [])].filter(Boolean);
  for (const s of sites) {
    const r = await fetch(s.url, { redirect: "follow" }).catch((e) => ({
      status: String(e),
    }));
    console.log(`${r.status} ${s.url} (${s.repo})`);
    if (r.status !== 200) bad++;
  }
}

if (bad) process.exit(1);
console.log("links ok");
