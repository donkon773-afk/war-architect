/* One contextual action; build, transit and arsenal controls share the terminal. */
if (!hasInterface || {isNull player} || {(player getVariable ["A38_fieldMenuAdded", objNull]) isEqualTo player}) exitWith {};
player setVariable ["A38_fieldMenuAdded", player];
player addAction ["<t color='#a4dfc0'>Планшет ССО · операции и снабжение</t>", { ["OPS"] call A38_fnc_terminal; }, nil, 1.1, false, true, "",
    "_this == _target && {alive _this} && {side group _this == west}"];
player addAction ["<t color='#a4dfc0'>Закупка техники и пехоты</t>", { ["BUY"] call A38_fnc_terminal; }, nil, 0.9, false, true, "",
    "_this == _target && {alive _this} && {side group _this == west}"];
player addAction ["<t color='#7fd17f'>Полевое снабжение</t>", { ["BUILD"] call A38_fnc_terminal; }, nil, 0.4, false, true, "",
    "_this == _target && {alive _this} && {vehicle _this == _this} && {side group _this == west}"];
