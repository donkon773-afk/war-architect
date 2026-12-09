private _v=_this;
if (!local _v || {_v getVariable ["WA31_loadoutApplied",false]}) exitWith {};
_v setVariable ["WA31_loadoutApplied",true,true];
// Exactly one initial loadout, including aircraft created later by Zeus.
// No loop/refill after a launch or a change of vehicle locality.
_v setPylonLoadOut [5,"WA_PylonRack_1Rnd_kh47m2",false,[-1]];
