# AW-1 · матрица приёмки поведения AI BECTI (состояние на 27.10.2026)

Уровни доказательства: **И** — исходники/тесты; **П** — пакет/preflight (временная сборка + `validate-becti-operation`); **З** — фактические параметры запуска; **Ж** — живая Arma со свежим RPT. Приёмка требует **Ж** для каждой строки. Ни одна строка в этой сессии **Ж** не получила.

| Пункт | Условие → ожидаемое поведение | Что есть сейчас | Сигнатуры RPT для живой проверки | Статус |
|---|---|---|---|---|
| 01 Владение AI | BECTI: VCOM b0s — единственный контроллер; снятые Battle AI и LAMBS не активны | И, З: запуски 25.10 без Battle AI и LAMBS Danger (`AI_MOD_OWNERSHIP_AUDIT.md`) | `[WA BECTI VCOM] policyReady=true … artillery=<значение VCOM>`; нет ошибок BattleAI/lambs_danger; `[WA BECTI ARTY] FOREIGN_FIRE` показывает, использует ли VCOM установки BECTI | открыт (нет Ж) |
| 02 Командиры/обе стороны | 10-с голосование, AI-командир, закупки и захваты обеими сторонами | И (прежние тесты) | `[WA BECTI ROLE]`, `[WA BECTI REQUISITION]`, `[WA BECTI ATTACK] … phase=` для WEST и EAST | открыт |
| 03 Приказы/ручное управление | автоприказы не перезаписывают ручные | И (`campaignPlayerControl` во всех директорах) | отсутствие `[WA BECTI ATTACK]` для групп игрока | открыт |
| 04 Дороги/рельеф | без прямых маршрутов через горы, без бесконечного WAIT_ROAD | И | `[WA BECTI MOVE] WAIT_SAFE_ROUTE/RECOVER/ROUTE_REPLAN` (частота), `[WA BECTI STATE]` | открыт |
| 05/06 Наземная/воздушная перевозка | посадка → доставка → высадка → задача | И; 25.10: одна воздушная высадка 3/3 (аудит) | `dropped=true survived=… ordered=…`, BOARDING→READY | открыт |
| 07 Авиация (Ту-22) | после покупки — задача; после вылета — сервис и повторная задача | И, П: `ai-service.sqf` (`AIR_SERVICE_AUDIT.md`); причина случая Ту-22 не установлена | `[WA BECTI AIR] TASK`, `NO_REPORTED_TARGET`, `[WA BECTI SERVICE] START/DONE/NO_SOURCE/REARM_INEFFECTIVE/RELEASE` → новая `[WA BECTI REQUISITION]` группы | открыт; нужно решение по `NO_SOURCE` |
| 08 Авиаоружие | физический сброс/пуск, расход | 25.10: 11 полётов Х-47, Ту-95 (аудит-скрипт, не решение AI) | `[WA BECTI AIR] KH55 launched`, Fired/ammo | открыт |
| 09 SEAD | цель-РЛС/ЗРК, противорадиолокационный пуск | И (приоритет AA в `ai-air.sqf`) | `TASK … targetClass=<AA>` + выстрел | открыт |
| 10 Мобильная ПВО | сопровождение и прикрытие групп | 25.10: размещение ~16 м за группой, перемещение ~1,2 км (аудит) | `[WA BECTI ATTACK] role=AntiAir phase=COVER`, пуски | открыт |
| 11/13 Ракеты | выбор цели по данным стороны → пуск → расход → полёт → стоп/повтор; отказ пуска | И, П: в этом шаге добавлены `ORDER`/`NO_LAUNCH`. Ни в одном RPT нет `[WA BECTI STRIKE]`: решения AI о пуске никогда не наблюдались | `[WA BECTI STRIKE] ORDER` → `FIRED` или `NO_LAUNCH`; NeroMS-логи полёта | открыт |
| 14 Артиллерия | огневая задача по свежим данным, ограниченный залп, расход, стоп | И, П: `artillery.sqf` (`ARTILLERY_AUDIT.md`) | `[WA BECTI ARTY] READY`, затем `ACTIVE owner=WA`, `STANDBY owner=VCOM` или `STANDBY owner=NONE reason=VCOM_ARTILLERY_UNCONFIRMED` (приказы WA только при `ACTIVE`); в режиме WA: `ORDER` → `SHOT stock=` (убывает) → `IMPACT miss=` → `RESULT` | открыт |
| 15 Артподдержка/безопасность | приоритет поддержки, нет огня по своим и по сектору, куда вошли свои | И: SQF-VM-тест шлюза и прогнозного зазора | `ORDER … support= margin=` (margin ≥ 0); нет `ORDER` при сближении своих; после `FOREIGN_FIRE` нет `ORDER` этой установке в течение `CTI_ARTILLERY_TIMEOUT`; огонь VCOM шлюзом WA не покрыт | открыт |
| 16 Совместный прогон | обе стороны, VCOM, ручной приказ и отмена, конечные залпы | — | всё вышеперечисленное в одной свежей сессии | открыт (блокер) |

## Блокер

В сессиях NeuroLaB нельзя перечислить процессы и обратиться за пределы папки проекта (Arma и Workshop на `H:`). Безопасно проверить, что игра не запущена, нельзя, как и запустить изолированный сервер и прочитать свежий RPT. Нужен доступ или прогон пользователем. Перед запуском проверить действия `tools/run-becti-engine-audit.js`: аудит-раннер вслепую не запускать.

## Изменения этого шага (диагностика AI-BECTI-13)

`tools/becti-assets/strategic.sqf`: после выдачи приказа пишется `[WA BECTI STRIKE] ORDER …`. Если в течение 20 с не было физического пуска (окно приёма в `Fired` — 15 с), пишется `NO_LAUNCH` с `alive`, `canFire`, типом пути и углом на цель, а запрос очищается. Выбор цели и стрельба не изменены.
Тест: `tests/becti-strategic-policy.test.js` проверяет `ORDER` → `NO_LAUNCH` и SQF-разбор `strategic.sqf`. Профильные тесты 33/33.
Откат: `backups/aw1-strike-diagnostics-20261027/tools/becti-assets/strategic.sqf`. В тесте удалить строки `const strategic=…`, проверку `ORDER…NO_LAUNCH` и `'strategic.sqf'` из списка разбора.
