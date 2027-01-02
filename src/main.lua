package.loaded["output_colorizer"]=nil
local State=require("state"); local Events=require("events"); local Layout=require("layout"); local View=require("view"); local Keybindings=require("keybindings"); local Parser=require("command_parser"); local Collector=require("command_collector"); local Clock=require("game_clock"); local ChatParser=require("chat_parser"); local ChatHistory=require("chat_history"); local ChatController=require("chat_controller"); local OutputColorizer=require("output_colorizer"); local PostureTracker=require("posture_tracker"); local NeedsTracker=require("needs_tracker"); local Autoroller=require("autoroller"); local MapperModel=require("mapper_model"); local MapAdapter=require("map_adapter"); local MapTransfer=require("map_transfer"); local MapCatalog=require("map_catalog"); local MapCollections=require("map_collections"); local Automapper=require("automapper"); local SpecialTransition=require("special_transition"); local MapWalker=require("map_walker"); local Cleanup=require("map_cleanup"); local MapDiagnostics=require("map_diagnostics"); local FailureReport=require("failure_report")
local Main={}; Main.__index=Main
local ColorStyles=require("color_styles")
local Settings=require("settings")
local ChatSounds=require("chat_sounds")
local ChatChannels=require("chat_channels")
local ChatSize=require("chat_size")
local VisibilityTracker=require("visibility_tracker")
local RollerAudio=require("autoroller_audio")
local RollerAlerts=require("autoroller_alerts")
local SkillDisplay=require("skill_display")
local WealthDisplay=require("wealth_display")
local SkillSort=require("skill_sort")
local Roundtime=require("roundtime")
local Load=require("hud_load")
local RoundtimeCheck=require("roundtime_check")
local QuickActions=require("quick_actions")
local RuneVariables=require("rune_variables")
local colorFeatures={"room","exits","currency","races","classes","portal","attack","damage","danger","recovery","upkeep","spell","discovery","illumination","notice","world","skills"}
local displayTextPresets={small=.9,normal=1,large=1.1}
local function colorOptions(status)
  local result={enabled=status.enabled}
  for _,name in ipairs(colorFeatures) do result[name]=status[name] end
  return result
end
function Main.new(adapter,settings,viewHandoff,chatHandoff,roundtimeHandoff)
  adapter.settings=settings
  local colorSettings=settings and settings.colorization
  local self=setmetatable({adapter=adapter,settings=settings,view_handoff=viewHandoff,chat_handoff=chatHandoff,runtime={events={},aliases={},triggers={}},started=false,roundtime_display=nil,managed_rooms={},colorizer_enabled=not (type(colorSettings)=="table" and colorSettings.enabled==false)},Main)
  self.clock=Clock.new(settings and settings.time,function() return adapter:epoch() end)
  self.roundtime=Roundtime.new(function() return adapter.chatSoundTime and adapter:chatSoundTime() or adapter:epoch() end)
  self.roundtime_initialized=self.roundtime:restore(roundtimeHandoff)
  self.resume_rest=self.roundtime_initialized and roundtimeHandoff.resting==true
  self.roundtime_check_suspended=type(roundtimeHandoff)=="table" and roundtimeHandoff.delay_check_suspended==true
  if self.roundtime_initialized and type(roundtimeHandoff.character)=="string" and #roundtimeHandoff.character<=256
      and not roundtimeHandoff.character:find("%c") then self.roundtime_character=roundtimeHandoff.character end
  self.map_diagnostics=MapDiagnostics.new(settings and settings.version,settings and settings.edition,function() return adapter.cleanupClock and adapter:cleanupClock() or os.time() end)
  self.failure_reports=FailureReport.new({version=settings and settings.version,edition=settings and settings.edition,clock=function() return adapter.cleanupClock and adapter:cleanupClock() or os.time() end,save=function(report) if adapter.saveFailureReport then return adapter:saveFailureReport(report) end end,submit=function(report,done) if not adapter.submitFailureReport then return nil,"anonymous failure reporting is unavailable" end; return adapter:submitFailureReport(report,done) end})
  return self
end
function Main:captureFailure(category,message,context)
  if not self.failure_reports then return nil,"failure reporting is unavailable" end
  local report=self.failure_reports:record(category,message,context); self.last_failure_report=report; return report
end
function Main:saveMapCollectionIndex()
  if not self.map_collections or not self.adapter.saveMapCollectionIndex then return nil,"map collections are unavailable" end
  return self.adapter:saveMapCollectionIndex(self.map_collections:exportState())
end
local function trackedCollection(item)
  local s=item and item.source
  return s and s.kind=="library" and s.publisher=="DGHUD" and s.slug=="dghud-world-map"
end
function Main:saveActiveMapCollection(beforeChange)
  local active=self.map_collections and self.map_collections:active(); if not active then return nil,"active map collection is unavailable" end
  local marker=self.world_runtime and self.adapter.mapCollectionMarker and self.adapter:mapCollectionMarker()
  if self.map_collection_unsafe or (self.world_runtime and trackedCollection(active) and marker~=active.id)
      or (marker and marker~="" and marker~=active.id) then
    return nil,"The selected map has not loaded. Its saved map is protected."
  end
  local adapter=self.adapter
  if beforeChange and (not adapter.verifyCollection or not adapter.checkRoomCount or not adapter.loadMapCollection) then
    return nil,"Cannot verify a full map backup. Your current map is still open."
  end
  local before=self.map_collections:exportState()
  local metadata,err,finish,proof=adapter:saveMapCollection(active.id,true,beforeChange)
  if not metadata then self:captureFailure("map_collection",err,{operation="save",collection=active.id}); return nil,err end
  local function commit()
    if beforeChange then
      local verified,why=adapter:verifyCollection(active.id,metadata,proof)
      if not verified then return nil,why or "The map backup could not be verified." end
      if metadata.room_count==0 and active.snapshot and active.snapshot.room_count>0 then
        return nil,"The active map appears empty. Your saved map was kept."
      end
      if not adapter:checkRoomCount(metadata.room_count) then return nil,"The map changed during backup. Try again." end
    end
    local updated,why=self.map_collections:updateSnapshot(active.id,metadata)
    if not updated then return nil,why end
    local saved,indexErr=self:saveMapCollectionIndex()
    if not saved then return nil,indexErr end
    return updated
  end
  local ok,updated,why=pcall(commit)
  if not ok or not updated then
    self:restoreMapCollectionState(before)
    if finish and not finish(false) then
      self.map_collection_unsafe=true
      return nil,"Could not restore the previous backup. Keep this map open."
    end
    return nil,ok and (why or "The map backup was not saved.") or tostring(updated)
  end
  if finish then finish(true) end
  return updated
end
function Main:restoreActiveChart()
  local item=self.map_collections and self.map_collections:active()
  if not self.world_runtime or not item or not trackedCollection(item) or not item.snapshot then return true end
  if self.adapter:mapCollectionMarker()==item.id then return true end
  -- Only restore into a genuinely empty view. A different map may have
  -- been opened from Mudlet while the HUD was not running.
  if not self.adapter.checkRoomCount or not self.adapter:checkRoomCount(0) then
    return nil,"A different map is open. Both saved maps have been kept."
  end
  local verified,why=self.adapter:verifyCollection(item.id,item.snapshot)
  if not verified then return nil,why end
  local loaded,err=self.adapter:loadMapCollection(item.id)
  if not loaded then return nil,err end
  if not self.adapter:checkRoomCount(item.snapshot.room_count) or self.adapter:mapCollectionMarker()~=item.id then
    return nil,"Could not confirm the selected map. Its saved copy has been kept."
  end
  if self.map.resetMapContext then self.map:resetMapContext() end
  if self.automapper then
    self.automapper:onDisconnect()
    local data=self.adapter:getGMCP()
    local info=data and data.Room and data.Room.Info
    if self:mapperEnabled() and info then self:callAutomapper("onRoom",info) end
  end
  if self.world_runtime then require("world_embed").schedule(self,true) end
  self:refresh()
  return true
end

function Main:initializeMapCollections()
  if not self.adapter.loadMapCollectionIndex or not self.adapter.saveMapCollection then return true end
  self.map_collection_counter=0
  local function idFactory() self.map_collection_counter=self.map_collection_counter+1; return "map-"..tostring(os.time()).."-"..tostring(self.map_collection_counter) end
  self.map_collection_options={clock=function() return os.time() end,id_factory=idFactory}
  local state,indexErr=self.adapter:loadMapCollectionIndex(); if not state and indexErr~="map collection index was not found" then return nil,indexErr end
  self.world_new_profile=not state and indexErr=="map collection index was not found"
  local manager,err=MapCollections.new(state,self.map_collection_options); if not manager then return nil,err end
  self.map_collections=manager
  if #manager:list()==0 then
    local initial,createErr=manager:create("My Maps",{kind="local_map"},true); if not initial then return nil,createErr end; assert(manager:setActive(initial.id))
    -- The native Mudlet map already persists independently. Index the initial
    -- collection now and create its potentially large snapshot only when a
    -- switch, backup, share, import, or normal shutdown actually needs it.
    return self:saveMapCollectionIndex()
  end
  if not manager:active() then manager:setActive(manager:list()[1].id); return self:saveMapCollectionIndex() end
  return true
