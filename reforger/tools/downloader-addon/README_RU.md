# Временный PC-загрузчик Такистана

Отдельный исходный addon для установленного Arma Reforger PC/Diag. Он использует родной Workshop API и запускается после `ArmaReforgerScripted.OnAfterInit(BaseWorld)`. Клавиатура, мышь, буфер обмена, панели Workshop и диалоги не используются. Исполняемые файлы этот каталог не запускает.

Скачиваются только три жёстко заданных публичных GUID, последовательно:

- `60B524F7A5AE96A8` — ArmaTerrainCore;
- `61F0D506562D9BC9` — Outside Terrain Core;
- `615EEBD9BDFEEE9B` — Takistan.

Нужны одновременно `-scrDefine AW_TAKISTAN_DOWNLOAD` и файл `$profile:AW_TakistanDownload.json` с `enabled:true`. Пример намеренно выключен. Для изолированного запуска скопировать пример в профиль отдельного процесса, включить `enabled`, указать отдельный `-addonDownloadDir`. В нём игра сама создаст подпапку `addons`. Не направлять загрузку одновременно с другим экземпляром игры в одну и ту же папку.

Параметры подготовленного оператором запуска:

```text
-addons AAF0D03800000001
-addonsDir "C:\Users\Admin\Architect War\reforger\tools"
-scrDefine AW_TAKISTAN_DOWNLOAD
-profile "<isolated profile parent>"
-addonDownloadDir "<isolated PC download parent>"
-noFocus -forceUpdate -noSound -noSplash -noThrow -maxFPS 20
```

Сначала требуется отдельная нативная проверка компиляции; при необходимости создать RDB штатным `-createDB`. В `-profile` нужно проверить фактическое расположение `$profile` по engine log: часто это подпапка `profile` указанного родителя. Не использовать `-noBackend`: он отключает Workshop. Helper отказывается работать при `System.IsConsoleApp() == true`, поэтому его отчёт относится к клиентской, а не HEADLESS-загрузке.

В статусе `$profile:AW_TakistanDownload.status.json` каждые 5 секунд сохраняются этап, время, прогресс, GUID и версии. Признак успеха — `completed:true`, `failed:false`, у всех трёх entries `complete:true`, `hasData:true`, `corrupted:false`. Это подтверждает Workshop-загрузку и актуальную локальную ревизию; игровую совместимость карты проверяют отдельным запуском сценария. В обычном журнале строки помечены `[AWTD]`. Коды HTTP/API сохраняются без исходных ответов backend и пользовательских идентификаторов.

После ошибки helper останавливается, не отменяет чужие загрузки и не снимает пользовательские блокировки. По таймауту он приостанавливает только свою текущую загрузку. Уже имеющаяся незавершённая загрузка не перехватывается. Моды включаются после успешной загрузки, если `enableDownloaded:true`. Процесс игры автоматически не завершается: его жизненным циклом управляет запускающий инструмент.

Используется штатный legacy `GetGame().GetBackendApi().GetWorkshop()`. Новый статический `WorkshopCatalogueApi` присутствует в движке 1.9, но в установленной игре находится в состоянии `DISABLED`: его `OnReady` вернул `http=0, api=1`. Helper не меняет конфигурацию этой отключённой функции.

1. Ожидание `BackendAuthenticatorApi.IsAuthenticated()` и `SCR_AddonManager.GetReady()` до 180 секунд.
2. Поиск `FindItem` в существующем кэше; при отсутствии — `RequestPage` с `PageParams.OnPack` по штатной схеме `search`, `orderBy`, `orderDirection`, `reported`, `hidden`. Не больше пяти страниц на имя. Только результат с заранее заданным точным GUID допускается к следующим действиям.
3. `WorkshopItem.AskDetail`, проверка публичности и пользовательских ограничений, `GetLatestRevision`.
4. Если актуальная ревизия уже установлена, скачивание пропускается. Иначе — `Subscribe` и `Download(callback, revision)`.
5. По примеру штатного `SCR_WorkshopItemActionDownload` завершение определяется через отсутствие pending revision, совпадение active/target, `IsDownloaded` и отсутствие обработки. Успех callback загрузки сам по себе не считается установкой.
6. Всегда выполняется `WorkshopItem.VerifyIntegrity`. Только после успешного callback, завершения проверки и `!Revision.IsCorrupted()` запись получает `complete:true`.

Опция `verifyOnly:true` запрещает подписку и скачивание: helper только проверяет уже установленные актуальные ревизии. Она предназначена для PC-проверки файлов, ранее скачанных в изолированную staging-папку. Одинаковый размер пакета и успешная проверка manifest ещё не заменяют отдельную загрузку игрового сценария.

Callback-объекты удерживаются через `ref`. У каждой операции свой callback, старые удерживаются до конца работы, а проверка identity не даёт позднему событию изменить следующее скачивание.

Первичные источники API и реализации:

- [Штатный PageParams и поиск](https://github.com/BohemiaInteractive/Arma-Reforger-Script-Diff/blob/main/scripts/Game/UI/Menu/ContentBrowser/MainMenu/SCR_ContentBrowser_AddonsSubMenu.c)
- [Штатная проверка завершения загрузки](https://github.com/BohemiaInteractive/Arma-Reforger-Script-Diff/blob/main/scripts/Game/Workshop/Actions/SCR_WorkshopItemActionDownload.c)
- [WorkshopApi](https://community.bistudio.com/wikidata/external-data/arma-reforger/EnfusionScriptAPIPublic/interfaceWorkshopApi.html)
- [WorkshopItem](https://community.bistudio.com/wikidata/external-data/arma-reforger/EnfusionScriptAPIPublic/interfaceWorkshopItem.html)
- [Revision](https://community.bistudio.com/wikidata/external-data/arma-reforger/EnfusionScriptAPIPublic/interfaceRevision.html)
- [SCR_AddonManager](https://community.bistudio.com/wikidata/external-data/arma-reforger/ArmaReforgerScriptAPIPublic/interfaceSCR__AddonManager.html)
- [ArmaReforgerScripted lifecycle](https://community.bistudio.com/wikidata/external-data/arma-reforger/ArmaReforgerScriptAPIPublic/interfaceArmaReforgerScripted.html)
- [BackendCallback](https://community.bistudio.com/wikidata/external-data/arma-reforger/EnfusionScriptAPIPublic/interfaceBackendCallback.html)

Статус: первая реализация через новый API компилировалась на 1.9.0.37, но не работала из-за его DISABLED. Текущая legacy-реализация подготовлена по официальным исходникам и требует новой нативной компиляции и проверки в изолированном PC-профиле. До `completed:true` не считать её скачавшей или проверившей моды.
