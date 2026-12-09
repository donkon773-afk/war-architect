/*
    AWX_fnc_missionProgress  (server)
    Short progress text of an active mission for the officer's menu.

    Arguments: 0 <HASHMAP> mission
    Return: <STRING>
*/
params ["_hm"];
private _type = _hm get "type";
call {
    if (_type == "capture") exitWith { "зона ещё не взята" };
    if (_type == "recon") exitWith { format ["в зоне %1 из %2 с", round (_hm get "present"), round (_hm get "need")] };
    if (_type == "hunt") exitWith { format ["убито %1 из %2", _hm get "kills", round (_hm get "need")] };
    if (_type == "delivery") exitWith {
        private _cargo = _hm get "cargo";
        if (isNull _cargo || {!alive _cargo}) then { "грузовик потерян" } else { format ["до цели %1 м", round (_cargo distance2D (_hm get "pos"))] }
    };
    ""
}
