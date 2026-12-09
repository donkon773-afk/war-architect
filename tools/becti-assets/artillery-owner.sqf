/* Pure artillery owner by configuration; fails closed. "NONE" until the VCOM
   policy is confirmed and, with VCOM loaded, while VCM_ARTYENABLE is anything
   but a boolean (unset/not yet initialised). "VCOM" while it is true. "WA"
   only when VCOM is absent, or when it was an explicit false in this and the
   previous cycle, so a setting still settling never hands fire to War
   Architect. War Architect never changes the VCOM setting. */
params ["_policyReady","_vcomLoaded","_vcomArtillery","_previousArtillery"];
if !(_policyReady isEqualTo true) exitWith {"NONE"};
if (!_vcomLoaded) exitWith {"WA"};
if (_vcomArtillery isEqualTo true) exitWith {"VCOM"};
if (_vcomArtillery isEqualTo false && {_previousArtillery isEqualTo false}) exitWith {"WA"};
"NONE"