end
function Main:restoreMapCollectionState(state) self.map_collections=assert(MapCollections.new(state,self.map_collection_options)); return true end
function Main:listMapCollections() return self.map_collections and self.map_collections:list() or {} end
function Main:presentMapCollections(status)
  if not self.view or not self.view.setMapCollections then return true end
  local active=self.map_collections and self.map_collections:active(); local rows={}
  for _,item in ipairs(self:listMapCollections()) do rows[#rows+1]={id=item.id,name=item.name,creator=item.source and item.source.publisher or "You",room_count=item.snapshot and item.snapshot.room_count or 0,active=active and active.id==item.id,editable=item.editable,version=item.source and item.source.artifact_id} end
  return self.view:setMapCollections(rows,status)
end
function Main:canChangeMap()
  if not self.map_collections or self.map_collection_unsafe then return nil,"Check the current map before switching." end
  if self.walker and self.walker:active() then return nil,"Stop the walk before switching maps." end
  local mapper=self.automapper
  if mapper and mapper.expirePending then mapper:expirePending() end
  if mapper and (mapper.pending or (mapper.queue and next(mapper.queue))) then return nil,"Finish moving before switching maps." end
  return true
end

-- A failed load must not become the next automatic save. Keep the verified
-- source file protected if Mudlet could only restore part of it.
local function restorePreviousMap(hud,saved,message)
  local adapter=hud.adapter
  local function restore()
    if not adapter:verifyCollection(saved.id,saved.snapshot) then return false end
    if not adapter:loadMapCollection(saved.id) or not adapter:checkRoomCount(saved.snapshot.room_count) then return false end
    if hud.world_runtime and trackedCollection(saved) and adapter:mapCollectionMarker()~=saved.id then return false end
    if hud.map and hud.map.resetMapContext then hud.map:resetMapContext() end
    return true
  end
  local ok,restored=pcall(restore)
  if not ok or not restored then
    hud.map_collection_unsafe=true
    return nil,"Could not restore the full map. The saved backup is protected. Keep this profile open."
  end
  if hud.world_runtime then require("world_embed").schedule(hud,true) end
  return nil,message
end

local function showSelectedMap(hud)
  if hud.map_review then
    hud.map_review:observe("flush")
    -- A map upgrade can complete after login and before the map is opened.
    hud.map_review:observe("pins")
  end
  if hud.walker then hud.walker:stop("map changed") end
  -- The previous map may have required the native editor. Re-evaluate the
  -- selected map before drawing so its view also works without a resize.
  hud.native_map=nil
  if hud.world_runtime then require("world_embed").schedule(hud,true) end
end

function Main:switchMapCollection(id)
  local target=self.map_collections and self.map_collections:get(id); if not target then return nil,"map collection does not exist" end
  local current=self.map_collections:active(); if current and current.id==target.id then return target end
  local allowed,reason=self:canChangeMap()
  if not allowed then return nil,reason end
  if not target.snapshot or not self.adapter.verifyCollection then return nil,"The selected map has no verifiable backup." end
  local verified,why=self.adapter:verifyCollection(target.id,target.snapshot)
  if not verified then return nil,why end
  local saved,saveErr=self:saveActiveMapCollection(true)
  if not saved then return nil,"Map switch stopped. "..tostring(saveErr) end
  self:closeLargeMap()
  if self.world_runtime then require("world_embed").close(self) end
  local function restore(message)
    self.map_collections:setActive(saved.id)
    return restorePreviousMap(self,saved,message)
  end
  local loaded,loadErr=self.adapter:loadMapCollection(target.id); if not loaded then self:captureFailure("map_collection",loadErr,{operation="switch",collection=target.id}); return restore(loadErr) end
  if not self.adapter:checkRoomCount(target.snapshot.room_count) then
    return restore("The selected map did not load completely.")
  end
  local marker=self.world_runtime and self.adapter.mapCollectionMarker and self.adapter:mapCollectionMarker()
  if self.world_runtime and (trackedCollection(target) or (marker and marker~="")) then
    local marked,markErr=self.adapter:markMapCollection(target.id)
    if not marked then return restore(markErr) end
  end
  if self.map and self.map.resetMapContext then self.map:resetMapContext() end
  self.map_collections:setActive(target.id); local indexed,indexErr=self:saveMapCollectionIndex(); if not indexed then return restore(indexErr) end
  showSelectedMap(self)
  if self.automapper then self.automapper:onDisconnect(); local data=self.adapter:getGMCP(); local info=data and data.Room and data.Room.Info; if self:mapperEnabled() and info then self.automapper:onRoom(info) end end
  self:syncMapSpecialLines(true); self:refresh(); return self.map_collections:active()
end
function Main:createMapCollection(name,source)
  local saved,err=self:saveActiveMapCollection(); if not saved then return nil,err end
  local before=self.map_collections:exportState()
  local item,createErr=self.map_collections:create(name,source or {kind="local_map"},true); if not item then return nil,createErr end
  local metadata,copyErr=self.adapter:saveMapCollection(item.id); if not metadata then self.map_collections:remove(item.id); return nil,copyErr end
  self.map_collections:updateSnapshot(item.id,metadata); local indexed,indexErr=self:saveMapCollectionIndex(); if not indexed then self.adapter:deleteMapCollection(item.id); self:restoreMapCollectionState(before); return nil,indexErr end; return item
end
function Main:forkMapCollection(id,name)
  local source=self.map_collections and self.map_collections:get(id); if not source then return nil,"source collection does not exist" end
  local active=self.map_collections:active(); if not active or active.id~=id then local switched,err=self:switchMapCollection(id); if not switched then return nil,err end end
  local before=self.map_collections:exportState(); local fork,err=self.map_collections:fork(id,name); if not fork then return nil,err end
  local markedChart=self.world_runtime and trackedCollection(fork)
  local function rollback(message)
    self:restoreMapCollectionState(before)
    if markedChart then self.adapter:markMapCollection(id) end
    return nil,message
  end
  if markedChart then
    local marked,markErr=self.adapter:markMapCollection(fork.id)
    if not marked then return rollback(markErr) end
  end
  local metadata,saveErr=self.adapter:saveMapCollection(fork.id)
  if not metadata then return rollback(saveErr) end
  self.map_collections:updateSnapshot(fork.id,metadata)
  self.map_collections:setActive(fork.id)
  local indexed,indexErr=self:saveMapCollectionIndex()
  if not indexed then self.adapter:deleteMapCollection(fork.id); return rollback(indexErr) end
  return fork
end
function Main:renameMapCollection(id,name)
  name=tostring(name or ""):match("^%s*(.-)%s*$"); if name=="" then return nil,"enter the new map name in the NAME box first" end
  local before=self.map_collections:exportState(); local item,err=self.map_collections:rename(id,name); if not item then return nil,err end; local ok,saveErr=self:saveMapCollectionIndex(); if not ok then self:restoreMapCollectionState(before); return nil,saveErr end; self:presentMapCollections("Renamed map to "..name.."."); return item
end
function Main:backupMapCollection(id)
  local item=self.map_collections:get(id); if not item then return nil,"map collection does not exist" end
  local active=self.map_collections:active(); if not active or active.id~=id then local switched,err=self:switchMapCollection(id); if not switched then return nil,err end end
  local backupName=item.name.." Backup "..os.date("%Y-%m-%d %H:%M"); local backup,err=self:createMapCollection(backupName,{kind="local_map"}); if not backup then return nil,err end
  self:presentMapCollections("Backup created: "..backupName); return backup
end
function Main:deleteMapCollection(id)
  local active=self.map_collections:active(); if active and active.id==id then return nil,"switch to another map before deleting the active map" end
  local before=self.map_collections:exportState(); local token,stageErr=self.adapter:stageDeleteMapCollection(id); if not token then return nil,stageErr end
  local removed,err=self.map_collections:remove(id); if not removed then self.adapter:rollbackDeleteMapCollection(token); return nil,err end
  local indexed,indexErr=self:saveMapCollectionIndex(); if not indexed then self:restoreMapCollectionState(before); self.adapter:rollbackDeleteMapCollection(token); return nil,indexErr end
  local committed,commitErr=self.adapter:commitDeleteMapCollection(token); if not committed then return nil,"collection index was saved but snapshot cleanup failed: "..tostring(commitErr) end; self:presentMapCollections("Deleted "..removed.name.."."); return removed
end
function Main:newPersonalMap()
  local item,err=self:installMapCollection("Personal Map "..os.date("%Y-%m-%d %H%M"),{kind="local_map"})
  if item and self.automapper then
    self.automapper:onDisconnect()
    local data=self.adapter:getGMCP()
    if self:mapperEnabled() and data and data.Room and data.Room.Info then self:callAutomapper("onRoom",data.Room.Info) end
    self:refresh()
  end
  return item,err
end

function Main:installMapCollection(name,source,model,chart,previousCopy)
  local allowed,reason=self:canChangeMap()
  if not allowed then return nil,reason end
  if not model and (source.kind~="local_map" or chart) then return nil,"Missing map data." end
  local saved,saveErr=self:saveActiveMapCollection(true)
  if not saved then return nil,"Map switch stopped. "..tostring(saveErr) end
  local before=self.map_collections:exportState()
  local item,createErr=self.map_collections:create(name,source,true); if not item then return nil,createErr end
  self:closeLargeMap()
  if self.world_runtime then require("world_embed").close(self) end
  local function rollback(message)
    self:restoreMapCollectionState(before)
    return restorePreviousMap(self,saved,message)
  end
  local function install()
    local cleared,why=self.adapter:clearCurrentMap()
    if not cleared then return nil,why end
    if self.map.resetMapContext then self.map:resetMapContext() end
    if model then
      local plan,err=self.map_transfer:preview(model,{default="use_imported",rooms={}})
      if not plan then return nil,err end
      local applied,applyErr=self.map_transfer:apply(plan,self:mapTransferCreator())
      if not applied then return nil,applyErr end
    end
    if chart then
      local applied,err=self.map:applyChartDetails(chart,model)
      if not applied then return nil,err end
      local marked,markErr=self.adapter:markMapCollection(item.id)
      if not marked then return nil,markErr end
    end
    local metadata,err,_,proof=self.adapter:saveMapCollection(item.id,false,true)
    if not metadata then return nil,err end
    if chart and chart.stats and metadata.room_count~=chart.stats.rooms then return nil,"The World Map did not load completely." end
    if self.adapter.verifyCollection then
      local verified,why=self.adapter:verifyCollection(item.id,metadata,proof)
      if not verified then return nil,why end
    end
    local snapshot,snapshotErr=self.map_collections:updateSnapshot(item.id,metadata)
    if not snapshot then return nil,snapshotErr end
    if previousCopy then
      local kept,reason=self.map_collections:preserveCopy(previousCopy,item.id)
      if not kept then return nil,reason end
    end
    self.map_collections:setActive(item.id)
    return self:saveMapCollectionIndex()
  end
  local ok,result,why=pcall(install)
  if not ok or not result then
    local _,err=rollback(ok and why or result)
    if not self.map_collection_unsafe then pcall(self.adapter.deleteMapCollection,self.adapter,item.id) end
    return nil,err
  end
  showSelectedMap(self)
  return self.map_collections:get(item.id)
end

function Main:installDownloadedCollection(entry,model,name)
  local source={kind="library",artifact_id=model.provenance.artifact_id,publisher=model.provenance.publisher,slug=model.provenance.slug}
  local item,err=self:installMapCollection(name or entry.name,source,model)
  if not item then return nil,err end
  self:syncMapSpecialLines(true)
  self:presentMapCollections("Downloaded as a separate editable map: "..item.name)
  return item
end

function Main:downloadLibraryCollection(entry,replaceCurrent)
  if type(entry)~="table" then return nil,"select a shared map first" end
  local replaced=self.map_collections and self.map_collections:active(); local backup
  if replaceCurrent and replaced then local made,backupErr=self:backupMapCollection(replaced.id); if not made then return nil,"automatic backup failed: "..tostring(backupErr) end; backup=made end
  self.view.map_library_status="Downloading and verifying "..tostring(entry.name).."…"; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end
  local function failed(message) self:captureFailure("map_library",message,{operation=replaceCurrent and "replace_collection" or "download_collection",stage="download_or_validation"}); self.view.map_library_status="Map failed: "..tostring(message).." A sanitized report is ready."; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end end
  local started,err=self.adapter:downloadCatalogMap(entry,function(raw,downloadErr)
    if downloadErr then return failed(downloadErr) end; local model,validationErr=self.map_transfer:validate(raw); if not model then return failed(validationErr) end
    if model.provenance.publisher~=entry.publisher or model.provenance.slug~=entry.slug then return failed("map provenance does not match the catalog") end
    local item,installErr=self:installDownloadedCollection(entry,model,entry.name); if not item then return failed(installErr) end
    if replaceCurrent and replaced then local removed,removeErr=self:deleteMapCollection(replaced.id); if not removed then return failed(removeErr) end end
    self.view:setMapLibraryMode("collections"); self:presentMapCollections(replaceCurrent and ("Replaced the active map. Backup kept as "..tostring(backup and backup.name)..".") or ("Installed "..item.name.." as a separate editable map."))
  end)
  if not started then failed(err) end; return started,err
end
function Main:mergeLibraryIntoCurrent(entry)
  if type(entry)~="table" then return nil,"select a shared map first" end
  local active=self.map_collections and self.map_collections:active(); if not active then return nil,"active map collection is unavailable" end
  self.view.map_library_status="Downloading and checking "..tostring(entry.name).." before combining…"; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end
  local function failed(message) self.last_mapper_error=tostring(message); self.last_map_library_error=tostring(message); self:captureFailure("map_library",message,{operation="combine_collection",stage="download_or_validation"}); self.view.map_library_status="Combine failed: "..tostring(message).." A sanitized report is ready."; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end end
  local started,err=self.adapter:downloadCatalogMap(entry,function(raw,downloadErr)
    if downloadErr then return failed(downloadErr) end; local model,validationErr=self.map_transfer:validate(raw); if not model then return failed(validationErr) end
    if model.provenance.publisher~=entry.publisher or model.provenance.slug~=entry.slug then return failed("map provenance does not match the catalog") end
    local policies={default="keep_mine",rooms={}}; local plan,previewErr=self.map_transfer:preview(model,policies); if not plan then return failed(previewErr) end
    self.pending_map_import={name=entry.name,data=model,policies=policies,plan=plan,combine={base_id=active.id,base_name=active.name,incoming_name=entry.name,priority="primary"}}
    return self:reportMapImportPlan(plan,entry.name)
  end)
  if not started then failed(err) end; return started,err
end
function Main.installChatApi(namespace)
  local chat=type(namespace.chat)=="table" and namespace.chat or {}
  namespace.chat=chat
  chat.capture=function(category,text,metadata)
      local active=rawget(_G,"DGHUD"); local controller=active and active.controller; local chat=controller and controller.chat
      if not chat then return nil,"chatbox is not running" end
      return chat:capture(category,text,metadata)
    end
  chat.setFilter=function(filter)
      local active=rawget(_G,"DGHUD"); local controller=active and active.controller; local chat=controller and controller.chat
      if not chat then return nil,"chatbox is not running" end
      return chat:setFilter(filter)
    end
  chat.status=function()
      local active=rawget(_G,"DGHUD"); local controller=active and active.controller
      if not controller then return nil,"HUD is not running" end
      return controller:chatStatus()
    end
  Main.installColorizerApi(namespace)
  Main.installRunesApi(namespace)
  Main.installRollerApi(namespace)
  Main.installFailureApi(namespace)
  return chat
end
function Main.installFailureApi(namespace)
  local api=type(namespace.failures)=="table" and namespace.failures or {}; namespace.failures=api
  local function active() local root=rawget(_G,"DGHUD"); local controller=root and root.controller; return controller,controller and controller.failure_reports end
  api.last=function() local _,reports=active(); if not reports then return nil,"failure reporting is unavailable" end; return reports:lastReport() end
  api.report=function(category,message,context) local controller=active(); if not controller then return nil,"HUD is not running" end; return controller:captureFailure(category,message,context) end
  api.submitLast=function(done) local _,reports=active(); if not reports then return nil,"failure reporting is unavailable" end; return reports:submitReport(nil,done) end
  return api
end
function Main.installRollerApi(namespace)
  local api=type(namespace.roller)=="table" and namespace.roller or {}; namespace.roller=api
  local function active() local root=rawget(_G,"DGHUD"); local controller=root and root.controller; return controller and controller.roller end
  api.command=function(action) local roller=active(); if not roller then return nil,"autoroller is not running" end; return roller:command(action) end
  api.configure=function(values) local roller=active(); if not roller then return nil,"autoroller is not running" end; return roller:configure(values) end
  api.status=function() local roller=active(); if not roller then return nil,"autoroller is not running" end; local function copy(value) if type(value)~="table" then return value end; local out={}; for key,item in pairs(value) do out[key]=copy(item) end; return out end; return {active=roller.state.active,rolls=roller.state.rolls,last=copy(roller.state.last),best=copy(roller.state.best),config=copy(roller.cfg),session=roller:sessionSummary()} end
  api.session=function() local roller=active(); if not roller then return nil,"autoroller is not running" end; return roller:sessionSummary() end
  return api
end
local function runeCopy(item) return item and {name=item.name,remaining=item.remaining} or nil end
function Main.installRunesApi(namespace)
  local api=type(namespace.runes)=="table" and namespace.runes or {}; namespace.runes=api; api.items=api.items or {}; api.by_name=api.by_name or {}; api.remaining=api.remaining or {}
  api.get=function(name) local item=api.by_name[tostring(name or ""):lower()]; return runeCopy(item) end
  api.getRemaining=function(name) return api.remaining[tostring(name or ""):lower()] end
  api.all=function() local result={}; for i,item in ipairs(api.items) do result[i]=runeCopy(item) end; return result end
  return api
end
function Main.syncRunesApi(state)
  -- Validate legacy getters too; never let them expose a table rejected by
  -- the namespaced values/global-variable exporter.
  local items=state and state.runes and state.runes.items
  if items==nil then items={} end
  local rows,err=RuneVariables.snapshot(items)
  local valid=rows and true or nil
  local root=rawget(_G,"DGHUD"); if not root then return valid,err end
  local api=Main.installRunesApi(root); api.items={}; api.by_name={}; api.remaining={}
  for i,item in ipairs(rows or {}) do local copy=runeCopy(item); api.items[i]=copy; api.by_name[copy.name:lower()]=copy; api.remaining[copy.name:lower()]=copy.remaining end
  return valid,err
end
function Main.installColorizerApi(namespace)
  local api=type(namespace.colors)=="table" and namespace.colors or {}; namespace.colors=api
  local function active() local root=rawget(_G,"DGHUD"); local controller=root and root.controller; return controller,controller and controller.colorizer end
  api.setEnabled=function(value) local controller,colorizer=active(); if not colorizer then return nil,"colorizer is not running" end; return controller:setColorizerEnabled(value==true) end
  api.toggle=function() local controller,colorizer=active(); if not colorizer then return nil,"colorizer is not running" end; return controller:setColorizerEnabled(not colorizer.enabled) end
  api.setFeature=function(name,value) local controller,colorizer=active(); if not colorizer then return nil,"colorizer is not running" end; return controller:setColorFeature(tostring(name or ""):lower(),value==true) end
  api.status=function() local _,colorizer=active(); if not colorizer then return nil,"colorizer is not running" end; return colorizer:status() end
  api.getStyle=function(id) local controller=active(); if not controller then return nil,"colorizer is not running" end; return ColorStyles.resolve(controller.settings.colorization,id) end
  api.setStyle=function(id,style) local controller=active(); if not controller then return nil,"colorizer is not running" end; return controller:setColorStyle(id,style) end
  api.listStyles=ColorStyles.entries
  api.customRules=function() local controller=active(); if not controller then return nil,"colorizer is not running" end; local config=controller.settings.colorization or {}; return Settings.merge({},config.custom_rules or {}) end
  api.saveCustomRule=function(oldPhrase,rule) local controller=active(); if not controller then return nil,"colorizer is not running" end; return controller:setCustomHighlight(oldPhrase,rule) end
  api.deleteCustomRule=function(phrase) local controller=active(); if not controller then return nil,"colorizer is not running" end; return controller:deleteCustomHighlight(phrase) end
  return api
end
function Main:commitColorSettings(candidate)
  local normalized,err=require("color_preferences").snapshot(candidate)
  if not normalized then return nil,err end
  if self.adapter.saveColorSettings then
    local called,saved,saveErr=pcall(self.adapter.saveColorSettings,self.adapter,normalized)
    if not called or not saved then return nil,"Could not save color settings: "..tostring(called and saveErr or saved) end
  end
  self.settings.colorization=normalized; self.colorizer_enabled=normalized.enabled~=false
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.colorization=Settings.merge({},normalized) end
  if self.colorizer then
    local updated=OutputColorizer.new(self.adapter,self.colorizer_enabled,normalized)
    self.colorizer.colors=updated.colors; self.colorizer.features=updated.features; self.colorizer.styles=updated.styles
    self.colorizer.custom_rules=updated.custom_rules
    self.colorizer:setEnabled(self.colorizer_enabled)
  end
  if self.view then
    if self.view.setColorStyles then self.view:setColorStyles(normalized) end
    if self.view.setColorOptions and self.colorizer then self.view:setColorOptions(colorOptions(self.colorizer:status()))
    elseif self.view.setColorEnabled then self.view:setColorEnabled(self.colorizer_enabled) end
  end
  return true
end
function Main:setColorizerEnabled(enabled)
  if type(enabled)~="boolean" then return nil,"color toggle must be a boolean" end
  local candidate=Settings.merge({},self.settings.colorization or {}); candidate.enabled=enabled
  local saved,err=self:commitColorSettings(candidate); if not saved then return nil,err end
  return enabled
end
function Main:setColorFeature(name,enabled)
  if not self.colorizer then return nil,"colorizer is not running" end
  if type(enabled)~="boolean" then return nil,"color toggle must be a boolean" end
  if name~="highlights" and self.colorizer.features[name]==nil then return nil,"unknown color feature" end
  local candidate=Settings.merge({},self.settings.colorization or {}); candidate[name.."_enabled"]=enabled
  if name=="highlights" then for _,feature in ipairs({"portal","presence","attack","damage","danger","recovery","upkeep","spell","discovery","illumination","notice","world","skills"}) do candidate[feature.."_enabled"]=enabled end end
  local saved,err=self:commitColorSettings(candidate); if not saved then return nil,err end
  return enabled
end
function Main:setColorStyle(id,style)
  local validated,err=ColorStyles.validateStyle(id,style); if not validated then return nil,err end
  local candidate=Settings.merge({},self.settings.colorization or {})
  candidate.styles=type(candidate.styles)=="table" and candidate.styles or {}; candidate.styles[id]=validated
  return self:commitColorSettings(candidate)
end
function Main:setCustomHighlight(oldPhrase,rule)
  if type(rule)~="table" or getmetatable(rule)~=nil or type(rawget(rule,"phrase"))~="string" then return nil,"Enter a word or phrase to highlight." end
  if oldPhrase~=nil and type(oldPhrase)~="string" then return nil,"Invalid saved phrase." end
  local fold=require("color_preferences").foldCase
  local candidate=Settings.merge({},self.settings.colorization or {})
  candidate.custom_rules=type(candidate.custom_rules)=="table" and candidate.custom_rules or {}
  local found
  if oldPhrase~=nil then
    for index,saved in ipairs(candidate.custom_rules) do
      if type(saved.phrase)=="string" and fold(saved.phrase)==fold(oldPhrase) then found=index; break end
    end
    if not found then return nil,"Saved phrase was not found." end
  end
  if found then candidate.custom_rules[found]=rule else candidate.custom_rules[#candidate.custom_rules+1]=rule end
  return self:commitColorSettings(candidate)
end
function Main:deleteCustomHighlight(phrase)
  if type(phrase)~="string" then return nil,"Invalid saved phrase." end
  local fold=require("color_preferences").foldCase
  local candidate=Settings.merge({},self.settings.colorization or {})
  candidate.custom_rules=type(candidate.custom_rules)=="table" and candidate.custom_rules or {}
  for index,saved in ipairs(candidate.custom_rules) do
    if type(saved.phrase)=="string" and fold(saved.phrase)==fold(phrase) then
      table.remove(candidate.custom_rules,index)
      return self:commitColorSettings(candidate)
    end
  end
  return nil,"Saved phrase was not found."
end
function Main:clockDisplay()
  local real
  if type(self.adapter.localTime)=="function" then local ok,value=pcall(self.adapter.localTime,self.adapter); if ok then real=value end end
  if not real then real=os.date("%I:%M:%S %p"):gsub("^0","") end
  local game=self.clock and self.clock:current(self.adapter:epoch())
  local status=self.view and self.view.refresh_page and self.quiet_refresh and self.quiet_refresh:status()
  return {real_time=real,game_time=Clock.format(game),period=game and game.period or "—",auto_refresh=status,
    refresh_stats=status and self.quiet_refresh:diagnostics(),
    refresh_success=status and self.quiet_refresh.lastSuccess,
    refresh_history=status and self.quiet_refresh.history and self.quiet_refresh:history(),
    sidebar_health=self.quiet_refresh and self.quiet_refresh.indicators and self.quiet_refresh:indicators(),
    section_ages=status and self.quiet_refresh:sectionAges()}
end
-- Defer printing until after the trigger has finished hiding its own row.
-- The normal HUD clock drains one small batch without starting more timers.
function Main:flushSmartAlerts()
  local q=self.alert_queue
  if not q or (self.quiet_refresh and self.quiet_refresh.active) then return end
  self.alert_queue=nil
  if not self.started or not self.insight_identity or q.identity~=self.insight_identity then return end
  if self.adapter.reportSmartAlert then
    for _,message in ipairs(q) do pcall(self.adapter.reportSmartAlert,self.adapter,message) end
  end
  if q.sound and self.chat_sounds then pcall(self.chat_sounds.play,self.chat_sounds,"combat") end
end

function Main:setCombatCue(text)
  if not self.view then return end
  self.cue_expiry=text and self.adapter:epoch()+6 or nil
  if self.view.combat_cue~=text then
    self.view.combat_cue=text
    if self.view.roundtime_bar and self.view.updateRoundtime then
      self.view:updateRoundtime(self.view.roundtime_remaining,self.view.roundtime_total)
    end
  end
end

-- This also runs at the character menu, independently of History, map
-- visibility and game polling. Each file keeps its own guarded baseline.
function Main:retryProfileData(force)
  local now=os.time()
  if not force and self.storageCheck and now>=self.storageCheck and now-self.storageCheck<60 then return end
  self.storageCheck=now
  local changed=false
  local function retry(record)
    if not record or not record.retry then return end
    local ok,result=pcall(record.retry,record)
    if ok and result then changed=true;return true end
  end
  retry(self.training_returns)
  retry(self.roster)
  retry(self.sheets)
  if retry(self.repairs) and self.accountTools then self.accountTools.orders={} end
  retry(self.accountTools)
  local alerts=retry(self.insights and self.insights.smart)
  if self.list_pins and (alerts or self.list_pins.error) then self.list_pins:reset();changed=true end
  if changed then
    if self.sheets then self.sheets.offline=nil end
    if self.roster then self.roster.cache=nil end
    if self.view and self.view.account_page then self.view.account_page.savedParts=nil end
    if not force and self.started then self:refresh() end
  end
end

function Main:syncSheetSaving()
  local enabled=self.insights.enabled
  local sheet=self.sheets.active
  local room
  if enabled and not self.sheets.enabled and sheet and self.character_entry_started then
    local g=self.adapter:getGMCP()
    local status=g and g.Char and g.Char.Status
    if status and status.name==self.insight_identity and type(status.name)=="string"
        and status.name:lower()==sheet.key then room=g.Room and g.Room.Info end
  end
  self.sheets:setSaving(enabled,room)
end

function Main:refreshClock()
  self:retryProfileData()
  Load.pulse(self)
  if self.accountTools then self.accountTools:tick() end
  if self.cue_expiry and self.adapter:epoch()>=self.cue_expiry then self:setCombatCue(nil) end
  self:flushSmartAlerts()
  if self.quiet_refresh then self.quiet_refresh:tick() end
  if self.rune_learning then pcall(self.rune_learning.tick,self.rune_learning) end
  if self.spells then self.spells:tick() end
  if self.tactical then self.tactical:tick() end
  if self.shopping then self.shopping:tick() end
  if self.repairs and self.repairs:tick() and self.view.inventory_active=="repair" then self:refresh() end
  if self.insights and self.character_entry_started then
    local now=os.time()
    self.insights:tickHealing()
    if now>=(self.insight_checkpoint or 0) then
      self.insight_checkpoint=now+60
      local was=self.insights.enabled
      self.insights:checkpoint()
      if was~=self.insights.enabled then
        if self.sheets then self:syncSheetSaving() end
        if self.shopping then self.shopping:syncSaving() end
      end
      if self.shopping then self.shopping:checkpoint() end
    end
    if self.view and self.view.character_insights_visible then self.view:renderCharacterInsights() end
  end
  local clock=self:clockDisplay()
  if self.last_state then self.last_state.clock=clock end
  -- The game reports minutes of fuel. Count real seconds, independent of
  -- the accelerated world clock, and repaint only this card on a tick.
  local slots=self.last_state and self.last_state.equipment and self.last_state.equipment.slots
  if slots and self.equipped then
    local seconds=self.equipped:remaining(self.adapter:epoch())
    if seconds~=slots.seconds then
      slots.seconds=seconds
      if self.view and self.view.updateEquipment then self.view:updateEquipment(slots) end
    end
  end
  if self.view and type(self.view.updateClock)=="function" then self.view:updateClock(clock) end
  if self.world_mini and not self.world_mini:isRunning() then
    require("world_embed").close(self)
  end
  if self.visibility and self.last_state and self.last_state.visibility then
    local visibility=self.visibility:status()
    if visibility.stale~=self.last_state.visibility.stale then self:refresh() end
  end
  return clock
end
function Main:refresh(source)
  if self.quiet_refresh and self.quiet_refresh.applying then return true end
  Load.cancel(self)
  local started=Load.clock(self)
  local normalized=State.normalize(self.adapter:getGMCP(),self.collector and self.collector.snapshot or {})
  if self.equipped then normalized.equipment.slots=self.equipped:display(self.adapter:epoch()) end
  local posture=self.posture and self.posture:status() or nil
  if not posture and self.adapter.getPostureVariables then local ok,value=pcall(self.adapter.getPostureVariables,self.adapter); if ok and type(value)=="table" then posture=value end end
  if type(posture)=="table" then normalized.vitals.standing=posture.standing; normalized.vitals.sitting=posture.sitting; normalized.vitals.unconscious=posture.unconscious end
  if self.needs then normalized.needs=self.needs:status() end
  if self.visibility then normalized.visibility=self.visibility:status() end
  if self.roundtime_display~=nil then normalized.vitals.roundtime=self.roundtime_display end; normalized.clock=self:clockDisplay()
  if self.quiet_refresh and self.quiet_refresh.pack then
    normalized.inventory.backpack=self.quiet_refresh.pack.state
  end
  if self.repairs then
    normalized.inventory.repairs=self.repairs.orders
    normalized.inventory.repair_history=self.repairs.history
    normalized.inventory.repairs_unsaved=self.repairs.unsaved
  end
  normalized.runes_read_at=self.runes_read_at
  if not Main.syncRunesApi(normalized) then normalized.runes={items={}} end
  local signature=(normalized.vitals.psi.visible and "1" or "0")..(normalized.vitals.web.visible and "1" or "0")
  self.last_state=normalized
  if signature~=self.layout_vitals_signature then self:applyResponsiveLayout(normalized) end
  normalized.spells=self.spells and self.spells:status() or {items={},known=false}
  local pins=self.list_pins and self.list_pins:get()
  if pins then
    normalized.skill_pins=pins.skills
    normalized.skill_order=pins.order.skills
    for _,kind in ipairs({"runes","spells"}) do
      local layout=pins.order[kind]
      local order=require("list_order")
      if next(pins[kind]) or order.custom(layout) then
        normalized[kind].items=order.sorted(kind,normalized[kind].items,pins[kind],layout)
      end
    end
  end
  normalized.tactical=self.tactical and self.tactical:status() or nil
  if source=="vitals" and self.view.updateVitals and self.view:updateVitals(normalized) then
    Load.done(self,started)
    return true
  end
  self.view:update(normalized,true); if self.chat then self.chat:syncCharacter() end
  self:syncMapSpecialLines()
  Load.done(self,started)
  return true
end
function Main:refreshCharacterData()
  local function failed(message) if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,message) end; return nil,message end
  if not self.collector or type(self.collector.restartRefresh)~="function" then return failed("HUD command collector is unavailable") end
  local active=self.character_entry_started==true
  if self.adapter.isCharacterActive then local ok,value=pcall(self.adapter.isCharacterActive,self.adapter); active=active and ok and value==true end
  if not active then return failed("Log into a character before refreshing HUD data.") end
  local started,err=self.collector:restartRefresh()
  if not started then return failed(err or "Another request is in progress. Wait a moment and try again.") end
  if not self.quiet_refresh and self.adapter.reportCharacterRefresh then self.adapter:reportCharacterRefresh() end
  return true
end
local function displayTextPresetName(scale)
  scale=tonumber(scale) or 1
  local selected,difference="normal",math.huge
  for name,value in pairs(displayTextPresets) do local distance=math.abs(scale-value); if distance<difference then selected,difference=name,distance end end
  return selected
end
function Main:displayPreferences(overrides)
  local display=type(self.settings.display)=="table" and self.settings.display or {}
  local result={side_text_scale=tonumber(display.side_text_scale) or 1,
    auto_wrap=self:mainConsoleAutoWrapEnabled(),align_input=self:mainInputAligned(),
    main_skills=self:mainSkillsEnabled(),skill_filter=self:skillFilterEnabled(),visibility_status=display.visibility_status~=false,
    shoprenew=self:quickActionEnabled("shoprenew"),shoprenewall=self:quickActionEnabled("shoprenewall"),shoprenewmissing=self:quickActionEnabled("shoprenewmissing"),trainall=self:quickActionEnabled("trainall"),
    movement_buttons=display.movement_buttons==true,
    refresh_profile=Settings.profile(display.refresh_profile),avoid_falls=display.avoid_falls==true,
    refresh_on_login=display.refresh_on_login~=false,smart_refresh=display.smart_refresh==true,
    auto_refresh_seconds=Settings.refreshSeconds(display.auto_refresh_seconds),
    auto_refresh_sections=Settings.refreshSections(display.auto_refresh_sections),
    combine_skills_runes=self:combinedSkillsRunesEnabled(),skills_runes_tab=self:skillsRunesTab(),
    main_skill_sort=SkillSort.normalize(display.main_skill_sort),
    sidebar_skill_sort=SkillSort.normalize(display.sidebar_skill_sort)}
  for key,value in pairs(overrides or {}) do result[key]=value end
  return result
end
function Main:changeAutoRefresh(key)
  local candidate=self:displayPreferences()
  if type(key)=="number" and Settings.refreshSeconds(key)==key then
    candidate.auto_refresh_seconds=key
  elseif key=="stop_all" then
    candidate.auto_refresh_seconds,candidate.smart_refresh,candidate.refresh_on_login=0,false,false
  elseif key=="login" then candidate.refresh_on_login=not candidate.refresh_on_login
  elseif key=="profile" then candidate.refresh_profile=Settings.nextProfile(candidate.refresh_profile)
  elseif key=="avoid_falls" then candidate.avoid_falls=not candidate.avoid_falls
  elseif key=="smart" then
    candidate.smart_refresh=not candidate.smart_refresh
  elseif candidate.auto_refresh_sections[key]~=nil then
    candidate.auto_refresh_sections[key]=not candidate.auto_refresh_sections[key]
  else return nil,"Unknown refresh control." end
  local ok,saved=pcall(self.adapter.saveDisplaySettings,self.adapter,candidate)
  if not ok or not saved then return nil,"Could not save refresh settings." end
  local display=self.settings.display
  display.refresh_profile,display.avoid_falls=candidate.refresh_profile,candidate.avoid_falls
  display.refresh_on_login=candidate.refresh_on_login
  display.smart_refresh=candidate.smart_refresh
  display.auto_refresh_seconds=candidate.auto_refresh_seconds
  display.auto_refresh_sections=candidate.auto_refresh_sections
  local root=rawget(_G,"DGHUD")
  if root then
    root.user_settings=root.user_settings or {}
    root.user_settings.display=root.user_settings.display or {}
    root.user_settings.display.refresh_profile=display.refresh_profile
    root.user_settings.display.avoid_falls=display.avoid_falls
    root.user_settings.display.refresh_on_login=display.refresh_on_login
    root.user_settings.display.smart_refresh=display.smart_refresh
    root.user_settings.display.auto_refresh_seconds=display.auto_refresh_seconds
    root.user_settings.display.auto_refresh_sections=Settings.refreshSections(display.auto_refresh_sections)
  end
  if self.quiet_refresh and key~="avoid_falls" then self.quiet_refresh:settingsChanged() end
  return candidate
end
function Main:skillSettings()
  local display=self:displayPreferences()
  return {main_skills=display.main_skills,skill_filter=display.skill_filter,shoprenew=display.shoprenew,shoprenewall=display.shoprenewall,shoprenewmissing=display.shoprenewmissing,trainall=display.trainall,main_skill_sort=display.main_skill_sort,sidebar_skill_sort=display.sidebar_skill_sort}
end
function Main:quickActionEnabled(name)
  return not (type(self.settings.display)=="table" and self.settings.display[name]==false)
end
-- Older installations can still use the HUD shortcut until DGCore supplies
-- TrainAll. The Core alias owns keyboard dispatch when both are installed.
local function coreTrainAll()
  local core=rawget(_G,"DGCore")
  return core and core.trainall
end

Main.coreTrainAll=true

function Main:runQuickAction(name)
  local training=coreTrainAll()
  if training and training.busy() then return nil,"TrainAll is running. Use trainallstop to stop it." end
  if not self.started or not self.quick_actions then return nil,"Quick commands are unavailable. Run dghud reload." end
  if self.quick_actions:busy() then return nil,"A shortcut is already running. Use shoprenewstop or trainallstop to stop it." end
  if (self.collector and self.collector.active) or (self.quiet_refresh and self.quiet_refresh.active) then return nil,"Character data is still refreshing. Wait, then try again." end
  if self.skill_display then self.skill_display:cancel() end
  return self.quick_actions:start(name)
end
function Main:combinedSkillsRunesEnabled()
  return not (type(self.settings.display)=="table" and self.settings.display.combine_skills_runes==false)
end
function Main:skillsRunesTab()
  local tab=type(self.settings.display)=="table" and self.settings.display.skills_runes_tab
  return (tab=="tactical" or tab=="runes" or tab=="spells") and tab or "skills"
end
local function saveSidebarPreference(self,key,value,viewMethod)
  local function failed()
    local message=key=="movement_buttons" and "Could not save movement buttons. Try again."
      or "Could not save Skills / Runes settings. Try again."
    if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,message) end
    return nil,message
  end
  if type(self.adapter.saveDisplaySettings)~="function" then return failed() end
  local candidate=self:displayPreferences({[key]=value})
  -- Persist before changing active, user, or view state. A failed write must
  -- leave the visible selection and all other display preferences intact.
  local called,saved=pcall(self.adapter.saveDisplaySettings,self.adapter,candidate)
  if not called or not saved then return failed() end
  self.settings.display=type(self.settings.display)=="table" and self.settings.display or {}
  self.settings.display[key]=value
  local root=rawget(_G,"DGHUD")
  if root then
    root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}
    root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}
    root.user_settings.display[key]=value
  end
  if self.view and type(self.view[viewMethod])=="function" then self.view[viewMethod](self.view,value) end
  return value
end
function Main:setMovementButtons(enabled)
  if type(enabled)~="boolean" then return nil,"Choose ON or OFF for Movement Buttons." end
  local saved,err=saveSidebarPreference(self,"movement_buttons",enabled,"setMovementButtons")
  if saved~=nil then self:applyResponsiveLayout() end
  return saved,err
end
function Main:setCombinedSkillsRunes(enabled)
  if type(enabled)~="boolean" then return nil,"Choose ON or OFF for Combined Skills / Runes." end
  return saveSidebarPreference(self,"combine_skills_runes",enabled,"setCombinedSkillsRunes")
end
function Main:setSkillsRunesTab(tab)
  if tab~="skills" and tab~="runes" and tab~="spells" and tab~="tactical" then return nil,"Choose Skills, Runes, Spells or Tactical." end
  return saveSidebarPreference(self,"skills_runes_tab",tab,"setSkillsRunesTab")
end
function Main:setSkillSettings(config)
  if type(config)~="table" or type(config.main_skills)~="boolean" then return nil,"Choose whether main skill formatting is on or off." end
  if config.skill_filter~=nil and type(config.skill_filter)~="boolean" then return nil,"Choose whether skill filters are on or off." end
  local mainSort,mainErr=SkillSort.validate(config.main_skill_sort)
  if not mainSort then return nil,mainErr end
  local sidebarSort,sidebarErr=SkillSort.validate(config.sidebar_skill_sort)
  if not sidebarSort then return nil,sidebarErr end
  local filterEnabled=config.skill_filter
  if filterEnabled==nil then filterEnabled=self:skillFilterEnabled() end
  local candidate=self:displayPreferences({main_skills=config.main_skills,skill_filter=filterEnabled,main_skill_sort=mainSort,sidebar_skill_sort=sidebarSort})
  for _,key in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall"}) do
    if config[key]~=nil then
      if type(config[key])~="boolean" then return nil,"Choose ON or OFF for "..key.."." end
      candidate[key]=config[key]
    end
  end
  if self.adapter.saveDisplaySettings then
    local called,saved,err=pcall(self.adapter.saveDisplaySettings,self.adapter,candidate)
    if not called or not saved then return nil,"Could not save skill settings. Try again: "..tostring(called and err or saved) end
  end
  local wasEnabled=self:mainSkillsEnabled()
  local wasFilterEnabled=self:skillFilterEnabled()
  self.settings.display=type(self.settings.display)=="table" and self.settings.display or {}
  for key,value in pairs(candidate) do self.settings.display[key]=value end
  local root=rawget(_G,"DGHUD")
  if root then
    root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}
    root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}
    for key,value in pairs(candidate) do root.user_settings.display[key]=type(value)=="table" and Settings.merge({},value) or value end
  end
  if self.skill_display then
    if wasFilterEnabled and not filterEnabled then self.skill_display:cancel() end
    if wasEnabled~=config.main_skills then self.skill_display:setEnabled(config.main_skills) end
    self.skill_display:setSort(mainSort)
  end
  if self.collector then self.collector.native_skill_arguments=not filterEnabled end
  if self.quick_actions then self.quick_actions:settingsChanged() end
  if self.view and self.view.setMainSkillsEnabled then self.view:setMainSkillsEnabled(config.main_skills) end
  if self.view and self.view.setSkillSortPreferences then self.view:setSkillSortPreferences(self:skillSettings()) end
  return self:skillSettings()
end
function Main:setDisplayTextSize(action)
  local function failed(message) if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,message) end; return nil,message end
  action=tostring(action or "status"):lower():match("^%s*(.-)%s*$")
  local current=displayTextPresetName(self.settings.display and self.settings.display.side_text_scale)
  if action=="status" or action=="" then if self.view and self.view.setDisplayTextSize then self.view:setDisplayTextSize(current) end; if self.adapter.reportDisplayTextScale then self.adapter:reportDisplayTextScale(current:gsub("^%l",string.upper)) end; return current end
  local scale=displayTextPresets[action]; if not scale then return failed("Usage: dghud text [small|normal|large|status]") end
  local candidate=self:displayPreferences({side_text_scale=scale})
  if self.adapter.saveDisplaySettings then local saved,err=self.adapter:saveDisplaySettings(candidate); if not saved then return failed("Could not save HUD text size: "..tostring(err)) end end
  self.settings.display=type(self.settings.display)=="table" and self.settings.display or {}; self.settings.display.side_text_scale=scale
  local root=rawget(_G,"DGHUD"); if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}; root.user_settings.display.side_text_scale=scale end
  if self.view and self.view.setDisplayTextSize then self.view:setDisplayTextSize(action) end
  self:applyResponsiveLayout(self.last_state); self:refresh()
  if self.adapter.reportDisplayTextScale then self.adapter:reportDisplayTextScale(action:gsub("^%l",string.upper)) end
  return action
