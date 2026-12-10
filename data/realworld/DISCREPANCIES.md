# Расхождения справочников авиации и ПВО

Сборка: `node tools/build-air-data.js --merge --no-index`. Интернет не использовался.
База — Claude. Gemini используется для сверки и дополнительных записей. Поля Claude, включая null, сохраняются; усреднения нет.
Порог: |Gemini − Claude| / |Claude| > 30%; при Claude = 0 ненулевое значение Gemini всегда отмечено.
Сверка вариантов одного семейства не означает их эквивалентность. Вероятности intercept — игровые оценки.

| Раздел | Claude id | Gemini id | Поле | Claude (выбрано) | Gemini | Разница |
|---|---|---|---|---:|---:|---:|
| aircraft | av8b_plus | av_8b | combat_radius_km | 556 | 300 | 46% |
| aircraft | b1b | b_1b | rcs_m2 | 1 | 10 | 900% |
| aircraft | b2a | b_2a | rcs_m2 | 0.001 | 0.1 | 9900% |
| aircraft | su35s | su_35s | rcs_m2 | 3 | 2 | 33% |
| aircraft | su57 | su_57 | rcs_m2 | 0.1 | 0.3 | 200% |
| aircraft | tu95ms | tu_95ms | rcs_m2 | 100 | 60 | 40% |
| aircraft | tu160 | tu_160 | rcs_m2 | 15 | 25 | 67% |
| aircraft | gripen_e | gripen | rcs_m2 | 0.5 | 1.5 | 200% |
| aircraft | j10c | j_10 | combat_radius_km | 550 | 1250 | 127% |
| aircraft | j20 | j_20 | rcs_m2 | 0.05 | 0.1 | 100% |
| aircraft | ah64d | ah_64d | combat_radius_km | 150 | 480 | 220% |
| aircraft | mi24p | mi_24 | combat_radius_km | 160 | 450 | 181% |
| aircraft | mi28nm | mi_28n | combat_radius_km | 200 | 450 | 125% |
| aircraft | bayraktar_tb2 | bayraktar_tb2 | combat_radius_km | 150 | 300 | 100% |
| missiles | aim120d | aim_120d | seeker_range_km | 16 | 25 | 56% |
| missiles | meteor | meteor | range_km | 150 | 200 | 33% |
| missiles | vikhr_m | vikhr | warhead_kg | 8 | 12 | 50% |
| missiles | tomahawk_blk4 | tomahawk | rcs_m2 | 0.05 | 0.5 | 900% |
| missiles | lrasm | agm_158c_lrasm | range_km | 560 | 370 | 34% |
| missiles | storm_shadow | storm_shadow | range_km | 250 | 560 | 124% |
| missiles | kalibr_3m14 | kalibr | range_km | 1500 | 2500 | 67% |
| missiles | kalibr_3m14 | kalibr | cruise_alt_m | 50 | 20 | 60% |
| missiles | kalibr_3m14 | kalibr | rcs_m2 | 0.1 | 0.2 | 100% |
| missiles | kh101 | kh_101 | range_km | 2800 | 4500 | 61% |
| missiles | kh101 | kh_101 | cruise_alt_m | 50 | 30 | 40% |
| missiles | kh555 | kh_555 | cruise_alt_m | 60 | 40 | 33% |
| missiles | neptune_r360 | neptune | cruise_alt_m | 15 | 10 | 33% |
| missiles | harpoon_blk2 | harpoon | cruise_alt_m | 5 | 15 | 200% |
| missiles | tochka_u | tochka_u | speed_mach | 3.5 | 5.3 | 51% |
| missiles | kinzhal_kh47m2 | kinzhal | range_km | 1000 | 2000 | 100% |
| missiles | lancet3 | lancet | speed_mach | 0.1 | 0.25 | 150% |
| air_defense | fim92_stinger | stinger | intercept.aircraft | 0.3 | 0.6 | 100% |
| air_defense | fim92_stinger | stinger | intercept.helicopter | 0.5 | 0.8 | 60% |
| air_defense | fim92_stinger | stinger | intercept.drone | 0.5 | 0.7 | 40% |
| air_defense | fim92_stinger | stinger | intercept.cruise_subsonic | 0.3 | 0.4 | 33% |
| air_defense | verba_9k333 | verba | intercept.aircraft | 0.35 | 0.7 | 100% |
| air_defense | verba_9k333 | verba | intercept.helicopter | 0.5 | 0.85 | 70% |
| air_defense | verba_9k333 | verba | intercept.drone | 0.5 | 0.8 | 60% |
| air_defense | verba_9k333 | verba | intercept.cruise_subsonic | 0.3 | 0.5 | 67% |
| air_defense | starstreak | starstreak | intercept.aircraft | 0.3 | 0.75 | 150% |
| air_defense | starstreak | starstreak | intercept.helicopter | 0.6 | 0.9 | 50% |
| air_defense | starstreak | starstreak | intercept.drone | 0.3 | 0.8 | 167% |
| air_defense | starstreak | starstreak | intercept.cruise_subsonic | 0.15 | 0.6 | 300% |
| air_defense | avenger | avenger | range_km | 8 | 5.5 | 31% |
| air_defense | avenger | avenger | min_range_km | 0.5 | 0.2 | 60% |
| air_defense | avenger | avenger | channels | 1 | 2 | 100% |
| air_defense | avenger | avenger | intercept.aircraft | 0.3 | 0.7 | 133% |
| air_defense | avenger | avenger | intercept.helicopter | 0.5 | 0.85 | 70% |
| air_defense | avenger | avenger | intercept.drone | 0.6 | 0.8 | 33% |
| air_defense | avenger | avenger | intercept.cruise_subsonic | 0.3 | 0.5 | 67% |
| air_defense | gepard | gepard | min_range_km | 0 | 0.1 | база 0 |
| air_defense | gepard | gepard | intercept.aircraft | 0.4 | 0.6 | 50% |
| air_defense | gepard | gepard | intercept.helicopter | 0.6 | 0.9 | 50% |
| air_defense | gepard | gepard | intercept.cruise_supersonic | 0.1 | 0 | 100% |
| air_defense | shilka | shilka | min_range_km | 0 | 0.1 | база 0 |
| air_defense | shilka | shilka | intercept.aircraft | 0.2 | 0.4 | 100% |
| air_defense | shilka | shilka | intercept.helicopter | 0.4 | 0.7 | 75% |
| air_defense | shilka | shilka | intercept.cruise_subsonic | 0.2 | 0.3 | 50% |
| air_defense | tunguska_m1 | tunguska | min_range_km | 0 | 0.2 | база 0 |
| air_defense | tunguska_m1 | tunguska | intercept.aircraft | 0.5 | 0.7 | 40% |
| air_defense | tunguska_m1 | tunguska | intercept.helicopter | 0.65 | 0.85 | 31% |
| air_defense | tunguska_m1 | tunguska | intercept.drone | 0.6 | 0.8 | 33% |
| air_defense | tunguska_m1 | tunguska | intercept.cruise_supersonic | 0.1 | 0 | 100% |
| air_defense | osa_akm | osa_akm | radar_range_km | 30 | 40 | 33% |
| air_defense | osa_akm | osa_akm | intercept.cruise_subsonic | 0.25 | 0.4 | 60% |
| air_defense | osa_akm | osa_akm | intercept.cruise_supersonic | 0.05 | 0 | 100% |
| air_defense | tor_m2 | tor_m2 | intercept.ballistic_short | 0.05 | 0 | 100% |
| air_defense | pantsir_s1 | pantsir_s1 | intercept.drone | 0.6 | 0.85 | 42% |
| air_defense | pantsir_s1 | pantsir_s1 | intercept.ballistic_short | 0.1 | 0 | 100% |
| air_defense | iron_dome | iron_dome | intercept.aircraft | 0.4 | 0.7 | 75% |
| air_defense | iron_dome | iron_dome | intercept.helicopter | 0.5 | 0.8 | 60% |
| air_defense | iron_dome | iron_dome | intercept.cruise_supersonic | 0.3 | 0 | 100% |
| air_defense | iron_dome | iron_dome | intercept.ballistic_short | 0.1 | 0 | 100% |
| air_defense | nasams | nasams | range_km | 30 | 40 | 33% |
| air_defense | nasams | nasams | radar_range_km | 75 | 120 | 60% |
| air_defense | nasams | nasams | intercept.cruise_supersonic | 0.45 | 0.3 | 33% |
| air_defense | buk_m1 | buk_m1 | intercept.helicopter | 0.6 | 0.8 | 33% |
| air_defense | buk_m1 | buk_m1 | intercept.drone | 0.3 | 0.6 | 100% |
| air_defense | buk_m1 | buk_m1 | intercept.ballistic_short | 0 | 0.1 | база 0 |
| air_defense | buk_m3 | buk_m3 | intercept.helicopter | 0.7 | 0.95 | 36% |
| air_defense | buk_m3 | buk_m3 | intercept.drone | 0.5 | 0.8 | 60% |
| air_defense | buk_m3 | buk_m3 | intercept.cruise_subsonic | 0.6 | 0.8 | 33% |
| air_defense | buk_m3 | buk_m3 | intercept.ballistic_short | 0.3 | 0.4 | 33% |
| air_defense | buk_m3 | buk_m3 | intercept.aeroballistic | 0.1 | 0 | 100% |
| air_defense | s125_pechora2m | s_125 | intercept.drone | 0.2 | 0.4 | 100% |
| air_defense | s125_pechora2m | s_125 | intercept.cruise_subsonic | 0.2 | 0.4 | 100% |
| air_defense | s125_pechora2m | s_125 | intercept.cruise_supersonic | 0.05 | 0 | 100% |
| air_defense | s200ve | s_200 | intercept.drone | 0.1 | 0.2 | 100% |
| air_defense | s200ve | s_200 | intercept.cruise_subsonic | 0.1 | 0.3 | 200% |
| air_defense | s200ve | s_200 | intercept.cruise_supersonic | 0.05 | 0.2 | 300% |
| air_defense | s300ps | s_300ps | radar_range_km | 150 | 300 | 100% |
| air_defense | s300ps | s_300ps | intercept.aeroballistic | 0.1 | 0 | 100% |
| air_defense | s300v4 | s_300v4 | radar_range_km | 250 | 400 | 60% |
| air_defense | s400 | s_400 | radar_range_km | 390 | 600 | 54% |
| air_defense | s400 | s_400 | channels | 10 | 36 | 260% |
| air_defense | s400 | s_400 | intercept.helicopter | 0.6 | 0.8 | 33% |
| air_defense | s400 | s_400 | intercept.drone | 0.4 | 0.7 | 75% |
| air_defense | s400 | s_400 | intercept.hypersonic | 0.1 | 0.2 | 100% |
| air_defense | s500 | s_500 | intercept.helicopter | 0.5 | 0 | 100% |
| air_defense | s500 | s_500 | intercept.aeroballistic | 0.6 | 0.8 | 33% |
| air_defense | s500 | s_500 | intercept.hypersonic | 0.3 | 0.6 | 100% |
| air_defense | hq9 | hq_9 | radar_range_km | 120 | 300 | 150% |
| air_defense | hq9 | hq_9 | channels | 6 | 8 | 33% |
| air_defense | hq9 | hq_9 | intercept.drone | 0.4 | 0.6 | 50% |
| air_defense | hq9 | hq_9 | intercept.aeroballistic | 0.2 | 0 | 100% |
| air_defense | samp_t | samp_t | intercept.aeroballistic | 0.4 | 0 | 100% |
| air_defense | samp_t | samp_t | intercept.hypersonic | 0.1 | 0 | 100% |
| air_defense | patriot_pac2_gemt | patriot_pac2 | intercept.ballistic_short | 0.5 | 0.3 | 40% |
| air_defense | patriot_pac2_gemt | patriot_pac2 | intercept.aeroballistic | 0.3 | 0 | 100% |
| air_defense | patriot_pac2_gemt | patriot_pac2 | intercept.hypersonic | 0.05 | 0 | 100% |
| air_defense | patriot_pac3_mse | patriot_pac3 | range_km | 60 | 120 | 100% |
| air_defense | patriot_pac3_mse | patriot_pac3 | min_range_km | 3 | 2 | 33% |
| air_defense | patriot_pac3_mse | patriot_pac3 | intercept.helicopter | 0.5 | 0.8 | 60% |
| air_defense | patriot_pac3_mse | patriot_pac3 | intercept.hypersonic | 0.2 | 0.3 | 50% |
| air_defense | davids_sling | davids_sling | intercept.helicopter | 0.5 | 0 | 100% |
| air_defense | davids_sling | davids_sling | intercept.hypersonic | 0.1 | 0 | 100% |
| air_defense | thaad | thaad | intercept.aeroballistic | 0.5 | 0.7 | 40% |
| air_defense | thaad | thaad | intercept.hypersonic | 0.1 | 0.4 | 300% |

