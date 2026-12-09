params ["_unit"];
private _radio = (assignedItems _unit) findIf {
    private _item = toLower _x;
    _item == "itemradio" || {_item find "tf_" == 0} || {_item find "tfar_" == 0} || {_item find "acre_" == 0}
} >= 0;
private _handset = currentWeapon _unit;
[_radio, _handset != "" && {_handset isKindOf ["hgun_esd_01_F", configFile >> "CfgWeapons"]}]