end
function Main:mainSkillsEnabled()
  return not (self.settings.display and self.settings.display.main_skills==false)
end
function Main:skillFilterEnabled()
  return not (self.settings.display and self.settings.display.skill_filter==false)
end
function Main:requestSkills(query,originalCommand)
  local filter,err=SkillDisplay.normalizeFilter(query)
  if filter==nil then return nil,err end
  if not self:skillFilterEnabled() then
    -- sendCommand uses Mudlet send(), not alias expansion. Forward the native
    -- command once without changing character-name casing or starting a filter.
    local command="skill "..query
    if type(originalCommand)=="string" and #originalCommand<=#query+64 and not originalCommand:find("%c")
        and originalCommand:match("^[Ss][Kk][Ii][Ll][Ll]%s+(.+)$")==query then command=originalCommand end
    if self.skill_display then self.skill_display:cancel() end
    local called,sent,sendErr=pcall(self.adapter.sendCommand,self.adapter,command)
    if not called or sent==false or (sent==nil and sendErr~=nil) then return nil,"Could not send your skill command. Try again." end
    return true
  end
  local display=self.skill_display
  if not self.started or not display or not display.started then return nil,"Skill filtering is unavailable. Run dghud reload and try again." end
  if self.collector and self.collector.active then return nil,"Character data is still refreshing. Try your skill command again when it finishes." end
  if self.skills_filter_sending or display:filterPending() then return nil,"A skill list is already loading. Wait for it, then try again." end
  local prepared,prepareErr=display:requestFilter(filter)
  if not prepared then return nil,prepareErr end
  -- Always request the full table: the collector keeps every skill, while the
  -- main console applies this one-request filter after all raw rows are captured.
  self.skills_filter_sending=true
  local called,sent,sendErr=pcall(self.adapter.sendCommand,self.adapter,"skill")
  self.skills_filter_sending=nil
  if not called or sent==false or (sent==nil and sendErr~=nil) then
    display:cancel(); return nil,"Could not request skills. Try again."
  end
  return true
end
function Main:setMainSkillsEnabled(enabled)
  local function failed(message)
    if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,message) end
    return nil,message
  end
  if type(enabled)~="boolean" then return failed("Main skills display must be on or off.") end
  local display=self.settings.display or {}
  local candidate=self:displayPreferences({main_skills=enabled})
  if self.adapter.saveDisplaySettings then
    local called,saved,err=pcall(self.adapter.saveDisplaySettings,self.adapter,candidate)
    if not called or not saved then return failed("Could not save main skills display: "..tostring(called and err or saved)) end
  end
  self.settings.display=display; display.main_skills=enabled
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}; root.user_settings.display.main_skills=enabled end
  if self.skill_display then self.skill_display:setEnabled(enabled) end
  if self.view and self.view.setMainSkillsEnabled then self.view:setMainSkillsEnabled(enabled) end
  return enabled
end
function Main:mainConsoleAutoWrapEnabled()
  return not (self.settings.display and self.settings.display.auto_wrap==false)
end
function Main:setMainConsoleAutoWrap(enabled)
  if type(enabled)~="boolean" then return nil,"automatic main-window wrap must be a boolean" end
  local current=self:mainConsoleAutoWrapEnabled()
  if current==enabled then return enabled end
  local display=self.settings.display or {}
  local candidate=self:displayPreferences({auto_wrap=enabled})
  if self.adapter.saveDisplaySettings then local saved,err=self.adapter:saveDisplaySettings(candidate); if not saved then return nil,"Could not save automatic main-window wrap: "..tostring(err) end end
  if enabled and self.adapter.getMainConsoleWrap then
    local read,value=pcall(self.adapter.getMainConsoleWrap,self.adapter)
    if read and tonumber(value) and tonumber(value)>=1 then self.original_main_console_wrap=math.floor(tonumber(value)) end
  end
  self.settings.display=display; display.auto_wrap=enabled
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}; root.user_settings.display.auto_wrap=enabled end
  if not enabled then
    if self.original_main_console_wrap and self.adapter.setMainConsoleWrap then pcall(self.adapter.setMainConsoleWrap,self.adapter,self.original_main_console_wrap) end
    self.main_console_wrap_columns=nil
  end
  if self.view and self.view.setMainConsoleAutoWrap then self.view:setMainConsoleAutoWrap(enabled) end
  self:applyResponsiveLayout(self.last_state)
  return enabled
end
function Main:mainInputAligned()
  return self.settings.display and self.settings.display.align_input==true or false
end
function Main:baseUIStatus()
  if self.adapter.baseUIStatus then return self.adapter:baseUIStatus() end
  return {available=false,visible=false,fresh=false}
end
function Main:syncBaseUI()
  local status=self:baseUIStatus()
  local changed=false
  -- A fresh Mudlet starter dock has no saved visibility choice. Stand aside
  -- once, while preserving explicit baseui show/hide and another game's UI.
  if status.available and status.fresh and self.adapter.setBaseUIVisible then
    local ok,err=self.adapter:setBaseUIVisible(false)
    if not ok then
      if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,"Mudlet UI: "..tostring(err)) end
    else changed=true end
    status=self:baseUIStatus()
  end
  if self.view and self.view.setBaseUIVisible then self.view:setBaseUIVisible(status.visible,status.available) end
  if changed and self.started then self:applyResponsiveLayout(self.last_state) end
  return status
end
function Main:setBaseUIVisible(enabled)
  if type(enabled)~="boolean" then return nil,"Mudlet UI visibility must be on or off" end
  if not self.adapter.setBaseUIVisible then return nil,"Mudlet's starter UI is unavailable in this profile" end
  local ok,err=self.adapter:setBaseUIVisible(enabled)
  if not ok then
    if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,err) end
    return nil,err
  end
  local status=self:baseUIStatus()
  if self.view and self.view.setBaseUIVisible then self.view:setBaseUIVisible(status.visible,status.available) end
  self:applyResponsiveLayout(self.last_state)
  return status.visible
end
function Main:applyMainInputAlignment(enabled,layout,retainBaseline)
  if not self.adapter.setMainInputAlignment then
    if enabled then return nil,"Input alignment requires Mudlet 5.0 or newer." end
    return true
  end
  local called,applied,err,pauseReason=pcall(self.adapter.setMainInputAlignment,self.adapter,enabled,layout or self.current_layout,nil,retainBaseline)
  if not called then return nil,tostring(applied) end
  self.input_alignment_pause_reason=applied and pauseReason or nil
  if self.view and self.view.setMainInputAligned then self.view:setMainInputAligned(self:mainInputAligned(),self.input_alignment_pause_reason) end
  if self.input_alignment_pause_reason~=self.reported_input_alignment_pause then
    self.reported_input_alignment_pause=self.input_alignment_pause_reason
    if self.input_alignment_pause_reason and self.adapter.reportCommandError then
      pcall(self.adapter.reportCommandError,self.adapter,self.input_alignment_pause_reason)
    end
  end
  return applied,err
end
function Main:setMainInputAligned(enabled)
  local function failed(message)
    if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,message) end
    return nil,message
  end
  if type(enabled)~="boolean" then return failed("input alignment must be a boolean") end
  local current=self:mainInputAligned()
  if enabled==current then return enabled end
  local applied,err=self:applyMainInputAlignment(enabled,nil,not enabled)
  if not applied then return failed("Could not align input: "..tostring(err)) end
  local display=self.settings.display or {}
  local candidate=self:displayPreferences({align_input=enabled})
  if self.adapter.saveDisplaySettings then
    local saved,saveErr=self.adapter:saveDisplaySettings(candidate)
    if not saved then
      local restored,restoreErr=self:applyMainInputAlignment(current)
      return failed("Could not save input alignment: "..tostring(saveErr)..(restored and "" or "; could not restore previous input: "..tostring(restoreErr)))
    end
  end
  self.settings.display=display; display.align_input=enabled
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}; root.user_settings.display.align_input=enabled end
  self.input_alignment_error=nil
  if self.view and self.view.setMainInputAligned then self.view:setMainInputAligned(enabled,self.input_alignment_pause_reason) end
  self:applyResponsiveLayout(self.last_state)
  return enabled
end
function Main:layoutStatus()
  local layout=self.current_layout or self:applyResponsiveLayout(self.last_state)
  local contract=tostring(self.settings and self.settings.view_contract or "")
  if #contract>12 then contract=contract:sub(1,12) end
  local wrapColumns=tonumber(self.main_console_wrap_columns)
  if not wrapColumns and self.adapter.getMainConsoleWrap then local read,value=pcall(self.adapter.getMainConsoleWrap,self.adapter); if read then wrapColumns=tonumber(value) end end
  return {
    window_width=tonumber(layout.window_width) or 0,
    window_height=tonumber(layout.window_height) or 0,
    mode=tostring(layout.mode or "unknown"),
    left_width=tonumber(layout.left) or 0,
    center_width=tonumber(layout.console_width) or 0,
    right_width=tonumber(layout.right) or 0,
    chat_height=tonumber(layout.chat_height) or 0,
    right_lists_mode=tostring(layout.right_lists_mode or "hidden"),
    body_font=tonumber(layout.body_font) or 0,
    list_font=tonumber(layout.list_font) or 0,
    chat_font=tonumber(layout.chat_font) or 0,
    text_preset=displayTextPresetName(self.settings.display and self.settings.display.side_text_scale),
    wrap_columns=wrapColumns or 0,
    wrap_mode=self:mainConsoleAutoWrapEnabled() and "automatic" or "manual",
    view_schema=tonumber(self.settings and self.settings.view_schema) or 0,
    view_contract=contract~="" and contract or "unavailable",
  }
end
function Main:reportLayoutStatus()
  local status=self:layoutStatus()
  if self.adapter and type(self.adapter.reportLayoutStatus)=="function" then
    local ok,result=pcall(self.adapter.reportLayoutStatus,self.adapter,status)
    if ok then return result end
  end
  return status
end
function Main:onClockSync(value)
  local ok,err=self.clock:sync(value,self.adapter:epoch())
  if not ok then return nil,err end
  -- A grouped refresh repaints the clock with the rest of the batch. Avoid
  -- re-entering the scheduler while its other reports are still being applied.
  if not (self.quiet_refresh and self.quiet_refresh.applying) then self:refreshClock() end
  return true
end
function Main:scheduleClockTick()
  if self.clock_timer then return true end
  local starter=self.adapter.startClockTimer
  if type(starter)~="function" then return nil,"clock timer is unavailable" end
  local id,err=starter(self.adapter,function() if self.started then self:refreshClock() end end)
  if not id then return nil,err or "clock timer could not be created" end
  self.clock_timer=id; return true
end
function Main:scheduleKeybindingRetry()
  local manager=self.keybindings
  if self.keybinding_retry_timer or not manager then return false end
  local status=manager:status()
  if status.enabled~=true or status.active>0 or #status.conflicts==0 then return false end
  local callback=function()
    self.keybinding_retry_timer=nil
    if not self.started or self.keybindings~=manager then return end
    local ok,err=pcall(manager.start,manager)
    if not ok then self:captureFailure("keybindings",err,{operation="deferred_start"}) end
  end
  local called,id,err=pcall(self.adapter.schedule,self.adapter,0.05,callback)
  if not called or not id then
    self:captureFailure("keybindings",called and (err or "retry timer could not be created") or id,{operation="deferred_schedule"})
    return false
  end
  self.keybinding_retry_timer=id
  return true
end
function Main:characterName()
  if self.character_entry_name and self.character_entry_name~="" then return self.character_entry_name end
  return self.last_state and self.last_state.character and self.last_state.character.full_name or nil
end
-- Observe live server lines even when the chatbox or polling is disabled.
-- Neither chat history nor a typed command confirms a change of language.
function Main:observeLanguage(line)
  if not self.character_entry_started or self.creation_paused or type(line)~="string" then return end
  local name
  if line:find("You are now speaking ",1,true) then name=Parser.languageChange(line) end
  if not name and line:find(" in ",1,true) and line:find(', "',1,true) then
    local character=self:characterName()
    local speech=ChatParser.parse(line,character)
    if not speech or not speech.language or not speech.language:match("^%u[%a'%-]*$") or #speech.language>32 then return end
    if speech.category=="OWN" or (speech.category=="ROOM" and speech.speaker and
        speech.speaker==require("chat_outgoing").serverName(character,self.adapter:getGMCP())) then
      name=speech.language
    end
  end
  if not name then return end
  local snapshot=self.collector.snapshot
  local batch=self.quiet_refresh and self.quiet_refresh.active
  if batch and batch.rows["info languages"] then batch.newerLanguage=true end
  if snapshot.language and snapshot.language.current==name then return end
  snapshot.language={current=name}
  self.collector.onChange(snapshot,"language",snapshot.language)
end

function Main:roundtimeHandoff()
  local snapshot=self.roundtime:handoff()
  snapshot.resting=self.posture and self.posture.resting==true or false
  local check=self.roundtime_check
  snapshot.delay_check_suspended=self.roundtime_check_suspended==true or (check~=nil and
    (check.suspended==true or check.paused==true or check.sending~=nil or #check.pending>0))
  local status=self.last_state and self.last_state.character
  snapshot.character=self.character_entry_name or self.roundtime_character or (status and status.name)
  return snapshot
end
local function startInsights(hud,name)
  if not hud.insights or not hud.character_entry_started then return end
  if not name or name=="" then
    local data=hud.adapter:getGMCP()
    name=data and data.Char and data.Char.Status and data.Char.Status.name
  end
  local first=type(name)=="string" and name:match("^%s*(%S+)")
  if not first then return end
  if hud.roster then
    local data=hud.adapter:getGMCP()
    hud.roster:entered(first,data and data.Char and data.Char.Status)
  end
  if hud.trainers then hud.trainers:start(first) end
  -- Load expenses even when the last outstanding order was collected.
  if hud.repairs then
    hud.repairs:start(first)
    if #hud.repairs.orders>0 or hud.repairs.history.count>0 then hud:refresh() end
  end
  hud.insights:start(first)
  if not hud.insights:snapshot().active then return end
  if not hud.shopping or not hud.shopping:live() then
    hud.shopping=require("shopping").new(hud.insights,function(message)
      if hud.adapter.reportQuickAction then hud.adapter:reportQuickAction(message) end
    end)
    local data=hud.adapter:getGMCP()
    hud.shopping.runeLearning=hud.rune_learning
    local identity=data and data.Char and data.Char.Status and data.Char.Status.name
    if type(identity)=="string" and identity:lower()==first:lower() then
      local room=data.Room and data.Room.Info
      hud.shopping:location(room)
      if room then hud.insights.run.hunt:location(room.num,room.name) end
    end
  end
  if hud.sheets then
    hud.sheets:start(first)
    if hud.accountTools and hud.sheets.active then hud.accountTools.orders[hud.sheets.active.key]=nil end
  end
  hud.insight_identity=first
  if hud.map_review then hud.map_review:observe("character") end
  hud.insight_checkpoint=os.time()+60
end

function Main:onShopLine(line)
  if self.rune_learning then self.rune_learning:implantReceipt(line) end
  local result
  if self.shopping then
    local gold,silver
    result,gold,silver=self.shopping:feed(line)
    if result and self.insight_identity and self.insights.run then
      require("journal").money(self.insights.run,result,gold,silver)
      self.insights.run.hunt:transaction(result,gold,silver)
    end
    if (result=="buy" or result=="sell" or result=="renew") and self.map and self.map.currentTransferScope then
      local v=self.shopping.s.visit
      if v and v.room>0 and not v.lookedUp then
        v.lookedUp=true
        local scope=self.map:currentTransferScope(v.room)
        if scope then
          local area=scope.subarea_name
          if not area or area=="" then area=scope.area_name end
          self.shopping:location({num=v.room,area=v.area},area)
        end
      end
    end
  elseif self.quick_actions and self.quick_actions:busy() then
    local event=self.shop_fallback:feed(line)
    result=event and event.renewal and event.kind
  end
  if self.quiet_refresh and result then self.quiet_refresh:onEvent(result) end
  if result=="refusal" and self.quick_actions then self.quick_actions:onShopRefusal() end
end

function Main:shopAction(action,value)
  local shop=self.shopping
  if not shop or not shop:live() then return nil,"Enter the world first." end
  if action=="close" then
    self.quick_actions:endVisit()
    return shop:close()
  end
  if action=="history" then return shop:history(value) end
  if action=="forget" and value then return shop:forget(value) end
  if action=="reset" then return shop:command("","") end
  if action=="preview" then
    local id=value and value.room
    local unavailable="Saved location only. No matching route on this map."
    if not id or id<=0 or not self.settings.world_map or not self:mapperEnabled() or not self.map then return nil,unavailable end
    if self.walker:active() or self.automapper.pending then return nil,"Finish moving first." end
    if id==self.automapper:currentRoom() then return nil,"You are already here." end
    local ok,room=pcall(self.map.getRoom,self.map,id)
    local function title(s) return tostring(s or ""):lower():gsub("%s+"," "):gsub("%.$","") end
    if not ok or not room or title(value.shop)=="" or title(room.name)~=title(value.shop)
        or not require("world_preview").compute(self,id) then return nil,unavailable end
    local v,err=self:openLargeMap()
    if type(v)~="table" or v.readOnly or not v.known or not v.known[id] then return nil,err or unavailable end
    v.embed:choose({id=id})
    if not v.preview or v.preview.destination~=id then return nil,unavailable end
    self.view:hideCharacterInsights()
    return true
  end
  if action=="bags" or action=="weaves" then
    if self.quick_actions:busy() then return nil,"Finish the current shortcut first." end
    return self.collector:request(action=="bags" and "inventory" or "info magick",function(parsed,err)
      if not parsed and self.shopping==shop and shop:live() and self.adapter.reportCommandError then
        self.adapter:reportCommandError(err or "Could not refresh. Try again.")
      end
    end)
  end
  return nil,"Unknown shopping action."
end

function Main:characterReport()
  local result=self.insights:report()
  if self.shopping then result.shopping=self.shopping:report() end
  local skills=self.collector and self.collector.snapshot.skills
  result.ready_now={}
  result.skills_known=result.active and skills and type(skills.items)=="table" and #skills.items>0 or false
  if result.skills_known then
    for _,item in ipairs(skills.items) do
      if tonumber(item.remain)==0 and (result.showLayHands or SkillSort.canonicalName(item.name)~="Channeling") then
        table.insert(result.ready_now,{name=item.name,level=item.level,id=SkillDisplay.skillId(item.name)})
      end
    end
    table.sort(result.ready_now,function(a,b) return a.name<b.name end)
    result.ready_now=SkillSort.prioritize(result.ready_now)
  end
  return result
end

local function resetTemporaryStatus(hud)
  if hud.spells then hud.spells:reset() end
  if hud.tactical then hud.tactical:reset() end
  hud:setCombatCue(nil)
  if hud.posture then hud.posture:reset() end
  if hud.assign then hud.assign:reset() end
  if hud.view and hud.view.setAssignNotice then hud.view:setAssignNotice(nil) end
end

-- Creation outlives the rolling loop. Once the game is collecting answers,
-- neither a cached GMCP name, a bare prompt nor a timer can resume polling.
function Main:pauseForCreation()
  if self.creation_paused then return end
  self.creation_paused=true
  if self.collector then
    self.collector:cancelActive()
    self.collector.lookup=nil
    self.collector.refreshed=false
    self.collector.active_character=nil
  end
  if self.character_entry_started then
    self:onCharacterExit("Character creation",true)
  else
    if self.quiet_refresh then self.quiet_refresh:reset() end
    if self.roundtime_check then self.roundtime_check:reset() end
  end
end

function Main:onCharacterEntry(name)
  name=tostring(name or ""):match("^%s*(.-)%s*$")
  if self.creation_paused then
    -- The collector supplies a name only for the game's actual welcome.
    if name=="" then return false end
    if self.roller then self.roller:onDisconnect() end
    if self.quiet_refresh then self.quiet_refresh:reset() end
    self.creation_paused=nil
  end
  if self.character_entry_started and (name=="" or name==self.character_entry_name) then
    if name~="" then self.outgoing_session_confirmed=true end
    return false
  end
  local previousName=self.character_entry_name or self.roundtime_character
  if self.wealth_display then self.wealth_display:cancel() end
  if name~="" and previousName and name~=previousName then self:onCharacterExit() end
  self.character_entry_started=true; self.character_entry_name=name~="" and name or self.character_entry_name
  if self.settings and self.settings.world_map then pcall(function() require("world_map").offerUpdate(self) end) end
  if name~="" then self.outgoing_session_confirmed=true end
  -- A reload while already in the world has no new welcome line. Preserve
  -- the posture variables that the existing tracker just handed back to us.
  if name~="" then resetTemporaryStatus(self) end
  startInsights(self,name)
  if self.map_review then self.map_review:observe("character") end
  if name=="" and self.sheets and self.insight_identity then
    -- Only a reload in an already active session can reuse the GMCP cache.
    local g=self.adapter:getGMCP()
    local status=g and g.Char and g.Char.Status
    if status and status.name==self.insight_identity then
      self.sheets:room(g.Room and g.Room.Info)
      self.sheets:vitals(g.Char.Vitals)
    end
  end
  self.roundtime_character=self.character_entry_name or self.roundtime_character
  if self.chat then self.chat:syncCharacter() end
  local entryCollector=self.collector
  local function refreshCommands()
    if self.creation_paused or self.collector~=entryCollector then return end
    local collector=self.collector
    if collector and self.character_entry_started then
      -- Skipping entry also skips its WHO ALL. Arm the saved interval
      -- independently so a timed-only profile still gets its first check.
      if self.settings.display and self.settings.display.refresh_on_login==false then
        if self.quiet_refresh then self.quiet_refresh:settingsChanged() end
        return
      end
      -- An in-world reload also refreshes data, without a new character login.
      if name=="" or self.character_entry_name==name then collector:refresh(name~="") end
    end
  end
  if self.adapter.consumeUpdateReinstall and self.adapter:consumeUpdateReinstall() then refreshCommands(); return true end
  if not (self.settings.update and self.settings.update.auto_apply==true) then refreshCommands(); return true end
  if not self.updater or not self.updater.update then refreshCommands(); return true end
  local ok,err=self.updater:update(function() refreshCommands() end)
  if not ok then refreshCommands() end
  return ok,err
end
function Main:onCharacterExit(reason,keepRoller)
  Load.reset(self)
  self.equipped=require("equipment_tracker").new()
  if self.sheets then self.sheets:finish(true) end
  if self.map_review then self.map_review:observe("flush") end
  if self.trainers then self.trainers:start(nil) end
  if self.view and self.view.practice_visible then self.view:hidePracticePanel() end
  if self.roster then self.roster.list=nil end
  if self.training_returns then self.training_returns.pending,self.training_returns.menu=nil,nil end
  if self.repairs then self.repairs:reset() end
  if self.collector then self.collector.snapshot.inventory=nil; self.collector.snapshot.language=nil end
  if self.list_pins then self.list_pins:reset() end
  if self.skill_display and self.skill_display.magic then self.skill_display.magic:cancel() end
  if self.quiet_refresh then self.quiet_refresh:reset() end
  if self.rune_learning then self.rune_learning:reset() end
  if self.shopping then self.shopping:close(); self.shopping=nil end
  self.runes_read_at=nil
  if self.insights then self.insights:stop() end
  self.insight_identity=nil
  self.alert_queue=nil
  if self.collector then self.collector.snapshot.skills={items={}}; self.collector.snapshot.stat={} end
  if self.view and self.view.hideCharacterInsights then self.view:hideCharacterInsights() end
  resetTemporaryStatus(self)
  if self.wealth_display then self.wealth_display:cancel() end
  self.outgoing_session_confirmed=false
  if self.visibility then self.visibility:reset() end
  if self.quick_actions then self.quick_actions:cancel(reason or "Character changed.") end
  if self.rune_variables then self.rune_variables:clear() end
  if self.collector then self.collector.snapshot.runes={items={}}; self.collector.lookup=nil end
  self.character_entry_started=false; self.character_entry_name=nil; self.roundtime_character=nil
  if self.map_review then self.map_review:observe("character") end
  if not keepRoller and self.roller and self.roller.onDisconnect then self.roller:onDisconnect() end
  if self.roller_alerts then self.roller_alerts:clear() end
  if self.roundtime_check then self.roundtime_check:reset() end
  if self.walker then self.walker:stop(reason or "character exit"); self.walker:onRoundtime(0) end
  if self.roundtime then self.roundtime:reset() end
  if self.roundtime_timer then self.adapter:cancelTimer(self.roundtime_timer); self.roundtime_timer=nil end
  self.roundtime_display=0
  if self.started and self.view and self.last_state then self:refresh() end
  return true
end
function Main:startChat()
  local settings=self.settings.chat or {}
  if settings.enabled==false then return true end
  self.chat_sounds=ChatSounds.new(self.adapter,settings.sounds) or ChatSounds.new(self.adapter,{tabs={STAFF={enabled=false}}})
  local visibleLimit=ChatHistory.visibleLimit(settings.visible_limit)
  local storage=self.adapter:createChatStorage(visibleLimit)
  self.chat=ChatController.new(self.adapter,ChatParser,ChatHistory.new(visibleLimit,settings.dedupe_seconds or 3),storage,function(entries,categories,filter)
    if self.view and self.view.renderChat then self.view:renderChat(entries,categories,filter) end
  end,function() return self:characterName() end,settings.all_sources,function(entry)
    if self.chat_sounds then
      local ok,err=self.chat_sounds:onEntry(entry,self.settings.chat and self.settings.chat.all_sources)
      if ok==nil then self.chat_sound_error=err end
    end
  end)
  local restored=false
  self.chat.presentation=settings
  self.chat.onAppend=function(...)
    if self.view and self.view.appendChat then return self.view:appendChat(...) end
  end
  self.chat.sessionActive=function() return self.character_entry_started==true and self.outgoing_session_confirmed==true end
  if type(self.chat_handoff)=="table" then restored=self.chat:restoreHandoff(self.chat_handoff)==true end
  if self.chat.setCaptureOutgoing then self.chat:setCaptureOutgoing(settings.capture_outgoing~=false) end
  if self.chat.setLinkCombined then self.chat:setLinkCombined(true) end
  if self.view and self.view.setChatPresentation then self.view:setChatPresentation(settings.capture_outgoing~=false,self.chat.linkCombined==true) end
  if self.view and self.view.setChatFilterCallback then
    self.view:setChatFilterCallback(function(category)
      local chat=self.chat
      if not chat then return nil,"chatbox is not running" end
      return chat:setFilter(category)
    end)
  end
  if self.view and self.view.setChatOrderCallback then
    self.view:setChatOrderCallback(function(order)
      order=ChatChannels.tabOrder(order)
      local field=self.chat and self.chat.linkCombined==true and "combined_tab_order" or "tab_order"
      if field=="combined_tab_order" then order=ChatChannels.combinedTabOrder(order) end
      local candidate=self:chatPreferences({[field]=order})
      if self.adapter.saveChatSettings then local saved,saveErr=self.adapter:saveChatSettings(candidate); if not saved then return nil,"Could not save chat tab order: "..tostring(saveErr) end end
      self.settings.chat=self.settings.chat or {}; self.settings.chat[field]=order
      local root=rawget(_G,"DGHUD"); if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}; root.user_settings.chat[field]=order end
      return true
    end)
  end
  local preserveDisplay=false
  if restored and self.view_adopted==true and self.view and type(self.view.chatDisplayMatches)=="function" then
    local checked,matches=pcall(self.view.chatDisplayMatches,self.view,self.chat:entries(),self.chat.history:categories(),self.chat.filter)
    preserveDisplay=checked and matches==true
  end
  -- Reuse a healthy native display without blanking it. Repaint from retained
  -- history if the old console is empty, truncated, stale, or unverifiable.
  local started,err=self.chat:start(preserveDisplay)
  if started then self.chat_handoff=nil end
  return started,err
end
function Main:chatStatus()
  if not self.chat then return {active_filter="OFF",visible_count=0,storage_key=nil,last_storage_error=nil} end
  return self.chat:status()
end
function Main:reportChatStatus()
  local status=self:chatStatus()
  local reporter=self.adapter and self.adapter.reportChatStatus
  if type(reporter)=="function" then
    local ok,result=pcall(reporter,self.adapter,status)
    if ok then return result end
  end
  return status
end
function Main:clearVisibleChat()
  if not self.chat then return nil,"chatbox is not running" end
  local ok,count=self.chat:clearVisibleHistory(); if not ok then return nil,count end
  if self.adapter.reportChatClear then self.adapter:reportChatClear("visible",count) end; return true,count
end
function Main:clearSavedChat(confirmed)
  if confirmed~=true then return nil,"permanent saved-history clearing requires explicit confirmation" end
  if not self.chat then return nil,"chatbox is not running" end
  local ok,count=self.chat:clearSavedHistory(true); if not ok then return nil,count end
  if self.adapter.reportChatClear then self.adapter:reportChatClear("saved",count) end; return true,count
end
function Main:chatPreferences(overrides)
  local candidate=Settings.merge({},self.settings.chat or {})
  candidate.tab_order=ChatChannels.tabOrder(candidate.tab_order or ChatChannels.order)
  candidate.visible=candidate.visible~=false
  candidate.capture_outgoing=candidate.capture_outgoing~=false
  candidate.combine_links=true
  for key,value in pairs(overrides or {}) do candidate[key]=value end
  return candidate
end
function Main:setChatPreference(key,wanted)
  if key~="capture_outgoing" or type(wanted)~="boolean" then return nil,"Invalid chat preference. LINK is the standard combined tab." end
  local candidate=self:chatPreferences({[key]=wanted})
  if not self.adapter.saveChatSettings then return nil,"Chat settings cannot be saved in this profile." end
  local priorCapture
  if key=="capture_outgoing" then
    if not self.chat or not self.chat.setCaptureOutgoing then return nil,"Outgoing capture is not ready. Run dghud reload." end
    priorCapture=self.chat.captureOutgoing
    local active,activationErr=self.chat:setCaptureOutgoing(wanted)
    if not active then
      self.chat:setCaptureOutgoing(priorCapture)
      return nil,"Could not enable outgoing capture: "..tostring(activationErr or "observer unavailable")
    end
  end
  local saved,err=self.adapter:saveChatSettings(candidate)
  if not saved then
    if priorCapture~=nil then self.chat:setCaptureOutgoing(priorCapture) end
    return nil,"Could not save chat settings: "..tostring(err)
  end
  self.settings.chat=self.settings.chat or {}; self.settings.chat[key]=wanted
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}; root.user_settings.chat[key]=wanted end
  if self.view and self.view.setChatPresentation then self.view:setChatPresentation(candidate.capture_outgoing,candidate.combine_links) end
  return wanted
