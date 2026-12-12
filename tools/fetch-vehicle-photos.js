'use strict';
/* Node 20+, без пакетов. Запускается человеком с доступом к Wikimedia:
 * node tools/fetch-vehicle-photos.js [--infantry | --realworld] [--limit N] [--only id1,id2] [--force] [--dry-run] [--time-limit минуты] [--verify]
 * По умолчанию общий лимит времени отсутствует. --verify только читает индекс, без сети.
 * После проверки плана человеком: --force обновляет прежние фото по правилам 1024/800 px.
 * В --infantry / --realworld ключ --only принимает ключи country|role / group|id.
 * Фото и атрибуция: data/{vehicle,infantry,realworld}-photos.
 * --dry-run читает локальный каталог, не обращается к сети и не пишет файлы.
 * Заголовки ниже — кандидаты статей о семействе машин, а не подтверждение модификации на фото.
 * Несуществующий заголовок / отсутствие подходящего фото переключает запрос на поиск.
 */
const fs = require('node:fs');
const path = require('node:path');
const real = require('../control-center/real-vehicles');
const OUT = path.resolve(__dirname, '..', 'data', 'vehicle-photos');
const common = require('./photo-common');
const subject = require('./photo-subject');
const { USER_AGENT, allowedFile, parseWikipedia, plainText, freeLicense, parseCommons, imageExtension, createClient } = common;
const ID = /^[A-Za-z0-9_-]{1,128}$/;
const PHOTO_FILE = /^[A-Za-z0-9_-]{1,128}\.(jpg|png)$/;

const CLASS_WORD = {};
for (const [ids, word] of [
  ['MBT MEDIUM_TANK LIGHT_TANK', 'tank'], ['TD', 'tank destroyer'],
  ['IFV IFV_WHEELED BMD', 'infantry fighting vehicle'], ['APC_TRACKED APC_WHEELED', 'armoured personnel carrier'],
  ['ATGM_CARRIER', 'anti-tank missile carrier'], ['RECON', 'reconnaissance vehicle'],
  ['MRAP', 'MRAP vehicle'], ['ARMORED_CAR', 'armoured car'], ['LIGHT_CAR', 'military vehicle'],
  ['TECHNICAL', 'technical vehicle'], ['MOTO', 'motorcycle all-terrain vehicle'], ['CIVIL', 'vehicle'],
  ['TRUCK', 'military truck'], ['SUPPORT', 'military support vehicle'], ['SPG', 'self-propelled howitzer'],
  ['SP_MORTAR', 'self-propelled mortar'], ['MLRS FLAME_MLRS', 'multiple rocket launcher'],
  ['TBM', 'ballistic missile launcher'], ['COASTAL', 'coastal defence missile'],
  ['CRUISE_LAUNCHER', 'cruise missile launcher'], ['ARTY_OTHER', 'artillery'],
  ['SPAAG', 'self-propelled anti-aircraft gun'], ['SPAAGM', 'anti-aircraft missile gun system'],
  ['SAM_SHORT SAM_MEDIUM SAM_LONG AA_OTHER', 'surface-to-air missile system'], ['RADAR', 'military radar'],
  ['UGV', 'unmanned ground vehicle'], ['TOWED_GUN', 'towed howitzer'], ['AT_GUN', 'anti-tank gun'],
  ['AA_GUN', 'anti-aircraft gun'], ['MANPADS', 'man-portable air defence system'], ['MORTAR', 'mortar'],
  ['HMG', 'machine gun'], ['AGL', 'automatic grenade launcher'], ['RECOILLESS', 'recoilless gun'],
  ['ATGM', 'anti-tank guided missile'], ['NAVAL_WEAPON', 'naval weapon'], ['STATIC_OTHER', 'military equipment'],
  ['HELI_ATTACK HELI_TRANSPORT HELI_HEAVY HELI_LIGHT', 'helicopter'],
  ['FIGHTER MULTIROLE', 'fighter aircraft'], ['ATTACK', 'attack aircraft'],
  ['FRONT_BOMBER BOMBER', 'bomber aircraft'], ['TRAINER', 'trainer aircraft'],
  ['TRANSPORT_PLANE', 'transport aircraft'], ['SPECIAL_PLANE', 'military aircraft'], ['TILTROTOR', 'tiltrotor'],
  ['LIGHT_PLANE PLANE_OTHER', 'aircraft'], ['UCAV RECON_UAV UAV_OTHER', 'unmanned aerial vehicle'],
  ['LOITERING', 'loitering munition'], ['SMALL_UAV', 'quadcopter'], ['SHIP', 'ship'],
  ['SUBMARINE', 'submarine'], ['LANDING_CRAFT', 'landing craft'], ['BOAT', 'boat'], ['USV', 'unmanned surface vehicle']
]) for (const id of ids.split(' ')) CLASS_WORD[id] = word;

