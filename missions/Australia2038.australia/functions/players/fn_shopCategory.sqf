/* Public mod inheritance is often generic (HIMARS is a truck). Match the model
   and its visible name before accepting that fallback. Pure: tested in SQF-VM. */
params ["_base", "_class", "_name", ["_artillery", 0]];
if (_base in ["INF", "PLANE", "HELI", "UAV"]) exitWith {_base};
private _text = " " + (((toLower (_class + " " + _name)) splitString "_-()./") joinString " ") + " ";
private _has = {params ["_tokens"]; (_tokens findIf {_text find _x >= 0}) >= 0};
if ([["himars", "mlrs", "m270", "m142", "rm70", "rm 70", "bm21", "bm 21", "bm27", "bm 27", "bm30", "bm 30", " smerch", " uragan", " смерч", " ураган", " astros", " рсзо", " рсзв", " град", " grad ", " ракетная система залпового"]] call _has) exitWith {"MLRS"};
if ([[" antiair", " anti air", " air defense", " air defence", " зенит", " пво", " рлс", " рлк", " зрк", " радар", " radar", " gepard", " гепард", " avenger", " vulcan", " patriot", " nasams", " chaparral", " crotale", " roland", " tunguska", " shilka", " zsu", " zu23", " zu 23", " lav ad", " lavad", " m163", " m6a", " m1097", " c ram", " cram", " praetorian", " centurion", " spartan", " sam ", " sam0", " aaa ", " aa ", " sam system", " radar system", " buk ", " бук ", " s300", " s 300", " с300", " с 300", " s125", " s 125", " с125", " с 125", " 9k", " strela", " стрела", " tunguska", " тунгуска", " shilka", " шилка", " pantsir", " панцир", " mistral", " osa ", " оса ", " tor ", " тор "]] call _has) exitWith {"AA"};
if (_artillery == 1 || {[[" howitzer", " гаубиц", " мином", " mortar", " m109", " m777", " m119", " m198", " m1129", " paladin", " caesar", " pzh", " archer", " artillery", " артиллер", " 2s1 ", " 2s3 ", " 2s19 "]] call _has}) exitWith {"ARTILLERY"};
if (_base in ["LIGHT", "SUPPORT"] && {[[" apc ", " ifv ", " бтр", " бмп", " btr", " bmp", " bradley", " stryker", " lav25", " lav 25", " m113", " m1126", " m1128", " m1134", " warrior", " puma", " boxer"]] call _has}) exitWith {"ARMOR"};
_base
