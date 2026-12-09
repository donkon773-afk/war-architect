if(isNil "ACW_war")exitWith{};
private _sectors=ACW_war get "sectors";
private _control=100*({_x get "owner"==0}count _sectors)/(1 max count _sectors);
ACW_war set["control",_control];
private _strength=ACW_war get "strength";private _hq=ACW_war get "hq";
private _suppression=ceil(((ACW_war get "suppressedUntil")-time)max 0)/60;
private _rows=[[
 "Обстановка на фронте",
 format["Контроль союзников: %1%%. Истощение союзников: %2%%, противника: %3%%.<br/>Запас штаба: %4. Давление врага снижено ещё на %5 мин.<br/><br/>Победа требует контроля %6%% карты, истощения врага %7%% и всех ключевых целей. Потери, захваты, задания и снабжение меняют состояние обеих армий.",round _control,round(100-(_strength select 0)),round(100-(_strength select 1)),round(_hq select 0),ceil _suppression,ACW_warConfig get "controlRequired",ACW_warConfig get "exhaustRequired"],
 ACW_basePos,if(ACW_victory)then{"SUCCEEDED"}else{"CREATED"}
]];
{
 private _hvt=_x get "kind" in["officer","general"];
 if(!_hvt || {ACW_intel>=1} || {_x get "done"})then{_x set["revealed",true];};
 private _status=if(_x get "done")then{"SUCCEEDED"}else{if(_x get "revealed")then{"CREATED"}else{"LOCKED"}};
 private _description=if(_hvt)then{"Ликвидация существенно истощает армию противника и временно снижает частоту его атак. Документы дают дополнительные разведданные."}else{"Уничтожьте ключевой объект. Задача доступна пехоте, бронетехнике и авиации; обязательное применение самолёта не требуется."};
 if(_status=="LOCKED")then{_description="Выполните разведывательное или другое дополнительное задание для раскрытия командования.";};
 _rows pushBack[_x get "title",_description,_x get "pos",_status];
 if(_x get "revealed")then{
  private _task=_x get "task";
  if(!([_task] call BIS_fnc_taskExists))then{[GROUP_PLAYERS,_task,[_description,_x get "title",""],_x get "pos",if(_x get "done")then{"SUCCEEDED"}else{"CREATED"},1,false,if(_hvt)then{"kill"}else{"destroy"}]call BIS_fnc_taskCreate;};
 };
}forEach(ACW_war get "targets");
{
 _rows pushBack[format["%1 · %2",if(_x get "owner"==0)then{"СОЮЗНИКИ"}else{"ПРОТИВНИК"},_x get "title"],format["Склад пункта: %1. %2<br/>Удерживайте район без противника 60 секунд. За пределами района игрока штаб рассчитывает исход боёв; рядом с игроком учитываются реальные силы.",round(_x get "stock"),if(_x get "contested")then{"Идёт бой."}else{"Контроль устойчив."}],_x get "pos","CREATED"];
}forEach _sectors;
private _events=+(ACW_war get "events");reverse _events;
_rows pushBack[format["Репутация штаба · %1/100",ACW_war getOrDefault["reputation",0]],format["Добровольная доставка или сопровождение снабжения ЗРК повышают репутацию на 8. Ожидание между запросами поддержки сейчас %1 с (минимум 75 с). Отказ не останавливает союзные колонны. Боекомплект ПВО пополняется только успешной доставкой либо обслуживанием за запас базы.",round(150-0.75*(ACW_war getOrDefault["reputation",0]))],ACW_basePos,"CREATED"];
{
 _rows pushBack[format["Ракетная угроза · %1 · %2/100",_x get "title",round(_x get "risk")],format["Расположение: %1.<br/>Индекс риска %2/100, это не вероятность за минуту.<br/>Разведданные врага: %3/100; радиус ошибки наведения до %4 м. Наблюдение противником уточняет цель, сведения стареют в затишье.<br/><br/>Огонь, вылеты, поддержка, обслуживание и снабжение повышают заметность. Затишье снижает риск; обнаруженная база остаётся известной противнику. Ликвидация командования снижает частоту ударов. РЛС предупреждает о носителе, перехват до пуска предотвращает залп. Ту-95 — до 5 ракет, Ту-22 — до 3 на совместимых подвесках. Только обычные боевые части.<br/><br/>Стройте ПВО и РЛС в разделе базы. Вероятность перехвата зависит от уровня комплекса, работающей РЛС, дальности, скорости цели, расчёта и настоящего боезапаса.",if(_x get "detected")then{"известно противнику"}else{"не обнаружено"},round(_x get "risk"),round(_x getOrDefault["intel",0]),round(["cruiseSpread",[_x getOrDefault["intel",0]]]call ACW_fnc_warRules)],_x get "pos","CREATED"];
}forEach(ACW_war getOrDefault["exposure",[]]);
{_rows pushBack["Сводка штаба",_x select 1,ACW_basePos,"CREATED"];}forEach(_events select[0,8]);
ACW_campaignRows=_rows;
[]call ACW_fnc_baseRefresh;
