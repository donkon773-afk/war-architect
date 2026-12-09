# Antistasi post-session evidence bundle

`tools/antistasi-evidence-bundle.js` creates a small JSON index for logs from an already completed, isolated test session. It is a read-only collector: it never launches or monitors Arma, edits a manifest, copies log contents, or changes game/mod/save files.

The collector requires a valid session-manifest containing an extender build ID, version, SHA-256, and an exact `logPath` for each selected server/client/headless-client log. The operator must also provide an explicit UTC session end time. Bridge logs may be selected under the `bridge` role. The collector hashes only regular, non-empty `.rpt`, `.log`, or `.txt` files; it rejects symbolic links, duplicate roles, role/path mismatches, and files that change while being read. At most eight logs can be selected.

Output contains the session-manifest ID/revision and canonical JSON fingerprint, extender build identity, each log's role/size/mtime/SHA-256, and `contentIncluded: false`. It records no absolute paths or filenames and copies no log text, so API keys or account tokens in the source log are not included in the bundle. The hashes identify the bytes read; they do not prove that metadata-only manifest fields are truthful or that the game ran successfully.

Example (after the session has ended):

```powershell
node tools/antistasi-evidence-bundle.js `
  .\session-manifest.json `
  2026-10-28T20:15:00Z `
  "server=C:\ArmaTest\server.RPT" `
  "client=C:\ArmaTest\client.RPT" `
  "bridge=C:\ArmaTest\bridge.log" > .\evidence-bundle.json
```

Before distributing the bundle, keep the source logs in the restricted test evidence location. The JSON bundle itself contains only hashes and non-path metadata.