// Явное соответствие id → заголовок en.wikipedia; редиректы разрешаются API.
const TITLES = {};
for (const [ids, title] of [
  ['t72b3 t72b t72a t72', 'T-72'], ['t90m t90a t90', 'T-90'], ['t14 a3_angara', 'T-14 Armata'],
  ['t80bvm t80u t80bv t80b t80', 'T-80'], ['t84_yatagan t84', 'T-84'], ['pt91', 'PT-91 Twardy'],
  ['t64bm t64bv t64', 'T-64'], ['t62', 'T-62'], ['t55', 'T-54/T-55'], ['t34', 'T-34'], ['pt76', 'PT-76'],
  ['m1a2sepv3 m1a2sepv2 m1a2sepv1 m1a2 m1a1 m1', 'M1 Abrams'], ['m60', 'M60 tank'], ['m48', 'M48 Patton'],
  ['leo2a7 leo2a6 leo2a5 leo2a4 leo2 a3_kuma', 'Leopard 2'], ['leo1', 'Leopard 1'],
  ['challenger2', 'Challenger 2'], ['chieftain', 'Chieftain (tank)'], ['leclerc', 'Leclerc tank'],
  ['merkava4 merkava a3_slammer', 'Merkava'], ['altay', 'Altay (tank)'], ['ztz99', 'Type 99 tank'],
  ['ztz96', 'Type 96 tank'], ['ztq15', 'Type 15 tank'], ['zts63', 'Type 63A tank'], ['ztl11', 'Type 11 assault gun'],
  ['rooikat a3_rhino', 'Rooikat'], ['m1128', 'M1128 mobile gun system'], ['wiesel a3_nyx', 'Wiesel AWC'],
  ['t15', 'T-15 Armata'], ['bmpt', 'BMPT Terminator'], ['bmp3', 'BMP-3'], ['bmp2', 'BMP-2'],
  ['bmp1 brm1k', 'BMP-1'], ['bmd4', 'BMD-4'], ['bmd3', 'BMD-3'], ['bmd2', 'BMD-2'], ['bmd1', 'BMD-1'],
  ['btrd', 'BTR-D'], ['bumerang', 'VPK-7829 Bumerang'], ['m2a3 m2a2', 'M2 Bradley'],
  ['warrior a3_mora', 'Warrior tracked armoured vehicle'], ['cv90', 'Combat Vehicle 90'],
  ['marder', 'Marder (infantry fighting vehicle)'], ['puma', 'Puma (German infantry fighting vehicle)'],
  ['zbd04', 'ZBD-04'], ['zbd03', 'ZBD-03'], ['zbd05', 'Type 05 amphibious fighting vehicle'],
  ['zbd86', 'Type 86 infantry fighting vehicle'], ['zbl08', 'Type 08 armoured fighting vehicle'],
  ['lav3', 'LAV III'], ['lav25', 'LAV-25'], ['pandur a3_gorgon', 'Pandur II'],
  ['amv a3_marshall', 'Patria AMV'], ['btr90', 'BTR-90'], ['btr82a btr80a btr80', 'BTR-80'],
  ['btr70', 'BTR-70'], ['btr60', 'BTR-60'], ['btr40', 'BTR-40'], ['btr4', 'BTR-4'], ['btr3', 'BTR-3'],
  ['mtlb', 'MT-LB'], ['bpm97', 'BPM-97'], ['m113', 'M113 armored personnel carrier'],
  ['m1129', 'M1129 mortar carrier'], ['stryker', 'Stryker'], ['aav7', 'Assault Amphibious Vehicle'],
  ['m1117', 'M1117 armored security vehicle'], ['boxer', 'Boxer (armoured fighting vehicle)'],
  ['fuchs', 'TPz Fuchs'], ['fv432', 'FV432'], ['zsl92', 'WZ-551'],
  ['m1220', 'Caiman (vehicle)'], ['rg33', 'RG-33'], ['rg31', 'RG-31 Nyala'],
  ['matv a3_hunter', 'Oshkosh M-ATV'], ['maxxpro', 'International MaxxPro'], ['cougar', 'Cougar (MRAP)'],
  ['foxhound', 'Ocelot (vehicle)'], ['panther_clv', 'Iveco LMV'], ['dingo', 'ATF Dingo'],
  ['fennek a3_strider', 'Fennek'], ['bushmaster', 'Bushmaster Protected Mobility Vehicle'],
  ['kirpi', 'BMC Kirpi'], ['cobra', 'Otokar Cobra'], ['typhoon_k a3_tempest', 'KamAZ Typhoon'],
  ['tigr', 'Tigr (Russian military vehicle)'], ['vodnik', 'GAZ Vodnik'], ['dozor', 'Dozor-B'],
  ['vbl', 'Véhicule Blindé Léger'], ['themis', 'THeMIS'], ['a3_panther', 'Namer'], ['a3_marid', 'Otokar Arma'],
  ['hilux', 'Toyota Hilux'], ['datsun620', 'Datsun truck'], ['landcruiser', 'Toyota Land Cruiser'],
  ['jeep_wrangler', 'Jeep Wrangler'], ['landrover', 'Land Rover Defender'], ['uaz469', 'UAZ-469'],
  ['m151', 'M151 ¼-ton 4×4 utility truck'], ['willys', 'Willys MB'], ['m1161', 'M1161 Growler'],
  ['dagor a3_prowler', 'Polaris DAGOR'], ['jackal', 'Jackal (vehicle)'],
  ['m1151 m1025 m998', 'Humvee'], ['eq2050', 'Dongfeng EQ2050'],
  ['maz543', 'MAZ-543'], ['ural4320', 'Ural-4320'], ['kamaz a3_zamak', 'KamAZ-4310'],
  ['gaz66', 'GAZ-66'], ['zil131', 'ZIL-131'], ['kraz', 'KrAZ-255'], ['v3s', 'Praga V3S'],
  ['t810', 'Tatra 810'], ['mtvr', 'Medium Tactical Vehicle Replacement'], ['m939', 'M939 truck'],
  ['hemtt a3_hemtt', 'Heavy Expanded Mobility Tactical Truck'], ['fmtv', 'Family of Medium Tactical Vehicles'],
  ['unimog', 'Unimog'], ['shilka', 'ZSU-23-4 Shilka'], ['zsu57', 'ZSU-57-2'],
  ['tunguska', '2K22 Tunguska'], ['pantsir', 'Pantsir missile system'], ['tor', 'Tor missile system'],
  ['osa', '9K33 Osa'], ['strela10', '9K35 Strela-10'], ['strela1', '9K31 Strela-1'],
  ['buk', 'Buk missile system'], ['kub', '2K12 Kub'], ['krug', '2K11 Krug'],
  ['s400 a3_rhea', 'S-400 missile system'], ['s300', 'S-300 missile system'], ['s200', 'S-200 missile system'],
  ['s125', 'S-125 Neva/Pechora'], ['s75', 'S-75 Dvina'], ['patriot a3_defender', 'MIM-104 Patriot'],
  ['hawk', 'MIM-23 Hawk'], ['nasams', 'NASAMS'], ['irondome', 'Iron Dome'], ['gepard', 'Flakpanzer Gepard'],
  ['m163', 'M163 VADS'], ['linebacker', 'M6 Linebacker'], ['lav_ad', 'LAV-AD'], ['rapier', 'Rapier (missile)'],
  ['hmmwv_avenger', 'AN/TWQ-1 Avenger'], ['scud', 'Scud missile'], ['tochka', 'OTR-21 Tochka'],
  ['iskander', '9K720 Iskander'], ['2s19 a3_sochor', '2S19 Msta'], ['2s1', '2S1 Gvozdika'],
  ['2s3', '2S3 Akatsiya'], ['2s34', '2S34 Khosta'], ['2s25', '2S25 Sprut-SD'],
  ['m109', 'M109 howitzer'], ['m110', 'M110 howitzer'], ['as90', 'AS-90'], ['pzh2000', 'Panzerhaubitze 2000'],
  ['caesar', 'CAESAR self-propelled howitzer'], ['dana', '152 mm SpGH DANA'], ['plz05', 'PLZ-05'],
  ['t155', 'T-155 Fırtına'], ['bm21', 'BM-21 Grad'], ['bm27', 'BM-27 Uragan'], ['bm30', 'BM-30 Smerch'],
  ['tos1', 'TOS-1'], ['m270 a3_sandstorm', 'M270 Multiple Launch Rocket System'], ['himars', 'M142 HIMARS'],
  ['brdm2', 'BRDM-2'], ['m901', 'M901 ITV'], ['m1134', 'M1134 anti-tank guided missile vehicle'],
  ['d30', '122 mm howitzer 2A18 (D-30)'], ['d20', '152 mm towed gun-howitzer M1955 (D-20)'],
  ['m119', 'M119 howitzer'], ['l118', 'L118 light gun'], ['m777', 'M777 howitzer'],
  ['mt12', 'MT-12 Rapira'], ['zu23', 'ZU-23-2'], ['s60', 'AZP S-60'], ['ks19', 'KS-19'],
  ['kornet', '9M133 Kornet'], ['metis', '9K115-2 Metis-M'], ['konkurs', '9M113 Konkurs'],
  ['fagot', '9K111 Fagot'], ['malyutka', '9M14 Malyutka'], ['tow', 'BGM-71 TOW'], ['milan', 'MILAN'],
  ['javelin', 'FGM-148 Javelin'], ['spg9', 'SPG-9'], ['ags17', 'AGS-17'], ['ags30', 'AGS-30'],
  ['mk19', 'Mk 19 grenade launcher'], ['kord', 'Kord machine gun'], ['nsv', 'NSV machine gun'],
  ['dshkm', 'DShK'], ['pkm', 'PK machine gun'], ['m2hb', 'M2 Browning'], ['m240', 'M240 machine gun'],
  ['m134', 'M134 Minigun'], ['m252', 'M252 mortar'], ['l16', 'L16 81mm mortar'],
  ['podnos', '2B14 Podnos'], ['sani', '2S12 Sani'], ['pm43', '120-PM-43 mortar'],
  ['igla_pod', '9K38 Igla'], ['stinger_pod', 'FIM-92 Stinger'],
  ['l134', 'Heckler & Koch GMG'], ['qlz04', 'QLZ-04'], ['qjz89', 'QJZ-89'], ['qjy88', 'QJY-88'],
  ['ks12', '85 mm air defense gun M1939 (52-K)'], ['rbs70', 'RBS 70'],
  ['sentinel_radar', 'AN/MPQ-64 Sentinel'], ['tpq48', 'AN/TPQ-48'],
  ['radar_nebo', 'Nebo radar'], ['a3_mpq105', 'AN/MPQ-65'],
  ['a3_titan_at', 'Spike (missile)'], ['a3_spartan', 'RIM-116 Rolling Airframe Missile'], ['a3_centurion', 'RIM-162 ESSM'],
  ['ka52 ka50', 'Kamov Ka-50'], ['mi28', 'Mil Mi-28'], ['mi35 mi24p mi24v mi24d mi24', 'Mil Mi-24'],
  ['mi26', 'Mil Mi-26'], ['mi6', 'Mil Mi-6'], ['mi8amtsh mi8', 'Mil Mi-8'],
  ['ka60 a3_orca', 'Kamov Ka-60'], ['ka27', 'Kamov Ka-27'], ['ka137', 'Kamov Ka-137'],
  ['wildcat a3_hellcat', 'AgustaWestland AW159 Wildcat'], ['ah64', 'Boeing AH-64 Apache'],
  ['ah1z', 'Bell AH-1Z Viper'], ['ah1', 'Bell AH-1 Cobra'], ['rah66 a3_blackfoot', 'Boeing–Sikorsky RAH-66 Comanche'],
  ['uh60 a3_ghosthawk', 'Sikorsky UH-60 Black Hawk'], ['h13', 'Bell 47'], ['uh1y', 'Bell UH-1Y Venom'],
  ['uh1', 'Bell UH-1 Iroquois'], ['bell412', 'Bell 412'],
  ['littlebird a3_hummingbird', 'MD Helicopters MH-6 Little Bird'], ['oh58', 'Bell OH-58 Kiowa'],
  ['ch47 a3_huron', 'Boeing CH-47 Chinook'], ['ch53', 'Sikorsky CH-53E Super Stallion'],
  ['merlin a3_mohawk', 'AgustaWestland AW101'], ['puma_heli', 'Aérospatiale SA 330 Puma'],
  ['nh90', 'NHIndustries NH90'], ['mq8 a3_falcon', 'Northrop Grumman MQ-8 Fire Scout'],
  ['z10', 'CAIC Z-10'], ['z19', 'Harbin Z-19'], ['z20', 'Harbin Z-20'], ['z9', 'Harbin Z-9'],
  ['su57 a3_shikra', 'Sukhoi Su-57'], ['su35', 'Sukhoi Su-35'], ['su34', 'Sukhoi Su-34'],
  ['su33', 'Sukhoi Su-33'], ['su30', 'Sukhoi Su-30'], ['su27', 'Sukhoi Su-27'], ['su25', 'Sukhoi Su-25'],
  ['su24', 'Sukhoi Su-24'], ['su22', 'Sukhoi Su-17'], ['mig35', 'Mikoyan MiG-35'],
  ['mig31', 'Mikoyan MiG-31'], ['mig29', 'Mikoyan MiG-29'], ['mig27', 'Mikoyan MiG-27'],
  ['mig25', 'Mikoyan-Gurevich MiG-25'], ['mig23', 'Mikoyan-Gurevich MiG-23'], ['mig21', 'Mikoyan-Gurevich MiG-21'],
  ['yak38', 'Yakovlev Yak-38'], ['yak130 a3_neophron', 'Yakovlev Yak-130'], ['l159 a3_buzzard', 'Aero L-159 ALCA'],
  ['l39', 'Aero L-39 Albatros'], ['tu160', 'Tupolev Tu-160'], ['tu95', 'Tupolev Tu-95'],
  ['tu142', 'Tupolev Tu-142'], ['tu22m', 'Tupolev Tu-22M'], ['tu16', 'Tupolev Tu-16'],
  ['a50', 'Beriev A-50'], ['il78', 'Ilyushin Il-78'], ['il76', 'Ilyushin Il-76'],
  ['an225', 'Antonov An-225 Mriya'], ['an124', 'Antonov An-124 Ruslan'], ['an22', 'Antonov An-22'],
  ['an12', 'Antonov An-12'], ['an26', 'Antonov An-26'], ['an2', 'Antonov An-2'], ['be200', 'Beriev Be-200'],
  ['f22', 'Lockheed Martin F-22 Raptor'], ['f35b f35', 'Lockheed Martin F-35 Lightning II'],
  ['fa18', 'Boeing F/A-18E/F Super Hornet'], ['f16', 'General Dynamics F-16 Fighting Falcon'],
  ['f15', 'McDonnell Douglas F-15 Eagle'], ['f4', 'McDonnell Douglas F-4 Phantom II'],
  ['a7', 'LTV A-7 Corsair II'], ['a10 a3_wipeout', 'Fairchild Republic A-10 Thunderbolt II'],
  ['av8b', 'McDonnell Douglas AV-8B Harrier II'], ['mirage2000', 'Dassault Mirage 2000'],
  ['rafale', 'Dassault Rafale'], ['ef2000', 'Eurofighter Typhoon'], ['gripen a3_gryphon', 'Saab JAS 39 Gripen'],
  ['j20', 'Chengdu J-20'], ['j16', 'Shenyang J-16'], ['j15', 'Shenyang J-15'], ['j11', 'Shenyang J-11'],
  ['j10', 'Chengdu J-10'], ['jh7', 'Xian JH-7'], ['jf17', 'CAC/PAC JF-17 Thunder'], ['y20', 'Xian Y-20'],
  ['c17', 'Boeing C-17 Globemaster III'], ['c130', 'Lockheed C-130 Hercules'],
  ['kc135', 'Boeing KC-135 Stratotanker'], ['p8', 'Boeing P-8 Poseidon'], ['c47', 'Douglas C-47 Skytrain'],
  ['mv22', 'Bell Boeing V-22 Osprey'], ['t28', 'North American T-28 Trojan'],
  ['supertucano', 'Embraer EMB 314 Super Tucano'], ['cessna', 'Cessna 172'], ['o2', 'Cessna O-2 Skymaster'],
  ['mq9', 'General Atomics MQ-9 Reaper'], ['rq4', 'Northrop Grumman RQ-4 Global Hawk'],
  ['rq11', 'AeroVironment RQ-11 Raven'], ['tb2', 'Bayraktar TB2'], ['orlan', 'Orlan-10'],
  ['pchela', 'Yakovlev Pchela'], ['shahed', 'Shahed 136'], ['lancet', 'ZALA Lancet'],
  ['switchblade', 'AeroVironment Switchblade'], ['blackhornet', 'Black Hornet Nano'],
  ['a3_sentinel', 'Northrop Grumman X-47B'], ['a3_greyhawk', 'ADCOM Systems United 40'],
  ['a3_mk30', 'XM312'], ['a3_mk32', 'XM307 Advanced Crew Served Weapon'],
  ['a3_praetorian cram', 'Phalanx CIWS'], ['a3_hammer', '5-inch/54-caliber Mark 45 gun'],
  ['a3_vls', 'Mark 41 vertical launching system'], ['a3_sdv', 'SEAL Delivery Vehicle'],
  ['arleigh', 'Arleigh Burke-class destroyer'], ['grigorovich', 'Admiral Grigorovich-class frigate'],
  ['buyan', 'Buyan-class corvette'], ['meko200', 'MEKO 200'], ['fremm', 'FREMM multipurpose frigate'],
  ['zubr', 'Zubr-class LCAC'], ['lcac', 'Landing Craft Air Cushion'], ['cb90', 'CB90-class fast assault craft'],
  ['mkv', 'Mark V Special Operations Craft'], ['socr', 'Special Operations Craft – Riverine'],
  ['pbr', 'Patrol Boat, River'], ['magura', 'MAGURA V5']
]) for (const id of ids.split(' ')) TITLES[id] = title;
for (const [id, title] of Object.entries(require('./photo-articles').AIR_DEFENSE)) if (real.BY_ID.has(id)) TITLES[id] = title;
TITLES.ka52 = 'Kamov Ka-52';
// 12.12.2026: образцы без фото после полного прогона. Русские названия не находились
// поиском, у вымышленных a3_* аналог был записан по-русски — даём английскую статью.
for (const [id, title] of [
  ['rubezh', '4K51 Rubezh'], ['bereg', 'A-222 Bereg'], ['2s5', '2S5 Giatsint-S'], ['2s7', '2S7 Pion'], ['2s9', '2S9 Nona'],
  ['pll09', 'PLL-09'], ['pcl181', 'PCL-181'], ['khrizantema', '9M123 Khrizantema'], ['shturm', '9K114 Shturm'],
  ['9p148', '9M113 Konkurs'], ['9p133', '9M14 Malyutka'], ['kornet_d', '9M133 Kornet'], ['lr_wmik', 'Land Rover Wolf'],
  ['lr_snatch', 'Snatch Land Rover'], ['man_hx', 'MAN HX range of tactical trucks'], ['s70', 'Sukhoi S-70 Okhotnik-B'],
  ['il38', 'Ilyushin Il-38'], ['an148', 'Antonov An-148'], ['ch_uav', 'CASC Rainbow'], ['gj2', 'CAIG Wing Loong II'],
  ['burraq', 'NESCOM Burraq'], ['type052', 'Type 052D destroyer'], ['roussen', 'Roussen-class fast attack craft'],
  ['ulyanovsk', 'Soviet aircraft carrier Ulyanovsk'], ['submarine', 'Type 214 submarine'], ['lcu', 'Landing Craft Utility'],
  ['orc', 'Offshore raiding craft'], ['puazo', 'PUAZO'], ['pgz', 'Type 09 self-propelled anti-aircraft gun'],
  ['a3_varsuk', 'Black Eagle (tank)'], ['a3_cheetah', 'Namer'], ['a3_bobcat', 'Namer'], ['a3_tigris', '2K22 Tunguska'],
  ['a3_ifrit', 'KamAZ Typhoon'], ['a3_kajman', 'Mil Mi-28'], ['a3_blackfish', 'Bell Boeing Quad TiltRotor'],
  ['a3_xian', 'Bell Boeing V-22 Osprey'], ['a3_taru', 'Mil Mi-26'], ['a3_kamysh', 'Kurganets-25'], ['a3_qilin', 'Polaris DAGOR'],
  ['a3_zamak_mrl', 'BM-21 Grad'], ['a3_stomper', 'THeMIS'], ['a3_fenghuang', 'CASC Rainbow'], ['a3_titan_aa', 'FIM-92 Stinger'],
  ['bj2022', 'BAIC BJ2022'], ['dpv', 'Desert Patrol Vehicle'], ['m1030', 'Kawasaki KLR650'], ['husky_tsv', 'International MXT-MV'],
  ['kraz_shrek', 'KrAZ Shrek One'], ['ejder', 'Nurol Ejder'], ['radar_p', 'P-18 radar'], ['csk181', 'Dongfeng Mengshi'],
  ['a3_mk6', '2B14 Podnos'], ['a3_cronus', 'Nebo radar'], ['a3_speedboat', 'CB90-class fast assault craft'], ['a3_mora', 'Warrior tracked armoured vehicle']
]) if (real.BY_ID.has(id)) TITLES[id] = title;

