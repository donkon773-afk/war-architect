/* Primitive snapshot: no live object/group/hash-map references in profileNamespace. */
[
 +(ACW_war get "strength"),+(ACW_war get "hq"),
 ((ACW_war get "suppressedUntil")-time)max 0,
 ACW_war get "completedOps",ACW_war getOrDefault["baseSerial",0],
 (ACW_war get "sectors")apply{[_x get "id",_x get "owner",_x get "stock",_x get "capture"]},
 (ACW_war get "targets")apply{[_x get "id",_x get "done",+(_x get "killed"),_x get "revealed",+(_x get "pos")]},
 ((ACW_war get "bases")+(ACW_war get "camps"))select{alive(_x get "object")}apply{[_x get "id",_x get "kind",_x get "title",getPosATL(_x get "object"),_x get "stock",damage(_x get "object")]},
 +(ACW_war get "events"),((ACW_war get "supportUntil")-time)max 0,
 (ACW_war getOrDefault["exposure",[]])select{(_x get "id")select[0,7]=="SECTOR_" || {alive(_x getOrDefault["object",objNull])}}apply{[_x get "id",_x get "risk",_x get "detected",_x getOrDefault["intel",0]]},
 ((ACW_war getOrDefault["cruiseUntil",0])-time)max 0,ACW_war getOrDefault["reputation",0]
]
