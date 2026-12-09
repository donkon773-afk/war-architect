/* What an aircraft munition is for, read from its config: "aam", "agm", "arm", "bomb", "rocket" or "other".
   An anti-radiation missile is recognised by its seeker (passive radar and nothing else); the designation
   in the name is only a fallback for mods that describe the seeker differently. */
params["_ammo"];
if(isNil "ACW_ammoKindCache")then{ACW_ammoKindCache=createHashMap;};
private _hit=ACW_ammoKindCache get _ammo;
if(!isNil "_hit")exitWith{_hit};
private _a=configFile>>"CfgAmmo">>_ammo;
private _sim=toLower getText(_a>>"simulation");
private _types=("true"configClasses(_a>>"Components">>"SensorsManagerComponent">>"Components"))apply{toLower getText(_x>>"componentType")};
private _name=((toLower(_ammo+" "+getText(_a>>"displayName")))splitString " -_")joinString "";
private _passiveOnly="passiveradarsensorcomponent" in _types && {!("activeradarsensorcomponent" in _types)} && {!("irsensorcomponent" in _types)} && {!("lasersensorcomponent" in _types)};
private _arm=_passiveOnly || {(["harm","agm88","aargm","kh58","kh31p","kh25mp","kh28","alarm","shrike","yj91","ld10","antirad"]findIf{_name find _x>=0})>=0};
private _air=getNumber(_a>>"airLock");
private _kind=switch true do{
 case(_sim=="shotbomb"):{"bomb"};
 case(_sim=="shotrocket"):{"rocket"};
 case(_sim!="shotmissile"):{"other"};
 case _arm:{"arm"};
 case(_air>=2 || {_air==1 && {"activeradarsensorcomponent" in _types || {getNumber(_a>>"missileLockMaxSpeed")>300}}}):{"aam"};
 default{"agm"};
};
ACW_ammoKindCache set[_ammo,_kind];
_kind
