local Main=require("main")
local MudletAdapter=require("mudlet_adapter")
local MapAdapter=require("map_adapter")
local MapperModel=require("mapper_model")
local Events=require("events")
local Settings=require("settings")
local function fake()
  local f={next=0,killed={},deleted=0,borders={10,20,30,40},set_borders={},callbacks={},layouts={},triggers={},timers={},timer_delays={},timer_cancels={},events={},aliases={}}
  function f:getBorders() return self.borders[1],self.borders[2],self.borders[3],self.borders[4] end
  function f:setBorders(a,b,c,d) self.set_borders={a,b,c,d} end
  function f:getWindowSize() return self.width or 1920,self.height or 1080 end
  function f:baseUIStatus() return MudletAdapter.baseUIStatus(self,{BaseUI=self.baseUI}) end
  function f:setBaseUIVisible(enabled)
    if self.failBaseUI then return nil,self.failBaseUI end
    return MudletAdapter.setBaseUIVisible(self,enabled,{BaseUI=self.baseUI})
  end
  function f:getMainConsoleWrap() return self.main_wrap_columns or self.profile_main_wrap or 100 end
  function f:mainConsoleWrapColumns(pixelWidth,allowance)
    self.main_wrap_measurements=self.main_wrap_measurements or {}; self.main_wrap_measurements[#self.main_wrap_measurements+1]={pixelWidth,allowance}
    return math.max(1,math.floor((pixelWidth-(allowance or 0))/10))
  end
  function f:setMainConsoleWrap(columns) if self.main_wrap_columns~=columns then self.main_wrap_columns=columns; self.main_wrap_sets=(self.main_wrap_sets or 0)+1 end; return columns end
  function f:setMainInputAlignment(enabled,layout,api,retainBaseline)
    if self.failInputAlignment then return nil,self.failInputAlignment end
    self.retainedInputBaseline=retainBaseline==true
    self.inputAligned=enabled
    if enabled then self.inputLeft=layout.console_left end
    return true
  end
  function f:createView(settings) f.viewCreates=(f.viewCreates or 0)+1; local view={root={},view_contract=settings and settings.view_contract,view_settings_contract=settings and settings.view_settings_contract,
    validateReusable=function(self,candidateSettings) return self.view_contract==candidateSettings.view_contract and self.view_settings_contract==candidateSettings.view_settings_contract end,
    update=function(self,state) self.state=state; f.viewUpdates=(f.viewUpdates or 0)+1 end,
    updateClock=function(self,clock) self.state.clock=clock; f.clockUpdates=(f.clockUpdates or 0)+1 end,
    applyLayout=function(self,layout) f.layouts[#f.layouts+1]=layout end,
    renderChat=function(self,entries,categories,filter) f.chatRenders=(f.chatRenders or 0)+1; f.renderedChat={entries=entries,categories=categories,filter=filter} end,
    chatDisplayMatches=function(self,entries,categories,filter)
      local shown=f.renderedChat
      if not shown or shown.filter~=filter or #shown.entries~=#entries or #shown.categories~=#categories then return false end
      for index,category in ipairs(categories) do if shown.categories[index]~=category then return false end end
      for index,entry in ipairs(entries) do
        for _,field in ipairs({"schema","timestamp","character","category","speaker","target","language","message","line","source"}) do
          if shown.entries[index][field]~=entry[field] then return false end
        end
      end
      return f.chatDisplayUnhealthy~=true
    end,
    setChatFilterCallback=function(self,callback) f.chatFilterCallback=callback end,
    setChatOrderCallback=function(self,callback) f.chatOrderCallback=callback end,
    setColorToggleCallback=function(self,callback) f.colorToggleCallback=callback end,
    setColorOptionsCallback=function(self,callback) f.colorOptionsCallback=callback end,
    setColorStyleCallback=function(self,callback) f.colorStyleCallback=callback end,
    setCustomHighlightCallbacks=function(self,save,delete) f.customHighlightSave=save; f.customHighlightDelete=delete end,
    setColorStyles=function(self,config) f.viewColorStyles=config end,
    setColorOptions=function(self,options) f.viewColorOptions=options; f.viewColorEnabled=options.enabled end,
    setColorEnabled=function(self,enabled) f.viewColorEnabled=enabled end,
    setOptionsActionCallback=function(self,callback) f.optionsActionCallback=callback end,
    setBaseUIStatusCallback=function(self,callback) f.baseUIStatusCallback=callback end,
    setBaseUIVisible=function(self,visible) f.viewBaseUIVisible=visible end,
    setMainInputAligned=function(self,enabled,reason) f.viewInputAligned=enabled; f.viewInputPauseReason=reason end,
    setMainSkillsEnabled=function(self,enabled) f.viewMainSkills=enabled end,
    setSkillSortPreferences=function(self,config) f.viewSkillSettings=Settings.merge({},config); f.skillSortUpdates=(f.skillSortUpdates or 0)+1 end,
    setChatAllSources=function(self,sources) f.viewChatAllSources=sources; return true end,
    setChatVisible=function(self,visible) self.chat_visible=visible; f.viewChatVisible=visible; f.chatVisibilitySets=(f.chatVisibilitySets or 0)+1; return visible end,
    setChatSize=function(self,mode,pixels) self.chat_size_mode=mode; self.chat_height_pixels=pixels; f.viewChatSize={mode=mode,pixels=pixels}; return true end,
    setFeedbackCallback=function(self,callback) f.feedbackCallback=callback end,
    setMapLibraryActionCallback=function(self,callback) self.map_library_action_callback=callback; f.mapLibraryActionCallback=callback end,
    showMapLibrary=function(self) f.mapLibraryShown=true; return true end,
    setMapLibraryMode=function(self,mode) f.mapLibraryMode=mode; return true end,
    setMapLibraryCatalog=function(self,entries,status) f.mapLibraryCatalog=entries; f.mapLibraryCatalogStatus=status; return true end,
    setMapLibraryImportPending=function(self,pending) self.map_library_import_pending=pending==true; return true end,
    setRollerSettingsCallback=function(self,callback) f.rollerSettingsCallback=callback end,
    setRollerAlertActionCallback=function(self,callback) f.rollerAlertAction=callback end,
    showRollerResultAlert=function(self,event) f.rollerResult=event; f.resultShows=(f.resultShows or 0)+1 end,
    hideRollerResultAlert=function(self) f.rollerResult=nil end,
    setRollerSession=function(self,summary) f.rollerSession=require("settings").merge({},summary); f.rollerSessionUpdates=(f.rollerSessionUpdates or 0)+1; return true end,
    setMapCenterCallback=function(self,callback) f.mapCenterCallback=callback end,
    setMapZoomCallback=function(self,callback) f.mapZoomCallback=callback; f.mapZoomCallbackSets=(f.mapZoomCallbackSets or 0)+1 end,
    setMapClearAllCallback=function(self,callback) f.mapClearAllCallback=callback end,
    setMapClearPending=function(self,pending) f.mapClearPending=pending end,
    centerMap=function(self,roomID) f.centeredRooms=f.centeredRooms or {}; f.centeredRooms[#f.centeredRooms+1]=roomID; return true end,
    delete=function() f.deleted=f.deleted+1 end,
  }; view.map_library_actions={browse={clickCallback=function() return view.map_library_action_callback("browse") end}}; return view end
  function f:adoptView(view,settings) self.viewAdoptions=(self.viewAdoptions or 0)+1; view.adoptedSettings=settings; return view end
  function f:addEvent(name,fn)
    self.next=self.next+1; local id=self.next
    self.events[id]=name; self.eventFns=self.eventFns or {}; self.eventFns[id]=fn
    self.eventOrder=self.eventOrder or {}; self.eventOrder[#self.eventOrder+1]=id
    self.callbacks[name]=function(...)
      local handlers={}; for _,owned in ipairs(self.eventOrder) do if self.events[owned]==name then handlers[#handlers+1]=self.eventFns[owned] end end
      for _,callback in ipairs(handlers) do callback(...) end
    end
    return id
  end
  function f:emit(name,...)
    if self.callbacks[name] then self.callbacks[name](...) end
  end
  function f:addAlias(pattern,fn) self.next=self.next+1; local id="alias-"..self.next; self.aliases[id]={pattern=pattern,fn=fn}; return id end
  function f:killEvent(id) self.killed[id]=true; self.events[id]=nil; self.eventFns[id]=nil end
  function f:killAlias(id) self.killed[id]=true; self.aliases[id]=nil end
  function f:getGMCP() return self.gmcp or {Char={Vitals={hp=1,hp_max=1}}} end
  function f:isCharacterActive() return self.character_active==true end
  function f:consumeUpdateReinstall() local pending=self.update_reinstall==true; self.update_reinstall=false; return pending end
  function f:addLineTrigger(fn)
    self.lineTriggerCalls=(self.lineTriggerCalls or 0)+1
    if self.failChatTrigger and self.lineTriggerCalls==2 then error("chat trigger registration failed") end
    self.next=self.next+1; local id="trigger-"..self.next; self.triggers[id]=fn; return id
  end
  function f:addColorizerTrigger(fn)
    self.next=self.next+1; local id="trigger-"..self.next; self.triggers[id]=fn; self.colorizerTrigger=id; return id
  end
  function f:applyLineColors(segments) self.coloredSegments=segments; return true end
  function f:addSkillDisplayTrigger(fn)
    self.next=self.next+1; local id="skill-trigger-"..self.next
    self.triggers[id]=fn; return id
  end
  function f:addWealthDisplayTrigger(fn)
    if self.failWealthTrigger then return nil,"synthetic wealth trigger failure" end
    self.next=self.next+1; local id="wealth-trigger-"..self.next
    self.triggers[id]=fn; self.wealthTrigger=id; return id
  end
  function f:replaceWealthOutput(rows)
    self.wealthBatches=self.wealthBatches or {}; self.wealthBatches[#self.wealthBatches+1]=rows; return true
  end
  function f:replaceSkillOutput(rows) self.replacedSkills=rows; return true end
  function f:reportColorizerStatus(enabled) self.reportedColorizer=enabled; return true end
  function f:saveColorSettings(config)
    if self.failColorSave then return nil,"disk full" end
    self.savedColorSettings=require("settings").merge({},config); return true
  end
  function f:killTrigger(id) self.killed[id]=true; self.triggers[id]=nil end
  function f:epoch() return self.epochValue or 100 end
  function f:localTime() return self.localTimeValue or "12:41:06 AM" end
  function f:startClockTimer(fn) self.next=self.next+1; local id="clock-"..self.next; self.clockTimers=self.clockTimers or {}; self.clockTimers[id]=fn; return id end
  function f:stopClockTimer(id) self.clockTimerStopped=id; self.clockTimers[id]=nil; return true end
  function f:cleanupClock() return self.cleanupTime or 1000 end
  function f:cleanupToken() self.cleanupTokenCalls=(self.cleanupTokenCalls or 0)+1; return self.cleanupTokenValue or "ABC123" end
  function f:reportMapCleanup(message,isError)
    self.cleanupReports=self.cleanupReports or {}; self.cleanupReports[#self.cleanupReports+1]={message=tostring(message),error=isError==true}; return true
  end
  function f:submitFeedback(payload,done) self.submittedFeedback=payload; done({report_id="DG-MAP"}); return true end
  function f:fetchMapCatalog(done) done({schema=2,maps={}}); return true end
  function f:refreshMap() self.mapRefreshes=(self.mapRefreshes or 0)+1; if self.refreshMapError then return nil,self.refreshMapError end; return true end
  function f:timestamp() return self.timestampValue or "2026-08-31T13:00:00-04:00" end
  function f:reportChatErrorOnce() self.chatErrors=(self.chatErrors or 0)+1 end
  function f:reportCommandError(message) self.commandErrors=self.commandErrors or {}; self.commandErrors[#self.commandErrors+1]=message; return true end
  function f:createChatStorage(visibleLimit)
    f.chatVisibleLimit=visibleLimit
    f.chatEntries=f.chatEntries or {}; local storage={entries=f.chatEntries}
    function storage:characterKey() return "profile" end
    function storage:loadRecent()
      f.loadRecentCalls=(f.loadRecentCalls or 0)+1
      local key="profile"; f.loadedCharacterKeys=f.loadedCharacterKeys or {}; f.loadedCharacterKeys[#f.loadedCharacterKeys+1]=key
      if f.chatEntriesByKey then return f.chatEntriesByKey[key] or {} end
      return self.entries
    end
    function storage:append(entry) f.chatStorageAppends=(f.chatStorageAppends or 0)+1; self.entries[#self.entries+1]=entry; return true end
    function storage:close() if f.onStorageClose then f.onStorageClose() end; return true end
    return storage
  end
  function f:schedule(delay,fn)
    if self.failSchedule=="return" then return nil,"special schedule failed" end
    if self.failSchedule=="throw" then error("special schedule exploded") end
    self.next=self.next+1; local id="timer-"..self.next; self.timers[id]=fn; self.timer_delays[id]=delay; return id
  end
  function f:cancelTimer(id)
    self.timer_cancels[id]=(self.timer_cancels[id] or 0)+1
    self.timers[id]=nil
    if self.failCancel then error("special cancellation exploded") end
    return true
  end
  function f:fireTimer() local id,fn=next(self.timers); if id then self.timers[id]=nil; fn() end end
  function f:sendCommand(command) self.sent=command; self.sentCommands=self.sentCommands or {}; self.sentCommands[#self.sentCommands+1]=command; return true end
  function f:saveRollerSettings(config) self.savedRollerSettings=config; return true end
  function f:saveMapperSettings(config) self.savedMapperSettings={enabled=config.enabled}; return true end
  function f:saveDisplaySettings(config) if self.failDisplaySettingsSave then return nil,self.failDisplaySettingsSave end; self.savedDisplaySettings=Settings.merge({},config); return true end
  function f:saveChatSettings(config)
    self.chatSettingsSaves=(self.chatSettingsSaves or 0)+1
    if self.onChatSettingsSave then self.onChatSettingsSave(config) end
    if self.failChatSettingsSave then return nil,self.failChatSettingsSave end
    self.savedChatSettings=Settings.merge({},config)
    return true
  end
  function f:reportCharacterRefresh() self.characterRefreshReports=(self.characterRefreshReports or 0)+1; return true end
  function f:reportDisplayTextScale(name) self.displayTextReport=name; return true end
  function f:reportLayoutStatus(status) self.layoutReport=status; return status end
  function f:count(tableValue) local n=0; for _ in pairs(tableValue) do n=n+1 end; return n end
  function f:createMapAdapter()
    local map={rooms={},areas={},areaNames={},stubs={},links={},special={},current=nil,shutdowns=0,api={}}
    function map.api.getAreaTable() local result={}; for name,id in pairs(map.areaNames) do result[name]=id end; return result end
    function map:migrateLegacyRoomNames() f.mapLabelMigrations=(f.mapLabelMigrations or 0)+1; return 0,false end
    function map:ensureRoom(room,coordinates,partition)
      local record=self.rooms[room.id]
      if record then record.room=room else self.rooms[room.id]={room=room,coordinates=coordinates,partition=partition or room.area_key,game_area=room.area_key,owned=true} end
      return true
    end
    function map:ensureStub() return true end
    function map:connect(from,to,direction,reverse) self.links[#self.links+1]={from=from,to=to,direction=direction,reverse=reverse}; return true end
    function map:connectSpecial(from,to,command)
      if f.failSpecialMap=="return" then return nil,"special mapping failed" end
      if f.failSpecialMap=="throw" then error("special mapping exploded") end
      self.special[#self.special+1]={from=from,to=to,command=command}; return true
    end
    function map:setCurrent(id) self.current=id; return self:center(id) end
    function map:center(id) self.centered=id; f.mapCenterCalls=(f.mapCenterCalls or 0)+1; return true end
    function map:zoom(id,action,step,minimum,maximum)
      f.mapZoomCalls=f.mapZoomCalls or {}; f.mapZoomCalls[#f.mapZoomCalls+1]={id,action,step,minimum,maximum}
      if f.zoomError then return nil,f.zoomError end
      return f.zoomResult or 17.5
    end
    function map:coordinates(id) local item=self.rooms[id]; return item and item.coordinates end
    function map:roomRecord(id)
      local record=self.rooms[id]
      if not record then return {exists=false,owned=false,placement_needed=true} end
      return {exists=true,owned=record.owned,coordinates=record.coordinates,partition=record.partition,game_area=record.game_area,area=record.area}
    end
    function map:areaRecord(id) local area=self.areas[id]; if not area then return {id=id,exists=false,owned=false} end; return {id=id,exists=true,owned=area.owned} end
    function map:roomsInArea(id) local result={}; for roomID,record in pairs(self.rooms) do if record.area==id then result[#result+1]=roomID end end; table.sort(result); return result end
    function map:inboundSources() return {} end
    function map:deleteOwnedRoom(id) local record=self.rooms[id]; if not record or not record.owned then return nil,"room is not owned" end; self.rooms[id]=nil; return true end
    function map:deleteEmptyOwnedArea(id) if #self:roomsInArea(id)>0 then return nil,"area is not empty" end; if not self.areas[id] or not self.areas[id].owned then return nil,"area is not owned" end; self.areas[id]=nil; return true end
    function map:invalidateDeleted(ids,areaID) self.invalidated={ids=ids,area_id=areaID}; return true end
    function map:effectivePartition(id) local record=self.rooms[id]; return record and record.partition end
    function map:roomsAt() return {} end
    function map:isOwned(id) return self.rooms[id]~=nil end
    function map:route(fromID,toID)
      if f.routeError then return nil,f.routeError end
      return f.route or {rooms={fromID,toID},commands={"n"}}
    end
    function map:validateRouteStep(from,to,command)
      local direction=MapperModel.direction(command)
      if direction then
        for _,link in ipairs(self.links) do
          if link.from==from and link.to==to and link.direction==direction then return true,direction end
        end
        local route=f.route
        if type(route)=="table" then
          for index,routeCommand in ipairs(route.commands or {}) do
            if route.rooms[index]==from and route.rooms[index+1]==to and MapperModel.direction(routeCommand)==direction then return true,direction end
          end
        end
        return nil,"standard exit is not persisted from "..from.." to "..to
      end
      for _,exit in ipairs(self.special) do
        if exit.from==from and exit.to==to and exit.command==tostring(command):match("^%s*(.-)%s*$") and self:isOwned(from) and self:isOwned(to) then return true,exit.command end
      end
      return nil,"special exit is not confirmed from "..from.." to "..to
    end
    self.createdMaps=(self.createdMaps or 0)+1; self.map=map; return map
  end
  function f:suppressDefaultMapInfo() self.mapInfoSuppressions=(self.mapInfoSuppressions or 0)+1; return true end
  function f:reportMapperStatus(kind,message) self.mapperStatuses=self.mapperStatuses or {}; self.mapperStatuses[#self.mapperStatuses+1]={kind,message} end
  return f
end

test("runtime synchronizes game time ticks header clock and removes its owned timer",function()
  local f=fake(); local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false},time={speed=2,sunrise_hour=6,sunset_hour=20},theme={background="#000",panel="#111",border="#222",text="#fff",muted="#888",accent="#da5",jade="#7b8",hp="#b54",fatigue="#8a4",gold="#db4",silver="#ccc"}})
  assert(hud:start()); hud.collector.snapshot.time={hour=19,minute=59,day=4,month=8,year=362}; hud:onClockSync(hud.collector.snapshot.time)
  eq(f.createView and hud.last_state.clock.real_time,"12:41:06 AM"); eq(hud.last_state.clock.game_time,"7:59 PM"); eq(hud.last_state.clock.period,"Day")
  local fullUpdates=f.viewUpdates; f.epochValue=130; local timer=hud.clock_timer; assert(timer and f.clockTimers[timer]); f.clockTimers[timer](); eq(hud.last_state.clock.game_time,"8:00 PM"); eq(hud.last_state.clock.period,"Night")
  eq(f.clockUpdates,2); eq(f.viewUpdates,fullUpdates)
  hud:shutdown(); eq(f.clockTimers[timer],nil); eq(f.clockTimerStopped,timer)
end)

test("startup consults the bounded owned-room label migration gate",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); eq(f.mapLabelMigrations,1)
end)
test("startup suppresses only Mudlet's duplicate default map information",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); eq(f.mapInfoSuppressions,1)
end)
test("first map collection startup defers the native map snapshot",function()
  local f=fake(); local snapshots=0
  function f:loadMapCollectionIndex() return nil,"map collection index was not found" end
  function f:saveMapCollectionIndex(state) self.savedCollectionState=state; return true end
  function f:saveMapCollection()
    snapshots=snapshots+1
    return {path="/profile/DGHUDData/map-collections/map.dat",sha256=string.rep("a",64),room_count=809,bytes=485101}
  end
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(snapshots,0); assert(f.savedCollectionState); eq(f.savedCollectionState.collections[1].snapshot,nil)
  assert(hud:saveActiveMapCollection()); eq(snapshots,1)
  hud.update_handoff=true; assert(hud:shutdown()); eq(snapshots,1)
end)
test("a damaged map index leaves the rest of the HUD working and never rewrites the map",function()
  local f=fake()
  local writes=0
  function f:loadMapCollectionIndex() return nil,"damaged index" end
  function f:saveMapCollection() writes=writes+1 end
  function f:saveMapCollectionIndex() writes=writes+1 end
  local hud=Main.new(f,{layout={},world_map=true})
  assert(hud:start())
  eq(hud.started,true)
  eq(hud.map_collection_unsafe,true)
  eq(hud:mapperEnabled(),false)
  eq(hud:canChangeMap(),nil)
  assert(hud:shutdown())
  eq(writes,0)
end)

test("World Map recovery refuses a foreign native map and a damaged saved copy",function()
  local f=fake()
  local loads,checks,writes=0,0,0
  local active={id="world-1",source={kind="library",publisher="DGHUD",slug="dghud-world-map"},
    snapshot={room_count=150}}
  local hud=Main.new(f,{layout={},world_map=true})
  hud.world_runtime=true
  hud.map_collections={active=function() return active end}
  function f:mapCollectionMarker() return "foreign" end
  function f:checkRoomCount(n) return n==self.count end
  function f:verifyCollection() checks=checks+1; return nil,"bad checksum" end
  function f:loadMapCollection() loads=loads+1 end
  function f:saveMapCollection() writes=writes+1 end
  f.count=7
  eq(hud:restoreActiveChart(),nil)
  eq(hud:saveActiveMapCollection(),nil)
  eq(checks,0)
  f.count=0
  local value,why=hud:restoreActiveChart()
  eq(value,nil); eq(why,"bad checksum")
  eq(checks,1); eq(loads,0); eq(writes,0)
end)

test("native snapshot failures leave the full map, previous backup and selection together",function()
  local oldIO,oldOS,oldFS,oldGet,oldSave=io,os,lfs,getRooms,saveMap
  local ok,err=pcall(function()
    local files,rooms,mode={}, {[10]="Personal",[20]="DGHUD"}, "ok"
    local f=MudletAdapter.new()
    function f:loadMapCollectionIndex() return nil,"map collection index was not found" end
    function f:saveMapCollectionIndex(value)
      if mode=="index" then return nil,"disk full" end
      self.index=value; return true
    end
    function f:mapCollectionPath(id) return id..".dat" end
    function f:clearCurrentMap() error("unexpected clear") end
    function f:loadMapCollection() error("unexpected load") end
    local hud=Main.new(f,{layout={}})
    assert(hud:initializeMapCollections())
    local id=hud.map_collections:active().id
    local path=f:mapCollectionPath(id)
    getRooms=function()
      if mode=="missing" then return nil,"unavailable" end
      if mode=="bad id" then return {[0]="invalid"} end
      return rooms
    end
    saveMap=function(name)
      if mode=="write" then return false end
      files[name]="complete native snapshot "..mode
      if mode=="changed" then rooms[30]="New room" end
      return true
    end
    lfs={attributes=function(name,key)
      if files[name] then return key=="size" and #files[name] or "file" end
    end}
    os={time=oldOS.time,date=oldOS.date,remove=function(name) files[name]=nil; return true end,
      rename=function(a,b)
        if not files[a] then return nil end
        files[b],files[a]=files[a],nil
        if mode=="corrupt" and a==path..".tmp" then files[b]="X"..files[b]:sub(2) end
        return true
      end}
    io={open=function(name)
      assert(files[name])
      return {read=function() return files[name] end,close=function() return true end}
    end}
    local first=assert(hud:saveActiveMapCollection(true))
    eq(first.snapshot.room_count,2)
    local prior,index=files[path],f.index
    for _,failure in ipairs({"missing","bad id","write","corrupt","changed","index"}) do
      mode=failure; rooms[30]=nil
      local result,why=hud:newPersonalMap()
      eq(result,nil); assert(why:find("Map switch stopped",1,true),why)
      eq(files[path],prior); eq(files[path..".bak"],nil); eq(files[path..".tmp"],nil)
      eq(f.index,index); eq(hud.map_collections:active().id,id)
      eq(hud.map_collections:active().snapshot.sha256,first.snapshot.sha256)
      eq(#hud:listMapCollections(),1); assert(not hud.map_collection_unsafe)
    end
    mode="latest"; rooms[30]="Third"
    local saved=assert(hud:saveActiveMapCollection(true))
    eq(saved.snapshot.room_count,3); assert(saved.snapshot.sha256~=first.snapshot.sha256)
    eq(files[path..".bak"],nil)
  end)
  io,os,lfs,getRooms,saveMap=oldIO,oldOS,oldFS,oldGet,oldSave
  assert(ok,err)
end)

test("a walking profile cannot replace its existing map",function()
  local hud=Main.new(fake(),{layout={},world_map=true})
  hud.map_collections={}
  hud.walker={active=function() return true end}
  eq(hud:newPersonalMap(),nil)
  hud.walker=nil
  hud.automapper={pending={from=10}}
  eq(hud:newPersonalMap(),nil)
end)

test("Mudlet adapter suppresses the Short and Full default map information",function()
  local disabled={}; local updates=0
  local adapter=MudletAdapter.new(); eq(adapter:suppressDefaultMapInfo({
    disableMapInfo=function(name) disabled[#disabled+1]=name end,
    updateMap=function() updates=updates+1 end,
  }),true)
  eq(disabled[1],"Short"); eq(disabled[2],"Full"); eq(#disabled,2); eq(updates,1)
end)
test("Mudlet starter UI adapter changes only its own reversible dock",function()
  local adapter=MudletAdapter.new()
  local base={settings={}}
  local hideCalls,showCalls=0,0
  function base.hide() hideCalls=hideCalls+1; base.settings.hidden=true end
  function base.standAside(_,name) eq(name,"DragonsGateHUD"); hideCalls=hideCalls+1; base.settings.standingAside=name end
  function base.show() showCalls=showCalls+1; base.settings.hidden=false; base.settings.standingAside=nil end
  local api={BaseUI=base}
  local status=adapter:baseUIStatus(api); eq(status.available,true); eq(status.fresh,true); eq(status.visible,true)
  assert(adapter:setBaseUIVisible(false,api)); eq(hideCalls,1); eq(base.settings.standingAside,"DragonsGateHUD"); eq(base.settings.hidden,nil)
  status=adapter:baseUIStatus(api); eq(status.fresh,false); eq(status.visible,false)
  assert(adapter:setBaseUIVisible(true,api)); eq(showCalls,1); eq(base.settings.hidden,false); eq(adapter:baseUIStatus(api).visible,true)
  eq(adapter:setBaseUIVisible("off",api),nil)
  local result,err=adapter:setBaseUIVisible(true,{}); eq(result,nil); assert(err:find("not installed",1,true))
  base.show=function() error("failed to show") end
  result,err=adapter:setBaseUIVisible(true,api); eq(result,nil); assert(err:find("failed to show",1,true))
end)
test("HUD hides a fresh Mudlet starter UI but preserves an explicit choice",function()
  local f=fake(); local base={settings={}}
  function base.hide() base.settings.hidden=true; f.baseHideCalls=(f.baseHideCalls or 0)+1 end
  function base.standAside(_,name) base.settings.standingAside=name; f.baseHideCalls=(f.baseHideCalls or 0)+1 end
  function base.show() base.settings.hidden=false; base.settings.standingAside=nil; f.baseShowCalls=(f.baseShowCalls or 0)+1 end
  f.baseUI=base
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(f.baseHideCalls,1); eq(base.settings.standingAside,"DragonsGateHUD"); eq(f.viewBaseUIVisible,false)
  eq(f.optionsActionCallback("base_ui_toggle"),true); eq(f.baseShowCalls,1); eq(f.viewBaseUIVisible,true)
  assert(hud:reload()); eq(f.baseHideCalls,1); eq(f.viewBaseUIVisible,true)
  assert(hud:shutdown()); local cold=Main.new(f,{layout={}}); assert(cold:start()); eq(f.baseHideCalls,1); eq(f.viewBaseUIVisible,true)
  eq(f.optionsActionCallback("base_ui_toggle"),false); eq(f.baseHideCalls,2); eq(f.viewBaseUIVisible,false)
  eq(f.baseUIStatusCallback().visible,false)
  cold:shutdown()
end)
test("late starter UI install is hidden, but an absent package is left alone",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(f.viewBaseUIVisible,false)
  local value,err=f.optionsActionCallback("base_ui_toggle"); eq(value,nil); assert(err:find("not installed",1,true))
  local base={settings={}}; function base.hide() base.settings.hidden=true; f.lateHideCalls=(f.lateHideCalls or 0)+1 end
  function base.standAside(_,name) base.settings.standingAside=name; f.lateHideCalls=(f.lateHideCalls or 0)+1 end
  function base.show() base.settings.hidden=false end
  f.baseUI=base
  f.callbacks.sysInstallPackage("sysInstallPackage","unrelated"); eq(f.lateHideCalls,nil)
  f.callbacks.sysInstallPackage("sysInstallPackage","mudlet-base-ui"); eq(f.lateHideCalls,1)
  base.settings.standingAside=nil; f.callbacks.sysLoadEvent("sysLoadEvent"); eq(f.lateHideCalls,2)
  base.settings.standingAside=nil; base.settings.hidden=false; f.callbacks.sysLoadEvent("sysLoadEvent"); eq(f.lateHideCalls,2); eq(f.viewBaseUIVisible,true)
  f.failBaseUI="dock is unavailable"; value,err=f.optionsActionCallback("base_ui_toggle"); eq(value,nil); eq(err,"dock is unavailable"); eq(f.viewBaseUIVisible,true)
  hud:shutdown()
end)
test("Mudlet adapter derives and applies main-console wrap from live font metrics",function()
  local applied={}; local current=77
  local api={
    calcFontSize=function(window) eq(window,"main"); return 10,18 end,
    getWindowWrap=function(window) eq(window,"main"); return current end,
    setWindowWrap=function(window,columns) eq(window,"main"); applied[#applied+1]=columns; current=columns; return true end,
  }
  local adapter=MudletAdapter.new(); local columns=adapter:mainConsoleWrapColumns(1024,24,api); eq(columns,100)
  eq(adapter:getMainConsoleWrap(api),77)
  eq(adapter:setMainConsoleWrap(columns,api),100); eq(applied[1],100)
  eq(adapter:setMainConsoleWrap(columns,api),100); eq(#applied,1)
  eq(adapter:mainConsoleWrapColumns(40,24,{calcFontSize=function() return nil end}),2)
  local live={getMainConsoleWidth=function() return 1008 end,getColumnCount=function(window) eq(window,"main"); return 99 end}
  eq(adapter:mainConsoleWrapColumns(1024,24,live),98)
end)

local function gmcpRoom(id)
  return {Char={Vitals={hp=1,hp_max=1}},Room={Info={num=id,name="Room "..id,area=1,exits={}}}}
end

local function aliasCallback(f,pattern)
  for _,alias in pairs(f.aliases) do if alias.pattern==pattern then return alias.fn end end
end

local function addCleanupRoom(f,id,area,partition)
  f.map.areas[area]=f.map.areas[area] or {owned=true}
  f.map.rooms[id]={owned=true,area=area,partition=partition,coordinates={x=0,y=0,z=0}}
end

test("cleanup aliases preview exact targets and confirmation is token-bound",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  local preview=assert(aliasCallback(f,"^dghud map delete room (\\d+)$")); assert(preview({"","100"}))
  eq(hud.cleanup:pending().room_ids[1],100); eq(f.cleanupReports[1].message,"Operation: delete_room\nArea: 7\nCount: 1\nRoom IDs: 100\n[DGHUD Map] Preview ABC123 expires in 30 seconds.\n[DGHUD Map] Confirm with: dghud map confirm ABC123")
  local confirm=assert(aliasCallback(f,"^dghud map confirm (\\S+)$")); local ok,err=confirm({"","WRONG"}); eq(ok,nil); eq(err,"cleanup confirmation token is invalid"); eq(f.map.rooms[100]~=nil,true)
  assert(confirm({"",hud.cleanup:pending().token})); eq(f.map.rooms[100],nil); eq(f.cleanupReports[#f.cleanupReports].message,"Deleted IDs: 100\nFailed ID: none\nUntouched IDs: none\nArea deleted: false")
end)

test("cleanup aliases expose only exact approved command shapes and reject malformed targets",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(type(aliasCallback(f,"^dghud map delete room (\\d+)$")),"function")
  eq(type(aliasCallback(f,"^dghud map clear submap (\\d+)$")),"function")
  eq(type(aliasCallback(f,"^dghud map clear area (.+)$")),"function")
  eq(type(aliasCallback(f,"^dghud map clear current$")),"function")
  eq(type(aliasCallback(f,"^dghud map confirm (\\S+)$")),"function")
  eq(type(aliasCallback(f,"^dghud map cancel$")),"function")
  eq(type(aliasCallback(f,"^dghud map clear all$")),"function")
  eq(aliasCallback(f,"^dghud map delete room (.+)$"),nil); eq(aliasCallback(f,"^dghud map clear area (.*)$"),nil)
  local ok,err=aliasCallback(f,"^dghud map delete room (\\d+)$")({"","0"}); eq(ok,nil); eq(err,"room ID must be a positive integer")
  eq(f.cleanupReports[#f.cleanupReports].error,true)
end)

test("clear-current alias resolves the live GMCP room and recreates it after confirmation",function()
  local f=fake(); f.gmcp=gmcpRoom(200); local hud=Main.new(f,{layout={}}); assert(hud:start())
  addCleanupRoom(f,200,8,"zone"); addCleanupRoom(f,201,8,"zone"); f.map.areaNames.Alpha=8
  assert(aliasCallback(f,"^dghud map clear current$")())
  local plan=hud.cleanup:pending(); eq(plan.operation,"clear_current"); eq(plan.area_id,8); eq(plan.allow_current,true)
  assert(aliasCallback(f,"^dghud map confirm (\\S+)$")({"",plan.token}))
  eq(f.map.rooms[201],nil); eq(f.map.rooms[200]~=nil,true); eq(f.map.rooms[200].owned,true)
end)

test("map clear button previews then confirms a complete owned-map reset",function()
  local f=fake(); f.gmcp=gmcpRoom(200); local hud=Main.new(f,{layout={}}); assert(hud:start())
  addCleanupRoom(f,200,8,"zone"); addCleanupRoom(f,201,8,"zone"); f.map.areaNames.Alpha=8
  assert(f.mapClearAllCallback()); eq(f.mapClearPending,true); eq(f.map.rooms[200]~=nil,true)
  f.cleanupTime=1001
  assert(f.mapClearAllCallback()); eq(f.mapClearPending,false)
  eq(f.map.areas[8],nil); eq(f.map.rooms[201],nil); eq(f.map.rooms[200]~=nil,true)
  eq(f.map.rooms[200].owned,true); eq(f.cleanupReports[#f.cleanupReports].error,false)
end)
test("map clear button reports rapid double click and remains armed",function()
  local f=fake(); f.gmcp=gmcpRoom(200); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,200,8,"zone"); addCleanupRoom(f,201,8,"zone"); f.map.areaNames.Alpha=8
  assert(f.mapClearAllCallback()); local result,err=f.mapClearAllCallback(); eq(result,nil); assert(err:find("Wait one second",1,true)); eq(f.map.rooms[201]~=nil,true); assert(hud.cleanup:pending())
end)
test("clear-all preview reports bounded counts instead of every room id",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); for area=1,25 do f.map.areaNames["Area"..area]=area; addCleanupRoom(f,area+1000,area,"zone"..area) end
  assert(f.mapClearAllCallback()); local report=f.cleanupReports[#f.cleanupReports].message; eq(report:find("Rooms: 25 total",1,true)~=nil,true); eq(report:find("Areas: 25 total",1,true)~=nil,true); eq(report:find("Room IDs:",1,true),nil); eq(#report<1000,true)
end)

test("typed clear-all confirmation resets the mapper warning button",function()
  local f=fake(); f.gmcp=gmcpRoom(200); local hud=Main.new(f,{layout={}}); assert(hud:start())
  addCleanupRoom(f,200,8,"zone"); f.map.areaNames.Alpha=8
  assert(f.mapClearAllCallback()); eq(f.mapClearPending,true)
  local token=hud.cleanup:pending().token
  assert(aliasCallback(f,"^dghud map confirm (\\S+)$")({"",token}))
  eq(f.mapClearPending,false)
end)

test("cleanup preview cancellation invalidates the pending token",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"})); local token=hud.cleanup:pending().token
  assert(aliasCallback(f,"^dghud map cancel$")()); eq(hud.cleanup:pending(),nil); eq(f.cleanupReports[#f.cleanupReports].message,"Cleanup preview cancelled.")
  local ok,err=aliasCallback(f,"^dghud map confirm (\\S+)$")({"",token}); eq(ok,nil); eq(err,"cleanup confirmation token is invalid"); eq(f.map.rooms[100]~=nil,true)
end)

test("cleanup safety blocks current active and uncertain movement state",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone"); addCleanupRoom(f,101,7,"zone")
  local room=aliasCallback(f,"^dghud map delete room (\\d+)$"); local ok,err=room({"","100"}); eq(ok,nil); eq(err,"cleanup includes the current room")
  hud.walker.route={rooms={100,101},commands={"n"}}; hud.walker.index=1; hud.walker.destination=101
  ok,err=room({"","101"}); eq(ok,nil); eq(err,"map walking is active"); hud.walker.route=nil
  hud.generated_command="n"; assert(room({"","101"})); eq(hud.generated_command,nil); hud.cleanup:cancel()
  _G.speedWalkPath="malformed"; assert(room({"","101"})); hud.cleanup:cancel(); _G.speedWalkPath=nil
end)

test("cleanup safety ignores stale partial sparse and inconsistent native speedwalk state",function()
  local oldPath,oldDir=_G.speedWalkPath,_G.speedWalkDir
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  local room=aliasCallback(f,"^dghud map delete room (\\d+)$")
  local invalid={
    {{1,100},nil},
    {nil,{"n"}},
    {{[1]=1,[3]=100},{[1]="n",[2]="n"}},
    {{1,100},{[1]="n",[3]="e"}},
    {{1,100},{"n","e","s"}},
    {{1,-100},{"n"}},
    {{"100"},{"n"}},
    {{1,100},{""}},
  }
  for _,state in ipairs(invalid) do
    _G.speedWalkPath,_G.speedWalkDir=state[1],state[2]
    assert(room({"","100"})); hud.cleanup:cancel(); _G.speedWalkPath,_G.speedWalkDir=nil,nil
    eq(f.map.rooms[100]~=nil,true)
  end
  _G.speedWalkPath,_G.speedWalkDir={100},{"n"}
  local ok,err=room({"","100"}); _G.speedWalkPath,_G.speedWalkDir=nil,nil
  eq(ok,nil); eq(err,"map walking is active")
  _G.speedWalkPath,_G.speedWalkDir=oldPath,oldDir
end)

test("cleanup safety accepts Mudlet idle empty speedwalk globals",function()
  local oldPath,oldDir=_G.speedWalkPath,_G.speedWalkDir
  local states={{{},nil},{nil,{}},{{},{}},{nil,nil}}
  for _,state in ipairs(states) do
    _G.speedWalkPath,_G.speedWalkDir=state[1],state[2]
    local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
    assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"})); assert(hud.cleanup:pending())
    hud:shutdown()
  end
  _G.speedWalkPath,_G.speedWalkDir=oldPath,oldDir
end)
test("cleanup safety uses the canonical automapper room during a temporary GMCP gap",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone"); hud.automapper.current_id=1; f.gmcp={}
  local snapshot,err=hud:safetySnapshot(); eq(err,nil); assert(snapshot); eq(snapshot.current_room,1); hud:shutdown()
end)

test("cleanup safety rejects inconsistent walker route destination and index state",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  local room=aliasCallback(f,"^dghud map delete room (\\d+)$")
  local invalid={
    {route={rooms={[1]=1,[3]=100},commands={"n"}},index=1,destination=100},
    {route={rooms={1,100},commands={}},index=1,destination=100},
    {route={rooms={1,100},commands={"n"}},index=2,destination=100},
    {route={rooms={1,100},commands={"n"}},index=1,destination=999},
  }
  for _,state in ipairs(invalid) do
    hud.walker.route=state.route; hud.walker.index=state.index; hud.walker.destination=state.destination
    local ok,err=room({"","100"}); hud.walker.route=nil; hud.walker.index=nil; hud.walker.destination=nil
    eq(ok,nil); eq(err,"cleanup safety state is unavailable"); eq(f.map.rooms[100]~=nil,true)
  end
  hud.walker.route=nil; hud.walker.index=nil; hud.walker.destination=nil
end)

test("cleanup safety blocks pending automapper and special transitions",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  local room=aliasCallback(f,"^dghud map delete room (\\d+)$")
  hud.automapper.pending={from=1,direction="n"}; local ok,err=room({"","100"}); eq(ok,nil); eq(err,"automapper movement is pending"); hud.automapper.pending=nil
  hud.special_transition.candidate={from=1,command="go gate"}; ok,err=room({"","100"}); eq(ok,nil); eq(err,"special transition is pending"); hud.special_transition.candidate=nil
end)

test("cleanup lifecycle stops movement clears caches refreshes and remaps surviving current room",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone"); hud.managed_rooms[100]=true
  local remaps=0; local original=hud.automapper.onRoom; hud.automapper.onRoom=function(self,info) remaps=remaps+1; return original(self,info) end
  assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"})); assert(aliasCallback(f,"^dghud map confirm (\\S+)$")({"","ABC123"}))
  eq(hud.managed_rooms[100],nil); eq(f.map.invalidated.ids[1],100); eq(f.mapRefreshes,1); eq(remaps,1)
end)

test("cleanup preparation requires explicit automapper cancellation success",function()
  for _,returned in ipairs({false,"nil"}) do
    local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
    assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"}))
    hud.automapper.onWrongDirection=function() if returned=="nil" then return nil,"automapper cancel failed" end; return false,"automapper cancel failed" end
    local result,err=aliasCallback(f,"^dghud map confirm (\\S+)$")({"","ABC123"})
    eq(result,nil); eq(err,"automapper cancel failed"); eq(f.map.rooms[100]~=nil,true)
  end
end)

test("cleanup preparation requires explicit special transition cancellation success",function()
  for _,returned in ipairs({false,"nil"}) do
    local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
    assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"}))
    hud.special_transition.cancel=function() if returned=="nil" then return nil,"special cancel failed" end; return false,"special cancel failed" end
    local result,err=aliasCallback(f,"^dghud map confirm (\\S+)$")({"","ABC123"})
    eq(result,nil); eq(err,"special cancel failed"); eq(f.map.rooms[100]~=nil,true)
  end
end)

test("cleanup reconciliation reports GMCP read exceptions after mutation",function()
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"}))
  local reads=0; function f:getGMCP() reads=reads+1; if reads==1 then return gmcpRoom(1) end; error("GMCP read failed") end
  local result=assert(aliasCallback(f,"^dghud map confirm (\\S+)$")({"","ABC123"}))
  eq(f.map.rooms[100],nil); eq(result.lifecycle_error,"cleanup current room state is unavailable"); eq(result.error,result.lifecycle_error)
end)

test("cleanup reconciliation requires a valid fresh current room after mutation",function()
  local invalid={false,{},{Room={Info={}}},{Room={Info={num=0}}},{Room={Info={num="bad"}}}}
  for _,gmcpValue in ipairs(invalid) do
    local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
    assert(aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"})); local reads=0
    function f:getGMCP() reads=reads+1; if reads==1 then return gmcpRoom(1) end; return gmcpValue==false and nil or gmcpValue end
    local result=assert(aliasCallback(f,"^dghud map confirm (\\S+)$")({"","ABC123"}))
    eq(f.map.rooms[100],nil); eq(result.lifecycle_error,"cleanup current room state is unavailable"); eq(result.error,result.lifecycle_error)
  end
end)

test("reload and shutdown remove hunt, cleanup and transfer aliases",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); local before=f:count(f.aliases); eq(before,#Events.aliases+41)
  assert(aliasCallback(f,"^dghud shop(?: (.*))?$"))
  assert(aliasCallback(f,"^dghud trainers$"))
  assert(aliasCallback(f,"^dghud practice close$"))
  assert(aliasCallback(f,require("map_review").alias))
  local function huntId()
    local found
    for id,alias in pairs(f.aliases) do
      if alias.pattern=="^dghud hunt(?: (on|off|reset|finish))?$" then
        assert(not found,"duplicate hunt shortcut")
        found=id
      end
    end
    return assert(found)
  end
  local old=huntId()
  assert(hud:reload());eq(f.killed[old],true)
  local current=huntId()
  local owned={}; for id,alias in pairs(f.aliases) do if alias.pattern:match("%^dghud map ") then owned[id]=true end end; eq(f:count(owned),18)
  assert(hud:shutdown()); eq(f.killed[current],true); for id in pairs(owned) do eq(f.killed[id],true) end; eq(f:count(f.aliases),0)
end)

test("manual refresh alias restarts the full character collection without an update",function()
  local f=fake(); f.character_active=true; local hud=Main.new(f,{layout={}}); assert(hud:start())
  assert(aliasCallback(f,"^dghud refresh$")())
  eq(f.sentCommands[1],"inventory"); eq(f.characterRefreshReports,1); assert(f.optionsActionCallback("refresh_data")); eq(f.characterRefreshReports,2)
end)
test("manual refresh refuses stale menu state and reports why",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); hud.character_entry_started=true
  local ok,err=aliasCallback(f,"^dghud refresh$")(); eq(ok,nil); assert(err:find("Log into a character",1,true)); eq(f.commandErrors[1],err); eq(#(f.sentCommands or {}),0)
end)

test("HUD text size cycles persistently without changing center console geometry",function()
  local f=fake(); local hud=Main.new(f,{layout={},display={side_text_scale=1,future_preference="kept"}}); assert(hud:start())
  local normal=hud.current_layout.body_font; local consoleWidth=hud.current_layout.console_width; local wrap=hud.main_console_wrap_columns
  local textAlias=assert(aliasCallback(f,"^dghud text(?:\\s+(.*))?$")); eq(textAlias({"","small"}),"small")
  eq(f.savedDisplaySettings.side_text_scale,.9); eq(f.savedDisplaySettings.auto_wrap,true); eq(hud.settings.display.future_preference,"kept"); eq(hud.current_layout.body_font<normal,true); eq(hud.current_layout.console_width,consoleWidth); eq(hud.main_console_wrap_columns,wrap); eq(f.displayTextReport,"Small")
  eq(f.optionsActionCallback("text_size"),"normal"); eq(f.savedDisplaySettings.side_text_scale,1); eq(hud.current_layout.body_font,normal)
  local ok,err=textAlias({"","tiny"}); eq(ok,nil); assert(err:find("Usage:",1,true)); eq(f.commandErrors[#f.commandErrors],err)
end)

test("automatic main-window wrap toggle restores manual control and persists",function()
  local f=fake(); f.profile_main_wrap=111; local hud=Main.new(f,{layout={},display={side_text_scale=1,auto_wrap=true}}); assert(hud:start())
  assert(f.main_wrap_columns~=111); eq(f.optionsActionCallback("auto_main_wrap"),false); eq(f.savedDisplaySettings.auto_wrap,false); eq(f.main_wrap_columns,111); eq(hud.settings.display.auto_wrap,false)
  f.main_wrap_columns=137; local measurements=#f.main_wrap_measurements; local sets=f.main_wrap_sets; f.callbacks["sysWindowResizeEvent"](); eq(f.main_wrap_columns,137); eq(#f.main_wrap_measurements,measurements); eq(f.main_wrap_sets,sets)
  assert(hud:shutdown()); eq(f.main_wrap_columns,137)
  local manual=Main.new(f,{layout={},display={side_text_scale=1,auto_wrap=false}}); assert(manual:start()); eq(f.main_wrap_columns,137); f.callbacks["sysWindowResizeEvent"](); eq(f.main_wrap_columns,137)
  local manualSets=f.main_wrap_sets; assert(manual:setDisplayTextSize("small")); eq(f.savedDisplaySettings.auto_wrap,false); eq(f.main_wrap_sets,manualSets); eq(f.main_wrap_columns,137)
  assert(manual:reload()); eq(f.main_wrap_sets,manualSets); eq(f.main_wrap_columns,137)
  eq(f.optionsActionCallback("auto_main_wrap"),true); eq(f.savedDisplaySettings.auto_wrap,true); assert(f.main_wrap_columns~=137); eq(f.optionsActionCallback("auto_main_wrap"),false); eq(f.main_wrap_columns,137)
  assert(manual:shutdown()); eq(f.main_wrap_columns,137)
end)

test("failed automatic wrap persistence leaves the active mode unchanged",function()
  local f=fake(); local hud=Main.new(f,{layout={},display={side_text_scale=1,auto_wrap=true}}); assert(hud:start()); f.failDisplaySettingsSave="disk full"; local before=f.main_wrap_columns
  local ok,err=hud:setMainConsoleAutoWrap(false); eq(ok,nil); assert(err:find("disk full",1,true)); eq(hud:mainConsoleAutoWrapEnabled(),true); eq(f.main_wrap_columns,before)
end)

test("input alignment defaults off and options toggles it persistently",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(hud:mainInputAligned(),false); eq(f.viewInputAligned,false); eq(f.inputAligned,false)
  eq(f.optionsActionCallback("align_main_input"),true); eq(f.savedDisplaySettings.align_input,true); eq(f.viewInputAligned,true)
  eq(f.inputLeft,hud.current_layout.console_left)
  assert(hud:setDisplayTextSize("small")); eq(f.savedDisplaySettings.align_input,true)
  eq(hud:setMainConsoleAutoWrap(false),false); eq(f.savedDisplaySettings.align_input,true)
  assert(hud:reload()); eq(f.inputAligned,true); eq(f.viewInputAligned,true)
  local cold=Main.new(fake(),{layout={},display=f.savedDisplaySettings}); assert(cold:start()); eq(cold:mainInputAligned(),true); cold:shutdown()
  eq(f.optionsActionCallback("align_main_input"),false); eq(f.savedDisplaySettings.align_input,false); eq(f.inputAligned,false); eq(f.viewInputAligned,false)
  hud:shutdown(); eq(f.inputAligned,false)
end)

test("paused input preserves saved ON across startup resize reload and failed OFF persistence",function()
  local f=fake(); local reason="Input alignment is paused on Mudlet 5.1.0. Your saved ON choice is unchanged."
  function f:setMainInputAlignment(enabled,layout,api,retainBaseline)
    self.inputAligned=false; self.retainedInputBaseline=retainBaseline==true
    return true,nil,enabled and reason or nil
  end
  local hud=Main.new(f,{layout={},display={align_input=true}}); assert(hud:start())
  eq(hud:mainInputAligned(),true); eq(f.inputAligned,false); eq(f.viewInputAligned,true); eq(f.viewInputPauseReason,reason)
  local notices=0; for _,message in ipairs(f.commandErrors or {}) do if message==reason then notices=notices+1 end end
  eq(notices,1)
  for _,width in ipairs({800,1400,1920}) do f.width=width; f.callbacks.sysWindowResizeEvent(); eq(f.inputAligned,false); eq(f.viewInputPauseReason,reason) end
  local after=0; for _,message in ipairs(f.commandErrors or {}) do if message==reason then after=after+1 end end; eq(after,1)
  f.failDisplaySettingsSave="disk full"; eq(hud:setMainInputAligned(false),nil)
  eq(hud:mainInputAligned(),true); eq(f.inputAligned,false); eq(f.viewInputPauseReason,reason)
  f.failDisplaySettingsSave=nil; assert(hud:reload()); eq(hud:mainInputAligned(),true); eq(f.inputAligned,false); eq(f.viewInputPauseReason,reason)
  assert(hud:setDisplayTextSize("small")); eq(f.savedDisplaySettings.align_input,true)
  eq(hud:setMainInputAligned(false),false); eq(f.savedDisplaySettings.align_input,false); eq(f.viewInputPauseReason,nil)
  eq(hud:setMainInputAligned(true),true); eq(f.savedDisplaySettings.align_input,true); eq(f.inputAligned,false); eq(f.viewInputPauseReason,reason)
  hud.update_handoff=true; hud.update_preserve_view=true; assert(hud:shutdown()); eq(f.inputAligned,false)
end)

test("native input left alignment follows the console gutter at responsive breakpoints",function()
  local f=fake(); local hud=Main.new(f,{layout={},display={align_input=true}}); assert(hud:start())
  for _,size in ipairs({{1920,1080},{1400,900},{1399,900},{800,600},{799,600},{2560,1440}}) do
    f.width,f.height=size[1],size[2]; f.callbacks.sysWindowResizeEvent()
    eq(f.inputLeft,hud.current_layout.console_left)
  end
  hud.update_handoff=true; hud.update_preserve_view=true; hud:shutdown(); eq(f.inputAligned,false)
end)

test("failed input alignment persistence and native API leave previous choice intact",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.failDisplaySettingsSave="disk full"; local ok,err=hud:setMainInputAligned(true)
  eq(ok,nil); assert(err:find("disk full",1,true)); eq(hud:mainInputAligned(),false); eq(f.inputAligned,false); eq(f.viewInputAligned,false)
  f.failDisplaySettingsSave=nil; assert(hud:setMainInputAligned(true))
  f.failDisplaySettingsSave="disk full"; eq(hud:setMainInputAligned(false),nil); eq(hud:mainInputAligned(),true); eq(f.inputAligned,true)
  f.failDisplaySettingsSave=nil; eq(hud:setMainInputAligned(false),false)
  f.failInputAlignment="unsupported"; ok,err=hud:setMainInputAligned(true); eq(ok,nil); assert(err:find("unsupported",1,true)); eq(hud:mainInputAligned(),false)
  eq(hud:setMainInputAligned("on"),nil)
end)

test("unsupported input alignment never prevents default HUD startup",function()
  local f=fake(); f.setMainInputAlignment=false; local hud=Main.new(f,{layout={}}); assert(hud:start()); eq(hud:healthCheck(),true)
  local ok,err=hud:setMainInputAligned(true); eq(ok,nil); assert(err:find("Mudlet 5.0",1,true)); eq(hud:mainInputAligned(),false); hud:shutdown()
end)

test("input restore is scoped to HUD uninstall and stays restored through resize",function()
  local f=fake(); local hud=Main.new(f,{package_name="DragonsGateHUD",layout={},display={align_input=true}}); assert(hud:start())
  f.callbacks.sysUninstallPackage("sysUninstallPackage","MyPersonalPackage"); eq(f.inputAligned,true)
  f.callbacks.sysUninstallPackage("sysUninstallPackage","DragonsGateHUD"); eq(f.inputAligned,false); eq(hud:mainInputAligned(),true)
  f.callbacks.sysWindowResizeEvent(); eq(f.inputAligned,false)
  assert(hud:reload()); eq(f.inputAligned,true)
end)

test("input shutdown restoration failures are reported without blocking cleanup",function()
  local f=fake(); local hud=Main.new(f,{layout={},display={align_input=true}}); assert(hud:start()); f.failInputAlignment="native restore refused"
  assert(hud:shutdown()); eq(hud.started,false); eq(f:count(f.events),0); eq(f:count(f.aliases),0)
  assert(f.commandErrors[#f.commandErrors]:find("Could not restore native input",1,true)); assert(f.commandErrors[#f.commandErrors]:find("retained for recovery",1,true))
end)

test("input OFF retains rollback baseline until preference save commits",function()
  local f=fake(); local hud=Main.new(f,{layout={},display={align_input=true}}); assert(hud:start())
  local save=f.saveDisplaySettings
  function f:saveDisplaySettings(config) eq(self.retainedInputBaseline,true); return save(self,config) end
  eq(hud:setMainInputAligned(false),false); eq(f.retainedInputBaseline,false); eq(f.inputAligned,false)
end)

test("Mudlet cleanup adapter contains refresh exceptions and creates opaque tokens from secure bytes",function()
  local adapter=MudletAdapter.new(); local updates=0
  eq(adapter:cleanupClock(),os.time())
  local closed=0; local source={open=function(path,mode) eq(path,"/dev/urandom"); eq(mode,"rb"); return {read=function(_,count) eq(count,16); return "0123456789abcdef" end,close=function() closed=closed+1 end} end}
  local token=assert(adapter:cleanupToken(source)); eq(token,"9f9f5111f7b27a78"); eq(token:match("^[A-Za-z0-9]+$")~=nil,true); eq(closed,1)
  eq(adapter:refreshMap({updateMap=function() updates=updates+1 end}),true); eq(updates,1)
  local ok,err=adapter:refreshMap({updateMap=function() error("native refresh failed") end}); eq(ok,nil); eq(type(err),"string")
end)

test("Mudlet cleanup token generation fails closed without complete secure entropy",function()
  local adapter=MudletAdapter.new()
  local token,err=adapter:cleanupToken({open=function() return nil,"unsupported" end}); eq(token,nil); eq(err,"secure random source is unavailable")
  local closed=0; token,err=adapter:cleanupToken({open=function() return {read=function() return "short" end,close=function() closed=closed+1 end} end})
  eq(token,nil); eq(err,"secure random source returned incomplete data"); eq(closed,1)
  token,err=adapter:cleanupToken({open=function() return {read=function() error("read failed") end,close=function() error("close failed") end} end})
  eq(token,nil); eq(err,"secure random source read failed")
end)

test("cleanup preview uses a bounded local confirmation token when secure entropy is unavailable",function()
  local f=fake(); f.gmcp=gmcpRoom(1); function f:cleanupToken() return nil,"secure random source is unavailable" end
  local hud=Main.new(f,{layout={}}); assert(hud:start()); addCleanupRoom(f,100,7,"zone")
  local preview,err=aliasCallback(f,"^dghud map delete room (\\d+)$")({"","100"})
  assert(preview); eq(err,nil); assert(hud.cleanup:pending()); eq(f.map.rooms[100]~=nil,true); eq(f.cleanupReports[#f.cleanupReports].error,false)
end)

test("successful room ingestion centers the embedded mapper",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="Training grounds.",area=1,exits={"west"}}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(f.mapCenterCalls,1); eq(f.map.centered,175)
end)
test("Mudlet adapter centers and refreshes the native map after selecting an owned room",function()
  local calls={}
  local api={
    getRoomUserData=function(id,key) if id==175 and key=="dghud.owner" then return "DragonsGateHUD" end end,
    centerview=function(id) calls[#calls+1]={"center",id}; return true end,
    updateMap=function() calls[#calls+1]={"update"}; return true end,
  }
  local adapter=MudletAdapter.new(); local map=adapter:createMapAdapter(api)
  eq(map:setCurrent(175),true); eq(calls[1][1],"center"); eq(calls[1][2],175); eq(calls[2][1],"update")
end)
test("startup is idempotent and shutdown owns exact runtime IDs",function()
  local f=fake(); local hud=Main.new(f,{layout={left_width=190,right_width=270}}); eq(hud:start(),true); local first=f.next; eq(hud:start(),true); eq(f.next,first); eq(hud:shutdown(),true); eq(f.deleted,1); eq(f.set_borders[1],0); eq(f.set_borders[2],0); eq(f:count(f.events),0); eq(f:count(f.aliases),0); eq(f:count(f.triggers),0); eq(f:count(f.timers),0)
end)
test("update handoff skips only the redundant map snapshot",function()
  local previous=rawget(_G,"DGHUD")
  local ok,err=pcall(function()
    local function shutdownWith(handoff,staleGlobal)
      local f=fake(); local hud=Main.new(f,{layout={}}); local saves=0
      hud.started=true; hud.map_collections={}; hud.saveActiveMapCollection=function() saves=saves+1; return true end
      hud.update_handoff=handoff; _G.DGHUD={_update_reinstall_pending=staleGlobal}; assert(hud:shutdown()); return saves
    end
    eq(shutdownWith(true,true),0)
    eq(shutdownWith(false,false),1)
    eq(shutdownWith(false,true),1)
  end)
  _G.DGHUD=previous; if not ok then error(err,0) end
end)
test("compatible update handoff preserves and adopts one live HUD view",function()
  local f=fake(); local contract=string.rep("a",64); local settingsContract=string.rep("b",64); local settings={layout={},view_schema=1,view_contract=contract,view_settings_contract=settingsContract}; local retiring=Main.new(f,settings); assert(retiring:start()); local view=retiring.view
  assert(retiring.chat:capture("QUEST","visible through update")); assert(retiring.chat:setFilter("QUEST")); local chatHandoff=retiring.chat:handoff(); local renders=f.chatRenders; local appends=f.chatStorageAppends
  retiring.update_handoff=true; retiring.update_preserve_view=true; assert(retiring:shutdown()); eq(f.deleted,0)
  local replacement=Main.new(f,settings,{schema=1,contract=contract,settings_contract=settingsContract,view=view},chatHandoff); assert(replacement:start()); eq(replacement.view,view); eq(f.viewCreates,1); eq(f.viewAdoptions,1)
  eq(replacement.chat.filter,"QUEST"); eq(replacement.chat:entries()[1].message,"visible through update"); eq(f.chatRenders,renders); eq(f.chatStorageAppends,appends)
  assert(replacement:shutdown()); eq(f.deleted,1)
end)
for _,mode in ipairs({"empty","partial","native_lost","cleared"}) do
  test("compatible update repairs an adopted "..mode.." chat display without changing saved history",function()
    local f=fake(); local contract=string.rep("a",64); local settingsContract=string.rep("b",64)
    local settings={layout={},view_schema=1,view_contract=contract,view_settings_contract=settingsContract}
    local retiring=Main.new(f,settings); assert(retiring:start()); local view=retiring.view
    assert(retiring.chat:capture("QUEST","synthetic first")); assert(retiring.chat:capture("QUEST","synthetic second"))
    assert(retiring.chat:setFilter("QUEST")); local handoff=retiring.chat:handoff()
    local renders,appends=f.chatRenders,f.chatStorageAppends
    if mode=="empty" then f.renderedChat.entries={}
    elseif mode=="partial" then f.renderedChat.entries={f.renderedChat.entries[2]}
    elseif mode=="native_lost" then f.chatDisplayUnhealthy=true
    elseif mode=="cleared" then handoff.entries={} end
    retiring.update_handoff=true; retiring.update_preserve_view=true; assert(retiring:shutdown())
    local replacement=Main.new(f,settings,{schema=1,contract=contract,settings_contract=settingsContract,view=view},handoff)
    assert(replacement:start()); eq(replacement.view,view); eq(f.chatRenders,renders+1)
    eq(f.chatStorageAppends,appends); eq(replacement.chat.filter,"QUEST")
    eq(#replacement.chat:entries(),mode=="cleared" and 0 or 2)
    eq(#f.renderedChat.entries,mode=="cleared" and 0 or 2)
    if mode~="cleared" then eq(f.renderedChat.entries[1].message,"synthetic first") end
    assert(replacement:shutdown())
  end)
end
test("failed replacement startup deletes an adopted HUD view so rollback rebuilds cleanly",function()
  local f=fake(); local contract=string.rep("a",64); local settingsContract=string.rep("b",64); local settings={layout={},view_schema=1,view_contract=contract,view_settings_contract=settingsContract}; local view=f:createView(settings); f.failChatTrigger=true
  local replacement=Main.new(f,settings,{schema=1,contract=contract,settings_contract=settingsContract,view=view}); local started,err=replacement:start()
  eq(started,nil); assert(tostring(err):find("chat trigger registration failed",1,true)); eq(f.deleted,1)
end)
test("early replacement startup failure leaves no stale view lease",function()
  local f=fake(); local contract=string.rep("a",64); local settingsContract=string.rep("b",64); local settings={layout={},view_schema=1,view_contract=contract,view_settings_contract=settingsContract}; local view=f:createView(settings)
  function f:createMapAdapter() error("map preflight failed") end
  local replacement=Main.new(f,settings,{schema=1,contract=contract,settings_contract=settingsContract,view=view}); local started,err=replacement:start()
  eq(started,nil); assert(tostring(err):find("map preflight failed",1,true)); eq(f.deleted,0); eq(f.set_borders[1],0); eq(f.set_borders[2],0); eq(f.set_borders[3],0); eq(f.set_borders[4],0)
end)
test("incompatible update handoff deletes the stale view and constructs a new one",function()
  local f=fake(); local stale=f:createView(); local replacement=Main.new(f,{layout={},view_schema=2},{schema=1,view=stale}); assert(replacement:start())
  eq(f.deleted,1); eq(f.viewCreates,2); eq(f.viewAdoptions,nil); assert(replacement:shutdown())
end)
test("health check requires root handlers and an owned chat trigger",function()
  local f=fake(); local hud=Main.new(f,{layout={left_width=190,right_width=270}}); eq(hud:healthCheck(),nil); hud:start(); local updates=f.viewUpdates; eq(hud:healthCheck(),true); eq(f.viewUpdates,updates); hud.runtime.aliases[#hud.runtime.aliases+1]=99999; eq(hud:healthCheck(),true); hud.chat.trigger=nil; eq(hud:healthCheck(),nil)
end)
test("window resize recomputes absolute borders and view layout",function()
  local f=fake(); f.borders={1290,234,1610,120}; local hud=Main.new(f,{layout={}}); hud:start(); eq(f.layouts[#f.layouts].mode,"wide"); eq(f.set_borders[1],336); eq(f.set_borders[2],314); eq(f.set_borders[3],336); eq(f.set_borders[4],f.layouts[#f.layouts].bottom); f.width=760; f.height=700; f.callbacks["sysWindowResizeEvent"](); eq(f.layouts[#f.layouts].mode,"compact"); eq(f.set_borders[1],0); eq(f.set_borders[2],f.layouts[#f.layouts].top); eq(f.set_borders[3],0); eq(f.set_borders[4],f.layouts[#f.layouts].bottom)
  local latest=f.main_wrap_measurements[#f.main_wrap_measurements]; eq(latest[1],760); eq(latest[2],24); eq(f.main_wrap_columns,73)
  local sets=f.main_wrap_sets; f.callbacks["sysWindowResizeEvent"](); eq(f.main_wrap_sets,sets)
  f.main_wrap_columns=150; f.callbacks["sysWindowResizeEvent"](); eq(f.main_wrap_columns,73); eq(f.main_wrap_sets,sets+1)
end)
test("normal shutdown restores the profile wrap while update handoff keeps the responsive wrap",function()
  local f=fake(); f.profile_main_wrap=150; local hud=Main.new(f,{layout={}}); assert(hud:start()); assert(f.main_wrap_columns~=150); assert(hud:shutdown()); eq(f.main_wrap_columns,150)
  local g=fake(); g.profile_main_wrap=150; local replacement=Main.new(g,{layout={}}); assert(replacement:start()); local responsive=g.main_wrap_columns; replacement.update_handoff=true; assert(replacement:shutdown()); eq(g.main_wrap_columns,responsive)
end)
test("main-console wrap follows the usable center width across responsive breakpoints",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local sizes={{2560,1400},{1920,1080},{1200,800},{1000,650},{800,700},{799,700}}
  for _,size in ipairs(sizes) do
    f.width,f.height=size[1],size[2]; f.callbacks["sysWindowResizeEvent"]()
    local layout=f.layouts[#f.layouts]; eq(f.main_wrap_columns,math.max(1,math.floor((layout.console_width-24)/10)))
  end
end)
test("layout diagnostic reports only responsive measurements and compatibility identity",function()
  local f=fake(); f.width=1024; f.height=600
  local contract=string.rep("a",64)
  local hud=Main.new(f,{layout={},display={side_text_scale=1},view_schema=4,view_contract=contract}); assert(hud:start())
  local callback=assert(aliasCallback(f,"^dghud layout$")); local status=callback()
  eq(status.window_width,1024); eq(status.window_height,600); eq(status.mode,"medium")
  eq(status.left_width,190); eq(status.right_width,190); eq(status.center_width,634)
  eq(status.right_lists_mode,"tabbed"); eq(status.text_preset,"normal"); eq(status.wrap_mode,"automatic")
  eq(status.view_schema,4); eq(status.view_contract,string.rep("a",12)); eq(f.layoutReport,status)
  eq(status.character,nil); eq(status.room,nil); eq(status.inventory,nil)
end)
test("runtime wires one mapper toolbar callback across resize and reports zoom outcomes",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.zoomResult=17.5
  local hud=Main.new(f,{layout={},mapper={zoom_step=2.5,zoom_min=3,zoom_max=60}}); assert(hud:start())
  eq(type(f.mapZoomCallback),"function"); eq(f.mapZoomCallbackSets,1)
  eq(f.mapZoomCallback("larger"),17.5)
  local call=f.mapZoomCalls[1]; eq(call[1],175); eq(call[2],"larger"); eq(call[3],2.5); eq(call[4],3); eq(call[5],60)
  eq(f.mapperStatuses[#f.mapperStatuses][1],"zoom"); eq(hud.last_mapper_status,"Map zoom 17.5")
  f.mapZoomCallback("center"); eq(f.map.centered,175); eq(f.mapperStatuses[#f.mapperStatuses][1],"centered")
  f.callbacks["sysWindowResizeEvent"](); f.callbacks["sysWindowResizeEvent"](); eq(f.mapZoomCallbackSets,1)
  f.zoomError="native zoom failed"; local value,e=f.mapZoomCallback("smaller")
  eq(value,nil); eq(e,"native zoom failed"); eq(hud.last_mapper_error,"native zoom failed"); eq(f.mapperStatuses[#f.mapperStatuses][1],"error")
end)
test("mapper plus and minus callbacks use the current room and current zoom settings",function()
  local f=fake(); f.gmcp=gmcpRoom(175)
  local hud=Main.new(f,{layout={},mapper={zoom_step=2.5,zoom_min=3,zoom_max=60}}); assert(hud:start())
  eq(f.mapZoomCallback("larger"),17.5)
  eq(f.mapZoomCalls[1][1],175); eq(f.mapZoomCalls[1][2],"larger")
  hud.automapper.current_id=176; hud.settings.mapper.zoom_step=1; f.zoomResult=19
  eq(f.mapZoomCallback("smaller"),19)
  local call=f.mapZoomCalls[2]
  eq(call[1],176); eq(call[2],"smaller"); eq(call[3],1); eq(call[4],3); eq(call[5],60)
  eq(hud.last_mapper_status,"Map zoom 19")
  assert(hud:shutdown())
end)
test("mapper toolbar reports missing rooms, unknown actions, and zoom exceptions",function()
  local f=fake(); local hud=Main.new(f,{layout={},mapper={}}); assert(hud:start())
  local value,err=f.mapZoomCallback("larger")
  eq(value,nil); eq(err,"current room is unavailable"); eq(#(f.mapZoomCalls or {}),0)
  hud.automapper.current_id=175
  value,err=f.mapZoomCallback("unexpected")
  eq(value,nil); eq(err,"unknown map toolbar action unexpected"); eq(#(f.mapZoomCalls or {}),0)
  hud.map.zoom=function() error("zoom exploded") end
  value,err=f.mapZoomCallback("smaller")
  eq(value,nil); eq(err:find("zoom exploded",1,true)~=nil,true)
  eq(hud.last_mapper_error,err); eq(f.mapperStatuses[#f.mapperStatuses][1],"error")
  assert(hud:shutdown())
end)
test("chat controller renders through the view and tab callbacks select filters",function()
  local f=fake(); local hud=Main.new(f,{layout={},chat={visible_limit=1000,dedupe_seconds=3}}); hud:start()
  eq(f.renderedChat.filter,"ALL"); eq(type(f.chatFilterCallback),"function")
  assert(hud.chat:capture("QUEST","The quest begins.")); f.chatFilterCallback("QUEST")
  eq(hud.chat.filter,"QUEST"); eq(f.renderedChat.filter,"QUEST"); eq(f.renderedChat.entries[1].message,"The quest begins.")
end)
test("chat tab reorder persists once without changing the active filter",function()
  DGHUD={user_settings={}}
  local f=fake(); local hud=Main.new(f,{layout={},chat={visible_limit=1000,dedupe_seconds=3}}); hud:start()
  eq(type(f.chatOrderCallback),"function"); local order={"STAFF","ALL","ROOM","PRIVATE","ESP","DRAGON","CONTACT","COMBAT"}
  assert(f.chatOrderCallback(order)); eq(f.chatSettingsSaves,1); eq(f.savedChatSettings.combined_tab_order[1],"STAFF")
  eq(DGHUD.user_settings.chat.combined_tab_order[1],"STAFF"); eq(hud.chat.filter,"ALL")
  DGHUD=nil
end)
test("ALL source toggles persist and never disable capture or dedicated tabs",function()
  DGHUD={user_settings={}}
  local settings={layout={},chat={visible_limit=1000,dedupe_seconds=3,tab_order={"ALL","ROOM","PRIVATE","ESP","DRAGON","CONTACT","STAFF","COMBAT"},all_sources={ROOM=true,WHISPER=true,ESP=true,DRAGON=true,SECIAN=true,CONTACT=true,STAFF=true,COMBAT=false}}}
  local f=fake(); local hud=Main.new(f,settings); assert(hud:start())
  assert(hud.chat:capture("ROOM","Room speech")); assert(hud.chat:capture("COMBAT","Incoming attack"))
  eq(#hud.chat:entries(),1); eq(hud.chat:entries()[1].message,"Room speech")
  assert(hud.chat:setFilter("COMBAT")); eq(#hud.chat:entries(),1); eq(hud.chat:entries()[1].message,"Incoming attack")
  assert(hud.chat:setFilter("ALL")); eq(#hud.chat:entries(),1)
  eq(f.optionsActionCallback("chat_all_source","COMBAT",true),true)
  eq(#hud.chat:entries(),2); eq(f.savedChatSettings.all_sources.COMBAT,true); eq(f.savedChatSettings.tab_order[1],"ALL")
  eq(DGHUD.user_settings.chat.all_sources.COMBAT,true); eq(f.viewChatAllSources.COMBAT,true)
  f.failChatSettingsSave="disk full"
  local ok,err=f.optionsActionCallback("chat_all_source","ROOM",false); eq(ok,nil); assert(err:find("disk full",1,true))
  eq(hud.settings.chat.all_sources.ROOM,true); eq(#hud.chat:entries(),2)
  DGHUD=nil
end)

test("Show in ALL controls only display for real combat output even with colors off",function()
  DGHUD={user_settings={}}
  local settings=Settings.resolve(require("defaults"),{colorization={enabled=false},chat={all_sources={COMBAT=false}}})
  local f=fake(); local hud=Main.new(f,settings); assert(hud:start())
  local function output(line) for _,fn in pairs(f.triggers) do fn(line) end end
  local lines={
    "The fighting puppet swings a sharpened dried bamboo stake at you!",
    "You swing your simple wooden broadsword at the fighting puppet!",
    "The swing is a well-delivered blow to the left arm.",
  }
  for _,line in ipairs(lines) do output(line) end
  eq(f.chatStorageAppends,3); eq(#f.renderedChat.entries,0); eq(f.coloredSegments,nil)
  assert(f.chatFilterCallback("COMBAT")); eq(f.renderedChat.filter,"COMBAT"); eq(#f.renderedChat.entries,3)
  eq(f.optionsActionCallback("chat_all_source","COMBAT",true),true)
  eq(f.renderedChat.filter,"COMBAT"); eq(#f.renderedChat.entries,3)
  assert(f.chatFilterCallback("ALL")); eq(#f.renderedChat.entries,3)
  eq(f.optionsActionCallback("chat_all_source","COMBAT",false),false)
  eq(f.savedChatSettings.all_sources.COMBAT,false); eq(#f.renderedChat.entries,0)
  output("The attack misses."); eq(f.chatStorageAppends,4); eq(#f.renderedChat.entries,0)
  assert(f.chatFilterCallback("COMBAT")); eq(#f.renderedChat.entries,4)
  assert(hud:reload()); eq(hud.settings.chat.all_sources.COMBAT,false)
  assert(f.chatFilterCallback("COMBAT"))
  eq(f.renderedChat.filter,"COMBAT"); eq(#f.renderedChat.entries,4); eq(f.chatStorageAppends,4)
  for index,line in ipairs(lines) do eq(f.renderedChat.entries[index].line,line) end
  assert(hud:shutdown()); DGHUD=nil
end)

local function withChatVisibilityRuntime(overrides,run)
  local previous=rawget(_G,"DGHUD")
  local f=fake(); local settings=Settings.resolve(require("defaults"),overrides)
  local hud=Main.new(f,settings)
  local ok,err=xpcall(function()
    DGHUD={user_settings=Settings.merge({},overrides or {}),controller=hud}
    assert(hud:start()); run(f,hud)
  end,debug.traceback)
  hud:shutdown(); rawset(_G,"DGHUD",previous)
  if not ok then error(err,0) end
end


test("WORLD capture is independent of main-console color toggles and ALL visibility",function()
  withChatVisibilityRuntime({chat={all_sources={WORLD=false}},colorization={enabled=false}},function(f,hud)
    local lines={"** Obatalla Ogoun just arrived in the world.","** Xlade Vespar has left the world.",
      "** Mael Soultis has left the world unexpectedly."}
    for index,enabled in ipairs({false,true,false}) do
      eq(hud:setColorizerEnabled(enabled),enabled)
      f.epochValue=100+index*4; f.triggers[hud.chat.trigger](lines[index])
      eq(f.chatStorageAppends,index); eq(#hud.chat:entries(),0)
      assert(hud.chat:setFilter("WORLD")); eq(#hud.chat:entries(),index)
      eq(hud.chat:entries()[index].category,"WORLD"); eq(hud.chat:entries()[index].line,lines[index])
      assert(hud.chat:setFilter("ALL"))
    end
    eq(hud.chat.history:entries("WORLD")[3].speaker,"Mael Soultis")
    eq(hud.chat.history:entries("WORLD")[3].message,"has left the world unexpectedly.")
  end)
end)

test("chat sounds route live staff messages once and options persist without changing other chat choices",function()
  withChatVisibilityRuntime({chat={personal_option="keep"}},function(f,hud)
    local played={}
    function f:playChatSound(id,volume) played[#played+1]={id=id,volume=volume}; return true end
    assert(hud.chat:onLine('[GM] Aeron: new staff alert'))
    eq(#played,1); eq(played[1].id,"staff"); eq(played[1].volume,60)
    eq(hud.chat:onLine('[GM] Aeron: new staff alert'),false); eq(#played,1)
    assert(hud.chat:setFilter("STAFF")); hud:refresh(); eq(#played,1)
    assert(hud.chat:onLine('Kaida says, "quiet room by default"')); eq(#played,1)
    eq(f.optionsActionCallback("chat_sound_enabled","STAFF",false),false)
    eq(f.savedChatSettings.sounds.tabs.STAFF.enabled,false); eq(DGHUD.user_settings.chat.sounds.tabs.STAFF.enabled,false)
    eq(f.optionsActionCallback("chat_sound_choice","STAFF","esp"),"esp")
    eq(f.optionsActionCallback("chat_sound_volume",nil,30),30)
    assert(f.optionsActionCallback("chat_sound_preview","STAFF","esp")); eq(#played,2); eq(played[2].id,"esp"); eq(played[2].volume,30)
    eq(hud.settings.chat.sounds.tabs.STAFF.enabled,false)
    eq(f.optionsActionCallback("chat_visibility",nil,false),false)
    eq(f.optionsActionCallback("chat_all_source","COMBAT",true),true)
    assert(f.chatOrderCallback({"STAFF","ALL","ROOM"}))
    eq(f.savedChatSettings.sounds.tabs.STAFF.enabled,false); eq(f.savedChatSettings.sounds.tabs.STAFF.sound,"esp"); eq(f.savedChatSettings.sounds.volume,30)
    eq(f.savedChatSettings.visible,false); eq(f.savedChatSettings.all_sources.COMBAT,true); eq(hud.settings.chat.personal_option,"keep")
    assert(hud:reload()); eq(#played,2); eq(hud.chat_sounds.config.tabs.STAFF.enabled,false)
    assert(hud.chat:onLine('[GM] Aeron: muted after reload')); eq(#played,2)
    f.failChatSettingsSave="disk full"
    local ok,err=f.optionsActionCallback("chat_sound_enabled","STAFF",true); eq(ok,nil); assert(err:find("disk full",1,true))
    eq(hud.settings.chat.sounds.tabs.STAFF.enabled,false); eq(DGHUD.user_settings.chat.sounds.tabs.STAFF.enabled,false)
    eq(f.optionsActionCallback("chat_sound_choice","STAFF","../../danger.wav"),nil)
    eq(f.optionsActionCallback("chat_sound_volume",nil,101),nil)
  end)
end)

test("standard LINK overrides legacy separate mode and preserves other chat preferences",function()
  withChatVisibilityRuntime({chat={capture_outgoing=false,combine_links=false,all_sources={MENTAL=false,STAFF=true}}},function(f,hud)
    eq(hud.chat.captureOutgoing,false); eq(hud.chat.linkCombined,true)
    assert(hud.chat:setFilter("PSYCIAN"))
    eq(hud.chat.filter,require("chat_channels").linkFilter); eq(hud.chat.linkCombined,true)
    assert(f.chatOrderCallback({require("chat_channels").linkFilter,"STAFF","ALL"}))
    eq(f.savedChatSettings.combined_tab_order[1],require("chat_channels").linkFilter)
    eq(f.optionsActionCallback("chat_visibility",nil,false),false)
    eq(f.optionsActionCallback("chat_all_source","ROOM",false),false)
    eq(f.optionsActionCallback("chat_sound_enabled","STAFF",false),false)
    eq(f.savedChatSettings.capture_outgoing,false); eq(f.savedChatSettings.combine_links,true)
    eq(f.savedChatSettings.all_sources.MENTAL,false)
    local changed,why=hud:setChatPreference("combine_links",false)
    eq(changed,nil); assert(why:find("standard",1,true))
    eq(hud.chat.filter,require("chat_channels").linkFilter); eq(hud.chat.linkCombined,true)
    assert(hud:reload())
    eq(hud.chat.captureOutgoing,false); eq(hud.chat.linkCombined,true)
    f.failChatSettingsSave="disk full"
    local ok,err=f.optionsActionCallback("chat_outgoing",nil,true)
    eq(ok,nil); assert(err:find("disk full",1,true))
    eq(hud.chat.captureOutgoing,false); eq(hud.settings.chat.capture_outgoing,false)
    f.failChatSettingsSave=nil
    eq(hud.chat.filter,"ALL"); eq(hud.chat.linkCombined,true)
  end)
end)

test("default LINK retains source settings custom categories and raw history across reload",function()
  withChatVisibilityRuntime({chat={capture_outgoing=false,combine_links=false,
    all_sources={MENTAL=false,PSYCIAN=false},sounds={volume=27,tabs={STAFF={enabled=false,sound="staff"}}}}},function(f,hud)
    local categories={"MENTAL","DRAGON","PSYCIAN","SECIAN","LINK","LINK VIEW"}
    for _,category in ipairs(categories) do assert(hud.chat:capture(category,"Synthetic "..category,{speaker="Tester"})) end
    eq(hud.chat.linkCombined,true); eq(#hud.chat.history.items,6)
    assert(hud.chat:setFilter(require("chat_channels").linkFilter)); eq(#hud.chat:entries(),4)
    assert(hud.chat:setFilter("LINK")); eq(#hud.chat:entries(),1); eq(hud.chat:entries()[1].category,"LINK")
    assert(hud.chat:setFilter("LINK VIEW")); eq(#hud.chat:entries(),1); eq(hud.chat:entries()[1].category,"LINK VIEW")
    assert(hud.chat:setFilter("ALL")); eq(#hud.chat:entries(),4)
    eq(hud.settings.chat.capture_outgoing,false); eq(hud.settings.chat.sounds.volume,27)
    eq(hud.settings.chat.sounds.tabs.STAFF.enabled,false)
    eq(f.optionsActionCallback("chat_visibility",nil,false),false)
    eq(f.savedChatSettings.capture_outgoing,false); eq(f.savedChatSettings.combine_links,true)
    assert(hud:reload())
    eq(hud.chat.linkCombined,true); eq(hud.chat.captureOutgoing,false); eq(#hud.chat.history.items,6)
    assert(hud.chat:setFilter(require("chat_channels").linkFilter)); eq(#hud.chat:entries(),4)
    assert(hud.chat:capture("LINK VIEW","Later personal message",{speaker="Tester"}))
    eq(hud.chat.linkCombined,true); eq(#hud.chat:entries(),4); eq(#hud.chat.history.items,7)
    for index,category in ipairs(categories) do eq(hud.chat.history.items[index].category,category) end
  end)
end)

test("outgoing observation stops at character exit even when GMCP still has a name",function()
  withChatVisibilityRuntime({},function(f,hud)
    function f:isCharacterActive() return true end
    hud:onCharacterEntry("Test")
    local before=#hud.chat.history.items
    assert(hud.chat:onOutgoing("contact Rath synthetic request"))
    eq(#hud.chat.history.items,before+1)
    hud:onCharacterExit("menu")
    eq(hud.chat:onOutgoing("contact Rath must not capture"),false)
    eq(#hud.chat.history.items,before+1)
  end)
end)

local function assertChatRuntimeUnchanged(f,hud,before)
  eq(hud.chat,before.chat); eq(hud.chat.history,before.history); eq(hud.chat.storage,before.storage)
  eq(hud.chat.trigger,before.trigger); eq(f.triggers[before.trigger],before.callback); eq(hud.chat.started,true)
  eq(f.lineTriggerCalls,before.registrations); eq(f:count(f.triggers),before.triggers); eq(f.loadRecentCalls,before.loads)
  eq(f.viewCreates,before.views); eq(hud.view,before.view); eq(hud.chat.filter,before.filter)
end

local function chatRuntimeSnapshot(f,hud)
  return {chat=hud.chat,history=hud.chat.history,storage=hud.chat.storage,trigger=hud.chat.trigger,callback=f.triggers[hud.chat.trigger],
    registrations=f.lineTriggerCalls,triggers=f:count(f.triggers),loads=f.loadRecentCalls,views=f.viewCreates,view=hud.view,filter=hud.chat.filter}
end

for _,route in ipairs({"Main API","Options callback"}) do
  test("chat visibility "..route.." saves both booleans and immediately resizes without restarting capture",function()
    withChatVisibilityRuntime({chat={tab_order={"STAFF","ALL","ROOM"},all_sources={ROOM=true,COMBAT=false},personal_option="keep"},personal="untouched"},function(f,hud)
      local toggle=route=="Main API" and function(wanted) return hud:setChatVisible(wanted) end or function(wanted) return f.optionsActionCallback("chat_visibility",nil,wanted) end
      assert(hud.chat:capture("ROOM","before hiding")); assert(hud.chat:setFilter("ROOM"))
      local before=chatRuntimeSnapshot(f,hud); local shown=hud.current_layout; local layouts=#f.layouts
      eq(f.viewChatVisible,true); assert(shown.chat_height>0)
      f.onChatSettingsSave=function(candidate)
        eq(candidate.visible,false); eq(hud.settings.chat.visible,true); eq(f.viewChatVisible,true); eq(#f.layouts,layouts)
      end
      local saved,err=toggle(false)
      eq(saved,false); eq(err,nil); eq(f.chatSettingsSaves,1); eq(f.savedChatSettings.visible,false)
      eq(hud.settings.chat.visible,false); eq(DGHUD.user_settings.chat.visible,false); eq(f.viewChatVisible,false)
      eq(f.savedChatSettings.tab_order[1],"STAFF"); eq(f.savedChatSettings.all_sources.COMBAT,false)
      eq(hud.settings.chat.enabled,true); eq(hud.settings.chat.personal_option,"keep"); eq(DGHUD.user_settings.personal,"untouched")
      assert(#f.layouts>layouts); eq(hud.current_layout.chat_height,0); eq(hud.current_layout.console_top,hud.current_layout.header_height)
      assert(hud.current_layout.console_top<shown.console_top); eq(f.set_borders[2],hud.current_layout.console_top)
      assertChatRuntimeUnchanged(f,hud,before); eq(hud.chat:entries()[1].message,"before hiding")
      f.triggers[before.trigger]('Ocinaiya says, "captured while hidden."')
      eq(#hud.chat:entries(),2); eq(hud.chat:entries()[2].message,"captured while hidden."); eq(f.chatStorageAppends,2)
      layouts=#f.layouts
      f.onChatSettingsSave=function(candidate)
        eq(candidate.visible,true); eq(hud.settings.chat.visible,false); eq(f.viewChatVisible,false); eq(#f.layouts,layouts)
      end
      saved,err=toggle(true)
      eq(saved,true); eq(err,nil); eq(f.chatSettingsSaves,2); eq(f.savedChatSettings.visible,true)
      eq(hud.settings.chat.visible,true); eq(DGHUD.user_settings.chat.visible,true); eq(f.viewChatVisible,true)
      assert(#f.layouts>layouts); eq(hud.current_layout.chat_height,shown.chat_height); eq(f.set_borders[2],shown.console_top)
      assertChatRuntimeUnchanged(f,hud,before); eq(#hud.chat:entries(),2); eq(f.chatStorageAppends,2)
    end)
  end)

  test("failed chat visibility "..route.." preserves the prior state in both directions",function()
    for _,prior in ipairs({false,true}) do
      withChatVisibilityRuntime({chat={visible=prior,tab_order={"STAFF","ALL"},all_sources={ROOM=true,COMBAT=false},personal_option="keep"}},function(f,hud)
        assert(f:saveChatSettings(hud.settings.chat)); assert(hud.chat:capture("ROOM","retained after failure"))
        local before=chatRuntimeSnapshot(f,hud); local settings,user,saved=hud.settings.chat,DGHUD.user_settings.chat,f.savedChatSettings
        local layout=hud.current_layout; local layouts,sets,renders=#f.layouts,f.chatVisibilitySets,f.chatRenders
        local borders=table.concat(f.set_borders,",")
        f.failChatSettingsSave="disk full"
        f.onChatSettingsSave=function(candidate)
          eq(candidate.visible,not prior); eq(settings.visible,prior); eq(user.visible,prior); eq(f.viewChatVisible,prior); eq(#f.layouts,layouts)
        end
        local result,err
        if route=="Main API" then result,err=hud:setChatVisible(not prior) else result,err=f.optionsActionCallback("chat_visibility",nil,not prior) end
        eq(result,nil); assert(tostring(err):find("disk full",1,true))
        eq(hud.settings.chat,settings); eq(settings.visible,prior); eq(DGHUD.user_settings.chat,user); eq(user.visible,prior)
        eq(f.savedChatSettings,saved); eq(saved.visible,prior); eq(saved.tab_order[1],"STAFF"); eq(saved.all_sources.COMBAT,false)
        eq(settings.tab_order[1],"STAFF"); eq(settings.all_sources.COMBAT,false); eq(settings.personal_option,"keep")
        eq(f.viewChatVisible,prior); eq(f.chatVisibilitySets,sets); eq(hud.current_layout,layout); eq(#f.layouts,layouts)
        eq(table.concat(f.set_borders,","),borders); eq(f.chatRenders,renders); eq(#hud.chat:entries(),1)
        eq(hud.chat:entries()[1].message,"retained after failure"); assertChatRuntimeUnchanged(f,hud,before)
      end)
    end
  end)
end

test("hidden chat tab reorders and ALL source saves retain visibility and reject failed changes",function()
  withChatVisibilityRuntime({chat={visible=false,tab_order={"ALL","ROOM","STAFF"},all_sources={ROOM=true,COMBAT=false}}},function(f,hud)
    assert(hud.chat:capture("ROOM","kept while hidden"))
    local before=chatRuntimeSnapshot(f,hud); local layout=hud.current_layout; local layouts=#f.layouts
    local order={"STAFF","ALL","ROOM"}; assert(f.chatOrderCallback(order))
    eq(f.chatSettingsSaves,1); eq(f.savedChatSettings.visible,false); eq(f.savedChatSettings.combined_tab_order[1],"STAFF"); eq(f.savedChatSettings.all_sources.COMBAT,false)
    eq(f.optionsActionCallback("chat_all_source","COMBAT",true),true)
    eq(f.chatSettingsSaves,2); eq(f.savedChatSettings.visible,false); eq(f.savedChatSettings.combined_tab_order[1],"STAFF"); eq(f.savedChatSettings.all_sources.COMBAT,true)
    eq(f.optionsActionCallback("chat_all_source","ROOM",false),false)
    eq(f.chatSettingsSaves,3); eq(f.savedChatSettings.visible,false); eq(f.savedChatSettings.all_sources.ROOM,false)
    local saved=f.savedChatSettings; local sources=hud.settings.chat.all_sources; local acceptedOrder=hud.settings.chat.combined_tab_order
    eq(table.concat(acceptedOrder,","),table.concat(order,","))
    f.failChatSettingsSave="disk full"
    local result,err=f.chatOrderCallback({"ROOM","ALL","STAFF"})
    eq(result,nil); assert(tostring(err):find("disk full",1,true)); eq(hud.settings.chat.combined_tab_order,acceptedOrder); eq(DGHUD.user_settings.chat.combined_tab_order,acceptedOrder)
    result,err=f.optionsActionCallback("chat_all_source","ROOM",true)
    eq(result,nil); assert(tostring(err):find("disk full",1,true)); eq(hud.settings.chat.all_sources,sources); eq(sources.ROOM,false)
    eq(DGHUD.user_settings.chat.all_sources.ROOM,false); eq(f.viewChatAllSources.ROOM,false); eq(f.savedChatSettings,saved)
    eq(hud.settings.chat.visible,false); eq(DGHUD.user_settings.chat.visible,false); eq(f.viewChatVisible,false)
    eq(hud.current_layout,layout); eq(#f.layouts,layouts); assertChatRuntimeUnchanged(f,hud,before)
    assert(hud.chat:setFilter("ROOM")); eq(hud.chat:entries()[1].message,"kept while hidden")
  end)
end)

test("hidden chat startup and resize retain capture and restore history when shown",function()
  withChatVisibilityRuntime({chat={visible=false}},function(f,hud)
    eq(hud.settings.chat.enabled,true); eq(f.viewChatVisible,false); eq(hud.current_layout.chat_height,0)
    eq(hud.current_layout.console_top,hud.current_layout.header_height)
    assert(hud.chat:capture("ROOM","captured from hidden startup"))
    local before=chatRuntimeSnapshot(f,hud)
    for _,size in ipairs({{760,700},{1000,650},{1920,1080}}) do
      f.width,f.height=size[1],size[2]; f.callbacks["sysWindowResizeEvent"]()
      eq(hud.current_layout.chat_height,0); eq(f.set_borders[2],hud.current_layout.header_height); eq(f.viewChatVisible,false)
      assertChatRuntimeUnchanged(f,hud,before)
    end
    eq(f.chatSettingsSaves,nil); eq(f.optionsActionCallback("chat_visibility",nil,true),true)
    assert(hud.current_layout.chat_height>0); eq(hud.chat:entries()[1].message,"captured from hidden startup")
    eq(f.renderedChat.entries[1].message,"captured from hidden startup"); assertChatRuntimeUnchanged(f,hud,before)
  end)
end)


-- Exercise the actual entry script, settings resolver, and Main lifecycle without
-- loading Mudlet widgets or touching a profile's persisted files.
local function withChatVisibilityEntry(persisted,run)
  local savedGlobal,savedHome,savedTimer=rawget(_G,"DGHUD"),rawget(_G,"getMudletHomeDir"),rawget(_G,"tempTimer")
  local savedLoaded,savedPreload={},{}
  for name,value in pairs(package.loaded) do savedLoaded[name]=value end
  local f=fake(); f.savedChatSettings=Settings.merge({},persisted)
  local defaults=Settings.merge(require("defaults"),{view_contract=string.rep("a",64)})
  local Updater=require("updater")
  local stubs={
    defaults=function() return defaults end,
    settings=function() return Settings end,
    main=function() return Main end,
    updater=function() return Updater end,
    chat_storage=function() return {mudletApi=function() return {} end} end,
    mudlet_adapter=function() return {
      new=function() return f end,
      loadChatSettings=function() f.chatSettingsLoads=(f.chatSettingsLoads or 0)+1; return MudletAdapter.chatSettingsSnapshot(f.savedChatSettings) end,
    } end,
  }
  for name,loader in pairs(stubs) do savedPreload[name]=package.preload[name]; package.preload[name]=loader end
  local ok,err=xpcall(function()
    DGHUD=nil; getMudletHomeDir=function() return "/profile" end; tempTimer=nil
    run(f,defaults)
  end,debug.traceback)
  if DGHUD and DGHUD.shutdown then pcall(DGHUD.shutdown) end
  for name in pairs(package.loaded) do if savedLoaded[name]==nil then package.loaded[name]=nil end end
  for name,value in pairs(savedLoaded) do package.loaded[name]=value end
  for name in pairs(stubs) do package.preload[name]=savedPreload[name] end
  rawset(_G,"DGHUD",savedGlobal); rawset(_G,"getMudletHomeDir",savedHome); rawset(_G,"tempTimer",savedTimer)
  if not ok then error(err,0) end
end


do
  local function sameSizeState(actual,expected)
    eq(type(actual),type(expected))
    if type(expected)~="table" then eq(actual,expected); return end
    for key,value in pairs(expected) do sameSizeState(actual[key],value) end
    for key in pairs(actual) do assert(expected[key]~=nil,"unexpected state key "..tostring(key)) end
  end
  local function sizeActivity(f,hud)
    return {runtime=chatRuntimeSnapshot(f,hud),next=f.next,timers=Settings.merge({},f.timers),
      clockTimers=Settings.merge({},f.clockTimers),events=Settings.merge({},f.events),aliases=Settings.merge({},f.aliases),
      killed=Settings.merge({},f.killed),history=Settings.merge({},hud.chat.history.items),appends=f.chatStorageAppends,
      sends=#(f.sentCommands or {}),sounds=f.sizeSounds or 0,outgoing=hud.chat.outgoing,outgoingEvent=hud.chat.outgoingEvent,
      capture=hud.chat.captureOutgoing,allSources=Settings.merge({},hud.chat.allSources),soundConfig=Settings.merge({},hud.chat_sounds.config)}
  end
  local function sameSizeActivity(f,hud,before)
    assertChatRuntimeUnchanged(f,hud,before.runtime)
    eq(f.next,before.next); sameSizeState(f.timers,before.timers); sameSizeState(f.clockTimers,before.clockTimers)
    sameSizeState(f.events,before.events); sameSizeState(f.aliases,before.aliases); sameSizeState(f.killed,before.killed)
    sameSizeState(hud.chat.history.items,before.history); eq(f.chatStorageAppends,before.appends)
    eq(#(f.sentCommands or {}),before.sends); eq(f.sizeSounds or 0,before.sounds)
    eq(hud.chat.outgoing,before.outgoing); eq(hud.chat.outgoingEvent,before.outgoingEvent); eq(hud.chat.captureOutgoing,before.capture)
    sameSizeState(hud.chat.allSources,before.allSources); sameSizeState(hud.chat_sounds.config,before.soundConfig)
  end

  for _,route in ipairs({"Main API","Options callback"}) do
    test("chat size "..route.." saves before presentation changes and preserves capture history and preferences",function()
      for _,capture in ipairs({false,true}) do
        withChatVisibilityRuntime({chat={capture_outgoing=capture,all_sources={ROOM=false,COMBAT=true},
          sounds={volume=30,tabs={STAFF={enabled=false,sound="staff"}}},personal_option="keep"},personal="untouched"},function(f,hud)
          function f:playChatSound() self.sizeSounds=(self.sizeSounds or 0)+1; return true end
          assert(hud.chat:capture("ROOM","synthetic retained room"))
          assert(hud.chat:capture("COMBAT","synthetic retained combat")); assert(hud.chat:setFilter("ROOM"))
          local before=sizeActivity(f,hud)
          local change=route=="Main API" and function(wanted) return hud:setChatHeight(wanted) end
            or function(wanted) return f.optionsActionCallback("chat_height",nil,wanted) end
          local saves=f.chatSettingsSaves or 0
          for index,wanted in ipairs({"compact","large",80,"417.5",600,"normal","reset"}) do
            local priorChat=Settings.merge({},hud.settings.chat)
            local priorUser=Settings.merge({},DGHUD.user_settings)
            local priorLayout=hud.current_layout; local layouts=#f.layouts; local priorView=f.viewChatSize and Settings.merge({},f.viewChatSize)
            f.onChatSettingsSave=function(candidate)
              sameSizeState(hud.settings.chat,priorChat); sameSizeState(DGHUD.user_settings,priorUser)
              eq(hud.current_layout,priorLayout); eq(#f.layouts,layouts); sameSizeState(f.viewChatSize,priorView)
              eq(candidate.personal_option,"keep"); eq(candidate.capture_outgoing,capture)
              eq(candidate.all_sources.ROOM,false); eq(candidate.all_sources.COMBAT,true)
            end
            local result,err=change(wanted)
            assert(result,err); eq(result,true); eq(err,nil); eq(f.chatSettingsSaves,saves+index)
            local mode=tonumber(wanted) and "custom" or (wanted=="reset" and "normal" or wanted)
            local pixels=mode=="custom" and require("chat_size").clamp(wanted) or nil
            eq(hud.settings.chat.size_mode,mode); eq(hud.settings.chat.height_pixels,pixels)
            eq(DGHUD.user_settings.chat.size_mode,mode); eq(DGHUD.user_settings.chat.height_pixels,pixels)
            eq(f.savedChatSettings.size_mode,mode); eq(f.savedChatSettings.height_pixels,pixels)
            eq(f.viewChatSize.mode,mode); eq(f.viewChatSize.pixels,pixels)
            eq(hud.current_layout.chat_size_mode,mode)
            eq(hud.current_layout.chat_height,pixels or ({compact=120,normal=240,large=320})[mode])
            eq(f.set_borders[2],hud.current_layout.console_top); assert(#f.layouts>layouts)
            eq(hud.settings.chat.personal_option,"keep"); eq(DGHUD.user_settings.personal,"untouched")
            sameSizeActivity(f,hud,before); eq(hud.chat:entries()[1].message,"synthetic retained room")
          end
        end)
      end
    end)

    test("chat size "..route.." contains unavailable false nil and throwing persistence without changing state",function()
      for _,failure in ipairs({"missing","false","nil","throw"}) do
        for _,prior in ipairs({{size_mode="custom",height_pixels=321},{size_mode="large"}}) do
          withChatVisibilityRuntime({chat=Settings.merge(prior,{visible=false,capture_outgoing=false,
            all_sources={ROOM=false,COMBAT=true},personal_option="keep"})},function(f,hud)
            assert(f:saveChatSettings(hud.settings.chat)); assert(hud.chat:capture("ROOM","synthetic failure history"))
            assert(hud.chat:setFilter("ROOM"))
            local before=sizeActivity(f,hud)
            local chat,user,saved=hud.settings.chat,DGHUD.user_settings,f.savedChatSettings
            local values,userValues=Settings.merge({},chat),Settings.merge({},user)
            local layout,layouts,renders=hud.current_layout,#f.layouts,f.chatRenders
            local viewSize=f.viewChatSize and Settings.merge({},f.viewChatSize); local borders=table.concat(f.set_borders,",")
            if failure=="missing" then f.saveChatSettings=nil
            else
              f.saveChatSettings=function()
                if failure=="throw" then error("synthetic save failure") end
                if failure=="false" then return false,"synthetic save failure" end
                return nil,"synthetic save failure"
              end
            end
            local result,err
            if route=="Main API" then result,err=hud:setChatHeight("normal")
            else result,err=f.optionsActionCallback("chat_height",nil,"normal") end
            eq(result,nil); eq(type(err),"string"); assert(#err>0)
            eq(hud.settings.chat,chat); sameSizeState(chat,values); eq(DGHUD.user_settings,user); sameSizeState(user,userValues)
            eq(f.savedChatSettings,saved); eq(hud.current_layout,layout); eq(#f.layouts,layouts); eq(f.chatRenders,renders)
            sameSizeState(f.viewChatSize,viewSize); eq(table.concat(f.set_borders,","),borders)
            sameSizeActivity(f,hud,before); eq(hud.chat:entries()[1].message,"synthetic failure history")
          end)
        end
      end
    end)
  end

  test("invalid runtime chat sizes are rejected before persistence or presentation changes",function()
    withChatVisibilityRuntime({chat={size_mode="custom",height_pixels=321}},function(f,hud)
      local before=sizeActivity(f,hud); local layout=hud.current_layout
      local settings=Settings.merge({},hud.settings); local user=Settings.merge({},DGHUD.user_settings)
      local saves=f.chatSettingsSaves or 0; local renders=f.chatRenders; local layouts=#f.layouts
      for _,invalid in ipairs({79.9,600.1,math.huge,-math.huge,0/0,"80px","bad",false,{}}) do
        local result,err=f.optionsActionCallback("chat_height",nil,invalid)
        eq(result,nil); eq(type(err),"string")
      end
      eq(hud:setChatHeight(nil),nil); eq(f.chatSettingsSaves or 0,saves); eq(f.chatRenders,renders); eq(#f.layouts,layouts)
      eq(hud.current_layout,layout); sameSizeState(hud.settings,settings); sameSizeState(DGHUD.user_settings,user)
      sameSizeActivity(f,hud,before)
    end)
  end)

  test("custom runtime height survives short window resizing hidden capture and other chat settings saves",function()
    withChatVisibilityRuntime({chat={visible=false,capture_outgoing=false}},function(f,hud)
      assert(hud:setChatHeight(577)); local saves=f.chatSettingsSaves
      for _,size in ipairs({{320,260},{760,150},{800,408},{1399,700},{1920,1080}}) do
        f.width,f.height=size[1],size[2]; f.callbacks.sysWindowResizeEvent()
        eq(hud.current_layout.chat_requested_height,577); eq(hud.current_layout.chat_height,0)
        eq(hud.settings.chat.height_pixels,577); eq(f.savedChatSettings.height_pixels,577); eq(f.chatSettingsSaves,saves)
      end
      assert(hud.chat:capture("ROOM","synthetic hidden resize")); eq(hud:setChatVisible(true),true)
      eq(hud.current_layout.chat_height,577); eq(hud.chat:entries()[1].message,"synthetic hidden resize")
      eq(hud:setChatAllSource("COMBAT",true),true); eq(f.savedChatSettings.height_pixels,577)
      assert(f.chatOrderCallback({"STAFF","ALL","ROOM"})); eq(f.savedChatSettings.height_pixels,577)
      eq(hud:setChatSoundVolume(35),35); eq(f.savedChatSettings.height_pixels,577)
      eq(hud:setChatPreference("capture_outgoing",true),true); eq(f.savedChatSettings.height_pixels,577)
      eq(hud:setChatVisible(false),false); eq(f.savedChatSettings.height_pixels,577)
      assert(hud:setChatHeight("reset"))
      eq(f.savedChatSettings.size_mode,"normal"); eq(f.savedChatSettings.height_pixels,nil)
      eq(f.savedChatSettings.visible,false); eq(f.savedChatSettings.capture_outgoing,true)
      eq(f.savedChatSettings.all_sources.COMBAT,true); eq(f.savedChatSettings.sounds.volume,35)
      eq(f.savedChatSettings.combined_tab_order[1],"STAFF")
    end)
  end)

  test("custom chat size persists through entry reload character changes update handoff and a cold start",function()
    local combinedOrder={"ROOM",require("chat_channels").linkFilter,"STAFF","ALL"}
    withChatVisibilityEntry({tab_order={"STAFF","ALL","ROOM"},size_mode="custom",height_pixels=417,
      combined_tab_order=combinedOrder,all_sources={COMBAT=false},capture_outgoing=false},function(f,defaults)
      local function assertCombinedOrder()
        local expected=table.concat(combinedOrder,",")
        eq(table.concat(DGHUD.settings.chat.combined_tab_order,","),expected)
        eq(table.concat(DGHUD.user_settings.chat.combined_tab_order,","),expected)
        eq(table.concat(f.savedChatSettings.combined_tab_order,","),expected)
      end
      dofile("src/entry.lua")
      assertCombinedOrder()
      local controller=DGHUD.controller
      eq(controller.current_layout.chat_requested_height,417); eq(controller.current_layout.chat_height,417)
      assert(controller.chat:capture("ROOM","synthetic survives sizing")); assert(controller.chat:setFilter("ROOM"))
      assert(controller:setChatHeight(577)); eq(DGHUD.user_settings.chat.height_pixels,577)
      assertCombinedOrder()
      f.gmcp={Char={Status={name="Synthetic",surname="Resize"},Vitals={hp=1,hp_max=1}}}
      f.callbacks["gmcp.Char.Status"]()
      eq(controller.settings.chat.height_pixels,577); eq(f.savedChatSettings.height_pixels,577)
      assert(DGHUD.reload()); eq(DGHUD.controller,controller); eq(controller.current_layout.chat_requested_height,577)
      assertCombinedOrder()
      assert(controller.chat:setFilter("ROOM")); eq(controller.chat:entries()[1].message,"synthetic survives sizing")
      local appends=f.chatStorageAppends
      assert(MudletAdapter.markUpdateHandoff(DGHUD,defaults.view_schema,defaults.view_contract))
      dofile("src/entry.lua")
      local replacement=DGHUD.controller; assert(replacement~=controller)
      assertCombinedOrder()
      eq(replacement.settings.chat.height_pixels,577); eq(replacement.current_layout.chat_height,577)
      eq(replacement.chat.filter,"ROOM"); eq(replacement.chat:entries()[1].message,"synthetic survives sizing")
      eq(f.chatStorageAppends,appends)
      assert(DGHUD.shutdown()); DGHUD=nil
      dofile("src/entry.lua")
      eq(DGHUD.settings.chat.size_mode,"custom"); eq(DGHUD.settings.chat.height_pixels,577)
      eq(DGHUD.controller.current_layout.chat_height,577); eq(f.chatStorageAppends,appends)
      eq(DGHUD.settings.chat.capture_outgoing,false)
      assertCombinedOrder()
    end)
  end)
end

test("MENTAL settings snapshot round trips canonical tabs and independent OFF choices",function()
  local old={visible=false,tab_order={"STAFF","CONTACT","ESP","ALL","DRAGON"},all_sources={ESP=false,CONTACT=false,COMBAT=true}}
  local first=assert(MudletAdapter.chatSettingsSnapshot(old))
  eq(table.concat(first.tab_order,","),"STAFF,MENTAL,ALL,DRAGON")
  eq(first.all_sources.MENTAL,false); eq(first.all_sources.PSYCIAN,false)
  eq(first.all_sources.ESP,nil); eq(first.all_sources.CONTACT,nil)
  eq(old.all_sources.ESP,false); eq(old.tab_order[2],"CONTACT")
  first.all_sources.PSYCIAN=true
  local cold=assert(MudletAdapter.chatSettingsSnapshot(first))
  eq(cold.visible,false); eq(cold.all_sources.MENTAL,false); eq(cold.all_sources.PSYCIAN,true); eq(cold.all_sources.COMBAT,true)
  eq(table.concat(cold.tab_order,","),table.concat(first.tab_order,","))
end)

test("WORLD settings snapshot keeps explicit false and defaults older source preferences to true",function()
  local order={"STAFF","ALL","ROOM","PRIVATE","ESP","DRAGON","CONTACT","COMBAT","WORLD"}
  local snapshot=assert(MudletAdapter.chatSettingsSnapshot({tab_order=order,all_sources={WORLD=false,COMBAT=false,ROOM=true}}))
  eq(snapshot.all_sources.WORLD,false); eq(snapshot.all_sources.COMBAT,false); eq(snapshot.all_sources.ROOM,true)
  eq(table.concat(snapshot.tab_order,","),table.concat(require("chat_channels").tabOrder(order),","))
  snapshot.tab_order[1]="WORLD"; eq(order[1],"STAFF")
  local legacy=assert(MudletAdapter.chatSettingsSnapshot({tab_order={"STAFF","ALL","ROOM"},all_sources={COMBAT=false}}))
  eq(legacy.all_sources.WORLD,true); eq(legacy.all_sources.COMBAT,false)
  for _,value in ipairs({"false",0,1,{}}) do
    local result,err=MudletAdapter.chatSettingsSnapshot({tab_order={"ALL","WORLD"},all_sources={WORLD=value}})
    eq(result,nil); eq(err,"ALL tab source values must be booleans")
  end
end)

test("WORLD hidden-from-ALL choice survives entry reload character changes and upgrade without losing captures",function()
  local order={"STAFF","ALL","ROOM","PRIVATE","ESP","DRAGON","CONTACT","COMBAT","WORLD"}
  withChatVisibilityEntry({tab_order=order,all_sources={WORLD=false,COMBAT=false}},function(f,defaults)
    dofile("src/entry.lua")
    eq(DGHUD.settings.chat.all_sources.WORLD,false); eq(f.viewChatAllSources.WORLD,false)
    eq(table.concat(DGHUD.settings.chat.tab_order,","),table.concat(require("chat_channels").tabOrder(order),","))
    local controller=DGHUD.controller
    f.triggers[controller.chat.trigger]("** Obatalla Ogoun just arrived in the world.")
    eq(#controller.chat:entries(),0); assert(DGHUD.chat.setFilter("WORLD"))
    eq(controller.chat:entries()[1].speaker,"Obatalla Ogoun")
    eq(controller.chat:entries()[1].message,"just arrived in the world.")
    local loads,appends=f.loadRecentCalls,f.chatStorageAppends
    f.gmcp={Char={Status={name="Gia",surname="Afari"},Vitals={hp=1,hp_max=1}}}
    f.callbacks["gmcp.Char.Status"]()
    eq(controller.chat:entries()[1].speaker,"Obatalla Ogoun"); eq(f.loadRecentCalls,loads)
    assert(DGHUD.reload()); eq(DGHUD.controller,controller)
    -- An ordinary reload resets the selected filter to ALL, not the history.
    assert(DGHUD.chat.setFilter("WORLD")); eq(controller.chat:entries()[1].speaker,"Obatalla Ogoun")
    eq(DGHUD.settings.chat.all_sources.WORLD,false); eq(f.chatStorageAppends,appends)
    local lease=MudletAdapter.markUpdateHandoff(DGHUD,defaults.view_schema,defaults.view_contract)
    assert(lease); dofile("src/entry.lua")
    local replacement=DGHUD.controller
    eq(replacement==controller,false); eq(replacement.chat.filter,"WORLD")
    eq(replacement.chat:entries()[1].speaker,"Obatalla Ogoun"); eq(f.chatStorageAppends,appends)
    eq(DGHUD.settings.chat.all_sources.WORLD,false); eq(f.viewChatAllSources.WORLD,false)
    f.epochValue=104
    f.triggers[replacement.chat.trigger]("** Xlade Vespar has left the world unexpectedly.")
    eq(#replacement.chat:entries(),2); eq(replacement.chat:entries()[2].speaker,"Xlade Vespar")
    eq(replacement.chat:entries()[2].message,"has left the world unexpectedly.")
    eq(replacement.chat:entries()[2].character,"Gia Afari")
    assert(DGHUD.chat.setFilter("ALL")); eq(#replacement.chat:entries(),0)
    eq(f.optionsActionCallback("chat_all_source","WORLD",true),true); eq(#replacement.chat:entries(),2)
    eq(f.savedChatSettings.all_sources.WORLD,true)
    eq(f.optionsActionCallback("chat_all_source","WORLD",false),false); eq(#replacement.chat:entries(),0)
    eq(f.savedChatSettings.all_sources.WORLD,false)
    assert(DGHUD.chat.setFilter("WORLD")); eq(#replacement.chat:entries(),2)
  end)
end)

test("entry WORLD default remains on for legacy settings without reordering saved tabs",function()
  local order={"STAFF","ALL","ROOM","PRIVATE","ESP","DRAGON","CONTACT","COMBAT"}
  withChatVisibilityEntry({tab_order=order,all_sources={COMBAT=false}},function(f)
    dofile("src/entry.lua")
    eq(DGHUD.settings.chat.all_sources.WORLD,true); eq(f.viewChatAllSources.WORLD,true)
    for index,tab in ipairs(require("chat_channels").tabOrder(order)) do eq(DGHUD.settings.chat.tab_order[index],tab) end
    f.triggers[DGHUD.controller.chat.trigger]("** Xlade Vespar just arrived in the world.")
    eq(#DGHUD.controller.chat:entries(),1); eq(DGHUD.controller.chat:entries()[1].category,"WORLD")
    eq(f.chatSettingsSaves,nil)
  end)
end)

test("entry upgrade carries all eleven full source buckets including hidden WORLD without truncation",function()
  withChatVisibilityEntry({tab_order={"WORLD","STAFF","ALL"},all_sources={WORLD=false,COMBAT=false}},function(f,defaults)
    local categories={"WORLD","ROOM","WHISPER","ESP","DRAGON","SECIAN","CONTACT","STAFF","COMBAT","ALL","CUSTOM_FIXTURE"}
    f.chatEntries={}
    for _,category in ipairs(categories) do
      for index=1,1000 do
        local message="fixture-"..category.."-"..index
        f.chatEntries[#f.chatEntries+1]={schema=1,timestamp="2026-10-04T12:00:00Z",character="Dace Alterac",
          category=category,message=message,line=message,source="custom",speaker=category=="WORLD" and "Traveler-"..index or nil}
      end
    end
    dofile("src/entry.lua"); assert(DGHUD.chat.setFilter("WORLD"))
    local retiring=DGHUD.controller; eq(#retiring.chat.history.items,11000); eq(#retiring.chat:entries(),1000)
    local appends,loads=f.chatStorageAppends or 0,f.loadRecentCalls
    assert(MudletAdapter.markUpdateHandoff(DGHUD,defaults.view_schema,defaults.view_contract))
    dofile("src/entry.lua")
    local replacement=DGHUD.controller
    eq(replacement==retiring,false); eq(#replacement.chat.history.items,11000); eq(replacement.chat.filter,"WORLD")
    eq(#replacement.chat:entries(),1000); eq(replacement.chat:entries()[1].speaker,"Traveler-1")
    eq(replacement.chat:entries()[1000].speaker,"Traveler-1000")
    -- ALL is the aggregate filter, while ALL-source notices own a separate
    -- retention bucket. Count that bucket directly instead of filtering ALL.
    eq(#replacement.chat.history:entries("ALL"),11000)
    local counts={}
    for _,entry in ipairs(replacement.chat.history.items) do counts[entry.category]=(counts[entry.category] or 0)+1 end
    for _,category in ipairs(categories) do
      eq(counts[category],1000)
      if category~="ALL" then eq(#replacement.chat.history:entries(category),(category=="ESP" or category=="CONTACT") and 2000 or 1000) end
    end
    eq(DGHUD.settings.chat.all_sources.WORLD,false); eq(f.loadRecentCalls,loads)
    eq(f.chatStorageAppends or 0,appends)
  end)
end)

test("entry and upgrade keep saved chat alert choices and do not replay sounds",function()
  local sounds={volume=40,tabs={STAFF={enabled=false,sound="dragon"},ROOM={enabled=true,sound="private"}}}
  withChatVisibilityEntry({visible=true,tab_order={"STAFF","ALL"},sounds=sounds},function(f)
    local count=0; function f:playChatSound() count=count+1; return true end
    dofile("src/entry.lua")
    eq(DGHUD.settings.chat.sounds.tabs.STAFF.enabled,false); eq(DGHUD.settings.chat.sounds.tabs.STAFF.sound,"dragon")
    eq(DGHUD.settings.chat.sounds.tabs.ROOM.enabled,true); eq(DGHUD.settings.chat.sounds.volume,40)
    assert(DGHUD.chat.capture("ROOM","one new line")); eq(count,1)
    assert(DGHUD.reload()); eq(count,1)
    dofile("src/entry.lua"); eq(count,1)
    eq(DGHUD.controller.chat_sounds.config.tabs.STAFF.enabled,false); eq(DGHUD.settings.chat.sounds.volume,40)
    eq(#DGHUD.controller.chat.history:entries("ALL"),1)
  end)
end)

test("entry loads persisted hidden chat and public reload keeps it hidden with history",function()
  withChatVisibilityEntry({visible=false,tab_order={"STAFF","ALL","ROOM"},all_sources={ROOM=true,COMBAT=false}},function(f)
    DGHUD={user_settings={personal="untouched",chat={visible=true,personal_option="keep"}}}
    dofile("src/entry.lua")
    eq(DGHUD.user_settings.chat.visible,false); eq(DGHUD.settings.chat.visible,false); eq(f.viewChatVisible,false)
    eq(DGHUD.controller.current_layout.chat_height,0); eq(DGHUD.settings.chat.enabled,true)
    eq(DGHUD.settings.chat.tab_order[1],"STAFF"); eq(DGHUD.settings.chat.all_sources.COMBAT,false)
    eq(DGHUD.settings.chat.personal_option,"keep"); eq(DGHUD.settings.personal,"untouched")
    assert(DGHUD.chat.capture("ROOM","kept across hidden reload"))
    local controller=DGHUD.controller; local trigger=controller.chat.trigger; local triggers=f:count(f.triggers)
    assert(DGHUD.reload())
    eq(DGHUD.controller,controller); eq(DGHUD.settings.chat.visible,false); eq(DGHUD.updater.settings.chat.visible,false)
    eq(f.viewChatVisible,false); eq(controller.current_layout.chat_height,0); eq(f.triggers[trigger],nil)
    eq(f:count(f.triggers),triggers); eq(controller.chat:entries()[1].message,"kept across hidden reload")
    eq(f.chatStorageAppends,1); eq(f.chatSettingsSaves,nil)
    eq(f.optionsActionCallback("chat_visibility",nil,true),true); assert(DGHUD.reload())
    eq(DGHUD.settings.chat.visible,true); eq(f.viewChatVisible,true); assert(controller.current_layout.chat_height>0)
    eq(f.optionsActionCallback("chat_visibility",nil,false),false); assert(DGHUD.reload())
    eq(DGHUD.settings.chat.visible,false); eq(f.viewChatVisible,false); eq(controller.current_layout.chat_height,0)
    eq(controller.chat:entries()[1].message,"kept across hidden reload"); eq(f.chatStorageAppends,1); eq(f.chatSettingsSaves,2)
  end)
end)

test("entry upgrades legacy chat preferences without visibility to shown capture",function()
  withChatVisibilityEntry({tab_order={"STAFF","ALL"},all_sources={COMBAT=false}},function(f)
    dofile("src/entry.lua")
    eq(DGHUD.settings.chat.visible,true); eq(f.viewChatVisible,true); eq(DGHUD.settings.chat.enabled,true)
    assert(DGHUD.controller.current_layout.chat_height>0); eq(DGHUD.settings.chat.tab_order[1],"STAFF")
    eq(DGHUD.settings.chat.all_sources.COMBAT,false); eq(f.chatSettingsSaves,nil)
    assert(DGHUD.chat.capture("ROOM","legacy capture still active")); eq(#DGHUD.controller.chat:entries(),1)
  end)
end)

for _,reuse in ipairs({true,false}) do
  test("entry upgrade honors persisted hidden chat with a "..(reuse and "reused" or "rebuilt").." view",function()
    withChatVisibilityEntry({visible=false,tab_order={"STAFF","ALL"},all_sources={ROOM=true,COMBAT=false}},function(f,defaults)
      dofile("src/entry.lua")
      assert(DGHUD.chat.capture("QUEST","kept through hidden upgrade")); assert(DGHUD.chat.setFilter("QUEST"))
      local retiring=DGHUD.controller; local view=retiring.view; local trigger=retiring.chat.trigger
      local triggers,loads,appends=f:count(f.triggers),f.loadRecentCalls,f.chatStorageAppends
      -- A stale live preference and view must not override the saved false.
      DGHUD.user_settings.chat.visible=true; view:setChatVisible(true)
      if not reuse then defaults.view_contract=string.rep("c",64) end
      local lease=MudletAdapter.markUpdateHandoff(DGHUD,defaults.view_schema,defaults.view_contract)
      eq(lease~=nil,reuse)
      dofile("src/entry.lua")
      local replacement=DGHUD.controller
      eq(replacement==retiring,false); eq(replacement.view==view,reuse); eq(f.viewCreates,reuse and 1 or 2)
      eq(f.viewAdoptions or 0,reuse and 1 or 0); eq(f.deleted,reuse and 0 or 1)
      eq(DGHUD.settings.chat.visible,false); eq(DGHUD.user_settings.chat.visible,false); eq(f.viewChatVisible,false)
      eq(replacement.current_layout.chat_height,0); eq(f.set_borders[2],replacement.current_layout.header_height)
      eq(DGHUD.settings.chat.enabled,true); eq(replacement.chat.started,true); eq(f.triggers[trigger],nil); eq(f:count(f.triggers),triggers)
      eq(replacement.chat.filter,"QUEST"); eq(replacement.chat:entries()[1].message,"kept through hidden upgrade")
      eq(f.loadRecentCalls,loads); eq(f.chatStorageAppends,appends); eq(f.chatSettingsLoads,2); eq(f.chatSettingsSaves,nil)
      eq(DGHUD.settings.chat.tab_order[1],"STAFF"); eq(DGHUD.settings.chat.all_sources.COMBAT,false)
      assert(DGHUD.chat.capture("QUEST","captured after hidden upgrade")); eq(#replacement.chat:entries(),2)
      eq(f.optionsActionCallback("chat_visibility",nil,true),true); eq(f.viewChatVisible,true); assert(replacement.current_layout.chat_height>0)
      eq(replacement.chat:entries()[1].message,"kept through hidden upgrade"); eq(f.savedChatSettings.visible,true)
    end)
  end)
end

test("resize preserves chat controller history and trigger ownership",function()
  local f=fake(); local hud=Main.new(f,{layout={},chat={height_percent=.25}}); hud:start(); assert(hud.chat:capture("QUEST","kept"))
  local controller=hud.chat; local trigger=controller.trigger; local runtime=f:count(f.triggers)
  f.width,f.height=1000,650; f.callbacks["sysWindowResizeEvent"]()
  eq(hud.chat,controller); eq(hud.chat.trigger,trigger); eq(f:count(f.triggers),runtime); eq(hud.chat:entries()[1].message,"kept")
  eq(f.layouts[#f.layouts].chat_height>160,true); eq(f.set_borders[2],f.layouts[#f.layouts].console_top)
end)
test("controller merges collector snapshots and removes owned trigger runtime",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); hud:start(); hud.collector.snapshot.info={attributes={STR="Good"}}; hud:refresh(); eq(hud.last_state.attributes.STR,"Good"); eq(f:count(f.triggers),7); hud:shutdown(); eq(f:count(f.triggers),0); eq(f:count(f.timers),0)
end)
local function visibilityRuntime(collectorFirst)
  local f=fake(); f.gmcp={Char={Status={name="Synthetic",surname="Tester"},Vitals={}}}
  local createView=f.createView
  function f:createView(settings)
    local view=createView(self,settings); local update=view.update
    function view:update(state)
      self.last_state=state
      self.identity_html=require("view").identityContent(state.character,settings.theme,f.layouts[#f.layouts],state.needs,state.visibility)
      return update(self,state)
    end
    return view
  end
  local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false},theme={muted="#888",accent="#da5",jade="#7b8"}})
  assert(hud:start())
  local collector=assert(f.triggers[hud.collector.runtime.triggers[1]])
  local raw=assert(f.triggers[hud.runtime.triggers[#hud.runtime.triggers]])
  local function deliver(line)
    if collectorFirst then collector(line); raw(line) else raw(line); collector(line) end
  end
  return f,hud,deliver
end
local function assertVisibilityRuntimeState(hud,status,label)
  eq(hud.view.last_state,hud.last_state); eq(hud.view.state,hud.last_state)
  for _,state in ipairs({hud.visibility:status(),hud.last_state.visibility,hud.view.last_state.visibility,hud.view.state.visibility}) do
    eq(state.status,status); eq(state.stale,false)
  end
  assert(hud.view.identity_html:find("<b>"..label.."</b>",1,true))
end
test("registered invisibility confirmations immediately render Hidden then Visible without echo updates or polling",function()
  for _,collectorFirst in ipairs({false,true}) do
    local f,hud,deliver=visibilityRuntime(collectorFirst)
    local scheduled=f:count(f.timer_delays)
    assertVisibilityRuntimeState(hud,"unknown","Unknown")
    for _,prefix in ipairs({"",">","[9006] 299/299 hp, 188/188 ftg >"}) do
      for _,case in ipairs({
        {command="set invis on",notice="You are now invisible.",status="hidden",label="Hidden"},
        {command="set invis off",notice="You are no longer invisible.",status="visible",label="Visible"},
      }) do
        f.epochValue=(f.epochValue or 100)+1
        local before,updates=hud.last_state,f.viewUpdates
        f:emit("sysDataSendRequest","sysDataSendRequest",case.command)
        deliver(prefix..case.command)
        eq(hud.last_state,before); eq(hud.view.last_state,before); eq(hud.view.state,before); eq(f.viewUpdates,updates)
        eq(hud.collector.active,nil); eq(#(f.sentCommands or {}),0); eq(f:count(f.timer_delays),scheduled)
        deliver(prefix..case.notice)
        assertVisibilityRuntimeState(hud,case.status,case.label)
        eq(hud.last_state.visibility.timestamp,f.epochValue); eq(hud.last_state.visibility.source,"output")
        eq(f.viewUpdates,updates+1); eq(hud.collector.active,nil); eq(hud.collector.snapshot.info,nil)
        eq(#(f.sentCommands or {}),0); eq(f:count(f.timer_delays),scheduled)
      end
    end
    assert(hud:shutdown())
  end
end)
test("registered visibility runtime rejects quoted confirmations and targeted other INFO in either callback order",function()
  for _,collectorFirst in ipairs({false,true}) do
    for _,hidden in ipairs({true,false}) do
      local f,hud,deliver=visibilityRuntime(collectorFirst)
      local notice=hidden and "You are no longer invisible." or "You are now invisible."
      local status,label=hidden and "hidden" or "visible",hidden and "Hidden" or "Visible"
      deliver(hidden and "You are now invisible." or "You are no longer invisible.")
      local before,updates,scheduled=hud.last_state,f.viewUpdates,f:count(f.timer_delays)
      f.epochValue=101
      for _,line in ipairs({'"'..notice..'"','Other says, "'..notice..'"','Other says, "',notice,'"',">"}) do
        deliver(line); assertVisibilityRuntimeState(hud,status,label)
        eq(hud.last_state,before); eq(f.viewUpdates,updates)
        eq(#(f.sentCommands or {}),0); eq(f:count(f.timer_delays),scheduled)
      end
      for _,interrupted in ipairs({false,true}) do
        if interrupted then
          f:emit("sysDataSendRequest","sysDataSendRequest","info")
          eq(hud.collector.active.command,"info")
        end
        f:emit("sysDataSendRequest","sysDataSendRequest","info Other")
        scheduled=f:count(f.timer_delays)
        for _,line in ipairs({"[9006] 299/299 hp, 188/188 ftg >info Other",
          "You are Other Observer, a stocky bodied 28 year old Entropic Male young Human.",
          [[You are 6'0" and weigh 180 lbs.]],notice,"[9006] 299/299 hp, 188/188 ftg >"}) do
          deliver(line); assertVisibilityRuntimeState(hud,status,label)
          eq(hud.last_state,before); eq(f.viewUpdates,updates)
          eq(#(f.sentCommands or {}),0); eq(f:count(f.timer_delays),scheduled)
        end
        eq(hud.collector.active,nil); eq(hud.collector.snapshot.info,nil)
        eq(hud.last_state.character.full_name,"Synthetic Tester")
      end
      assert(hud:shutdown())
    end
  end
end)
test("registered raw and collector callbacks apply a no-condition INFO exactly once in either order",function()
  for _,collectorFirst in ipairs({false,true}) do
    local f=fake(); f.gmcp={Char={Status={name="Synthetic",surname="Tester"},Vitals={}}}
    local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}}); assert(hud:start())
    local collector=assert(f.triggers[hud.collector.runtime.triggers[1]])
    local raw=assert(f.triggers[hud.runtime.triggers[#hud.runtime.triggers]])
    local function deliver(line)
      if collectorFirst then collector(line); raw(line) else raw(line); collector(line) end
    end
    raw("You are ravenous. You are parched.")
    local changes=0; local onChange=hud.needs.onChange
    hud.needs.onChange=function(...)
      changes=changes+1; return onChange(...)
    end
    hud.collector:onOutgoing("info")
    deliver("You are Synthetic Tester, a stocky bodied 28 year old Entropic Male young Human.")
    deliver([[You are 6'0" and weigh 180 lbs.]])
    eq(changes,0); eq(hud.last_state.needs.hunger.status,"ravenous"); eq(hud.last_state.needs.thirst.status,"parched")
    deliver(">"); eq(changes,1); eq(hud.collector.active,nil); eq(hud.collector.snapshot.info.condition_text,"")
    for _,need in ipairs({"hunger","thirst"}) do
      eq(hud.last_state.needs[need].status,"ok"); eq(hud.last_state.needs[need].source,"info")
      eq(hud.view.state.needs[need].status,"ok")
    end
    deliver(">"); eq(changes,1)
    assert(hud:shutdown())
  end
end)
test("tracked prompt-prefixed wrapped INFO waits for a real prompt and applies missing and explicit needs",function()
  for _,collectorFirst in ipairs({false,true}) do
    for _,prefix in ipairs({"> ","[199] 301/301 hp, 173/173 ftg > "}) do
      for _,case in ipairs({
        {lines={},hunger="ok",thirst="ok"},
        {lines={"You are","hungry."},hunger="hungry",thirst="ok"},
        {lines={"You are","thirsty."},hunger="ok",thirst="thirsty"},
        {lines={"You are","satiated. Your thirst is","quenched."},hunger="satiated",thirst="quenched"},
        {lines={"You are hungry. You are","thirsty."},hunger="hungry",thirst="thirsty"},
      }) do
        local f=fake(); f.gmcp={Char={Status={name="Synthetic",surname="Tester"},Vitals={}}}
        local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}}); assert(hud:start())
        local collector=assert(f.triggers[hud.collector.runtime.triggers[1]])
        local raw=assert(f.triggers[hud.runtime.triggers[#hud.runtime.triggers]])
        local function deliver(line)
          if collectorFirst then collector(line); raw(line) else raw(line); collector(line) end
        end
        raw("You are ravenous. You are parched.")
        hud.collector:onOutgoing("info"); local active=hud.collector.active
        deliver("\27[32m"..prefix.."You are Synthetic Tester, a stocky bodied 28 year old Entropic Male young Human.\27[0m")
        deliver([[You are 6'0" and weigh 180 lbs.]])
        for _,line in ipairs(case.lines) do deliver(line); eq(hud.collector.active,active) end
        eq(hud.collector.active,active); eq(hud.collector.snapshot.info,nil)
        deliver(prefix:match("^%s*(.-)%s*$")); eq(hud.collector.active,nil)
        eq(hud.collector.snapshot.info.character.full_name,"Synthetic Tester")
        eq(hud.last_state.needs.hunger.status,case.hunger); eq(hud.last_state.needs.thirst.status,case.thirst)
        eq(hud.view.state.needs.hunger.status,case.hunger); eq(hud.view.state.needs.thirst.status,case.thirst)
        eq(hud.last_state.needs.hunger.source,"info"); eq(hud.last_state.needs.thirst.source,"info")
        assert(hud:shutdown())
      end
    end
  end
end)
test("both INFO callback orders replace complete needs and ignore retained stale conditions on partial refresh",function()
  for _,collectorFirst in ipairs({false,true}) do
    local f=fake(); f.gmcp={Char={Status={name="Dace",surname="Alterac"},Vitals={}}}
    local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}}); assert(hud:start())
    local function deliver(line)
      if collectorFirst then hud.collector:onLine(line); hud.needs:onLine(line)
      else hud.needs:onLine(line); hud.collector:onLine(line) end
    end
    eq(hud.last_state.needs.hunger.status,"unknown"); eq(hud.last_state.needs.thirst.status,"unknown")
    local biography=[[You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian. You are 7'0" and weigh 247 lbs.]]
    for _,case in ipairs({{"","ok","ok"},{" You are hungry.","hungry","ok"},
      {" You are thirsty.","ok","thirsty"},{" You are satiated. Your thirst is quenched.","satiated","quenched"}}) do
      deliver("You are ravenous. You are parched.")
      hud.collector:onOutgoing("info"); deliver(biography..case[1]); deliver(">")
      eq(hud.last_state.needs.hunger.status,case[2]); eq(hud.last_state.needs.thirst.status,case[3])
      eq(hud.view.state.needs.hunger.status,case[2]); eq(hud.view.state.needs.thirst.status,case[3])
    end
    deliver("You are hungry. You are thirsty.")
    for _,lines in ipairs({
      {"Str Int Wis Dex Agi Con Cha Wil Pre Per Luk","Good Good Good Good Good Good Good Good Good Good Good",">"},
      {"HP: 213 of 213 Ftg: 81 of 81 Carry: 174.4 of 354.0 lbs.",">"},
      {"You are Dace Alterac, a young Monitanian.","HP: 213 of 213",">"},
    }) do
      hud.collector:onOutgoing("info"); for _,line in ipairs(lines) do deliver(line) end
      eq(hud.collector.snapshot.info.condition_text,"You are satiated. Your thirst is quenched.")
      eq(hud.last_state.needs.hunger.status,"hungry"); eq(hud.last_state.needs.thirst.status,"thirsty")
    end
    assert(hud:shutdown())
  end
end)
test("unsolicited prompt-prefixed wrapped ANSI INFO resets rendered needs without an outgoing command",function()
  local f=fake(); f.gmcp={Char={Status={name="Dace",surname="Alterac"},Vitals={}}}
  local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}}); assert(hud:start())
  local function emit(line) for _,fn in pairs(f.triggers) do fn(line) end end
  for _,prefix in ipairs({"","> ","[199] 301/301 hp, 173/173 ftg > "}) do
    emit("You are ravenous. You are parched."); eq(hud.collector.active,nil)
    emit("\27[32m"..prefix.."You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.\27[0m")
    emit([[You are 7'0" and weigh 247 lbs.]])
    eq(hud.last_state.needs.hunger.status,"ravenous"); eq(hud.last_state.needs.thirst.status,"parched")
    emit("[199] 301/301 hp, 173/173 ftg >")
    eq(hud.last_state.needs.hunger.status,"ok"); eq(hud.last_state.needs.thirst.status,"ok")
    eq(hud.view.state.needs.hunger.status,"ok"); eq(hud.view.state.needs.thirst.status,"ok")
    emit("You are hungry."); eq(hud.last_state.needs.thirst.status,"ok")
    emit("You are thirsty."); eq(hud.last_state.needs.hunger.status,"hungry")
    emit("You eat some bread."); emit("You drink some water."); emit("The room is quiet."); emit(">"); emit("")
    eq(hud.last_state.needs.hunger.status,"hungry"); eq(hud.last_state.needs.thirst.status,"thirsty")
  end
  assert(hud:shutdown())
end)
test("supplied healthy INFO reaches runtime and rendered state through the collector",function()
  local biography=[[You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.  You are 7'0" and weigh 247 lbs.  You are satiated.]]
  for _,lines in ipairs({
    {biography,"Your thirst is quenched.",">"},
    {"\27[32mYou are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.\27[0m",
      [[You are 7'0" and weigh 247 lbs. You are]],"satiated. Your thirst is","quenched.",">"},
  }) do
    local f=fake(); f.gmcp={Char={Status={name="Dace",surname="Alterac"},Vitals={}}}
    local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}}); assert(hud:start())
    hud.collector:onOutgoing("info"); eq(hud.collector.active.command,"info")
    for _,line in ipairs(lines) do hud.collector:onLine(line) end
    eq(hud.collector.snapshot.info.condition_text,"You are satiated. Your thirst is quenched.")
    eq(hud.last_state.character.full_name,"Dace Alterac"); eq(hud.last_state.character.physical.weight,247)
    eq(hud.last_state.needs.hunger.status,"satiated"); eq(hud.last_state.needs.thirst.status,"quenched")
    eq(hud.last_state.needs.hunger.source,"info"); eq(hud.last_state.needs.thirst.source,"info")
    eq(hud.view.state.needs.hunger.status,"satiated"); eq(hud.view.state.needs.thirst.status,"quenched")
    assert(hud:shutdown())
  end
end)
test("wrapped INFO output updates identity needs vitals and expanded attributes",function()
  local f=fake(); f.gmcp={Char={Status={name="Deklan",surname="Marrowen"},Vitals={}}}; local hud=Main.new(f,{layout={}}); assert(hud:start()); hud.collector:onOutgoing("info")
  for _,line in ipairs({"You are Deklan Marrowen, a delicate boned and skinny bodied 21 year old Entropic Male 1st stage Dragon. You are 7'6\" and weigh 292 lbs. You are hungry. You are","thirsty.","HP: 213 of 213 Ftg: 81 of 81 Carry: 174.4 of 354.0 lbs.","Str Int Wis Dex Agi Con Cha Wil Voi Per App","Godly Super Excel Super Super Super Super Super Super Super Super",">"}) do hud.collector:onLine(line) end
  eq(hud.last_state.character.full_name,"Deklan Marrowen"); eq(hud.last_state.character.physical.life_stage,"1st stage"); eq(hud.last_state.needs.hunger.status,"hungry"); eq(hud.last_state.needs.thirst.status,"thirsty")
  eq(hud.last_state.vitals.hp.current,213); eq(hud.last_state.vitals.carry.maximum,354); eq(hud.last_state.attributes.STR,"Godly"); eq(hud.last_state.attributes.WIS,"Excel")
end)
test("GMCP identity arrival retains the profile-wide history without reloading it",function()
  local f=fake()
  f.chatEntriesByKey={profile={{schema=1,timestamp="2026-08-31T12:00:00-04:00",character="Dace Alterac",category="ESP",message="persisted profile chat",line="persisted profile chat",source="builtin"}}}
  local hud=Main.new(f,{layout={},chat={visible_limit=1000,dedupe_seconds=3}}); assert(hud:start())
  eq(table.concat(f.loadedCharacterKeys,","),"profile"); eq(hud.chat:entries()[1].message,"persisted profile chat")
  f.gmcp={Char={Status={name="Dace",surname="Alterac"},Vitals={hp=1,hp_max=1}}}; hud:refresh()
  eq(table.concat(f.loadedCharacterKeys,","),"profile")
  eq(#hud.chat:entries(),1); eq(hud.chat:entries()[1].message,"persisted profile chat"); eq(f.chatStorageAppends or 0,0)
end)
test("welcome identity never clears or switches profile-wide chat history",function()
  local f=fake(); f.chatEntriesByKey={profile={{category="ROOM",message="kept across characters"}}}
  local hud=Main.new(f,{layout={},chat={visible_limit=1000,dedupe_seconds=3}}); assert(hud:start()); eq(hud.chat:entries()[1].message,"kept across characters")
  hud.collector:onLine("Welcome to Dragon's Gate, Dace!")
  eq(hud:characterName(),"Dace"); eq(hud.chat:entries()[1].message,"kept across characters"); eq(table.concat(f.loadedCharacterKeys,","),"profile")
end)
test("controller status and storage use the effective bounded visible limit",function()
  local oversized=fake(); oversized.chatEntries={}
  for index=1,1001 do oversized.chatEntries[index]={category="ROOM",message="line-"..index} end
  local hud=Main.new(oversized,{layout={},chat={visible_limit=1500,dedupe_seconds=3}}); assert(hud:start())
  local status=hud:chatStatus(); eq(oversized.chatVisibleLimit,1000); eq(status.visible_count,1000)
  eq(hud.chat:entries()[1].message,"line-2"); eq(hud.chat:entries()[1000].message,"line-1001")

  local lower=fake(); lower.chatEntries={{category="ROOM",message="one"},{category="ROOM",message="two"},{category="ROOM",message="three"}}
  local lowerHud=Main.new(lower,{layout={},chat={visible_limit=2,dedupe_seconds=3}}); assert(lowerHud:start())
  eq(lower.chatVisibleLimit,2); eq(lowerHud:chatStatus().visible_count,2); eq(lowerHud.chat:entries()[1].message,"two")
end)
test("automatic updates are disabled by default and character data refreshes immediately",function()
  local f=fake(); f.character_active=true; local order={}
  local hud=Main.new(f,{layout={},update={auto_apply=false}})
  hud.updater={update=function() order[#order+1]="update"; return true end}
  assert(hud:start()); order[#order+1]=f.sent
  eq(table.concat(order,","),"inventory")
end)
test("opted-in automatic update runs before refreshing command data",function()
  local f=fake(); f.character_active=true; local order={}
  local hud=Main.new(f,{layout={},update={auto_apply=true}})
  hud.updater={update=function(_,done) order[#order+1]="update"; eq(#(f.sentCommands or {}),0); done(true); return true end}
  assert(hud:start()); order[#order+1]=f.sent
  eq(table.concat(order,","),"update,inventory")
end)
test("replacement package skips a redundant update check and refreshes immediately",function()
  local f=fake(); f.character_active=true; f.update_reinstall=true; local checks=0
  local hud=Main.new(f,{layout={}})
  hud.updater={update=function() checks=checks+1; return true end}
  assert(hud:start())
  eq(checks,0); eq(f.sent,"inventory"); eq(f.update_reinstall,false)
end)
test("welcome character entry auto-updates only once and never refreshes before completion",function()
  local f=fake(); local pending; local checks=0
  local hud=Main.new(f,{layout={},update={auto_apply=true}})
  hud.updater={update=function(_,done) checks=checks+1; pending=done; return true end}
  hud:start()
  for _,fn in pairs(f.triggers) do fn("Welcome to Dragon's Gate, Test!") end
  for _,fn in pairs(f.triggers) do fn("Welcome to Dragon's Gate, Test!") end
  eq(checks,1); eq(#(f.sentCommands or {}),0); pending(false); eq(f.sent,"inventory")
end)
test("a different character welcome performs another opted-in update without disconnect",function()
  local f=fake(); local completions={}; local checks=0
  local hud=Main.new(f,{layout={},update={auto_apply=true}})
  hud.updater={update=function(_,done) checks=checks+1; completions[#completions+1]=done; return true end}
  hud:start(); hud.collector:onLine("Welcome to Dragon's Gate, Muthulas!"); completions[1](false)
  hud.collector:cancelActive(); hud.collector.refreshed=true
  hud.collector:onLine("Welcome to Dragon's Gate, Dace!")
  eq(checks,2); eq(#completions,2)
end)
test("reload leaves one command collector",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); hud:start(); hud:reload(); eq(f:count(f.triggers),7); local outgoing=0; for _,name in pairs(f.events) do if name=="sysDataSendRequest" then outgoing=outgoing+1 end end; eq(outgoing,4)
end)

test("runtime wires one automapper handler per event and cleans it exactly",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=100,name="A",area=1,exits={"north"}}}}
  local personal=f:addEvent("gmcp.Room.Info",function() end); local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(f.createdMaps,1); eq(hud.automapper:currentRoom(),100)
  local function count(name) local n=0; for _,value in pairs(f.events) do if value==name then n=n+1 end end; return n end
  eq(count("gmcp.Room.Info"),2); eq(count("gmcp.Room.WrongDir"),1); eq(count("sysDisconnectionEvent"),4); eq(count("sysDataSendRequest"),4)
  hud:reload(); eq(f.createdMaps,2); eq(count("gmcp.Room.Info"),2); eq(count("gmcp.Room.WrongDir"),1); eq(count("sysDataSendRequest"),4)
  hud:shutdown(); eq(f.events[personal],"gmcp.Room.Info"); eq(count("gmcp.Room.Info"),1); eq(count("gmcp.Room.WrongDir"),0); eq(count("sysDataSendRequest"),0)
end)

test("runtime forwards outgoing commands and disconnects to autoroller safety",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local outgoing,disconnected
  hud.roller.onOutgoing=function(_,command) outgoing=command; return true end
  hud.roller.onDisconnect=function() disconnected=true; return true end
  f.callbacks["sysDataSendRequest"](nil,"auto"); eq(outgoing,"auto")
  f.callbacks["sysDisconnectionEvent"](); eq(disconnected,true)
end)

test("runtime observes a player's reroll without transmitting a duplicate",function()
  local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=77,reroll_delay=1,auto_start_on_name=false,min_stats={}}}); assert(hud:start()); assert(hud.roller:start())
  f.callbacks["sysDataSendRequest"](nil,"reroll")
  eq(f.sentCommands,nil); eq(hud.roller.state.active,true); eq(hud.roller.state.awaiting_new_roll,true); eq(hud.roller.state.phase,"waiting_new_roll")
  assert(hud.roller:onLine("> reroll")); eq(f.sentCommands,nil); hud:shutdown()
end)

test("runtime connects a confirmed roller target to alerts and manual continuation silences it",function()
  local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=53,hard_stop=62,auto_start_on_name=false,use_min_stats=false,min_stats={}}})
  assert(hud:start()); local played,stopped=0,0
  hud.roller_alerts.audio={play=function(_,config) played=played+1; eq(config.volume,75); return true,nil,1 end,stop=function() stopped=stopped+1; return true end}
  assert(hud.roller:start()); local stats={}; local names={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
  for _,name in ipairs(names) do stats[name]=6 end
  hud.roller:record(stats,"creator",names); hud.roller:onLine("reroll  done  ? help")
  eq(played,1); eq(f.resultShows,1); eq(f.rollerResult.roll.total,66); eq(hud.roller.state.result_held,true)
  hud.roller:onLine("reroll  done  ? help"); eq(played,1); eq(f.resultShows,1)
  assert(f.rollerAlertAction("silence")); eq(f.rollerResult,nil); eq(hud.roller.state.result_held,true); eq(f.sentCommands,nil)
  f.callbacks["sysDataSendRequest"](nil,"done"); eq(hud.roller.state.result_held,false); eq(f.sentCommands,nil)
  hud:shutdown(); assert(stopped>0); eq(hud.roller_alerts,nil)
end)

test("runtime persists autoroller sound choices without resetting unrelated preferences",function()
  local old=DGHUD; local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=53,use_min_stats=false,min_stats={}}})
  assert(hud:start()); DGHUD={user_settings={}}
  local ok,err=pcall(function()
    assert(f.rollerSettingsCallback({alerts={enabled=false,sound="horn",volume=90,repeat_enabled=true}}))
    eq(f.savedRollerSettings.alerts.enabled,false); eq(f.savedRollerSettings.alerts.sound,"horn")
    eq(DGHUD.user_settings.roller.alerts.volume,90); eq(hud.roller.cfg.target_total,53)
    assert(hud.roller:configure({target_total=60})); eq(hud.roller.cfg.alerts.enabled,false)
    eq(hud.roller.cfg.alerts.sound,"horn"); eq(hud.settings.roller.alerts.repeat_enabled,true)
    eq(f.rollerSettingsCallback({alerts={volume=101}}),nil); eq(hud.roller.cfg.alerts.volume,90)
  end)
  hud:shutdown(); DGHUD=old; assert(ok,err)
end)
test("character exit cancels queued autoroller commands and completion reminders",function()
  local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=77,auto_start_on_name=false,reroll_delay=1,use_min_stats=false,min_stats={},alerts={repeat_enabled=true}}})
  assert(hud:start()); hud.roller_alerts.audio={play=function() return true,nil,1 end,stop=function() return true end}
  assert(hud.roller:start()); assert(hud.roller:reroll("creator"))
  local timer=hud.roller.state.timer; local callback=assert(f.timers[timer]); local sent=#(f.sentCommands or {})
  hud:onCharacterExit("character menu"); callback()
  eq(f.timers[timer],nil); eq(hud.roller.state.active,false); eq(#(f.sentCommands or {}),sent)
  assert(hud.roller:start()); assert(hud.roller:configure({target_total=53}))
  local stats={}; local names=require("autoroller").order; for _,name in ipairs(names) do stats[name]=6 end
  hud.roller:record(stats,"creator",names); hud.roller:onLine("reroll  done  ? help")
  assert(f.rollerResult); local reminders=hud.roller_alerts
  local reminder=assert(f.timers[reminders.timer.id]); local expiry=assert(f.timers[reminders.expiry.id])
  hud.character_entry_started=true; hud.character_entry_name="Old Character"
  assert(hud:onCharacterEntry("New Character")); reminder(); expiry()
  eq(f.rollerResult,nil); eq(reminders.event,nil); eq(reminders.timer,nil); eq(reminders.expiry,nil)
  eq(hud.roller.state.result_held,false); eq(hud.roller.state.active,false)
  hud:shutdown()
end)
test("character exit also clears a preview without a held autoroller result",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); local stopped=0
  hud.roller_alerts.audio={play=function() return true,nil,1 end,stop=function() stopped=stopped+1; return true end}
  assert(f.rollerAlertAction("preview",{})); eq(hud.roller_alerts.preview_active,true)
  hud:onCharacterExit("character menu"); eq(hud.roller_alerts.preview_active,false); assert(stopped>0)
  hud:shutdown()
end)

test("mapper toggle hides and pauses mapping without deleting saved rooms",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={},mapper={enabled=true}}); assert(hud:start())
  DGHUD={controller=hud,user_settings={}}
  local toggle=assert(aliasCallback(f,"^dghud map(?:per)?(?: (on|off|toggle|status))?$"))
  local before=f.map.rooms[100]; eq(toggle({"","off"}),false); eq(hud:mapperEnabled(),false); eq(DGHUD.user_settings.mapper.enabled,false)
  eq(f.savedMapperSettings.enabled,false)
  eq(f.layouts[#f.layouts].mapper_visible,false); eq(f.layouts[#f.layouts].lower_mapper_height,0)
  f.callbacks["sysDataSendRequest"](nil,"north"); f.gmcp=gmcpRoom(101); f.callbacks["gmcp.Room.Info"](); eq(f.map.rooms[101],nil); eq(f.map.rooms[100],before)
  eq(toggle({"","on"}),true); eq(hud:mapperEnabled(),true); eq(f.map.rooms[101]~=nil,true); eq(f.layouts[#f.layouts].mapper_visible,true)
  local hook=_G.doSpeedWalk; eq(toggle({"","on"}),true); eq(_G.doSpeedWalk,hook)
  hud:shutdown(); DGHUD=nil
end)

test("runtime routes movement, wrong direction, teleport commands, and disconnect",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=100,name="A",area=1,exits={"north"}}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"north"); eq(hud.automapper.pending.direction,"n")
  f.callbacks["gmcp.Room.WrongDir"](); eq(hud.automapper.pending,nil)
  f.callbacks["sysDataSendRequest"](nil,"north"); f.callbacks["sysDataSendRequest"](nil,"go portal"); eq(hud.automapper.pending,nil)
  f.callbacks["sysDataSendRequest"](nil,"north"); f.callbacks["sysDisconnectionEvent"](); eq(hud.automapper.pending,nil)
end)
test("runtime confirms the final non-direction command from the next canonical room",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={},mapper={special_timeout=7}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"pull lever"); f.callbacks["sysDataSendRequest"](nil,"go gate")
  local ownedTimer=hud.special_transition.timer; eq(f.timer_delays[ownedTimer],7)
  f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(f.map.special[1].from,100); eq(f.map.special[1].to,900); eq(f.map.special[1].command,"go gate")
  eq(hud.special_transition:pending(),nil); eq(f.timer_cancels[ownedTimer],1); eq(f:count(f.timers),0)
end)
test("expired arbitrary special command cannot reuse an earlier direction",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"north")
  f.callbacks["sysDataSendRequest"](nil,"climb rope")
  local timer=hud.special_transition.timer; local expire=assert(f.timers[timer]); f.timers[timer]=nil; expire()
  eq(hud.special_transition:pending(),nil)
  f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.links,0); eq(#f.map.special,0)
end)
test("unscheduled arbitrary special command cannot reuse an earlier direction",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"north")
  f.failSchedule="return"; f.callbacks["sysDataSendRequest"](nil,"climb rope"); f.failSchedule=nil
  eq(hud.special_transition:pending(),nil)
  f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.links,0); eq(#f.map.special,0)
end)
test("unknown control command cannot reuse an earlier direction",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"north")
  f.callbacks["sysDataSendRequest"](nil,"dghud custom command")
  eq(hud.special_transition:pending(),nil)
  f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.links,0); eq(#f.map.special,0)
end)
test("successful arbitrary special command owns the transition exactly",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"north")
  f.callbacks["sysDataSendRequest"](nil,"  Climb RuneRope  ")
  f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.links,0); eq(#f.map.special,1)
  eq(f.map.special[1].from,100); eq(f.map.special[1].to,900); eq(f.map.special[1].command,"climb runerope")
end)
test("runtime wires configured game-specific traversal patterns",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={},mapper={special_patterns={"^squeeze%s+through "}}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"Squeeze through crack")
  f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.special,1); eq(f.map.special[1].command,"squeeze through crack")
end)
test("runtime reports tracker scheduler failures without retaining candidates",function()
  for _,mode in ipairs({"return","throw"}) do
    local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start()); f.failSchedule=mode
    local callbackOk=pcall(f.callbacks["sysDataSendRequest"],nil,"climb rope")
    eq(callbackOk,true); eq(hud.special_transition:pending(),nil); eq(f:count(f.timers),0)
    eq(tostring(hud.last_mapper_error):find("special schedule",1,true)~=nil,true)
    f.failSchedule=nil; hud:shutdown()
  end
end)
test("runtime reports bounded replacement cancellation failures and does not schedule a replacement",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); local scheduled=f.next
  f.failCancel=true
  local callbackOk=pcall(f.callbacks["sysDataSendRequest"],nil,"Open New Door")
  eq(callbackOk,true); eq(hud.special_transition:pending(),nil); eq(f.next,scheduled)
  eq(tostring(hud.last_mapper_error):find("special transition replacement cancellation failed",1,true),1)
  eq(#tostring(hud.last_mapper_error)<=200,true)
  f.failCancel=nil; hud:shutdown()
end)
test("runtime contains cancellation exceptions and preserves personal timers",function()
  local f=fake(); local personalTimer=f:schedule(60,function() end); f.gmcp=gmcpRoom(100)
  local hud=Main.new(f,{layout={}}); assert(hud:start()); f.callbacks["sysDataSendRequest"](nil,"enter tunnel")
  local ownedTimer=hud.special_transition.timer; f.failCancel=true
  local callbackOk=pcall(f.callbacks["sysDisconnectionEvent"])
  eq(callbackOk,true); eq(hud.special_transition:pending(),nil); eq(f.timer_cancels[ownedTimer],1)
  eq(tostring(hud.last_mapper_error):find("special cancellation exploded",1,true)~=nil,true)
  eq(f.timers[personalTimer]~=nil,true); f.failCancel=nil; hud:shutdown(); eq(f.timers[personalTimer]~=nil,true)
end)
test("runtime contains mapper failure after confirmation and clears transition state",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"go gate"); f.failSpecialMap="throw"; f.gmcp=gmcpRoom(900)
  local callbackOk=pcall(f.callbacks["gmcp.Room.Info"])
  eq(callbackOk,true); eq(hud.special_transition:pending(),nil); eq(hud.automapper.pending,nil); eq(f:count(f.timers),0)
  eq(#f.map.special,0); eq(tostring(hud.last_mapper_error):find("special mapping exploded",1,true)~=nil,true)
  hud:shutdown()
end)
test("runtime continues from an ensured special destination after edge persistence fails",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={},mapper={transition_submaps={gate=true}}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"go gate"); f.failSpecialMap="return"; f.gmcp=gmcpRoom(900); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.special,0); eq(hud.automapper:currentRoom(),900); eq(f.map.current,900)
  eq(f.map.rooms[900].partition,"special:900")

  f.failSpecialMap=nil; f.callbacks["sysDataSendRequest"](nil,"north"); f.gmcp=gmcpRoom(901); f.callbacks["gmcp.Room.Info"]()
  eq(#f.map.links,1); eq(f.map.links[1].from,900); eq(f.map.links[1].to,901); eq(f.map.links[1].direction,"n")
  eq(f.map.rooms[901].partition,"special:900")
  hud:shutdown()
end)
test("repeated reload cancels each candidate once and retains unrelated runtime",function()
  local f=fake(); local personalAlias=f:addAlias("personal",function() end); local personalEvent=f:addEvent("personal",function() end); local personalTimer=f:schedule(60,function() end); f.gmcp=gmcpRoom(100)
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  for _=1,3 do
    f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); local tracker=hud.special_transition; local ownedTimer=tracker.timer
    assert(hud:reload()); eq(tracker:pending(),nil); eq(f.timer_cancels[ownedTimer],1); eq(hud.special_transition==tracker,false)
  end
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); local tracker=hud.special_transition; local ownedTimer=tracker.timer
  hud:shutdown(); eq(tracker:pending(),nil); eq(f.timer_cancels[ownedTimer],1)
  eq(f.aliases[personalAlias]~=nil,true); eq(f.events[personalEvent]~=nil,true); eq(f.timers[personalTimer]~=nil,true)
end)
test("runtime retries keypad activation after Mudlet retires replaced package keys",function()
  local f=fake(); f.keyUsed=true; f.keyIds={}; f.keyRemoved={}
  function f:isKeyBindingUsed() return self.keyUsed,self.keyUsed and "old HUD key still visible" or nil end
  function f:addKeyBinding(key,callback) self.next=self.next+1; self.keyIds[key]={id=self.next,callback=callback}; return self.next end
  function f:removeKeyBinding(id) self.keyRemoved[id]=true; return true end
  function f:saveKeybindingSettings() return true end
  local hud=Main.new(f,{layout={},keybindings={enabled=true}}); assert(hud:start())
  eq(hud.keybindings:status().active,0); eq(#hud.keybindings:status().conflicts,11)
  local retry=hud.keybinding_retry_timer; eq(retry~=nil,true); eq(f.timer_delays[retry],0.05)
  f.keyUsed=false; f:fireTimer(); eq(hud.keybindings:status().active,11); eq(#hud.keybindings:status().conflicts,0); eq(hud.keybinding_retry_timer,nil)
  hud:shutdown()
end)
test("runtime cancels the deferred keypad retry during shutdown",function()
  local f=fake();
  function f:isKeyBindingUsed() return true,"old HUD key still visible" end
  function f:saveKeybindingSettings() return true end
  local hud=Main.new(f,{layout={},keybindings={enabled=true}}); assert(hud:start())
  local retry=hud.keybinding_retry_timer; eq(retry~=nil,true); hud:shutdown(); eq(f.timer_cancels[retry],1); eq(f.timers[retry],nil)
end)
test("runtime bounded keypad retry preserves genuine personal conflicts",function()
  local f=fake();
  function f:isKeyBindingUsed() return true,"personal key" end
  function f:saveKeybindingSettings() return true end
  local hud=Main.new(f,{layout={},keybindings={enabled=true}}); assert(hud:start())
  f:fireTimer(); eq(hud.keybindings:status().active,0); eq(#hud.keybindings:status().conflicts,11); eq(hud.keybinding_retry_timer,nil); eq(f:count(f.timers),0)
  hud:shutdown()
end)
test("runtime confirms a generated special transition",function()
  local f=fake(); f.gmcp=gmcpRoom(100); local hud=Main.new(f,{layout={}}); assert(hud:start())
  assert(hud.walker.adapter:sendCommand("go arch")); f.callbacks["sysDataSendRequest"](nil,"go arch")
  f.gmcp=gmcpRoom(901); f.callbacks["gmcp.Room.Info"]()
  eq(f.map.special[1].from,100); eq(f.map.special[1].to,901); eq(f.map.special[1].command,"go arch")
end)
test("runtime cancels candidates on movement and mapper lifecycle boundaries",function()
  local f=fake(); local personalTimer=f:schedule(60,function() end); f.gmcp=gmcpRoom(100)
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); eq(hud.special_transition:pending().command,"enter tunnel")
  f.callbacks["sysDataSendRequest"](nil,"north"); eq(hud.special_transition:pending(),nil)
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); f.callbacks["gmcp.Room.WrongDir"](); eq(hud.special_transition:pending(),nil)
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); f.callbacks["sysDisconnectionEvent"](); eq(hud.special_transition:pending(),nil)
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); hud.settings.mapper={enabled=false}; f.callbacks["sysDataSendRequest"](nil,"look"); eq(hud.special_transition:pending(),nil)
  local first=hud.special_transition; hud.settings.mapper={}; assert(hud:reload()); eq(first:pending(),nil); eq(hud.special_transition==first,false)
  f.callbacks["sysDataSendRequest"](nil,"enter tunnel"); local second=hud.special_transition; hud:shutdown(); eq(second:pending(),nil)
  eq(f.timers[personalTimer]~=nil,true); eq(f:count(f.timers),1)
end)
test("Frenzied and combat fields refresh the visible HUD before STAT ends",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.collector:onOutgoing("stat")
  hud.collector:onLine("OR: 13 DR: 74 Move Rate: 9/9 UDs Dam Bonus: Good/None Stance: Frenzied")
  eq(hud.last_state.combat.stance,"Frenzied"); eq(hud.last_state.combat.or_rating,13); eq(hud.last_state.combat.dr,74)
  hud.collector:onOutgoing("info"); eq(hud.last_state.combat.stance,"Frenzied")
  hud.collector:onLine("Attack strategy set to: Defensive -- Guard carefully.")
  eq(hud.last_state.combat.stance,"Defensive"); eq(hud.last_state.combat.dr,74); hud:shutdown()
end)
test("roundtime counts down once per second and becomes ready",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); hud:start(); hud:onRoundtime(2); eq(hud.last_state.vitals.roundtime,2)
  f:fireTimer(); eq(hud.last_state.vitals.roundtime,1); f:fireTimer(); eq(hud.last_state.vitals.roundtime,0); eq(f:count(f.timers),0)
end)
test("disconnect clears roundtime without resuming the walker",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud:onRoundtime(7,"text"); local timer=hud.roundtime_timer; assert(timer)
  hud.walker.route={rooms={1,2},commands={"north"}}; hud.walker.waiting_roundtime=true
  local sent=#(f.sentCommands or {})
  f.callbacks["sysDisconnectionEvent"]()
  eq(hud.roundtime_display,0); eq(hud.last_state.vitals.roundtime,0)
  eq(hud.roundtime_timer,nil); eq(f.timers[timer],nil); eq(hud.walker.roundtime,0)
  eq(hud.walker:active(),false); eq(#(f.sentCommands or {}),sent); hud:shutdown()
end)
test("a different character cannot inherit the previous character's delay credits",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.character_entry_started=true; hud.character_entry_name="First"
  hud:onRoundtime(7,"gmcp"); local timer=hud.roundtime_timer
  assert(hud:onCharacterEntry("Second")); eq(hud.roundtime_display,0)
  eq(hud.roundtime_timer,nil); eq(f.timers[timer],nil)
  hud:onRoundtime(7,"text"); eq(hud.roundtime_display,7); hud:shutdown()
end)
test("printed delay chains survive unchanged and unrelated GMCP updates",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1,roundtime=0}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.collector:onLine("[7 sec. delay]"); hud.collector:onLine("[2 sec. delay]")
  eq(hud.last_state.vitals.roundtime,9); eq(hud.walker.roundtime,9)
  f.gmcp.Char.Vitals.roundtime=9; f.callbacks["gmcp.Char.Vitals"](); eq(hud.last_state.vitals.roundtime,9)
  f:fireTimer(); eq(hud.last_state.vitals.roundtime,8)
  f.callbacks["gmcp.Char.Vitals"](); eq(hud.last_state.vitals.roundtime,8)
  f.gmcp.Char.Vitals.roundtime=nil; f.callbacks["gmcp.Char.Vitals"](); eq(hud.last_state.vitals.roundtime,8)
  hud:shutdown()
end)
test("room packets cannot restore cached roundtime after a character switch",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.gmcp.Char.Vitals.roundtime=7
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.character_entry_started=true; hud.character_entry_name="First"
  assert(hud:onCharacterEntry("Second")); eq(hud.roundtime_display,0)
  hud.walker.route={rooms={175,176},commands={"north"}}; hud.walker.waiting_roundtime=true
  f.callbacks["gmcp.Room.Info"](); eq(hud.roundtime_display,0); hud:shutdown()
end)
test("controller reload cannot restart expired cached GMCP roundtime",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.gmcp.Char.Vitals.roundtime=7
  local hud=Main.new(f,{layout={}}); assert(hud:start()); f.epochValue=108
  hud:onRoundtime(7,"gmcp"); eq(hud.roundtime_display,0); assert(hud:reload())
  eq(hud.roundtime_display,0); eq(hud.walker.roundtime,0); hud:shutdown()
end)
test("new controller accepts a bounded update roundtime handoff instead of reseeding stale GMCP",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.gmcp.Char.Vitals.roundtime=7
  local old=Main.new(f,{layout={}}); assert(old:start()); f.epochValue=108
  local snapshot=old.roundtime:handoff(); old:shutdown()
  local hud=Main.new(f,{layout={}},nil,nil,snapshot); assert(hud:start())
  eq(hud.roundtime_display,0); eq(hud.walker.roundtime,0); hud:shutdown()
end)
test("replacement controller clears handed off roundtime when a different character enters",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.gmcp.Char.Vitals.roundtime=7
  local old=Main.new(f,{layout={}}); assert(old:start()); old.character_entry_name="Alice"
  local snapshot=old:roundtimeHandoff(); eq(snapshot.character,"Alice"); old:shutdown(); f.epochValue=101
  local hud=Main.new(f,{layout={}},nil,nil,snapshot); assert(hud:start()); eq(hud.roundtime_display,6)
  assert(hud:onCharacterEntry("Bob")); eq(hud.roundtime_display,0); eq(hud.roundtime_timer,nil)
  eq(hud:roundtimeHandoff().character,"Bob"); hud:shutdown()
end)
test("same character entry retains handed off roundtime without skipping data refresh",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.gmcp.Char.Vitals.roundtime=7
  local old=Main.new(f,{layout={}}); assert(old:start()); old.character_entry_name="Alice"
  local snapshot=old:roundtimeHandoff(); old:shutdown(); f.epochValue=101
  local hud=Main.new(f,{layout={}},nil,nil,snapshot); assert(hud:start())
  assert(hud:onCharacterEntry("Alice")); eq(hud.roundtime_display,6); eq(f.sent,"inventory")
  hud:shutdown()
end)
test("multiple printed delays on one line add once and shutdown removes their timer",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.collector:onLine("[4 sec. delay] [4 sec. delay]")
  eq(hud.last_state.vitals.roundtime,8); eq(hud.walker.roundtime,8)
  eq(f:count(f.timers),1); hud:shutdown(); eq(f:count(f.timers),0)
end)
test("roundtime deadline expiry resumes a waiting walker without a fresh GMCP packet",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1,roundtime=0}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  f.route={rooms={175,176,180},commands={"north","east"}}
  local hud=Main.new(f,{layout={},mapper={walk_timeout=12}}); assert(hud:start())
  assert(aliasCallback(f,"^walkto\\s+(\\d+)$")("180"))
  hud:onRoundtime(2,"text"); f.gmcp.Room.Info={num=176,name="B",area=1,exits={"east"}}
  f.callbacks["gmcp.Room.Info"](); eq(hud.walker.waiting_roundtime,true); eq(#f.sentCommands,1)
  f.epochValue=103; f:fireTimer()
  eq(hud.walker.roundtime,0); eq(#f.sentCommands,2); eq(f.sentCommands[2],"e"); hud:shutdown()
end)
test("retreat knockdown keeps the combat panel and shared flags aligned after other triggers",function()
  local f=fake()
  local vars={standing=true,sitting=false,unconscious=false}
  function f:getPostureVariables() return vars end
  function f:setPostureVariables(s) vars={standing=s.standing,sitting=s.sitting,unconscious=s.unconscious} end
  local hud=Main.new(f,{layout={}});assert(hud:start())
  local function input(line) for _,fn in pairs(f.triggers) do fn(line) end end
  local function check(down)
    local v=hud.last_state.vitals
    eq(v.sitting,down);eq(v.standing,not down)
    eq(vars.sitting,down);eq(vars.standing,not down)
    for _,columns in ipairs({1,2}) do
      local text=require("view").detailsContent({},{},{accent="#fff"},{details_columns=columns},v)
      assert(text:find(down and "Sitting" or "Standing",1,true))
      eq(text:find(down and "Standing" or "Sitting",1,true),nil)
    end
  end
  local function lateWriter()
    -- A hunting trigger running after the HUD marks a fall as neither sitting nor standing.
    vars.standing,vars.sitting=false,false
    local id=assert(hud.posture.syncTimer)
    eq(f.timer_delays[id],0)
    local fn=assert(f.timers[id]); f.timers[id]=nil; fn()
  end
  input("You stand up.");check(false)
  input("You trip while attempting to step back!");lateWriter();check(true)
  input("    You stumble and fall down!");lateWriter();check(true)
  input("You claw at the 2nd wild beast!");input("The 2nd wild beast stands up.")
  f:emit("gmcp.Char.Vitals");hud:refresh();check(true)
  input("stand");check(true);input("You stand up.");check(false)
  input("    You stumble and fall down!")
  local late=assert(f.timers[hud.posture.syncTimer])
  input("You stand up.");late();check(false)
  input("    You stumble and fall down!")
  late=assert(f.timers[hud.posture.syncTimer]);hud.posture:reset();late()
  eq(vars.sitting,nil);eq(vars.standing,nil)
  eq(f.sentCommands,nil)
  input("    You stumble and fall down!")
  local id=assert(hud.posture.syncTimer)
  assert(hud:shutdown());eq(f.timers[id],nil)
end)

test("refresh preserves the posture tracker's confirmed state",function()
  local f=fake(); function f:getPostureVariables() return {standing=true,sitting=false} end
  local hud=Main.new(f,{layout={}}); assert(hud:start()); eq(hud.last_state.vitals.standing,true); eq(hud.last_state.vitals.sitting,false)
  function f:getPostureVariables() return {standing=false,sitting=true} end
  hud:refresh(); eq(hud.last_state.vitals.standing,true); eq(hud.last_state.vitals.sitting,false)
  hud.posture:onLine("You sit down."); eq(hud.last_state.vitals.standing,false); eq(hud.last_state.vitals.sitting,true)
  hud:refresh(); eq(hud.last_state.vitals.standing,false); eq(hud.last_state.vitals.sitting,true); hud:shutdown()
end)
test("GMCP vitals starts and resynchronizes the visible roundtime countdown",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1,roundtime=3}}}; local hud=Main.new(f,{layout={}}); assert(hud:start()); eq(hud.last_state.vitals.roundtime,3); f:fireTimer(); eq(hud.last_state.vitals.roundtime,2)
  f.gmcp.Char.Vitals.roundtime=5; f.callbacks["gmcp.Char.Vitals"](); eq(hud.last_state.vitals.roundtime,5); f:fireTimer(); eq(hud.last_state.vitals.roundtime,4)
end)
test("GMCP roundtime pauses controlled walking until a ready vitals update",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1,roundtime=0}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  f.route={rooms={175,176,180},commands={"north","east"}}
  local hud=Main.new(f,{layout={},mapper={walk_timeout=12}}); assert(hud:start())
  assert(aliasCallback(f,"^walkto\\s+(\\d+)$")("180")); eq(#f.sentCommands,1)
  f.gmcp.Char.Vitals.roundtime=4; f.callbacks["gmcp.Char.Vitals"]()
  f.gmcp.Room.Info={num=176,name="B",area=1,exits={"east"}}; f.callbacks["gmcp.Room.Info"]()
  eq(#f.sentCommands,1); eq(hud.walker.waiting_roundtime,true)
  f.gmcp.Char.Vitals.roundtime=2; f.callbacks["gmcp.Char.Vitals"](); eq(#f.sentCommands,1)
  f.gmcp.Char.Vitals.roundtime=0; f.callbacks["gmcp.Char.Vitals"](); eq(#f.sentCommands,2); eq(f.sentCommands[2],"e")
  hud:shutdown()
end)
test("repeated resize changes typography without growing runtime",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); hud:start(); local runtime=f:count(f.events)+f:count(f.triggers)+f:count(f.aliases)
  for _,size in ipairs({{2056,1177},{1200,800},{760,700},{3840,2160},{1200,800}}) do
    f.width,f.height=size[1],size[2]; f.callbacks["sysWindowResizeEvent"](); local r=f.layouts[#f.layouts]
    eq(r.inventory_row_height>=r.inventory_font+8,true); eq(r.details_line_height>=r.body_font+4,true); eq(r.console_width>=math.floor(size[1]*.65),true); eq(f:count(f.events)+f:count(f.triggers)+f:count(f.aliases),runtime)
  end
end)
test("color style changes persist independently and save failures leave runtime intact",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local Styles=require("color_styles")
  local selected=Styles.defaults("direction"); selected.foreground="#00FF00"; selected.background="#112233"; selected.bold=true
  eq(f.colorStyleCallback("direction",selected),true)
  eq(f.savedColorSettings.styles.direction.foreground,"#00FF00"); eq(f.viewColorStyles.styles.direction.background,"#112233")
  local trigger=f.triggers[f.colorizerTrigger]; trigger("Obvious exits: east west.")
  eq(f.coloredSegments[2].color[2],255); eq(f.coloredSegments[2].bold,true); eq(f.coloredSegments[2].background[1],17)
  eq(f.coloredSegments[1].color[1],139)
  local count=f.next; f.failColorSave=true
  selected.foreground="#FF0000"
  local ok,err=f.colorStyleCallback("direction",selected); eq(ok,nil); assert(err:find("disk full",1,true))
  eq(hud.colorizer.styles.direction.foreground,"#00FF00"); eq(f.viewColorStyles.styles.direction.foreground,"#00FF00"); eq(f.next,count)
  eq(hud:setColorFeature("exits",false),nil); eq(hud.colorizer:status().exits,true)
  eq(hud:setColorizerEnabled(false),nil); eq(hud.colorizer_enabled,true)
  eq(hud:setColorStyle("direction",{foreground="red; url(evil)"}),nil); eq(hud:setColorStyle("unknown",{}),nil)
  f.failColorSave=false; eq(hud:setColorFeature("exits",false),false); eq(f.savedColorSettings.exits_enabled,false)
  local cold=Main.new(fake(),{layout={},colorization=f.savedColorSettings}); assert(cold:start())
  eq(cold.colorizer:status().exits,false); eq(cold.colorizer.styles.direction.foreground,"#00FF00")
  cold:shutdown(); hud:shutdown()
end)

test("Windows color category and gray skill styles persist through runtime restart",function()
  local Preferences=require("color_preferences")
  local home="C:/Users/Synthetic Player/Mudlet/profiles/Color Test"
  local directory=home.."/DGHUDData"; local path=directory.."/color-settings.dat"
  local files,dirs={}, {[home]=true}; local mutations=0
  local api={}
  function api.symlinkattributes(file,request)
    -- Model the Windows full-table failure, without relaxing link checks.
    if request~="mode" then error("synthetic Windows full-table inspection failure") end
    if dirs[file] then return "directory" end
    if files[file]~=nil then return "file" end
    return nil,"No such file or directory",2
  end
  function api.read(file,limit)
    if files[file]==nil then return nil,"No such file or directory",2 end
    return files[file]:sub(1,limit)
  end
  function api.mkdir(file) dirs[file]=true; mutations=mutations+1; return true end
  function api.write(file,text) files[file]=text; mutations=mutations+1; return true end
  function api.rename(from,to)
    if files[from]==nil or files[to]~=nil then return nil,"rename rejected" end
    files[to],files[from]=files[from],nil; mutations=mutations+1; return true
  end
  function api.remove(file) files[file]=nil; mutations=mutations+1; return true end
  local function persistentFake()
    local f=fake()
    function f:saveColorSettings(config) return Preferences.save(home,config,api) end
    return f
  end
  local f=persistentFake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(f.colorOptionsCallback("skills",false),false)
  eq(hud.colorizer:status().skills,false); eq(f.viewColorOptions.skills,false)
  local saved=assert(Preferences.load(home,api)); eq(saved.skills_enabled,false)
  for _,id in ipairs({"skill_ready","skill_combat","skill_utility"}) do
    local style=require("color_styles").defaults(id)
    style.foreground="#C0C0C0"; style.background=false; style.bold=false; style.underline=false
    eq(f.colorStyleCallback(id,style),true)
  end
  saved=assert(Preferences.load(home,api))
  for _,id in ipairs({"skill_ready","skill_combat","skill_utility"}) do
    eq(saved.styles[id].foreground,"#C0C0C0"); eq(saved.styles[id].background,false)
  end
  local committed=files[path]; local before=mutations
  local inspect=api.symlinkattributes
  api.symlinkattributes=function(file,request)
    if file==path then return nil,"Permission denied",13 end
    return inspect(file,request)
  end
  local ok,err=f.colorOptionsCallback("skills",true)
  eq(ok,nil); assert(err:find("Permission denied",1,true))
  eq(hud.colorizer:status().skills,false); eq(f.viewColorOptions.skills,false)
  eq(files[path],committed); eq(mutations,before)
  api.symlinkattributes=inspect; hud:shutdown()
  local coldFake=persistentFake()
  local cold=Main.new(coldFake,{layout={},colorization=assert(Preferences.load(home,api))})
  assert(cold:start()); eq(cold.colorizer:status().skills,false); eq(coldFake.viewColorOptions.skills,false)
  eq(coldFake.colorOptionsCallback("skills",true),true)
  for _,id in ipairs({"skill_ready","skill_combat","skill_utility"}) do
    eq(cold.colorizer.styles[id].foreground,"#C0C0C0"); eq(cold.colorizer.styles[id].background,false)
  end
  eq(assert(Preferences.load(home,api)).skills_enabled,true)
  eq(files[path..".tmp"],nil); eq(files[path..".bak"],nil)
  cold:shutdown()
end)

test("custom word highlights save, recolor immediately, survive restart, and delete safely",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local rule={phrase="hidden gate",foreground="#55CCAA",background="#112233",bold=true,underline=false,enabled=true}
  eq(f.customHighlightSave(nil,rule),true)
  eq(f.savedColorSettings.custom_rules[1].phrase,"hidden gate")
  eq(f.viewColorStyles.custom_rules[1].foreground,"#55CCAA")
  f.triggers[f.colorizerTrigger]("A hidden gate is here.")
  local found
  for _,item in ipairs(f.coloredSegments or {}) do if item.kind=="custom" then found=item end end
  assert(found); eq(found.color[1],85); eq(found.background[3],51); eq(found.bold,true)
  local revised={phrase="secret gate",foreground="#AA55CC",background=false,bold=false,underline=true,enabled=true}
  eq(f.customHighlightSave("hidden gate",revised),true)
  eq(#f.savedColorSettings.custom_rules,1); eq(f.savedColorSettings.custom_rules[1].phrase,"secret gate")
  local count=f.next; f.failColorSave=true
  eq(f.customHighlightDelete("secret gate"),nil)
  eq(#f.savedColorSettings.custom_rules,1); eq(hud.colorizer.custom_rules[1].phrase,"secret gate"); eq(f.next,count)
  f.failColorSave=false
  local cold=Main.new(fake(),{layout={},colorization=f.savedColorSettings}); assert(cold:start())
  eq(cold.colorizer.custom_rules[1].phrase,"secret gate")
  cold:shutdown()
  eq(f.customHighlightDelete("secret gate"),true)
  eq(#f.savedColorSettings.custom_rules,0)
  eq(f.customHighlightSave(nil,{phrase="bad\nphrase",foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}),nil)
  eq(#f.savedColorSettings.custom_rules,0)
  hud:shutdown()
end)

local function delayConsole(f)
  function f:sendRoundtimeCheck()
    self.delayChecks=(self.delayChecks or 0)+1
    self.sentCommands=self.sentCommands or {}; self.sentCommands[#self.sentCommands+1]="delay"
    self:emit("sysDataSendRequest",nil,"delay")
    return true
  end
  function f:hideRoundtimeCheckLine(line)
    self.hiddenDelayReplies=self.hiddenDelayReplies or {}; self.hiddenDelayReplies[#self.hiddenDelayReplies+1]=line
    return true
  end
  function f:output(line)
    local callbacks={}
    for _,callback in pairs(self.triggers) do callbacks[#callbacks+1]=callback end
    for _,callback in ipairs(callbacks) do callback(line) end
  end
  function f:fireDelayTimer(delay,now)
    if now then self.epochValue=now end
    for id,callback in pairs(self.timers) do
      if self.timer_delays[id]==delay then self.timers[id]=nil; callback(); return true end
    end
    return false
  end
  return f
end
test("runtime corrects a printed delay burst using one quiet owned response",function()
  local f=delayConsole(fake()); f.gmcp={Char={Vitals={hp=1,hp_max=1,roundtime=0}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  f:output("[7 sec. delay]"); f:output("[2 sec. delay]")
  eq(hud.roundtime_display,9); eq(f.delayChecks,nil)
  f.gmcp.Char.Vitals.roundtime=9; f:emit("gmcp.Char.Vitals")
  assert(f:fireDelayTimer(.25,100.25)); eq(f.delayChecks,1)
  f:output("You have 6 second(s) remaining!")
  eq(hud.roundtime_display,6); eq(hud.last_state.vitals.roundtime,6); eq(hud.walker.roundtime,6)
  eq(#f.hiddenDelayReplies,1)
  f:emit("gmcp.Char.Vitals"); eq(hud.roundtime_display,6)
  hud:shutdown(); eq(f:count(f.timers),0)
end)
test("owned delay probes bypass movement and autoroller outgoing handlers only",function()
  local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local calls={walker=0,mapper=0,roller=0}
  function hud.walker:onManualMovement() calls.walker=calls.walker+1 end
  function hud.automapper:onOutgoing() calls.mapper=calls.mapper+1 end
  function hud.roller:onOutgoing() calls.roller=calls.roller+1 end
  hud:onRoundtime(7,"text"); assert(f:fireDelayTimer(.25,100.25))
  eq(calls.walker,0); eq(calls.mapper,0); eq(calls.roller,0)
  f:output("You have 6 second(s) remaining!")
  f:emit("sysDataSendRequest",nil,"delay")
  eq(calls.walker,1); eq(calls.mapper,1); eq(calls.roller,1)
  hud:shutdown()
end)
test("manual delay stays visible and synchronizes HUD and walker",function()
  local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud:onRoundtime(20,"gmcp")
  f:emit("sysDataSendRequest",nil,"  DELAY  ")
  f:output("You have 12 second(s) remaining!")
  eq(hud.roundtime_display,12); eq(hud.walker.roundtime,12)
  eq(f.hiddenDelayReplies,nil); eq(f.delayChecks,nil); hud:shutdown()
end)
test("manual overlap leaves both automatic and manual delay replies visible",function()
  local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f:output("[7 sec. delay]"); assert(f:fireDelayTimer(.25,100.25)); eq(f.delayChecks,1)
  f:emit("sysDataSendRequest",nil,"delay")
  f:output("You have 7 second(s) remaining!"); f:output("You have 6 second(s) remaining!")
  eq(hud.roundtime_display,6); eq(f.hiddenDelayReplies,nil); eq(f.delayChecks,1); hud:shutdown()
end)
test("a manual delay cancels a queued automatic check",function()
  local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
  f:output("[7 sec. delay]"); f:emit("sysDataSendRequest",nil,"delay")
  eq(f:fireDelayTimer(.25,100.25),false)
  f:output("You have 5 second(s) remaining!")
  eq(f.delayChecks,nil); eq(f.hiddenDelayReplies,nil); eq(hud.roundtime_display,5); hud:shutdown()
end)
test("delay checks are suppressed during data refresh autorolling and updates",function()
  for _,busy in ipairs({"collector","roller","updater"}) do
    local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
    if busy=="collector" then hud.collector.active={command="stat",lines={}}
    elseif busy=="roller" then hud.roller.state.active=true
    else hud.updater={lock="update"} end
    hud:onRoundtime(7,"text"); f:fireDelayTimer(.25,100.25)
    eq(f.delayChecks,nil); eq(hud.roundtime_display,7)
    if busy=="collector" then hud.collector.active=nil elseif busy=="roller" then hud.roller.state.active=false else hud.updater=nil end
    hud:shutdown()
  end
end)
test("a timed out HUD delay check cannot conceal a later manual reply",function()
  local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud:onRoundtime(7,"text"); assert(f:fireDelayTimer(.25,100.25))
  assert(f:fireDelayTimer(4,104.25))
  f:emit("sysDataSendRequest",nil,"delay")
  f:output("You have 4 second(s) remaining!")
  hud:onRoundtime(2,"text"); f:fireDelayTimer(.25,104.5)
  eq(f.delayChecks,1); eq(f.hiddenDelayReplies,nil); hud:shutdown()
end)
test("character exit and shutdown cancel queued probes and uncertain reply ownership",function()
  local f=delayConsole(fake()); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud:onRoundtime(7,"text"); hud:onCharacterExit()
  eq(f:fireDelayTimer(.25,100.25),false); eq(f.delayChecks,nil)
  hud:onRoundtime(7,"text"); assert(f:fireDelayTimer(.25,100.5))
  f:emit("sysDisconnectionEvent"); eq(hud.roundtime_display,0)
  f:output("You have 0 second(s) remaining!"); eq(f.hiddenDelayReplies,nil)
  hud:shutdown(); eq(f:count(f.timers),0); eq(f:count(f.triggers),0)
end)
test("replacement HUD cannot hide a retired instance's pending delay reply",function()
  local f=delayConsole(fake()); local old=Main.new(f,{layout={}}); assert(old:start())
  old:onRoundtime(7,"text"); assert(f:fireDelayTimer(.25,100.25))
  local snapshot=old:roundtimeHandoff(); eq(snapshot.delay_check_suspended,true)
  old:shutdown(); eq(old:roundtimeHandoff().delay_check_suspended,true)
  local hud=Main.new(f,{layout={}},nil,nil,snapshot); assert(hud:start())
  hud:onRoundtime(2,"text"); eq(f:fireDelayTimer(.25,100.5),false); eq(f.delayChecks,1)
  local before=hud.roundtime_display
  f:output("You have 12 second(s) remaining!"); eq(hud.roundtime_display,before); eq(f.hiddenDelayReplies,nil)
  f:emit("sysDataSendRequest",nil,"delay"); f:output("You have 4 second(s) remaining!")
  eq(hud.roundtime_display,4); eq(f.hiddenDelayReplies,nil)
  hud:reload(); eq(hud.roundtime_check.paused,true); eq(f.delayChecks,1)
  hud:shutdown(); eq(f:count(f.timers),0)
end)
test("master color aliases report persistence failures without changing active colors",function()
  for _,command in ipairs({"on","off","toggle"}) do
    local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); f.failColorSave=true
    local colors=assert(aliasCallback(f,"^dghud colors(?: (.*))?$"))
    local ok,err=colors({"",command}); eq(ok,nil); assert(err:find("disk full",1,true))
    eq(f.commandErrors[#f.commandErrors],err); eq(hud.colorizer_enabled,true); eq(hud.colorizer:status().enabled,true)
    hud:shutdown()
  end
end)

test("optional output colors toggle through one owned alias and public API",function()
  local f=fake(); local personal=f:addLineTrigger(function() end); local hud=Main.new(f,{layout={}}); assert(hud:start())
  DGHUD={controller=hud}; Main.installChatApi(DGHUD)
  local colors=assert(aliasCallback(f,"^dghud colors(?: (.*))?$")); eq(DGHUD.colors.status().enabled,true); eq(colors({"","off"}),false); eq(f.reportedColorizer.enabled,false)
  eq(colors({"","on"}),true); eq(colors({"","exits off"}),false); eq(DGHUD.colors.status().exits,false); eq(colors({"","exits on"}),true)
  eq(colors({"","races off"}),false); eq(DGHUD.colors.status().races,false); eq(colors({"","classes off"}),false); eq(DGHUD.colors.status().classes,false); eq(colors({"","races on"}),true); eq(colors({"","classes on"}),true)
  eq(colors({"","highlights off"}),false); eq(DGHUD.colors.status().highlights,false); eq(DGHUD.user_settings.colorization.highlights_enabled,false); eq(DGHUD.colors.setFeature("highlights",true),true); eq(colors({"","highlights on"}),true)
  local trigger=assert(f.triggers[f.colorizerTrigger]); trigger("Obvious paths: north east west."); eq(#f.coloredSegments,4)
  eq(DGHUD.colors.toggle(),false); eq(DGHUD.user_settings.colorization.enabled,false); eq(DGHUD.colors.setEnabled(true),true); eq(DGHUD.colors.status().started,true); eq(hud.colorizer_enabled,true); eq(f.viewColorEnabled,true)
  eq(f.colorToggleCallback(),false); eq(DGHUD.user_settings.colorization.enabled,false); eq(f.colorToggleCallback(),true)
  local owned=f.colorizerTrigger; hud:reload(); eq(f.triggers[owned],nil); eq(hud.colorizer:status().enabled,true); eq(f.triggers[personal]~=nil,true)
  hud:shutdown(); eq(f:count(f.triggers),1); DGHUD=nil
end)
test("legacy disabled game highlights persist into every individual option across reload",function()
  local f=fake(); local hud=Main.new(f,{layout={},colorization={highlights_enabled=false}}); assert(hud:start())
  eq(hud.colorizer:status().highlights,false); eq(f.viewColorOptions.damage,false); eq(f.viewColorOptions.portal,false); eq(f.viewColorOptions.skills,false)
  hud:reload(); eq(hud.colorizer:status().highlights,false); eq(f.viewColorOptions.damage,false); eq(f.viewColorOptions.portal,false); eq(f.viewColorOptions.skills,false); hud:shutdown()
end)
test("help alias opens the owned responsive guide",function()
  local f=fake(); local shown=0; local view=f:createView(); function view:showHelp() shown=shown+1; return true end; function f:createView() return view end
  local hud=Main.new(f,{layout={}}); assert(hud:start()); assert(aliasCallback(f,"^dghud help$")()); eq(shown,1); hud:shutdown()
end)
test("map library alias loads a validated catalog directly without label clicks",function()
  local f=fake(); local complete,requests
  function f:fetchMapCatalog(done)
    requests=(requests or 0)+1; complete=done
    eq(self.mapLibraryShown,true); eq(self.mapLibraryMode,"library")
    eq(#self.mapLibraryCatalog,0); eq(self.mapLibraryCatalogStatus,"Loading community map catalog…")
    return true
  end
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  eq(hud.view.map_library_actions.browse.click,nil)
  hud.view.map_library_actions.browse.clickCallback=function() error("command invoked a label callback") end
  hud.view:setMapLibraryImportPending(true)
  local browse=assert(aliasCallback(f,"^dghud map library$")); assert(browse())
  eq(requests,1); eq(hud.view.map_library_import_pending,false)
  complete({schema=2,maps={{slug="test-map",name="Test Map",author="Test Author",publisher="test-author",description="",version="1.0.0",areas={"Test Area"},room_count=1,bytes=100,sha256=string.rep("a",64),download_url="https://raw.githubusercontent.com/wizzydizzy-ctrl/dragons-gate-map-library/main/maps/test-author/test-map.json"}}})
  eq(#f.mapLibraryCatalog,1); eq(f.mapLibraryCatalog[1].name,"Test Map")
  eq(f.mapLibraryCatalog[1].scope,"full_map"); eq(hud.map_catalog.maps,f.mapLibraryCatalog)
  assert(hud:reload()); hud.view.map_library_actions=nil
  assert(aliasCallback(f,"^dghud map library$")()); eq(requests,2)
  complete({schema=2,maps={}}); eq(#f.mapLibraryCatalog,0)
  eq(f.sent,nil); eq(f.submittedFeedback,nil); hud:shutdown()
end)
test("map library alias returns catalog start failures through the controller",function()
  local f=fake(); function f:fetchMapCatalog() return nil,"catalog download unavailable" end
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  local started,err=aliasCallback(f,"^dghud map library$")()
  eq(started,nil); eq(err,"catalog download unavailable")
  eq(f.mapLibraryShown,true); eq(f.mapLibraryMode,"library"); eq(#f.mapLibraryCatalog,0)
  eq(f.mapLibraryCatalogStatus,"Could not load library: "..err)
  local report=assert(hud.failure_reports:lastReport()); eq(report.category,"map_library")
  eq(report.context.operation,"browse"); eq(report.context.stage,"start")
  eq(f.submittedFeedback,nil); hud:shutdown()
end)
test("map library alias retains asynchronous download and validation failure handling",function()
  for _,failure in ipairs({
    {message="catalog request failed",stage="download"},
    {raw={schema=99,maps={}},stage="validation"},
  }) do
    local f=fake(); local complete
    function f:fetchMapCatalog(done) complete=done; return true end
    local hud=Main.new(f,{layout={}}); assert(hud:start())
    assert(aliasCallback(f,"^dghud map library$")())
    complete(failure.raw,failure.message)
    eq(#f.mapLibraryCatalog,0); eq(hud.map_catalog,nil)
    assert(f.mapLibraryCatalogStatus:find(failure.message or "invalid map catalog",1,true))
    local report=assert(hud.failure_reports:lastReport()); eq(report.category,"map_library")
    eq(report.context.operation,"browse"); eq(report.context.stage,failure.stage)
    eq(f.submittedFeedback,nil); hud:shutdown()
  end
end)
test("map debug alias submits a sanitized diagnostic anonymously",function()
  local f=fake(); local hud=Main.new(f,{layout={},edition="player",version="test",mapper={}}); assert(hud:start()); assert(aliasCallback(f,"^dghud map debug$")()); eq(f.submittedFeedback.kind,"feedback"); eq(f.submittedFeedback.summary,"Automatic mapper diagnostic"); eq(f.submittedFeedback.details:find("DGHUD mapper diagnostic",1,true)~=nil,true); eq(f.cleanupReports[#f.cleanupReports].message:find("DG%-MAP")~=nil,true); hud:shutdown()
end)
test("autoroller options commands and atomic settings use the active roller",function()
  local f=fake(); f.rollerSettingsSnapshot=function(config) return {schema=3,target_total=config.target_total or false,hard_stop=config.hard_stop or false,max_rolls=config.max_rolls or false,arrange_mode=config.arrange_mode or "manual",minimum_greats=config.minimum_greats or false,minimum_good_plus=config.minimum_good_plus or false,auto_start_on_name=config.auto_start_on_name~=false,min_stats={STR=(config.min_stats or {}).STR or false,MP=(config.min_stats or {}).MP or false}} end
  DGHUD={user_settings={}}; local hud=Main.new(f,{layout={},roller={target_total=53,hard_stop=62,reroll_delay=.1,reroll_command="reroll",use_min_stats=true,min_stats={STR=5}}}); assert(hud:start())
  local config=f.optionsActionCallback("roller_settings"); eq(config.target_total,53); assert(f.optionsActionCallback("roller_start")); eq(hud.roller.state.active,true); assert(f.optionsActionCallback("roller_stop")); eq(hud.roller.state.active,false)
  local ok,err=f.rollerSettingsCallback({target_total="60",hard_stop="off",max_rolls="500",reroll_delay="0.2",reroll_command="reroll",arrange_mode="minimums",minimum_greats="2",minimum_good_plus="5",auto_start_on_name=false,use_min_stats=true,min_stats={STR="6",MP="off"}}); assert(ok,err); eq(hud.roller.cfg.target_total,60); eq(hud.roller.cfg.hard_stop,nil); eq(hud.roller.cfg.arrange_mode,"minimums"); eq(hud.roller.cfg.minimum_greats,2); eq(hud.roller.cfg.minimum_good_plus,5); eq(hud.roller.cfg.min_stats.MP,nil); eq(f.savedRollerSettings.target_total,60)
  eq(DGHUD.user_settings.roller.schema,3); eq(DGHUD.user_settings.roller.hard_stop,false); eq(DGHUD.user_settings.roller.arrange_mode,"minimums"); eq(DGHUD.user_settings.roller.min_stats.MP,false); eq(DGHUD.user_settings.roller.auto_start_on_name,false)
  hud:shutdown(); DGHUD=nil
end)
test("public autoroller status returns defensive configuration copies",function()
  local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=53,hard_stop=62,reroll_command="n",min_stats={STR=5}}}); assert(hud:start()); DGHUD={controller=hud}; Main.installChatApi(DGHUD)
  local status=DGHUD.roller.status(); status.config.target_total=77; status.config.min_stats.STR=1; eq(hud.roller.cfg.target_total,53); eq(hud.roller.cfg.min_stats.STR,5); hud:shutdown(); DGHUD=nil
end)
test("autoroller session display follows rolls settings and reset without issuing commands",function()
  local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=77,auto_start_on_name=false,use_min_stats=true,min_stats={STR=7},show_every_roll=false}}); assert(hud:start())
  eq(f.rollerSession.rolls,0); eq(f.rollerSession.stats[1].name,"STR"); eq(f.rollerSession.stats[1].target_label,"Great")
  assert(hud.roller:start()); local stats={}; for _,name in ipairs(require("autoroller").order) do stats[name]=5 end; stats.STR=6
  assert(hud.roller:record(stats,"creator",require("autoroller").order)); eq(f.rollerSession.rolls,0); assert(hud.roller:confirmSessionRoll("creator")); eq(f.rollerSession.rolls,1); eq(f.rollerSession.stats[1].label,"Good"); eq(f.rollerSession.active,true)
  stats.STR=3; hud.roller:prepareForReroll("creator"); assert(hud.roller:record(stats,"creator",require("autoroller").order)); assert(hud.roller:confirmSessionRoll("creator")); eq(f.rollerSession.stats[1].value,6)
  assert(f.rollerSettingsCallback({min_stats={STR="6"}})); eq(f.rollerSession.stats[1].target_label,"Good"); eq(f.rollerSession.rolls,2)
  local before=f.rollerSessionUpdates; assert(f.optionsActionCallback("roller_settings")); eq(f.rollerSessionUpdates,before+1)
  assert(f.optionsActionCallback("roller_stop")); eq(f.rollerSession.active,false); eq(f.rollerSession.stats[1].value,6)
  assert(f.optionsActionCallback("roller_reset")); eq(f.rollerSession.rolls,0); eq(f.rollerSession.stats[1].value,nil); eq(#(f.sentCommands or {}),0)
  hud:shutdown()
end)
test("public autoroller session API returns defensive observed highs",function()
  local f=fake(); local hud=Main.new(f,{layout={},roller={target_total=77,auto_start_on_name=false,use_min_stats=true,min_stats={STR=7}}}); assert(hud:start()); DGHUD={controller=hud}; Main.installChatApi(DGHUD)
  assert(hud.roller:start()); local stats={}; for _,name in ipairs(require("autoroller").order) do stats[name]=6 end; assert(hud.roller:record(stats,"creator",require("autoroller").order)); assert(hud.roller:confirmSessionRoll("creator"))
  local session=DGHUD.roller.session(); eq(session.stats[1].label,"Good"); eq(session.stats[1].target_label,"Great"); session.stats[1].value=1; session.unmet[1].target=1
  eq(DGHUD.roller.session().stats[1].value,6); eq(DGHUD.roller.status().session.stats[1].target,7)
  hud:shutdown(); local result,err=DGHUD.roller.session(); eq(result,nil); eq(err,"autoroller is not running"); DGHUD=nil
end)
test("rune API exposes sorted trigger-safe variables and copies",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); DGHUD={controller=hud}; Main.installChatApi(DGHUD)
  hud.collector.snapshot.runes={items={{name="Healing",remaining=14},{name="Force",remaining=100}}}; hud:refresh()
  eq(DGHUD.runes.items[1].name,"Healing"); eq(DGHUD.runes.by_name.healing.remaining,14); eq(DGHUD.runes.remaining.force,100); eq(DGHUD.runes.getRemaining("FORCE"),100)
  local copy=DGHUD.runes.get("healing"); copy.remaining=999; eq(DGHUD.runes.by_name.healing.remaining,14); local all=DGHUD.runes.all(); eq(#all,2); eq(all[2].name,"Force")
  hud:shutdown(); DGHUD=nil
end)
test("chat trigger registration failure rolls back partial HUD runtime",function()
  local f=fake(); f.failChatTrigger=true; local hud=Main.new(f,{layout={}}); local started,err=hud:start()
  eq(started,nil); eq(tostring(err):find("chat trigger registration failed",1,true)~=nil,true); eq(hud.started,false); eq(hud.chat,nil); eq(hud:healthCheck(),nil)
  eq(f.deleted,1); eq(f:count(f.triggers),0); eq(f:count(f.events),0); eq(f:count(f.aliases),0); eq(f:count(f.timers),0)
end)
test("chat runtime has one owned trigger and cached personal API survives reload safely",function()
  local f=fake(); local unrelated=f:addLineTrigger(function() end); local hud=Main.new(f,{layout={}}); hud:start()
  eq(hud.chat.started,true); eq(f:count(f.triggers),8)
  DGHUD={controller=hud}; Main.installChatApi(DGHUD); local capture=DGHUD.chat.capture
  assert(capture("QUEST","before reload")); hud:reload(); DGHUD={controller=hud}; Main.installChatApi(DGHUD)
  eq(f:count(f.triggers),8); eq(f.loadRecentCalls,2); eq(#hud.chat:entries(),1); eq(hud.chat:entries()[1].message,"before reload")
  assert(capture("QUEST","after reload")); eq(#hud.chat:entries(),2); eq(hud.chat:entries()[2].message,"after reload")
  hud:shutdown(); eq(f:count(f.triggers),1); eq(f.triggers[unrelated]~=nil,true)
  local result,err=capture("QUEST","during shutdown"); eq(result,nil); eq(err,"chatbox is not running"); DGHUD=nil
end)
test("public capture fails while storage cleanup is re-entrant",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); hud:start(); DGHUD={controller=hud}; Main.installChatApi(DGHUD); local capture=DGHUD.chat.capture
  f.onStorageClose=function() f.reentrantResult,f.reentrantError=capture("QUEST","during close") end
  hud:shutdown(); eq(f.reentrantResult,nil); eq(f.reentrantError,"chatbox is not running"); eq(#f.chatEntries,0); DGHUD=nil
end)

test("reload and shutdown retain unrelated aliases events and timers",function()
  local f=fake(); local personalAlias=f:addAlias(); local personalEvent=f:addEvent("personal",function() end); local personalTimer=f:schedule(1,function() end)
  local hud=Main.new(f,{layout={}}); hud:start(); hud:reload(); hud:shutdown()
  eq(f.aliases[personalAlias]~=nil,true); eq(f.events[personalEvent]~=nil,true); eq(f.timers[personalTimer]~=nil,true)
end)

test("map adapter construction exceptions and nil results roll back startup",function()
  for _,mode in ipairs({"throw","nil"}) do
    local f=fake()
    function f:createMapAdapter()
      if mode=="throw" then error("adapter exploded") end
      return nil,"adapter unavailable"
    end
    local hud=Main.new(f,{layout={}}); local ok,err=hud:start()
    eq(ok,nil); eq(tostring(err):find(mode=="throw" and "adapter exploded" or "adapter unavailable",1,true)~=nil,true)
    eq(hud.started,false); eq(hud.map,nil); eq(hud.automapper,nil); eq(f:count(f.events),0); eq(f:count(f.aliases),0); eq(f:count(f.triggers),0)
  end
end)

test("automapper construction exceptions and nil results roll back startup",function()
  for _,mode in ipairs({"throw","nil"}) do
    local f=fake(); local hud=Main.new(f,{layout={}})
    hud.createAutomapper=function()
      if mode=="throw" then error("automapper exploded") end
      return nil,"automapper unavailable"
    end
    local ok,err=hud:start()
    eq(ok,nil); eq(tostring(err):find(mode=="throw" and "automapper exploded" or "automapper unavailable",1,true)~=nil,true)
    eq(hud.started,false); eq(hud.map,nil); eq(hud.automapper,nil); eq(f:count(f.events),0); eq(f:count(f.aliases),0); eq(f:count(f.triggers),0)
  end
end)

test("every post-hook startup failure restores hook and cleans runtime",function()
  local oldHook=_G.doSpeedWalk; local personal=function() return "personal" end
  for _,boundary in ipairs({"view","layout","collector","event","alias"}) do
    _G.doSpeedWalk=personal; local f=fake(); local hud=Main.new(f,{layout={}})
    if boundary=="view" then function f:createView() error("view exploded") end end
    if boundary=="layout" then function f:setBorders() error("layout exploded") end end
    if boundary=="collector" then function f:addLineTrigger() error("collector exploded") end end
    if boundary=="event" then function f:addEvent() error("event exploded") end end
    if boundary=="alias" then function f:addAlias() error("alias exploded") end end
    local ok,err=hud:start(); eq(ok,nil); eq(tostring(err):find("exploded",1,true)~=nil,true)
    eq(_G.doSpeedWalk,personal); eq(hud.started,false); eq(hud.walker,nil); eq(hud.special_transition,nil)
    eq(f:count(f.events),0); eq(f:count(f.aliases),0); eq(f:count(f.triggers),0); eq(f:count(f.timers),0)
  end
  _G.doSpeedWalk=oldHook
end)

test("walk failures emit one stopped status and clear generated marker",function()
  for _,boundary in ipairs({"send","schedule"}) do
    local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=1,name="A",area=1,exits={"north"}}}}; f.route={rooms={1,2},commands={"north"}}
    if boundary=="send" then function f:sendCommand() error("send exploded") end
    else function f:schedule() error("schedule exploded") end end
    local hud=Main.new(f,{layout={}}); assert(hud:start()); local before=#(f.mapperStatuses or {})
    local ok=aliasCallback(f,"^walkto\\s+(\\d+)$")("2"); eq(ok,nil); eq(hud.walker:active(),false); eq(hud.generated_command,nil)
    local stopped=0; for index=before+1,#f.mapperStatuses do if f.mapperStatuses[index][1]=="stopped" then stopped=stopped+1 end end
    eq(stopped,1); eq(f.mapperStatuses[#f.mapperStatuses][1],"stopped"); hud:shutdown()
  end
end)

test("walk aliases validate current room route safely and share one walker",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  f.route={rooms={175,176,180},commands={"north","east"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  local walkto=assert(aliasCallback(f,"^walkto\\s+(\\d+)$")); local walkstop=assert(aliasCallback(f,"^walkstop$")); local mapcenter=assert(aliasCallback(f,"^mapcenter$"))
  assert(walkto("180")); eq(f.sentCommands[#f.sentCommands],"n"); eq(hud.walker:active(),true)
  f.callbacks["sysDataSendRequest"](nil,"n"); eq(hud.walker:active(),true)
  f.callbacks["gmcp.Room.Info"](); eq(#f.sentCommands,1)
  walkstop(); eq(hud.walker:active(),false)
  mapcenter(); eq(f.map.centered,175)
end)

test("map adapter validates exact owned route steps and preserves special command syntax",function()
  local owners={[1]="DragonsGateHUD",[2]="DragonsGateHUD",[3]="DragonsGateHUD"}
  local adapter=MapAdapter.new({
    getRoomUserData=function(id,key) if key=="dghud.owner" then return owners[id] or "" end end,
    getRoomExits=function() return {} end,
    getSpecialExits=function(from,listAll) eq(from,1); eq(listAll,true); return {[2]={['Go Gate']="0"}} end,
  })
  local ok,command=adapter:validateRouteStep(1,2,"Go Gate")
  eq(ok,true); eq(command,"Go Gate")
  ok,command=adapter:validateRouteStep(1,2,"go gate")
  eq(ok,nil); eq(command,"special exit is not confirmed from 1 to 2")
  ok,command=adapter:validateRouteStep(1,3,"Go Gate")
  eq(ok,nil); eq(command,"special exit is not confirmed from 1 to 3")
  ok,command=adapter:validateRouteStep(1,2,"leave gate")
  eq(ok,nil); eq(command,"special exit is not confirmed from 1 to 2")
  owners[2]="Personal"
  ok,command=adapter:validateRouteStep(1,2,"Go Gate")
  eq(ok,nil); eq(command,"route endpoints are not owned by DragonsGateHUD")
end)

test("walkto crosses a confirmed special exit one command at a time around roundtime",function()
  local f=fake(); f.gmcp=gmcpRoom(1); f.route={rooms={1,2,3},commands={"  Go Gate  ","north"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.map.rooms[2]={}; hud.map.rooms[3]={}; hud.map.special[1]={from=1,to=2,command="Go Gate"}
  local walkto=assert(aliasCallback(f,"^walkto\\s+(\\d+)$")); assert(walkto("3"))
  eq(f.sentCommands[1],"Go Gate"); eq(f.sentCommands[2],nil); eq(hud.generated_command,"Go Gate")
  f.callbacks["sysDataSendRequest"](nil,"Go Gate"); eq(hud.generated_command,nil); eq(hud.walker:active(),true)
  f.gmcp=gmcpRoom(2); f.gmcp.Char.Vitals.roundtime=4; f.callbacks["gmcp.Char.Vitals"](); f.callbacks["gmcp.Room.Info"]()
  eq(#f.sentCommands,1); eq(hud.walker.waiting_roundtime,true)
  f.gmcp.Char.Vitals.roundtime=0; f.callbacks["gmcp.Char.Vitals"]()
  eq(f.sentCommands[2],"n"); eq(f.sentCommands[3],nil)
  f.callbacks["sysDataSendRequest"](nil,"n"); f.gmcp=gmcpRoom(3); f.callbacks["gmcp.Room.Info"]()
  eq(hud.walker:active(),false); eq(hud.generated_command,nil)
end)

test("native map click crosses a confirmed special exit with exact generated isolation",function()
  local oldHook,oldPath,oldDir=_G.doSpeedWalk,_G.speedWalkPath,_G.speedWalkDir
  local f=fake(); f.gmcp=gmcpRoom(1); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.map.rooms[2]={}; hud.map.rooms[3]={}; hud.map.special[1]={from=1,to=2,command="go gate"}; hud.map.links[1]={from=2,to=3,direction="e"}
  _G.speedWalkPath={1,2,3}; _G.speedWalkDir={"go gate","east"}; assert(_G.doSpeedWalk())
  eq(f.sentCommands[1],"go gate"); eq(hud.generated_command,"go gate")
  f.callbacks["sysDataSendRequest"](nil,"go gate"); f.gmcp=gmcpRoom(2); f.callbacks["gmcp.Room.Info"]()
  eq(f.sentCommands[2],"e"); eq(f.sentCommands[3],nil)
  hud:shutdown(); _G.doSpeedWalk=oldHook; _G.speedWalkPath=oldPath; _G.speedWalkDir=oldDir
end)

test("special walking stops on an unexpected room and movement timeout",function()
  local f=fake(); f.gmcp=gmcpRoom(1); f.route={rooms={1,2},commands={"go gate"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); hud.map.rooms[2]={}; hud.map.special[1]={from=1,to=2,command="go gate"}
  local walkto=assert(aliasCallback(f,"^walkto\\s+(\\d+)$")); assert(walkto("2"))
  f.callbacks["sysDataSendRequest"](nil,"go gate"); f.gmcp=gmcpRoom(99); f.callbacks["gmcp.Room.Info"]()
  eq(hud.walker:active(),false); eq(hud.last_mapper_status,"Walk stopped: unexpected room 99")
  f.gmcp=gmcpRoom(1); hud.automapper.current_id=1; assert(walkto("2")); local timeout=hud.walker.timeout
  local callback=assert(f.timers[timeout]); f.timers[timeout]=nil; callback()
  eq(hud.walker:active(),false); eq(hud.generated_command,nil); eq(hud.last_mapper_status,"Walk stopped: movement timed out")
end)

test("manually typed non-direction command replaces a generated special walk",function()
  local f=fake(); f.gmcp=gmcpRoom(1); f.route={rooms={1,2},commands={"go gate"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); hud.map.rooms[2]={}; hud.map.special[1]={from=1,to=2,command="go gate"}
  assert(aliasCallback(f,"^walkto\\s+(\\d+)$")("2")); eq(hud.generated_command,"go gate")
  f.callbacks["sysDataSendRequest"](nil,"pull lever")
  eq(hud.walker:active(),false); eq(hud.generated_command,nil); eq(hud.last_mapper_status,"Walk stopped: manual movement")
  eq(hud.special_transition:pending(),nil)
end)

test("routine walking stops are statuses and do not overwrite mapper errors",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}; f.route={rooms={175,176},commands={"north"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); hud.last_mapper_error="earlier failure"
  assert(aliasCallback(f,"^walkto\\s+(\\d+)$")("176")); aliasCallback(f,"^walkstop$")()
  local status=hud:mapStatus(); eq(status.last_error,"earlier failure"); eq(status.last_status,"Walk stopped: requested")
  assert(aliasCallback(f,"^walkto\\s+(\\d+)$")("176")); f.callbacks["sysDataSendRequest"](nil,"east")
  status=hud:mapStatus(); eq(status.last_error,"earlier failure"); eq(status.last_status,"Walk stopped: manual movement")
  hud:shutdown(); eq(hud.last_mapper_error,"earlier failure")
end)

test("walkto rejects missing current rooms route errors and unconfirmed special exits",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local walkto=assert(aliasCallback(f,"^walkto\\s+(\\d+)$")); local ok,err=walkto("20"); eq(ok,nil); eq(err,"current room is unavailable")
  hud.automapper.current_id=10; f.routeError="no route"; ok,err=walkto("20"); eq(ok,nil); eq(err,"no route")
  f.routeError=nil; f.route={rooms={10,20},commands={"go portal"}}; ok,err=walkto("20"); eq(ok,nil); eq(err,"special exit is not confirmed from 10 to 20")
end)

test("native map click uses walker route and restores the previous global hook",function()
  local previous=function() return "personal" end; local oldHook=_G.doSpeedWalk; _G.doSpeedWalk=previous
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); local ownedHook=_G.doSpeedWalk; eq(ownedHook~=previous,true)
  hud.map.rooms[176]={}; hud.map.links[1]={from=175,to=176,direction="n"}; _G.speedWalkPath={175,176}; _G.speedWalkDir={"north"}; assert(ownedHook()); eq(f.sentCommands[#f.sentCommands],"n")
  hud:shutdown(); eq(_G.doSpeedWalk,previous); eq(f:count(f.timers),0); eq(f:count(f.aliases),0)
  _G.doSpeedWalk=oldHook; _G.speedWalkPath=nil; _G.speedWalkDir=nil
end)

test("native map click snapshots route globals before ownership checks",function()
  local oldHook,oldPath,oldDir=_G.doSpeedWalk,_G.speedWalkPath,_G.speedWalkDir
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); hud.map.rooms[176]={}; hud.map.links[1]={from=175,to=176,direction="n"}
  local originalIsOwned=hud.map.isOwned; local changed=false
  hud.map.isOwned=function(map,id)
    if not changed then changed=true; _G.speedWalkPath={999}; _G.speedWalkDir={"south"} end
    return originalIsOwned(map,id)
  end
  _G.speedWalkPath={175,176}; _G.speedWalkDir={"north"}; assert(_G.doSpeedWalk()); eq(f.sentCommands[#f.sentCommands],"n")
  hud:shutdown(); _G.doSpeedWalk=oldHook; _G.speedWalkPath=oldPath; _G.speedWalkDir=oldDir
end)

test("disabled mapper never replaces personal speedwalk hook",function()
  local old=_G.doSpeedWalk; local personal=function() return "personal" end; _G.doSpeedWalk=personal
  local f=fake(); local hud=Main.new(f,{layout={},mapper={enabled=false}}); assert(hud:start()); eq(_G.doSpeedWalk,personal); hud:shutdown(); eq(_G.doSpeedWalk,personal); _G.doSpeedWalk=old
end)

test("map click delegates unowned and mixed routes but handles wholly owned routes",function()
  local oldHook,oldPath,oldDir=_G.doSpeedWalk,_G.speedWalkPath,_G.speedWalkDir
  local delegated=0; local personal=function() delegated=delegated+1; return "personal" end; _G.doSpeedWalk=personal
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  local hud=Main.new(f,{layout={},mapper={}}); assert(hud:start()); hud.map.isOwned=function(_,id) return id==175 or id==176 end
  _G.speedWalkPath={900,901}; _G.speedWalkDir={"n"}; eq(_G.doSpeedWalk(),"personal"); eq(delegated,1)
  _G.speedWalkPath={175,901}; _G.speedWalkDir={"n"}; eq(_G.doSpeedWalk(),"personal"); eq(delegated,2)
  hud.map.links[1]={from=175,to=176,direction="n"}; _G.speedWalkPath={175,176}; _G.speedWalkDir={"n"}; assert(_G.doSpeedWalk()); eq(delegated,2)
  hud:shutdown(); eq(_G.doSpeedWalk,personal); _G.doSpeedWalk=oldHook; _G.speedWalkPath=oldPath; _G.speedWalkDir=oldDir
end)

test("native map click accepts speedWalkPath without the current room",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=175,name="A",area=1,exits={"north"}}}}
  local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.map.rooms[176]={}; hud.map.links[1]={from=175,to=176,direction="n"}; _G.speedWalkPath={176}; _G.speedWalkDir={"north"}; assert(_G.doSpeedWalk()); eq(hud.walker:active(),true); eq(f.sentCommands[#f.sentCommands],"n")
  hud:shutdown(); _G.speedWalkPath=nil; _G.speedWalkDir=nil
end)

test("Mudlet send with no return value still starts controlled walking",function()
  local f=fake(); function f:sendCommand(command) self.sentCommands=self.sentCommands or {}; self.sentCommands[#self.sentCommands+1]=command end
  f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=1,name="A",area=1,exits={"north"}}}}; f.route={rooms={1,2},commands={"north"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); local walkto=assert(aliasCallback(f,"^walkto\\s+(\\d+)$"))
  assert(walkto("2")); eq(hud.walker:active(),true); eq(f.sentCommands[#f.sentCommands],"n"); hud:shutdown()
end)

test("walker stops on disconnect WrongDir unexpected room manual movement and shutdown",function()
  local f=fake(); f.gmcp={Char={Vitals={hp=1,hp_max=1}},Room={Info={num=1,name="A",area=1,exits={"north"}}}}; f.route={rooms={1,2},commands={"north"}}
  local hud=Main.new(f,{layout={}}); assert(hud:start()); local walkto=assert(aliasCallback(f,"^walkto\\s+(\\d+)$"))
  walkto("2"); f.callbacks["sysDataSendRequest"](nil,"east"); eq(hud.walker:active(),false)
  walkto("2"); f.callbacks["gmcp.Room.WrongDir"](); eq(hud.walker:active(),false)
  walkto("2"); f.gmcp.Room.Info={num=99,name="Elsewhere",area=1,exits={}}; f.callbacks["gmcp.Room.Info"](); eq(hud.walker:active(),false)
  f.gmcp.Room.Info={num=1,name="A",area=1,exits={"north"}}; hud.automapper.current_id=1; walkto("2"); f.callbacks["sysDisconnectionEvent"](); eq(hud.walker:active(),false)
  walkto("2"); hud:shutdown(); eq(f:count(f.timers),0)
end)

test("skills settings save both lists independently and preserve all display preferences across reload",function()
  local previous=_G.DGHUD
  local f=fake(); local hud=Main.new(f,Settings.merge(require("defaults"),{display={side_text_scale=.9,auto_wrap=false,align_input=true,personal="keep"}}))
  assert(hud:start()); DGHUD={controller=hud,user_settings={display={personal="keep"}}}
  local initial=f.optionsActionCallback("skill_settings")
  eq(initial.main_skill_sort.primary,"level"); eq(initial.sidebar_skill_sort.direction,"desc")
  initial.main_skill_sort.primary="name"; eq(hud:skillSettings().main_skill_sort.primary,"level")
  local chosen={main_skills=false,main_skill_sort={primary="name",direction="desc",secondary="none",secondary_direction="asc"},
    sidebar_skill_sort={primary="ready",direction="asc",secondary="number",secondary_direction="desc"}}
  local saved=assert(f.optionsActionCallback("skill_settings_save",chosen))
  eq(saved.main_skills,false); eq(hud.skill_display.sort.primary,"name"); eq(hud.skill_display.enabled,false)
  eq(f.viewSkillSettings.sidebar_skill_sort.primary,"ready"); eq(f.viewSkillSettings.sidebar_skill_sort.secondary_direction,"desc")
  eq(hud.settings.display.personal,"keep"); eq(DGHUD.user_settings.display.personal,"keep")
  eq(f.savedDisplaySettings.side_text_scale,.9); eq(f.savedDisplaySettings.align_input,true); eq(f.savedDisplaySettings.auto_wrap,false)
  saved.main_skill_sort.primary="level"; chosen.sidebar_skill_sort.primary="level"
  eq(hud:skillSettings().main_skill_sort.primary,"name"); eq(hud:skillSettings().sidebar_skill_sort.primary,"ready")
  assert(hud:setDisplayTextSize("large")); eq(f.savedDisplaySettings.main_skill_sort.primary,"name")
  eq(hud:setMainConsoleAutoWrap(true),true); eq(f.savedDisplaySettings.sidebar_skill_sort.primary,"ready")
  eq(hud:setMainInputAligned(false),false); eq(f.savedDisplaySettings.sidebar_skill_sort.secondary_direction,"desc")
  eq(hud:setMainSkillsEnabled(true),true); eq(f.savedDisplaySettings.main_skill_sort.direction,"desc")
  assert(hud:reload()); eq(hud.skill_display.sort.primary,"name"); eq(f.viewSkillSettings.sidebar_skill_sort.primary,"ready")
  local cold=Main.new(fake(),Settings.merge(require("defaults"),{display=f.savedDisplaySettings}))
  assert(cold:start()); eq(cold.skill_display.sort.primary,"name"); eq(cold:skillSettings().sidebar_skill_sort.secondary_direction,"desc")
  cold:shutdown(); hud:shutdown(); DGHUD=previous
end)

test("skill settings reject invalid values and failed writes without changing active or stored sorting",function()
  local previous=_G.DGHUD; local f=fake(); local hud=Main.new(f,{layout={}})
  assert(hud:start()); DGHUD={user_settings={display={personal="keep"}}}
  local chosen=hud:skillSettings(); chosen.main_skill_sort.primary="name"; chosen.sidebar_skill_sort.primary="number"
  for _,bad in ipairs({false,"invalid",{main_skills="true"},{main_skills=true,main_skill_sort=false},{main_skills=true,main_skill_sort={primary="invalid"}}}) do
    eq(f.optionsActionCallback("skill_settings_save",bad),nil)
  end
  eq(f.savedDisplaySettings,nil); eq(hud.skill_display.sort.primary,"level")
  local before=f.skillSortUpdates; f.failDisplaySettingsSave="disk full"
  local result,err=f.optionsActionCallback("skill_settings_save",chosen)
  eq(result,nil); assert(err:find("disk full",1,true)); eq(f.skillSortUpdates,before)
  eq(hud:skillSettings().main_skill_sort.primary,"level"); eq(hud:skillSettings().sidebar_skill_sort.primary,"level")
  eq(DGHUD.user_settings.display.main_skill_sort,nil); eq(DGHUD.user_settings.display.personal,"keep")
  hud:shutdown(); DGHUD=previous
end)

test("changing only skill order preserves an in flight table and does not resend game commands",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  local display=hud.skill_display
  display:onLine("Skill                     Remain Level",1)
  display:onLine(" Sharp Weapons             400    4",2)
  local response=assert(display.response); local sent=#(f.sentCommands or {})
  local chosen=hud:skillSettings(); chosen.main_skill_sort.primary="number"; chosen.main_skill_sort.direction="asc"
  chosen.sidebar_skill_sort.primary="uses"
  assert(hud:setSkillSettings(chosen)); eq(display.response,response); eq(display.sort.primary,"number")
  eq(#(f.sentCommands or {}),sent); eq(f.viewSkillSettings.sidebar_skill_sort.primary,"uses")
  hud:shutdown()
end)

test("main skills option defaults on persists off through other display settings reload and cold start",function()
  local previous=_G.DGHUD
  local f=fake(); local hud=Main.new(f,Settings.merge(require("defaults"),{layout={}})); assert(hud:start())
  DGHUD={controller=hud,user_settings={}}; eq(hud:mainSkillsEnabled(),true); eq(f.viewMainSkills,true)
  eq(f.optionsActionCallback("main_skills"),false); eq(f.savedDisplaySettings.main_skills,false)
  eq(DGHUD.user_settings.display.main_skills,false); eq(hud.skill_display.enabled,false)
  assert(hud:setDisplayTextSize("small")); eq(f.savedDisplaySettings.main_skills,false)
  eq(hud:setMainConsoleAutoWrap(false),false); eq(f.savedDisplaySettings.main_skills,false)
  eq(hud:setMainInputAligned(true),true); eq(f.savedDisplaySettings.main_skills,false)
  assert(hud:reload()); eq(hud:mainSkillsEnabled(),false); eq(hud.skill_display.enabled,false); eq(f.viewMainSkills,false)
  local coldFake=fake(); local cold=Main.new(coldFake,Settings.merge(require("defaults"),{display=f.savedDisplaySettings}))
  assert(cold:start()); eq(cold:mainSkillsEnabled(),false); eq(coldFake.viewMainSkills,false)
  cold:shutdown(); hud:shutdown(); DGHUD=previous
end)

test("main skills failed persistence keeps the current option formatter and saved preference",function()
  local previous=_G.DGHUD
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); DGHUD={user_settings={display={main_skills=true}}}
  f.failDisplaySettingsSave="disk full"
  local value,err=f.optionsActionCallback("main_skills"); eq(value,nil); assert(err:find("disk full",1,true))
  assert(f.commandErrors[1]:find("Could not save main skills display",1,true))
  eq(hud:mainSkillsEnabled(),true); eq(hud.skill_display.enabled,true); eq(f.viewMainSkills,true)
  eq(DGHUD.user_settings.display.main_skills,true); eq(f.savedDisplaySettings,nil)
  hud:shutdown(); DGHUD=previous
end)

test("main skills formatter and collector independently retain right sidebar skills and defer main rows",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start())
  hud.collector:onOutgoing("skill")
  local formatter=assert(f.triggers[hud.skill_display.trigger])
  local lines={"Skill Remain Level"," Sharp Weapons       400 4","An enemy attacks."," Dodging       50 5",">"}
  for row,line in ipairs(lines) do hud.collector:onLine(line); formatter(line,row) end
  eq(hud.last_state.skills.items[1].name,"Dodging"); eq(hud.last_state.skills.items[2].name,"Sharp Weapons")
  eq(hud.last_state.skills.items[2].remain,400); eq(f.replacedSkills,nil)
  local timer=hud.skill_display.timer; local callback=f.timers[timer]; f.timers[timer]=nil; callback()
  eq(#f.replacedSkills,3); eq(f.replacedSkills[1].line_number,1)
  eq(f.replacedSkills[2].line_number,2); eq(f.replacedSkills[2].display_text,"     2  Sharps     4   400")
  eq(f.replacedSkills[3].line_number,4); eq(f.replacedSkills[3].display_text,"     9  Dodging    5    50")
  eq(f.replacedSkills[2].style_id,"skill_combat"); eq(f.replacedSkills[3].style_id,"skill_combat")
  eq(hud.last_state.skills.items[2].name,"Sharp Weapons"); hud:shutdown()
end)

test("main skills disconnect dispatch cancels every owned handler and shutdown removes the formatter",function()
  local f=fake(); local hud=Main.new(f,{layout={}}); assert(hud:start()); local display=hud.skill_display
  local trigger=f.triggers[display.trigger]; trigger("Skill Remain Level",1); trigger(" Sharp Weapons       400 4",2); trigger(">",3)
  local timer=display.timer; local late=f.timers[timer]
  f.callbacks.sysDisconnectionEvent(); eq(display.timer,nil); eq(f.timers[timer],nil); late(); eq(f.replacedSkills,nil)
  local owned=display.trigger; hud:shutdown(); eq(f.triggers[owned],nil); eq(f:count(f.events),0); eq(f:count(f.triggers),0)
end)

test("optional main skills missing or failed registration keeps the rest of the HUD running",function()
  for _,mode in ipairs({"missing","failed","throws","event"}) do
    local f=fake()
    if mode=="missing" then f.addSkillDisplayTrigger=nil
    elseif mode=="failed" then function f:addSkillDisplayTrigger() return nil end
    elseif mode=="throws" then function f:addSkillDisplayTrigger() error("unavailable") end
    else local add=f.addEvent; function f:addEvent(name,fn) if name=="sysInstallPackage" then return nil end; return add(self,name,fn) end end
    local hud=Main.new(f,{layout={}}); assert(hud:start()); eq(hud.started,true); eq(hud.skill_display,nil); eq(hud.chat.started,true)
    assert(f.commandErrors[1]:find("Main skills display is unavailable",1,true))
    eq(hud:mainSkillsEnabled(),true); hud:shutdown(); eq(f:count(f.triggers),0); eq(f:count(f.events),0)
  end
end)


local skillPrefixPattern="^(?i:skill)\\s+(.+)$"
local skillPrefixLines={"Skill Remain Level"," Sharp Weapons       400 4"," Dodging       50 5",
  "An enemy attacks."," Shield Parry       80 3"," First Aid       0 2",">"}

-- Capabilities used by these integration cases stay local to their fixtures.
local function withSkillPrefix(enabled,fn)
  local f=fake(); local hud
  f.skillBatches={}; f.skillConsole={}; f.skillSendOwnership={}
  function f:replaceSkillOutput(rows)
    self.replacedSkills=rows; self.skillBatches[#self.skillBatches+1]=rows
    for _,row in ipairs(rows) do
      eq(self.skillConsole[row.line_number],row.source_line)
      if row.remove then self.skillConsole[row.line_number]=nil
      else assert(type(row.display_text)=="string"); self.skillConsole[row.line_number]=row.display_text end
    end
    return true
  end
  function f:sendCommand(command)
    self.sent=command; self.sentCommands=self.sentCommands or {}; self.sentCommands[#self.sentCommands+1]=command
    self.skillSendOwnership[#self.skillSendOwnership+1]=hud.skills_filter_sending==true
    self:emit("sysDataSendRequest",nil,command)
    return true
  end
  hud=Main.new(f,{layout={},display={main_skills=enabled}})
  assert(hud:start())
  local ok,err=pcall(fn,f,hud)
  local stopped,stopErr=pcall(hud.shutdown,hud)
  assert(ok,err); assert(stopped,stopErr)
  eq(f:count(f.events),0); eq(f:count(f.aliases),0); eq(f:count(f.triggers),0); eq(f:count(f.timers),0)
end
local function skillPrefixLine(f,hud,line,row,displayFirst)
  f.skillConsole[row]=line
  local display=assert(f.triggers[hud.skill_display.trigger])
  local collector=assert(f.triggers[hud.collector.runtime.triggers[1]])
  if displayFirst then display(line,row); collector(line) else collector(line); display(line,row) end
end
local function skillPrefixResponse(f,hud,displayFirst,firstRow,boundary,firstIndex)
  firstRow=firstRow or 1
  for index=firstIndex or 1,#skillPrefixLines do
    local line=index==#skillPrefixLines and (boundary or ">") or skillPrefixLines[index]
    skillPrefixLine(f,hud,line,firstRow+index-1,displayFirst)
  end
end
local function flushSkillPrefix(f,hud)
  for _=1,8 do
    local id=hud.collector.skill_boundary
    if not id then id=hud.skill_display.timer end
    if not id or f.timer_delays[id]~=0 then return end
    local callback=assert(f.timers[id]); f.timers[id]=nil; callback()
  end
  error("skill response did not finish within its bounded callbacks")
end
local function skillPrefixText(f,firstRow)
  local lines={}
  for row=firstRow or 1,(firstRow or 1)+#skillPrefixLines-1 do
    if f.skillConsole[row] then lines[#lines+1]=f.skillConsole[row] end
  end
  return table.concat(lines,"\n")
end
local function assertFullSkillSnapshot(hud)
  -- Collection retains legacy server names even when formatted labels use the
  -- current canonical names. Raw formatting-OFF output must stay unchanged.
  for _,snapshot in ipairs({assert(hud.collector.snapshot.skills),assert(hud.last_state.skills)}) do
    eq(#snapshot.items,4)
    local expected={["Sharp Weapons"]={400,4},Dodging={50,5},["Shield Parry"]={80,3},["First Aid"]={0,2}}
    for _,skill in ipairs(snapshot.items) do
      local values=assert(expected[skill.name],"unexpected or duplicate skill: "..tostring(skill.name))
      eq(skill.remain,values[1]); eq(skill.level,values[2]); expected[skill.name]=nil
    end
    eq(next(expected),nil)
  end
end
local function assertSkillPrefixResult(f,formatted)
  local text=skillPrefixText(f)
  assert(text:find(formatted and "Sharps" or "Sharp Weapons",1,true))
  assert(text:find(formatted and "Shield Use" or "Shield Parry",1,true))
  eq(text:find("Dodging",1,true),nil); eq(text:find("First Aid",1,true),nil)
  eq(f.skillConsole[4],"An enemy attacks."); eq(f.skillConsole[7],">")
end

test("skill prefix alias uses scoped case insensitive capture and owns exactly one registration across reload",function()
  withSkillPrefix(true,function(f,hud)
    eq(f:count(f.aliases),#Events.aliases+41)
    local callback=assert(aliasCallback(f,skillPrefixPattern))
    eq(aliasCallback(f,"^skill$"),nil); eq(aliasCallback(f,"^(?i:skill)$"),nil)
    local seen={}; hud.requestSkills=function(_,query) seen[#seen+1]=query; return true end
    assert(callback("Sh")); assert(callback({"SKILL Sh","Sh"}))
    local previous=_G.matches
    _G.matches={"sKiLl Sh","Sh"}; local ok,err=pcall(callback); _G.matches=previous; assert(ok,err)
    eq(#seen,3); for _,query in ipairs(seen) do eq(query,"Sh") end
    local owned; for id,alias in pairs(f.aliases) do if alias.pattern==skillPrefixPattern then owned=id end end
    assert(hud:start()); eq(f:count(f.aliases),#Events.aliases+41)
    assert(hud:reload()); eq(f.killed[owned],true); eq(f:count(f.aliases),#Events.aliases+41)
    local count=0; for _,alias in pairs(f.aliases) do if alias.pattern==skillPrefixPattern then count=count+1 end end; eq(count,1)
  end)
end)

test("skill prefix alias sends only the fixed raw skill command without alias expansion or recursion",function()
  withSkillPrefix(true,function(f,hud)
    local previousSend,previousExpand=_G.send,_G.expandAlias
    local queries={}; local request=hud.skill_display.requestFilter
    hud.skill_display.requestFilter=function(self,query) queries[#queries+1]=query; return request(self,query) end
    local sends,expansions=0,0
    _G.expandAlias=function() expansions=expansions+1; error("skill command recursed through aliases") end
    _G.send=function(command)
      sends=sends+1; eq(sends,1); eq(command,"skill"); eq(hud.skills_filter_sending,true)
      eq(hud.skill_display:filterPending(),true)
      f:emit("sysDataSendRequest",nil,command)
      eq(hud.skill_display:filterPending(),true)
      return true
    end
    f.sendCommand=MudletAdapter.sendCommand
    local ok,err=pcall(function() assert(aliasCallback(f,skillPrefixPattern)({"SKILL Sh","Sh"})) end)
    _G.send=previousSend; _G.expandAlias=previousExpand
    assert(ok,err); eq(sends,1); eq(expansions,0); eq(#queries,1); eq(queries[1],"sh")
    eq(hud.skills_filter_sending,nil); eq(hud.collector.active.command,"skill")
    skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertSkillPrefixResult(f,true); assertFullSkillSnapshot(hud)
  end)
end)

test("skill prefix filters one response after full raw capture in either trigger order and table boundary",function()
  for _,displayFirst in ipairs({false,true}) do
    for _,boundary in ipairs({">",""}) do
      withSkillPrefix(true,function(f,hud)
        assert(hud:requestSkills("sh")); eq(f.sentCommands[1],"skill"); eq(#f.sentCommands,1)
        eq(f.skillSendOwnership[1],true); eq(hud.skills_filter_sending,nil)
        local raw=assert(hud.collector.active).lines
        skillPrefixResponse(f,hud,displayFirst,1,boundary)
        eq(#f.skillBatches,0); eq(#raw,#skillPrefixLines)
        for index,line in ipairs(skillPrefixLines) do eq(raw[index],index==#skillPrefixLines and boundary or line) end
        if boundary==">" then assertFullSkillSnapshot(hud) end
        flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
        local text=skillPrefixText(f); assert(text:find("Sharps",1,true)); assert(text:find("Shield Use",1,true))
        eq(text:find("Dodging",1,true),nil); eq(text:find("First Aid",1,true),nil)
        eq(f.skillConsole[4],"An enemy attacks."); eq(f.skillConsole[7],boundary)
        eq(hud.skill_display:filterPending(),false); eq(#f.skillBatches,1)
        f:sendCommand("skill"); skillPrefixResponse(f,hud,displayFirst,20); flushSkillPrefix(f,hud)
        local full=skillPrefixText(f,20)
        for _,name in ipairs({"Sharps","Shield Use","Dodging","First Aid"}) do assert(full:find(name,1,true)) end
        assertFullSkillSnapshot(hud); eq(#f.sentCommands,2)
      end)
    end
  end
end)

test("skill all displays every skill and clears one request ownership with formatting on or off",function()
  for _,enabled in ipairs({true,false}) do
    withSkillPrefix(enabled,function(f,hud)
      assert(aliasCallback(f,skillPrefixPattern)({"SkIlL ALL","ALL"}))
      eq(f.sentCommands[1],"skill"); eq(#f.sentCommands,1)
      skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      local text=skillPrefixText(f)
      for _,name in ipairs({enabled and "Sharps" or "Sharp Weapons",enabled and "Shield Use" or "Shield Parry","Dodging","First Aid"}) do
        assert(text:find(name,1,true))
      end
      eq(hud.skill_display:filterPending(),false); eq(hud:mainSkillsEnabled(),enabled)
    end)
  end
end)

test("skill prefix no match consumes the response and treats pattern characters as literal query data",function()
  for _,query in ipairs({"weaponz","sh.*;quit"}) do
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills(query)); eq(f.sentCommands[1],"skill"); eq(#f.sentCommands,1)
      skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      eq(f.skillConsole[1],"No skills match: "..query)
      for _,row in ipairs({2,3,5,6}) do eq(f.skillConsole[row],nil) end
      eq(f.skillConsole[4],"An enemy attacks."); eq(f.skillConsole[7],">")
      eq(hud.skill_display:filterPending(),false)
      assert(hud:requestSkills("fi")); skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud)
      local text=skillPrefixText(f,20); assert(text:find("First Aid",1,true)); eq(text:find("Sharps",1,true),nil)
    end)
  end
end)

test("skill prefix remains functional with main formatting off and leaves the next bare skill response raw",function()
  withSkillPrefix(false,function(f,hud)
    assert(hud:requestSkills("sh")); skillPrefixResponse(f,hud); flushSkillPrefix(f,hud)
    assertSkillPrefixResult(f,false); assertFullSkillSnapshot(hud)
    eq(f.skillConsole[1],"Skill Remain Level"); eq(#f.skillBatches,1); eq(hud.skill_display.enabled,false)
    eq(hud:mainSkillsEnabled(),false); eq(f.savedDisplaySettings,nil)
    f:sendCommand("skill"); skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud)
    for index,line in ipairs(skillPrefixLines) do eq(f.skillConsole[19+index],line) end
    eq(#f.skillBatches,1); assertFullSkillSnapshot(hud)
  end)
end)

test("skill prefix refuses an active character refresh without preparing a filter or sending another command",function()
  withSkillPrefix(true,function(f,hud)
    hud.collector:onOutgoing("stat"); local active=hud.collector.active; local timer=hud.collector.timeout
    local prepared=0; local request=hud.skill_display.requestFilter
    hud.skill_display.requestFilter=function(self,query) prepared=prepared+1; return request(self,query) end
    local ok,err=aliasCallback(f,skillPrefixPattern)("sh")
    eq(ok,nil); assert(type(err)=="string" and err:lower():find("refresh",1,true))
    eq(prepared,0); eq(f.sentCommands,nil); eq(hud.collector.active,active); eq(hud.collector.timeout,timer)
    eq(hud.skill_display:filterPending(),false); eq(f.commandErrors[1],err)
    hud.collector:cancelActive(); assert(hud:requestSkills("sh")); eq(prepared,1)
    skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertSkillPrefixResult(f,true)
  end)
end)

test("skill prefix rejects overlapping queries while waiting collecting and awaiting deferred replacement",function()
  for _,phase in ipairs({"waiting","collecting","pending"}) do
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills("sh"))
      if phase=="collecting" then
        skillPrefixLine(f,hud,skillPrefixLines[1],1); skillPrefixLine(f,hud,skillPrefixLines[2],2)
      elseif phase=="pending" then skillPrefixResponse(f,hud) end
      eq(hud.skill_display:filterPending(),true)
      local display=hud.skill_display; local timer,response,pending=display.timer,display.response,display.pending
      local cancels=f.timer_cancels[timer]; local active=hud.collector.active
      -- Isolate the display ownership guard from the separate collector busy guard.
      hud.collector.active=nil; local ok,err=hud:requestSkills("fi"); hud.collector.active=active
      eq(ok,nil); assert(type(err)=="string" and err:lower():find("wait",1,true))
      eq(#f.sentCommands,1); eq(display.timer,timer); eq(display.response,response); eq(display.pending,pending)
      eq(f.timer_cancels[timer],cancels); eq(hud.skills_filter_sending,nil)
      if phase=="collecting" then skillPrefixResponse(f,hud,false,1,">",3)
      elseif phase=="waiting" then skillPrefixResponse(f,hud) end
      flushSkillPrefix(f,hud); assertSkillPrefixResult(f,true); assertFullSkillSnapshot(hud)
      assert(hud:requestSkills("fi")); eq(#f.sentCommands,2)
    end)
  end
end)

test("manual bare skill and skills clear waiting collecting and deferred filters including late callbacks",function()
  for _,command in ipairs({"  sKiLl  ","  SkIlLs  "}) do
    for _,phase in ipairs({"waiting","collecting","pending"}) do
      withSkillPrefix(true,function(f,hud)
        assert(hud:requestSkills("sh"))
        if phase=="collecting" then
          skillPrefixLine(f,hud,skillPrefixLines[1],1); skillPrefixLine(f,hud,skillPrefixLines[2],2)
        elseif phase=="pending" then skillPrefixResponse(f,hud) end
        local timer=hud.skill_display.timer; local late=assert(f.timers[timer])
        f:sendCommand(command)
        eq(hud.skill_display:filterPending(),false); eq(f.timers[timer],nil); eq(hud.skills_filter_sending,nil)
        late(); eq(#f.skillBatches,0); eq(f.skillSendOwnership[2],false); eq(f.sentCommands[2],command)
        skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
        local text=skillPrefixText(f,20)
        for _,name in ipairs({"Sharps","Shield Use","Dodging","First Aid"}) do assert(text:find(name,1,true)) end
      end)
    end
  end
end)

test("indirect skill commands leave a queued prefix filter in place",function()
  withSkillPrefix(true,function(f,hud)
    assert(hud:requestSkills("sh"))
    for _,command in ipairs({"skill sh","info skills","info skill"}) do
      f:emit("sysDataSendRequest",nil,command); eq(hud.skill_display:filterPending(),true)
    end
    eq(#f.sentCommands,1); skillPrefixResponse(f,hud); flushSkillPrefix(f,hud)
    assertSkillPrefixResult(f,true); assertFullSkillSnapshot(hud)
  end)
end)

test("disconnect clears every skill prefix phase and invalidates late display callbacks",function()
  for _,phase in ipairs({"waiting","collecting","pending"}) do
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills("sh"))
      if phase=="collecting" then
        skillPrefixLine(f,hud,skillPrefixLines[1],1); skillPrefixLine(f,hud,skillPrefixLines[2],2)
      elseif phase=="pending" then skillPrefixResponse(f,hud) end
      local display=hud.skill_display; local timer=display.timer; local late=assert(f.timers[timer])
      f:emit("sysDisconnectionEvent")
      eq(display:filterPending(),false); eq(display.response,nil); eq(display.pending,nil); eq(display.timer,nil)
      eq(hud.collector.active,nil); eq(f.timers[timer],nil); late(); eq(#f.skillBatches,0)
      f:sendCommand("skill"); skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      local text=skillPrefixText(f,20); assert(text:find("Dodging",1,true)); assert(text:find("First Aid",1,true))
    end)
  end
end)

test("skill prefix send failures cancel ownership and timers then allow a fresh request",function()
  for _,mode in ipairs({"false","false_error","nil_error","throws"}) do
    withSkillPrefix(true,function(f,hud)
      local send=f.sendCommand; local late,timer
      function f:sendCommand(command)
        eq(command,"skill"); eq(hud.skills_filter_sending,true); eq(hud.skill_display:filterPending(),true)
        timer=hud.skill_display.timer; late=assert(self.timers[timer])
        if mode=="throws" then error("send failed") end
        if mode=="nil_error" then return nil,"send failed" end
        if mode=="false_error" then return false,"send failed" end
        return false
      end
      local ok,err=hud:requestSkills("sh")
      eq(ok,nil); assert(type(err)=="string" and #err>0)
      eq(hud.skills_filter_sending,nil); eq(hud.skill_display:filterPending(),false); eq(hud.skill_display.timer,nil)
      eq(f.timers[timer],nil); late(); eq(#f.skillBatches,0)
      f.sendCommand=send; assert(hud:requestSkills("fi")); skillPrefixResponse(f,hud); flushSkillPrefix(f,hud)
      local text=skillPrefixText(f); assert(text:find("First Aid",1,true)); eq(text:find("Sharps",1,true),nil)
      assertFullSkillSnapshot(hud)
    end)
  end
end)

test("skill prefix accepts a successful Mudlet send with no return value and retains owned outgoing filter",function()
  withSkillPrefix(true,function(f,hud)
    local send=f.sendCommand
    function f:sendCommand(command) send(self,command) end
    assert(hud:requestSkills("sh")); eq(hud.skills_filter_sending,nil); eq(hud.skill_display:filterPending(),true)
    eq(#f.sentCommands,1); skillPrefixResponse(f,hud); flushSkillPrefix(f,hud)
    assertSkillPrefixResult(f,true); assertFullSkillSnapshot(hud)
  end)
end)

test("skill prefix invalid query data never prepares display state or sends commands",function()
  withSkillPrefix(true,function(f,hud)
    for _,query in ipairs({false,42,{},"sh\nquit","sh\0",string.rep("s",129)}) do
      local ok,err=hud:requestSkills(query)
      eq(ok,nil); assert(type(err)=="string" and #err>0)
      eq(f.sentCommands,nil); eq(hud.skill_display:filterPending(),false); eq(hud.skills_filter_sending,nil)
    end
  end)
end)


-- These cases exercise controller/collector ownership; native row deletion and
-- viewport redraw remain covered by the dedicated skill adapter tests.
local function fireOwnedSkillTimer(f,id)
  local callback=assert(f.timers[id],"owned skill timer is missing")
  f.timers[id]=nil; callback()
end
local function prepareSkillFilterPhase(f,hud,phase)
  assert(hud:requestSkills("sh"))
  if phase=="collecting" then
    skillPrefixLine(f,hud,skillPrefixLines[1],1); skillPrefixLine(f,hud,skillPrefixLines[2],2)
  elseif phase=="pending" then skillPrefixResponse(f,hud)
  elseif phase=="boundary" then skillPrefixResponse(f,hud,false,1,"") end
end

test("skill filter runtime audit one result and no match retain every sidebar skill before a subsequent full query",function()
  for _,enabled in ipairs({true,false}) do
    for _,displayFirst in ipairs({false,true}) do
      for _,boundary in ipairs({">",""}) do
        for _,query in ipairs({"dod","absent"}) do
          withSkillPrefix(enabled,function(f,hud)
            assert(aliasCallback(f,skillPrefixPattern)({"SKILL "..query,query}))
            eq(#f.sentCommands,1); eq(f.sentCommands[1],"skill"); eq(f.skillSendOwnership[1],true)
            skillPrefixResponse(f,hud,displayFirst,1,boundary); eq(#f.skillBatches,0)
            flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud); eq(#hud.view.state.skills.items,4)
            local kept=0
            for _,row in ipairs({2,3,5,6}) do
              if f.skillConsole[row] then kept=kept+1; assert(f.skillConsole[row]:find("Dodging",1,true)) end
            end
            eq(kept,query=="dod" and 1 or 0)
            if query=="absent" then eq(f.skillConsole[1],"No skills match: absent") end
            eq(f.skillConsole[4],"An enemy attacks."); eq(f.skillConsole[7],boundary)
            eq(hud.collector.active,nil); eq(hud.collector.timeout,nil); eq(hud.skill_display.timer,nil)
            eq(hud.skill_display:filterPending(),false)
            f:sendCommand("skill"); skillPrefixResponse(f,hud,displayFirst,20); flushSkillPrefix(f,hud)
            assertFullSkillSnapshot(hud); eq(#hud.view.state.skills.items,4)
            local full=skillPrefixText(f,20)
            for _,name in ipairs({enabled and "Sharps" or "Sharp Weapons","Dodging",enabled and "Shield Use" or "Shield Parry","First Aid"}) do
              assert(full:find(name,1,true),name.." missing from the subsequent full query")
            end
            eq(#f.sentCommands,2); eq(f.skillSendOwnership[2],false)
            eq(#f.skillBatches,enabled and 2 or 1)
          end)
        end
      end
    end
  end
end)

test("skill filter runtime audit refuses collector overlap throughout initial recovery and drain timers",function()
  for _,phase in ipairs({"initial","recovery","drain"}) do
    withSkillPrefix(true,function(f,hud)
      f:sendCommand("skill")
      if phase~="initial" then fireOwnedSkillTimer(f,hud.collector.timeout) end
      if phase=="drain" then fireOwnedSkillTimer(f,hud.collector.timeout) end
      eq(hud.collector.active.timeout_stage,phase)
      local active,timer=hud.collector.active,hud.collector.timeout
      local callback=assert(f.timers[timer]); local cancels=f.timer_cancels[timer]
      local prepared=0; local request=hud.skill_display.requestFilter
      hud.skill_display.requestFilter=function(self,query) prepared=prepared+1; return request(self,query) end
      local ok,err=aliasCallback(f,skillPrefixPattern)("dod")
      eq(ok,nil); assert(err:lower():find("refresh",1,true)); eq(prepared,0)
      eq(#f.sentCommands,1); eq(hud.collector.active,active); eq(hud.collector.timeout,timer)
      eq(f.timers[timer],callback); eq(f.timer_cancels[timer],cancels)
      eq(hud.skill_display:filterPending(),false); eq(hud.skills_filter_sending,nil)
      skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      assert(hud:requestSkills("dod")); eq(#f.sentCommands,2)
    end)
  end
end)

test("skill filter runtime audit expired query leaves the recovering collector owned and accepts delayed full output",function()
  withSkillPrefix(true,function(f,hud)
    assert(hud:requestSkills("dod")); local expired=hud.skill_display.timer
    fireOwnedSkillTimer(f,hud.collector.timeout)
    local active,timer=hud.collector.active,hud.collector.timeout
    eq(active.timeout_stage,"recovery"); eq(f.timer_delays[timer],3)
    fireOwnedSkillTimer(f,expired)
    eq(hud.skill_display:filterPending(),false); eq(hud.skill_display.timer,nil)
    eq(hud.collector.active,active); eq(hud.collector.timeout,timer)
    local ok,err=hud:requestSkills("fi"); eq(ok,nil); assert(err:lower():find("refresh",1,true))
    eq(#f.sentCommands,1); eq(hud.collector.timeout,timer)
    skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
    for _,name in ipairs({"Sharps","Dodging","Shield Use","First Aid"}) do assert(skillPrefixText(f):find(name,1,true)) end
    eq(f.timers[timer],nil); assert(hud:requestSkills("fi")); eq(#f.sentCommands,2)
  end)
end)

test("skill filter runtime audit blank boundary preserves the full snapshot before an overlapping INFO request",function()
  withSkillPrefix(true,function(f,hud)
    assert(hud:requestSkills("dod")); skillPrefixResponse(f,hud,false,1,"")
    local boundary=hud.collector.skill_boundary; local lateBoundary=assert(f.timers[boundary])
    f:sendCommand("info")
    assertFullSkillSnapshot(hud); eq(hud.collector.active.command,"info")
    local active,timer,nudge=hud.collector.active,hud.collector.timeout,hud.collector.prompt_nudge
    eq(f.timers[boundary],nil); lateBoundary(); flushSkillPrefix(f,hud)
    eq(hud.collector.active,active); eq(hud.collector.timeout,timer); eq(hud.collector.prompt_nudge,nudge)
    assert(f.timers[timer]); assert(f.timers[nudge]); eq(#f.skillBatches,1)
    assert(skillPrefixText(f):find("Dodging",1,true)); eq(skillPrefixText(f):find("Sharps",1,true),nil)
    eq(f.skillConsole[4],"An enemy attacks."); assertFullSkillSnapshot(hud)
    local ok,err=hud:requestSkills("fi"); eq(ok,nil); assert(err:lower():find("refresh",1,true))
    eq(#f.sentCommands,2); eq(hud.collector.timeout,timer)
  end)
end)

for _,action in ipairs({"manual full query","disconnect"}) do
  test("skill filter runtime audit cancelled collector timeout cannot disown a new query after "..action,function()
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills("sh"))
      local oldTimer=hud.collector.timeout; local late=assert(f.timers[oldTimer])
      if action=="disconnect" then f:emit("sysDisconnectionEvent"); assert(hud:requestSkills("fi"))
      else f:sendCommand("skill") end
      local active,timer=hud.collector.active,hud.collector.timeout
      local displayTimer=hud.skill_display.timer
      assert(active); assert(timer and timer~=oldTimer); eq(f.timers[oldTimer],nil)
      late()
      eq(hud.collector.active,active)
      -- A cancelled callback must not clear the newer request's cancellation handle.
      eq(hud.collector.timeout,timer); assert(f.timers[timer])
      eq(hud.skill_display.timer,displayTimer)
      skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      eq(f.timers[timer],nil)
    end)
  end)
end

test("skill filter runtime audit reload and update handoff invalidate old callbacks in every response phase",function()
  for _,action in ipairs({"reload","update"}) do
    for _,phase in ipairs({"waiting","collecting","pending","boundary"}) do
      withSkillPrefix(true,function(f,hud)
        prepareSkillFilterPhase(f,hud,phase)
        local retiredDisplay,retiredCollector=hud.skill_display,hud.collector
        local callbacks={}
        for _,id in pairs({display=retiredDisplay.timer,timeout=retiredCollector.timeout,boundary=retiredCollector.skill_boundary}) do
          callbacks[id]=assert(f.timers[id])
        end
        local retiredTrigger=retiredDisplay.trigger
        local current=hud
        if action=="reload" then assert(hud:reload())
        else
          hud.update_handoff=true; hud.update_preserve_view=true; assert(hud:shutdown())
          current=Main.new(f,hud.settings); assert(current:start())
        end
        local ok,err=pcall(function()
          eq(retiredDisplay.started,false); eq(retiredCollector.started,false); eq(f.triggers[retiredTrigger],nil)
          for id in pairs(callbacks) do eq(f.timers[id],nil) end
          local owner=current
          function f:sendCommand(command)
            self.sentCommands[#self.sentCommands+1]=command
            self.skillSendOwnership[#self.skillSendOwnership+1]=owner.skills_filter_sending==true
            self:emit("sysDataSendRequest",nil,command); return true
          end
          assert(current:requestSkills("fi"))
          local timer,displayTimer=current.collector.timeout,current.skill_display.timer
          for _,callback in pairs(callbacks) do callback() end
          eq(current.collector.timeout,timer); eq(current.skill_display.timer,displayTimer)
          eq(#f.skillBatches,0); eq(current.skill_display:filterPending(),true)
          skillPrefixResponse(f,current,false,20); flushSkillPrefix(f,current); assertFullSkillSnapshot(current)
          local text=skillPrefixText(f,20); assert(text:find("First Aid",1,true)); eq(text:find("Sharps",1,true),nil)
          eq(#f.skillBatches,1); eq(f.skillSendOwnership[2],true)
        end)
        if current~=hud then current:shutdown() end
        assert(ok,err)
      end)
    end
  end
end)

test("skill filter runtime audit only owned package install and uninstall cancel every display phase",function()
  for _,event in ipairs({"sysInstallPackage","sysUninstallPackage"}) do
    for _,phase in ipairs({"waiting","collecting","pending","boundary"}) do
      withSkillPrefix(true,function(f,hud)
        prepareSkillFilterPhase(f,hud,phase)
        local display=hud.skill_display; local timer=display.timer; local late=assert(f.timers[timer])
        f:emit(event,event,"UnrelatedPackage"); eq(display.timer,timer); eq(display:filterPending(),true)
        f:emit(event,event,hud.settings.package_name or "DragonsGateHUD")
        eq(display.timer,nil); eq(display.response,nil); eq(display.pending,nil); eq(display:filterPending(),false)
        eq(f.timers[timer],nil); late(); eq(#f.skillBatches,0)
        f:sendCommand("skill"); skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud)
        assertFullSkillSnapshot(hud)
        for _,name in ipairs({"Sharps","Dodging","Shield Use","First Aid"}) do assert(skillPrefixText(f,20):find(name,1,true)) end
        eq(display:filterPending(),false)
      end)
    end
  end
end)

test("skill filter runtime audit incoming combat survives a no match blank boundary and remains captured",function()
  for _,displayFirst in ipairs({false,true}) do
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills("absent")); skillPrefixResponse(f,hud,displayFirst,1,"")
      local combat={"The academy bully punches at you!","The attack misses.","[4 sec. delay]"}
      for index,line in ipairs(combat) do
        skillPrefixLine(f,hud,line,7+index,displayFirst)
        assert(f.triggers[hud.chat.trigger])(line)
      end
      flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      eq(f.skillConsole[1],"No skills match: absent")
      for index,line in ipairs(combat) do eq(f.skillConsole[7+index],line) end
      local entries=hud.chat:entries("COMBAT"); eq(#entries,2)
      for index=1,2 do eq(entries[index].category,"COMBAT"); eq(entries[index].message,combat[index]) end
      eq(hud.last_state.vitals.roundtime,4); eq(#f.sentCommands,1); eq(#f.skillBatches,1)
      for _,row in ipairs(f.skillBatches[1]) do assert(row.line_number<=6,"combat row was rewritten") end
    end)
  end
end)

-- Synthetic possessed-skill fixtures: the weapons group must narrow only the
-- main response, never synthesize skills or remove the full sidebar snapshot.
local weaponSkillItems={
  {"Biting",10,1}, {"First Aid",0,9}, {"Sharp Weapons",400,4}, {"Weapon Smithing",12,8},
  {"Clawing",50,4}, {"Shield Parry",1,10}, {"Throw Weapons",50,3}, {"Identify Weapon Quality",0,11},
  {"Breath Weapon",25,3}, {"Focus Force",0,12}, {"Pole Weapons",100,2}, {"Missile Weapons",400,5},
  {"Armor Smithing",8,7}, {"Webbing",0,3}, {"Blunt Weapons",0,4}, {"Stinging",100,3},
  {"Identify Gems/Minerals",1,13}, {"Identify Armor Quality",2,14}, {"Brawling",42,10}, {"Quickdraw",18,8},
}
local function weaponRawRow(item)
  return string.format(" %-25s %6d %5d",item[1],item[2],item[3])
end
local function weaponSkillResponse(f,hud,items,displayFirst,firstRow,boundary)
  firstRow=firstRow or 1; boundary=boundary or ">"
  local response={first_row=firstRow,row_numbers={},lines={"Skill Remain Level"}}
  for index,item in ipairs(items) do
    response.row_numbers[index]=firstRow+#response.lines
    response.lines[#response.lines+1]=weaponRawRow(item)
    if index==4 then
      response.prose_row=firstRow+#response.lines
      response.lines[#response.lines+1]="An enemy attacks."
    end
  end
  response.boundary_row=firstRow+#response.lines
  response.lines[#response.lines+1]=boundary
  for index,line in ipairs(response.lines) do skillPrefixLine(f,hud,line,firstRow+index-1,displayFirst) end
  return response
end
local function assertWeaponSnapshot(hud,items)
  for _,snapshot in ipairs({assert(hud.collector.snapshot.skills),assert(hud.last_state.skills),assert(hud.view.state.skills)}) do
    eq(#snapshot.items,#items)
    local expected={}
    for _,item in ipairs(items) do expected[item[1]]={item[2],item[3]} end
    for _,skill in ipairs(snapshot.items) do
      local values=assert(expected[skill.name],"unexpected or duplicated sidebar skill: "..tostring(skill.name))
      eq(skill.remain,values[1]); eq(skill.level,values[2]); expected[skill.name]=nil
    end
    eq(next(expected),nil)
  end
end
local function weaponOutputRows(f)
  local rows={}
  for index,row in ipairs(assert(f.replacedSkills)) do
    if index>1 and not row.remove then rows[#rows+1]=row end
  end
  return rows
end
local function weaponOutputIds(f)
  local ids={}
  for _,row in ipairs(weaponOutputRows(f)) do
    ids[#ids+1]=assert(tonumber(row.display_text:match("^%s*(%d+)%s%s+")),"missing formatted skill ID")
  end
  return table.concat(ids,",")
end
local function assertWeaponQueryComplete(f,hud,response,commands)
  eq(#f.sentCommands,commands or 1)
  for _,command in ipairs(f.sentCommands) do eq(command,"skill","only the raw skill command may be sent") end
  if response.prose_row then eq(f.skillConsole[response.prose_row],"An enemy attacks.") end
  eq(f.skillConsole[response.boundary_row],response.lines[#response.lines])
  eq(hud.collector.active,nil); eq(hud.collector.timeout,nil); eq(hud.collector.prompt_nudge,nil)
  eq(hud.collector.skill_boundary,nil); eq(hud.skill_display.timer,nil); eq(hud.skill_display:filterPending(),false)
end

test("skill weapons runtime exact group preserves snapshots formatted styles raw rows and possessed subsets",function()
  for _,query in ipairs({"weapons","WEAPONS","wEaPoNs","  WeApOnS  "}) do
    for _,displayFirst in ipairs({false,true}) do
      for _,boundary in ipairs({">",""}) do
        withSkillPrefix(true,function(f,hud)
          assert(aliasCallback(f,skillPrefixPattern)({"sKiLl "..query,query}))
          eq(#f.sentCommands,1); eq(f.sentCommands[1],"skill"); eq(f.skillSendOwnership[1],true)
          eq(hud.skill_display.filter_query,"weapons")
          local response=weaponSkillResponse(f,hud,weaponSkillItems,displayFirst,1,boundary)
          eq(#f.skillBatches,0); flushSkillPrefix(f,hud)
          eq(#f.skillBatches,1); eq(weaponOutputIds(f),"6,3,47,2,48,49,5,57,4,46")
          assertWeaponSnapshot(hud,weaponSkillItems); assertWeaponQueryComplete(f,hud,response)
        end)
      end
    end
  end
  withSkillPrefix(true,function(f,hud)
    assert(hud:requestSkills("weapons"))
    local response=weaponSkillResponse(f,hud,weaponSkillItems)
    flushSkillPrefix(f,hud)
    local expected={
      {6,"Missiles",5,400}, {3,"Blunts",4,0}, {47,"Clawing",4,50}, {2,"Sharps",4,400},
      {48,"Webbing",3,0}, {49,"Breath Weapon",3,25}, {5,"Thrown",3,50}, {57,"Stinging",3,100},
      {4,"Piercing",2,100}, {46,"Biting",1,10},
    }
    eq(f.replacedSkills[1].display_text,string.format("%6s  %-13s  %3s  %4s","Number","Skill","LVL","USES"))
    local rows=weaponOutputRows(f); eq(#rows,#expected)
    for index,skill in ipairs(expected) do
      eq(rows[index].display_text,string.format("%6d  %-13s  %3d  %4d",skill[1],skill[2],skill[3],skill[4]))
      eq(rows[index].category,skill[4]==0 and "ready" or "combat")
      eq(rows[index].style_id,skill[4]==0 and "skill_ready" or "skill_combat")
    end
    assertWeaponSnapshot(hud,weaponSkillItems); assertWeaponQueryComplete(f,hud,response)
  end)
  withSkillPrefix(false,function(f,hud)
    assert(aliasCallback(f,skillPrefixPattern)({"SKILL WEAPONS","WEAPONS"}))
    local response=weaponSkillResponse(f,hud,weaponSkillItems,true,1,"")
    flushSkillPrefix(f,hud)
    local expected={1,3,5,7,9,11,12,14,15,16}
    local rows=weaponOutputRows(f); eq(#rows,#expected)
    for index,itemIndex in ipairs(expected) do
      eq(rows[index].display_text,weaponRawRow(weaponSkillItems[itemIndex]))
      eq(rows[index].category,"neutral"); eq(rows[index].style_id,nil)
    end
    eq(f.skillConsole[response.first_row],"Skill Remain Level")
    eq(hud:mainSkillsEnabled(),false); eq(f.savedDisplaySettings,nil)
    assertWeaponSnapshot(hud,weaponSkillItems); assertWeaponQueryComplete(f,hud,response)
  end)
  local cases={
    {indexes={3,7,11,12,15},ids="6,3,2,5,4",raw={1,2,3,4,5}},
    {indexes={1,5,9,14,16},ids="47,48,49,57,46",raw={1,2,3,4,5}},
    {indexes={2,3,8,14},ids="2,48",raw={2,4}},
  }
  for _,case in ipairs(cases) do
    for _,enabled in ipairs({true,false}) do
      withSkillPrefix(enabled,function(f,hud)
        local items={}; for _,index in ipairs(case.indexes) do items[#items+1]=weaponSkillItems[index] end
        assert(hud:requestSkills("weapons"))
        local response=weaponSkillResponse(f,hud,items)
        flushSkillPrefix(f,hud)
        if enabled then eq(weaponOutputIds(f),case.ids)
        else
          local rows=weaponOutputRows(f); eq(#rows,#case.raw)
          for index,itemIndex in ipairs(case.raw) do eq(rows[index].display_text,weaponRawRow(items[itemIndex])) end
        end
        assertWeaponSnapshot(hud,items); assertWeaponQueryComplete(f,hud,response)
      end)
    end
  end
end)

test("skill weapons runtime full followups no match and literal near keywords never retain a stale group",function()
  for _,enabled in ipairs({true,false}) do
    for _,action in ipairs({"bare","all"}) do
      withSkillPrefix(enabled,function(f,hud)
        assert(hud:requestSkills("weapons"))
        local filtered=weaponSkillResponse(f,hud,weaponSkillItems)
        flushSkillPrefix(f,hud); assertWeaponQueryComplete(f,hud,filtered)
        local previous=#f.skillBatches
        if action=="bare" then f:sendCommand("skill")
        else assert(aliasCallback(f,skillPrefixPattern)({"SKILL ALL","ALL"})) end
        local full=weaponSkillResponse(f,hud,weaponSkillItems,true,100)
        flushSkillPrefix(f,hud)
        if enabled then
          eq(#f.skillBatches,previous+1); eq(#weaponOutputRows(f),#weaponSkillItems)
          local ids={}; for _,row in ipairs(weaponOutputRows(f)) do ids[tonumber(row.display_text:match("^%s*(%d+)"))]=true end
          for _,id in ipairs({1,2,3,4,5,6,7,8,10,14,34,35,42,46,47,48,49,50,57,32}) do eq(ids[id],true) end
        else
          eq(#f.skillBatches,previous+(action=="all" and 1 or 0))
          for index,item in ipairs(weaponSkillItems) do eq(f.skillConsole[full.row_numbers[index]],weaponRawRow(item)) end
        end
        eq(f.skillSendOwnership[2],action=="all")
        assertWeaponSnapshot(hud,weaponSkillItems); assertWeaponQueryComplete(f,hud,full,2)
      end)
    end
  end
  for _,enabled in ipairs({true,false}) do
    for _,boundary in ipairs({">",""}) do
      withSkillPrefix(enabled,function(f,hud)
        local items={weaponSkillItems[2],weaponSkillItems[4],weaponSkillItems[6],weaponSkillItems[8],weaponSkillItems[10]}
        assert(hud:requestSkills("  WEAPONS "))
        local response=weaponSkillResponse(f,hud,items,false,1,boundary)
        flushSkillPrefix(f,hud)
        eq(f.skillConsole[1],"No skills match: weapons"); eq(#weaponOutputRows(f),0)
        for _,row in ipairs(response.row_numbers) do eq(f.skillConsole[row],nil) end
        eq(#f.skillBatches,1); assertWeaponSnapshot(hud,items); assertWeaponQueryComplete(f,hud,response)
      end)
    end
  end
  for _,query in ipairs({"weapon","weap","weapons extra","weapons.*","weapons;quit"}) do
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills(query))
      local response=weaponSkillResponse(f,hud,weaponSkillItems)
      flushSkillPrefix(f,hud)
      if query=="weapon" or query=="weap" then
        eq(weaponOutputIds(f),"35"); eq(weaponOutputRows(f)[1].style_id,"skill_utility")
      else eq(#weaponOutputRows(f),0); eq(f.skillConsole[1],"No skills match: "..query) end
      assertWeaponSnapshot(hud,weaponSkillItems); assertWeaponQueryComplete(f,hud,response)
    end)
  end
end)

test("skill weapons runtime native send forwards one raw skill and never expands aliases sends the prefix or adds Enter",function()
  withSkillPrefix(true,function(f,hud)
    local oldSend,oldExpand=_G.send,_G.expandAlias
    local sends,expansions={},0
    _G.expandAlias=function() expansions=expansions+1; error("unexpected alias expansion") end
    _G.send=function(command)
      sends[#sends+1]=command; eq(command,"skill"); eq(hud.skills_filter_sending,true)
      eq(hud.skill_display:filterPending(),true)
      f:emit("sysDataSendRequest",nil,command); return true
    end
    f.sendCommand=MudletAdapter.sendCommand
    local ok,err=pcall(function()
      assert(aliasCallback(f,skillPrefixPattern)({"SKILL WEAPONS","WEAPONS"}))
      local response=weaponSkillResponse(f,hud,weaponSkillItems,true)
      flushSkillPrefix(f,hud); eq(#sends,1); eq(sends[1],"skill"); eq(expansions,0)
      eq(weaponOutputIds(f),"6,3,47,2,48,49,5,57,4,46")
      assertWeaponSnapshot(hud,weaponSkillItems)
      eq(f.skillConsole[response.prose_row],"An enemy attacks."); eq(f.skillConsole[response.boundary_row],">")
      eq(hud.collector.active,nil); eq(hud.collector.prompt_nudge,nil); eq(hud.skill_display:filterPending(),false)
    end)
    _G.send=oldSend; _G.expandAlias=oldExpand
    assert(ok,err)
  end)
end)

-- Group expectations are independent of matchesFilter/category: include ready
-- combat, ready utility, unknown skills, and names resembling group keywords.
local groupedSkillItems={}
for index,item in ipairs(weaponSkillItems) do groupedSkillItems[index]=item end
groupedSkillItems[21]={"Future Art",0,6}
groupedSkillItems[22]={"Combat Theory",11,6}
groupedSkillItems[23]={"Utility Research",13,6}
groupedSkillItems[24]={"Train Lore",7,6}
local groupedSkillCases={
  {query="combat",raw={1,2,3,5,6,7,9,10,11,12,14,15,16,19,20},sorted={10,6,19,2,20,12,15,5,3,14,9,7,16,11,1},category="combat"},
  {query="utility",raw={4,8,13,17,18,21,22,23,24},sorted={18,17,8,4,13,21,24,22,23},category="utility"},
  {query="train",raw={2,8,10,14,15,21},sorted={10,8,2,21,15,14},category="ready"},
}
local function assertGroupedSkillRows(f,case,enabled)
  local expected=enabled and case.sorted or case.raw
  local rows=weaponOutputRows(f); eq(#rows,#expected)
  local short={ ["Sharp Weapons"]="Sharps",["Blunt Weapons"]="Blunts",["Pole Weapons"]="Piercing",
    ["Throw Weapons"]="Thrown",["Missile Weapons"]="Missiles",["Shield Parry"]="Shield Use" }
  for index,itemIndex in ipairs(expected) do
    local item=groupedSkillItems[itemIndex]; local row=rows[index]
    if enabled then
      local label=row.display_text:match("^%s*[%d?]+%s%s+(.-)%s%s+%d+%s+%d+%s*$")
      eq(label,short[item[1]] or item[1])
      local level,remain=row.display_text:match("(%d+)%s+(%d+)%s*$")
      eq(tonumber(level),item[3]); eq(tonumber(remain),item[2])
      local category=item[2]==0 and "ready" or case.category
      eq(row.category,category); eq(row.style_id,"skill_"..category)
    else
      eq(row.display_text,weaponRawRow(item)); eq(row.category,"neutral"); eq(row.style_id,nil)
    end
  end
end

test("skill groups normalize runtime aliases and filter styles after complete sidebar capture",function()
  for _,case in ipairs(groupedSkillCases) do
    for _,query in ipairs({case.query,case.query:upper(),"  "..case.query:upper().."  "}) do
      for _,enabled in ipairs({true,false}) do
        for _,displayFirst in ipairs({false,true}) do
          for _,boundary in ipairs({">",""}) do
            withSkillPrefix(enabled,function(f,hud)
              assert(aliasCallback(f,skillPrefixPattern)({"sKiLl "..query,query}))
              eq(#f.sentCommands,1); eq(f.sentCommands[1],"skill"); eq(f.skillSendOwnership[1],true)
              eq(hud.skill_display.filter_query,case.query)
              local raw=assert(hud.collector.active).lines
              local response=weaponSkillResponse(f,hud,groupedSkillItems,displayFirst,1,boundary)
              eq(#f.skillBatches,0); eq(#raw,#response.lines)
              for index,line in ipairs(response.lines) do eq(raw[index],line) end
              flushSkillPrefix(f,hud)
              eq(#f.skillBatches,1); assertGroupedSkillRows(f,case,enabled)
              assertWeaponSnapshot(hud,groupedSkillItems); assertWeaponQueryComplete(f,hud,response)
              eq(hud:mainSkillsEnabled(),enabled); eq(f.savedDisplaySettings,nil)
            end)
          end
        end
      end
    end
  end
end)

test("skill group membership remains semantic when colors are disabled or customized",function()
  for _,config in ipairs({{enabled=false,skills_enabled=false},
      {styles={skill_combat={foreground="#ffff00"},skill_utility={foreground="#00ff00"},skill_ready={foreground="#0000ff"}}}}) do
    for _,case in ipairs(groupedSkillCases) do
      withSkillPrefix(true,function(f,hud)
        hud.settings.colorization=config
        assert(hud:requestSkills(case.query))
        local response=weaponSkillResponse(f,hud,groupedSkillItems)
        flushSkillPrefix(f,hud); assertGroupedSkillRows(f,case,true)
        assertWeaponSnapshot(hud,groupedSkillItems); assertWeaponQueryComplete(f,hud,response)
      end)
    end
  end
end)

test("skill groups never train clear history or retain filtering in bare and all followups",function()
  for _,case in ipairs(groupedSkillCases) do
    for _,enabled in ipairs({true,false}) do
      for _,action in ipairs({"bare","all"}) do
        withSkillPrefix(enabled,function(f,hud)
          f.skillConsole[0]="Retained earlier game output"
          local entry={category="ROOM",message="Retained chat history",line="Retained chat history",source="builtin"}
          assert(hud.chat:accept(entry)); local history=hud.chat.history.items; local saved=f.chatEntries
          local historyCount,savedCount=#history,#saved
          hud.clearVisibleChat=function() error("skill filtering must not clear visible chat") end
          hud.clearSavedChat=function() error("skill filtering must not delete saved chat") end
          f.requestPurge=function() error("skill filtering must not purge history") end
          assert(aliasCallback(f,skillPrefixPattern)(case.query))
          local response=weaponSkillResponse(f,hud,groupedSkillItems)
          flushSkillPrefix(f,hud); assertGroupedSkillRows(f,case,enabled)
          assertWeaponQueryComplete(f,hud,response)
          local prior={}; for row,text in pairs(f.skillConsole) do prior[row]=text end
          local batches=#f.skillBatches
          if action=="bare" then f:sendCommand("skill")
          else assert(aliasCallback(f,skillPrefixPattern)({"SKILL ALL","ALL"})) end
          eq(#f.sentCommands,2)
          local full=weaponSkillResponse(f,hud,groupedSkillItems,true,100)
          flushSkillPrefix(f,hud)
          eq(#f.skillBatches,batches+((enabled or action=="all") and 1 or 0))
          if enabled or action=="all" then eq(#weaponOutputRows(f),#groupedSkillItems)
          else
            for index,item in ipairs(groupedSkillItems) do eq(f.skillConsole[full.row_numbers[index]],weaponRawRow(item)) end
          end
          for row,text in pairs(prior) do eq(f.skillConsole[row],text) end
          eq(hud.chat.history.items,history); eq(#history,historyCount); eq(history[historyCount],entry)
          eq(f.chatEntries,saved); eq(#saved,savedCount); eq(saved[savedCount],entry)
          assertWeaponSnapshot(hud,groupedSkillItems); assertWeaponQueryComplete(f,hud,full,2)
        end)
      end
    end
  end
end)

test("manual raw skill cancels every pending group phase without duplicate commands or stale callbacks",function()
  for _,case in ipairs(groupedSkillCases) do
    for _,phase in ipairs({"requested","collecting","pending"}) do
      for _,enabled in ipairs({true,false}) do
        withSkillPrefix(enabled,function(f,hud)
          assert(hud:requestSkills(case.query))
          if phase=="collecting" then
            skillPrefixLine(f,hud,"Skill Remain Level",1); skillPrefixLine(f,hud,weaponRawRow(groupedSkillItems[1]),2)
          elseif phase=="pending" then weaponSkillResponse(f,hud,groupedSkillItems) end
          local timer=hud.skill_display.timer; local late=assert(f.timers[timer])
          f:sendCommand("skill"); eq(#f.sentCommands,2)
          eq(hud.skill_display:filterPending(),false); eq(f.timers[timer],nil)
          late(); eq(#f.skillBatches,0)
          local response=weaponSkillResponse(f,hud,groupedSkillItems,true,100)
          flushSkillPrefix(f,hud)
          if enabled then eq(#weaponOutputRows(f),#groupedSkillItems)
          else
            eq(#f.skillBatches,0)
            for index,item in ipairs(groupedSkillItems) do eq(f.skillConsole[response.row_numbers[index]],weaponRawRow(item)) end
          end
          assertWeaponSnapshot(hud,groupedSkillItems); assertWeaponQueryComplete(f,hud,response,2)
        end)
      end
    end
  end
end)

test("skill group invalid queries cannot send commands mutate history or replace an active filter",function()
  for _,enabled in ipairs({true,false}) do
    withSkillPrefix(enabled,function(f,hud)
      local callback=assert(aliasCallback(f,skillPrefixPattern))
      local prepared=0; local request=hud.skill_display.requestFilter
      hud.skill_display.requestFilter=function(self,query) prepared=prepared+1; return request(self,query) end
      for _,query in ipairs({false,42,{},"train\nquit","combat\0","utility\127",string.rep("t",129)}) do
        local ok,err=callback({"skill invalid",query}); eq(ok,nil); assert(type(err)=="string")
        eq(f.sentCommands,nil); eq(prepared,0); eq(hud.skill_display:filterPending(),false)
      end
      assert(callback("train")); eq(prepared,1)
      local timer=hud.skill_display.timer; local active=hud.collector.active
      local ok,err=callback({"skill train\rquit","train\rquit"}); eq(ok,nil); assert(type(err)=="string")
      eq(prepared,1); eq(#f.sentCommands,1); eq(hud.skill_display.timer,timer)
      eq(hud.collector.active,active); eq(hud.skill_display.filter_query,"train")
      local response=weaponSkillResponse(f,hud,groupedSkillItems)
      flushSkillPrefix(f,hud); assertGroupedSkillRows(f,groupedSkillCases[3],enabled)
      assertWeaponSnapshot(hud,groupedSkillItems); assertWeaponQueryComplete(f,hud,response)
    end)
  end
end)

test("skill group near keywords and command shaped text remain literal prefix data",function()
  local cases={{query="com",index=22},{query="util",index=23},{query="tra",index=24},
    {query="train;quit"},{query="combat.*"},{query="utility extra"}}
  for _,case in ipairs(cases) do
    for _,enabled in ipairs({true,false}) do
      withSkillPrefix(enabled,function(f,hud)
        assert(aliasCallback(f,skillPrefixPattern)({"skill "..case.query,case.query}))
        local response=weaponSkillResponse(f,hud,groupedSkillItems)
        flushSkillPrefix(f,hud)
        if case.index then
          assertGroupedSkillRows(f,{raw={case.index},sorted={case.index},category="utility"},enabled)
        else eq(#weaponOutputRows(f),0); eq(f.skillConsole[1],"No skills match: "..case.query) end
        assertWeaponSnapshot(hud,groupedSkillItems); assertWeaponQueryComplete(f,hud,response)
      end)
    end
  end
end)

local function saveSkillFilterChoice(f,hud,enabled)
  local chosen=hud:skillSettings(); chosen.skill_filter=enabled
  local saved=assert(f.optionsActionCallback("skill_settings_save",chosen))
  eq(saved.skill_filter,enabled); eq(hud:skillFilterEnabled(),enabled)
  return saved
end

test("saved skill filters OFF forwards alias arguments exactly once without local filtering",function()
  local cases={{"skill Rath","Rath"},{"sKiLl   Rath  Alterac  ","Rath  Alterac  "},
    {"SKILL ALL","ALL"},{"skill weapons","weapons"},{"skill combat","combat"},
    {"skill utility","utility"},{"skill train","train"}}
  for _,formatted in ipairs({true,false}) do
    withSkillPrefix(formatted,function(f,hud)
      saveSkillFilterChoice(f,hud,false)
      local callback=assert(aliasCallback(f,skillPrefixPattern))
      for index,case in ipairs(cases) do
        assert(callback(case)); eq(#f.sentCommands,index); eq(f.sentCommands[index],case[1])
        eq(f.skillSendOwnership[index],false); eq(hud.skills_filter_sending,nil)
        eq(hud.skill_display:filterPending(),false); eq(hud.skill_display.timer,nil)
        eq(hud.collector.active,nil); eq(#f.skillBatches,0); eq(f.commandErrors,nil)
      end
      assert(hud:requestSkills("Rath  Alterac  "))
      eq(#f.sentCommands,#cases+1); eq(f.sentCommands[#cases+1],"skill Rath  Alterac  ")
      eq(hud:mainSkillsEnabled(),formatted)
    end)
  end
end)

test("saved skill filters OFF uses native send without alias expansion and preserves Mudlet matches",function()
  withSkillPrefix(true,function(f,hud)
    saveSkillFilterChoice(f,hud,false)
    local previous={send=_G.send,expandAlias=_G.expandAlias,matches=_G.matches}
    local sent={}; local expansions=0
    local ok,err=pcall(function()
      _G.send=function(command)
        sent[#sent+1]=command; f:emit("sysDataSendRequest",nil,command); return true
      end
      _G.expandAlias=function() expansions=expansions+1; error("native skill must not expand aliases") end
      f.sendCommand=MudletAdapter.sendCommand
      _G.matches={"SkIlL    Rath  Alterac  ","Rath  Alterac  "}
      assert(aliasCallback(f,skillPrefixPattern)())
      eq(#sent,1); eq(sent[1],_G.matches[1]); eq(expansions,0)
      eq(hud.collector.active,nil); eq(hud.skill_display:filterPending(),false)
    end)
    _G.send=previous.send; _G.expandAlias=previous.expandAlias; _G.matches=previous.matches
    assert(ok,err)
  end)
end)

test("saved skill filters OFF forwards while collector busy or optional display unavailable",function()
  for _,mode in ipairs({"busy","missing","stopped"}) do
    local f=fake()
    if mode=="missing" then f.addSkillDisplayTrigger=nil end
    local hud=Main.new(f,{layout={},display={skill_filter=false}}); assert(hud:start())
    local active
    if mode=="busy" then
      assert(hud.collector:begin("stat",false)); active=hud.collector.active
      hud.skills_filter_sending=true
    elseif mode=="stopped" then hud.skill_display:shutdown() end
    local before=#(f.commandErrors or {})
    assert(aliasCallback(f,skillPrefixPattern)({"skill Rath","Rath"}))
    eq(#f.sentCommands,1); eq(f.sentCommands[1],"skill Rath"); eq(#(f.commandErrors or {}),before)
    eq(hud.collector.active,active)
    if hud.skill_display then eq(hud.skill_display:filterPending(),false) end
    hud.skills_filter_sending=nil; assert(hud:shutdown())
  end
end)

test("saved skill filters OFF still validates bounded queries before sending",function()
  withSkillPrefix(true,function(f,hud)
    saveSkillFilterChoice(f,hud,false)
    for _,query in ipairs({false,{},string.rep("R",129),"Rath\rquit","Rath\nquit","Rath"..string.char(0)}) do
      local ok,err=hud:requestSkills(query); eq(ok,nil); assert(type(err)=="string")
      eq(f.sentCommands,nil); eq(hud.skill_display:filterPending(),false)
    end
  end)
end)

test("saved skill filters OFF leaves bare skill formatting and full sidebar collection independent",function()
  for _,formatted in ipairs({true,false}) do
    for _,displayFirst in ipairs({false,true}) do
      withSkillPrefix(formatted,function(f,hud)
        saveSkillFilterChoice(f,hud,false)
        f:sendCommand("skill"); skillPrefixResponse(f,hud,displayFirst); flushSkillPrefix(f,hud)
        eq(#f.sentCommands,1); eq(f.sentCommands[1],"skill"); assertFullSkillSnapshot(hud)
        eq(#hud.view.state.skills.items,4); eq(hud.skill_display:filterPending(),false)
        eq(#f.skillBatches,formatted and 1 or 0)
        if formatted then
          for _,name in ipairs({"Sharps","Dodging","Shield Use","First Aid"}) do assert(skillPrefixText(f):find(name,1,true)) end
        else
          for row,line in ipairs(skillPrefixLines) do eq(f.skillConsole[row],line) end
        end
        eq(hud:skillFilterEnabled(),false); eq(hud:mainSkillsEnabled(),formatted)
      end)
    end
  end
end)

test("saved skill filters reenabled restore local prefix filtering and the full sidebar",function()
  for _,formatted in ipairs({true,false}) do
    withSkillPrefix(formatted,function(f,hud)
      saveSkillFilterChoice(f,hud,false); saveSkillFilterChoice(f,hud,true)
      assert(aliasCallback(f,skillPrefixPattern)({"SKILL Sh","Sh"}))
      eq(#f.sentCommands,1); eq(f.sentCommands[1],"skill"); eq(f.skillSendOwnership[1],true)
      eq(hud.skill_display.filter_query,"sh")
      skillPrefixResponse(f,hud); flushSkillPrefix(f,hud)
      assertSkillPrefixResult(f,formatted); assertFullSkillSnapshot(hud)
      eq(hud:skillFilterEnabled(),true); eq(hud:mainSkillsEnabled(),formatted)
    end)
  end
end)

test("saving skill filters OFF cancels waiting collecting and deferred display callbacks",function()
  for _,phase in ipairs({"waiting","collecting","pending"}) do
    withSkillPrefix(true,function(f,hud)
      assert(hud:requestSkills("sh"))
      if phase=="collecting" then
        skillPrefixLine(f,hud,skillPrefixLines[1],1); skillPrefixLine(f,hud,skillPrefixLines[2],2)
      elseif phase=="pending" then skillPrefixResponse(f,hud) end
      local timer=hud.skill_display.timer; local late=assert(f.timers[timer])
      saveSkillFilterChoice(f,hud,false)
      eq(hud.skill_display:filterPending(),false); eq(hud.skill_display.response,nil); eq(hud.skill_display.pending,nil)
      eq(hud.skill_display.timer,nil); eq(f.timers[timer],nil)
      late(); eq(#f.skillBatches,0); eq(#f.sentCommands,1)
      -- A fresh bare request must not inherit the canceled filter.
      f:sendCommand("skill"); skillPrefixResponse(f,hud,false,20); flushSkillPrefix(f,hud)
      assertFullSkillSnapshot(hud)
      for _,name in ipairs({"Sharps","Dodging","Shield Use","First Aid"}) do assert(skillPrefixText(f,20):find(name,1,true)) end
      late(); eq(#f.skillBatches,1); eq(#f.sentCommands,2)
    end)
  end
end)

test("invalid skill filter booleans and failed saves preserve active filters and saved settings",function()
  withSkillPrefix(true,function(f,hud)
    local previous=_G.DGHUD
    local ok,err=pcall(function()
      _G.DGHUD={user_settings={display={skill_filter=true,personal="keep"}}}
      assert(hud:requestSkills("sh"))
      local display=hud.skill_display; local timer=display.timer; local late=f.timers[timer]
      local updates=f.skillSortUpdates; local chosen=hud:skillSettings()
      for _,invalid in ipairs({"false","true",0,1,{},function() end}) do
        chosen.skill_filter=invalid
        eq(f.optionsActionCallback("skill_settings_save",chosen),nil)
        eq(f.savedDisplaySettings,nil); eq(hud:skillFilterEnabled(),true); eq(display.timer,timer)
      end
      chosen.skill_filter=false
      local save=f.saveDisplaySettings
      for _,mode in ipairs({"return","throw","false"}) do
        function f:saveDisplaySettings()
          if mode=="throw" then error("disk full") end
          if mode=="false" then return false,"disk full" end
          return nil,"disk full"
        end
        local saved,why=f.optionsActionCallback("skill_settings_save",chosen)
        eq(saved,nil); assert(why:find("disk full",1,true)); eq(hud:skillFilterEnabled(),true)
        eq(display.timer,timer); eq(f.timers[timer],late); eq(display.filter_query,"sh")
        eq(f.skillSortUpdates,updates); eq(f.savedDisplaySettings,nil)
        eq(_G.DGHUD.user_settings.display.skill_filter,true); eq(_G.DGHUD.user_settings.display.personal,"keep")
      end
      f.saveDisplaySettings=save
      skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertSkillPrefixResult(f,true)
    end)
    _G.DGHUD=previous; assert(ok,err)
  end)
end)

test("saved skill filter choice survives legacy callers other display setters reload update and cold start",function()
  withSkillPrefix(true,function(f,hud)
    local previous=_G.DGHUD; local replacement,cold
    local ok,err=pcall(function()
      _G.DGHUD={controller=hud,user_settings={display={personal="keep"}}}
      saveSkillFilterChoice(f,hud,false)
      eq(_G.DGHUD.user_settings.display.skill_filter,false); eq(_G.DGHUD.user_settings.display.personal,"keep")
      local legacy=hud:skillSettings(); legacy.skill_filter=nil; assert(hud:setSkillSettings(legacy))
      eq(hud:skillFilterEnabled(),false); eq(f.savedDisplaySettings.skill_filter,false)
      local setters={function() return hud:setDisplayTextSize("small") end,
        function() return hud:setMainConsoleAutoWrap(false) end,
        function() return hud:setMainInputAligned(true) end,
        function() return hud:setMainSkillsEnabled(false) end}
      for _,setter in ipairs(setters) do
        local _,why=setter(); eq(why,nil); eq(f.savedDisplaySettings.skill_filter,false); eq(hud:skillFilterEnabled(),false)
      end
      assert(hud:reload()); eq(hud:skillFilterEnabled(),false); eq(f.viewSkillSettings.skill_filter,false)
      hud.update_handoff=true; hud.update_preserve_view=true; assert(hud:shutdown())
      replacement=Main.new(f,Settings.resolve(require("defaults"),{display=f.savedDisplaySettings}))
      assert(replacement:start()); eq(replacement:skillFilterEnabled(),false); eq(f.viewSkillSettings.skill_filter,false)
      local coldFake=fake(); cold=Main.new(coldFake,Settings.resolve(require("defaults"),{display=f.savedDisplaySettings}))
      assert(cold:start()); eq(cold:skillFilterEnabled(),false); eq(coldFake.viewSkillSettings.skill_filter,false)
    end)
    if cold then cold:shutdown() end
    if replacement then replacement:shutdown() end
    _G.DGHUD=previous; assert(ok,err)
  end)
end)

test("native target skills while filters OFF never replace the own sidebar snapshot",function()
  for _,displayFirst in ipairs({false,true}) do
    withSkillPrefix(true,function(f,hud)
      saveSkillFilterChoice(f,hud,false)
      f:sendCommand("skill"); skillPrefixResponse(f,hud,displayFirst); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      assert(aliasCallback(f,skillPrefixPattern)({"skill Rath","Rath"}))
      eq(hud.collector.active,nil)
      local target=weaponSkillResponse(f,hud,{{"Claw",777,42}},displayFirst,20)
      flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      eq(#hud.view.state.skills.items,4); eq(#f.sentCommands,2); eq(f.sentCommands[2],"skill Rath")
      eq(hud.skill_display:filterPending(),false); eq(f.skillConsole[target.boundary_row],">")
    end)
  end
end)

test("native target skills after disabling an in flight filter preserve own sidebar and invalidate old callbacks",function()
  for _,phase in ipairs({"waiting","collecting","boundary"}) do
    withSkillPrefix(true,function(f,hud)
      f:sendCommand("skill"); skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
      assert(hud:requestSkills("sh"))
      if phase~="waiting" then
        skillPrefixLine(f,hud,"Skill Remain Level",20)
        skillPrefixLine(f,hud," Sharp Weapons       400 4",21)
        if phase=="boundary" then skillPrefixLine(f,hud,"",22); assert(hud.collector.skill_boundary) end
      end
      local retired={}
      for _,id in pairs({timeout=hud.collector.timeout,boundary=hud.collector.skill_boundary,display=hud.skill_display.timer}) do
        retired[#retired+1]={id=id,callback=assert(f.timers[id])}
      end
      saveSkillFilterChoice(f,hud,false)
      assert(aliasCallback(f,skillPrefixPattern)({"skill Rath","Rath"}))
      eq(hud.collector.active,nil); eq(hud.collector.timeout,nil); eq(hud.collector.skill_boundary,nil)
      for _,item in ipairs(retired) do eq(f.timers[item.id],nil); item.callback() end
      weaponSkillResponse(f,hud,{{"Claw",777,42}},false,30); flushSkillPrefix(f,hud)
      assertFullSkillSnapshot(hud); eq(#hud.view.state.skills.items,4)
      eq(#f.sentCommands,3); eq(f.sentCommands[3],"skill Rath")
      f:sendCommand("skill")
      local active=hud.collector.active; local timeout=hud.collector.timeout; local batches=#f.skillBatches
      for _,item in ipairs(retired) do item.callback() end
      eq(hud.collector.active,active); eq(hud.collector.timeout,timeout); assert(f.timers[timeout])
      eq(#f.skillBatches,batches); eq(#f.sentCommands,4)
      skillPrefixResponse(f,hud,false,50); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
    end)
  end
end)

test("native target skill during own startup capture drops the sequence without replacing its snapshot",function()
  withSkillPrefix(true,function(f,hud)
    saveSkillFilterChoice(f,hud,false)
    f:sendCommand("skill"); skillPrefixResponse(f,hud); flushSkillPrefix(f,hud); assertFullSkillSnapshot(hud)
    hud.collector.sequence_index=6; assert(hud.collector:begin("skill",true))
    local timeout=hud.collector.timeout; local late=assert(f.timers[timeout])
    assert(aliasCallback(f,skillPrefixPattern)({"skill Rath","Rath"}))
    eq(hud.collector.active,nil); eq(hud.collector.sequence_index,nil); eq(hud.collector.retry_startup,false)
    eq(f.timers[timeout],nil); late()
    weaponSkillResponse(f,hud,{{"Claw",777,42}},false,30); flushSkillPrefix(f,hud)
    assertFullSkillSnapshot(hud); eq(#f.sentCommands,3); eq(f.sentCommands[3],"skill Rath")
  end)
end)


test("resaving skill filters OFF while changing sort preserves an in flight bare formatter",function()
  for _,phase in ipairs({"collecting","pending"}) do
    withSkillPrefix(true,function(f,hud)
      saveSkillFilterChoice(f,hud,false)
      f:sendCommand("skill")
      if phase=="collecting" then
        skillPrefixLine(f,hud,skillPrefixLines[1],1); skillPrefixLine(f,hud,skillPrefixLines[2],2)
      else skillPrefixResponse(f,hud) end
      local display=hud.skill_display; local response=display.response; local pending=display.pending
      local timer=display.timer; local callback=assert(f.timers[timer])
      local chosen=hud:skillSettings(); chosen.main_skill_sort.primary="number"
      chosen.main_skill_sort.direction="asc"; chosen.sidebar_skill_sort.primary="name"
      local saved=assert(f.optionsActionCallback("skill_settings_save",chosen))
      eq(saved.skill_filter,false); eq(display.response,response); eq(display.pending,pending)
      eq(display.timer,timer); eq(f.timers[timer],callback); eq(#f.sentCommands,1)
      eq(display:filterPending(),false); eq(display.enabled,true)
      if phase=="collecting" then skillPrefixResponse(f,hud,false,1,">",3) end
      flushSkillPrefix(f,hud); eq(#f.skillBatches,1); assertFullSkillSnapshot(hud)
      for _,name in ipairs({"Sharps","Dodging","Shield Use","First Aid"}) do assert(skillPrefixText(f):find(name,1,true)) end
      eq(f.savedDisplaySettings.skill_filter,false); eq(hud:skillFilterEnabled(),false)
    end)
  end
end)

local function withSkillFilterSettingsView(fn)
  local previous=_G.Geyser
  local function widget(_,container)
    return {container=container,setClickCallback=function(self,callback) self.clickCallback=callback end,
      setToolTip=function() end,hide=function(self) self.visible=false end,show=function(self) self.visible=true end,
      move=function() end,resize=function() end,setStyleSheet=function() end,
      echo=function(self,value) self.text=value end}
  end
  local class={withFont=function(value) return value end,raiseCards=function() end}
  require("skill_settings_view").attach(class,{label=widget,copy=function(value) return type(value)=="table" and Settings.merge({},value) or value end,safeText=tostring})
  class.__index=class
  class.setMainSkillsEnabled=function(self,value) self.main_skills_enabled=value end
  for _,name in ipairs({"hideHelp","hideMapSettings","hideMapLibrary","hideRollerSettings","hideChatSettings",
      "hideKeybindingSettings","hideColorSettings","hideSupport","hideLatentPsionAlert","setColorMenuVisible"}) do
    class[name]=function() return true end
  end
  _G.Geyser={Container={new=function(_,_,container) return widget(nil,container) end},
    ScrollBox={new=function(_,_,container) return widget(nil,container) end}}
  local view=setmetatable({root={},settings=Settings.merge(require("defaults"),{})},class)
  local ok,err=pcall(function() view:createSkillSettings(); fn(view) end)
  _G.Geyser=previous; assert(ok,err)
end

test("Skill Settings filter toggle remains draft only until save and Cancel Reset preserve the saved choice",function()
  withSkillPrefix(true,function(f,hud)
    withSkillFilterSettingsView(function(view)
      view.options_action_callback=f.optionsActionCallback
      assert(view:showSkillSettings()); eq(view:skillSettingsValues().skill_filter,true)
      assert(view.skill_settings_filter.clickCallback()); view:renderSkillSettings()
      assert(view.skill_settings_filter.text:find("SKILL FILTERS: OFF",1,true))
      eq(view:skillSettingsValues().skill_filter,false); eq(hud:skillFilterEnabled(),true)
      eq(view.settings.display.skill_filter,true); eq(f.savedDisplaySettings,nil)
      local copy=view:skillSettingsValues(); copy.skill_filter=true; eq(view:skillSettingsValues().skill_filter,false)
      view.skill_settings_cancel.clickCallback(); assert(view:showSkillSettings())
      eq(view:skillSettingsValues().skill_filter,true)
      view.skill_settings_filter.clickCallback(); local saved=assert(view.skill_settings_save.clickCallback())
      eq(saved.skill_filter,false); eq(view.skill_settings_visible,false); eq(hud:skillFilterEnabled(),false)
      eq(view.settings.display.skill_filter,false); eq(view.main_skills_enabled,true)
      assert(view:showSkillSettings()); eq(view:skillSettingsValues().skill_filter,false)
      view.skill_settings_reset.clickCallback(); eq(view:skillSettingsValues().skill_filter,true)
      eq(hud:skillFilterEnabled(),false); eq(f.savedDisplaySettings.skill_filter,false)
      view.skill_settings_cancel.clickCallback(); assert(view:showSkillSettings())
      eq(view:skillSettingsValues().skill_filter,false)
      view.skill_settings_reset.clickCallback(); assert(view.skill_settings_save.clickCallback())
      eq(hud:skillFilterEnabled(),true); eq(view.settings.display.skill_filter,true)
    end)
  end)
end)

-- Wealth reports are observed native output. The fake only records replacement
-- plans; test_wealth_adapter.lua exercises the actual console mutations.
local function flushWealthRuntime(f)
  for _=1,20 do
    local chosen
    for id in pairs(f.timers) do if f.timer_delays[id]==0 then chosen=id; break end end
    if not chosen then return end
    local callback=f.timers[chosen]; f.timers[chosen]=nil; callback()
  end
  error("unbounded deferred runtime timers")
end
local function runtimeWealthLines(f,first)
  local trigger=assert(f.triggers[f.wealthTrigger],"missing wealth trigger")
  first=first or 20
  trigger("Synthetic Low has 0 silver",first)
  trigger("Synthetic High has 1200 silver",first+1)
  trigger("Done.",first+2)
end
local function startWealthRuntime()
  local f=fake(); local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}})
  assert(hud:start()); assert(hud.wealth_display and hud.wealth_display.started)
  return f,hud
end
local function wealthLateCallback(f,hud,phase)
  f:emit("sysDataSendRequest","sysDataSendRequest","breakd wealth")
  if phase=="collecting" then f.triggers[f.wealthTrigger]("Synthetic has 1 silver",20)
  elseif phase=="pending" then runtimeWealthLines(f) end
  return assert(f.timers[assert(hud.wealth_display.timer)])
end

test("wealth runtime startup is passive and observes each exact outgoing command once",function()
  local f,hud=startWealthRuntime()
  eq(f.sentCommands,nil); eq(f.wealthBatches,nil); eq(hud.wealth_display.response,nil)
  local observed,calls,rollerCommand=nil,0,nil
  local outgoing=hud.wealth_display.onOutgoing
  hud.wealth_display.onOutgoing=function(self,command) calls=calls+1; observed=command; return outgoing(self,command) end
  hud.roller.onOutgoing=function(_,command) rollerCommand=command end
  local command=" \tBrEaKd \t WeAlTh\t "
  f:emit("sysDataSendRequest","sysDataSendRequest",command)
  eq(calls,1); eq(observed,command); eq(rollerCommand,command); eq(f.sentCommands,nil)
  runtimeWealthLines(f); eq(f.wealthBatches,nil); flushWealthRuntime(f)
  eq(#f.wealthBatches,1); eq(#f.wealthBatches[1],3)
  assert(f.wealthBatches[1][1].display_text:match("^Name%s%s+Silver$"))
  assert(f.wealthBatches[1][2].display_text:match("^Synthetic High%s+1,200$"))
  assert(f.wealthBatches[1][3].display_text:match("^Synthetic Low%s+0$"))
  eq(f.sentCommands,nil)
  for _,alias in pairs(f.aliases) do
    assert(not (alias.pattern or ""):lower():find("wealth",1,true),"wealth must not add an alias")
  end
  hud:shutdown(); eq(next(f.timers),nil)
end)

test("wealth runtime never arms from unsolicited rows and never changes other command sends",function()
  local f,hud=startWealthRuntime(); runtimeWealthLines(f); flushWealthRuntime(f)
  eq(f.wealthBatches,nil); eq(hud.wealth_display.response,nil)
  for _,command in ipairs({"look","skill","info","breakd wealth;look","breakdown wealth extra","say breakd wealth"}) do
    f:emit("sysDataSendRequest","sysDataSendRequest",command); runtimeWealthLines(f); flushWealthRuntime(f)
    eq(f.wealthBatches,nil); eq(hud.wealth_display.response,nil); eq(f.sentCommands,nil)
  end
  local send=f.sendCommand
  function f:sendCommand(command)
    send(self,command); self:emit("sysDataSendRequest","sysDataSendRequest",command); return true
  end
  for _,command in ipairs({"look","skill","info","inventory"}) do f:sendCommand(command) end
  eq(table.concat(f.sentCommands,"|"),"look|skill|info|inventory")
  eq(f.wealthBatches,nil); hud:shutdown()
end)

test("wealth runtime normal character startup keeps its existing inventory command",function()
  local f=fake(); f.character_active=true
  local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false},update={auto_apply=false}})
  assert(hud:start()); eq(#f.sentCommands,1); eq(f.sentCommands[1],"inventory")
  assert(hud.wealth_display and hud.wealth_display.started)
  eq(hud.wealth_display.response,nil); eq(f.wealthBatches,nil); hud:shutdown()
end)

test("wealth runtime outgoing interrupt invalidates pending output without duplicate sends",function()
  local f,hud=startWealthRuntime(); local late=wealthLateCallback(f,hud,"pending")
  f:emit("sysDataSendRequest","sysDataSendRequest","look"); late(); flushWealthRuntime(f)
  eq(f.wealthBatches,nil); eq(hud.wealth_display.pending,nil); eq(hud.wealth_display.timer,nil); eq(f.sentCommands,nil)
  f:emit("sysDataSendRequest","sysDataSendRequest","breakdown wealth"); runtimeWealthLines(f,40)
  flushWealthRuntime(f); eq(#f.wealthBatches,1); eq(f.wealthBatches[1][1].line_number,40)
  hud:shutdown()
end)

test("wealth runtime disconnect character exit and entry cancel every capture generation",function()
  for _,phase in ipairs({"waiting","collecting","pending"}) do
    for _,boundary in ipairs({"disconnect","exit","entry"}) do
      local f,hud=startWealthRuntime(); local display=hud.wealth_display
      local late=wealthLateCallback(f,hud,phase)
      if boundary=="disconnect" then f:emit("sysDisconnectionEvent")
      elseif boundary=="exit" then hud:onCharacterExit("menu")
      else hud:onCharacterEntry("Synthetic") end
      late(); flushWealthRuntime(f)
      eq(f.wealthBatches,nil); eq(display.response,nil); eq(display.pending,nil); eq(display.timer,nil)
      hud:shutdown()
    end
  end
end)

test("wealth runtime shutdown reload and update handoff retire callbacks and owned handlers",function()
  for _,operation in ipairs({"shutdown","reload","update"}) do
    local f,hud=startWealthRuntime(); local personal=f:addEvent("personal-wealth-test",function() end)
    local display=hud.wealth_display; local trigger=display.trigger
    local late=wealthLateCallback(f,hud,"pending")
    if operation=="reload" then assert(hud:reload())
    else if operation=="update" then hud.update_handoff=true; hud.update_preserve_view=true end; assert(hud:shutdown()) end
    late(); flushWealthRuntime(f)
    eq(f.wealthBatches,nil); eq(display.started,false); eq(display.pending,nil); eq(display.timer,nil)
    eq(f.triggers[trigger],nil); assert(f.events[personal])
    if operation=="reload" then
      assert(hud.wealth_display and hud.wealth_display~=display); eq(hud.wealth_display.started,true)
      f:emit("sysDataSendRequest","sysDataSendRequest","breakd wealth"); runtimeWealthLines(f,40)
      flushWealthRuntime(f); eq(#f.wealthBatches,1); hud:shutdown()
    else eq(hud.wealth_display,nil) end
    eq(next(f.timers),nil)
  end
end)

test("wealth runtime missing hooks and trigger failure retain a working raw-output HUD",function()
  for _,mode in ipairs({"missing-trigger","missing-replace","trigger-failure"}) do
    local f=fake()
    if mode=="missing-trigger" then f.addWealthDisplayTrigger=nil
    elseif mode=="missing-replace" then f.replaceWealthOutput=nil
    else f.failWealthTrigger=true end
    local hud=Main.new(f,{layout={},chat={enabled=false},mapper={enabled=false}})
    assert(hud:start()); eq(hud.wealth_display,nil); eq(f.sentCommands,nil)
    f:emit("sysDataSendRequest","sysDataSendRequest","breakd wealth"); flushWealthRuntime(f)
    eq(f.wealthBatches,nil); assert(hud.started); hud:shutdown()
    eq(next(f.events),nil); eq(next(f.triggers),nil); eq(next(f.timers),nil)
  end
end)

test("Skill Settings failed save keeps filter draft open without changing runtime or applied view",function()
  withSkillPrefix(true,function(f,hud)
    withSkillFilterSettingsView(function(view)
      view.options_action_callback=f.optionsActionCallback
      assert(view:showSkillSettings()); view.skill_settings_filter.clickCallback()
      f.failDisplaySettingsSave="disk full"
      local saved,err=view.skill_settings_save.clickCallback()
      eq(saved,nil); assert(err:find("disk full",1,true)); eq(view.skill_settings_visible,true)
      eq(view:skillSettingsValues().skill_filter,false); eq(view.settings.display.skill_filter,true)
      eq(hud:skillFilterEnabled(),true); eq(f.savedDisplaySettings,nil)
      eq(view.skill_settings_saving,false); eq(view.skill_settings_pending_snapshot,nil)
      f.failDisplaySettingsSave=nil; assert(view.skill_settings_save.clickCallback())
      eq(hud:skillFilterEnabled(),false); eq(view.settings.display.skill_filter,false)
    end)
  end)
end)


test("developer walker leaves a known edge intact when GMCP reports a different room",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.route={rooms={175,176},commands={"n"}}
  local hud=Main.new(f,{layout={},developer_build=5})
  assert(hud:start())
  eq(hud.special_transition,nil)
  assert(hud.map:ensureRoom({id=176,area_key="1",exits={}}, {x=0,y=1,z=0},"1"))
  assert(hud.map:connect(175,176,"n",false))
  assert(hud:walkTo(176))
  f.callbacks["sysDataSendRequest"](nil,"n")
  f.gmcp=gmcpRoom(999)
  f.callbacks["gmcp.Room.Info"]()
  eq(hud.walker:active(),false)
  eq(hud.last_mapper_error,"Walk stopped: unexpected room 999 (destination 176)")
  eq(hud.walker.last_interruption.destination,176)
  eq(#hud.map.links,1)
  eq(hud.map.links[1].to,176)
  assert(hud:shutdown())
end)

test("developer walker waits for the previous movement acknowledgment after Stop",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.route={rooms={175,176},commands={"n"}}
  local hud=Main.new(f,{layout={},developer_build=5})
  assert(hud:start())
  assert(hud.map:ensureRoom({id=176,area_key="1",exits={}}, {x=0,y=1,z=0},"1"))
  assert(hud:walkTo(176))
  f.callbacks["sysDataSendRequest"](nil,"n")
  assert(hud.walker:stop("requested"))
  local started,err=hud:walkTo(176)
  eq(started,nil)
  eq(err,"Wait for the current move to finish before starting another walk.")
  eq(#f.sentCommands,1)
  f.gmcp=gmcpRoom(176)
  f.callbacks["gmcp.Room.Info"]()
  eq(hud.automapper:currentRoom(),176)
  eq(hud.automapper.pending,nil)
  eq(#f.sentCommands,1)
  assert(hud:shutdown())
end)

-- Replay a cast during the same step as a GMCP room update, or just after it.
local function spellWalk()
  local f=fake(); f.gmcp=gmcpRoom(175)
  f.route={rooms={175,176,177},commands={"s","sw"}}
  local hud=Main.new(f,{layout={},world_map=true})
  assert(hud:start())
  for i,id in ipairs({176,177}) do
    assert(hud.map:ensureRoom({id=id,area_key="1",exits={}}, {x=1-i,y=-i,z=0},"1"))
    assert(hud.map:connect(id-1,id,f.route.commands[i],false))
  end
  local function send(cmd) f.callbacks.sysDataSendRequest(nil,cmd) end
  local function enter(id) f.gmcp=gmcpRoom(id); f.callbacks["gmcp.Room.Info"]() end
  local function line(text) for _,fn in pairs(f.triggers) do fn(text) end end
  local function fire(id)
    id=id or assert(hud.walker.timer).id
    local fn=assert(f.timers[id]); f.timers[id]=nil; fn()
  end
  assert(hud:walkTo(177)); eq(f.sentCommands[1],"s"); send("s")
  return hud,f,send,enter,line,fire
end

local walkSlip="As you attempt to move, you slip and lose your balance!"
local walkDown="    You stumble and fall down!"

test("Spiraling Tunnel slip stands once, waits for the game and finishes the original route",function()
  local hud,f,send,enter,line,fire=spellWalk()
  local expired=assert(f.timers[hud.walker.timer.id])
  line(walkSlip)
  eq(hud.walker.recovering,"slipping"); eq(hud.automapper.pending,nil)
  line(walkDown); line(walkDown); expired()
  eq(#f.sentCommands,1); eq(hud.walker.destination,177); eq(hud.walker.index,1)
  eq(hud.posture:status().sitting,true)
  fire(); eq(f.sentCommands[2],"stand"); send("stand")
  local stale=assert(f.timers[hud.walker.timer.id])
  eq(hud.automapper.pending,nil); eq(hud.walker.expected,nil)
  line('Rae says, "You stand up."'); line(">"); line(walkDown)
  eq(hud.walker.recovering,"standing"); eq(#f.sentCommands,2)
  line("You stand up."); line("You stand up."); stale()
  eq(hud.posture:status().standing,true); eq(hud.posture:status().sitting,false)
  fire(); eq(f.sentCommands[3],"s"); send("s")
  line("You notice something from the corner of your eye, and as you turn to see what it is... your feet try to slip out from under you!")
  enter(176); fire(); eq(f.sentCommands[4],"sw"); send("sw"); enter(177)
  eq(hud.last_mapper_status,"Arrived at 177"); eq(#f.sentCommands,4)
  eq(hud.walker.recovering,nil); eq(hud.walker.fall_attempts,nil)
  assert(hud:shutdown())
end)

test("Fall recovery honors delays before standing and before moving, even across a late standing reply",function()
  local hud,f,send,enter,line,fire=spellWalk()
  line(walkSlip); line("[2 sec. delay]"); line(walkDown)
  eq(hud.walker.waiting_roundtime,true)
  for i=1,2 do fire(hud.roundtime_timer); eq(#f.sentCommands,1) end
  fire(); eq(f.sentCommands[2],"stand"); send("stand")
  local deadline=hud.walker.timer
  line("[2 sec. delay]"); fire(hud.roundtime_timer)
  eq(hud.walker.timer,deadline); eq(hud.walker.recovering,"standing")
  line("You are already standing."); eq(hud.walker.waiting_roundtime,true)
  fire(hud.roundtime_timer); eq(#f.sentCommands,2)
  fire(); eq(f.sentCommands[3],"s")
  assert(hud:shutdown())
end)

test("A real drop or changed room cancels the slip retry, including stale timers",function()
  for _,reason in ipairs({"drop","room","stale gmcp","manual","stop","dead","unconscious","stand timeout","slip timeout"}) do
    local hud,f,send,enter,line,fire=spellWalk()
    line(walkSlip)
    if reason~="slip timeout" then line(walkDown) end
    local stale=assert(f.timers[hud.walker.timer.id])
    if reason=="drop" then line("You fall..."); enter(177); line("You bounce and continue to fall...")
    elseif reason=="room" then enter(176)
    elseif reason=="stale gmcp" then f.gmcp=gmcpRoom(176); fire()
    elseif reason=="manual" then send("nw")
    elseif reason=="stop" then hud.walker:stop("walkstop")
    elseif reason=="dead" then line("You are dead!")
    elseif reason=="unconscious" then line("You pass out!")
    elseif reason=="stand timeout" then fire(); send("stand"); fire(); line("You stand up.")
    else fire() end
    stale()
    assert(not hud.walker:active(),reason)
    eq(#f.sentCommands,reason=="stand timeout" and 2 or 1)
    assert(hud:shutdown())
  end
end)

test("Only an owned, unambiguous step authorizes a stand",function()
  for _,ambiguous in ipairs({true,false}) do
    local hud,f,send,enter,line,fire=spellWalk()
    if ambiguous then assert(hud.automapper:onOutgoing("n")) else hud.automapper:onWrongDirection() end
    line(walkSlip); line(walkDown); line("You stand up.")
    assert(not hud.walker:active()); eq(#f.sentCommands,1)
    assert(hud:shutdown())
  end
end)

test("Standing requirement retries are bounded per step, then reset on arrival",function()
  for _,advance in ipairs({true,false}) do
    local hud,f,send,enter,line,fire=spellWalk()
    for i=1,3 do
      line("You must stand up first!"); fire(); eq(f.sentCommands[2*i],"stand"); send("stand")
      line("You stand up."); fire(); eq(f.sentCommands[2*i+1],"s"); send("s")
    end
    if advance then
      enter(176); fire(); send("sw"); line(walkDown); fire()
      eq(f.sentCommands[9],"stand"); eq(hud.walker.fall_attempts,1)
    else
      line(walkSlip); line(walkDown)
      eq(#f.sentCommands,7); assert(not hud.walker:active()); eq(hud.walker.last_interruption.destination,177)
    end
    assert(hud:shutdown())
  end
end)

test("Autowalk preserves the in-flight step when a numbered vigor cast precedes its room",function()
  local hud,f,send,enter,line,fire=spellWalk()
  local pending,deadline=hud.automapper.pending,hud.walker.timeout
  send("invoke 2 at Tester")
  eq(hud.walker.expected,176); eq(hud.walker.timeout,deadline)
  eq(hud.automapper.pending,pending); eq(hud.automapper.discarded_moves,nil)
  enter(176); eq(hud.walker.destination,177); eq(hud.automapper.pending,nil)
  line("Your eyes begin to glow with a silvery light.")
  line("Weaving those runes cost you 3 FPs.")
  line("[5 sec. delay]")
  eq(hud.walker.timer,nil); eq(hud.walker.waiting_roundtime,true)
  for remaining=4,0,-1 do
    fire(hud.roundtime_timer)
    eq(hud.walker.roundtime,remaining); eq(#f.sentCommands,1)
  end
  fire(); eq(f.sentCommands[2],"sw"); send("sw"); enter(177)
  eq(hud.last_mapper_status,"Arrived at 177"); eq(#f.sentCommands,2)
  assert(hud:shutdown())
end)

test("Autowalk holds the next step for late spell output and ignores a stale timer",function()
  local hud,f,send,enter,line,fire=spellWalk()
  enter(176); send("  INVOKE   vigor at Tester  ")
  fire() -- normal 200 ms settle passes before the server replies
  eq(#f.sentCommands,1)
  local late=assert(f.timers[hud.walker.timer.id])
  hud:onRoundtime(4,"gmcp"); line("[4 sec. delay]")
  eq(hud.walker.roundtime,4); eq(hud.walker.timer,nil)
  late(); eq(#f.sentCommands,1)
  send("cast armor"); line("[3 sec. delay]"); eq(hud.walker.roundtime,7)
  hud:onRoundtime(0,"delay"); fire()
  eq(table.concat(f.sentCommands,","),"s,sw"); send("sw"); enter(177)
  eq(hud.last_mapper_status,"Arrived at 177"); assert(hud:shutdown())
end)

test("A spell delay before Room.Info cannot acknowledge a move or start a duplicate",function()
  local hud,f,send,enter,line,fire=spellWalk()
  send("invo vigor at me"); line("[4 sec. delay]")
  local timeout=assert(hud.walker.timeout); eq(hud.walker.expected,176)
  hud:onRoundtime(0,"delay"); eq(hud.walker.timeout,timeout); eq(#f.sentCommands,1)
  enter(176); fire(); eq(f.sentCommands[2],"sw"); send("sw"); enter(177)
  eq(hud.last_mapper_status,"Arrived at 177"); assert(hud:shutdown())
end)

test("A failed cast without a delay resumes once and walkstop still cancels during spell delay",function()
  local hud,f,send,enter,line,fire=spellWalk()
  enter(176); send("vig"); fire(); eq(#f.sentCommands,1)
  line("You fail to invoke the spell."); fire(); eq(#f.sentCommands,2)
  eq(f.sentCommands[2],"sw"); send("sw"); enter(177); assert(hud:shutdown())

  hud,f,send,enter,line,fire=spellWalk()
  enter(176); send("invok 2 at me"); fire()
  local late=assert(f.timers[hud.walker.timer.id])
  line("[5 sec. delay]"); assert(aliasCallback(f,"^walkstop$"))()
  hud:onRoundtime(0,"delay"); late()
  eq(hud.walker:active(),false); eq(hud.walker.timer,nil); eq(#f.sentCommands,1)
  assert(hud:shutdown())
end)

test("Spells do not waive manual movement, chained commands, disconnection or unexpected rooms",function()
  for _,action in ipairs({"north","invoke vigor at me;east","cast fire\nw","castaway","quit","disconnect","off route"}) do
    local hud,f,send,enter,line=spellWalk()
    enter(176); send("invoke 2 at me"); line("[4 sec. delay]")
    assert(hud.walker:active())
    if action=="disconnect" then f.callbacks.sysDisconnectionEvent()
    elseif action=="off route" then enter(198)
    else send(action) end
    hud:onRoundtime(0,"delay")
    eq(hud.walker:active(),false); eq(hud.walker.timer,nil); eq(#f.sentCommands,1)
    assert(hud:shutdown())
  end
end)

test("developer walking survives read-only status commands while a move is awaiting confirmation",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.route={rooms={175,176},commands={"n"}}
  local hud=Main.new(f,{layout={},developer_build=9})
  assert(hud:start())
  assert(hud.map:ensureRoom({id=176,area_key="1",exits={}}, {x=0,y=1,z=0},"1"))
  assert(hud.map:connect(175,176,"n",false))
  assert(hud:walkTo(176))
  f.callbacks["sysDataSendRequest"](nil,"n")
  for _,command in ipairs({"look","TIME","delay","info magic","who","who all","  WHO   ALL  "}) do
    f.callbacks["sysDataSendRequest"](nil,command)
    assert(hud.walker:active(),command)
    eq(hud.walker.expected,176)
    assert(hud.automapper.pending,command)
  end
  f.gmcp=gmcpRoom(176)
  f.callbacks["gmcp.Room.Info"]()
  eq(hud.walker:active(),false)
  eq(hud.last_mapper_status,"Arrived at 176")
  assert(hud:shutdown())
end)

test("developer walking retires the rejected mapping intent before a bounded movement-limit retry",function()
  local f=fake(); f.gmcp=gmcpRoom(175); f.route={rooms={175,176},commands={"n"}}
  local hud=Main.new(f,{layout={},developer_build=9})
  assert(hud:start())
  assert(hud.map:ensureRoom({id=176,area_key="1",exits={}}, {x=0,y=1,z=0},"1"))
  assert(hud.map:connect(175,176,"n",false))
  assert(hud:walkTo(176))
  f.callbacks["sysDataSendRequest"](nil,"n")
  for _,fn in pairs(f.triggers) do fn("You cannot move more than 5 UDs per turn!") end
  eq(hud.automapper.pending,nil)
  eq(hud.walker.expected,nil)
  eq(hud.walker:active(),true)
  eq(#f.sentCommands,1)
  local timer=assert(hud.walker.timer).id
  eq(f.timer_delays[timer],2)
  f.timers[timer]()
  eq(#f.sentCommands,2)
  f.callbacks["sysDataSendRequest"](nil,"n")
  eq(hud.automapper.pending.from,175)
  eq(#hud.automapper.queue,0)
  f.gmcp=gmcpRoom(176)
  f.callbacks["gmcp.Room.Info"]()
  eq(hud.walker:active(),false)
  eq(hud.last_mapper_status,"Arrived at 176")
  eq(hud.automapper.pending,nil)
  eq(#hud.map.links,2)
  assert(hud:shutdown())
end)

test("A fast approach interrupted by focus still searches and crosses the overgrown path",function()
  local f=fake(); f.gmcp=gmcpRoom(2667)
  local hud=Main.new(f,{layout={},world_map=true})
  assert(hud:start())
  local now=100
  hud.automapper.clock=function() return now end
  local function send(cmd) f:emit("sysDataSendRequest","sysDataSendRequest",cmd) end
  local function enter(id)
    f.gmcp=gmcpRoom(id)
    f:emit("gmcp.Room.Info")
    eq(hud.automapper:currentRoom(),id)
  end
  local function input(line) for _,fn in pairs(f.triggers) do fn(line) end end
  local function fire()
    local id=assert(hud.walker.timer).id
    local fn=assert(f.timers[id]); f.timers[id]=nil; fn()
  end
  -- A non-move arrived before the first room update, followed by rapid
  -- pairs of moves and the final NE, N into Dense Underbrush.
  send("nw"); send("focus on"); enter(2668)
  now=101; send("ne"); send("e"); enter(2672); enter(2671)
  send("l s"); send("snw")
  now=104; send("nw"); send("n"); enter(2674); enter(2675)
  now=105; send("nw"); send("ne"); enter(2676); enter(2677)
  now=106; send("go path"); enter(8452)
  now=107; send("ne"); send("n"); enter(8453); enter(8454)
  assert(hud.map:ensureRoom({id=8455,area_key="1",exits={}}, {x=0,y=40,z=0},"1"))
  hud.map.special[#hud.map.special+1]={from=8454,to=8455,command="go overgrown"}
  f.route={rooms={8454,8455},commands={"go overgrown"}}
  function f:sendCommand(cmd)
    self.sentCommands=self.sentCommands or {}
    table.insert(self.sentCommands,cmd)
    send(cmd)
    return true
  end
  assert(hud:walkTo(8455))
  eq(f.sentCommands[1],"go overgrown")
  input("I don't see what you are referring to.")
  eq(hud.walker.destination,8455)
  fire(); eq(f.sentCommands[2],"search room for overgrown")
  input("You search the area thoroughly."); input("")
  input("  You find an overgrown path."); input("[5 sec. delay]")
  eq(#f.sentCommands,2); assert(f.timer_delays[hud.walker.timer.id]>=5)
  now=113; hud:onRoundtime(0,"delay"); fire()
  eq(f.sentCommands[3],"go overgrown")
  enter(8455)
  eq(hud.last_mapper_status,"Arrived at 8455"); eq(#f.sentCommands,3)
  eq(hud.automapper.pending,nil); assert(hud:shutdown())
end)

test("New South Lake autowalk swims three consecutive southwest exits on the first attempt and walks out of the shallows",function()
  local f=fake()
  f.gmcp=gmcpRoom(1050)
  f.route={rooms={1050,1083,1093,1089,1096,1111},commands={"go lake","sw","southwest","sw","sw"}}
  local hud=Main.new(f,{layout={},world_map=true})
  assert(hud:start())
  local notes,calls={},{}
  hud.map.api={
    getRoomUserData=function(id,key) return notes[id..key] end,
    setRoomUserData=function(id,key,value) notes[id..key]=value; return true end,
  }
  for i,id in ipairs({1083,1093,1089,1096,1111}) do
    assert(hud.map:ensureRoom({id=id,area_key="1",exits={}}, {x=-i,y=-i,z=0},"1"))
    notes[id.."dghud.room_name"]=id==1111 and "Open plains" or "New South Lake"
    notes[id.."dghud.environment"]="Freshwater"
    if i>1 then assert(hud.map:connect(f.route.rooms[i],id,"sw",false)) end
  end
  hud.map.special[1]={from=1050,to=1083,command="go lake"}
  function f:sendCommand(cmd)
    calls[#calls+1]=cmd
    self:emit("sysDataSendRequest","sysDataSendRequest",cmd)
    return true
  end
  assert(hud:walkTo(1111))
  for i,step in ipairs({"go lake","swim sw","swim sw","swim sw","sw"}) do
    if i>1 then
      local id=assert(hud.walker.timer).id
      local fn=assert(f.timers[id]); f.timers[id]=nil; fn()
    end
    eq(#calls,i);eq(calls[i],step)
    local id=f.route.rooms[i+1]
    f.gmcp=gmcpRoom(id);f.gmcp.Room.Info.name=notes[id.."dghud.room_name"]
    f:emit("gmcp.Room.Info")
    if i>=2 and i<=4 then
      local delay=i==4 and 2 or 6
      hud:onRoundtime(delay,"text");eq(hud.walker.timer,nil);eq(#calls,i)
      hud:onRoundtime(0,"delay")
    end
  end
  eq(hud.last_mapper_status,"Arrived at 1111")
  eq(hud.walker:active(),false);assert(hud:shutdown())
end)

test("New South Lake autowalk swims after the deep-water reply, learns only on arrival and continues after delay",function()
  local f=fake(); f.gmcp=gmcpRoom(175)
  f.route={rooms={175,176,177,1219},commands={"go lake","sw","w"}}
  local hud=Main.new(f,{layout={},world_map=true})
  assert(hud:start())
  local notes={}
  hud.map.api={
    getRoomUserData=function(id,key) return notes[id..key] end,
    setRoomUserData=function(id,key,value) notes[id..key]=value; return true end,
  }
  for i,id in ipairs({176,177,1219}) do
    assert(hud.map:ensureRoom({id=id,area_key="1",exits={}}, {x=-i,y=-1,z=0},"1"))
  end
  hud.map.special[1]={from=175,to=176,command="go lake"}
  assert(hud.map:connect(176,177,"sw",false)); assert(hud.map:connect(177,1219,"w",false))
  function f:sendCommand(cmd)
    self.sentCommands=self.sentCommands or {}
    table.insert(self.sentCommands,cmd)
    self:emit("sysDataSendRequest","sysDataSendRequest",cmd)
    return true
  end
  local function input(line) for _,fn in pairs(f.triggers) do fn(line) end end
  local function enter(id) f.gmcp=gmcpRoom(id); f:emit("gmcp.Room.Info") end
  local function fire()
    local id=assert(hud.walker.timer).id
    local fn=assert(f.timers[id]); f.timers[id]=nil; fn()
  end
  local prompt="You are in deep water!  Use the swimming command to move around!"
  assert(hud:walkTo(1219)); eq(f.sentCommands[1],"go lake")
  enter(176); fire(); eq(f.sentCommands[2],"sw")
  input(prompt); input(">")
  eq(hud.automapper.pending,nil); eq(hud.walker.expected,nil); eq(hud.walker.destination,1219)
  fire(); eq(f.sentCommands[3],"swim sw"); eq(hud.automapper.pending.command,"swim sw")
  eq(#hud.automapper.queue,0); eq(notes["176dghud.swim.sw"],nil)
  input("You are swimming quite uncomfortably!"); enter(177); input("[6 sec. delay]")
  eq(notes["176dghud.swim.sw"],"177"); eq(hud.walker.roundtime,6)
  eq(hud.walker.timer,nil); eq(#f.sentCommands,3)
  hud:onRoundtime(0,"delay"); fire(); eq(f.sentCommands[4],"w"); enter(1219)
  eq(hud.last_mapper_status,"Arrived at 1219"); eq(hud.walker:active(),false)
  enter(176); f.route={rooms={176,177},commands={"sw"}}
  assert(hud:walkTo(177)); eq(f.sentCommands[5],"swim sw"); enter(177)
  f:emit("sysDataSendRequest","sysDataSendRequest","sw"); input(prompt)
  eq(hud.automapper.pending,nil); eq(#f.sentCommands,5); eq(hud.walker:active(),false)
  assert(hud:shutdown())
end)

-- The Thicket and Brambles are two independent hidden crossings on the
-- same walk. Replay only the relevant stretch of the route.
local function thicketWalk(mode,from,to)
  from,to=from or 2678,to or 2680
  local f=fake()
  f.gmcp=gmcpRoom(from)
  local h=Main.new(f,{layout={},world_map=true})
  assert(h:start())
  local m,w=h.automapper,h.walker
  local now=100
  m.clock=function() return now end
  local sent={}
  local function outgoing(cmd) f:emit("sysDataSendRequest","sysDataSendRequest",cmd) end
  function f:sendCommand(cmd)
    sent[#sent+1]=cmd
    if mode~="missing event" then outgoing(cmd) end
    return true
  end
  local function input(line) for _,fn in pairs(f.triggers) do fn(line) end end
  local function enter(id) f.gmcp=gmcpRoom(id);f:emit("gmcp.Room.Info") end
  local function fire(seconds)
    local id=assert(w.timer,"no walker timer").id
    assert(f.timer_delays[id]>=(seconds or 0))
    local fn=assert(f.timers[id]);f.timers[id]=nil
    now=now+f.timer_delays[id];fn()
  end
  local route={rooms={from,to,2679,10738,10739},commands={"go path","se","go trail","n"}}
  for i,id in ipairs(route.rooms) do
    if i>1 then assert(h.map:ensureRoom({id=id,area_key="1",exits={}}, {x=0,y=i,z=0},"1")) end
  end
  h.map.special[1]={from=from,to=to,command="go path"}
  h.map.special[2]={from=2679,to=10738,command="go trail"}
  assert(h.map:connect(to,2679,"se",false));assert(h.map:connect(10738,10739,"n",false))
  if mode=="discarded" or mode=="waiting" then
    outgoing("n");outgoing("focus on")
    if mode=="discarded" then input("You cannot go that way.") end
    assert(m.ignore_sends_until and not m.pending)
  end
  assert(h:walkTo(10739,route))
  eq(sent[1],"go path")
  return h,f,sent,input,enter,fire,outgoing,function(n) now=now+n end
end

for _,mode in ipairs({"normal","discarded","missing event"}) do
  test("autowalk searches Thicket path then Brambles trail on one trip, "..mode,function()
    local h,f,sent,input,enter,fire=thicketWalk(mode)
    local function crossing(noun,description,destination,attempts)
      local n=#sent
      input("I don't see what you are referring to.")
      eq(h.walker.destination,10739);eq(#sent,n)
      for i=1,attempts do
        fire(i==1 and 0 or 5)
        eq(sent[n+i],"search room for "..noun)
        eq(h.last_mapper_status,"Searching for "..noun.." ("..i.."/5)")
        input("You search the area thoroughly.");input("")
        input(i==attempts and "  You find "..description.."." or "You find nothing of interest.")
        input("[5 sec. delay]");h:onRoundtime(0,"delay")
        eq(#sent,n+i)
      end
      fire(5);eq(sent[#sent],"go "..noun);enter(destination)
    end
    crossing("path","a path",2680,5)
    fire();eq(sent[#sent],"se");enter(2679)
    fire();eq(sent[#sent],"go trail")
    crossing("trail","a slightly hidden trail",10738,5)
    fire();eq(sent[#sent],"n");enter(10739)
    eq(#sent,16);eq(h.last_mapper_status,"Arrived at 10739")
    assert(h:shutdown())
  end)
end

test("a learned hidden passage still stops at five misses with no outgoing event",function()
  local h,f,sent,input,enter,fire=thicketWalk("missing event",500,501)
  h.map.api=h.map.api or {}
  function h.map.api.getRoomUserData(id,key)
    if id==500 and key=="dghud.search.go path" then return "501" end
  end
  input("I don't see what you are referring to.")
  for i=1,5 do
    fire(i==1 and 0 or 5)
    eq(sent[i+1],"search room for path")
    input("You search the area thoroughly.");input("You find nothing.")
    input("[5 sec. delay]");h:onRoundtime(0,"delay")
  end
  eq(h.walker:active(),false);eq(#sent,6);eq(h.walker.last_interruption.requirement,"search")
  assert(h:shutdown())
end)

test("untracked passage fallback needs an unchanged hidden edge and current room",function()
  for _,mode in ipairs({"other origin","other endpoint","other room","stale","waiting","manual","quoted","unrelated","queue","late queue","removed"}) do
    local h,f,sent,input,enter,fire,outgoing,advance=thicketWalk(
      mode=="waiting" and "waiting" or mode=="queue" and "normal" or "missing event",
      mode=="other origin" and 500 or 2678,mode=="other endpoint" and 501 or 2680)
    local msg="I don't see what you are referring to."
    if mode=="other room" then f.gmcp=gmcpRoom(500)
    elseif mode=="stale" then advance(15)
    elseif mode=="manual" then outgoing("go gate")
    elseif mode=="quoted" then msg='Friend says, "'..msg..'"'
    elseif mode=="unrelated" then msg="There is no gate here."
    elseif mode=="queue" then h.automapper:onOutgoing("go gate")
    elseif mode=="late queue" then outgoing("go path");h.automapper:onOutgoing("go gate")
    elseif mode=="removed" then h.map.special[1]=nil end
    input(msg)
    assert(not h.walker.searching,mode)
    eq(#sent,1)
    assert(h:shutdown())
  end
end)

test("World Map automatically searches a hidden passage and resumes the original multi-step walk after roundtime",function()
  for _,example in ipairs({{"shaft","a dark shaft",8326},{"path","a path",2805}}) do
    local object,description,goal=unpack(example)
    local move="go "..object
    local f=fake(); f.gmcp=gmcpRoom(175)
    f.route={rooms={175,176,goal},commands={move,"n"}}
    local hud=Main.new(f,{layout={},world_map=true})
    assert(hud:start())
    assert(hud.map:ensureRoom({id=176,area_key="1",exits={}}, {x=0,y=1,z=0},"1"))
    assert(hud.map:ensureRoom({id=goal,area_key="1",exits={}}, {x=0,y=2,z=0},"1"))
    hud.map.special[1]={from=175,to=176,command=move}
    assert(hud.map:connect(176,goal,"n",false))
    local function input(value) for _,fn in pairs(f.triggers) do fn(value) end end
    local function outgoing(value)
      eq(f.sentCommands[#f.sentCommands],value)
      f.callbacks.sysDataSendRequest(nil,value)
    end
    local function fired()
      local timer=assert(hud.walker.timer).id
      local callback=assert(f.timers[timer])
      f.timers[timer]=nil
      callback()
    end
    local function enter(id)
      f.gmcp=gmcpRoom(id)
      f.callbacks["gmcp.Room.Info"]()
    end
    assert(hud:walkTo(goal))
    outgoing(move)
    input("I don't see what you are referring to.")
    eq(hud.automapper.pending,nil);eq(hud.walker.expected,nil);eq(hud.walker.destination,goal)
    fired(); outgoing("search room for "..object);eq(hud.automapper.pending,nil)
    input("You search the area thoroughly.");input("")
    input("  You find "..description..".");input("[5 sec. delay]")
    eq(hud.roundtime_display,5);eq(hud.walker.roundtime,5)
    assert(f.timer_delays[hud.walker.timer.id]>=5)
    input(">")
    eq(#f.sentCommands,2)
    hud:onRoundtime(0,"delay")
    eq(#f.sentCommands,2)
    fired(); outgoing(move); eq(hud.automapper.pending.command,move)
    enter(176); fired(); outgoing("n"); enter(goal)
    eq(hud.walker:active(),false);eq(hud.last_mapper_status,"Arrived at "..goal)
    eq(#f.sentCommands,4); eq(hud.automapper.pending,nil);eq(#hud.automapper.queue,0)
    assert(hud:shutdown())
  end
end)

test("Map Settings shares the Colors switch, closes the large map and defers native work until enabled",function()
  local f=fake()
  local cfg=require("settings").resolve(require("defaults"),{mapper={enabled=false}})
  local hud=Main.new(f,cfg);assert(hud:start())
  eq(f.mapInfoSuppressions,nil);eq(f.mapLabelMigrations,nil)
  local settings=require("settings").merge({},hud.settings.mapper)
  settings.enabled=true
  assert(hud:configureMapper(settings))
  eq(f.mapInfoSuppressions,1);eq(f.mapLabelMigrations,1)
  local window={close=function(self) self.closed=true end}
  hud.large_map_view_id=window
  settings.enabled=false;assert(hud:configureMapper(settings))
  eq(window.closed,true);eq(f.viewColorOptions.mapper,false)
  eq(hud:setMapperEnabled(true),true)
  eq(f.viewColorOptions.mapper,true);eq(f.mapLabelMigrations,1)
  hud:shutdown()
end)
