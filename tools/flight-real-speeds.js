'use strict';
// Authoritative speed table for NeroFlight, km/h. Row: id -> [cruise, dry, maximum, seaLevelMaximum, maximumAltitude].
//   cruise   - typical economical cruise (the limit while neither mode is on);
//   dry      - top speed WITHOUT afterburner ("maximum speed" action). For afterburning types above cruise it is the
//              military-power level speed; only F-22, F-35, Su-57 and Typhoon really exceed Mach 1 on dry thrust (supercruise);
//   maximum  - top speed WITH afterburner at the published altitude (equals dry for aircraft without an afterburner);
//   sea      - top speed at sea level with afterburner (0 = generic cap 1400 km/h in the controller);
//   altitude - altitude of `maximum` in metres (0 = 11000 m).
// Values come from open manufacturer / operator / reference data (UAC, Rostec, Eurofighter, USAF, Boeing, Embraer, Aero,
// Baykar, Wikipedia aircraft tables). They are reference figures for one typical variant, not flight-manual limits, and
// were not re-checked online one by one. Fictional vanilla aircraft use the speeds of the real aircraft they imitate.
const speeds = {
 // --- fighters and strike aircraft with afterburner ---
 F22:[900,1590,2414,1482,15000], F35:[900,1270,1960,1200,0], T50:[900,1380,2135,1450,0],
 SU35:[900,1100,2390,1400,0], SU27:[900,1100,2500,1400,0], SU30:[900,1100,1859,1400,0], SU34:[900,1100,1900,1400,0],
 SU24:[900,1000,1654,1320,0], SU22:[900,1000,1860,1285,0],
 MIG21:[900,1000,2230,1300,0], MIG23:[900,1060,2500,1350,0], MIG25:[900,1060,3000,1200,13000], MIG27:[900,1000,1885,1350,0],
 MIG29:[900,1100,2450,1500,0], MIG31:[900,1100,3000,1500,13000], MIG35:[900,1100,2100,1400,12500],
 F16:[900,1060,2120,1470,0], F18:[900,1060,1900,1250,0], F4:[920,1050,2370,1450,0], M2000:[900,1060,2340,1350,0],
 J10:[900,1060,2120,1350,0], J11:[900,1100,2500,1400,0], J15:[900,1100,2300,1400,0], J16:[900,1100,2500,1400,0],
 J20:[900,1100,2100,1350,0], JH7:[900,1000,1800,1200,0], JF17:[900,1000,1910,1200,0],
 GRYPHON_FR:[900,1100,2205,1350,0], GRIPEN:[900,1100,2205,1350,0], EF2000:[900,1275,2495,1530,0],
 TU22M:[900,1000,2300,1050,0], TU160:[917,1050,2200,1030,0],
 // --- subsonic jets and turboprops without afterburner (dry = maximum) ---
 YAK38:[800,1280,1280,0,0], SU25:[750,975,975,0,0], A10:[560,706,706,0,0], AV8:[830,1083,1083,0,0], A7:[850,1100,1100,0,0],
 L159:[700,936,936,0,0], L39:[600,750,750,0,0], L39ZA:[600,755,755,0,0], YAK130:[750,1060,1060,0,0], YAK130_ANY:[750,1060,1060,0,0],
 MYSTERE:[850,1120,1120,0,0], A29:[520,593,593,0,0], A29B:[520,593,593,0,0], T28:[370,557,557,0,0],
 // --- bombers, patrol, tankers, transports ---
 TU16:[850,1050,1050,0,0], TU95:[710,830,830,0,0], TU142:[735,855,855,0,0], KC135:[850,933,933,0,0], C17:[830,910,910,0,0],
 C130H:[540,592,592,0,0], C130J:[644,671,671,0,0], C130:[644,671,671,0,0], P8:[815,907,907,0,0], A50:[750,800,800,0,0],
 IL76:[780,900,900,0,0], IL78:[780,900,900,0,0], IL18:[625,675,675,0,0], IL38:[610,722,722,0,0], BE200:[600,700,700,0,0],
 AN2:[190,258,258,0,0], AN12:[670,777,777,0,0], AN22:[580,740,740,0,0], AN24:[450,498,498,0,0], AN26:[440,540,540,0,0],
 AN124:[800,865,865,0,0], AN225:[800,850,850,0,0], AN148:[835,870,870,0,0], AN158:[835,870,870,0,0], AN178:[825,870,870,0,0],
 Y7:[423,518,518,0,0], Y9:[550,650,650,0,0], KJ500:[550,650,650,0,0], KJ200:[550,662,662,0,0], Y20:[800,920,920,0,0], Y32:[700,800,800,0,0],
 C47:[300,360,360,0,0], LI2:[240,280,280,0,0], A300:[830,890,890,0,0], B737:[830,890,890,0,0],
 // --- light aircraft ---
 T41:[226,302,302,0,0], C172:[226,302,302,0,0], O2A:[290,320,320,0,0], AC500:[300,360,360,0,0],
 CESSNA400:[400,435,435,0,0], V_CAESAR:[400,435,435,0,0],
 // --- tiltrotors ---
 V22:[446,565,565,0,0], CV22:[446,565,565,0,0], BLACKFISH:[446,565,565,0,0], XIAN:[446,565,565,0,0],
 // --- unmanned ---
 MQ9:[313,482,482,0,0], RQ4A:[575,629,629,0,0], RQ11B:[32,81,81,0,0], TB2:[130,222,222,0,0], PCHELA:[130,180,180,0,0],
 UAV02:[313,482,482,0,0], UAV05:[800,960,960,0,0], S70:[800,1000,1000,0,0], UAV04:[280,370,370,0,0],
 HUNTER:[167,204,204,0,0], PEGASUS:[160,200,200,0,0], SAFUAV:[130,180,180,0,0], SHAHEDABABIL:[150,200,200,0,0],
 CH3:[180,220,220,0,0], CH4B:[180,235,235,0,0], CH7:[750,920,920,0,0],
 // --- fictional vanilla aircraft = real prototypes (the old +150..+350 km/h gameplay bonus was removed) ---
 V_WIPEOUT:[560,706,706,0,0], V_NEOPHRON:[750,1060,1060,0,0], V_BUZZARD:[700,936,936,0,0],
 V_BLACKWASP:[900,1270,1960,1200,0], V_SHIKRA:[900,1380,2135,1450,0], V_GRYPHON:[900,1100,2205,1350,0],
 BLACKWASP:[900,1270,1960,1200,0], SHIKRA:[900,1380,2135,1450,0]
};
module.exports={speeds};
