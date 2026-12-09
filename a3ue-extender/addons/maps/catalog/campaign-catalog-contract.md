# Antistasi Ultimate v12.0.3 campaign catalog

`antistasi-ultimate-v12.0.3-campaign.json` is a static source catalog parsed from the clean `v12.0.3` checkout at commit `ac1d1a2a449dcd8f09ebc43515f10c0ade22bd90`. It does not report runtime mod availability, localized display strings, or live mission parameter registration.

## Faction template contract

The catalog contains **324** concrete source records grouped by effective `side`: `Occ` 122, `Inv` 79, `Reb` 58, `Riv` 36, and `Civ` 29. Each record keeps the config class key, immediate parent, resolved inheritance chain, source location/hash, and effective `name`, `file`, `side`, `requiredAddons`, `maps`, `climate`, `forceDLC`, and `equipFlags`. Each field points to the class that supplied it. An absent field remains `null` with a `not-defined-in-resolved-source-chain` status; no default map/climate is invented.

The earlier estimate of 209 did not match the runtime reader's config-class collection. `fn_setupFactionsTab.sqf` iterates `true configClasses (A3A_SETUP_CONFIGFILE >> "A3A" >> "Templates")`, skips classes only when inherited `side` is empty, and groups the rest by side. The source inventory resolves to 56 records declared in root `Templates.hpp`, 205 included-header records with a direct side, and 63 included-header records whose side is inherited: 56 + 205 + 63 = 324. The extra 119 versus 205 are the 56 root declarations and 63 inherited-side variants. All 324 have an effective `file`; this count is source-only, not a claim that every record is available in a running game.

Every faction has `availability.state = "source-only"` and runtime eligibility marked unverified. Before a server-side selector can offer a faction, its effective `requiredAddons[]` must pass the source rule using server `A3A_setup_loadedPatches`. The catalog does not evaluate the current server's loaded patch set.

## Campaign parameter contract

The comment-stripped AST contains **154** actual classes with `values[]`: 16 spacer classes and 138 non-spacer declarations. Of the latter, 135 have source-known selector keys/types, aligned values/texts, and defaults that belong to their values; three are explicitly blocked from selector use.

Raw text search returns 157 `values[]` occurrences and 17 empty `values[]` arrays. It includes three comment-only examples, leaving 154 actual class declarations and 16 actual spacers:

1. `ParamClass` at `Params.hpp:11` — explanatory schema example.
2. `Spacer102` at `Params.hpp:66` — illustrative spacer, not a declared runtime class.
3. `aReallyCoolParam` at `Params.hpp:74` — illustrative example parameter.

The five declarations omitted by the initial narrow parser are accounted for as follows: the three documentation examples above are not runtime classes; the two actual macro-named parameter classes are now parsed and preserved under their raw keys `EGVAR(ultimate,allowLockpickKits)` and `EGVAR(ultimate,lockpickKitBreakChance)`. Their values, texts, defaults, type, locks, difficulty, and source lines are recorded, but the selector keys are blocked because this source-only parser does not expand the external `EGVAR` preprocessor macro. `A3A_flagGarageBlock` is also blocked because its source class has no effective `type`; its nearby source comment says it is deliberately not categorized for the setup GUI.

Spacer records remain in `campaignParams` for audit provenance with `kind = "spacer"` and `selectorStatus = "excluded-spacer"`; a consumer must not present them as choices. `values`, `texts`, defaults, locks, dependency entries, and difficulty classes are preserved from the source AST. `$STR_*` tokens remain literal source tokens; localized text is not synthesized. Difficulty sub-classes such as `small : solo` preserve their parent references.

## Provenance and limits

The catalog records SHA-256 and byte length for the root template header, all 30 included template headers, `core/Params.hpp`, `fn_setupFactionsTab.sqf`, and `fn_setupMonitor.sqf`. Template inheritance is resolved within the included `A3A >> Templates` collection; parameter inheritance is resolved within `Params`. The catalog blocks unresolved template inheritance and malformed/unknown parameter selectors rather than guessing.

Runtime faction eligibility still requires the server's `A3A_setup_loadedPatches` and every effective `requiredAddons[]` entry to pass. Parameter values are source enum/default metadata only; actual loaded patch compatibility, mission parameter registration, active modline, localization, and engine behavior require runtime proof.
