# A3UE candidate package preflight

Run the read-only structural preflight after a clean HEMTT build has been copied to a fresh directory under the repository-root `dist/`:

```powershell
node tools/verify-a3ue-candidate.js dist/a3ue-extender-candidate-<build-id>
```

The directory must contain exactly these four files under `addons/`: `wa_a3ue_ai.pbo`, `wa_a3ue_air.pbo`, `wa_a3ue_fires.pbo`, and `wa_a3ue_integration.pbo`. Each must be newer than the latest source file in the four addon trees and no older than 24 hours when checked.

The tool prints a JSON report with repository-relative paths, byte sizes, SHA-256 values, internal SHA-1 results, prefixes, entry names, and missing requirements. It reads bytes only. It does not unpack, derapify, rapify, install, or modify the candidate. A passing report establishes package structure and byte integrity only; Arma config loading, CfgFunctions resolution, dependency compatibility, and gameplay still require engine verification.
