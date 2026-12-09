'use strict';
// Captures the exact start parameters and mod list of a real game session (from its RPT) for the launcher.
// Usage: node tools/make-southern-cross-launch.js [path-to-rpt]   (default: the newest RPT that ran the mission)
const fs = require('node:fs'), path = require('node:path');
const dir = path.join(process.env.LOCALAPPDATA, 'Arma 3');
let rpt = process.argv[2];
if (!rpt) {
  const all = fs.readdirSync(dir).filter(f => /\.rpt$/i.test(f)).map(f => path.join(dir, f)).sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
  rpt = all.find(f => fs.readFileSync(f, 'utf8').includes('Mission file: Australia_CivilWar_2035')) || all[0];
}
const text = fs.readFileSync(rpt, 'utf8').split(/\r?\n/);
const line = text.find(l => l.startsWith('== "') && l.includes('.exe"') && l.includes('-mod='));
if (!line) throw Error('No command line with -mod= in ' + rpt);
const args = line.replace(/^== "[^"]+"\s*/, '').replace(/"?-mod=[^"]*"?/, '').split(/\s+/).filter(Boolean);
// The command line in the RPT is cut off after ~4 KB, so the complete list comes from the "List of mods" table.
const start = text.findIndex(l => l.includes('List of mods'));
if (start < 0) throw Error('No mod table in ' + rpt);
const mods = [];
for (let i = start + 1; i < text.length && i < start + 400; i++) {
  const cols = text[i].split('|').map(c => c.trim());
  if (cols.length < 7) { if (mods.length && /={20,}/.test(text[i])) break; continue; }
  const folder = cols[cols.length - 1];
  if (/\\@[^\\]+$/.test(folder)) mods.push(folder);        // real mod folders only, not the game's own DLC folders
}
mods.reverse();                                            // the table lists mods in reverse load order
// profile/name/connection arguments belong to the session, not to the launcher
const other = args.filter(a => !/^-(mod|par|name|profiles|connect|port|password|init|mission|servermod)=/i.test(a));
const out = path.resolve(__dirname, '..', 'launch'); fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(path.join(out, 'southern-cross-mods.txt'), mods.join('\r\n') + '\r\n');
fs.writeFileSync(path.join(out, 'southern-cross-args.txt'), other.join('\r\n') + '\r\n');
console.log(JSON.stringify({ rpt: path.basename(rpt), args: other, mods: mods.length, missing: mods.filter(m => !fs.existsSync(m)), local: mods.filter(m => /NeroAI|BlackFox/i.test(m)) }, null, 1));