/* 12.12.2026: модификации одного семейства (Т-72А/Б/Б3, Ми-24Д/В/П, M1A1/M1A2 SEP…) брали одну иллюстрацию
 * статьи о семействе. Теперь сначала ищется снимок Commons, в имени которого названа именно эта модификация
 * (регулярное выражение по имени файла, «_» = пробел); статья семейства — только запасной вариант.
 * [id, запрос Commons, обязательное обозначение в имени файла, токены сверки для inspectIndex] */
const VARIANTS = {};
for (const [id, query, re, tokens] of [
  ['t72b3', 'T-72B3 tank', 'T-?72 ?B3', ['T72B3']],
  ['t72b', 'T-72B tank', 'T-?72 ?B(?![0-9A-Z])', ['T72B']],
  ['t72a', 'T-72A tank', 'T-?72 ?A(?![0-9A-Z])', ['T72A']],
  ['t90m', 'T-90M Proryv tank', 'T-?90 ?M(?![0-9A-Z])|proryv', ['T90M']],
  ['t90a', 'T-90A tank', 'T-?90 ?[AS](?![0-9A-Z])', ['T90A', 'T90S']],
  ['t84_yatagan', 'T-84 Yatagan', 'yatagan', ['Yatagan']],
  ['t84', 'T-84 Oplot tank', 'oplot', ['Oplot']],
  ['t80bvm', 'T-80BVM tank', 'T-?80 ?BVM', ['T80BVM']],
  ['t80u', 'T-80U tank', 'T-?80 ?U(?![0-9A-Z])', ['T80U']],
  ['t80bv', 'T-80BV tank', 'T-?80 ?BV(?![0-9A-Z])', ['T80BV']],
  ['t80b', 'T-80B tank', 'T-?80 ?B(?![0-9A-Z])', ['T80B']],
  ['t64bm', 'T-64BM Bulat', 'T-?64 ?BM|bulat', ['T64BM', 'Bulat']],
  ['t64bv', 'T-64BV tank', 'T-?64 ?BV(?![0-9A-Z])', ['T64BV']],
  ['m1a2sepv3', 'M1A2 SEPv3 Abrams', 'SEP ?v ?3|M1A2C', ['SEPv3', 'M1A2C']],
  ['m1a2sepv2', 'M1A2 SEPv2 Abrams', 'SEP ?v ?2', ['SEPv2']],
  ['m1a2sepv1', 'M1A2 SEP Abrams', 'M1A2 ?SEP(?! ?v ?[23])', ['M1A2SEP']],
  ['m1a2', 'M1A2 Abrams tank', 'M1A2(?! ?SEP|C)', ['M1A2']],
  ['m1a1', 'M1A1 Abrams tank', 'M1A1', ['M1A1']],
  ['leo2a7', 'Leopard 2A7', 'Leopard ?2 ?A7', ['Leopard2A7', '2A7']],
  ['leo2a6', 'Leopard 2A6', 'Leopard ?2 ?A6', ['Leopard2A6', '2A6']],
  ['leo2a5', 'Leopard 2A5', 'Leopard ?2 ?A5', ['Leopard2A5', '2A5']],
  ['leo2a4', 'Leopard 2A4', 'Leopard ?2 ?A4', ['Leopard2A4', '2A4']],
  ['brm1k', 'BRM-1K', 'BRM-? ?1 ?K', ['BRM1K']],
  ['m2a3', 'M2A3 Bradley', 'M2A3', ['M2A3']],
  ['m2a2', 'M2A2 Bradley', 'M2A2', ['M2A2']],
  ['btr82a', 'BTR-82A', 'BTR-? ?82', ['BTR82A', 'BTR82']],
  ['btr80a', 'BTR-80A', 'BTR-? ?80 ?A(?![0-9A-Z])', ['BTR80A']],
  ['mi35', 'Mi-35M helicopter', 'Mi-? ?35', ['Mi35']],
  ['mi24p', 'Mi-24P helicopter', 'Mi-? ?24 ?P(?![0-9A-Z])', ['Mi24P']],
  ['mi24v', 'Mi-24V helicopter', 'Mi-? ?24 ?V(?![0-9A-Z])', ['Mi24V']],
  ['mi24d', 'Mi-24D helicopter', 'Mi-? ?24 ?D(?![0-9A-Z])', ['Mi24D']],
  ['mi8amtsh', 'Mi-8AMTSh helicopter', 'Mi-? ?8 ?AMTSh', ['Mi8AMTSh']],
  ['f35b', 'F-35B Lightning II', 'F-? ?35 ?B(?![0-9A-Z])', ['F35B']],
  ['m1151', 'M1151 HMMWV', 'M1151', ['M1151']],
  ['m1025', 'M1025 HMMWV', 'M1025|M1043', ['M1025', 'M1043']],
  ['m998', 'M998 HMMWV', 'M998', ['M998']],
  ['linebacker', 'M6 Linebacker', 'Linebacker|\\bM6\\b.*Bradley|Bradley.*\\bM6\\b', ['Linebacker', 'M6']]
]) VARIANTS[id] = { id, query, re, tokens };

