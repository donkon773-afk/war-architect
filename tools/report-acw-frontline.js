'use strict';
// Consolidate retained engine reports; never turn an older pass into a pass for a newer failure.
const fs=require('node:fs'),path=require('node:path');
const {ROOT,OUT,SOURCE,sha256}=require('./build-acw-host');
const {filesUnder}=require('./build-acw');
const sessions=path.join(ROOT,'dist/australia-civil-war/host-qa-sessions');
const phases=['cruise','samlogistics','frontline','frontload','integration'];
const reports=[];
for(const session of fs.readdirSync(sessions,{withFileTypes:true}).filter(e=>e.isDirectory())){
 const dir=path.join(sessions,session.name);
 for(const run of fs.readdirSync(dir,{withFileTypes:true}).filter(e=>e.isDirectory())){
  const file=path.join(dir,run.name,'qa-report.json');
  if(fs.existsSync(file)){const data=JSON.parse(fs.readFileSync(file,'utf8'));if(phases.includes(data.phase))reports.push({...data,reportPath:file});}
 }
}
const latest=phases.map(phase=>reports.filter(r=>r.phase===phase).sort((a,b)=>b.finishedAt.localeCompare(a.finishedAt))[0]||{phase,success:false,missing:['NO_RUN']});
const staticReport=JSON.parse(fs.readFileSync(path.join(OUT,'static-verification.json'),'utf8'));
const rules=JSON.parse(fs.readFileSync(path.join(OUT,'frontline-rules.json'),'utf8'));
const catalog=JSON.parse(fs.readFileSync(path.join(OUT,'catalog-regression/report.json'),'utf8'));
const manifestPath=path.join(OUT,'build-manifest.json');
const build=fs.existsSync(manifestPath)?JSON.parse(fs.readFileSync(manifestPath,'utf8')):null;
const currentManifest=filesUnder(SOURCE).map(file=>({path:file,sha256:sha256(fs.readFileSync(path.join(SOURCE,file)))}));
const currentSourceDigest=sha256(Buffer.from(JSON.stringify(currentManifest)));
const sourceMatchesStatic=currentManifest.length===staticReport.sourceFiles.length&&staticReport.sourceFiles.every(f=>fs.existsSync(path.join(SOURCE,f.path))&&sha256(fs.readFileSync(path.join(SOURCE,f.path)))===f.sha256);
const sourceMatchesEngine=latest.every(r=>r.sourceDigest===currentSourceDigest);
const installed=!!build?.installed&&fs.existsSync(build.installed.target)&&sha256(fs.readFileSync(build.installed.target))===build.pbo.sha256;
const result={at:new Date().toISOString(),success:latest.every(r=>r.success)&&staticReport.success&&sourceMatchesStatic&&sourceMatchesEngine&&rules.success&&catalog.passed&&installed,currentSourceDigest,sourceMatchesEngine,
 static:{success:staticReport.success,sourceMatchesStatic,sqfFiles:staticReport.sqfFiles,qaFiles:staticReport.qaFiles,run:staticReport.run},rules,catalog:{passed:catalog.passed,rows:catalog.rows,catalogSeconds:catalog.catalogSeconds},
 installed:build?.installed||null,pbo:build?.pbo||null,phases:latest.map(r=>({phase:r.phase,success:r.success,sameSource:r.sourceDigest===currentSourceDigest,checks:r.checks?.length||0,failed:r.failed||[],missing:r.missing||[],ownErrors:r.ownErrors?.length||0,externalErrors:r.externalErrors?.length||0,elapsedSeconds:r.elapsedSeconds,report:r.reportPath,rpt:r.rpt,mods:r.mods})),
 limits:['Hosted server: one human host plus AI slots; no dedicated-server or multi-human acceptance.',
 'Engine runs used CBA, CUP Core, Australia FIXED, Antistasi Ultimate, Pook Soviet Air Force Pack and RHSUSAF; integration also used ZEN. Other complete mod combinations are not certified.',
 'SAM convoy AI movement was observed; unloading/cancellation/reward branches also used deliberately positioned fixtures. Not every road route across Australia was driven end-to-end.',
 'A complete player campaign from setup through all objectives to victory was not played end-to-end; victory gates were checked in the rule suite and premature completion was rejected in engine.',
 'A ten-minute autonomous front soak does not establish that earlier freezes in other missions or arbitrary mod packs are resolved.',
 'One intermediate hidden launch returned out of the mission during initialization without an SQF error; its cause was not established. Later runs are not proof that this isolated startup failure is fixed.',
 'Installed ZEN 1.15.1 has an undefined _checkEntity in its attribute window. The mission retains the native ZEN editor and does not attempt to overwrite its final function; external errors are reported separately.',
 'An earlier intercepted Pook carrier exposed a syntax error in pook_SovAF/scripts/incoming.sqf. Workshop PBOs were not modified; this remains an external mod issue.']};