## Соответствия для сверки

- aircraft: `f16c_blk50` ↔ `f_16c`
- aircraft: `f15e` ↔ `f_15e`
- aircraft: `fa18e` ↔ `f_a_18e`
- aircraft: `f22a` ↔ `f_22a`
- aircraft: `f35a` ↔ `f_35a`
- aircraft: `a10c` ↔ `a_10c`
- aircraft: `av8b_plus` ↔ `av_8b`
- aircraft: `b52h` ↔ `b_52h`
- aircraft: `b1b` ↔ `b_1b`
- aircraft: `b2a` ↔ `b_2a`
- aircraft: `su24m` ↔ `su_24m`
- aircraft: `su25sm3` ↔ `su_25`
- aircraft: `su27s` ↔ `su_27`
- aircraft: `su30sm` ↔ `su_30sm`
- aircraft: `su34` ↔ `su_34`
- aircraft: `su35s` ↔ `su_35s`
- aircraft: `su57` ↔ `su_57`
- aircraft: `mig29_9_12` ↔ `mig_29`
- aircraft: `mig31k` ↔ `mig_31k`
- aircraft: `tu22m3` ↔ `tu_22m3`
- aircraft: `tu95ms` ↔ `tu_95ms`
- aircraft: `tu160` ↔ `tu_160`
- aircraft: `typhoon_t3` ↔ `typhoon`
- aircraft: `rafale_f3r` ↔ `rafale`
- aircraft: `gripen_e` ↔ `gripen`
- aircraft: `tornado_ids` ↔ `tornado`
- aircraft: `j10c` ↔ `j_10`
- aircraft: `j16` ↔ `j_16`
- aircraft: `j20` ↔ `j_20`
- aircraft: `h6k` ↔ `h_6k`
- aircraft: `ah64d` ↔ `ah_64d`
- aircraft: `ah1z` ↔ `ah_1z`
- aircraft: `uh60m` ↔ `uh_60`
- aircraft: `ch47f` ↔ `ch_47`
- aircraft: `mi8amtsh` ↔ `mi_8`
- aircraft: `mi24p` ↔ `mi_24`
- aircraft: `mi28nm` ↔ `mi_28n`
- aircraft: `ka52` ↔ `ka_52`
- aircraft: `bayraktar_tb2` ↔ `bayraktar_tb2`
- aircraft: `mq9a` ↔ `mq_9`
- aircraft: `orion_inokhodets` ↔ `orion`
- missiles: `aim9x` ↔ `aim_9x`
- missiles: `aim120c7` ↔ `aim_120c`
- missiles: `aim120d` ↔ `aim_120d`
- missiles: `meteor` ↔ `meteor`
- missiles: `mica_em` ↔ `mica`
- missiles: `iris_t` ↔ `iris_t_aam`
- missiles: `r73` ↔ `r_73`
- missiles: `r77_1` ↔ `r_77_1`
- missiles: `r37m` ↔ `r_37m`
- missiles: `pl15` ↔ `pl_15`
- missiles: `agm65d` ↔ `agm_65`
- missiles: `agm114k` ↔ `agm_114`
- missiles: `brimstone2` ↔ `brimstone`
- missiles: `agm88b` ↔ `agm_88`
- missiles: `kh29t` ↔ `kh_29`
- missiles: `kh31p` ↔ `kh_31p`
- missiles: `kh58ushke` ↔ `kh_58`
- missiles: `vikhr_m` ↔ `vikhr`
- missiles: `ataka_9m120` ↔ `ataka`
- missiles: `tomahawk_blk4` ↔ `tomahawk`
- missiles: `jassm` ↔ `jassm`
- missiles: `lrasm` ↔ `agm_158c_lrasm`
- missiles: `storm_shadow` ↔ `storm_shadow`
- missiles: `taurus_kepd350` ↔ `taurus`
- missiles: `kalibr_3m14` ↔ `kalibr`
- missiles: `kh101` ↔ `kh_101`
- missiles: `kh555` ↔ `kh_555`
- missiles: `kh22` ↔ `kh_22`
- missiles: `kh32` ↔ `kh_32`
- missiles: `kh59mk2` ↔ `kh_59`
- missiles: `neptune_r360` ↔ `neptune`
- missiles: `harpoon_blk2` ↔ `harpoon`
- missiles: `nsm` ↔ `nsm`
- missiles: `iskander_m_9m723` ↔ `iskander_m`
- missiles: `tochka_u` ↔ `tochka_u`
- missiles: `atacms_m57` ↔ `atacms`
- missiles: `prsm_inc1` ↔ `prsm`
- missiles: `kinzhal_kh47m2` ↔ `kinzhal`
- missiles: `zircon_3m22` ↔ `zircon`
- missiles: `geran2` ↔ `geran_2`
- missiles: `lancet3` ↔ `lancet`
- air_defense: `fim92_stinger` ↔ `stinger`
- air_defense: `verba_9k333` ↔ `verba`
- air_defense: `starstreak` ↔ `starstreak`
- air_defense: `avenger` ↔ `avenger`
- air_defense: `gepard` ↔ `gepard`
- air_defense: `shilka` ↔ `shilka`
- air_defense: `tunguska_m1` ↔ `tunguska`
- air_defense: `osa_akm` ↔ `osa_akm`
- air_defense: `tor_m2` ↔ `tor_m2`
- air_defense: `pantsir_s1` ↔ `pantsir_s1`
- air_defense: `iron_dome` ↔ `iron_dome`
- air_defense: `nasams` ↔ `nasams`
- air_defense: `iris_t_slm` ↔ `iris_t_slm`
- air_defense: `buk_m1` ↔ `buk_m1`
- air_defense: `buk_m3` ↔ `buk_m3`
- air_defense: `s125_pechora2m` ↔ `s_125`
- air_defense: `s200ve` ↔ `s_200`
- air_defense: `s300ps` ↔ `s_300ps`
- air_defense: `s300v4` ↔ `s_300v4`
- air_defense: `s400` ↔ `s_400`
- air_defense: `s500` ↔ `s_500`
- air_defense: `hq9` ↔ `hq_9`
- air_defense: `samp_t` ↔ `samp_t`
- air_defense: `patriot_pac2_gemt` ↔ `patriot_pac2`
- air_defense: `patriot_pac3_mse` ↔ `patriot_pac3`
- air_defense: `davids_sling` ↔ `davids_sling`
- air_defense: `thaad` ↔ `thaad`

Отдельно сохранены варианты без пары (например, Igla-С и Exocet MM40 Block 3). Новым записям без проверенных классов Arma привязки не выдумываются.