function cleanName(value) {
  return String(value || '').replace(/\([^()]*\)|\[[^\]]*\]/g, ' ').replace(/[«»“”"]/g, '')
    .replace(/\s+[—–]\s+.*$/, '').replace(/\s+/g, ' ').trim();
}
// Русское название образца → запрос и опорное слово для ru.wikipedia.
const RU_STOP = new Set(['пушка', 'комплекс', 'машина', 'самоходный', 'самоходная', 'шасси', 'катер', 'миномёт', 'опытный', 'тяжёлый', 'лёгкий', 'колёсная', 'вымышленный', 'вымышленная']);
function russian(sample) {
  const name = cleanName(sample.name);
  if (sample.fict || !/[а-яё]/i.test(name)) return {};
  const words = (name.match(/[а-яё]{4,}/gi) || []).filter(w => !RU_STOP.has(w.toLowerCase()));
  const word = words.sort((a, b) => b.length - a.length)[0];
  return word ? { ruQuery: name.replace(/\s*\/.*$/, ''), ruTokens: [word.toLowerCase()] } : {};
}
function plan(sample) {
  const job = planBase(sample);
  return job ? { ...job, ...russian(sample) } : job;
}
function planBase(sample) {
  const name = sample.fict ? sample.analog : sample.en || sample.name;
  if (!name || sample.generic) return null;
  const title = sample.wiki || TITLES[sample.id] || null;
  const searchName = sample.fict && /[a-z]/i.test(name) ? name : sample.en || title || name;
  const mounted = { igla_pod: '9K38 Igla Dzhigit mounted launcher', stinger_pod: 'FIM-92 Stinger pedestal mounted launcher' }[sample.id];
  const query = mounted || cleanName(searchName) + ' ' + (CLASS_WORD[sample.cls] || 'military vehicle');
  // Иллюстрация статьи о ПЗРК обычно показывает стрельбу с плеча.
  // Для станковых вариантов ищем именно установку, не подменяем её бойцом.
  const variant = !sample.fict && VARIANTS[sample.id];
  if (variant) {
    const base = { query, title, designation: cleanName(searchName) };
    return { ...base, variant, tokens: [...variant.tokens, ...subject.subjectTokens(base)], key: 'variant:' + sample.id };
  }
  return { query, title, designation: cleanName(searchName), key: mounted ? 'mounted:' + sample.id : title ? 'title:' + title.toLowerCase() : sample.fict ? 'analog:' + cleanName(name).toLowerCase() : 'query:' + query.toLowerCase(), ...(mounted ? { commonsFirst: true } : {}) };
}
function wikipediaUrl(job, search = false) {
  return subject.wikipediaUrl(job, search);
}
function commonsUrl(name) {
  return common.commonsSearchUrl('', [name]);
}
function parseArgs(args) {
  const out = { limit: Infinity, only: null, force: false, dryRun: false };
  if (args.includes('--infantry') && args.includes('--realworld')) throw Error('Выберите один режим загрузки');
  if (args.includes('--infantry')) out.mode = 'infantry';
  if (args.includes('--realworld')) out.mode = 'realworld';
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--force') out.force = true;
    else if (arg === '--dry-run') out.dryRun = true;
    else if (arg === '--verify') out.verify = true;
    else if (arg === '--retry-general') out.retryGeneral = true;
    else if (arg === '--time-limit') {
      const value = args[++i];
      if (!/^(?:\d+\.?\d*|\.\d+)$/.test(value || '') || !Number.isFinite(Number(value) * 60000) || Number(value) <= 0) throw Error('--time-limit: ожидается положительное число минут');
      out.maxTimeMs = Number(value) * 60000;
    }
    else if (arg === '--infantry' || arg === '--realworld') continue;
    else if (arg === '--limit') {
      const value = args[++i];
      if (!/^\d+$/.test(value || '') || !Number.isSafeInteger(Number(value))) throw Error('--limit: ожидается целое неотрицательное число');
      out.limit = Number(value);
    } else if (arg === '--only') {
      const ids = (args[++i] || '').split(',');
      if (ids.some(id => out.mode ? !/^[A-Za-z0-9_-]{1,128}\|[A-Za-z0-9_-]{1,128}$/.test(id) : !ID.test(id) || !real.BY_ID.has(id))) throw Error('--only: неизвестный или некорректный id');
      out.only = new Set(ids);
    } else throw Error('Неизвестный ключ: ' + arg);
  }
  if (out.mode && out.only) {
    const jobs = out.mode === 'infantry' ? require('../control-center/infantry-photos').infantryJobs(require('../control-center/armies-catalog').load().units) : require('./reference-photo-jobs').realworldJobs();
    if ([...out.only].some(id => !jobs.some(j => j.id === id))) throw Error('--only: ключ отсутствует в каталоге');
  }
  return out;
}

