from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
M=ROOT/'missions/Australia2038.australia'
def edit(rel,old,new):
 p=M/rel;s=p.read_text(encoding='utf-8-sig');assert old in s,(rel,old[:60]);p.write_text(s.replace(old,new,1),encoding='utf-8')
p=M/'config/dialogs.hpp'
s=p.read_text(encoding='utf-8')
s=s.replace('import RscButton;', 'import RscButton;\nimport RscEdit;\nimport RscCombo;')
s=s.replace('safeZoneH * 0.18','safeZoneH * 0.30').replace('safeZoneH * 0.6','safeZoneH * 0.46')
s=s.replace('safeZoneW * 0.3"','safeZoneW * 0.32"').replace('safeZoneW * 0.46"','safeZoneW * 0.48"').replace('safeZoneW * 0.39"','safeZoneW * 0.37"')
s=s.replace('safeZoneW * 0.7"', 'safeZoneW * 0.53"')
s=s.replace('class List: RscListBox', '''class Balance: RscText {
            idc = 38005; x = "safeZoneX + safeZoneW * 0.69"; y = "safeZoneY + safeZoneH * 0.13";
            w = "safeZoneW * 0.16"; h = "safeZoneH * 0.04"; style = 1;
            colorText[] = {0.64,0.88,0.75,1}; text = "";
        };
        class TabOps: RscButton {
            idc = 38021; x = "safeZoneX + safeZoneW * 0.15"; y = "safeZoneY + safeZoneH * 0.185";
            w = "safeZoneW * 0.132"; h = "safeZoneH * 0.045"; text = "Операции";
            action = "['OPS'] call A38_fnc_terminalTab";
        };
        class TabBuy: TabOps {idc = 38022; x = "safeZoneX + safeZoneW * 0.292"; text = "Снабжение"; action = "['BUY'] call A38_fnc_terminalTab";};
        class TabBuild: TabOps {idc = 38023; x = "safeZoneX + safeZoneW * 0.434"; text = "Строительство"; action = "['BUILD'] call A38_fnc_terminalTab";};
        class TabTravel: TabOps {idc = 38024; x = "safeZoneX + safeZoneW * 0.576"; text = "Переброска"; action = "['TRAVEL'] call A38_fnc_terminalTab";};
        class TabServices: TabOps {idc = 38025; x = "safeZoneX + safeZoneW * 0.718"; text = "Поддержка"; action = "['SERVICES'] call A38_fnc_terminalTab";};
        class Search: RscEdit {
            idc = 38004; x = "safeZoneX + safeZoneW * 0.15"; y = "safeZoneY + safeZoneH * 0.245";
            w = "safeZoneW * 0.32"; h = "safeZoneH * 0.04"; text = "";
            tooltip = "Поиск задания или модели техники; пустая строка — весь список";
            onKeyUp = "uiNamespace setVariable ['A38_TERM_SEARCH', toLower ctrlText (_this select 0)]; [] call A38_fnc_terminalFill; false";
        };
        class StatusFilter: RscCombo {
            idc = 38006; x = "safeZoneX + safeZoneW * 0.48"; y = "safeZoneY + safeZoneH * 0.245";
            w = "safeZoneW * 0.37"; h = "safeZoneH * 0.04";
            onLBSelChanged = "uiNamespace setVariable ['A38_TERM_FILTER', _this select 1]; [] call A38_fnc_terminalFill";
        };
        class List: RscListBox''')
