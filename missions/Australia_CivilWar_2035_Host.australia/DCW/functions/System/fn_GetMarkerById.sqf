params["_markers","_markerId"];
private _index=_markers findIf{(_x select 0)==_markerId};
if(_index<0)exitWith{[[],-1]};
[_markers select _index,_index]
