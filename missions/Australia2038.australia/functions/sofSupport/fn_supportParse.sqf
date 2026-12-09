/*
    A38_fnc_supportParse — one report or support request out of free text. Pure.
    The radio without an LLM and a safety net behind it. A question, a negated verb or two different
    requests in one line give NONE: headquarters does not guess. Words after "по", "на", "против" name
    the target, not the support. Stems are lower case and match the start of a word.
    With the flag the player has already said he asks for support: a bare noun names what he wants, and only
    a verb of seeing still gives REPORT, so the caller can send him to the right mode.

    Params: 0 STRING text, 1 BOOL the words are a request (default false)
    Returns: [intent, kind]; intent REPORT, SQUAD, ARMOR, ARTY, MLRS, CAS, INTERCEPT, NONE;
             kind INF, ARM, AIR, AD, ARTY, LOG or "", set for REPORT only
*/
params [["_text", "", [""]], ["_request", false, [false]]];
// Capitals by hand: what toLower does to Cyrillic depends on a flag this pure function may not set.
private _lower = toLower toString ((toArray _text) apply { if (_x >= 1040 && {_x <= 1071}) then { _x + 32 } else { if (_x == 1025) then { 1105 } else { _x } } });
if ((_lower find "?") >= 0) exitWith { ["NONE", ""] };
private _words = _lower splitString " ,.!:;()/-";

private _begins = {
    params ["_list", "_stems"];
    _list findIf {
        private _word = _x;
        (_stems findIf { (_word find _x) == 0 }) >= 0
    }
};
private _untilTarget = {
    private _out = [];
    { if (_x in ["по", "на", "против"]) exitWith {}; _out pushBack _x; } forEach _this;
    _out
};

private _ask = ["запрашива", "запрос", "прошу", "просим", "нуж", "надо", "дайте", "дай", "пришли", "вышл",
    "отправ", "вызыва", "требу", "подкин", "накрой", "накрыть", "ударь", "ударит", "бейте", "работайте"];
private _see = ["вижу", "видим", "виден", "видна", "видно", "видны", "наблюда", "замет", "замеч", "обнаруж", "засек", "засёк",
    "доклад", "доношу", "донесени", "контакт", "противник", "враг", "идут", "идёт", "едут", "едет", "стоят", "стоит",
    "летят", "летит", "пролет", "прошл", "движ", "обстрелива"];
private _keys = [
    ["MLRS", ["рсзо", "град", "ураган", "смерч", "хаймарс", "реактивн", "ракет"]],
    ["INTERCEPT", ["перехват", "истребит"]],
    ["CAS", ["штурмовик", "штурмовую", "авиа", "самолёт", "самолет", "вертолёт", "вертолет", "бомб"]],
    ["ARTY", ["артилл", "арту", "арта", "арты", "артудар", "батаре", "гаубиц", "миномёт", "миномет", "снаряд", "огонь", "огня", "огнём", "огнем"]],
    ["ARMOR", ["брон", "танк", "бмп", "бтр", "тяжёл", "тяжел"]],
    ["SQUAD", ["отделен", "пехот", "подкреплен", "подмог", "резерв", "бойц", "людей", "групп", "солдат"]]
];
private _kinds = [
    ["AD", ["пво", "зенит", "зрк", "зсу", "рлс", "радар"]],
    ["ARTY", ["артилл", "арту", "арта", "арты", "батаре", "гаубиц", "миномёт", "миномет", "рсзо", "град"]],
    ["AIR", ["самолёт", "самолет", "вертолёт", "вертолет", "авиа", "штурмовик", "истребит", "бомбард", "дрон", "бпла", "беспилот", "борт"]],
    ["ARM", ["танк", "брон", "бмп", "бтр", "тяжёл", "тяжел", "техник"]],
    ["LOG", ["грузовик", "колонн", "машин", "снабжен", "склад", "цистерн", "топлив", "конво"]],
    ["INF", ["пехот", "бойц", "солдат", "ополчен", "патрул", "отряд", "дозор", "диверсант"]]
];

if (({ _x in ["отставить", "отбой", "отмена", "отменяю"] } count _words) > 0) exitWith { ["NONE", ""] };
private _denied = false;
{
    if (_x == "не" && {([[_words param [_forEachIndex + 1, ""]], _ask + _see] call _begins) >= 0}) then { _denied = true; };
} forEach _words;
if (_denied) exitWith { ["NONE", ""] };

private _named = {
    private _list = _this;
    (_keys select { ([_list, _x select 1] call _begins) >= 0 }) apply { _x select 0 }
};

private _at = [_words, _ask] call _begins;
if (_at < 0) then { _at = _words find "удар"; };
if (_at >= 0) exitWith {
    private _wanted = (_words select [_at + 1, count _words]) call _untilTarget;
    if (count _wanted == 0) then { _wanted = _words call _untilTarget; };
    private _found = _wanted call _named;
    if (count _found == 1) then { [_found select 0, ""] } else { ["NONE", ""] }
};

private _kind = "";
{ if (([_words, _x select 1] call _begins) >= 0) exitWith { _kind = _x select 0; }; } forEach _kinds;
if (([_words, _see] call _begins) >= 0) exitWith { ["REPORT", _kind] };

// No verb at all: "артиллерия по квадрату", "рсзо", "подкрепление" ask for it, a bare noun reports it.
private _bare = [];
if (_request) then {
    _bare = (_words call _untilTarget) call _named;
    if (count _bare == 0) then { _bare = _words call _named; };
} else {
    if ("по" in _words) then { _bare = ((_words call _untilTarget) call _named) - ["ARMOR", "SQUAD"]; };
    if (([_words, ["рсзо", "перехватчик", "подкреплен", "подмог"]] call _begins) >= 0) then { _bare = _words call _named; };
};
if (count _bare == 1) exitWith { [_bare select 0, ""] };
if (_request) exitWith { ["NONE", ""] };
if (_kind != "") exitWith { ["REPORT", _kind] };
["NONE", ""]