s=s.replace('onLBSelChanged = "[] call A38_fnc_terminalSelect";', 'onLBSelChanged = "[] call A38_fnc_terminalSelect";\n            onLBDblClick = "[1] call A38_fnc_terminalButton";')
# Restore bottom button x positions changed by broad info-width substitution.
s=s.replace('class B3: B1 { idc = 38013; x = "safeZoneX + safeZoneW * 0.37";', 'class B3: B1 { idc = 38013; x = "safeZoneX + safeZoneW * 0.39";')
p.write_text(s,encoding='utf-8')
edit('functions/interface/fn_terminal.sqf','[] call A38_fnc_terminalFill;', '''uiNamespace setVariable ["A38_TERM_SEARCH", ""];
uiNamespace setVariable ["A38_TERM_FILTER", 0];
private _filter = (findDisplay 38000) displayCtrl 38006;
{_filter lbAdd _x;} forEach ["Все доступные операции", "Основная сюжетная ветка", "Принятые задания", "Архив операций"];
_filter lbSetCurSel 0;
[] call A38_fnc_terminalFill;''')
edit('functions/interface/fn_terminalFill.sqf','private _ops = missionNamespace', '''private _query = uiNamespace getVariable ["A38_TERM_SEARCH", ""];
private _filter = uiNamespace getVariable ["A38_TERM_FILTER", 0];
(_d displayCtrl 38006) ctrlShow (_mode == "OPS" && {_stage == 0});
(_d displayCtrl 38005) ctrlSetText format ["%1 ОС", round ([] call A38_fnc_myFunds)];
{
    (_d displayCtrl (38021 + _forEachIndex)) ctrlSetTextColor (if (_mode == _x) then {[0.64,0.88,0.75,1]} else {[0.85,0.88,0.9,1]});
} forEach ["OPS","BUY","BUILD","TRAVEL","SERVICES"];
private _ops = missionNamespace''')
edit('functions/interface/fn_terminalFill.sqf','} forEach _ops;', '''} forEach (_ops select {
                switch (_filter) do {
                    case 1: {(_x select OP_CAT) == "MAIN" && {(_x select OP_STATE) == "ACTIVE"}};
                    case 2: {[_uid,"ACCEPTED"] in (_x select OP_PLAYERS) && {(_x select OP_STATE) == "ACTIVE"}};
                    case 3: {(_x select OP_STATE) != "ACTIVE"};
                    default {(_x select OP_STATE) == "ACTIVE"};
                }
            });''')
edit('functions/interface/fn_terminalFill.sqf','switch (_stage) do {', 'switch (if (_query != "") then {3} else {_stage}) do {')
edit('functions/interface/fn_terminalFill.sqf','            case 2: {\n                private _kind', '''            case 3: {
                {call _addAsset;} forEach (_catalog select {(toLower (_x select 1) find _query) >= 0});
                _buttons = ["Купить", "", "", "", ""];
            };
            case 2: {
                private _kind''')
edit('functions/interface/fn_terminalFill.sqf','if (lbSize _list > 0) then { _list lbSetCurSel 0; };', '''if (_query != "" && {_mode != "BUY"}) then {
    for "_i" from (lbSize _list - 1) to 0 step -1 do {
        if ((toLower (_list lbText _i) find _query) < 0) then {_list lbDelete _i;};
    };
};
(_d displayCtrl 38011) ctrlEnable (lbSize _list > 0);
if (lbSize _list > 0) then { _list lbSetCurSel 0; } else {
    (_d displayCtrl 38003) ctrlSetStructuredText parseText (if (_query != "") then {
        "Ничего не найдено. Очистите строку поиска или смените раздел."
    } else {if (_mode == "OPS") then {"В этом фильтре пока нет заданий. Выберите «Все доступные операции». Штаб обновляет список по ходу кампании."} else {"В этом разделе пока нет доступных записей. Проверьте другие вкладки."}});
};''')
edit('functions/interface/fn_terminalSelect.sqf','private _detail = if (_class == "") then { "" } else { format ["<br/><t color=\'#9aa7ad\'>Класс: %1</t>", _class] };', '''private _detail = if (_funds < _price) then {"<br/><t color='#dfae7c'>Не хватает очков снабжения</t>"} else {"<br/><t color='#a4dfc0'>Доступно для заказа</t>"};
                (_d displayCtrl 38011) ctrlEnable (_funds >= _price);''')
edit('initPlayerLocal.sqf','Сержант ССО. Ноутбук в штабе и полевая рация','Меню действий → Планшет ССО: задания, закупка, базы')