end
function Main:setVisibilityDisplay(wanted)
  if type(wanted)~="boolean" then return nil,"Visibility display must be ON or OFF." end
  local candidate=self:displayPreferences({visibility_status=wanted})
  if not self.adapter.saveDisplaySettings then return nil,"Display settings cannot be saved in this profile." end
  local saved,err=self.adapter:saveDisplaySettings(candidate)
  if not saved then return nil,"Could not save visibility display: "..tostring(err) end
  self.settings.display=self.settings.display or {}; self.settings.display.visibility_status=wanted
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.display=type(root.user_settings.display)=="table" and root.user_settings.display or {}; root.user_settings.display.visibility_status=wanted end
  if self.view.setVisibilityDisplay then self.view:setVisibilityDisplay(wanted) end
  self:refresh(); return wanted
end
function Main:setChatHeight(wanted)
  local candidate,err=ChatSize.change(self:chatPreferences(),wanted)
  if not candidate then return nil,err end
  if not self.adapter.saveChatSettings then return nil,"Chat size cannot be saved in this profile." end
  -- Save once per completed gesture; never rebuild capture or touch chat logs.
  local called,saved,saveErr=pcall(self.adapter.saveChatSettings,self.adapter,candidate)
  if not called or not saved then return nil,"Could not save chat size: "..tostring(called and saveErr or saved) end
  self.settings.chat=self.settings.chat or {}
  self.settings.chat.size_mode=candidate.size_mode; self.settings.chat.height_pixels=candidate.height_pixels
  local root=rawget(_G,"DGHUD")
  if root then
    root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}
    root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}
    root.user_settings.chat.size_mode=candidate.size_mode; root.user_settings.chat.height_pixels=candidate.height_pixels
  end
  if self.view and self.view.setChatSize then self.view:setChatSize(candidate.size_mode,candidate.height_pixels) end
  self:applyResponsiveLayout()
  if self.view and self.view.chat_settings_visible and self.view.renderChatSettings then self.view:renderChatSettings() end
  return true
end
function Main:setChatVisible(visible)
  if type(visible)~="boolean" then return nil,"chat visibility must be a boolean" end
  local chatSettings=self.settings.chat or {}
  local candidate=self:chatPreferences({visible=visible})
  if self.adapter.saveChatSettings then
    local saved,err=self.adapter:saveChatSettings(candidate)
    if not saved then return nil,"Could not save chat visibility: "..tostring(err) end
  end
  self.settings.chat=chatSettings; chatSettings.visible=visible
  local root=rawget(_G,"DGHUD")
  if root then
    root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}
    root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}
    root.user_settings.chat.visible=visible
  end
  if self.view and self.view.setChatVisible then self.view:setChatVisible(visible) end
  -- Visibility is presentation only: leave the controller and saved history
  -- running so showing chat again immediately restores the captured messages.
  self:applyResponsiveLayout()
  return visible
end
function Main:setChatMainFilter(key,hidden)
  local chat=self.settings.chat
  local filters=ChatChannels.mainFilters(chat and chat.hide_from_main)
  if not chat or filters[key]==nil or type(hidden)~="boolean" then return nil,"Invalid main window filter." end
  if not self.adapter.saveChatSettings then return nil,"Chat settings cannot be saved in this profile." end
  filters[key]=hidden
  local saved,err=self.adapter:saveChatSettings(self:chatPreferences({hide_from_main=filters}))
  if not saved then return nil,"Could not save chat settings: "..tostring(err) end
  chat.hide_from_main=filters
  local root=rawget(_G,"DGHUD")
  if root then
    root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}
    root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}
    root.user_settings.chat.hide_from_main=filters
  end
  return hidden
end
local chatAllSourceKeys={ROOM=true,WHISPER=true,MENTAL=true,DRAGON=true,PSYCIAN=true,SECIAN=true,STAFF=true,COMBAT=true,WORLD=true}
function Main:setChatAllSource(category,enabled)
  category=ChatChannels.category(category)
  if not chatAllSourceKeys[category] then return nil,"unknown ALL tab source" end
  enabled=enabled==true
  local chatSettings=self.settings.chat or {}; local sources=ChatChannels.allSources(chatSettings.all_sources)
  sources[category]=enabled
  local candidate=self:chatPreferences({all_sources=sources})
  if self.adapter.saveChatSettings then local saved,err=self.adapter:saveChatSettings(candidate); if not saved then return nil,"Could not save ALL tab sources: "..tostring(err) end end
  self.settings.chat=chatSettings; chatSettings.all_sources=sources
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}; root.user_settings.chat.all_sources=sources end
  if self.chat then self.chat:setAllSources(sources) end
  if self.view and self.view.setChatAllSources then self.view:setChatAllSources(sources) end
  return enabled
end
function Main:commitChatSounds(config)
  local validated,err=ChatSounds.validate(config); if not validated then return nil,err end
  local chatSettings=self.settings.chat or {}
  local candidate=Settings.merge(chatSettings,{sounds=validated})
  candidate.tab_order=candidate.tab_order or ChatSounds.tabOrder
  if not self.adapter.saveChatSettings then return nil,"Chat sound settings cannot be saved in this profile." end
  local saved,saveErr=self.adapter:saveChatSettings(candidate)
  if not saved then return nil,"Could not save chat sounds: "..tostring(saveErr or "settings unavailable") end
  self.settings.chat=chatSettings; chatSettings.sounds=validated
  if self.chat_sounds then self.chat_sounds:setConfig(validated) end
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.chat=type(root.user_settings.chat)=="table" and root.user_settings.chat or {}; root.user_settings.chat.sounds=validated end
  if self.view and self.view.setChatSounds then self.view:setChatSounds(validated) end
  return true
end
function Main:setChatSound(tab,field,value)
  local key=ChatSounds.tabKey(tab)
  if not key or (field~="enabled" and field~="sound") then return nil,"Choose a chat tab and sound setting." end
  if field=="enabled" and type(value)~="boolean" then return nil,"Sound ON/OFF must be a boolean." end
  if field=="sound" and not ChatSounds.get(value) then return nil,"Choose a bundled alert sound." end
  local config,err=ChatSounds.validate(self.settings.chat and self.settings.chat.sounds); if not config then return nil,err end
  config.tabs[key]=config.tabs[key] or {enabled=false,sound="all"}; config.tabs[key][field]=value
  local saved,saveErr=self:commitChatSounds(config); if not saved then return nil,saveErr end
  return self.settings.chat.sounds.tabs[key][field]
end
function Main:setChatSoundVolume(value)
  local config,err=ChatSounds.validate(self.settings.chat and self.settings.chat.sounds); if not config then return nil,err end
  config.volume=value
  local saved,saveErr=self:commitChatSounds(config); if not saved then return nil,saveErr end
  return self.settings.chat.sounds.volume
end
function Main:previewChatSound(tab,soundId)
  local key=ChatSounds.tabKey(tab); if not key then return nil,"Choose a chat tab." end
  local sounds,err=ChatSounds.new(self.adapter,self.settings.chat and self.settings.chat.sounds); if not sounds then return nil,err end
  local record=sounds.config.tabs[key] or {sound="all"}
  return sounds:play(soundId or record.sound)
end
function Main:scheduleRoundtimeTick()
  if self.roundtime_timer or self.roundtime_display<=0 then return end
  self.roundtime_timer=self.adapter:schedule(1,function()
    self.roundtime_timer=nil; self.roundtime_display=self.roundtime:tick()
    if self.walker then self.walker:onRoundtime(self.roundtime_display) end
    -- A countdown tick carries no new character or layout data. The
    -- walker and the independent clock still run on their usual timers.
    if not (self.view and self.view.updateCountdown and self.view:updateCountdown(self.roundtime_display)) then
      self:refresh()
    end
    self:scheduleRoundtimeTick()
  end)
end
function Main:onRoundtime(value,metadata)
  local source=type(metadata)=="table" and metadata.source or metadata
  if source=="delay" and self.quiet_refresh then self.quiet_refresh:recordManual("delay") end
  if source=="delay" then self.roundtime_display=self.roundtime:sync(value)
  elseif source=="text" then self.roundtime_display=self.roundtime:text(value)
  else self.roundtime_display=self.roundtime:gmcp(value) end
  if self.insights and self.insights.onRoundtime then self.insights:onRoundtime(self.roundtime_display) end
  if source=="text" and self.roundtime_check then self.roundtime_check:onDelay(value) end
  if self.roundtime_display==0 and self.roundtime_timer then self.adapter:cancelTimer(self.roundtime_timer); self.roundtime_timer=nil end
  if self.walker then self.walker:onRoundtime(self.roundtime_display,source) end
  if source~="gmcp" then self:refresh()
  elseif not Load.queue(self) then self:refresh("vitals") end
  self:scheduleRoundtimeTick(); return true
end
function Main:applyResponsiveLayout(state)
  local vitals=(state or self.last_state or {}).vitals
  local width,height=self.adapter:getWindowSize(); local layout=Layout.compute(width,height,self.settings.chat,self.settings.mapper,vitals,self.settings.display); self.current_layout=layout
  self.layout_vitals_signature=((vitals and vitals.psi and vitals.psi.visible) and "1" or "0")..((vitals and vitals.web and vitals.web.visible) and "1" or "0")
  self.adapter:setBorders(layout.console_left or layout.left,layout.top,layout.console_right or layout.right,layout.bottom)
  local aligned,alignmentErr=self:applyMainInputAlignment(self:mainInputAligned() and not self.input_alignment_suspended,layout)
  if not aligned and alignmentErr~=self.input_alignment_error then
    self.input_alignment_error=alignmentErr
    if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,"Input alignment: "..tostring(alignmentErr)) end
  elseif aligned then self.input_alignment_error=nil end
  -- Mudlet stores main-console wrapping as a fixed profile column count.
  -- Recompute it from the actual center display on every responsive layout
  -- pass so profiles with different legacy wrapAt values behave identically.
  if self:mainConsoleAutoWrapEnabled() and self.adapter.mainConsoleWrapColumns and self.adapter.setMainConsoleWrap then
    local measured,columns=pcall(self.adapter.mainConsoleWrapColumns,self.adapter,layout.console_width,layout.main_wrap_scrollbar_allowance)
    if measured and columns then
      local applied,result=pcall(self.adapter.setMainConsoleWrap,self.adapter,columns)
      if applied and result then self.main_console_wrap_columns=columns end
    end
  end
  if self.view and self.view.applyLayout then self.view:applyLayout(layout) end
  if self.world_runtime then require("world_embed").schedule(self) end
  return layout
end
function Main:mapperEnabled() return not self.map_collection_unsafe and not (self.settings.mapper and self.settings.mapper.enabled==false) end
function Main:syncMapSpecialLines(force)
  -- Decorative lines must never stop the HUD or rewrite the travel graph.
  if not self:mapperEnabled() or self.map_collection_unsafe or not self.map or type(self.map.syncSpecialExitLines)~="function" then return true end
  local active=self.map_collections and self.map_collections:active()
  if active and active.editable==false then return true end
  local room=self.automapper and self.automapper:currentRoom()
  if not room then return true end
  local collection=active and active.id or false
  if not force and self.special_lines_map==self.map and self.special_lines_collection==collection and self.special_lines_room==room then return true end
  self.special_lines_map=self.map; self.special_lines_collection=collection; self.special_lines_room=room
  local called,stats,err=pcall(self.map.syncSpecialExitLines,self.map,room,{max_rooms=1000,max_edges=4096,color={80,180,190}})
  if not called then err=stats; stats=nil end
  self.special_lines_stats=stats
  local errors=type(stats)=="table" and stats.errors
  local errorCount=type(errors)=="table" and #errors or (tonumber(errors) or 0)
  if type(stats)~="table" or errorCount>0 then
    local message=tostring(err or "Some special-exit lines could not be drawn; saved routes are unchanged.")
    if message~=self.special_lines_error then
      self.special_lines_error=message
      pcall(self.mapperStatus,self,"warning",message,true)
    end
    return nil,message
  end
  self.special_lines_error=nil
  return true
end
function Main:prepareNativeMapper()
  if self.native_mapper_prepared or not self:mapperEnabled() or not self.map then return end
  self.native_mapper_prepared=true
  if self.adapter.suppressDefaultMapInfo then
    local infoOk,infoResult,infoErr=pcall(self.adapter.suppressDefaultMapInfo,self.adapter)
    if not infoOk then self:mapperStatus("warning","Map information cleanup failed: "..tostring(infoResult),true)
    elseif infoResult==nil then self:mapperStatus("warning","Map information cleanup failed: "..tostring(infoErr),true) end
  end
  if not self.map_collection_unsafe and type(self.map.migrateLegacyRoomNames)=="function" then
    local cleanupOk,cleanupResult,cleanupErr=pcall(self.map.migrateLegacyRoomNames,self.map)
    if not cleanupOk then self:mapperStatus("warning","Map label cleanup failed: "..tostring(cleanupResult),true)
    elseif cleanupResult==nil then self:mapperStatus("warning","Map label cleanup failed: "..tostring(cleanupErr),true) end
  end
end
function Main:storeMapperEnabled(enabled)
  local candidate={}; for key,value in pairs(self.settings.mapper or {}) do candidate[key]=value end; candidate.enabled=enabled
  if self.adapter.saveMapperSettings then local saved,err=self.adapter:saveMapperSettings(candidate); if not saved then return nil,"Could not save mapper setting: "..tostring(err) end end
  self.settings.mapper=type(self.settings.mapper)=="table" and self.settings.mapper or {}; self.settings.mapper.enabled=enabled
  local root=rawget(_G,"DGHUD")
  if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.mapper=type(root.user_settings.mapper)=="table" and root.user_settings.mapper or {}; root.user_settings.mapper.enabled=enabled end
  return true
end
function Main:setMapperEnabled(enabled)
  enabled=enabled==true
  local wasEnabled=self:mapperEnabled()
  if wasEnabled==enabled then return enabled end
  local ok,err=self:storeMapperEnabled(enabled)
  if not ok then return nil,err end
  self:applyMapperEnabled(wasEnabled)
  return self:mapperEnabled()
end

function Main:startWorldMap()
  if not self.settings.world_map or self.world_intro_timer then return end
  local ok,timer=pcall(function() return require("world_map").start(self) end)
  if ok then self.world_intro_timer=timer end
end

function Main:applyMapperEnabled(wasEnabled)
  local enabled=self:mapperEnabled()
  if not enabled then
    if self.world_intro_timer then self.adapter:cancelTimer(self.world_intro_timer);self.world_intro_timer=nil end
    self:closeLargeMap()
    if self.world_runtime then require("world_embed").close(self) end
    self:callSpecialTransition("cancel","disabled")
    if self.automapper then self.automapper:onWrongDirection() end
    if self.walker and (self.walker:active() or self.walker.last_interruption) then self.walker:stop("mapper disabled") end
    self:removeMapClickHook()
  elseif not wasEnabled then
    if self.deferred_restore then self.deferred_restore() end
    enabled=self:mapperEnabled()
    if enabled then self:prepareNativeMapper();self:installMapClickHook();self:startWorldMap() end
    local data=self.adapter:getGMCP(); local info=data and data.Room and data.Room.Info
    if enabled and self.automapper and info then local ok=self:callAutomapper("onRoom",info); if ok and tonumber(info.num) then self.managed_rooms[tonumber(info.num)]=true end end
  end
  if self.view and self.view.setColorOptions then local options=colorOptions(self.colorizer and self.colorizer:status() or {}); options.mapper=enabled; self.view:setColorOptions(options) end
  self:applyResponsiveLayout(); self:refresh()
end
function Main:configureMapper(values)
  values=type(values)=="table" and values or {}; local wasEnabled=self:mapperEnabled(); local candidate={}; for k,v in pairs(self.settings.mapper or {}) do candidate[k]=v end
  local rules={minimum_height={90,300},height_percent={.20,.70},maximum_height={140,700},zoom_step={.5,10},zoom_min={3,30},zoom_max={10,100},walk_timeout={3,60},special_timeout={3,60}}
  for key,range in pairs(rules) do local n=tonumber(values[key]); if not n or n<range[1] or n>range[2] then return nil,key.." must be between "..range[1].." and "..range[2] end; candidate[key]=n end
  if candidate.zoom_min>=candidate.zoom_max then return nil,"maximum zoom must be greater than minimum zoom" end
  if candidate.maximum_height<candidate.minimum_height then return nil,"maximum map height must be at least the minimum height" end
  candidate.enabled=values.enabled~=false; candidate.transition_submaps={}; for _,key in ipairs({"gate","portal","door","arch","path","other"}) do candidate.transition_submaps[key]=values.transition_submaps and values.transition_submaps[key]==true or false end
  if self.adapter.saveMapperSettings then local ok,err=self.adapter:saveMapperSettings(candidate); if not ok then return nil,"Could not save mapper settings: "..tostring(err) end end
  self.settings.mapper=candidate; local root=rawget(_G,"DGHUD"); if root then root.user_settings=root.user_settings or {}; root.user_settings.mapper=candidate end
  if self.automapper then
    self.automapper.transition_submaps=candidate.transition_submaps
    if self.world_runtime then
      self.automapper.move_timeout=candidate.walk_timeout
      self.automapper.special_timeout=candidate.special_timeout
    end
  end
  if self.special_transition then self.special_transition.timeout_seconds=candidate.special_timeout end
  if self.walker then self.walker.timeout_seconds=candidate.walk_timeout end
  self:applyMapperEnabled(wasEnabled)
  return true,nil,candidate
end
function Main:mapperStatus(kind,message,isError)
  self.last_mapper_status=tostring(message or kind or "none")
  if kind=="invalid_room" or kind=="ownership_conflict" or kind=="error" or isError==true then self.last_mapper_error=tostring(message or "unknown mapper error") end
  if self.map_diagnostics then self.map_diagnostics:record(kind,message) end
  if self.adapter.reportMapperStatus then self.adapter:reportMapperStatus(kind,message) end
  if kind=="walking" or kind=="paused" or kind=="stopped" or kind=="arrived" or isError then
    local blocked=self.walker and self.walker.last_interruption
    local notice={op="status",kind=kind,status=self.last_mapper_status,blocked=blocked and blocked.destination}
    if kind=="walking" and self.walker and self.walker.route then notice.route=self.walker.route.rooms end
    if kind=="paused" and self.walker and self.walker.searching then
      notice.short="Search "..self.walker.search_attempts.."/"..self.walker.SEARCH_LIMIT
    end
    if kind=="stopped" and blocked then notice.status="#"..blocked.from.." · "..blocked.command.." · "..blocked.reason.." · Goal #"..blocked.destination end
    local function update(view)
      if type(view)~="table" then return end
      if kind=="arrived" or kind=="stopped" then view.preview=nil end
      if view.notice then view:notice(notice) else view:send(notice) end
    end
    update(self.large_map_view_id)
    update(self.world_mini)
  end
end
function Main:worldPicker(notice)
  return require("world_picker").open(self,notice)
end

function Main:openLargeMap(previewData)
  if not previewData and not self:mapperEnabled() then return nil,"Enable the mapper to open the large map." end
  if type(self.adapter.openLargeMap)~="function" then return nil,"Large Map is unavailable." end
  local roomID=self.automapper and self.automapper:currentRoom()
  local called,viewID,err
  if self.settings.world_map then
    called,viewID,err=pcall(require("world_large").open,self,roomID,previewData)
  else
    called,viewID,err=pcall(self.adapter.openLargeMap,self.adapter,roomID,self.large_map_view_id)
  end
  if not called then return nil,"Could not open the large map: "..tostring(viewID) end
  if not viewID then return nil,err end
  self.large_map_view_id=viewID
  if type(viewID)=="number" and type(setMapFloorControlsVisible)~="function" and not self.stock_large_map_notice then
    self.stock_large_map_notice=true
    self:reportMapTransfer("Use LARGE MAP − and + above the embedded map, or scroll over Large Map to zoom.",false)
  end
  return viewID
end
function Main:closeLargeMap()
  local viewID=self.large_map_view_id
  if not viewID then return end
  self.large_map_view_id=nil
  if type(viewID)=="table" then viewID:close(); return end
  if self.adapter.closeLargeMap then pcall(self.adapter.closeLargeMap,self.adapter,viewID) end
end
function Main:zoomLargeMap(direction)
  if type(self.large_map_view_id)=="table" then
    if direction~="in" and direction~="out" then return nil,"Choose zoom in or zoom out." end
    return self.large_map_view_id:send({op=direction})
  end
  local ok,err=self.adapter:zoomLargeMap(self.large_map_view_id,direction)
  if not ok and self.adapter.reportCommandError then self.adapter:reportCommandError(err) end
  return ok,err
end
-- Browse only the embedded surface. No area, current room or path is changed.
function Main:browseMapArea(query)
  local mini=self.world_mini
  if not (mini and mini.ready and mini.snapshot) then return nil,"Open the embedded World Map first." end
  local term=tostring(query or ""):match("^%s*(.-)%s*$"):lower()
  if term=="here" then return mini:send({op="center"}) end
  local exact,partial,count=nil,nil,0
  for id,title in pairs(mini.snapshot.areas or {}) do
    local name=title:lower()
    if name==term or tostring(id)==term then exact=tonumber(id); break end
    if name:find(term,1,true) then partial=tonumber(id); count=count+1 end
  end
  local area=exact or (count==1 and partial)
  if not area or term=="" then return nil,"Use a unique area name or number. Try dghud map area here to return." end
  return mini:send({op="area",area=area})
end
function Main:mapToolbarAction(action)
  if action=="world_picker" then return self:worldPicker() end
  if action=="large_in" or action=="large_out" then return self:zoomLargeMap(action=="large_in" and "in" or "out") end
  if action=="large" then
    local viewID,err=self:openLargeMap()
    if not viewID and self.adapter.reportCommandError then self.adapter:reportCommandError(err) end
    return viewID,err
  end
  local mini=self.world_mini
  if mini and mini.ready and mini.frame then
    local op=({larger="in",smaller="out",center="center"})[action]
    if op and mini:send({op=op}) then return true end
  end
  local displayed=self.world_runtime and (action=="larger" or action=="smaller")
  local current=self.automapper and self.automapper:currentRoom()
  if not current and not displayed then local err="current room is unavailable"; self:mapperStatus("error",err,true); return nil,err end
  local callOk,result,err=pcall(function()
    if action=="center" then self:syncMapSpecialLines(true); return self.map:center(current) end
    if action=="larger" or action=="smaller" then
      local settings=self.settings.mapper or {}
      return self.map:zoom(current,action,settings.zoom_step,settings.zoom_min,settings.zoom_max,displayed)
    end
    return nil,"unknown map toolbar action "..tostring(action)
  end)
  if not callOk then err=result; result=nil end
  if result==nil or result==false then err=err or "map toolbar action failed"; self:mapperStatus("error",err,true); return nil,err end
  if action=="center" then self:mapperStatus("centered","Map centered on room "..tostring(current))
  else self:mapperStatus("zoom","Map zoom "..tostring(result)) end
  return result
