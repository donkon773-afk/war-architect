from pathlib import Path
M = Path('C:/Users/Admin/Architect War/missions/Australia2038.australia')
J = Path('C:/Users/Admin/Desktop/ИИ/JevLuna_Commander')
def edit(p, old, new):
    s = p.read_text(encoding='utf-8-sig')
    assert old in s, (str(p), old[:90])
    p.write_text(s.replace(old, new, 1), encoding='utf-8')

edit(M/'description.ext', '    rpEnabled = 1;', '''    rpEnabled = 1;
    rpMissionActions = 1;
    rpSemantic = 1;
    rpSignalOpen = "A38_fnc_sofRadioOpen";''')
edit(M/'config/functions.hpp', 'class buyCatalog {};', 'class buyCatalog {};\n            class shopCategory {};')
edit(M/'config/functions.hpp', 'class sofRadioClient {};', 'class sofRadioClient {};\n            class sofRadioOpen {};')
(M/'functions/sofRadio/fn_sofRadioOpen.sqf').write_text('''// Contact receiver and mission frequencies, reached from the single radio window.
if (!hasInterface) exitWith {};
uiNamespace setVariable ["A38_RADIO_AIM", screenToWorld [0.5, 0.5]];
uiNamespace setVariable ["A38_RADIO_FOCUS", cursorObject];
createDialog "A38_FieldRadio";
''', encoding='utf-8')
p=M/'functions/sofRadio/fn_sofRadioClient.sqf'
s=p.read_text(encoding='utf-8-sig');start=s.index('_unit addAction');end=s.index('_unit addAction ["Перехватить')
s=s[:start]+'''_unit addAction ["<t color='#a4dfc0'>Рация</t>", {
    if (!isNil "JLC_fnc_radioOpen" && {(["A38_MACS", 1] call BIS_fnc_getParamValue) == 1}) then {
        ["SQUAD"] call JLC_fnc_radioOpen;
    } else { [] call A38_fnc_sofRadioOpen; };
}, nil, 0.3, false, true, "", "alive _this && {([_this] call A38_fnc_sofRadioKit) find true >= 0}"];
_unit addAction ["Разговор с персонажем", {
    if (!isNil "JLC_fnc_radioOpen" && {(["A38_MACS", 1] call BIS_fnc_getParamValue) == 1}) then {
        ["NPC"] call JLC_fnc_radioOpen;
    } else {
        [player, "TALK", 0, "", [], cursorObject] remoteExecCall ["A38_fnc_sofRadioAction", 2];
    };
}, nil, 0.25, false, true, "", "alive _this"];
''' +s[end:];p.write_text(s,encoding='utf-8')
edit(J/'addons/JLC_Core/functions/rp/fn_rpClient.sqf', '    private _distance =', '''    if (["rpMissionActions", false] call JLC_fnc_setting) exitWith {};
    if (_unit getVariable ["JLC_rpActionsAdded", false]) exitWith {};
    _unit setVariable ["JLC_rpActionsAdded", true];
    private _distance =''')
# Legacy frequency UI also routes freely typed text through the same semantic RP path.
edit(M/'functions/sofRadio/fn_sofRadioPanel.sqf', '    private _raw =', '''    if (_mode == "ORDER" && {!isNil "JLC_fnc_rpRequest"} && {(["A38_MACS", 1] call BIS_fnc_getParamValue) == 1}) exitWith {
        private _text = ctrlText _input;
        if (_text == "") exitWith {_help ctrlSetStructuredText parseText "Напишите фразу для отделения.";};
        [player, objNull, "SQUAD", _text, uiNamespace getVariable ["A38_RADIO_AIM", []], uiNamespace getVariable ["A38_RADIO_FOCUS", objNull]]
            remoteExecCall ["JLC_fnc_rpRequest", 2];
        closeDialog 0;
    };
    private _raw =''')
edit(M/'functions/sofRadio/fn_sofRadioPanel.sqf', 'Без позывного — всему отряду. Можно:', 'Пишите своими словами: LLM различает беседу и приказ. Без адресата — всему отряду. Примеры:')
p=J/'addons/JLC_Core/functions/rp/fn_rpRequest.sqf'
edit(p, 'private _fireActions =', 'private _semantic = ["rpSemantic", false] call JLC_fnc_setting;\nprivate _fireActions =')
edit(p, 'if ((_allowed findIf {_x in _fireActions}) >= 0 && {', 'if (!_semantic && {(_allowed findIf {_x in _fireActions}) >= 0} && {')
edit(p, '    "target", _target,', '    "target", _target,\n    "semantic", _semantic,')
p=J/'bridge/rp.js'
edit(p, '    custom,\n    squad:', '    custom,\n    semantic: p.semantic === true,\n    squad:')
edit(p, '  "Выбери action из', '''  "Определи intent по смыслу всей реплики: order (просьба выполнить доступное действие сейчас), conversation (обычная беседа), report (донесение), conditional (будущее условие), unclear (непонятно). Вежливая просьба или вопрос могут быть приказом: «Не могли бы вы остаться здесь?» — HOLD. Отрицание действия не разрешает его выполнять. Для conditional не выполняй действие немедленно: уточни текущую задачу. Позывной и специальная формулировка не обязательны: адресаты уже указаны в данных.",
  "В свободной беседе обсуждай интересы, быт, мысли и настроение персонажа. Можно задать уместный встречный вопрос. Не отвечай «нет сведений» на бытовую тему. Держись характера и истории разговора; не выдумывай военные сведения, события миссии или меняющуюся биографию.",
  "Выбери action из''')
