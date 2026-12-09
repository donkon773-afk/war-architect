class ACW {
 tag="ACW";
 class Core {
  file="acw";
  class prepare {preInit=1;}; class init {}; class loop {}; class openUI {}; class refreshUI {}; class uiAction {}; class hostSaveMenu {};
  class ensureAmmo {}; class contracts {}; class contractsExtra {}; class opClass {}; class accept {}; class tick {}; class finish {};
  class campaign {}; class campaignTick {}; class campaignAction {};
  class interact {}; class spawnEnemy {}; class safePos {};
  class factionSetup {}; class factionClass {}; class enemyCrew {};
  class unitClassAllowed {}; class sanitizeLoadout {};
  class playerActions {}; class inputInit {}; class baseServices {}; class campAction {}; class viewDistance {};
 };
 class Shop { file="acw\shop"; class catalog {}; class buy {}; class order {}; };
 class War {
  file="acw\war";
  class warInit {}; class warTick {}; class warRules {}; class warLog {}; class warNearest {};
  class warChange {}; class warTrack {}; class warAssetClass {}; class warSpawn {}; class warCleanup {};
  class warTargetSpawn {}; class warObjectiveResult {}; class warSectorOwner {}; class warBattle {};
  class warAirTick {}; class airTask {}; class airAssign {}; class ammoKind {}; class armCapable {}; class warConvoyTick {}; class radarRole {}; class navalInit {}; class navalTick {}; class airNetwork {}; class airLoadout {}; class airWeapons {}; class radarSupport {}; class radarSweep {}; class warRefresh {}; class warAccept {}; class warOperationTick {}; class warTaskImpact {};
  class baseCreate {}; class baseRefresh {}; class baseAction {}; class baseService {};
  class logisticsStart {}; class logisticsTick {}; class logisticsFinish {};
  class supportRequest {}; class supportExecute {}; class warCapture {}; class warRestore {}; class warValidate {};
  class warActivity {}; class cruiseTick {}; class cruisePayload {}; class cruiseLaunch {};
  class defenceProfile {}; class defenceBuild {}; class defenceTick {}; class defenceIntercept {}; class defenceGuide {};
  class samSupplyStart {}; class samSupplyAccept {}; class samSupplyTick {}; class samSupplyFinish {};
 };
 class Persistence {
  file="acw\persistence";
  class persistenceInit {}; class hostSave {}; class hostLoad {};
  class persistCaptureEntity {}; class persistApplyEntity {}; class persistValidate {};
 };
 class Zeus {
  file="acw\zeus";
  class zeusPrepare {preInit=1;}; class zeusInit {}; class zeusClient {};
  class zeusSync {}; class zeusAttributes {}; class zeusOpen {}; class zeusConfigure {};
  class zeusPropDialog {}; class zeusPropApply {}; class zeusInventoryCache {};
 };
};