function existing(index, id, dir) {
  const entry = common.indexedPhoto(index, id, dir)?.row;
  return entry && PHOTO_FILE.test(entry.file) ? entry : null;
}
async function run(options = {}) {
  if (options.mode) return require('./fetch-reference-photos').runReference(options);
  const samples = options.samples || real.SAMPLES, dir = options.outDir || OUT;
  const log = options.log || console.log;
  const stats = { title: 0, search: 0, notFound: 0, rejectedLicense: 0, skipped: 0, reused: 0, errors: 0 };
  const selected = samples.filter(s => !options.only || options.only.has(s.id)).slice(0, options.limit ?? Infinity);
  if (options.verify) return subject.verify(dir, samples.map(s => ({ id: s.id, ...plan(s) })), log, options.only);
  if (options.dryRun) {
    for (const sample of selected) {
      const job = plan(sample);
      log(sample.id + ': ' + (job ? job.commonsFirst ? common.commonsSearchUrl(job.query) : wikipediaUrl(job) : 'пропуск: нет конкретного прототипа'));
      if (job?.title && !job.commonsFirst) log('  поиск при отсутствии фото: ' + wikipediaUrl(job, true));
    }
    common.estimate(log, new Set(selected.map(s => plan(s)?.key).filter(Boolean)).size);
    log(JSON.stringify(stats)); return stats;
  }
  let index = {};
  try { index = JSON.parse(fs.readFileSync(path.join(dir, 'index.json'), 'utf8')); }
  catch (error) { if (error.code !== 'ENOENT') throw Error('Не удалось прочитать index.json: ' + error.message); }
  if (!index || Array.isArray(index) || typeof index !== 'object') throw Error('Некорректный index.json');
  fs.mkdirSync(dir, { recursive: true });
  const client = createClient(options), shared = new Map(), images = new Map();
  const invalid = new Set(subject.inspectIndex(index, samples.map(s => ({ id: s.id, ...plan(s) })), dir).suspicious.map(r => r.id));
  const validExisting = id => !invalid.has(id) && existing(index, id, dir);
  const imageKey = (job, row) => row.article ? [subject.subjectKey(job), row.article, row.commonsUrl].join('|') : null;
  // Повторный запуск использует и аналоги, сохранённые вне --only.
  if (!options.force) for (const sample of samples) {
    const job = plan(sample), entry = validExisting(sample.id);
    if (job && entry?.article) {
      const row = { ...entry, photoOwner: entry.photoOwner || sample.id, subject: subject.subjectKey(job) };
      shared.set(job.key, row); images.set(imageKey(job, row), row);
    }
  }
  const persist = () => common.savePhotoIndex(dir, index);
  let processed = 0;
  for (const sample of selected) {
    if (!ID.test(sample.id)) throw Error('Некорректный id образца');
    try {
      if (!options.force && validExisting(sample.id)) { stats.skipped++; continue; }
      if (invalid.has(sample.id)) { delete index[sample.id]; persist(); }
      const job = plan(sample);
      if (!job) { stats.notFound++; continue; }
      client.check();
      let entry = shared.get(job.key);
      if (entry) stats.reused++;
      else {
        const credit = await subject.findSubjectPhoto(client, job, n => { stats.rejectedLicense += n; });
        if (!credit) { stats.notFound++; log(sample.id + ': не найдено'); continue; }
        const key = imageKey(job, credit), reused = key && images.get(key);
        let file = reused?.file;
        if (!file) {
          const photo = await client.request(credit.thumbnail, true);
          file = sample.id + '.' + photo.ext;
          common.savePhoto(dir, file, photo.bytes);
        }
        const { license, artist, commonsUrl: source, width, height, article, articleUrl, matchedBy, quality } = credit;
        entry = { file, article, articleUrl, license, artist, commonsUrl: source, width, height, query: job.query, matchedBy,
          photoOwner: reused?.photoOwner || sample.id, subject: subject.subjectKey(job), ...(quality ? { quality } : {}) };
        if (key) { images.set(key, entry); shared.set(job.key, entry); }
      }
      stats[entry.matchedBy]++;
      index[sample.id] = { ...entry, query: job.query };
      if (sample.fict) index[sample.id].analogOf = sample.analog;
      else delete index[sample.id].analogOf;
      persist();
      log(sample.id + ': ' + entry.matchedBy + ' → ' + entry.file);
    } catch (error) {
      stats.errors++; log(sample.id + ': ' + error.message);
      if (error.code === 'DEADLINE') break;
    } finally {
      if (++processed % 25 === 0) log('Прогресс: ' + processed + '/' + selected.length + '; фото: ' + (stats.title + stats.search) + '; уже есть: ' + stats.skipped + '; не найдено: ' + stats.notFound + '; ошибок: ' + stats.errors);
    }
  }
  log('По заголовку: ' + stats.title + '; по поиску: ' + stats.search + '; не найдено: ' + stats.notFound + '; отклонено по лицензии: ' + stats.rejectedLicense + '; уже есть: ' + stats.skipped + '; общих фото: ' + stats.reused + '; ошибок: ' + stats.errors);
  return stats;
}
if (require.main === module) {
  Promise.resolve().then(() => run(parseArgs(process.argv.slice(2)))).then(stats => { if (stats.errors || stats.suspicious?.length) process.exitCode = 1; })
    .catch(error => { console.error(error.message); process.exitCode = 1; });
}
module.exports = { OUT, USER_AGENT, CLASS_WORD, TITLES, cleanName, plan, wikipediaUrl, commonsUrl, allowedFile, parseWikipedia, plainText, freeLicense, parseCommons, imageExtension, parseArgs, createClient, existing, run };
