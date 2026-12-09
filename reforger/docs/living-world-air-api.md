# Physical civilians and air events

Implementation: `addon/Scripts/Game/AW2038/AW_LivingWorld.c` and `AW_AirEvents.c`.
Status on 2026-11-15: native Arland acceptance passed: 12 physical civilians, measured walking of 14.16 m, nearest-dialogue routing to a real civilian, and a piloted helicopter moving 75.05 m horizontally in ten seconds at about 159 m AGL. Native world write/restart/read also passed. See WORLD_UPDATE_2026-11-15_RU.md for evidence and limits; weapon engagement was not measured by that short flight test.

## Integration contract

After world load/restore and `AW_OperationRuntime.IsReady()`:

```cpp
AW_LivingWorld.Start(mapId);
AW_AirEvents.Start(mapId);
```

Update `AW_AirEvents.s_Instance.SetAwareness(campaignView.awareness)` when the authoritative campaign view changes. Before saving, call `AW_LivingWorld.s_Instance.WriteState(snapshot)` and set `snapshot.airNextSeconds = AW_AirEvents.s_Instance.GetNextSeconds()`. Both read initial state from `AW_WorldStore.initial`. Stop both runtimes before disposing the world store or switching worlds.

`AW_WorldTracked.virtualized` distinguishes a living resident streamed out of the world from a dead/missing entity. `WorldStore.Save` must retain `record.alive` when `virtualized` is true. LivingWorld tracks all 18 roster records, including residents never instantiated in the current session. A dead record remains a tombstone and is not respawned. Restoration accepts only authored stable IDs with their original allowlisted prefab and positions within 600 m of home.

The two modules run only in a master, non-client world with at most one player. This is a single-player campaign contract, not tested multiplayer persistence.

## Civilian API

| Method | Use |
|---|---|
| `FindNearbyCivilian(player, maxDistance=7)` | Nearest living actor for the ordinary conversation UI |
| `GetCivilianTownId(entity)` | Stable town key for dialogue context and reputation |
| `HoldForConversation(entity, seconds=30)` | Pause the current walking waypoint for 5–120 seconds |
| `GetTownReputation(id)` / `SetTownReputation(id, value)` | Clamp reputation to -100…100; campaign integrator must synchronize its accepted reputation changes |
| `WriteState(snapshot)` | Copy reputation and reporting cooldowns into the world snapshot |
| `GetRosterSnapshot(out records)` | Read-only references to the current 18 resident records |
| `GetOwnedEntities(out entities)` | Instantiated actors, groups and their current walking waypoints |
| `GetStatus()` | Short Russian interface status |

There are six unarmed vanilla CIV characters per zone, maximum 18. A zone activates inside 1 km. Actors are removed only when both their actual position and home are more than 1.5 km away. Each actor has its own small AI group and a native Move waypoint with the verified WALK speed setting. Update period is five seconds; destinations change every 35–85 seconds. Dry/collision placement is tested for each spawn and destination. Nearby corpses remain physical. No civilian death is automatically attributed to the player.

The anchors come from `tools/asset-worlds.json`. They are authored zone centers, not six tested pavement positions. On Arland and Kolguyev some anchors are scenario slots at military/industrial sites: these residents represent displaced local workers and refugees, not a claim that those slots are named civilian towns. Full map population and hand-authored street routes remain future content work.

| Map | Town roster key | Anchor |
|---|---|---|
| Everon | west_port / central_market / east_garrison | Lamentin / Villeneuf / LeMoule |
| Arland | west_quay / airfield_homes / inland_farms | Harbor / Airfield_Farm / FiringRange |
| Kolguyev | west_workers / ridge_village / east_industry | HQ_W / HQ_SW / Airfield_Tasks |
| Takistan | west_crossing / central_valley / east_compound | Chinari / Mulladost / Gospandi |

After 180 seconds in a hostile zone (reputation ≤ -20), a living resident within 90 m can report an approximate position, with a 35% roll and ten-minute town cooldown. Proximity is a lightweight witness condition, not a verified optical line-of-sight simulation. The report can redirect the next real air event; it causes no damage itself. Root owns campaign reputation awards and LLM dialogue text.

## Air API and dependency

