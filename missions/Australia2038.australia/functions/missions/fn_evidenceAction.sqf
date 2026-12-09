/*
    A38_fnc_evidenceAction — client action on an evidence document.
    Params: 0 OBJECT document, 1 NUMBER evidence index
*/
params ["_obj", "_index"];
if (!hasInterface || {isNull _obj}) exitWith {};
_obj addAction ["<t color='#e0c060'>Изучить документы</t>", {
    params ["_target", "_caller", "_id", "_index"];
    _target removeAction _id;
    [_index, _caller] remoteExec ["A38_fnc_evidenceFound", 2];
}, _index, 6, true, true, "", "true", 3];
