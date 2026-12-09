/*
    AWX_fnc_nativeCheck
    Called at the top of the A3A_fnc_checkWinCondition / A3A_fnc_checkLossCondition
    overrides when CfgWarArchitectAWX exists. Decides whether the unmodified A3U body
    runs afterwards.

    Arguments: 0: <STRING> "win" | "loss"
    Return: <BOOL> true = run the A3U body (rebel players, native rule enabled)

    - Conditions.nativeVictory / nativeDefeat = 0: native rule is off -> false.
    - playerSide = rebels: native rule unchanged -> true (A3U ends with its own screens).
    - playerSide = occupants | invaders (server only): the rule is evaluated by
      AWX_fnc_nativeState and the result inverted: native rebel victory -> AWX_Lose,
      native rebel loss -> AWX_Win. Returns false.
    Custom outcomes and timeLimit are evaluated by AWX_fnc_conditionsLoop every 60 s.
*/
params [["_mode", "win", [""]]];

if (!isNil "AWX_ended") exitWith { false };

private _native = if (_mode == "win") then {
    [["Conditions", "nativeVictory"], 1] call AWX_fnc_cfg
} else {
    [["Conditions", "nativeDefeat"], 1] call AWX_fnc_cfg
};

private _playerSide = toLowerANSI (["playerSide", "rebels"] call AWX_fnc_cfg);
private _rebelPlayers = !(_playerSide in ["occupants", "invaders"]);

if (_native != 1) exitWith {
    if (hasInterface && {_mode == "win"} && {!isServer}) then {
        ["Antistasi Architect", "Штатные условия победы отключены сценарием. Цели сценария проверяются сервером каждую минуту."] call A3A_fnc_customHint;
    };
    false
};

if (_rebelPlayers) exitWith { true };

// Player-as-faction: inverted native rule, decided on the server only
if (!isServer) exitWith { false };
if ([_mode] call AWX_fnc_nativeState) then {
    if (_mode == "win") then {
        [false, "Повстанцы выполнили штатное условие победы."] call AWX_fnc_endMission;
    } else {
        [true, "Повстанцы потерпели поражение по штатному условию."] call AWX_fnc_endMission;
    };
};
false