Required addon: [REAPER_AiHelicopters — WCS](https://reforger.armaplatform.com/workshop/69A4D664A6284E06), GUID `69A4D664A6284E06`, inspected version 1.0.10. The Workshop lists 93.79 MB; no additional mandatory dependencies were observed. It is used as a separate installed addon/API, not redistributed or modified. Its APL-ND source is not copied into this project.

Vanilla `Helicopter_Base.et` explicitly disables AI piloting. REAPER supplies the actual flight controller; merely adding native infantry Move waypoints to a vanilla helicopter was insufficient.

| Method | Use |
|---|---|
| `SetAwareness(0..100)` | Bias hostile-flight probability and coordinate uncertainty |
| `ReportSighting(vector)` | Record one approximate observation for 180 seconds, accelerate the next event |
| `GetNextSeconds()` / `SetNextSeconds(int)` | Persist scheduler delay; restored delay clamps to 30…900 s |
| `GetActiveFlightCount()` | Currently owned aircraft, capped at two |
| `GetStatus()` / `GetOwnedEntities(out entities)` | Interface and ownership inspection |

Initial delay is 60–120 seconds; subsequent idle cooldown 240–480 seconds. An event spawns a real armed UH-1H or Mi-8, a two-pilot REAPER AI group and three real REAPER move waypoints. Native collision and damage remain enabled; no damage reduction, infinite ammunition or invisible damage is applied by this module. At awareness ≥50 a hostile event can also create an opposing coalition helicopter. The two factions use actual perception and armament; an aerial engagement is possible, not guaranteed on every spawn.

The route uses an approximate sampled area, not continuously updated exact player coordinates. After four minutes the flight receives an exit waypoint. A departure is cleaned up only beyond 2 km; a wreck only beyond 1.4 km. A stuck nearby flight blocks new events rather than accumulating aircraft or disappearing in front of the player. A failed crew initialization cancels the spawn after 30 seconds and logs a warning. REAPER stabilizes airborne spawns and seats the crew; thereafter flight is controlled by its flight model, never by repeated `SetOrigin` movement in our code.

Live flights are intentionally ephemeral and are not restored by WorldStore. Only scheduler delay is saved. Tu-95/Tu-22, cruise missiles, fixed-wing dogfights, full air-task persistence and weapon engagement acceptance are not claimed. Pilot seating and physical flight are verified on game 1.9.0.37.

Verified external API calls: `SCR_AIGroup.REAPER_TeleportGroupInHelicopter`, `REAPER_IsGroupInHelicopterVehicle`, `SCR_HelicopterControllerComponent.REAPER_GetAiControllerComponent`, public controller weapon/damage/roaming setters, and public `REAPER_AiHelicopterMoveWaypoint` speed/AGL setters. The downloaded PAK and RDB are read-only evidence, not vendored code.

## Exact resource evidence

Installed BI `data007.pak` plus `resourceDatabase.rdb` supplied CIV affiliation, the six CIV character GUIDs in LivingWorld, native Group_Base/Move waypoint, and the two armed helicopter GUIDs in AirEvents. World anchors were decoded from BI GM/CTI/CombatOps worlds and Takistan's plaintext Locations layer. Downloaded REAPER `data.pak` and `resourceDatabase.rdb` supplied these resources:

- `{1F06EFF03F88E82D}Prefabs/Groups/BLUFOR/REAPER_US_Pilots.et`
- `{A51DA72505E5860B}Prefabs/Groups/OPFOR/REAPER_USSR_Pilots.et`
- `{F6FB686B76E77E7D}Prefabs/AI/Waypoints/REAPER_AiHelicopterMoveWaypoint.et`

The vanilla CIV prefabs derive from `Character_CIV_base.et` with faction `CIV`; `Configs/Factions/CIV.conf` derives from Non-Combatant. Walking uses BI `SCR_AIGroupCharactersMovementSpeedSetting.Create(SCR_EAISettingOrigin.WAYPOINT, EMovementType.WALK)` and `SCR_AIWaypoint.AddSetting`.

Primary references: [REAPER Workshop](https://reforger.armaplatform.com/workshop/69A4D664A6284E06), [Takistan Workshop](https://reforger.armaplatform.com/workshop/615EEBD9BDFEEE9B-Takistan), [BI Scenario Framework setup](https://community.bistudio.com/wiki/Arma_Reforger:Scenario_Framework_Setup_Tutorial), and the installed BI/mod archives inspected through `tools/asset-reader.js`.
