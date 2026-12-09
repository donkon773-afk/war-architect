// Common orders work immediately without a bridge. Only one unambiguous intent is accepted.
params [["_text", "", [""]]];
private _lower = toLower _text;
if ((_lower find "?") >= 0) exitWith {"NONE"};
private _words = _lower splitString " ,.!?:-";
private _normal = _words joinString " ";
if ((["не стрелять", "огонь не открывать", "не открывать огонь"] findIf {(_normal find _x) >= 0}) >= 0) exitWith {"CEASE"};
if ((_words findIf {_x in ["не", "нельзя", "кроме", "затем", "потом", "если", "вижу", "наблюдаю", "противник", "контакт", "почему", "как"]}) >= 0) exitWith {"NONE"};
private _rules = [
    ["HOLD", ["стой", "стоп", "замр", "держ", "останов", "подожд"]],
    ["FOLLOW", ["след", "собир", "ко мне", "за мной", "в строй", "со мной", "подтян"]],
    ["MOVE", ["выдвиг", "выдвин", "двиг", "туда", "вперёд", "вперед", "перемест", "заним", "перей", "идите", "займ"]],
    ["COVER", ["прикр", "оборону"]],
    ["STEALTH", ["скрыт", "тихо", "осторожн"]],
    ["CEASE", ["прекрати", "не стрелять", "огонь прекрат", "огня"]],
    ["FIRE", ["открой", "открыть огонь", "свободный огонь", "стреля"]],
    ["BOARD", ["садит", "погруз", "посадк", "в машину"]],
    ["EXIT", ["спеш", "выходите", "покиньте", "пешком"]],
    ["REPORT", ["долож", "доклад", "статус", "состояние", "как вы"]]
];
private _found = _rules select {
    (_x select 1) findIf {
        private _stem = _x;
        if ((_stem find " ") >= 0) then {(_normal find _stem) >= 0} else {(_words findIf {(_x find _stem) == 0}) >= 0}
    } >= 0
};
if (count _found == 1) then {(_found select 0) select 0} else {"NONE"}