fs.writeFileSync(path.join(OUT,'acceptance.json'),JSON.stringify(result,null,2)+'\n');
const names={cruise:'Крылатые ракеты и ПВО',samlogistics:'Снабжение ЗРК',frontline:'Общая кампания и штатный Zeus',frontload:'Загрузка и длительная работа фронта',integration:'Единый интерфейс и ZEN'};
const lines=['# Проверка «Южного креста — Превосходство»','',`Дата: ${result.at}. Общий результат: **${result.success?'ПРОЙДЕНО':'НЕ ЗАВЕРШЕНО'}**.`,'',
 '| Проверка | Результат | Проверок | Ошибок сценария | Ошибок внешних модов | Время, с |','|---|---|---:|---:|---:|---:|',
 ...result.phases.map(r=>`| ${names[r.phase]} | ${r.success?'Пройдена':'Не пройдена'} | ${r.checks} | ${r.ownErrors} | ${r.externalErrors} | ${r.elapsedSeconds??'—'} |`),'',
 `Статически разобраны ${result.static.sqfFiles} файлов сценария и ${result.static.qaFiles} проверочных файлов. Правила кампании: ${rules.checks} проверок. Каталог: ${catalog.rows??'нет результата'} позиций при 8000 дополнительных классах; сборка каталога в SQF-VM ${catalog.catalogSeconds??'—'} с. Это отдельные проверки кода, не замена игровым прогонам.`,'',
 'Игровые запуски выполнялись на скрытом рабочем столе, с отдельным профилем, временным PBO и ограничением ресурсов. В каждом запуске проверялся именно хозяин сетевого сервера, исходные экраны фракций и арсенала, 12 слотов и подготовка штаба. Запущенные пользователем игровые процессы не закрывались.',`Совпадение исходников всех пяти итоговых прогонов с текущей сборкой: ${sourceMatchesEngine?'подтверждено':'не подтверждено'}.`,'',
 'Исправлена наблюдавшаяся гибель игрока от взрыва на экране выбора фракций: проверочный взрыв проводится в стартовой сцене, затем отдельно проверяется восстановление уязвимости после подготовки базы. Демонстрационный вертолёт больше не участвует в физике сцены. В ZEN подтверждение свойств проверяется настоящей кнопкой OK; ошибки самого мода учитываются отдельно.','',
 'Проверены настоящие пуски пяти ракет Ту-95 и трёх Ту-22, их движение и расход боекомплекта; уничтожение носителя до пуска; физические РЛС/ЗРК и перехват. Для вероятностей и влияния разведданных дополнительно исполнены чистые правила сценария.','',
 'Для снабжения проверены грузовик и две машины охраны, списание запасов, движение ИИ, принятие и отказ, маркер разгрузки, возврат водителя, фактическое перевооружение, репутация и ускорение поддержки, запрет повторной награды и отсутствие пополнения при уничтожении грузовика. Отдельная проверка кампании подтверждает разгрузку после отказа игрока.','',
 'Кампания проверяет каталог и реальные покупки модовой техники, личный и отдельный отряды, редактирование Zeus, исходные задания, ликвидацию командования, базы/лагеря, обслуживание, грузовую логистику, реальные воздушные группы, бронетехнику, захват и фактический огонь всех пяти типов поддержки. Загрузка проверяет состояние фронта, экипировку, технику, свойства Zeus, боезапас/РЛС/готовность ПВО, разведданные и репутацию. Затем фронт работает самостоятельно десять минут.','',
 '## Границы проверки','',
 '- Целевая конфигурация: один хозяин сервера и ИИ. Несколько людей и выделенный сервер не проверялись.',
 '- Набор проверки: CBA, CUP Core, Australia FIXED, Antistasi Ultimate, Pook Soviet Air Force Pack и RHSUSAF; отдельный запуск — с ZEN. Совместимость со всеми возможными наборами установленных модов не подтверждена.',
 '- Движение колонны под ИИ наблюдалось. Для проверки веток разгрузки и наград использовались также управляемые начальные условия; все дороги карты от начала до конца не прогонялись.',
 '- Полное прохождение кампании от начала до победы не проводилось. Условия победы проверены отдельно, а преждевременное завершение отклонено в игровом прогоне.',
 '- Десятиминутный прогон не доказывает устранение прежних зависаний в других сценариях.',
 '- Один промежуточный скрытый запуск вышел из миссии во время инициализации, без записанной ошибки SQF. Причина не установлена. Повторные успешные запуски не доказывают устранение этого единичного сбоя. Исходный журнал сохранён в `host-qa-sessions/2026-11-10T23-00-35-063Z`.',
 '- В одном раннем прогоне при обстреле носителя выявлена внешняя синтаксическая ошибка `pook_SovAF/scripts/incoming.sqf`. Файлы Workshop не изменялись. Этот дефект мода остаётся за пределами исправлений сценария.','',
 '- В установленном ZEN 1.15.1 открытие свойств записывает ошибку неопределённой `_checkEntity`. Попытка локально заменить защищённую функцию была отклонена движком; этот подход удалён. Используется исходный редактор ZEN, его ошибки показаны отдельно от ошибок сценария.','',
 '## Артефакт и журналы','',
 ...(installed?[`Установлен: [${path.basename(build.installed.target)}](<${build.installed.target.replaceAll('\\','/')}>).`,`SHA-256: \`${build.pbo.sha256}\`.`]:['Установка ещё не подтверждена.']), '',
 ...result.phases.map(r=>r.report?`- ${names[r.phase]}: [отчёт](<${r.report.replaceAll('\\','/')}>) · [RPT](<${r.rpt.replaceAll('\\','/')}>)`:`- ${names[r.phase]}: нет отчёта.`),''];
fs.writeFileSync(path.join(ROOT,'docs/ACW_FRONTLINE_VERIFICATION_RU.md'),lines.join('\n'));
console.log(JSON.stringify({success:result.success,installed,sourceMatchesStatic,sourceMatchesEngine,phases:result.phases.map(({phase,success,checks,failed,missing})=>({phase,success,checks,failed,missing}))},null,2));
if(!result.success)process.exitCode=1;
