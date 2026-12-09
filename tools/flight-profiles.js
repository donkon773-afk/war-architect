'use strict';
// km/h TAS. Cruise figures are scenario reference speeds, not universal AFM limits.
// Exact family identification precedes generic inheritance/fictional fallbacks.
// Partial, source-backed profiles for the newly audited Soviet aviation pack.
// A zero speed means the reviewed official sources do not publish that value;
// NeroAI Flight leaves that part of the aircraft's native flight model alone.
const sourceProfiles=[
 {id:'MIG23',label:'MiG-23 (MF reference)',pattern:/^pook_mig.?23/i,cruise:0,maximum:2500,afterburner:true,dryMaximum:0,sources:['https://muzeumlotnictwa.pl/en/exhibits/mikojan-guriewicz-mig-23mf-2/'],sourceNote:'Pook does not identify the precise subvariant. The Polish Aviation Museum lists 2500 km/h for MiG-23MF. Cruise and dry-power limits remain native; the altitude envelope is an approximation.'},
 {id:'MIG25',label:'MiG-25 (RB reference)',pattern:/^pook_mig.?25/i,cruise:0,maximum:3000,afterburner:true,dryMaximum:0,sources:['https://www.nationalmuseum.af.mil/Visit/Museum-Exhibits/Fact-Sheets/Display/Article/196331/AFmuseum/mikoyan-gurevich-mig-25/'],sourceNote:'Pook does not identify the precise subvariant. The US Air Force Museum lists Mach 2.83 for MiG-25; 3000 km/h approximates this at 11 km standard atmosphere. Cruise and dry-power limits remain native.'},
 {id:'MIG27',label:'MiG-27 (family reference)',pattern:/^pook_mig.?27/i,cruise:0,maximum:1885,afterburner:true,dryMaximum:0,sources:['https://thelittleaviationmuseum.au/planes/mig-27-flogger-d/','https://www.govinfo.gov/content/pkg/GOVPUB-D201-PURL-LPS106117/pdf/GOVPUB-D201-PURL-LPS106117.pdf'],sourceNote:'The museum lists 1885 km/h for MiG-27. The US government recognition sheet lists an afterburner and Mach 1.1 at sea level. Pook does not identify its subvariant; cruise and dry-power limits remain native.'},
 {id:'MIG31',label:'MiG-31 / MiG-31K',pattern:/mig.?31/i,cruise:0,maximum:3000,afterburner:true,dryMaximum:0,sources:['https://www.rostec.ru/media/news/mig-31bm-ptitsa-vysokogo-poleta/','https://lib.laop.ulstu.ru/venec/disk/2015/Sozonov_3.pdf'],sourceNote:'Cruise speed is not published in the reviewed official sources. MiG-31 top speed is 3000 km/h; D-30F6 is listed with an afterburning chamber.'},
 {id:'MIG35',label:'MiG-35',pattern:/^pook_mig.?35/i,cruise:0,maximum:2100,seaMaximum:1400,maximumAltitude:12500,afterburner:true,dryMaximum:0,sources:['https://uacrussia.ru/ru/aircraft/lineup/training/mig-35/','https://rostec.ru/media/pressrelease/4519879/'],sourceNote:'UAC publishes 1400 km/h near the ground and 2100 km/h at 12,500 m. UEC/Rostec confirms the RD-33MK with afterburner chamber is fitted to MiG-35. Cruise speed is left native.'},
 {id:'EF2000',label:'Eurofighter Typhoon',pattern:/^pook_ef2000/i,cruise:0,maximum:2495,seaMaximum:1530,afterburner:true,dryMaximum:0,sources:['https://www.eurofighter.com/the-aircraft/performance'],sourceNote:'Manufacturer publishes 2495 km/h maximum at altitude, 1530 km/h maximum at sea level and 180 kN thrust with afterburner. No cruise speed is published on the reviewed page.'},
 {id:'IL76',label:'Il-76 family (Il-76MD-90A reference)',pattern:/^pook_il76(?:_|$)/i,cruise:750,maximum:0,afterburner:false,dryMaximum:0,sources:['https://uacrussia.ru/ru/aircraft/lineup/transport/IL-76MD-90A/'],sourceNote:'The Pook classname does not identify a modernized subtype. The manufacturer publishes 750–780 km/h cruise for Il-76MD-90A; the conservative lower bound is used as a family reference. No maximum is set.'},
 {id:'IL78',label:'Il-78 family (Il-78M-90A reference)',pattern:/^pook_il78(?:_|$)/i,cruise:750,maximum:0,afterburner:false,dryMaximum:0,sources:['https://uacrussia.ru/ru/aircraft/lineup/transport/IL-76MD-90A/'],sourceNote:'The Pook classname does not identify a tanker subtype. The manufacturer publishes 750–780 km/h cruise for Il-78M-90A; the conservative lower bound is used as a family reference. No maximum is set.'},
 {id:'A29',label:'A-29 Super Tucano',pattern:/(?:^|_)a_?29(?:_|$)/i,cruise:520,maximum:593,afterburner:false,dryMaximum:0,sources:['https://embraer.com/media/bwqlipfq/a-29-super-tucano-brochure-english.pdf'],sourceNote:'Embraer lists 280 ktas (520 km/h) cruise and maximum operating speed Vmo 320 ktas (593 km/h). Turboprop; no afterburner.'},
 {id:'MIG21',label:'MiG-21 (MF reference)',pattern:/^pook_mig.?21/i,cruise:0,maximum:2230,afterburner:true,dryMaximum:0,sources:['https://www.deutsches-museum.de/en/flugwerft-schleissheim/exhibition/military-aviation/mig-21'],sourceNote:'The Pook classes do not identify the MiG-21 subvariant. The official museum reference is MiG-21MF: 2230 km/h at 11000 m with an afterburning R-13-300 engine. Cruise speed is left native.'},
 {id:'TU95',label:'Tu-95MS',pattern:/^pook_tu.?95/i,cruise:0,maximum:890,afterburner:false,dryMaximum:0,sources:['https://www.rostec.ru/media/news/tu-95ms-krylatyy-medved/'],sourceNote:'Rostec reports 890 km/h for the Tu-95 family in its Tu-95MS overview. No cruise speed was found in the reviewed official sources; native cruise remains.'},
 {id:'TU160',label:'Tu-160',pattern:/tu.?160/i,cruise:0,maximum:2200,afterburner:true,dryMaximum:0,sources:['https://rostec.ru/media/news/minoborony-rossii-poluchilo-dva-modernizirovannykh-tu-160/','https://www.rostec.ru/media/news/dvigateli-kuznetsova-operezhaya-vremya/'],sourceNote:'Cruise speed is not published in the reviewed official sources. Maximum is 2200 km/h; NK-32 uses an afterburning chamber.'},
 {id:'SU30',label:'Su-30 family (Su-30SME reference)',pattern:/su.?30/i,cruise:0,maximum:1859,afterburner:true,dryMaximum:0,sources:['https://uacrussia.ru/ru/aircraft/lineup/military/su-30sme/'],sourceNote:'The public reference is the related Su-30SME: max 1.75 M and AL-31FP afterburners. 1859 km/h is the Mach conversion at 11 km ISA; exact Pook subvariant and cruise speed are not published.'},
 {id:'BE200',label:'Be-200',pattern:/be.?200/i,cruise:365,maximum:700,afterburner:false,dryMaximum:0,sources:['https://uacrussia.ru/ru/aircraft/lineup/special/be-200/','https://roe.ru/pdfs/pdf_238.pdf'],sourceNote:'Manufacturer maximum 700 km/h; Rosoboronexport publishes a 365 km/h cruise speed. The official Be-200 powerplant is D-436TP, with no afterburner mode.'},
 {id:'AN124',label:'An-124',pattern:/an.?124/i,cruise:800,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-124-ruslan'],sourceNote:'Published cruise range is 800–850 km/h; use its lower edge as the cruise setpoint. No maximum speed was found in the reviewed manufacturer data.'},
 {id:'AN12',label:'An-12 family',pattern:/(?:^|_)an12[a-z]*(?:_|$)/i,cruise:570,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-12'],sourceNote:'Official cruise speed 570 km/h; no maximum speed found in the reviewed manufacturer data.'},
 {id:'AN22',label:'An-22',pattern:/an.?22(?:_|$)/i,cruise:580,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-22'],sourceNote:'Official cruise speed 580 km/h; no maximum speed found in the reviewed manufacturer data.'},
 {id:'AN225',label:'An-225',pattern:/an.?225/i,cruise:800,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-225-mriya'],sourceNote:'Official cruise speed 800 km/h; no maximum speed found in the reviewed manufacturer data.'},
 {id:'AN24',label:'An-24',pattern:/an.?24(?:_|$)/i,cruise:420,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-24'],sourceNote:'Official cruise speed 420 km/h; no maximum speed found in the reviewed manufacturer data.'},
 {id:'AN26',label:'An-26',pattern:/an.?26(?:_|$)/i,cruise:440,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-26'],sourceNote:'Official cruise speed 440 km/h; no maximum speed found in the reviewed manufacturer data.'},
 {id:'AN148',label:'An-148',pattern:/an.?148/i,cruise:800,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-148'],sourceNote:'Published cruise range is 800–870 km/h; use its lower edge as the cruise setpoint. No maximum speed found in the reviewed manufacturer data.'},
 {id:'AN158',label:'An-158',pattern:/an.?158/i,cruise:800,maximum:0,afterburner:false,dryMaximum:0,sources:['https://www.antonov.com/en/history/an-158'],sourceNote:'Published cruise range is 800–870 km/h; use its lower edge as the cruise setpoint. No maximum speed found in the reviewed manufacturer data.'},
 {id:'AN178',label:'An-178',pattern:/an.?178/i,cruise:825,maximum:0,afterburner:false,dryMaximum:0,sources:['https://antonov.com/en/aircraft/an-178'],sourceNote:'Official maximum cruising speed 825 km/h; no aerodynamic maximum speed found in the reviewed manufacturer data.'}
];
// Explicit classes from the installed ADF Re-Cut and Serbian Armed Forces packs.
// Cruise values are gameplay setpoints. Published speeds are reference points.
const newAircraft = new Map();
function registerAircraft(classes, profile) {
 for (const name of classes) newAircraft.set(name.toLowerCase(), {class: name, ...profile});
}
registerAircraft(['GX_B_RQ11B_UAV','GX_O_RQ11B_UAV','GX_I_RQ11B_UAV'], {
 id:'RQ11B',label:'RQ-11B Raven',cruise:32,maximum:81,dryMaximum:0,afterburner:false,
 sources:['https://www.avinc.com/images/uploads/product_docs/Raven_Datasheet_07122021.pdf'],
 sourceNote:'Manufacturer cruise 32 km/h, dash 81 km/h. No afterburner.'
});
registerAircraft(['USAF_RQ4A'], {
 id:'RQ4A',label:'RQ-4A Global Hawk',cruise:0,maximum:629,dryMaximum:0,afterburner:false,
 sources:['https://media.defense.gov/2025/Jun/13/2003738088/-1/-1/1/BEYOND%20THE%20SPEED%20OF%20SOUND.PDF'],
 sourceNote:'USAF RQ-4A reference: maximum 391 mph = 629 km/h. Do not substitute RQ-4B cruise for RQ-4A maximum.'
});
const herculesSource = 'https://www.af.mil/About-Us/Fact-Sheets/Display/Article/1555054/c-130-hercules/';
registerAircraft([
 'Plane_Transport_01_base_F', 'adfrc_c130_inf', 'adfrc_c130_vic', 'adfrc_c130_inf_auscam', 'adfrc_c130_vic_auscam',
 'adfrc_c130_inf_GWOT', 'adfrc_c130_vic_GWOT', 'adfrc_c130_inf_auscam_GWOT', 'adfrc_c130_vic_auscam_GWOT'
], {
 id: 'C130H', label: 'C-130 Hercules (C-130H reference)', cruise: 540, maximum: 589,
 dryMaximum: 0, afterburner: false, sources: [herculesSource],
 sourceNote: 'The ADF classes do not identify a subtype. C-130H is the reference: 318 KTAS at 20,000 ft.'
});
registerAircraft(['I_SAF_C130J', 'I_SAF_C130J_Cargo', 'O_SAF_C130J', 'O_SAF_C130J_Cargo'], {
 id: 'C130J', label: 'C-130J Super Hercules', cruise: 620, maximum: 670,
 dryMaximum: 0, afterburner: false, sources: [herculesSource],
 sourceNote: 'USAF reference: 362 KTAS at 22,000 ft.'
});
registerAircraft(['I_SAF_L18', 'I_SAF_L18_101_CAP', 'O_SAF_L18', 'O_SAF_L18_101_CAP'], {
 id: 'MIG29', label: 'L-18 (MiG-29)', cruise: 900, maximum: 2450,
 dryMaximum: 0, afterburner: true, sources: ['https://cdaik.ru/en/collection/mig-29'],
 sourceNote: 'Early MiG-29 maximum. CAP uses the same reference envelope. No separate certified limit for the in-game stores or dry thrust is assumed.'
});
registerAircraft(['I_SAF_L39', 'O_SAF_L39'], {
 id: 'L39', label: 'L-39 Albatros (L-39C reference)', cruise: 600, maximum: 750,
 dryMaximum: 0, afterburner: false, sources: ['https://www.aero.cz/en/l-39-albatros/'],
 sourceNote: 'Aero publishes 750 km/h at 5,000 m for the L-39C.'
});
const profiles=[
 // 02.11.2026: aircraft of the factions added with the new Workshop mods (PLA / Chinese Armed Forces 2025, VME PLA,
 // Pook Soviet Air Force, JF-17, USAF Utility, Armée Française, Canadian Armed Forces, CFP). Reference envelopes,
 // not flight manuals; afterburner only where the real engine has one (WS-10/AL-31F, RD-93, R-29, AL-21F, NK-25…).
 ['KJ200','KJ-200 (Y-8 AEW)',/kj.?200(?!\d)/i,550,660,false,550],
 ['KJ500','KJ-500 (Y-9 AEW)',/kj.?500(?!\d)/i,550,650,false,550],
 ['J11','J-11 / J-11D',/j.?11d?(?!\d)/i,900,2500,true,900],
 ['J15','J-15',/j.?15(?!\d)/i,900,2300,true,900],
 ['J16','J-16',/j.?16(?!\d)/i,900,2500,true,900],
 ['J20','J-20',/(?:^|[^k])j.?20a?(?!\d)/i,1000,2100,true,1000],
 ['JH7','JH-7A',/jh.?7/i,900,1800,true,900],
 ['JF17','JF-17 Thunder',/jf.?17/i,900,1910,true,900],
 ['Y20','Y-20',/y.?20(?!\d)/i,700,800,false,700],
 ['Y32','Y-32 (transport)',/y.?32(?!\d)/i,700,800,false,700],
 ['Y9','Y-9',/y_?9(?:_|$)/i,550,650,false,550],
 ['Y7','Y-7 / Y-7A (An-24)',/y_?7a?(?:_|$)/i,423,518,false,423],
 ['MIG23','MiG-23',/mig.?23(?!\d)/i,900,2500,true,900],
 ['MIG25','MiG-25',/mig.?25(?!\d)/i,2000,3000,true,2000],
 ['MIG27','MiG-27',/mig.?27(?!\d)/i,900,1885,true,900],
 ['SU22','Su-22 / Su-17M4',/su.?22(?!\d)/i,900,1860,true,900],
 ['SU24','Su-24M',/su.?24(?!\d)/i,900,1700,true,900],
 ['SU27','Su-27',/su.?27(?!\d)/i,900,2500,true,900],
 ['TU22M','Tu-22M3',/tu.?22m?(?!\d)/i,900,2000,true,900],
 ['TU16','Tu-16',/tu.?16(?!\d)/i,850,1050,false,850],
 ['TU142','Tu-142M',/tu.?142(?!\d)/i,735,855,false,735],
 ['YAK38','Yak-38',/yak.?38(?!\d)/i,800,1280,false,800],
 ['YAK130_ANY','Yak-130',/yak.?130(?!\d)/i,700,1060,false,700],
 ['A50','A-50 (Il-76 AEW)',/(?:^|_)a_?50(?:_|$)/i,750,800,false,750],
 ['IL18','Il-18 / Il-20',/il.?(?:18|20)(?!\d)/i,625,675,false,625],
 ['IL38','Il-38',/il.?38(?!\d)/i,610,722,false,610],
 ['C17','C-17 Globemaster III',/c_?17(?:_|$)/i,830,910,false,830],
 ['KC135','KC-135 Stratotanker',/kc.?135(?!\d)/i,850,933,false,850],
 ['A29B','A-29B Super Tucano',/a_?29b/i,520,593,false,520],
 ['O2A','O-2A Skymaster',/skymaster/i,290,320,false,290],
 ['GRYPHON_FR','A-149 Gryphon (JAS 39)',/gryphon/i,900,2120,true,900],
 ['CV22','CV-22 / MV-22 Osprey (CAF)',/cv.?1?22/i,446,509,false,446],
 ['F22','F-22A',/f.?22/i,900,2120,true,1590],
 ['F35','F-35B',/f.?35/i,1000,1700,true,1000],
 ['T50','T-50 / Su-57',/t50|t_50|su.?57/i,900,2120,true,1350],
 ['SU35','Su-35S',/su.?35/i,900,2390,true,900],
 ['MIG29','MiG-29',/mig.?29|l_18/i,900,2400,true,900],
 ['MIG21','MiG-21',/mig.?21/i,900,2175,true,900],
 ['F18','F/A-18E/F',/fa18|fa_18|f.?18/i,900,1700,true,900],
 ['F16','F-16C/D',/f16|f_16/i,900,2120,true,900],
 ['F4','F-4E',/\bf4e|f_4e|f4e_/i,920,2370,true,920],
 ['M2000','Mirage 2000',/m2000|mirage.?2000/i,900,2340,true,900],
 ['J10','J-10A',/j10|j_10/i,900,2120,true,900],
 ['SU34','Su-34',/su.?34/i,900,1900,true,900],
 ['SU25','Su-25',/su.?25/i,750,950,false,750],
 ['TU95','Tu-95MS',/tu.?95/i,735,830,false,735],
 ['A10','A-10A/C',/a10|a_10|plane_cas_01/i,560,706,false,560],
 ['AV8','AV-8B / Harrier',/av8|av_8|gr9|harrier/i,830,1080,false,830],
 ['A7','A-7H',/^a7|corsair/i,850,1100,false,850],
 ['L159','L-159',/l159|l_159|plane_fighter_03/i,700,935,false,700],
 ['L39ZA','L-39ZA',/l39za|l_39za/i,550,700,false,550],
 ['L39','L-39C/M1',/l39|l_39/i,600,750,false,600],
 ['GRIPEN','JAS 39',/jas39|gripen|plane_fighter_04/i,900,2120,true,900],
 ['C130H','C-130H',/c130h/i,540,590,false,540],
 ['C130','C-130J / EC-130',/c130|c_130/i,620,670,false,620],
 ['P8','P-8A Poseidon',/p8poseidon/i,815,907,false,815],
 ['A29','A-29 Super Tucano',/(?:^|_)a_?29(?:_|$)/i,520,590,false,520],
 ['T28','T-28',/t28|t_28/i,370,557,false,370],
 ['AN2','An-2',/(?:^|_)an2(?:_|$)|(?:^|_)an_2(?:_|$)/i,190,258,false,190],
 ['LI2','Li-2',/li2|li_2/i,240,280,false,240],
 ['C47','C-47 / AC-47',/c47|ac47|dc3/i,300,360,false,300],
 ['T41','T-41 / O-3A',/t41|t_41|cessna_o3a/i,200,230,false,200],
 ['AC500','Aero Commander 500',/ac500/i,300,360,false,300],
 ['MYSTERE','Mystere IVA',/mystere/i,850,1120,false,850],
 ['MQ9','MQ-9',/mq9|mq_9|reaper/i,370,482,false,370],
 ['PCHELA','Pchela-1T',/pchela/i,130,180,false,130],
 ['TB2','Bayraktar TB2',/bayraktartb2/i,167,204,false,167],
 ['V22','V-22',/mv22|osprey/i,446,509,false,446],
 ['YAK130','Yak-130 analogue',/plane_cas_02/i,700,960,false,700],
 ['CESSNA400','Cessna 400 / TTx',/c400|plane_civil_01/i,400,435,false,400],
 ['C172','Cessna 172',/cessna_172|cessna_civ|plane_ion|plane_orbit|uapolice_plane/i,210,230,false,210],
 ['A300','Airbus A300',/a300/i,830,890,false,830],
 ['B737','Boeing 737',/b737/i,830,890,false,830],
 ['BLACKWASP','F/A-181 fictional',/plane_fighter_01/i,900,1700,true,900],
 ['SHIKRA','To-201 fictional',/plane_fighter_02/i,900,2390,true,900],
 ['BLACKFISH','V-44 fictional',/vtol_01/i,400,509,false,400],
 ['XIAN','Y-32 fictional',/vtol_02/i,450,600,false,450],
 // 13.11.2026: unmanned aircraft that had no profile. Speeds come from ./flight-real-speeds (analogue of the real type).
 ['UAV02','UAV-02 class (MQ-9 analogue)',/uav_02/i,313,482,false,313],
 ['UAV05','UCAV Sentinel (X-47B analogue)',/uav_05/i,800,960,false,800],
 ['UAV04','Fenghuang (Wing Loong II analogue)',/uav_04|fenghuang/i,280,370,false,280],
 ['S70','S-70 Okhotnik-B',/s70/i,800,1000,false,800],
 ['HUNTER','Hunter SP (IAI Hunter analogue)',/hunter_sp/i,167,204,false,167],
 ['PEGASUS','Pegasus UAV (medium UAV analogue)',/pegasus/i,160,200,false,160],
 ['SAFUAV','SAF UAV (small tactical UAV analogue)',/_saf_uav/i,130,180,false,130],
 ['SHAHEDABABIL','Shahed-129 / Ababil-3',/shahed|ababil/i,150,200,false,150],
 ['CH3','CH-3',/ch3$/i,180,220,false,180],
 ['CH4B','CH-4B',/ch4b/i,180,235,false,180],
 ['CH7','CH-7',/ch7$/i,750,920,false,750]
];
// Explicit vanilla-only overrides: do not give the bonus to real aircraft in RHS/CUP.
const vanilla=[
 {id:'V_WIPEOUT',label:'A-164 Wipeout / A-10',pattern:/^B_Plane_CAS_01(?:_|$)/i,cruise:560,referenceMaximum:706,bonus:150,afterburner:false,dryMaximum:560},
 {id:'V_NEOPHRON',label:'To-199 Neophron / Yak-130',pattern:/^O_Plane_CAS_02(?:_|$)/i,cruise:700,referenceMaximum:1060,bonus:200,afterburner:false,dryMaximum:700},
 {id:'V_BUZZARD',label:'A-143 Buzzard / L-159',pattern:/^I_Plane_Fighter_03(?:_|$)/i,cruise:700,referenceMaximum:936,bonus:200,afterburner:false,dryMaximum:700},
 {id:'V_BLACKWASP',label:'F/A-181 / F/A-18E + F-22; F-22 speed reference',pattern:/^B_Plane_Fighter_01(?:_|$)/i,cruise:900,referenceMaximum:2120,bonus:300,afterburner:true,dryMaximum:1590},
 {id:'V_SHIKRA',label:'To-201 / T-50 + Su-35; Su-35 speed reference',pattern:/^O_Plane_Fighter_02(?:_|$)/i,cruise:900,referenceMaximum:2390,bonus:350,afterburner:true,dryMaximum:1350},
 {id:'V_GRYPHON',label:'A-149 Gryphon / JAS 39 Gripen',pattern:/^I_Plane_Fighter_04(?:_|$)/i,cruise:900,referenceMaximum:2120,bonus:300,afterburner:true,dryMaximum:900},
 {id:'V_CAESAR',label:'Caesar BTT / Cessna TTx',pattern:/^[CIB]_Plane_Civil_01(?:_|$)/i,cruise:400,referenceMaximum:435,bonus:150,afterburner:false,dryMaximum:400}
];
const {speeds}=require('./flight-real-speeds');
// Every family gets its real cruise / dry / maximum / sea-level figures from the table; the lists above only decide which
// family a class belongs to. The old fictional-vanilla bonus is gone: those aircraft use their real prototype's speed.
function applyReal(profile){const r=speeds[profile.id];if(!r)return profile;const {bonus,referenceMaximum,...rest}=profile;return {...rest,cruise:r[0],dryMaximum:r[1],maximum:r[2],seaMaximum:r[3],maximumAltitude:r[4],status:'real_speed_reference'};}
function resolve(className){const exact=newAircraft.get(className.toLowerCase());if(exact){const {class: name,...profile}=exact;return applyReal({...profile,status:'published_speed_reference_with_gameplay_cruise'});}const source=sourceProfiles.find(p=>p.pattern.test(className));if(source){const {pattern,...p}=source;return applyReal({...p,status:'official_source_partial'});}const v=vanilla.find(p=>p.pattern.test(className));if(v){const {pattern,...p}=v;return applyReal({...p,maximum:p.referenceMaximum+p.bonus,status:'fictional_vanilla'});}const p=profiles.find(p=>p[2].test(className));return p?applyReal({id:p[0],label:p[1],cruise:p[3],maximum:p[4],afterburner:p[5],dryMaximum:p[6],status:'reference_envelope_not_certified_flight_manual'}):null;}
const explicitAircraftClasses = [...newAircraft.values()].map(profile => profile.class);
module.exports={profiles,sourceProfiles,vanilla,resolve,explicitAircraftClasses};
