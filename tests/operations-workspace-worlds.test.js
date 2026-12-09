'use strict';
const test=require('node:test'),assert=require('node:assert/strict');

test('shared world setting accepts smaller maps and applies it only to compatible operation types',()=>{
 const workspace=require('../control-center/operations-workspace'),air=require('../control-center/operations'),campaign=require('../control-center/campaign-operations'),ground=require('../control-center/ground-operations');
 const state={version:1,revision:1,values:{world:'Takistan'},extraMods:null};
 assert.equal(workspace.validateField('world','Takistan'),'Takistan');
 assert.equal(workspace.apply(air.defaults(),state).world,'Australia','air-battle minimum must remain 18 km');
 assert.equal(workspace.apply(campaign.defaults(),state).world,'Takistan');
 assert.equal(workspace.apply(ground.defaults(),state).world,'Takistan');
});
