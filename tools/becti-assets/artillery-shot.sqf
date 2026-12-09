/* Pure owner classification of one fired round: "WA" only while an open War
   Architect request for that magazine still has rounds left and has not
   expired, "STRATEGIC" for missile-profile rounds owned by the strike director,
   otherwise "FOREIGN" (a player, Zeus or any other controller). A same-magazine
   shot ordered by someone else inside an open request cannot be told apart, so
   exclusivity with VCOM is enforced by configuration in artillery.sqf. */
params ["_request","_mag","_now","_strategic",["_activeOwner","WA"]];
if (_activeOwner=="WA" && {count _request>=5} && {_mag==(_request#0)} && {(_request#1)>0} && {_now<=(_request#2)}) exitWith {"WA"};
if (_strategic) exitWith {"STRATEGIC"};
"FOREIGN"
