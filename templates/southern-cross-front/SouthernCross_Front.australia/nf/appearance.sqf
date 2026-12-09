// Моды BMS Female Civilians и Max Women: полный набор европейских обликов для горожанок, по роду занятий — для людей дела.
NF_femaleCivClasses = ["woman_damsel","woman_damsel_2","woman_damsel_3","woman_damsel_4","woman_damsel_5",
    "woman_baker_01","woman_baker_02","woman_baker_03","woman_baker_04","woman_baker_05",
    "woman_baker_casual_01","woman_baker_casual_02","woman_baker_casual_03","woman_baker_casual_04","woman_baker_casual_05",
    "woman_ensler","woman_ensler_casual","woman_farmwife","woman_housewife","woman_secretary","woman_sport","woman_valentina","woman_wife","woman_worker",
    "Max_woman1","Max_woman2","Max_woman3","Max_woman4","Max_woman5"] select {isClass (configFile >> "CfgVehicles" >> _x)};
NF_femaleByGroup = createHashMapFromArray [
    ["press",["woman_ensler_casual","woman_damsel_4","woman_damsel_5","Max_woman4","woman_sport"]],
    ["med",["woman_worker","woman_damsel_2","woman_baker_casual_02","Max_woman4"]],
    ["gov",["woman_secretary","woman_ensler","woman_valentina","Max_woman5"]],
    ["opp",["woman_secretary","woman_ensler_casual","woman_valentina"]],
    ["law",["woman_valentina","woman_wife","woman_secretary"]],
    ["civ",["woman_farmwife","woman_housewife","woman_wife","woman_baker_01","woman_baker_casual_04","woman_worker"]]
];
NF_fnc_storyWoman = {
    params ["_group","_seed"];
    private _l = (NF_femaleByGroup getOrDefault [_group,[]]) select {isClass (configFile >> "CfgVehicles" >> _x)};
    if (_l isEqualTo []) then {_l = NF_femaleCivClasses};
    if (_l isEqualTo []) exitWith {""};
    _l select (_seed mod count _l)
};
// Модели BMS ходят своими анимациями и не садятся в технику: тем, кого придётся везти, даём обычный скелет (Max Women).
NF_fnc_rideBody = {
    params ["_cls", ["_seed", 0]];
    private _cfg = configFile >> "CfgVehicles" >> _cls;
    if (getText (_cfg >> "moves") != "BMS_A2_CfgMovesWomen") exitWith { _cls };
    private _l = ["Max_woman4", "Max_woman5", "Max_woman2", "Max_woman1", "Max_woman3"] select { isClass (configFile >> "CfgVehicles" >> _x) };
    if (_l isEqualTo []) exitWith { _cls };
    _l select (_seed mod count _l)
};
NF_femaleMilClasses = ["Max_woman_soldier4","Max_woman_soldier2","Max_woman_soldier1"] select {isClass (configFile >> "CfgVehicles" >> _x)};
NF_femaleVoices = ["rhs_Female01ENG","CUP_D_Female01_EN","CUP_D_Female02_EN","CUP_D_Female01_CZ","CUP_D_Female01_RU"] select {isClass (configFile >> "CfgVoice" >> _x)};
NF_fnc_applyAppearance = {
    params ["_u","_face","_voice"];
    if (isNull _u || {isRemoteExecuted && {remoteExecutedOwner > 2}}) exitWith {};
    if (_face != "") then {_u setFace _face};
    if (_voice != "") then {_u setSpeaker _voice};
};
NF_fnc_femaleVoice = {
    params ["_u","_id"];
    if (!isServer || {isRemoteExecuted && {remoteExecutedOwner > 2}} || {isNull _u}) exitWith {};
    private _maxWoman = (toLower typeOf _u) find "max_" == 0;
    if (_maxWoman) then {_u setVariable ["not_Random",true,true]};
    private _seed = [_id,4] call NF_fnc_talkHash;
    private _face = "";
    if (_maxWoman) then {
        private _choice = format ["max_female%1",1 + (_seed mod 12)];
        if (isClass (configFile >> "CfgFaces" >> "Man_A3" >> _choice)) then {_face = _choice};
    };
    private _voice = if (NF_femaleVoices isEqualTo []) then {""} else {NF_femaleVoices select (_seed mod count NF_femaleVoices)};
    _u setVariable ["NF_femalePresentation",[_face,_voice],true];
    [_u,_face,_voice] call NF_fnc_applyAppearance;
    [_u,_face,_voice] spawn {
        params ["_unit","_appearance","_radioVoice"];
        sleep 0.3;
        if (!isNull _unit) then {
            [_unit,_appearance,_radioVoice] call NF_fnc_applyAppearance;
            [_unit,_appearance,_radioVoice] remoteExecCall ["NF_fnc_applyAppearance",-2,_unit];
        };
    };
};
if (hasInterface) then {
    [] spawn {
        waitUntil {uiSleep 0.5; !isNull player};
        {
            private _appearance = _x getVariable ["NF_femalePresentation",[]];
            if (_appearance isNotEqualTo []) then {([_x] + _appearance) call NF_fnc_applyAppearance};
        } forEach allUnits;
    };
};
NF_fnc_civBody = {
    params ["_female",["_seed",0]];
    if (_female && {NF_femaleCivClasses isNotEqualTo []}) exitWith {NF_femaleCivClasses select (_seed mod count NF_femaleCivClasses)};
    selectRandom NF_civ_men
};
