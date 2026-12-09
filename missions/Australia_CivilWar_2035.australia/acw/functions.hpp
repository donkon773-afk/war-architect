class ACW {
 tag="ACW";
 class Core {
  file="acw";
  class prepare {preInit=1;}; class init {}; class loop {}; class openUI {}; class refreshUI {}; class uiAction {};
  class contracts {}; class accept {}; class tick {}; class finish {};
  class campaign {}; class campaignTick {}; class campaignAction {};
  class interact {}; class spawnEnemy {}; class safePos {};
 };
 class Shop { file="acw\shop"; class catalog {}; class buy {}; class order {}; };
 class Zeus {
  file="acw\zeus";
  class zeusPrepare {preInit=1;}; class zeusInit {}; class zeusClient {};
  class zeusSync {}; class zeusAttributes {}; class zeusOpen {}; class zeusConfigure {};
  class zeusPropDialog {}; class zeusPropApply {}; class zeusInventoryCache {};
 };
};
