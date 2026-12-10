'use strict';
// UI and mission builders share these roles. Engine inheritance remains a
// separate field: a BMP derives from Tank in Arma but is an infantry vehicle.
const labels={INFANTRY:'Пехота',TANK:'Танки',IFV:'БМП / БМД',APC:'БТР / бронетранспортёры',ARMORED_CAR:'Бронеавтомобили',CAR:'Автомобили и грузовики',GROUND_OTHER:'Прочая наземная техника',ATGM:'Самоходные ПТРК',FIGHTER:'Истребители / перехватчики',CAS:'Штурмовики',BOMBER:'Бомбардировщики',TRANSPORT_PLANE:'Транспортные самолёты',PLANE:'Прочие самолёты',ATTACK_HELI:'Ударные вертолёты',TRANSPORT_HELI:'Транспортные вертолёты',UTILITY_HELI:'Многоцелевые вертолёты',UAV_ARMED:'Ударные БПЛА',UAV_RECON:'Разведывательные БПЛА без вооружения',UAV_UNKNOWN:'БПЛА: вооружение не определено',AWACS:'Самолёты ДРЛО',PATROL_PLANE:'Морские патрульные самолёты',RECON_PLANE:'Разведывательные самолёты',UGV:'Наземные беспилотники',AAA:'Зенитные орудия / ЗСУ',SAM:'Зенитные ракетные комплексы',RADAR:'Радары',ARTILLERY_SP:'Самоходная артиллерия',ARTILLERY_STATIC:'Буксируемая / стационарная артиллерия',MLRS:'РСЗО',STATIC:'Статические орудия',SHIP:'Катера и корабли',UNIFORM:'Форма',HELMET:'Шлемы',VEST:'Бронежилеты',RIG:'Разгрузки',VEST_RIG:'Бронежилеты и разгрузки',BACKPACK:'Ранцы и рюкзаки',GLASSES:'Очки / маски',ITEM:'Предметы и принадлежности',WEAPON:'Оружие',LAUNCHER:'Ручные ракетные комплексы',PISTOL:'Пистолеты',MAGAZINE:'Боеприпасы'};
const sources={russian:'https://roe.ru/pdfs/pdf_2699.pdf',bmp3:'https://roe.ru/pdfs/pdf_6378.pdf',bradley:'https://www.baesystems.com/en-us/product/bradley-fighting-vehicle',m113:'https://www.baesystems.com/en/what-we-do/land/combat-vehicles',reaper:'https://www.ga-asi.com/remotely-piloted-aircraft/mq-9a',apache:'https://www.boeing.com/defense/military-rotorcraft/ah-64-apache',chinook:'https://www.boeing.com/defense/military-rotorcraft/h-47-chinook'};
function vehicle(a,m={}){
 const id=a.class||'',text=id+' '+(a.label||'');let category=a.category||a.kind,uiCategory=category,source='',verified=false;
 const air=['PLANE','HELICOPTER'].includes(a.kind),staticWeapon=a.kind==='STATIC'||m.staticWeapon===true;
 // Taru pods carry supplies/passengers but have no vehicle propulsion.
 if(/(?:^Land_Pod_Heli_Transport_04_|Taru_.*_Pod_)/i.test(id))return {category:'CARGO',uiCategory:'CARGO',categoryLabel:'Грузовые модули',buildMenu:'',classificationSource:'',classificationVerified:false};
 if(/FP5/i.test(id))category='ARTILLERY_STATIC';
 else if(a.kind==='SHIP')category='SHIP';
 else if(/lcmr|tpq.?48/i.test(id)&&!air){category='STATIC';uiCategory='RADAR';}
 else if(/radar/i.test(id)&&!air)category='RADAR';
 else if(/(?:^|_)(?:sam|hq[_-]?6a|s300|s400|patriot|nasams|buk|tor|tunguska|strela10|2s6|9k35|9k33|9k331|9k37)(?:_|[0-9]|m|$)/i.test(id))category='SAM';
 else if(/AAA_System|skynex|praetorian|antiair|anti_air|_AA_|M6LineBacker|M163|zsu|zu23|zu_23|vulcan|avenger|gepard|shilka|tigris|cheetah/i.test(id))category='AAA';
 else if(/mlrs|m270|bm21|bm_21|grad|himars|m142/i.test(text))category='MLRS';
 else if(m.artillery)category=staticWeapon?'ARTILLERY_STATIC':'ARTILLERY_SP';
 else if(a.isUav&&air)category='UAV';
 else if(/shturm|khriz|9p149|9p157|brdm2_atgm/i.test(text)){category='CAR';uiCategory='ATGM';source=sources.russian;}
 else if(/(?:^|_)(?:BMP|BMD|FV510|M2A2|M2A3|M2A4|M3A2|M3A3|ACV300.*M242|T15)|Warrior|Bradley|CV90|Badger/i.test(id)){category='APC';uiCategory='IFV';source=/BMP|BMD/i.test(text)?sources.russian:sources.bradley;verified=true;}
 else if(/(?:^|_)(?:BTR|M113|FV432|AAV|MTLB|MT_LB|ACV300|M1126)|Bulldog|Stryker|Boxer/i.test(text)){category='APC';uiCategory='APC';source=/BTR/i.test(text)?sources.russian:sources.m113;verified=/BTR|M113|AAV|FV432/i.test(text);}
 else if(/shturm|khriz|9p149|9p157/i.test(text)){category='CAR';uiCategory='ATGM';source=sources.russian;}
 else if(/ural|truck|m1083|kamaz|zil|gaz66|landrover|hilux|uaz|jeep|offroad|pickup|suv/i.test(id))category='CAR';
 else if(/lav25/i.test(id)){category='APC';uiCategory='IFV';}
 else if(a.kind==='APC'||/hmmwv|m10[23][5689]|m11[1256][157]|maxxpro|cgrcat|ridgback|vodnik/i.test(id)){category='CAR';uiCategory=/hmmwv|hummer|m10[23][5689]|m11[1256][157]|mrap|tigr|tiger|bushmaster|dingo|oshkosh|cougar|maxxpro|cgrcat|ridgback|vodnik/i.test(text)?'ARMORED_CAR':'GROUND_OTHER';}
 if(!['IFV','APC','ATGM','ARMORED_CAR','GROUND_OTHER','RADAR'].includes(uiCategory)||category!=='APC'&&uiCategory==='APC')uiCategory=category;
 if(a.kind==='PLANE'&&category!=='UAV')uiCategory=/awacs|ec.?130|e.?3_|e.?2[cd]/i.test(text)?'AWACS':/tu.?142|p.?8a|p.?3c/i.test(id)?'PATROL_PLANE':/tu.?16|tu.?22|tu.?95|tu.?160|(?:^|_)b[-_]?52(?:_|$)/i.test(id)&&!/f.?16/i.test(id)?'BOMBER':/c_?130|c_?17|an_?12|an_?22|an_?26|il_?76|transport/i.test(id)||a.cargo>=8?'TRANSPORT_PLANE':/su.?25|a_?10|a_?7|a_?29|a_?164|su.?22|su.?34|mig.?27|yak.?38|av8|gr9|harrier|cas/i.test(id)?'CAS':/su.?35|su.?27|mig.?23|mig.?29|mig.?31|mig.?35|ef.?2000|jas.?39|t.?50|f.?4e|f.?16|f.?18|f.?14|f.?15|f.?22|f.?35|m2000|mirage|gripen|fighter/i.test(id)?'FIGHTER':'PLANE';
 if(a.kind==='HELICOPTER'&&category!=='UAV')uiCategory=/ah.?64|ah.?1[zw]?_|ah.?99|ah.?6[mj]|mh.?60.*dap|mi.?24|mi.?28|ka.?5[02]|attack/i.test(id)?'ATTACK_HELI':/ch.?47|ch.?53|mi.?6|mi.?8|mi.?17|mi.?26|uh.?60|merlin/i.test(id)||a.cargo>=8?'TRANSPORT_HELI':'UTILITY_HELI';
 if(category==='UAV')uiCategory=m.armed===true?'UAV_ARMED':m.armed===false?'UAV_RECON':'UAV_UNKNOWN';
 if(a.isUav&&!air&&!staticWeapon&&!['SAM','RADAR','ARTILLERY_STATIC','AAA'].includes(category))uiCategory='UGV';
 const buildMenu=staticWeapon||category==='RADAR'||uiCategory==='RADAR'||/FP5/i.test(id)?'DEFENSE':'';
 return {category,uiCategory,categoryLabel:labels[uiCategory]||labels[category]||category,buildMenu,classificationSource:source,classificationVerified:verified};
}
function gear(a){const uiCategory=a.uiCategory||(a.kind==='BACKPACK'?'BACKPACK':a.kind==='GLASSES'?'GLASSES':a.category==='GEAR'?'ITEM':a.kind==='MAGAZINE'?'MAGAZINE':a.category||a.kind);return {...a,uiCategory,categoryLabel:labels[uiCategory]||labels[a.kind]||uiCategory};}
function realName(a){
 const id=a.class||'';let label=a.label||id;
 // The variant remains identifiable by classname/mod; do not turn fictional
 // vanilla vehicles into an asserted exact real-world variant.
 if(/^B_merkava_mk2B$/i.test(id))return 'Merkava Mk IIB';
 if(/^B_merkava_mk2D$/i.test(id))return 'Merkava Mk IID';
 if(/^B_merkava_mk3B$/i.test(id))return 'Merkava Mk IIIB';
 if(/^CUP_B_JAS39_/i.test(id))return 'Saab JAS 39 Gripen';
 if(/^pook/i.test(label)){
  const families=[[/mig35/i,'МиГ-35'],[/an26/i,'Ан-26'],[/an24/i,'Ан-24'],[/tu16/i,'Ту-16'],[/tu22/i,'Ту-22М'],[/yak38/i,'Як-38']];
  const family=families.find(([re])=>re.test(id));if(family)return family[1];
 }
 return label.replace(/^(?:FMC|OFP|TT)\s+(?=[A-ZА-Я0-9])/,'').replace(/\bMig-(\d+)/g,'MiG-$1');
}
module.exports={labels,sources,vehicle,gear,realName};