edit(p, 'required: ["say", "action", "mood"],', 'required: ["say", "action", "mood", "intent"],')
edit(p, '        say: { type: "string" },', '        intent: { type: "string", enum: ["order", "conversation", "report", "conditional", "unclear"] },\n        say: { type: "string" },')
edit(p, '  const action = r.actions.includes(proposed) ? proposed : "NONE";', '''  const actionable = !r.semantic || data?.intent === "order" ||
    (data?.intent === "report" && proposed === "CMD_FORWARD" && r.target === "COMMAND");
  const action = actionable && r.actions.includes(proposed) ? proposed : "NONE";''')
edit(p, 'if (COMMANDS[action] && QUESTION.test(r.text))', 'if (!r.semantic && COMMANDS[action] && QUESTION.test(r.text))')
edit(p, 'if (COMMANDS[action] && action !== "HOLD_FIRE"', 'if (!r.semantic && COMMANDS[action] && action !== "HOLD_FIRE"')
edit(p, 'if (FIRE_ACTIONS.includes(action) &&', 'if (!r.semantic && FIRE_ACTIONS.includes(action) &&')
# When semantic RPC is configured, a failed model must not fall back to keyword execution.
edit(p, 'function rpFallback(r, history = []) {', '''function rpFallback(r, history = []) {
  if (r.semantic) return {say: "Связь с ИИ временно недоступна. Повторите фразу после восстановления связи.", action: "NONE", mood: "calm", source: "SCRIPT"};''')

# Discover all public WEST assets, retaining the familiar origin tabs.
edit(M/'functions/sofLogistics/fn_sofLogisticsInit.sqf', 'private _catalog = call A38_fnc_buyCatalog;', '''private _mapped = [];
{_mapped append (_x select 2);} forEach A38_SHOP_FACTIONS;
private _other = [];
{
    private _fac = toLower getText (_x >> "faction");
    if !(_fac in _mapped) then {_other pushBackUnique _fac;};
} forEach ("getNumber (_x >> 'side') == 1 && {getNumber (_x >> 'scope') == 2 || {getNumber (_x >> 'scopeCurator') == 2}}" configClasses (configFile >> "CfgVehicles"));
if (count _other > 0) then {A38_SHOP_FACTIONS pushBack ["ALLIED", "Остальные союзные фракции", _other];};
private _catalog = call A38_fnc_buyCatalog;''')
p=M/'functions/players/fn_buyCatalog.sqf'
edit(p, '"getNumber (_x >> \'scope\') == 2 &&', '"(getNumber (_x >> \'scope\') == 2 || {getNumber (_x >> \'scopeCurator\') == 2}) &&')
edit(p, '|| {getNumber (_x >> "transportSoldier") >= 8}', '|| {_class isKindOf "Truck_F" && {getNumber (_x >> "transportSoldier") >= 8}}')
edit(p, '        private _price =', '''        _kind = [_kind, _class, _name, getNumber (_x >> "artilleryScanner")] call A38_fnc_shopCategory;
        private _price =''')
edit(p, '            case "PLANE": { 2100 };', '''            case "MLRS": { 1900 };
            case "ARTILLERY": { if (_class isKindOf "StaticWeapon") then {350} else {1500} };
            case "AA": { 1250 };
            case "PLANE": { 2100 };''')
edit(p, '        _rows pushBack', '''        private _factionName = getText (configFile >> "CfgFactionClasses" >> getText (_x >> "faction") >> "displayName");
        _desc = _factionName + ". " + _desc + " Модель: " + _class;
        _rows pushBack''')
edit(M/'functions/interface/fn_terminalFill.sqf', '["ARMOR", "Бронетехника и артиллерия"],', '["ARMOR", "Бронетехника"], ["MLRS", "РСЗО"], ["ARTILLERY", "Артиллерия и миномёты"], ["AA", "ПВО и радары"],')
(M/'functions/players/fn_shopCategory.sqf').write_text('''/* Public mod inheritance is often generic (HIMARS is a truck). Match the model
   and its visible name before accepting that fallback. Pure: tested in SQF-VM. */
params ["_base", "_class", "_name", ["_artillery", 0]];
if (_base in ["INF", "PLANE", "HELI", "UAV"]) exitWith {_base};
private _text = " " + (((toLower (_class + " " + _name)) splitString "_-()./") joinString " ") + " ";
private _has = {params ["_tokens"]; (_tokens findIf {_text find _x >= 0}) >= 0};
if ([["himars", "mlrs", "m270", "m142", "rm70", "rm 70", "bm21", "bm 21", " рсзо", " рсзв", " град", " grad ", " ракетная система залпового"]] call _has) exitWith {"MLRS"};
if ([[" antiair", " anti air", " air defense", " air defence", " зенит", " пво", " радар", " radar", " gepard", " гепард", " avenger", " vulcan", " patriot", " nasams", " chaparral", " crotale", " roland", " tunguska", " shilka", " zsu", " zu23", " zu 23", " lav ad", " lavad", " m163", " m6a", " m1097", " c ram", " cram", " praetorian", " centurion", " spartan", " sam ", " sam0", " aaa ", " aa ", " sam system", " radar system"]] call _has) exitWith {"AA"};
if (_artillery == 1 || {[[" howitzer", " гаубиц", " мином", " mortar", " m109", " m777", " m119", " m198", " m1129", " paladin", " caesar", " pzh", " archer", " artillery", " артиллер", " 2s1 ", " 2s3 ", " 2s19 "]] call _has}) exitWith {"ARTILLERY"};
if (_base in ["LIGHT", "SUPPORT"] && {[[" apc ", " ifv ", " бтр", " бмп", " btr", " bmp", " bradley", " stryker", " lav25", " lav 25", " m113", " m1126", " m1128", " m1134", " warrior", " puma", " boxer"]] call _has}) exitWith {"ARMOR"};
_base
''',encoding='utf-8')
print('Patched mission routing, semantic RP, and catalog discovery/classification')
