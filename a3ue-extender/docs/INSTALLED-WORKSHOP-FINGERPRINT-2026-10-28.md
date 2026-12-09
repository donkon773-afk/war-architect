# Antistasi Ultimate installed Workshop fingerprint

**Captured:** 2026-10-28  
**Workshop item:** `3020755032`  
**Installed path:** `H:\SteamLibrary\steamapps\workshop\content\107410\3020755032`  
**Reference checkout:** tag `v12.0.3`, commit `ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90` at `C:\Users\Admin\AppData\Local\Temp\AW_A3AU_v12.0.3`.

**Arma 3 client:** `2.22.0.154089`, `arma3_x64.exe` SHA-256 `3046AD023CFFAFDF48E1ACFF4898CA0463295287EFA3635665860C4A9683B8BC`.  
**Arma 3 dedicated server:** `2.22.0.154089`, `arma3server_x64.exe` SHA-256 `CAF71796D975E1E4411BF083D0F236E77C6E5726834B7321DBC0592478F5D82D`.

This is a local compatibility fingerprint, not a claim that every installed PBO was compared to source or that the addon loads in Arma. The Steam Workshop tree was only read. No PBO was changed, repacked, or installed by this project.

## Installed addon PBO SHA-256

| PBO | Bytes | SHA-256 |
|---|---:|---|
| `config_fixes.pbo` | 517339 | `033E33203C187BC7168425ACE3AED3BD1361A3152A6DACF531FDC1ABFC7A4068` |
| `core.pbo` | 85153810 | `9CE1A2ED0978E0E1A8E523372F88B491CCEA219CF68A6C2C8EF433BA88F5A9FF` |
| `events.pbo` | 13564 | `2B59B188B917D091B55659191128639B685BB74FE647E0E30D25ACDEB54A684B` |
| `garage.pbo` | 460744 | `484C720DA29EC14FF5F913E19D60289C224D48E1D9EF239667C346C731D4A036` |
| `gui.pbo` | 1919481 | `A878E322721FE422D61315430DC971F5E9CC191A372E7A0699663949C4082316` |
| `hals.pbo` | 1177123 | `59BB8855257B7831643D2D5FA860665B6232E5919B36D3C75E86CA998960639A` |
| `jeroen_arsenal.pbo` | 255989 | `E742E2EA38EC3CC0EA09C1AD0207C3D754AC7CAFBCB135AB9DC4F7DC6829A06E` |
| `logistics.pbo` | 430538 | `222F8B1CBD774A8A9A950B5E803BE80CD5B3FA1D97C5FD78E0F44851CA9925EC` |
| `main_menu.pbo` | 51190328 | `18227EC49D363FB770C5FE2F5291748A8FE65D976D946F3B2842633E18B4D7DF` |
| `maps.pbo` | 140084272 | `D1235C73181E5BBC194C205CEDD667B1191FE46C4A63DB9BF1B1BADE2BC0BF57` |
| `patcom.pbo` | 22798047 | `E170CFD35C752EF9771FDCD667BCB2342C0B8AF819E7323DB4DBB1B1EA08BF07` |
| `scrt.pbo` | 2618157 | `038229108A958341D8412F38C659659462CB6F288481E48ACCFD7D66D33DC642` |
| `ultimate.pbo` | 21765138 | `6BD284F759658589A5ECDB66D5ACCC47004F389CBBD998D8BA86D564F56940CA` |
| `zeus.pbo` | 171097 | `D6631CD80C95C03BE32C1363A0D69FFD157757A0C637B9E10E639A189E1BE509` |

`meta.cpp` SHA-256: `54F0D57A2FE17C56B910371B5435F7E03AD7F90B9A7B648AFD0221C9FD0F4912`  
`mod.cpp` SHA-256: `9ECA06EA792ACE1E7D4BD434AF3ABB3E65CFA15068149E7B206E880004B1F4B7`

## Source entries compared to v12.0.3

For `core.pbo`, the comparison covered `config.cpp`, `CfgFunctions.hpp`, `functions/CREATE/fn_AIVEHinit.sqf`, `functions/init/fn_initServer.sqf`, `functions/Supports/fn_initSupports.sqf`, `fn_SUP_cruiseMissile.sqf`, and `fn_SUP_cruiseMissileRoutine.sqf`.

For `events.pbo`, it covered `config.cpp`, `CfgFunctions.hpp`, `Events.hpp`, `fn_addEventListener.sqf`, `fn_triggerEvent.sqf`, and `fn_validateEventArguments.sqf`.

For `ultimate.pbo`, it covered `config.cpp` and `CfgFunctions.hpp`.

All listed entries matched the clean `v12.0.3` source checkout, except that the installed PBO `config.cpp` contains an additional packaging line `#include "BIS_AddonInfo.hpp"`; comparisons matched after removing that one line. That earlier comparison covered only selected entries; the full-payload comparison update below supersedes its scope.

## Verification boundary

- Confirmed: installed folder identity (`publishedid = 3020755032`), all 14 PBO hashes, Arma client/server executable versions and hashes, exact reference tag/commit, and the full source-payload comparison described below.
- Not confirmed: Workshop signature trust, active Arma mod-line selection, Arma config loading, server/client/HC locality, or gameplay behavior. Source payload comparison has the two explicit exceptions above.
- Next gate: build the separate extender candidate and load it only in an isolated, fresh test campaign after source and package checks pass.

## Full source-payload comparison update (2026-10-28)

All 14 installed PBOs were unpacked with HEMTT 1.23.1 (`utils pbo unpack --derap`) to a fresh temporary directory and compared against the corresponding module directories in the clean v12.0.3 checkout. Across source paths other than each module root `config.cpp`, 3,336 paths were comparable: 3,335 matched byte-for-byte and one nested config differed; one source-only developer asset was absent from the installed package. Every module `config.cpp` (14/14) matched after normalizing the packaging-only `#include "BIS_AddonInfo.hpp"` line where present.

The one differing non-config path is `config_fixes/3CBF/config.cpp`, which differs only by that packaging include. The absent source-only path is `main_menu/data/buttons/Main_Menu_Buttons.psd`, a Photoshop source asset. No mismatch was found in the compared SQF, HPP, XML or other source payload files. Extracted comparison artifacts are stored under `%TEMP%\wa-a3ue-source-compare-78ec325a7f1d4c839a6a5de7a23b1d78`.

This confirms source payload correspondence for the available checkout with the exclusions above. It does not prove Workshop signature trust, active mod-line selection, config loading, server/client/HC locality or gameplay behavior.