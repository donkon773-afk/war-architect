"use strict";
/* 02.11.2026: embeds the redesign blocks into the control-centre pages, idempotently.
 *  motion-ui      <- control-center/motion-ui.css           after <!-- military-ui:end --> in every page
 *  simplify       <- control-center/simplify-workspace.js   before <!-- theme-sync:start --> in index.html
 *  vehicle-art    <- control-center/vehicle-art.js          end of index / setups / designer
 * Only these blocks are rewritten; military-ui, workspace-module and theme-sync stay as they are
 * (see docs/WAR_ARCHITECT_DESIGN_2026-10-31_RU.md: sync-workspace-ui.js must not run on index.html).
 * Usage: node tools/embed-redesign.js */
const fs = require("node:fs"), path = require("node:path");
const cc = path.join(__dirname, "..", "control-center");
const PAGES = ["index.html", "designer.html", "setups.html", "operations.html", "ground-operations.html", "campaign-operations.html", "awx.html", "antistasi.html"];
const src = f => fs.readFileSync(path.join(cc, f), "utf8");

function block(html, name, content, place) {
  const start = `<!-- ${name}:start -->`, end = `<!-- ${name}:end -->`;
  const body = `${start}\n${content}\n${end}`;
  const a = html.indexOf(start), b = html.indexOf(end);
  if (a >= 0 && b > a) return html.slice(0, a) + body + html.slice(b + end.length);
  return place(html, body);
}
const after = marker => (html, body) => { const i = html.indexOf(marker); if (i < 0) throw Error("нет метки " + marker); return html.slice(0, i + marker.length) + "\n" + body + html.slice(i + marker.length); };
const before = marker => (html, body) => { const i = html.indexOf(marker); if (i < 0) throw Error("нет метки " + marker); return html.slice(0, i) + body + "\n" + html.slice(i); };
const atEnd = (html, body) => { const i = html.lastIndexOf("</body>"); return i < 0 ? html + "\n" + body + "\n" : html.slice(0, i) + body + "\n" + html.slice(i); };

const motion = `<style>\n${src("motion-ui.css")}</style>`;
for (const page of PAGES) {
  let html = src(page);
  html = block(html, "motion-ui", motion, after("<!-- military-ui:end -->"));
  if (page === "index.html") html = block(html, "simplify", `<script>\n${src("simplify-workspace.js")}</script>`, before("<!-- theme-sync:start -->"));
  if (["index.html", "setups.html", "designer.html"].includes(page)) html = block(html, "vehicle-art", `<script>\n${src("vehicle-art.js")}</script>`, atEnd);
  fs.writeFileSync(path.join(cc, page), html);
  console.log("обновлено:", page);
}
