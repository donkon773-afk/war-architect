/*
    AWX_fnc_missionNpcActions  (every client, JIP on the officer object; from AWX_fnc_missionNpc)
    Adds "Получить задание…" to the officer for players of the scenario side within 6 m.
    The server answers with the offers (AWX_fnc_missionOffers -> AWX_fnc_missionShow).

    Arguments: 0 <OBJECT> officer
*/
params [["_npc", objNull, [objNull]]];
if (!hasInterface || {isNull _npc}) exitWith {};
_npc addAction [
    "<t color='#ffd166'>Получить задание…</t>",
    { [player] remoteExec ["AWX_fnc_missionOffers", 2] },
    nil, 6, true, true, "",
    "alive _target && {(_this distance _target) < 6} && {[_this] call AWX_fnc_isPlayerFactionUnit}",
    6
];
