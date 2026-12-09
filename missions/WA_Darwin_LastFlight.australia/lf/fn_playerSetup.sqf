if (!hasInterface || {isNull player}) exitWith {};
player enableFatigue false;
player setUnitTrait ["Medic",true];
player setUnitTrait ["Engineer",true];
for "_i" from 1 to 4 do {player addItem "FirstAidKit";};
player linkItem "ItemGPS";
[] spawn {
 waitUntil {sleep 0.2; !isNil "LF_transport"};
 if (player distance LF_transport < 160 && {vehicle player isEqualTo player}) then {
  if (player isEqualTo LF_player1 && {isNull driver LF_transport}) then {player moveInDriver LF_transport;} else {player moveInCargo LF_transport;};
 };
};
player setVariable ["BIS_enableRandomization",false];
if (isNil "LF_diaryCreated") then {
 LF_diaryCreated = true;
 player createDiaryRecord ["Diary",["Управление и спасение","Меню действий у раненого: оказать помощь. У ноутбука в порту: изучить приказы. У медицинской машины: выбрать путь колонны. У миномёта: вывести из строя.<br/><br/>Спасённые раненые едут в медицинской машине. При её потере выжившие переходят в ваше отделение. У C-17 они садятся на борт автоматически. Штатные команды Arma 3 управляют вашим отделением.<br/><br/>Одиночная игра: сохранения включены, контрольные точки создаются после этапов. Клавиша U — переключение на доступного бойца. Кооператив: до 8 игроков и возрождение у точки сбора.<br/><br/>Радио союзников озвучено; китайские перехваты имеют русские субтитры. Динамические реплики LLM появляются отдельными перехватами. При недоступности модели подразделения сохраняют обычное управление ИИ."]];
 player createDiaryRecord ["Diary",["Приказ","Вымышленный октябрь 2028. США и Австралия воюют с Китаем после эскалации у Тайваня. Китайский рейд угрожает Дарвину.<br/><br/>Вы — командир отделения US Marine Corps в совместной группировке. Задача: открыть дорогу, взять порт, затем обеспечить эвакуацию раненых с RAAF Base Darwin. C-17 и наземные машины предоставлены США. Все страны и вооружённые силы настоящие, события вымышлены."]];
};