end
function Main:callSpecialTransition(method,...)
  local tracker=self.special_transition
  if not tracker then
    if self.world_runtime and (method=="cancel" or method=="shutdown") then return true end
    return nil
  end
  local callOk,result,err=pcall(tracker[method],tracker,...)
  if not callOk then err=result; result=nil end
  if err then self:mapperStatus("error",err,true) end
  return result,err
end
function Main:callAutomapper(method,...)
  local callOk,result,err,rejectedCommand,drops,fall=pcall(self.automapper[method],self.automapper,...)
  if not callOk then
    err=result; result=nil
    pcall(self.automapper.onWrongDirection,self.automapper)
    self:mapperStatus("error",err,true)
  end
  return result,err,rejectedCommand,drops,fall
end
function Main:mapStatus()
  local managed=0; for _ in pairs(self.managed_rooms or {}) do managed=managed+1 end
  return {
    enabled=self:mapperEnabled(),
    current_room=self.automapper and self.automapper:currentRoom() or nil,
    managed_count=managed,
    active_destination=self.walker and self.walker.destination or "none",
    last_error=self.last_mapper_error or "none",
    last_status=self.last_mapper_status or "none",
  }
end
function Main:reportMapStatus()
  local status=self:mapStatus()
  if self.adapter and type(self.adapter.reportMapStatus)=="function" then return self.adapter:reportMapStatus(status) end
  local line="enabled="..tostring(status.enabled).." current room="..tostring(status.current_room or "none").." managed="..tostring(status.managed_count).." destination="..tostring(status.active_destination or "none").." last status="..tostring(status.last_status).." last error="..tostring(status.last_error)
  if type(_G.cecho)=="function" then pcall(_G.cecho,"\n<gold>[DGHUD Map]<reset> "..line.."\n") end
  return status
end
function Main:mapDiagnosticContext()
  local status=self:mapStatus(); local ownedRooms,ownedAreas=0,0
  if self.map and type(self.map.listRooms)=="function" then local ok,rooms=pcall(self.map.listRooms,self.map); if ok and type(rooms)=="table" then ownedRooms=#rooms end end
  if self.map and self.map.api and type(self.map.api.getAreaTable)=="function" and type(self.map.areaRecord)=="function" then
    local ok,areas=pcall(self.map.api.getAreaTable); if ok and type(areas)=="table" then for _,id in pairs(areas) do local rok,record=pcall(self.map.areaRecord,self.map,id); if rok and record and record.owned then ownedAreas=ownedAreas+1 end end end
  end
  local pending=self.cleanup and self.cleanup:pending(); local safety=self:safetySnapshot(); local mudlet=self.adapter.mudletVersion and self.adapter:mudletVersion()
  return {settings=self.settings.mapper,enabled=status.enabled,current_room=status.current_room,owned_room_count=ownedRooms,owned_area_count=ownedAreas,pending_cleanup=pending and pending.operation or "none",walking=safety and safety.walking or false,pending_automap=safety and safety.pending_automap or false,pending_special=safety and safety.pending_special or false,last_status=status.last_status,last_error=status.last_error,mudlet_version=mudlet}
end
function Main:exportMapDiagnostic(openFolder)
  if not self.map_diagnostics or not self.adapter.saveMapDiagnostic then local err="mapper diagnostics are unavailable"; self:reportCleanup(err,true); return nil,err end
  local payload=self.map_diagnostics:render(self:mapDiagnosticContext()); local path,err=self.adapter:saveMapDiagnostic(payload)
  if not path then self:reportCleanup("Could not save mapper diagnostic: "..tostring(err),true); return nil,err end
  if openFolder and self.adapter.openMapDiagnosticsFolder then self.adapter:openMapDiagnosticsFolder() end
  self:reportCleanup("Mapper diagnostic saved privately: "..path..". It contains no credentials, chat, room prose, character name, IP address, or command history.",false); return path
end
function Main:submitMapDiagnostic()
  if not self.map_diagnostics or not self.adapter.submitFeedback then local err="anonymous mapper diagnostics are unavailable"; self:reportCleanup(err,true); return nil,err end
  local payload=self.map_diagnostics:render(self:mapDiagnosticContext()); self:reportCleanup("Sending privacy-safe mapper diagnostic…",false)
  return self.adapter:submitFeedback({kind="feedback",summary="Automatic mapper diagnostic",details=payload},function(result,err)
    self:reportCleanup(err and ("Could not send mapper diagnostic: "..tostring(err)) or ("Mapper diagnostic sent anonymously. Reference: "..tostring(result.report_id or result.number or "received")),err~=nil)
  end)
end
local function positiveRoom(value)
  local room=tonumber(value)
  return room and room==room and room~=math.huge and room~=-math.huge and room>0 and room%1==0 and room or nil
end
local function denseArray(value,validate,allowEmpty)
  if type(value)~="table" then return nil end
  local count,maximum=0,0
  for key,item in pairs(value) do
    if type(key)~="number" or key<1 or key%1~=0 or not validate(item) then return nil end
    count=count+1; if key>maximum then maximum=key end
  end
  if count~=maximum or not allowEmpty and count==0 then return nil end
  return count
end
local function validRoomID(value) return type(value)=="number" and positiveRoom(value)~=nil end
local function validCommand(value) return type(value)=="string" and value:match("%S")~=nil end
local function appendRooms(target,source,first,last)
  for index=first,last do target[#target+1]=source[index] end
end
function Main:safetySnapshot()
  local ok,data=pcall(self.adapter.getGMCP,self.adapter)
  local info=ok and type(data)=="table" and type(data.Room)=="table" and type(data.Room.Info)=="table" and data.Room.Info or nil
  local current=info and positiveRoom(info.num) or nil
  if not current and self.automapper and type(self.automapper.currentRoom)=="function" then local currentOK,fallback=pcall(self.automapper.currentRoom,self.automapper); if currentOK then current=positiveRoom(fallback) end end
  if not current or not self.walker or type(self.walker.active)~="function" or not self.automapper
    or not (self.world_runtime or self.special_transition) then return nil,"cleanup safety state is unavailable" end
  if self.automapper.expirePending then self.automapper:expirePending() end
  local specialOK,special=true,nil
  if self.special_transition then specialOK,special=pcall(self.special_transition.pending,self.special_transition) end
  if not specialOK then return nil,"cleanup safety state is unavailable" end
  local activeOK,walkerActive=pcall(self.walker.active,self.walker); if not activeOK or type(walkerActive)~="boolean" then return nil,"cleanup safety state is unavailable" end
  local route={}
  if walkerActive then
    local ownedRoute=self.walker.route
    local roomCount=type(ownedRoute)=="table" and denseArray(ownedRoute.rooms,validRoomID,false) or nil
    local commandCount=type(ownedRoute)=="table" and denseArray(ownedRoute.commands,validCommand,false) or nil
    local index=positiveRoom(self.walker.index); local destination=positiveRoom(self.walker.destination)
    if not roomCount or not commandCount or roomCount~=commandCount+1 or not index or index>commandCount or not destination or ownedRoute.rooms[roomCount]~=destination then return nil,"cleanup safety state is unavailable" end
    appendRooms(route,ownedRoute.rooms,index,roomCount)
  elseif self.generated_command~=nil then
    -- A generated command can survive a completed/aborted walk when Mudlet does
    -- not deliver the matching outgoing-command event.  With no active walker,
    -- automapper move, or special transition it is stale and must not wedge map
    -- cleanup forever.
    if self.automapper.pending~=nil and type(self.automapper.pending)~="table" then self.automapper.pending=nil end
    if self.automapper.pending~=nil or special~=nil then
      return {current_room=current,walking=false,route_rooms=route,pending_automap=self.automapper.pending~=nil,pending_special=special~=nil}
    end
    self.generated_command=nil
  end
  local globalPath=rawget(_G,"speedWalkPath")
  local globalDirections=rawget(_G,"speedWalkDir")
  local function emptyNativeRoutePart(value)
    return value==nil or type(value)=="table" and next(value)==nil
  end
  local nativeActive=not (emptyNativeRoutePart(globalPath) and emptyNativeRoutePart(globalDirections))
  if nativeActive then
    local pathCount=denseArray(globalPath,validRoomID,false)
    local directionCount=denseArray(globalDirections,validCommand,false)
    if not pathCount or not directionCount or pathCount~=directionCount then
      -- Mudlet and other mapper packages can leave partial speedwalk globals
      -- behind after a route finishes.  They are not evidence of live movement
      -- when DGHUD's own walker is idle, so ignore them for cleanup safety.
      if walkerActive then return nil,"cleanup safety state is unavailable" end
      nativeActive=false
    else
      local destination=globalPath[pathCount]
      if walkerActive and destination~=self.walker.destination then return nil,"cleanup safety state is unavailable" end
      appendRooms(route,globalPath,1,pathCount)
    end
  end
  if self.automapper.pending~=nil and type(self.automapper.pending)~="table" then
    if walkerActive then return nil,"cleanup safety state is unavailable" end
    self.automapper.pending=nil
  end
  return {current_room=current,walking=walkerActive or nativeActive,route_rooms=route,pending_automap=self.automapper.pending~=nil,pending_special=special~=nil}
end
function Main:beforeCleanupDelete()
  local walkOK,walkErr=self.walker:stop("map cleanup")
  if not walkOK then return nil,walkErr end
  self.generated_command=nil
  local automapCallOK,automapOK,automapErr=pcall(self.automapper.onWrongDirection,self.automapper)
  if not automapCallOK then return nil,tostring(automapOK) end
  if automapOK~=true then return nil,automapErr or "automapper cancellation failed" end
  local specialOK,specialErr=self:callSpecialTransition("cancel","map_cleanup")
  if specialOK~=true then return nil,specialErr or "special transition cancellation failed" end
  return true
end
function Main:afterCleanupDelete(result)
  if self.world_runtime then self:closeLargeMap(); require("world_embed").schedule(self,true) end
  local deleted={}
  for _,roomID in ipairs(result.deleted or {}) do deleted[roomID]=true; self.managed_rooms[roomID]=nil end
  local refreshed,refreshErr=true,nil
  if type(self.adapter.refreshMap)=="function" then refreshed,refreshErr=self.adapter:refreshMap() end
  if not refreshed then return nil,refreshErr or "map refresh failed" end
  local gmcpOK,data=pcall(self.adapter.getGMCP,self.adapter)
  local info=gmcpOK and type(data)=="table" and type(data.Room)=="table" and type(data.Room.Info)=="table" and data.Room.Info or nil
  local current=info and positiveRoom(info.num) or nil
  if not current then return nil,"cleanup current room state is unavailable" end
  if self:mapperEnabled() then
    local mapped,mapErr=self:callAutomapper("onRoom",info); if not mapped then return nil,mapErr or "current room remap failed" end
    self.managed_rooms[current]=true
  end
  return true
end
function Main:reportCleanup(message,isError)
  message=tostring(message or "cleanup failed"); if #message>1000 then message=message:sub(1,997).."..." end
  if self.map_diagnostics then self.map_diagnostics:record(isError and "cleanup_error" or "cleanup",message) end
  if type(self.adapter.reportMapCleanup)=="function" then pcall(self.adapter.reportMapCleanup,self.adapter,message,isError==true) end
  if isError and self.adapter and self.adapter.saveMapDiagnostic and not self.writing_map_diagnostic then self.writing_map_diagnostic=true; pcall(function() self.adapter:saveMapDiagnostic(self.map_diagnostics:render(self:mapDiagnosticContext())) end); self.writing_map_diagnostic=false end
  if isError then self:captureFailure("mapper",message,{operation="map_cleanup",stage="cleanup"}) end
  return isError and nil or true,message
end
function Main:previewCleanup(method,target)
  local callOK,preview,err=pcall(self.cleanup[method],self.cleanup,target)
  if not callOK then err=preview; preview=nil end
  if not preview then self:reportCleanup(err,true); return nil,err end
  local ids={}; for index,roomID in ipairs(preview.room_ids) do ids[index]=tostring(roomID) end
  local areas={}; for index,areaID in ipairs(preview.area_ids or {}) do areas[index]=tostring(areaID) end
  local message="Operation: "..preview.operation.."\nArea: "..tostring(preview.area_id or "none")
  if preview.operation=="clear_all" then
    local shown={}; for index=1,math.min(#areas,20) do shown[index]=areas[index] end
    message=message.."\nAreas: "..tostring(#areas).." total"
    if #shown>0 then message=message.." ("..table.concat(shown,",")..(#areas>#shown and ",..." or "")..")" end
    if preview.incremental then message=message.."\nRooms: counted after confirmation in safe batches"
    else message=message.."\nRooms: "..tostring(#preview.room_ids).." total" end
  else
    if #areas>0 then message=message.."\nAreas: "..table.concat(areas,",") end
    message=message.."\nCount: "..tostring(#preview.room_ids).."\nRoom IDs: "..table.concat(ids,",")
  end
  message=message.."\n[DGHUD Map] Preview "..preview.token.." expires in 30 seconds.\n[DGHUD Map] Confirm with: dghud map confirm "..preview.token
  if preview.operation=="clear_all" then message=message.."\n[DGHUD Map] Or click the red CLICK AGAIN button to permanently clear every DGHUD map and submap." end
  self:reportCleanup(message,false); return preview
end
function Main:confirmCleanup(token)
  self.clear_all_armed_at=nil
  local result,err=self.cleanup:confirm(token)
  if self.view and self.view.setMapClearPending then self.view:setMapClearPending(false) end
  if not result then self:reportCleanup(err,true); return nil,err end
  if result.pending then self:reportCleanup("Cleanup started; large map data will be removed in safe batches.",false); return result end
  self:reportCleanup(self:cleanupResultMessage(result),result.error~=nil); return result
end
function Main:cleanupResultMessage(result)
  local function ids(values) local out={}; for i,value in ipairs(values or {}) do out[i]=tostring(value) end; return #out>0 and table.concat(out,",") or "none" end
  local message="Deleted IDs: "..ids(result.deleted).."\nFailed ID: "..tostring(result.failed or "none").."\nUntouched IDs: "..ids(result.untouched).."\nArea deleted: "..tostring(result.area_deleted==true)
  if #(result.deleted_areas or {})>0 then message=message.."\nDeleted areas: "..ids(result.deleted_areas) end
  if result.error then message=message.."\nError: "..tostring(result.error) end
  return message
end
function Main:clearAllMapsAction()
  local pending=self.cleanup and self.cleanup:pending()
  if pending and pending.operation=="clear_all" then
    local now=self.adapter.cleanupClock and self.adapter:cleanupClock() or os.time()
    if self.clear_all_armed_at and now-self.clear_all_armed_at<1 then
      local err="CLEAR ALL is armed. Wait one second, then click the red button again."
      self:reportCleanup(err,false); return nil,err
    end
    return self:confirmCleanup(pending.token)
  end
  local preview,err=self:previewCleanup("previewAll")
  self.clear_all_armed_at=preview and (self.adapter.cleanupClock and self.adapter:cleanupClock() or os.time()) or nil
  if self.view and self.view.setMapClearPending then self.view:setMapClearPending(preview~=nil) end
  return preview,err
end
function Main:mapTransferCreator()
  local data=self.adapter:getGMCP(); local status=data and data.Char and data.Char.Status or {}; local name=tostring(status.name or "Unknown"); local surname=tostring(status.surname or "")
  return (name..(surname~="" and (" "..surname) or "")):match("^%s*(.-)%s*$")
end
function Main:reportMapTransfer(message,isError) if isError then self:captureFailure("map_transfer",message,{operation="map_transfer",stage="operation"}) end; if self.adapter.reportMapTransfer then return self.adapter:reportMapTransfer(message,isError) end; return true end
function Main:currentMapSelection(scope)
  if scope=="all" then return {scope="all"} end
  local current=self.automapper and self.automapper:currentRoom(); if not current then return nil,"current room is unavailable" end
  local record,err=self.map:currentTransferScope(current); if not record then return nil,err end
  if scope=="area" then return {scope="area",area=record.area,area_name=record.area_name~="" and record.area_name or nil} end
  return {scope="subarea",partition=record.partition,area=record.area,area_name=record.area_name~="" and record.area_name or nil,subarea_name=record.subarea_name~="" and record.subarea_name or nil}
end
function Main:exportMapTransfer(name,publisher,selection)
  if not tostring(publisher or ""):match("^[%w][%w%-]*$") then local err="publisher name must contain only letters, numbers, and dashes"; self:reportMapTransfer(err,true); return nil,err end
  local stamp=self.adapter.timestamp and self.adapter:timestamp() or tostring(os.time()); local data,err=self.map_transfer:exportData({artifact_id="local:"..stamp..":"..tostring(name),author=self:mapTransferCreator(),publisher=publisher,slug=name},selection)
  if not data then self:reportMapTransfer(err,true); return nil,err end
  local path,saveErr=self.adapter:saveMapTransfer(name,data); if not path then self:reportMapTransfer(saveErr,true); return nil,saveErr end
  self:reportMapTransfer("Saved a private backup of "..#data.rooms.." canonical rooms to "..path..". Use Map Settings > Map Library > SHARE to submit a map anonymously for review.",false); return path
end
local function transferChoice(value) return ({keep="keep_mine",replace="use_imported",skip="skip_area"})[tostring(value or ""):lower()] end
function Main:reportMapImportPlan(plan,name)
  local combine=self.pending_map_import and self.pending_map_import.combine
  if self.view and self.view.setMapLibraryImportPending then self.view:setMapLibraryImportPending(true,combine~=nil) end
  local lines={"Ready to install '"..tostring(name).."': "..plan.creates.." new rooms and "..plan.conflicts.." overlaps."}
  if combine then
    lines[#lines+1]="Current Map: "..tostring(combine.base_name)..". Downloaded Map: "..tostring(combine.incoming_name).."."
    if plan.conflicts>0 then lines[#lines+1]="Choose CURRENT MAP WINS or DOWNLOADED MAP WINS for room-number collisions, or SKIP COLLISIONS, then choose CREATE COMBINED MAP." end
  elseif plan.conflicts>0 then lines[#lines+1]="Choose KEEP MY MAP, USE SHARED MAP, or SKIP THIS AREA, then choose FINISH INSTALLING."
  else lines[#lines+1]="No overlaps found. Choose FINISH INSTALLING to add this map." end
  if plan.blocked then lines[#lines+1]="Some rooms belong to another personal map and cannot be replaced." end
  if self.view then self.view.map_library_status=table.concat(lines," "); if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end end
  self:reportMapTransfer(table.concat(lines,"\n"),plan.blocked); return plan
end
function Main:setDefaultMapImportPolicy(choice)
  local pending=self.pending_map_import; if not pending then return nil,"download and review a map first" end
  local policy=transferChoice(choice); if not policy then return nil,"choice must be keep, replace, or skip" end
  pending.policies={default=policy,rooms={}}
  if pending.combine then pending.combine.priority=policy=="use_imported" and "secondary" or (policy=="keep_mine" and "primary" or "skip") end
  local plan,err=self.map_transfer:preview(pending.data,pending.policies); if not plan then return nil,err end
  pending.plan=plan; return self:reportMapImportPlan(plan,pending.name)
end
function Main:previewMapTransfer(name)
  local data,err=self.adapter:loadMapTransfer(name); if not data then self:reportMapTransfer(err,true); return nil,err end
  local policies={default="keep_mine",rooms={}}; local plan,previewErr=self.map_transfer:preview(data,policies); if not plan then self:reportMapTransfer(previewErr,true); return nil,previewErr end
  self.pending_map_import={name=name,data=data,policies=policies,plan=plan}; return self:reportMapImportPlan(plan,name)
end
function Main:setMapImportPolicy(kind,target,choice)
  local pending=self.pending_map_import; if not pending then return nil,"no map import preview is pending" end; local policy=transferChoice(choice); if not policy then return nil,"choice must be keep, replace, or skip" end
  if kind=="room" then pending.policies.rooms[tonumber(target)]=policy else pending.policies[tostring(target)]=policy end
  local plan,err=self.map_transfer:preview(pending.data,pending.policies); if not plan then self:reportMapTransfer(err,true); return nil,err end; pending.plan=plan; return self:reportMapImportPlan(plan,pending.name)
end
function Main:confirmMapTransfer()
  local pending=self.pending_map_import; if not pending then return nil,"no map import preview is pending" end
  local combined
  if pending.combine then
    local active=self.map_collections and self.map_collections:active(); if not active or active.id~=pending.combine.base_id then return nil,"active map changed; start the combine again" end
    local combinedName=(tostring(pending.combine.base_name).." + "..tostring(pending.combine.incoming_name)):sub(1,100)
    local created,createErr=self:createMapCollection(combinedName,{kind="local_map"}); if not created then self:reportMapTransfer(createErr,true); return nil,createErr end
    local switched,switchErr=self:switchMapCollection(created.id); if not switched then self:reportMapTransfer(switchErr,true); return nil,switchErr end; combined=created
  end
  local result,err=self.map_transfer:apply(pending.plan,self:mapTransferCreator()); if not result then self:reportMapTransfer(err,true); return nil,err end
  self:syncMapSpecialLines(true)
  if self.world_runtime then self:closeLargeMap(); require("world_embed").schedule(self,true) end
  if combined then local saved,saveErr=self:saveActiveMapCollection(); if not saved then self:reportMapTransfer("Combined map was applied but could not be saved: "..tostring(saveErr),true); return nil,saveErr end end
  self.pending_map_import=nil; if self.view and self.view.setMapLibraryImportPending then self.view:setMapLibraryImportPending(false) end
  local message=(combined and ("Combined map saved as '"..combined.name.."': ") or "Map installed: ")..result.applied.." rooms added or updated, "..result.kept.." of your rooms kept, "..result.skipped.." skipped."
  self:reportMapTransfer(message,false); if combined and self.view then self.view:setMapLibraryMode("collections"); self:presentMapCollections(message) end; return result
end
function Main:routeShape(fromID,toID,route)
  if type(route)~="table" then return nil,"invalid map route" end
  local commands=type(route.commands)=="table" and route.commands or route
  local path=type(route.rooms)=="table" and route.rooms or (type(_G.speedWalkPath)=="table" and _G.speedWalkPath or nil)
  if not path then return nil,"map route did not provide room numbers" end
  local rooms={}; for index,value in ipairs(path) do rooms[index]=tonumber(value) end
  local copiedCommands={}; for index,value in ipairs(commands) do copiedCommands[index]=value end
  if #rooms==#copiedCommands then table.insert(rooms,1,tonumber(fromID)) end
  if #rooms~=#copiedCommands+1 then return nil,"map route rooms and commands do not match" end
  if tonumber(rooms[1])~=tonumber(fromID) or tonumber(rooms[#rooms])~=tonumber(toID) then return nil,"map route endpoints do not match" end
  return {rooms=rooms,commands=copiedCommands}
end
function Main:walkTo(destination,providedRoute,acceptedFall,recovery)
  if not self:mapperEnabled() then return nil,"mapper is disabled" end
  destination=tonumber(destination)
  if not destination or destination<=0 or destination%1~=0 then return nil,"destination room must be a positive integer" end
  local current=self.automapper and self.automapper:currentRoom()
  if not current then return nil,"current room is unavailable" end
  if self.world_runtime and self.automapper:expirePending() then
    return nil,"Wait for the current move to finish before starting another walk."
  end
  local route,routeErr=providedRoute,nil
  local travel=require("travel")
  local opts=self.world_runtime and travel.options(self) or {}
  if not route then
    if self.world_runtime then
      route,routeErr=require("world_preview").forward(self,current,destination)
    else route,routeErr=self.map:route(current,destination) end
  end
  if not route then return nil,routeErr or "route unavailable" end
  local shaped,shapeErr=self:routeShape(current,destination,route); if not shaped then return nil,shapeErr end
  local escape=self.world_runtime and travel.consumeShore(route,opts,current,destination)
  if self.world_runtime then
    -- Only this confirmed crossing may bypass Avoid swimming.
    if escape then opts.mode="shortest" end
    local preview=require("world_preview")
    for i,cmd in ipairs(shaped.commands) do
      local from,to=shaped.rooms[i],shaped.rooms[i+1]
      local allowed,why=travel.allowed(self.map.api,opts,from,to,require("world_mapper").routeCommand(self.map,from,to,cmd))
      if not allowed then return nil,why end
    end
    local risk=preview.risk(self.map,shaped.rooms)
    if escape and risk then return nil,"Shore route changed. Check the map for fall risks." end
    if route.waypoints and risk then return nil,"Preview fall risks one destination at a time." end
    if risk and preview.avoid(self) and preview.risk(self.map,shaped.rooms,true) then
      local safe,why=preview.compute(self,destination)
      if not safe then return nil,why end
      shaped={rooms=safe.rooms,commands=safe.commands}
      risk=preview.risk(self.map,shaped.rooms)
      if risk and preview.risk(self.map,shaped.rooms,true) then return nil,"No route avoiding marked falls." end
    end
    if risk and risk~=acceptedFall then
      return nil,"Fall risk #"..risk..". Preview and confirm the route on the map."
    end
  end
  travel.cancel(self)
  if not recovery then
    -- The player already confirmed this route to shore. Never send them
    -- another shore prompt or detour onto an unconfirmed route.
    self.travelRecovered,self.travelWarned,self.travelWaypoints=escape,escape,route.waypoints
    if self.world_runtime and self.map_review then self.map_review:observe("depart",shaped) end
  end
  local ok,err=self.walker:start(shaped,destination); if not ok then return nil,err end
  return true
end
function Main:installMapClickHook()
  if not self:mapperEnabled() then return true end
  if self.speed_walk_hook and rawget(_G,"doSpeedWalk")==self.speed_walk_hook then return true end
  if self.world_runtime and self.map and self.map.api then
    self.remove_world_details=require("world_places").install(self.map)
  end
  self.previous_speed_walk=rawget(_G,"doSpeedWalk")
  local controller=self
  self.speed_walk_hook=function()
    local sourcePath=type(_G.speedWalkPath)=="table" and _G.speedWalkPath or nil
    local sourceCommands=type(_G.speedWalkDir)=="table" and _G.speedWalkDir or nil
    local path,commands
    if sourcePath and sourceCommands then
      path={}; commands={}
      for index,roomID in ipairs(sourcePath) do path[index]=roomID end
      for index,command in ipairs(sourceCommands) do commands[index]=command end
    end
    local destination=path and path[#path] or nil
    local owned=destination~=nil and controller.map and type(controller.map.isOwned)=="function"
    if owned then for _,roomID in ipairs(path) do if not controller.map:isOwned(tonumber(roomID)) then owned=false; break end end end
    if not owned then
      if controller.world_runtime then return nil,"The selected route is outside the active map." end
      if type(controller.previous_speed_walk)=="function" then return controller.previous_speed_walk() end
      return nil,"clicked route is not owned by DragonsGateHUD"
    end
    return controller:walkTo(destination,{rooms=path,commands=commands})
  end
  _G.doSpeedWalk=self.speed_walk_hook
end
function Main:removeMapClickHook()
  if self.remove_world_details then
    pcall(self.remove_world_details)
    self.remove_world_details=nil
  end
  if self.speed_walk_hook and rawget(_G,"doSpeedWalk")==self.speed_walk_hook then _G.doSpeedWalk=self.previous_speed_walk end
  self.speed_walk_hook=nil; self.previous_speed_walk=nil
end
function Main:start()
  if self.started then return true end
  self.world_update_cancelled=nil
  self.outgoing_session_confirmed=false
  if self.adapter.hasConfirmedCharacterPrompt then
    local ok,confirmed=pcall(self.adapter.hasConfirmedCharacterPrompt,self.adapter)
    self.outgoing_session_confirmed=ok and confirmed==true
  end
  self.input_alignment_suspended=false
  if self.original_main_console_wrap==nil and self.adapter.getMainConsoleWrap then
    local read,current=pcall(self.adapter.getMainConsoleWrap,self.adapter)
    if read and tonumber(current) and tonumber(current)>=1 then self.original_main_console_wrap=math.floor(tonumber(current)) end
  end
  self.original_borders={0,0,0,0}
  local mapOk,map,mapErr=pcall(function() if self.adapter.createMapAdapter then return self.adapter:createMapAdapter() end; return MapAdapter.new(MapAdapter.mudletApi(_G)) end)
  if not mapOk then self:shutdown(); return nil,map end
  if not map then self:shutdown(); return nil,mapErr or "map adapter construction failed" end
  self.map=map
  self.map_transfer=MapTransfer.new(self.map)
  self.map_collections=nil
  self.map_collection_unsafe=false
  local called,collectionsOK,collectionsErr=pcall(self.initializeMapCollections,self)
  if not called or not collectionsOK then
    local reason=called and collectionsErr or collectionsOK
    self:captureFailure("map_collection",reason,{operation="initialize"})
    if not self.settings.world_map then self:shutdown(); return nil,reason end
    self.map_collections=nil
    self.map_collection_unsafe=true
    if self.adapter.reportCommandError then
      self.adapter:reportCommandError("The saved map list could not be read. Your files are unchanged. Open the native map to check it.")
    end
  end
  self:prepareNativeMapper()
  local mapperSettings=self.settings.mapper or {}
  self.world_runtime=self.settings.developer_build~=nil or self.settings.world_map==true
  local factory=self.createAutomapper or function(_,model,adapter,status,policies)
    if self.world_runtime then
      return require("world_mapper").new(model,adapter,status,policies,{
        move_timeout=mapperSettings.walk_timeout,special_timeout=mapperSettings.special_timeout,
      })
    end
    return Automapper.new(model,adapter,status,policies)
  end
  local automapperOk,automapper,automapperErr=pcall(factory,self,MapperModel,self.map,function(kind,message) self:mapperStatus(kind,message) end,mapperSettings.transition_submaps)
  if not automapperOk then self:shutdown(); return nil,automapper end
  if not automapper then self:shutdown(); return nil,automapperErr or "automapper construction failed" end
  self.automapper=automapper
  if not self.world_runtime then
    self.special_transition=SpecialTransition.new(MapperModel,self.adapter,mapperSettings.special_timeout or 12,nil,mapperSettings.special_patterns)
  end
  local walkerAdapter={owner=self}
  function walkerAdapter:sendCommand(command)
    local large,mini=self.owner.large_map_view_id,self.owner.world_mini
    if command~="stand" and self.owner.world_runtime then self.owner.map_review:observe("moving",command) end
    if command~="stand" and not self.owner.walker.searching then
      if self.owner.world_runtime then pcall(require("travel").warning,self.owner,self.owner.walker,command) end
      if type(large)=="table" and large.progress then pcall(large.progress,large,self.owner.walker,command) end
      if mini then pcall(mini.progress,mini,self.owner.walker,command) end
    end
    self.untrackedPassage=nil
    self.owner.generated_command=command
    local ok,err=self.owner.adapter:sendCommand(command)
    if ok==false or err~=nil then self.owner.generated_command=nil; return nil,err or "movement command failed" end
    -- The outgoing event may be missing, or the mapper can still be
    -- discarding an old burst. Remember only our own single, sent GO.
    -- This is never a mapper intent and cannot teach the map a new exit.
    local m,w=self.owner.automapper,self.owner.walker
    if self.owner.world_runtime and command:match("^go ") and w.expected and w.sent_command==command
        and not m.pending and not m.discarded_moves and not next(m.queue) then
      self.untrackedPassage={from=w.origin,to=w.expected,command=command,at=m.clock()}
    end
    return true
  end
  function walkerAdapter:canSearchUntracked(from,to,command)
    local step,h=self.untrackedPassage,self.owner
    if not step or step.from~=from or step.to~=to or step.command~=command then return false end
    local m=h.automapper
    local age=m.clock()-step.at
    if age<0 or age>=m.special_timeout or m.pending or m.discarded_moves or next(m.queue)
        or self:confirmedRoom()~=from then return false end
    local data=h.adapter:getGMCP()
    local info=data and data.Room and data.Room.Info
    if not info or tonumber(info.num)~=from or not require("travel").concealed(h.map.api,from,to,command) then return false end
    local valid,stored=self:validateStep(from,to,command)
    return valid==true and stored==command
  end
  function walkerAdapter:rememberSearch(fromID,toID,command)
    if self.owner.world_runtime then return require("travel").rememberSearch(self.owner.map,fromID,toID,command) end
  end
  function walkerAdapter:validateStep(fromID,toID,command)
    if self.owner.world_runtime then return require("world_mapper").validateStep(self.owner.map,fromID,toID,command) end
    return self.owner.map:validateRouteStep(fromID,toID,command)
  end
  function walkerAdapter:confirmedRoom()
    local hud=self.owner
    if hud:mapperEnabled() and not hud.map_collection_unsafe and hud.automapper and not hud.automapper:expirePending() then
      return hud.automapper:currentRoom()
    end
  end
  function walkerAdapter:canRecoverFall(origin)
    local hud=self.owner
    local g=hud.adapter:getGMCP()
    local info=g and g.Room and g.Room.Info
    local hp=g and g.Char and g.Char.Vitals and tonumber(g.Char.Vitals.hp)
    if not info or tonumber(info.num)~=origin or hud.automapper.ignore_sends_until then return nil,"location uncertain after fall" end
    if (hp and hp<=0) or hud.update_handoff or (hud.updater and hud.updater.lock)
        or hud.posture:restProtected() or hud.posture:pending() or hud.posture:status().unconscious then
      return nil,"cannot safely continue after fall"
    end
    return true
  end
  function walkerAdapter:schedule(delay,callback) return self.owner.adapter:schedule(delay,callback) end
  function walkerAdapter:cancelTimer(id) return self.owner.adapter:cancelTimer(id) end
  function walkerAdapter:clearGenerated() self.owner.generated_command=nil; self.untrackedPassage=nil end
  local walkerFactory=self.world_runtime and require("world_walker") or MapWalker
  self.walker=walkerFactory.new(walkerAdapter,function(kind,message,isError)
    if self.world_runtime and kind=="stopped" and self.walker and self.walker.last_interruption and self.automapper:expirePending() then
      self.automapper:onWrongDirection()
    end
    self:mapperStatus(kind,message,isError)
    if self.world_runtime and kind=="stopped" then
      require("travel").cancel(self)
      require("travel").recover(self,self.walker.last_interruption)
    end
    if self.world_runtime and isError and self.adapter.reportCommandError then self.adapter:reportCommandError(message) end
  end,mapperSettings.walk_timeout or 12)
  local initialVitals=self.adapter:getGMCP(); initialVitals=initialVitals and initialVitals.Char and initialVitals.Char.Vitals
  if not self.roundtime_initialized then
    self.roundtime:reset(); self.roundtime_display=self.roundtime:gmcp(initialVitals and initialVitals.roundtime); self.roundtime_initialized=true
  else self.roundtime_display=self.roundtime:display() end
  self.walker:onRoundtime(self.roundtime_display)
  self.roundtime_check=RoundtimeCheck.new(self.adapter,function(value) return self:onRoundtime(value,"delay") end,function()
    return self.started==true and not self.update_handoff
      and not Settings.manualRefreshOnly(self.settings.display)
      and not (self.posture and self.posture:restProtected())
      and not (self.updater and self.updater.lock)
      and not (self.collector and self.collector.active)
      and not (self.quiet_refresh and (self.quiet_refresh.active or self.quiet_refresh:congested()))
      and not self.creation_paused
      and not (self.roller and self.roller.state and self.roller.state.active)
  end)
  -- Replies have no request IDs. A replacement cannot safely inherit an old
  -- in-flight request, so retain its fail-open suspension for this profile session.
  if self.roundtime_check_suspended then self.roundtime_check.paused=true; self.roundtime_check.suspended=true end
  local cleanupRuntime={owner=self}
  function cleanupRuntime:safetySnapshot(roomIDs) return self.owner:safetySnapshot(roomIDs) end
  function cleanupRuntime:beforeDelete(plan) return self.owner:beforeCleanupDelete(plan) end
  function cleanupRuntime:afterDelete(result)
    local ok,err=self.owner:afterCleanupDelete(result)
    if result.background then self.owner:reportCleanup(self.owner:cleanupResultMessage(result),result.error~=nil or not ok) end
    return ok,err
  end
  local clock=function() return self.adapter:cleanupClock() end
  local tokenFactory=function()
    local token=self.adapter.cleanupToken and self.adapter:cleanupToken()
    if token then return token end
    self.cleanup_token_counter=(self.cleanup_token_counter or 0)+1
    return ("local"..tostring(os.time())..tostring(self.cleanup_token_counter)..tostring(self):gsub("[^%w]","")):sub(-32)
  end
  self.cleanup=Cleanup.new(self.map,cleanupRuntime,clock,tokenFactory,30)
  self:installMapClickHook()
  local startupOk,startupErr=pcall(function()
  local handoff=self.view_handoff; self.view_handoff=nil
  local expectedContract=type(self.settings.view_contract)=="string" and #self.settings.view_contract==64 and self.settings.view_contract or nil
  local expectedSettingsContract=type(self.settings.view_settings_contract)=="string" and #self.settings.view_settings_contract==64 and self.settings.view_settings_contract or nil
  if expectedContract and expectedSettingsContract and type(handoff)=="table" and tonumber(handoff.schema)==tonumber(self.settings.view_schema) and handoff.contract==expectedContract and handoff.settings_contract==expectedSettingsContract and handoff.view and handoff.view.view_contract==expectedContract and handoff.view.view_settings_contract==expectedSettingsContract and self.adapter.adoptView then
    local adopted=select(1,self.adapter:adoptView(handoff.view,self.settings)); if adopted then self.view=adopted; self.view_adopted=true end
  end
  if not self.view then
    if type(handoff)=="table" and handoff.view and type(handoff.view.delete)=="function" then pcall(handoff.view.delete,handoff.view) end
    self.view=self.adapter:createView(self.settings)
  end
  if self.view.setMapCollectionActionCallback then self.view:setMapCollectionActionCallback(function(action,item,name)
    local result,err
    if action=="use_collection" then result,err=self:switchMapCollection(item.id)
    elseif action=="share_collection" then
      local active=self.map_collections:active()
      if not active or active.id~=item.id then result,err=self:switchMapCollection(item.id); if not result then self:captureFailure("map_collection",err,{operation=action,collection=item.id}); self:presentMapCollections("Could not share map: "..tostring(err)); return nil,err end end
      return self.view.map_library_action_callback("publish_all",item)
    elseif action=="rename_collection" then result,err=self:renameMapCollection(item.id,name)
    elseif action=="duplicate_edit" then result,err=self:forkMapCollection(item.id,(name and name~="" and name) or ("Copy of "..item.name))
    elseif action=="backup_collection" then result,err=self:backupMapCollection(item.id)
    elseif action=="delete_collection" then result,err=self:deleteMapCollection(item.id)
    elseif action=="replace_collection" then return nil,"replace a map from the Shared Library tab" else return nil,"unknown map collection action" end
    if not result then self:captureFailure("map_collection",err,{operation=action,collection=item.id}); self:presentMapCollections("Could not complete action: "..tostring(err)); return nil,err end
    self:presentMapCollections(); return result
  end) end
  self:presentMapCollections()
  self.assign=require("assign_assistant").new()
  self.spells=require("prepared_spells").new(self.adapter,function()
    if self.sheets and self.spells.items then self.sheets:capture("spells",self.spells) end
    if self.quiet_refresh then self.quiet_refresh:recordManual("spells") end
    if self.started then self:refresh() end
  end)
  self.tactical=require("tactical").new(self.adapter,function() if self.started then self:refresh() end end)
  self.alert_queue=nil
  local function notify(message,sound)
    if not self.insight_identity then return end
    local q=self.alert_queue or {identity=self.insight_identity,seen={}}
    if #q<12 and not q.seen[message] then
      q[#q+1]=message
      q.seen[message]=true
      q.sound=q.sound or sound
      self.alert_queue=q
    end
  end
  self.insights=require("character_insights").new({adapter=self.adapter,handoff=self.insight_handoff,notify=notify,
    trainingPeriod=function()
      local d=self.settings.display or {}
      if not Settings.refreshSections(d.auto_refresh_sections).skills then return 0 end
      return Settings.refreshSeconds(d.auto_refresh_seconds)
    end,healClock=function()
    if self.adapter.updateClock then return self.adapter:updateClock() end
    return self.adapter:epoch()
  end})
  self.insight_handoff=nil
  self.list_pins=require("list_pins").new(self)
  self.server_time=require("server_time").new(self.adapter)
  self.training_returns=require("training_returns").new(self.insights.store,self.server_time,function(key,skill)
    return self.insights:trainingLevel(key,skill)
  end)
  self.roster=require("character_roster").new(self.insights.store)
  self.sheets=require("character_sheet").new(self.insights.store,self.insights.enabled)
  self.repairs=require("repairs").new(self.adapter,nil,self.server_time)
  self.accountTools=require("account_tools").new(self)
  self.repairs.onReady=function(name)
    if self.accountTools:handlesRepairs() then return true end
    if not self.insight_identity or not self.character_entry_started then return false end
    self.insights.smart:repairReady(name)
  end
  local selfIdentity=function()
    local data=self.adapter:getGMCP(); local status=data and data.Char and data.Char.Status
    if type(status)=="table" and type(status.name)=="string" and status.name~="" then
      return status.name..(type(status.surname)=="string" and status.surname~="" and (" "..status.surname) or "")
    end
    return self.character_entry_name
  end
  self.tactical.identity=selfIdentity
  self.equipped=require("equipment_tracker").new()
  self.posture=PostureTracker.new(self.adapter,function() if self.started then self:refresh() end end,selfIdentity)
  self.posture.resting=self.resume_rest or nil
  self.resume_rest=nil
  self.needs=NeedsTracker.new(self.adapter,function(status)
    if self.insight_identity and status then
      self.sheets:needs(status)
      self.insights.smart:needs(status.hunger,status.thirst)
    end
    if self.started then self:refresh() end
  end,selfIdentity)
  self.visibility=VisibilityTracker.new(self.adapter,function() if self.started then self:refresh() end end,selfIdentity)
  local audioBase=self.adapter.dataBase and self.adapter.dataBase() or nil
  self.roller_alerts=RollerAlerts.new(self.adapter,RollerAudio.new({base=audioBase}),self.view,function()
    return (self.settings.roller or {}).alerts
  end)
  self.roller=Autoroller.new(self.adapter,self.settings.roller,function(config)
    if self.adapter.saveRollerSettings then local saved,err=self.adapter:saveRollerSettings(config); if not saved then return nil,"Could not save settings: "..tostring(err) end end
    self.settings.roller=config; local root=rawget(_G,"DGHUD"); if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.roller=self.adapter.rollerSettingsSnapshot and self.adapter.rollerSettingsSnapshot(config) or config end
    if self.roller_alerts then self.roller_alerts:settingsChanged() end; return true
  end,function(message)
    if self.adapter.alertLatentPsion then pcall(self.adapter.alertLatentPsion,self.adapter) end
    if self.view and self.view.showLatentPsionAlert then pcall(self.view.showLatentPsionAlert,self.view,message) end
  end,function(summary)
    if self.view and self.view.setRollerSession then self.view:setRollerSession(summary) end
  end,function(event)
    if self.roller_alerts then self.roller_alerts:result(event) end
  end,function()
    if self.roller_alerts then self.roller_alerts:clear() end
  end)
  if self.view.openRollInsights then
    self.roller.openInsights=function(history)
      if not self.view.roller_settings_visible then
        self.roller:notifySession()
        local ok,err=self.view:showRollerSettings(self.roller.cfg)
        if not ok then return nil,err end
      end
      return self.view:openRollInsights(history)
    end
  end
  if self.view.setRollerAlertActionCallback then self.view:setRollerAlertActionCallback(function(action,config)
    return self.roller_alerts:action(action,config)
  end) end
  self.roller.onCreation=function() self:pauseForCreation() end
  self.roller.inAssign=function() return self.assign:isAssign() end
  self.keybindings=Keybindings.new(self.adapter,self.settings.keybindings); self.keybindings:start()
  if self.view.setColorToggleCallback then self.view:setColorToggleCallback(function(wanted) local enabled,err=self:setColorizerEnabled(type(wanted)=="boolean" and wanted or not self.colorizer_enabled); if enabled==nil then return nil,err end; if self.adapter.reportColorizerStatus then self.adapter:reportColorizerStatus(self.colorizer:status()) end; return enabled end) end
  if self.view.setColorOptionsCallback then self.view:setColorOptionsCallback(function(name,wanted)
    if name=="mapper" then return self:setMapperEnabled(wanted) end
    local feature=name=="room_titles" and "room" or name; local enabled,err=self:setColorFeature(feature,wanted); if enabled==nil then return nil,err end; if self.adapter.reportColorizerStatus then self.adapter:reportColorizerStatus(self.colorizer:status()) end; return enabled
  end) end
  local colorSettings=type(self.settings.colorization)=="table" and self.settings.colorization or {}
  if self.view.setColorStyles then self.view:setColorStyles(colorSettings) end
  if self.view.setColorStyleCallback then self.view:setColorStyleCallback(function(id,style) return self:setColorStyle(id,style) end) end
  if self.view.setCustomHighlightCallbacks then self.view:setCustomHighlightCallbacks(
    function(oldPhrase,rule) return self:setCustomHighlight(oldPhrase,rule) end,
    function(phrase) return self:deleteCustomHighlight(phrase) end
  ) end
  if self.view.setColorOptions then
    local initial={mapper=self:mapperEnabled(),enabled=self.colorizer_enabled,room=colorSettings.room_enabled~=false,exits=colorSettings.exits_enabled~=false,currency=colorSettings.currency_enabled~=false,races=colorSettings.races_enabled~=false,classes=colorSettings.classes_enabled~=false}
    local legacy=colorSettings.highlights_enabled~=false
    for _,name in ipairs({"portal","presence","attack","damage","danger","recovery","upkeep","spell","discovery","illumination","notice","world","skills"}) do local value=colorSettings[name.."_enabled"]; if value==nil then initial[name]=legacy else initial[name]=value~=false end end
    self.view:setColorOptions(initial)
  elseif self.view.setColorEnabled then self.view:setColorEnabled(self.colorizer_enabled) end
  if self.view.setHelpCloseCallback then self.view:setHelpCloseCallback(function() return true end) end
  if self.view.setFeedbackCallback then self.view:setFeedbackCallback(function(payload,done) return self.adapter:submitFeedback(payload,done) end) end
  if self.view.setOptionsActionCallback then self.view:setOptionsActionCallback(function(action,key,wanted)
    if action=="movement_buttons" then return self:setMovementButtons(self.settings.display.movement_buttons~=true) end
    if action=="combine_skills_runes" then return self:setCombinedSkillsRunes(not self:combinedSkillsRunesEnabled()) end
    if action=="skills_runes_tab" then return self:setSkillsRunesTab(key) end
    if action=="skill_settings" then return self:skillSettings() end
    if action=="skill_settings_save" then return self:setSkillSettings(key) end
    if action=="send_debug" then return self.failure_reports:submitReport(nil,function(result,sendErr) local message=sendErr and ("Could not send report: "..tostring(sendErr)) or ("Report sent anonymously. Reference: "..tostring(result.report_id or result.number or "received")); if self.view.setSupportStatus then self.view:setSupportStatus(message) end; self:reportMapTransfer(message,sendErr~=nil) end) end
    if action=="map_settings" then local config={native_zoom=self.native_map==true or not self.settings.world_map}; for key,value in pairs(self.settings.mapper or {}) do config[key]=value end; local current=self.automapper and self.automapper:currentRoom(); local scope=current and self.map:currentTransferScope(current); if scope then config.current_area_name=scope.area_name; config.current_subarea_name=scope.subarea_name end; return config end
    if action=="repair_route" and self.repairs:has(key) then
      local ok,err=self:shopAction("preview",key)
      if not ok and self.adapter.reportCommandError then self.adapter:reportCommandError(err) end
      return ok
    end
    if action=="repair_charge" then
      if self.repairs:charge(key,self.insights.run and self.insights.run.hunt) then return self:refresh() end
      if self.adapter.reportCommandError then self.adapter:reportCommandError("Start a hunt before adding a repair expense.") end
      return false
    end
    if action=="repair_collected" then
      if self.repairs:collected(key) then return self:refresh() end
      return false
    end
    if action=="refresh_data" then return self:refreshCharacterData() end
    if action=="refresh_one" then
      local ok,err=self.quiet_refresh:single(key)
      if not ok and self.adapter.reportQuickAction then self.adapter:reportQuickAction(err or "Report unavailable.") end
      return ok,err
    end
    if action=="auto_refresh" then return self:changeAutoRefresh(key) end
    if action=="chat_clear_visible" then return self:clearVisibleChat() end
    if action=="chat_clear_saved" then return self:clearSavedChat(true) end
    if action=="chat_all_source" then return self:setChatAllSource(key,wanted) end
    if action=="chat_main_filter" then return self:setChatMainFilter(key,wanted) end
    if action=="chat_visibility" then return self:setChatVisible(wanted) end
    if action=="chat_height" then return self:setChatHeight(wanted) end
    if action=="chat_outgoing" then return self:setChatPreference("capture_outgoing",wanted) end
    if action=="visibility_status" then return self:setVisibilityDisplay(self.settings.display and self.settings.display.visibility_status==false or false) end
    if action=="chat_sound_enabled" then return self:setChatSound(key,"enabled",wanted) end
    if action=="chat_sound_choice" then return self:setChatSound(key,"sound",wanted) end
    if action=="chat_sound_volume" then return self:setChatSoundVolume(wanted) end
    if action=="chat_sound_preview" then return self:previewChatSound(key,wanted) end
    if action=="roller_builds" then return require("roll_builds").list(self) end
    if action=="roller_insights" then
      local report=self.roller:insightReport(key)
      report.assign_lines=self.assign:lines()
      return report
    end
    if action=="practice_panel" then return self.insights:practicePanel() end
    if action=="account_info" then
      local rows,warn=self.roster:report(self.training_returns,self.insight_identity)
      return rows,warn,self.sheets.enabled,self.accountTools
    end
    if action=="account_sheet" then
      local sheet=self.sheets:read(key)
      if not sheet then return end
      if sheet==self.sheets.active then
        local run=self.insights.run
        return sheet,self.repairs.orders,self.repairs.unsaved,self.repairs.expected,
          self.insights.enabled and run and run.key==key and run.lifetime or nil
      end
      if not sheet.checked then
        sheet.orders=require("repairs").saved(self.insights.store,key)
        if self.insights.enabled then
          local data,bytes=self.insights.store:load(key)
          if data and bytes then
            sheet.progress={seconds=data.seconds,kills=data.kills,deaths=data.deaths,
              skill_gains=data.skill_gains,attribute_gains=data.attribute_gains,unique_rooms=data.unique_rooms}
          end
        end
        sheet.checked=true
      end
      local pending=self.repairs:pendingFor(key)
      return sheet,pending or sheet.orders,pending~=nil or not sheet.orders,nil,self.insights.enabled and sheet.progress or nil
    end
    if action=="character_insights" then return self:characterReport() end
    if action=="stat_import" then return self.insights:statImport(key) end
    if action=="hunt" then return self.insights:controlHunt(key) end
    if action=="list_pins" then return self.list_pins:report(key) end
    if action=="list_order" then
      local ok,err=self.list_pins:change(key,wanted)
      if ok then self:refresh() end
      return ok,err
    end
    if action=="toggle_pin" or action=="pin_skill" then
      local ok,err
      if action=="pin_skill" then
        ok,err=self.insights:pin(key)
        if ok then self.list_pins:reset() end
      else ok,err=self.list_pins:toggle(key,wanted) end
      if ok then self:refresh() end
      return ok,err
    end
    if action=="alert_mode" then return self.insights.smart:cycle(key) end
    if action=="alert_threshold" then return self.insights.smart:threshold(key) end
    if action=="practice_save" or action=="goal_up" or action=="goal_down" then
      return self.insights:practiceAction(action,key)
    end
    if action=="practice_reset" then
      local ok,err=self.insights:restartPractice()
      if not ok then return nil,err end
      -- Establish a new baseline from a fresh list. If already busy, the
      -- next normal sample will start measurement without charging old uses.
      if self.quiet_refresh and not self.quiet_refresh:busy() then self.quiet_refresh:request(false) end
      return true
    end
    if action=="character_history" then
      local was=self.insights.enabled
      if self.shopping and was and not key then self.shopping:checkpoint() end
      local ok,err=self.insights:setEnabled(key)
      self:syncSheetSaving()
      if self.shopping and was~=self.insights.enabled then self.shopping:syncSaving() end
      return ok,err
    end
    if action=="shopping" then return self:shopAction(key,wanted) end
    if action=="tactical_refresh" then
      if not self.character_entry_started then return nil,"Enter the world first." end
      if self.collector.active or self.quick_actions:busy() then return nil,"Finish the current refresh first." end
      if self.tactical:status().pending then return nil,"Waiting for the current tactical report." end
      self.tactical:onOutgoing("tac")
      self.adapter:sendCommand("tac")
      return true
    end
    if action=="roller_settings" then if self.roller then self.roller:notifySession(); return self.roller.cfg end; return nil end
    if action=="keybindings_settings" then return self.keybindings and self.keybindings:snapshot() end
    if action=="base_ui_toggle" then return self:setBaseUIVisible(not self:baseUIStatus().visible) end
    if action=="world_picker" then return self:worldPicker() end
    if action=="large_map" then return self:mapToolbarAction("large") end
    if action=="auto_update" then
      if self.settings.developer_build then return nil,"Install the next developer package from your computer." end
      local enabled=not (self.settings.update and self.settings.update.auto_apply==true); self.settings.update=self.settings.update or {}; self.settings.update.auto_apply=enabled
      local root=rawget(_G,"DGHUD"); if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.update=type(root.user_settings.update)=="table" and root.user_settings.update or {}; root.user_settings.update.auto_apply=enabled end
      if self.adapter.saveUpdateSettings then local saved,saveErr=self.adapter:saveUpdateSettings({auto_apply=enabled}); if not saved then self.settings.update.auto_apply=not enabled; if root and root.user_settings and root.user_settings.update then root.user_settings.update.auto_apply=not enabled end; return nil,"Could not save automatic update setting: "..tostring(saveErr) end end
      if self.view.setAutoUpdateEnabled then self.view:setAutoUpdateEnabled(enabled) end; return enabled
    end
    if action=="text_size" then
      local current=displayTextPresetName(self.settings.display and self.settings.display.side_text_scale)
      return self:setDisplayTextSize(({small="normal",normal="large",large="small"})[current])
    end
    if action=="auto_main_wrap" then return self:setMainConsoleAutoWrap(not self:mainConsoleAutoWrapEnabled()) end
    if action=="align_main_input" then return self:setMainInputAligned(not self:mainInputAligned()) end
    if action=="main_skills" then return self:setMainSkillsEnabled(not self:mainSkillsEnabled()) end
    local command=({roller_start="start",roller_stop="stop",roller_status="status",roller_show="show",roller_stats="stats",roller_last="last",roller_reset="reset",roller_help="help"})[action]
    if not command then return nil,"unknown autoroller action" end; return self.roller:command(command)
  end) end
  if self.view.setBaseUIStatusCallback then self.view:setBaseUIStatusCallback(function()
    local status=self:baseUIStatus()
    if self.view and self.view.setBaseUIVisible then self.view:setBaseUIVisible(status.visible,status.available) end
    return status
  end) end
  if self.view.setChatAllSources then self.view:setChatAllSources(self.settings.chat and self.settings.chat.all_sources or {}) end
  if self.view.setChatSounds then self.view:setChatSounds(self.settings.chat and self.settings.chat.sounds) end
  if self.view.setChatVisible then self.view:setChatVisible(not (self.settings.chat and self.settings.chat.visible==false)) end
  if self.view.setChatPresentation then self.view:setChatPresentation(not (self.settings.chat and self.settings.chat.capture_outgoing==false),true) end
  if self.view.setVisibilityDisplay then self.view:setVisibilityDisplay(not (self.settings.display and self.settings.display.visibility_status==false)) end
  if self.view.setAutoUpdateEnabled then self.view:setAutoUpdateEnabled(self.settings.update and self.settings.update.auto_apply==true) end
  self:syncBaseUI()
  if self.view.setDisplayTextSize then self.view:setDisplayTextSize(displayTextPresetName(self.settings.display and self.settings.display.side_text_scale)) end
  if self.view.setMainConsoleAutoWrap then self.view:setMainConsoleAutoWrap(self:mainConsoleAutoWrapEnabled()) end
  if self.view.setMainInputAligned then self.view:setMainInputAligned(self:mainInputAligned(),self.input_alignment_pause_reason) end
  if self.view.setMainSkillsEnabled then self.view:setMainSkillsEnabled(self:mainSkillsEnabled()) end
  if self.view.setMovementButtons then self.view:setMovementButtons(self.settings.display.movement_buttons==true) end
  if self.view.setCombinedSkillsRunes then self.view:setCombinedSkillsRunes(self:combinedSkillsRunesEnabled()) end
  if self.view.setSkillsRunesTab then self.view:setSkillsRunesTab(self:skillsRunesTab()) end
  if self.view.setSkillSortPreferences then self.view:setSkillSortPreferences(self:skillSettings()) end
  if self.view.setMapLibraryActionCallback then self.view:setMapLibraryActionCallback(function(action,suppliedEntry)
    if action=="merge_current" then return self:mergeLibraryIntoCurrent(suppliedEntry or self.view:selectedMapLibraryEntry()) end
    if action=="download_new" then return self:downloadLibraryCollection(suppliedEntry or self.view:selectedMapLibraryEntry(),false) end
    if action=="update_collection" then
      local entry=suppliedEntry or self.view:selectedMapLibraryEntry(); local matching
      for _,item in ipairs(self:listMapCollections()) do if item.source and entry and item.source.kind=="library" and item.source.publisher==entry.publisher and item.source.slug==entry.slug then matching=item; break end end
      if not matching then return nil,"download this map before updating it" end; local active=self.map_collections:active(); if not active or active.id~=matching.id then local switched,switchErr=self:switchMapCollection(matching.id); if not switched then return nil,switchErr end end
      return self:downloadLibraryCollection(entry,true)
    end
    if action=="replace_current" then return self:downloadLibraryCollection(suppliedEntry or self.view:selectedMapLibraryEntry(),true) end
    if action=="upload_my_version" then local entry=suppliedEntry or self.view:selectedMapLibraryEntry(); local active=self.map_collections and self.map_collections:active(); if not active or not active.source or not entry or active.source.publisher~=entry.publisher or active.source.slug~=entry.slug then return nil,"use your editable copy of this map before uploading your version" end; action="publish_all" end
    if action=="browse" then
      if self.view.setMapLibraryImportPending then self.view:setMapLibraryImportPending(false) end
      self.view:setMapLibraryCatalog({},"Loading community map catalog…")
      local started,err=self.adapter:fetchMapCatalog(function(raw,downloadErr) if downloadErr then self:captureFailure("map_library",downloadErr,{operation="browse",stage="download"}); return self.view:setMapLibraryCatalog({},"Could not load library: "..tostring(downloadErr)) end; local catalog,validationErr=MapCatalog.validate(raw); if not catalog then self:captureFailure("map_library",validationErr,{operation="browse",stage="validation"}); return self.view:setMapLibraryCatalog({},validationErr) end; self.map_catalog=catalog; self.view:setMapLibraryCatalog(catalog.maps) end); if not started then self:captureFailure("map_library",err,{operation="browse",stage="start"}); self.view:setMapLibraryCatalog({},"Could not load library: "..tostring(err)) end; return started,err
    elseif action:match("^export_") then
      local scope=action:gsub("^export_",""); local selection,selectionErr=self:currentMapSelection(scope); if not selection then self.view.map_library_status="Backup failed: "..tostring(selectionErr); return nil,selectionErr end
      local stamp=(self.adapter.timestamp and self.adapter:timestamp() or tostring(os.time())):gsub("[^%w]+","-"):gsub("^%-+",""):gsub("%-+$","")
      local path,err=self:exportMapTransfer("dghud-"..scope.."-"..stamp,"local-export",selection)
      if path then self.adapter:openMapTransferFolder() end
      return path,err
    elseif action=="install" then
      local entry=self.view:selectedMapLibraryEntry(); if not entry then self.view:setMapLibraryCatalog(self.map_catalog and self.map_catalog.maps or {},"Select a map first."); return nil,"select a map first" end
      self.view.map_library_status="Downloading and verifying "..entry.name.."…"; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end
      local function failed(message) self.last_mapper_error=tostring(message); self.last_map_library_error=tostring(message); self:captureFailure("map_library",message,{operation="install",stage="download_or_validation",map_scope=entry.scope,catalog_schema=self.map_catalog and self.map_catalog.schema}); self.view.map_library_status="Map failed: "..tostring(message).." A sanitized report is ready. Choose REPORT A PROBLEM to send it anonymously; no GitHub account is needed."; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end end
      local started,err=self.adapter:downloadCatalogMap(entry,function(raw,downloadErr) if downloadErr then return failed(downloadErr) end; local model,validationErr=self.map_transfer:validate(raw); if not model then return failed(validationErr) end; if model.provenance.publisher~=entry.publisher or model.provenance.slug~=entry.slug then return failed("map provenance does not match the catalog") end; local path,saveErr=self.adapter:saveMapTransfer(entry.slug,raw); if not path then return failed(saveErr) end; local plan,previewErr=self:previewMapTransfer(entry.slug); if not plan then return failed(previewErr) end end); if not started then failed(err) end; return started,err
    elseif action=="keep" then return self:setDefaultMapImportPolicy("keep")
    elseif action=="replace" then return self:setDefaultMapImportPolicy("replace")
    elseif action=="skip" then return self:setDefaultMapImportPolicy("skip")
    elseif action=="confirm" then return self:confirmMapTransfer()
    elseif action=="cancel" then self.pending_map_import=nil; if self.view.setMapLibraryImportPending then self.view:setMapLibraryImportPending(false) end; self.view.map_library_status="Stopped. Your map was not changed."; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end; return true
    elseif action=="report" then
      if not self.failure_reports:lastReport() then self:captureFailure("map_library",self.last_map_library_error or "manual problem report",{operation="map_library",stage="manual"}) end
      self.view.map_library_status="Sending privacy-safe diagnostic…"
      return self.failure_reports:submitReport(nil,function(result,sendErr) self.view.map_library_status=sendErr and ("Could not send report: "..tostring(sendErr)) or ("Report sent. Reference: "..tostring(result.report_id or result.number or "received")); if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end end)
    elseif action:match("^publish_") then
      local active=self.map_collections and self.map_collections:active()
      if active and trackedCollection(active) then
        return nil,"This map is kept in your local collections."
      end
      local scope=action:gsub("^publish_",""); local selection,selectionErr=self:currentMapSelection(scope); if not selection then self.view.map_library_status="Share failed: "..tostring(selectionErr); return nil,selectionErr end
      local stamp=os.date("%Y%m%d-%H%M%S"); local author=self:mapTransferCreator(); local publisher=author:lower():gsub("[^%w]+","-"):gsub("^%-+",""):gsub("%-+$",""):sub(1,39); if publisher=="" then publisher="anonymous" end
      local friendly=selection.subarea_name or selection.area_name or scope; local slug=(friendly.."-"..stamp):lower():gsub("[^%w]+","-"):gsub("^%-+",""):gsub("%-+$",""):sub(1,64); local data,buildErr=self.map_transfer:exportData({artifact_id="submission:"..stamp..":"..slug,author=author,publisher=publisher,slug=slug},selection)
      if not data then self:captureFailure("map_library",buildErr,{operation="publish",stage="build",map_scope=scope}); self.view.map_library_status="Publish failed: "..tostring(buildErr); self:reportMapTransfer(buildErr,true); return nil,buildErr end
      self.view.map_library_status="Uploading and validating "..#data.rooms.." rooms…"; if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end
      local function completed(result,publishErr)
        if publishErr then self.last_map_library_error=tostring(publishErr); self:captureFailure("map_library",publishErr,{operation="publish",stage="upload",map_scope=scope,room_count=#data.rooms}); self.view.map_library_status="Publish failed: "..tostring(publishErr); self:reportMapTransfer(publishErr,true)
        else self.view.map_library_status="Submitted for owner review. Submission "..tostring(result.submission_id or "received").."."; self:reportMapTransfer("Map submitted for owner review. It will appear in the library after validation and approval.",false) end
        if self.view.layout then self.view:layoutMapLibrary(self.view.layout) end
      end
      local started,publishErr=self.adapter:publishMap({publisher=publisher,slug=slug,map=data},completed); if not started then completed(nil,publishErr) end; return started,publishErr
    end
    return nil,"unknown map library action"
  end) end
  if self.view.setRollerSettingsCallback then self.view:setRollerSettingsCallback(function(values) local ok,err=self.roller:configure(values); if not ok then return nil,err end; return true,nil,self.roller.cfg end) end
  if self.view.setKeybindingSettingsCallback then self.view:setKeybindingSettingsCallback(function(values)
    local ok,err,config,status=self.keybindings:configure(values); if not ok then return nil,err end
    self.settings.keybindings=config; local root=rawget(_G,"DGHUD"); if root then root.user_settings=type(root.user_settings)=="table" and root.user_settings or {}; root.user_settings.keybindings=config end
    return true,nil,config,status
  end) end
  if self.view.setMapZoomCallback then self.view:setMapZoomCallback(function(action) return self:mapToolbarAction(action) end) end
  if self.view.setMapClearAllCallback then self.view:setMapClearAllCallback(function() if self.view.showMapSettings then return self.view:selectOptionsAction("map_settings") end; return self:clearAllMapsAction() end) end
  if self.view.setMapSettingsCallback then self.view:setMapSettingsCallback(function(values) return self:configureMapper(values) end) end
  if self.view.setMapSettingsActionCallback then self.view:setMapSettingsActionCallback(function(action,value,n,origin)
    if action=="travelSummary" then return self.map_review:observe(action) end
    if action=="travel" then
      if type(origin)=="table" then
        local current=self.map_review:observe("travel")
        if not current or current.key~=n or origin.current~=self.automapper:currentRoom()
            or current.home~=origin.home or current.recent[1]~=origin.latest then
          return "Location or trip changed. Check the updated list."
        end
      end
      if value=="escape" then
        if not origin or not origin.shore then return "Select Find shore first." end
        value="escape "..origin.shore
      end
      local msg=require("travel").action(self,value,n)
      if value=="history" or value=="flags" then
        self:reportMapTransfer(msg,false)
        return "See the main window."
      end
      return msg
    end
    if action=="summary" or action=="place" then return self.map_review:observe(action,value,n,origin) end
    if action=="locate" or action=="pin" then
      local pins=self.map_review:observe("pins")
      if not pins or pins.key~=value or type(n)~="number" then return nil,"Character or map changed. Refresh the list." end
      if action=="pin" then return self.map_review:command("favorite "..n) end
      if not self.settings.world_map then return nil,"Room previews require the DGHUD Large Map." end
      if not self.map:isOwned(n) then return nil,"That room is no longer on this map." end
      local v=self.large_map_view_id
      if not v or not v.ready or v.readOnly or not v.known[n] then
        local err
        v,err=self:openLargeMap()
        if not v then return nil,err end
      end
      if not v.known[n] then return nil,"Room unavailable on this map." end
      return v.embed:locate(n)
    end
    if action=="world_picker" then return self:worldPicker() end
    if action=="world_reset" then return require("world_picker").action(self,"reset") end
    if action=="map_library" then self:presentMapCollections(); return self.view:showMapLibrary() end
    if action=="clear_all" then return self:clearAllMapsAction() end
    if action=="clear_current" then local current=self.automapper and self.automapper:currentRoom(); return self:previewCleanup("previewCurrent",current) end
    if action=="rename_area" or action=="rename_subarea" then
      local kind=action=="rename_area" and "area" or "subarea"
      local current=self.automapper and self.automapper:currentRoom(); if not current then return nil,"current room is unavailable" end
      local scope,scopeErr=self.map:currentTransferScope(current); if not scope then return nil,scopeErr end
      local key=kind=="area" and scope.area or scope.partition
      local previous=self.map:mapLabel(kind,key) or ""
      local saved,saveErr=self.map:setMapLabel(kind,key,value); if not saved then return nil,saveErr end
      local native,nativeErr=self.map:renameNativePartition(scope.partition)
      if not native then
        local restored,restoreErr=self.map:restoreMapLabel(kind,key,previous)
        if not restored then return nil,tostring(nativeErr).."; label rollback failed: "..tostring(restoreErr) end
        return nil,nativeErr
      end
      self.view.map_settings_error=nil; self.view.map_settings_status_text="Saved map name: "..native; return saved,native
    end
  end) end
  if self.view.setCopyTextCallback then self.view:setCopyTextCallback(function(text) return self.adapter:copyText(text) end) end
  self:applyResponsiveLayout()
  self.collector=Collector.new(self.adapter,Parser,function(snapshot,key,parsed)
    if key=="inventory" then self.equipped:inventory(parsed) end
    if self.quiet_refresh and key~="runes" then self.quiet_refresh:recordManual(key,parsed) end
    if key=="stat" and parsed and parsed.posture_message then self.posture:onLine(parsed.posture_message) end
    if self.insight_identity and parsed then
      self.sheets:capture(key,parsed)
      if key=="stat" and parsed.stance and self.insights.onStance then self.insights:onStance(parsed.stance) end
      if key=="skills" then self.insights:onSkills(parsed.items)
      elseif key=="runes" then self.insights.smart:runes(parsed.items)
      elseif key=="inventory" then
        self.insights.smart:equipment(parsed.items)
        self.insights:onInventory(parsed.items)
      elseif key=="stat" and parsed.equipment then self.insights.smart:equipment(parsed.equipment) end
    end
    if key=="runes" and self.rune_variables then
      local saved=self.rune_variables:save(parsed.items)
      if saved and self.quiet_refresh then self.quiet_refresh:recordManual(key,parsed) end
      self.runes_read_at=saved and os.time() or nil
      if not saved then
        self.rune_variables:clear(); snapshot.runes={items={}}
        if self.adapter.reportCommandError then self.adapter:reportCommandError("Rune counts could not be confirmed. Run info magick again.") end
      end
    end
    if key=="time" then self:onClockSync(snapshot.time); return end
    if key=="info" then
      local identity=VisibilityTracker.selfIdentity(selfIdentity)
      if type(parsed)=="table" and type(parsed.condition_text)=="string" and VisibilityTracker.infoOwned(parsed,identity,false) then self.outgoing_session_confirmed=true end
      self.posture:onInfo(parsed)
      if self.visibility then self.visibility:onInfo(parsed) end
      if self.needs and self.needs:onInfo(parsed) then return end
    end
    self:refresh()
  end,function(value,metadata) self:onRoundtime(value,metadata) end,function(name) self:onCharacterEntry(name) end,function() self:onCharacterExit() end)
  self.collector:attachSpells(self.spells)
  self.collector.posture=self.posture
  -- Older adapters can still use the visible one-shot sequence. Only enable
  -- quiet groups when both the silent send and exact-row check are available.
  if self.adapter.sendRefreshCommand and self.adapter.addRefreshTrigger and self.adapter.hideRefreshLine then
    self.quiet_refresh=require("quiet_refresh").new(self)
    self.collector.quiet=self.quiet_refresh
    local quiet=self.quiet_refresh
    self.tactical.onActivity=function(reason,firstRoom) quiet:activity(reason,firstRoom) end
  end
  self.collector.onCreation=self.roller.onCreation
  self.collector.creating=function() return self.creation_paused end
  self.collector.selfProvider=selfIdentity
  self.collector.native_skill_arguments=not self:skillFilterEnabled()
  self.rune_variables=RuneVariables.new(rawget(_G,"DGHUD"))
  self.rune_learning=require("rune_learning").new(self)
  self.collector.onCaptureBegin=function(command,active)
    if command=="inventory" then self.equipped.changedDuringRead=nil end
    if command=="info magick" and self.rune_variables then
      local check=active and not active.batch and self.rune_learning:take()
      if check then
        active.onValidated=function(result) self.rune_learning:observe(check,result) end
      end
      self.runes_read_at=nil; self.rune_variables:clear(); self.collector.snapshot.runes={items={}}; self:refresh()
    end
  end
  self.quick_actions=QuickActions.new(self.adapter,self.collector,{
    enabled=function(name) return self:quickActionEnabled(name) end,
    runeLimits=function() return self.rune_learning:limits() end,
    notify=function(message)
      if self.quiet_refresh then self.quiet_refresh:onEvent("quick",message) end
      if not self.adapter.reportQuickAction then return false end
      self.adapter:reportQuickAction(message)
    end,
  })
  self.map_review=require("map_review").new(self)
  self.trainers=require("trainer_advisor").new(self.adapter)
  self.quick_actions.trainers=self.trainers
  self.quick_actions.onRenewSent=function(rune)
    if self.shopping then self.shopping:requested(rune) end
  end
  self.shop_fallback=require("shop_parser").new()
  local collectorOk,collectorErr=self.collector:start(); if not collectorOk then error(collectorErr,0) end
  self.skill_display=SkillDisplay.new(self.adapter,self:mainSkillsEnabled(),self.settings.package_name,self:skillSettings().main_skill_sort)
  self.skill_display.quiet=self.quiet_refresh
  self.skill_display.pinProvider=function()
    local pins=self.list_pins:get()
    return pins and pins.skills,pins and pins.order.skills
  end
  self.skill_display.magic=require("pinned_magic_display").new(self.adapter,function()
    return self.list_pins:get()
  end)
  local skillsCalled,skillsOk=pcall(self.skill_display.start,self.skill_display)
  if not skillsCalled or not skillsOk then
    self.skill_display:shutdown(); self.skill_display=nil
    if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,"Main skills display is unavailable; keeping the original skill output.") end
  end
  if self.adapter.addWealthDisplayTrigger and self.adapter.replaceWealthOutput then
    self.wealth_display=WealthDisplay.new(self.adapter,self.settings.package_name)
    local wealthCalled,wealthOk=pcall(self.wealth_display.start,self.wealth_display)
    if not wealthCalled or not wealthOk then
      self.wealth_display:shutdown(); self.wealth_display=nil
      if self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,"Wealth formatting is unavailable; keeping the original output.") end
    end
  end
  self.colorizer=OutputColorizer.new(self.adapter,self.colorizer_enabled==true,self.settings.colorization); local colorizerOk,colorizerErr=self.colorizer:start(); if not colorizerOk then error(colorizerErr,0) end
  for _,name in ipairs(Events.gmcp) do local eventName=name; self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent(eventName,function()
    if eventName=="gmcp.Char.Status" then
      if not self.insight_identity then startInsights(self)
      else
        local data=self.adapter:getGMCP()
        self.roster:entered(self.insight_identity,data and data.Char and data.Char.Status)
      end
    end
    if eventName=="gmcp.Char.Vitals" then
      local data=self.adapter:getGMCP()
      local char=data and data.Char
      local vitals=char and char.Vitals
      if self.insight_identity then
        local name=char and char.Status and char.Status.name
        local matches=type(name)=="string" and name:lower():match("^%s*(%S+)")==self.insight_identity:lower()
        if matches then self.sheets:vitals(vitals) end
        self.insights:onVitals(matches and vitals or nil)
      end
      self:onRoundtime(vitals and vitals.roundtime,"gmcp")
      return
    end
    self:refresh()
  end) end
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysExitEvent",function()
    Load.reset(self)
    if self.sheets then self.sheets:finish(true) end
    self:retryProfileData(true)
    if self.quiet_refresh then self.quiet_refresh:reset() end
    if self.rune_learning then self.rune_learning:reset() end
    if self.shopping then self.shopping:close(); self.shopping=nil end
    if self.insights then self.insights:stop() end
  end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysLoadEvent",function() self:syncBaseUI() end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysInstallPackage",function(_,packageName)
    if packageName=="mudlet-base-ui" then self:syncBaseUI() end
  end)
  local active=self.map_collections and self.map_collections:active()
  if self.world_runtime and trackedCollection(active) then
    local function restoreChart()
      if not self.started then return end
      if not self:mapperEnabled() then self.deferred_restore=restoreChart;return end
      self.deferred_restore=nil
      local called,restored,err=pcall(self.restoreActiveChart,self)
      if not called or not restored then
        self.map_collection_unsafe=true
        require("world_embed").close(self)
        if self.adapter.reportCommandError then
          self.adapter:reportCommandError("Could not restore the selected map: "..tostring(called and err or restored))
        end
      end
    end
    self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysLoadEvent",restoreChart)
    self.world_restore_timer=self.adapter:schedule(0,function()
      self.world_restore_timer=nil
      restoreChart()
    end)
  end
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent(Events.mapper.room,function()
    local data=self.adapter:getGMCP(); local info=data and data.Room and data.Room.Info; local ok,err
    self.sheets:room(info)
    local arrived=info and tonumber(info.num)
    if arrived then
      if self.cue_room~=arrived then self:setCombatCue(nil); self.cue_room=arrived end
      if self.trainer_room~=arrived then self.trainers:leave(); self.trainer_room=arrived end
      self.tactical:onRoom(arrived)
      self.insights:onRoom(info)
      if self.shopping then
        local previous=self.shopping.s.room
        self.shopping:location(info)
        if previous~=0 and previous~=self.shopping.s.room then self.quick_actions:endVisit() end
      end
    end
    -- During fall recovery let the mapper record the landing before the walker stops.
    if self.world_runtime and self.walker:active() and not self.walker.recovering and arrived and arrived~=self.walker.origin and arrived~=self.walker.expected then
      if self.walker.expected and self.map_review then self.map_review:observe("failed") end
      self.walker:onRoom(arrived,true)
      self.automapper:onWrongDirection()
    end
    if self.shoreOffer and arrived~=self.shoreOffer.route.rooms[1] then self.shoreOffer=nil end
    local observation
    if self:mapperEnabled() then
      observation=self.world_runtime and self.map_review:observe("beforeRoom",info)
      local transition=self:callSpecialTransition("onRoom",info and info.num)
      if transition then self:callAutomapper("onSpecialTransition",transition) end
      ok,err=self:callAutomapper("onRoom",info)
      if ok and info and tonumber(info.num) then
        self.managed_rooms[tonumber(info.num)]=true
        self.map_review:observe("arrived",observation)
        if observation then self.map_review:observe("cover",observation) end
      end
    else self:callSpecialTransition("cancel","disabled"); ok=true end
    if self.walker and self.walker:active() then
      if not ok then self.walker:stop(err or "room mapping failed",true)
      else
        if observation and arrived==self.walker.expected and self.automapper.current_id==arrived then
          self.map_review:observe("step",arrived,self.walker.sent_command)
        end
        local _,_,destination=self.walker:onRoom(info and info.num)
        if destination and observation then
          self.map_review:observe("completed",observation,destination)
          if self.view and self.view.updateMapInsights then self.view:updateMapInsights() end
        end
      end
    end
    if ok and arrived and self.world_runtime and not self.walker:active() and self.walker.last_interruption then
      self.walker:onRoom(arrived)
    end
    local view=self.large_map_view_id
    if ok and arrived and type(view)=="table" then pcall(view.move,view,arrived) end
    if ok and arrived and self.world_runtime then
      if self.world_mini then pcall(self.world_mini.move,self.world_mini,arrived)
      else require("world_embed").schedule(self) end
    end
    self:refresh()
  end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent(Events.mapper.wrong,function(_,direction) self:callSpecialTransition("cancel","wrong_direction"); self.map_review:observe("failed",nil,direction); self.automapper:onWrongDirection(direction); self.walker:onWrongDirection(direction); self:refresh() end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent(Events.mapper.outgoing,function(_,command)
    if self.quiet_refresh and self.quiet_refresh:owned(command) then return end
    if self.training_returns and self.training_returns.menu then self.training_returns:onChoice(command) end
    self.posture:onOutgoing(command)
    self.sheets:outgoing(command)
    self.trainers:onOutgoing(command)
    self.tactical:onOutgoing(command)
    self.rune_learning:outgoing(command)
    if self.skill_display and self.skill_display.magic then
      self.skill_display.magic:onOutgoing(command)
    end
    if self.insight_identity then self.insights:onOutgoing(command,self.spells and self.spells.items) end
    if self.skill_display and not self.skills_filter_sending and type(command)=="string"
        and command:lower():match("^%s*skills?%s*$") then self.skill_display:cancel() end
    -- A HUD-owned probe is not player movement or autoroller input. Keep its
    -- bookkeeping separate so it cannot steal an in-flight special exit.
    if self.roundtime_check and self.roundtime_check:onOutgoing(command)==true then return end
    if self.shopping and not (self.quick_actions and self.quick_actions.sending and command==self.quick_actions.own_command) then
      self.shopping:outgoing(command)
    end
    if self.quick_actions then self.quick_actions:onOutgoing(command) end
    if self.roller and self.roller.onOutgoing then self.roller:onOutgoing(command) end
    local canonical=MapperModel.direction(command); local generated=command==self.generated_command
    if generated then self.generated_command=nil end
    -- Preserve both the route and its pending mapper intent across a cast.
    if self.world_runtime and not generated and self.walker:onSpellCommand(command) then return end
    if not self.world_runtime or not self.automapper.isReadOnlyCommand(command) then
      if not generated then require("travel").cancel(self) end
      self.walker:onManualMovement(command,generated)
    end
    if self:mapperEnabled() then
      local sent=self.automapper:onOutgoing(command)
      if sent and self.world_runtime then
        -- A late send notification restores normal mapper ownership.
        -- Never use the fallback if its queue subsequently becomes ambiguous.
        self.walker.adapter.untrackedPassage=nil
        self.map_review:observe("sent")
      end
      if canonical then self:callSpecialTransition("cancel","direction") else self:callSpecialTransition("onOutgoing",command,self.automapper:currentRoom()) end
    else self:callSpecialTransition("cancel","disabled") end
  end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent(Events.mapper.disconnect,function()
    if type(self.large_map_view_id)=="table" then self:closeLargeMap() end
    self:onCharacterExit("disconnected")
    self:callSpecialTransition("cancel","disconnect"); self.automapper:onDisconnect(); self:refresh()
    if self.world_runtime then require("world_embed").schedule(self,true) end
  end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysWindowResizeEvent",function() self:applyResponsiveLayout() end)
  self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysUninstallPackage",function(_,packageName)
    if packageName~=(self.settings.package_name or "DragonsGateHUD") then return end
    self:restoreMainInputAlignment()
  end)
  local function aliasArgument(value) if type(value)=="table" then return value[2] end; return value or (type(_G.matches)=="table" and _G.matches[2]) end
  local commands={function() if self.updater then self.updater:check() end end,function() if self.updater then self.updater:update() end end,function() self:reload() end,function() if self.adapter.openSettings then self.adapter:openSettings() end end,function() if self.adapter.requestPurge then self.adapter:requestPurge() end end,function() return self:reportChatStatus() end,function(value) return self:walkTo(aliasArgument(value)) end,function() return self.walker:stop("requested") end,function() local room=self.automapper:currentRoom(); if not room then return nil,"current room is unavailable" end; return self.map:center(room) end}
  for i,pattern in ipairs(Events.aliases) do self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias(pattern,commands[i]) end
  for _,name in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall"}) do
    local action=name
    self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^(?i:"..action..")$",function()
      if action=="trainall" and coreTrainAll() then return true end
      local ok,err,reported=self:runQuickAction(action)
      if not ok and not reported and self.adapter.reportCommandError then self.adapter:reportCommandError(err) end
      return ok,err
    end)
  end
  for _,name in ipairs({"shoprenewstop","trainallstop"}) do
    local action=name
    self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^(?i:"..action..")$",function()
      if action=="trainallstop" and coreTrainAll() then
        local legacy=self.quick_actions and self.quick_actions.current
        if not legacy or legacy.name~="trainall" then return true end
      end
      if self.quick_actions then return self.quick_actions:cancel("Stopped by you.") end
      return true
    end)
  end
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^(?i:skill)\\s+(.+)$",function(value)
    local original=type(value)=="table" and value[1] or (type(_G.matches)=="table" and _G.matches[1])
    local ok,err=self:requestSkills(aliasArgument(value),original)
    if not ok and self.adapter.reportCommandError then pcall(self.adapter.reportCommandError,self.adapter,err) end
    return ok,err
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud mapstatus$",function() return self:reportMapStatus() end)
  if self.world_runtime then
    if self.settings.world_map then
      self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map (?:world|change)$",function() return self:worldPicker() end)
      self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map world (preview|use|keep|reset)$",function(value)
        return require("world_picker").action(self,aliasArgument(value))
      end)
    end
    if self.settings.world_map then
      self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map area (.+)$",function(value)
        local ok,err=self:browseMapArea(aliasArgument(value))
        if not ok and err and self.adapter.reportCommandError then self.adapter:reportCommandError(err) end
        return ok,err
      end)
      self.runtime.events[#self.runtime.events+1]=self.adapter:addEvent("sysMapAreaChanged",function(_,area)
        local mini=self.world_mini
        if mini and mini.ready and tonumber(area) then mini:send({op="area",area=tonumber(area)}) end
      end)
      self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map (native|embedded)$",function(value)
        self.native_map=aliasArgument(value)=="native"
        require("world_embed").schedule(self,true)
      end)
    end
    self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map large$",function() return self:mapToolbarAction("large") end)
    self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map close$",function() return self:closeLargeMap() end)
    self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map zoom (in|out)$",function(value)
      return self:zoomLargeMap(aliasArgument(value))
    end)
  end
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud chat clear$",function() return self:clearVisibleChat() end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud chat clear saved$",function() if self.adapter.reportCommandError then self.adapter:reportCommandError("This permanently deletes saved DGHUD chat logs. Run: dghud chat clear saved confirm") end; return nil,"confirmation required" end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud chat clear saved confirm$",function() return self:clearSavedChat(true) end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud practice close$",function()
    return self.view:hidePracticePanel()
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud insights(?: (combat|skills|hunting|alerts))?$",function(value)
    return self.view:showCharacterInsights(aliasArgument(value))
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud hunt(?: (on|off|reset|finish))?$",function(value)
    local action=aliasArgument(value)
    if not action or action=="" then return self.view:showCharacterInsights("hunting") end
    local ok,err=self.insights:controlHunt(action)
    if not ok then
      if self.adapter.reportCommandError then self.adapter:reportCommandError(err) end
      return false
    end
    if self.adapter.reportHunt then
      local state=self.insights.run.hunt.running and "ON" or "OFF"
      self.adapter:reportHunt((action=="reset" and "Hunt reset. " or action=="finish" and "Hunt saved. " or "").."Tracking is "..state..".")
    end
    if self.view.character_insights_visible then self.view:renderCharacterInsights() end
    return true
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud shop(?: (.*))?$",function(value)
    local args=tostring(aliasArgument(value) or ""):match("^%s*(.-)%s*$")
    local action,arg=args:match("^(%S*)%s*(.*)$")
    local ok,err
    if self.shopping then ok,err=self.shopping:command(action:lower(),arg) end
    if not ok then
      if self.adapter.reportCommandError then self.adapter:reportCommandError(err or "Enter the world first.") end
      return false
    end
    return self.view:showCharacterInsights("shopping")
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud layout$",function() return self:reportLayoutStatus() end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map debug$",function() return self:submitMapDiagnostic() end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map debug folder$",function() return self:exportMapDiagnostic(true) end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud map(?:per)?(?: (on|off|toggle|status))?$",function(value)
    local action=tostring(aliasArgument(value) or "toggle"):lower()
    if action=="status" then return self:mapperEnabled() end
    if action=="on" then return self:setMapperEnabled(true) end
    if action=="off" then return self:setMapperEnabled(false) end
    if action=="toggle" then return self:setMapperEnabled(not self:mapperEnabled()) end
    return nil,"usage: dghud map [on|off|toggle|status]"
  end)
  local cleanupAliases={
    {"^dghud map delete room (\\d+)$",function(value) return self:previewCleanup("previewRoom",aliasArgument(value)) end},
    {"^dghud map clear submap (\\d+)$",function(value) return self:previewCleanup("previewSubmap",aliasArgument(value)) end},
    {"^dghud map clear area (.+)$",function(value) return self:previewCleanup("previewArea",aliasArgument(value)) end},
    {"^dghud map clear current$",function()
      local data=self.adapter:getGMCP(); local info=data and data.Room and data.Room.Info
      local room=info and tonumber(info.num) or self.automapper:currentRoom()
      if not room then local err="current room is unavailable"; self:reportCleanup(err,true); return nil,err end
      return self:previewCleanup("previewCurrent",room)
    end},
    {"^dghud map clear all$",function() return self:clearAllMapsAction() end},
    {"^dghud map confirm (\\S+)$",function(value) return self:confirmCleanup(aliasArgument(value)) end},
    {"^dghud map cancel$",function() local ok,err=self.cleanup:cancel(); self.clear_all_armed_at=nil; if self.view and self.view.setMapClearPending then self.view:setMapClearPending(false) end; if not ok then self:reportCleanup(err,true); return nil,err end; self:reportCleanup("Cleanup preview cancelled.",false); return true end},
  }
  for _,entry in ipairs(cleanupAliases) do self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias(entry[1],entry[2]) end
  local transferAliases={
    {require("map_review").alias,function(value)
      if aliasArgument(value)=="insights" then return self.view:selectOptionsAction("map_insights") end
      local input=aliasArgument(value) or "review"
      local arg=input:match("^travel (.+)$")
      local text=arg and require("travel").action(self,arg) or self.world_runtime and self.map_review:command(input) or "Map review requires the current mapper."
      if self.view.updateMapInsights then self.view:updateMapInsights() end
      self:reportMapTransfer(text,false)
      return text
    end},
    {"^dghud trainers$",function() self.adapter:reportQuickAction(self.trainers:report()) end},
    {"^dghud map library$",function() self.view:showMapLibrary(); self.view:setMapLibraryMode("library"); return self.view.map_library_action_callback("browse") end},
    {"^dghud map folder$",function() local path=self.adapter:openMapTransferFolder(); self:reportMapTransfer("Map folder: "..tostring(path),false); return path end},
    {"^dghud map export ([\\w_-]+) ([\\w-]+)$",function(value) local first,second;if type(value)=="table" then first,second=value[2],value[3] elseif type(_G.matches)=="table" then first,second=_G.matches[2],_G.matches[3] end; return self:exportMapTransfer(first,second) end},
    {"^dghud map import ([\\w_-]+)$",function(value) return self:previewMapTransfer(aliasArgument(value)) end},
    {"^dghud map import area (.+) (keep|replace|skip)$",function(value) local area,choice;if type(value)=="table" then area,choice=value[2],value[3] elseif type(_G.matches)=="table" then area,choice=_G.matches[2],_G.matches[3] end; return self:setMapImportPolicy("area",area,choice) end},
    {"^dghud map import room (\\d+) (keep|replace|skip)$",function(value) local room,choice;if type(value)=="table" then room,choice=value[2],value[3] elseif type(_G.matches)=="table" then room,choice=_G.matches[2],_G.matches[3] end; return self:setMapImportPolicy("room",room,choice) end},
    {"^dghud map import confirm$",function() return self:confirmMapTransfer() end},
    {"^dghud map import cancel$",function() self.pending_map_import=nil; self:reportMapTransfer("Import preview cancelled.",false); return true end},
  }
  for _,entry in ipairs(transferAliases) do self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias(entry[1],entry[2]) end
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud colors(?: (.*))?$",function(value)
    local action=tostring(aliasArgument(value) or "toggle"):lower():match("^%s*(.-)%s*$"); local enabled,err
    local feature,featureAction=action:match("^(%a+)%s+(%a+)$")
    local validFeature=feature=="highlights"; for _,name in ipairs(colorFeatures) do if feature==name then validFeature=true; break end end
    local validFeatureAction=featureAction=="on" or featureAction=="off" or featureAction=="toggle" or featureAction=="status"
    if validFeature and validFeatureAction then
      local current=self.colorizer:status()[feature]
      if featureAction=="status" then enabled=current else enabled,err=self:setColorFeature(feature,featureAction=="on" or (featureAction=="toggle" and not current)) end
    elseif action=="on" then enabled,err=self:setColorizerEnabled(true)
    elseif action=="off" then enabled,err=self:setColorizerEnabled(false)
    elseif action=="toggle" or action=="" then enabled,err=self:setColorizerEnabled(not self.colorizer_enabled)
    elseif action=="status" then enabled=self.colorizer:status().enabled
    else return nil,"usage: dghud colors [on|off|toggle|status|room|exits|currency|races|classes|highlights|portal|attack|damage|danger|recovery|upkeep|spell|discovery|illumination|notice|world|skills]" end
    if enabled==nil then if self.adapter.reportCommandError then self.adapter:reportCommandError(err) end; return nil,err end
    if self.adapter.reportColorizerStatus then self.adapter:reportColorizerStatus(self.colorizer:status()) end; return enabled
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud help$",function()
    if not self.view or not self.view.showHelp then return nil,"help panel is unavailable" end
    return self.view:showHelp()
  end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud refresh$",function() return self:refreshCharacterData() end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^dghud text(?:\\s+(.*))?$",function(value) return self:setDisplayTextSize(aliasArgument(value) or "status") end)
  self.runtime.aliases[#self.runtime.aliases+1]=self.adapter:addAlias("^rr(?:\\s+(.*))?$",function(value)
    local command=aliasArgument(value) or "help"
    if command:lower():match("^build%f[%A]") then
      local handled,why=require("roll_builds").command(self,command)
      if handled~=nil then return handled,why end
    end
    return self.roller:command(command)
  end)
  self.runtime_registration_complete=true; self.started=true
  if self.world_runtime then require("world_embed").schedule(self) end
  local data=self.adapter:getGMCP(); if self:mapperEnabled() and data and data.Room and data.Room.Info then local mapped=self.automapper:onRoom(data.Room.Info); if mapped and tonumber(data.Room.Info.num) then self.managed_rooms[tonumber(data.Room.Info.num)]=true end end; self:refresh(); self:scheduleRoundtimeTick(); self:scheduleClockTick(); self:scheduleKeybindingRetry()
  self.runtime.triggers[#self.runtime.triggers+1]=self.adapter:addLineTrigger(function(line)
    if not self:mapperEnabled() then return end
    if self.world_runtime then
      if type(line)=="string" and (line:find("water",1,true) or line:find("swim",1,true)) then
        pcall(require("travel").mark,self,line)
      end
      local outcome,_,rejectedCommand,drops,fall=self:callAutomapper("onLine",line)
      if outcome=="fall" then
        require("travel").cancel(self)
        if self.walker and self.walker:active() then self.walker:onFall(fall,rejectedCommand) end
        for _,id in ipairs(drops or {}) do
          for _,view in pairs({self.world_mini,self.large_map_view_id}) do
            if type(view)=="table" and view.refreshDrop then pcall(view.refreshDrop,view,id) end
          end
        end
        return
      end
      if rejectedCommand then self.map_review:observe("failed",rejectedCommand) end
      if self.walker and self.walker.onLine then self.walker:onLine(line,outcome=="movement_limit",rejectedCommand) end
    else
      self:callSpecialTransition("onLine",line)
    end
  end)
  self.runtime.triggers[#self.runtime.triggers+1]=self.adapter:addLineTrigger(function(line)
    -- These consumers are independent. One optional tracker must never stop
    -- the autoroller from receiving the same game output.
    if line and tostring(line):gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>") then
      self.outgoing_session_confirmed=true
    end
    -- Anchor the real clock when TIME arrives, before quiet rows are
    -- skipped. A slow or interrupted batch must not shift a pickup time.
    if self.server_time:sync(line) and self.repairs:tick(true) then self:refresh() end
    if not self.character_entry_started then self.roster:menu(line)
    else self.sheets:line(line) end
    local saved,_,lesson=self.training_returns:onLine(line,self.insight_identity or self.character_entry_name)
    if lesson and lesson.skill and self.quick_actions then self.quick_actions:timedLesson(lesson) end
    if saved==false and self.adapter.reportQuickAction then self.adapter:reportQuickAction("Return times could not be saved. Check Options > Account Info.") end
    local quietRow=self.quiet_refresh and self.quiet_refresh.row==line
    local collectingInfo=self.collector and self.collector.active and self.collector.active.command=="info"
    pcall(self.posture.onLine,self.posture,line,not collectingInfo,quietRow)
    if quietRow then return end
    self:observeLanguage(line)
    if self.character_entry_started and self.equipped:onLine(line) then
      self.equipped.changedDuringRead=true
      self:refresh()
    end
    if self.trainers.pending then pcall(self.trainers.onLine,self.trainers,line) end
    local cue=require("combat_events").cue(line)
    if cue then self:setCombatCue(cue)
    elseif self.view and (self.view.combat_cue=="ADVANCE" or self.view.combat_cue=="RETREAT")
        and (line:match("^You advance%f[%A]") or line:match("^You retreat%f[%A]")) then self:setCombatCue(nil) end
    pcall(self.tactical.onLine,self.tactical,line)
    if self.insight_identity then pcall(self.insights.onLine,self.insights,line) end
    if self.quick_actions and self.quick_actions:busy() then pcall(self.quick_actions.onLine,self.quick_actions,line) end
    pcall(self.onShopLine,self,line)
    local checked,accepted,newRepair,repairOrder=pcall(self.repairs.onLine,self.repairs,line)
    if checked and accepted then
      if newRepair and self.insights and self.insight_identity then require("journal").repair(self.insights.run,repairOrder) end
      if self.quiet_refresh and newRepair then self.quiet_refresh:onEvent("inventory") end
      self:refresh()
    end
    local observed,changed=pcall(self.assign.observe,self.assign,line)
    if observed and changed and self.view.setAssignNotice then pcall(self.view.setAssignNotice,self.view,self.assign:notice()) end
    pcall(self.needs.onLine,self.needs,line,"output",not collectingInfo)
    if self.visibility then pcall(self.visibility.onLine,self.visibility,line,"output",not collectingInfo) end
    if self.assign:isAssign() then
      local state=self.roller.state
      if state.active then self.roller:stop("Assign selected. Spend your points manually.")
      elseif state.pending_stats or state.pending_pool or state.partial then self.roller:clearCapture() end
      return
    end
    local ok,err=pcall(self.roller.onLine,self.roller,line)
    if not ok then self:captureFailure("autoroller",err,{operation="line_capture"}) end
    if self.roundtime_check then pcall(self.roundtime_check.onLine,self.roundtime_check,line) end
  end)
  -- Let the mapper, combat insights and other game observers see the
  -- original row before chat can remove it from the main console.
  local chatStarted,chatErr=self:startChat(); if not chatStarted then error(chatErr,0) end
  if self.quiet_refresh then
    local quiet=self.quiet_refresh
    local trigger=self.adapter:addRefreshTrigger(function(line) quiet:hide(line) end)
    if not trigger then error("Could not install the refresh reader",0) end
    self.runtime.triggers[#self.runtime.triggers+1]=trigger
  end
  if self.adapter.inCharacterCreation and self.adapter:inCharacterCreation() then self:pauseForCreation() end
  if not self.creation_paused and self.adapter.isCharacterActive and self.adapter:isCharacterActive() then self:onCharacterEntry() end
  end)
  if not startupOk then pcall(function() self:shutdown() end); return nil,startupErr end
  self:startWorldMap()
  return true
end
function Main:restoreMainInputAlignment()
  self.input_alignment_suspended=true
  local restored,err=self:applyMainInputAlignment(false)
  if not restored and self.adapter.reportCommandError then
    pcall(self.adapter.reportCommandError,self.adapter,"Could not restore native input: "..tostring(err)..". Its original settings are retained for recovery.")
  end
  return restored,err
end
function Main:shutdown()
  Load.reset(self)
  if self.posture then self.posture:cancelSync() end
  if self.sheets then self.sheets:finish(false) end
  self:retryProfileData(true)
  self.native_mapper_prepared,self.deferred_restore,self.storageCheck=nil,nil,nil
  if self.map_review then self.map_review:observe("flush") end
  if self.quiet_refresh then self.quiet_refresh:reset(); self.quiet_refresh=nil end
  if self.rune_learning then self.rune_learning:reset(); self.rune_learning=nil end
  if self.shopping then
    if self.insight_handoff or self.update_handoff or self.insights.transferring then self.shopping:checkpoint()
    else self.shopping:close() end
    self.shopping=nil
  end
  self.runes_read_at=nil
  if self.insights then self.insights:stop() end
  self.insight_identity=nil
  self.alert_queue=nil
  if self.world_intro_timer then pcall(self.adapter.cancelTimer,self.adapter,self.world_intro_timer); self.world_intro_timer=nil end
  if self.world_use_timer then require("world_picker").cancel(self) end
  if self.world_widgets then require("world_picker").close(self) end
  if self.world_runtime then require("world_embed").close(self) end
  self:closeLargeMap()
  if self.world_restore_timer then
    self.adapter:cancelTimer(self.world_restore_timer)
    self.world_restore_timer=nil
  end
  local wealthDisplay=self.wealth_display; self.wealth_display=nil; if wealthDisplay then wealthDisplay:shutdown() end
  if self.quick_actions then self.quick_actions:shutdown(); self.quick_actions=nil end
  if self.rune_variables then self.rune_variables:clear(); self.rune_variables=nil end
  local skillDisplay=self.skill_display; self.skill_display=nil; if skillDisplay then skillDisplay:shutdown() end
  -- Restore the existing native input, including its stylesheet and utility
  -- controls, even during replacement. Never replace its history or draft.
  self:restoreMainInputAlignment()
  -- Package replacement does not alter Mudlet's native map.  Serializing and
  -- hashing that map here can take several seconds (or much longer for large
  -- maps), while the newly installed HUD is waiting to activate.  Defer the
  -- collection snapshot during this exact updater handoff; normal shutdowns,
  -- reloads, map switches, backups, imports, and exports still save it.
  local updateHandoff=self.update_handoff==true
  local preserveView=updateHandoff and self.update_preserve_view==true and self.view~=nil
  self.update_handoff=nil; self.update_preserve_view=nil
  if not updateHandoff and self.started and self.map_collections and not self.map_collection_unsafe then local ok,err=self:saveActiveMapCollection(); if not ok then self:captureFailure("map_collection",err,{operation="shutdown_save"}) end end
  if self.clock_timer then
    if type(self.adapter.stopClockTimer)=="function" then self.adapter:stopClockTimer(self.clock_timer) else self.adapter:cancelTimer(self.clock_timer) end
    self.clock_timer=nil
  end
  if self.roundtime_timer then self.adapter:cancelTimer(self.roundtime_timer); self.roundtime_timer=nil end
  if self.keybinding_retry_timer then self.adapter:cancelTimer(self.keybinding_retry_timer); self.keybinding_retry_timer=nil end
  if self.roundtime_check then
    self.roundtime_check_suspended=self:roundtimeHandoff().delay_check_suspended
    self.roundtime_check:shutdown(); self.roundtime_check=nil
  end
  local chat=self.chat; self.chat=nil; if chat then chat:shutdown() end
  local colorizer=self.colorizer; self.colorizer=nil; if colorizer then colorizer:shutdown() end
  local roller=self.roller; self.roller=nil; if roller then roller:shutdown() end
  local alerts=self.roller_alerts; self.roller_alerts=nil; if alerts then alerts:shutdown() end
  local keybindings=self.keybindings; self.keybindings=nil
  if keybindings then
    local stopped,stopErrors=keybindings:stop()
    self.keybinding_retired_ids=keybindings.retiredIds
    if not stopped then self:captureFailure("keybindings",stopErrors,{operation="shutdown"}) end
  end
  if self.collector then self.collector:shutdown(); self.collector=nil end
  require("travel").cancel(self)
  if self.walker then self.walker:shutdown(); self.walker=nil end; self.generated_command=nil; self:removeMapClickHook()
  if self.special_transition then self:callSpecialTransition("shutdown"); self.special_transition=nil end
  self.cleanup=nil
  if self.automapper then self.automapper:shutdown(); self.automapper=nil end; self.map=nil; self.map_collections=nil
  for _,id in ipairs(self.runtime.events) do self.adapter:killEvent(id) end; for _,id in ipairs(self.runtime.aliases) do self.adapter:killAlias(id) end; for _,id in ipairs(self.runtime.triggers or {}) do self.adapter:killTrigger(id) end
  self.runtime={events={},aliases={},triggers={}}; if self.view and not preserveView then self.view:delete() end; self.view=nil
  if self.original_borders and not preserveView then self.adapter:setBorders(self.original_borders[1],self.original_borders[2],self.original_borders[3],self.original_borders[4]) end; self.original_borders=nil
  if not updateHandoff and self:mainConsoleAutoWrapEnabled() and self.original_main_console_wrap and self.adapter.setMainConsoleWrap then pcall(self.adapter.setMainConsoleWrap,self.adapter,self.original_main_console_wrap) end
  self.character_entry_started=false; self.character_entry_name=nil; self.original_main_console_wrap=nil; self.main_console_wrap_columns=nil; self.runtime_registration_complete=false; self.view_adopted=nil; self.started=false; return true
end
function Main:reload()
  if self.insights then self.insight_handoff=self.insights:handoff() end
  self:shutdown()
  return self:start()
end
function Main:healthCheck()
  local mapCaptureReady=self.world_runtime or self.special_transition
  local chatEnabled=not (self.settings.chat and self.settings.chat.enabled==false)
  if chatEnabled and not (self.settings.chat and self.settings.chat.capture_outgoing==false)
    and self.chat and (type(self.chat.outgoingEvent)~="number" or self.chat.outgoingEvent<1 or self.chat.outgoingEvent~=math.floor(self.chat.outgoingEvent)) then
    return nil,"Outgoing chat observer is unavailable"
  end
  local function validRegistrations(items) if type(items)~="table" or #items<1 then return false end; for _,id in ipairs(items) do if id==nil or id==false then return false end end; return true end
  if not self.started or not self.runtime_registration_complete or not self.view or not self.view.root or not self.collector or not self.collector.started or not self.colorizer or not self.colorizer.started or not self.colorizer.trigger or not self.roller or not self.automapper or not mapCaptureReady or not self.map_transfer or (chatEnabled and (not self.chat or not self.chat.started or not self.chat.trigger)) or not validRegistrations(self.runtime.events) or not validRegistrations(self.runtime.aliases) or not validRegistrations(self.runtime.triggers) then return nil,"HUD is not healthy" end
  local validator=self.view and self.view.validateReusable
  if type(validator)~="function" then return nil,"HUD view validation is unavailable" end
  local checked,reusable,why=pcall(validator,self.view,self.settings); if not checked or not reusable then return nil,(not checked and reusable) or why or "HUD view is not healthy" end
  -- start() has already rendered the complete HUD.  The updater needs a
  -- side-effect-free readiness gate here, not a second layout and repaint.
  return true
end
return Main
