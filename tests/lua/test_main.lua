local Main=require("main")
local Settings=require("settings")
local defaults=require("defaults")

-- Minimal in-memory runtime: no live Mudlet API, profile, map, or MUD access.
local function fake()
  local f={next=0,events={},aliases={},triggers={},timers={},sent={},saves=0,view_sets=0}
  function f:id() self.next=self.next+1; return self.next end
  function f:epoch() return 100 end
  function f:cleanupClock() return 100 end
  function f:localTime() return "12:00:00 PM" end
  function f:getWindowSize() return 1920,1080 end
  function f:setBorders() end
  function f:getGMCP() return self.gmcp or {Char={Status={},Vitals={hp=10,hp_max=10}}} end
  function f:isCharacterActive() return false end
  function f:createMapAdapter() return {} end
  function f:createView(settings)
    self.view_creates=(self.view_creates or 0)+1
    local view={root={},view_contract=settings.view_contract,view_settings_contract=settings.view_settings_contract}
    function view:update(state) self.state=state end
    function view:applyLayout(layout) self.layout=layout end
    function view:delete() end
    function view:setOptionsActionCallback(callback) f.options=callback end
    function view:setCombinedSkillsRunes(enabled) self.combined=enabled; f.view_sets=f.view_sets+1 end
    function view:setSkillsRunesTab(tab) self.tab=tab; f.view_sets=f.view_sets+1 end
    function view:clickTab(tab) return f.options("skills_runes_tab",tab) end
    f.view=view; return view
  end
  function f:adoptView(view) self.view=view; self.view_adoptions=(self.view_adoptions or 0)+1; return view end
  function f:addEvent(name,fn) local id=self:id(); self.events[id]={name=name,fn=fn}; return id end
  function f:addAlias(pattern,fn) local id=self:id(); self.aliases[id]={pattern=pattern,fn=fn}; return id end
  function f:addLineTrigger(fn) local id=self:id(); self.triggers[id]=fn; return id end
  f.addColorizerTrigger=f.addLineTrigger; f.addSkillDisplayTrigger=f.addLineTrigger
  function f:killEvent(id) self.events[id]=nil end
  function f:killAlias(id) self.aliases[id]=nil end
  function f:killTrigger(id) self.triggers[id]=nil end
  function f:schedule(delay,fn) local id=self:id(); self.timers[id]=fn; return id end
  function f:cancelTimer(id) self.timers[id]=nil end
  function f:sendCommand(command) self.sent[#self.sent+1]=command; return true end
  function f:reportCommandError(message) self.error=message end
  function f:saveDisplaySettings(config)
    self.saves=self.saves+1
    if self.onSave then self.onSave(config) end
    if self.failure=="throw" then error("private storage detail") end
    if self.failure=="nil" then return nil,"disk full" end
    if self.failure=="false" then return false,"disk full" end
    self.saved=Settings.merge({},config); return true
  end
  function f:saveUpdateSettings(config) self.savedUpdate=Settings.merge({},config); return true end
  function f:setMainInputAlignment() return true end
  return f
end
local function runtime(overrides,f)
  f=f or fake()
  local settings=Settings.resolve(defaults,Settings.merge({schema=1,chat={enabled=false},mapper={enabled=false},roller={auto_start_on_name=false}},overrides))
  local hud=Main.new(f,settings); assert(hud:start()); return hud,f
end
local function withRoot(fn)
  local previous=_G.DGHUD
  local ok,err=xpcall(fn,debug.traceback)
  _G.DGHUD=previous
  if not ok then error(err,0) end
end

test("every quick alias registers exactly once and reload retires its old runtime",function()
  local hud,f=runtime(); local owned={}
  for _,name in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall","shoprenewstop","trainallstop"}) do
    local count=0
    for id,entry in pairs(f.aliases) do if entry.pattern=="^(?i:"..name..")$" then count=count+1; owned[#owned+1]=id end end
    eq(count,1)
  end
  assert(hud:reload())
  for _,id in ipairs(owned) do eq(f.aliases[id],nil) end
  for _,name in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall","shoprenewstop","trainallstop"}) do
    local count=0; for _,entry in pairs(f.aliases) do if entry.pattern=="^(?i:"..name..")$" then count=count+1 end end; eq(count,1)
  end
  assert(hud:shutdown()); eq(next(f.aliases),nil)
end)
test("Core owns the TrainAll keyboard shortcut but older integrations can still call the HUD",function()
  withRoot(function()
    _G.DGHUD={}
    local hud,f=runtime()
    local previous=rawget(_G,"DGCore")
    _G.DGCore={trainall={busy=function() return false end}}
    local ok,err=pcall(function()
      local aliases={}
      for _,alias in pairs(f.aliases) do aliases[alias.pattern]=alias.fn end
      assert(aliases["^(?i:trainall)$"]())
      assert(aliases["^(?i:trainallstop)$"]())
      eq(#f.sent,0)
      assert(hud:runQuickAction("trainall"))
      eq(f.sent[1],"skill")
      assert(aliases["^(?i:trainallstop)$"]())
      eq(hud.quick_actions:busy(),false)
    end)
    _G.DGCore=previous
    hud:shutdown()
    assert(ok,err)
  end)
end)
test("quick command aliases refresh runes export counts and send renewals one second apart",function()
  withRoot(function()
    _G.DGHUD={}
    local f=fake(); local delays={}
    local originalSchedule=f.schedule
    function f:schedule(delay,fn) local id=originalSchedule(self,delay,fn); delays[id]=delay; return id end
    function f:fireQuickTimer()
      local id,entry
      for key,delay in pairs(delays) do if delay==1 and self.timers[key] then id=key; entry=self.timers[key]; break end end
      assert(id,"Expected a one-second quick timer"); self.timers[id]=nil; delays[id]=nil; entry()
    end
    function f:sendCommand(command)
      self.sent[#self.sent+1]=command
      for _,event in pairs(self.events) do if event.name=="sysDataSendRequest" then event.fn(nil,command) end end
      return true
    end
    local hud=runtime({display={skill_filter=false}},f); _G.DGHUD.controller=hud; Main.installRunesApi(_G.DGHUD)
    local alias
    for _,entry in pairs(f.aliases) do if entry.pattern=="^(?i:shoprenew)$" then alias=entry.fn end end
    assert(alias); assert(alias()); eq(f.sent[1],"info magick"); eq(hud.collector.active.command,"info magick")
    for _,line in ipairs({"You have the following elemental runes available to you...",
        "  disruption - 3 weaves remain   force - 20 weaves remain","  light - 19 weaves remain",">"}) do hud.collector:onLine(line) end
    eq(_G.DGHUD.runes.values.disruption,3); eq(_G.DGHUD.runes.disruption,3); eq(_G.disruption,3)
    eq(_G.DGHUD.runes.getRemaining("force"),20); eq(#f.sent,1)
    f:fireQuickTimer(); eq(f.sent[2],"shop renew disruption")
    f:fireQuickTimer(); eq(f.sent[3],"shop renew light"); eq(hud.quick_actions:busy(),false)
    assert(hud:runQuickAction("shoprenewall")); eq(f.sent[4],"info magick")
    eq(_G.disruption,nil); eq(_G.DGHUD.runes.getRemaining("disruption"),nil); eq(_G.DGHUD.runes.values.disruption,nil)
    hud.collector:onLine("You have the following elemental runes available to you...")
    hud.collector:onLine("  force - 100 weaves remain"); hud.collector:onLine(">")
    eq(_G.DGHUD.runes.getRemaining("force"),100); f:fireQuickTimer(); eq(f.sent[5],"shop renew force")
    assert(hud:shutdown()); eq(_G.disruption,nil); eq(_G.force,nil)
  end)
end)
local runeHeader="You have the following elemental runes available to you..."
local modifierHeading="You may use the following modifier runes upon them..."
local shapeHeading="You may use them with the following shapes..."
local runeFooter="See INFO RUNESPELLS for memorized corridors."
local runeGlobalNames={"force","disruption","vigor","healing","small","average","aura","blast","chi","mist","eagle","body","spirit"}
local function withRuneRuntime(fn)
  withRoot(function()
    local previous={}
    for _,name in ipairs(runeGlobalNames) do previous[name]=rawget(_G,name); rawset(_G,name,nil) end
    _G.DGHUD={}
    local hud,f
    local ok,err=xpcall(function()
      hud,f=runtime({display={skills_runes_tab="runes"}})
      _G.DGHUD.controller=hud
      local update=f.view.update
      function f.view:update(state) self.updates=(self.updates or 0)+1; return update(self,state) end
      fn(hud,f)
    end,debug.traceback)
    if hud then hud:shutdown() end
    for _,name in ipairs(runeGlobalNames) do rawset(_G,name,previous[name]) end
    if not ok then error(err,0) end
  end)
end
local function assertElementalRunes(hud,f)
  eq(#hud.last_state.runes.items,3); eq(#f.view.state.runes.items,3)
  for index,item in ipairs({{"Vigor",0},{"Disruption",61},{"Force",97}}) do
    eq(f.view.state.runes.items[index].name,item[1]); eq(f.view.state.runes.items[index].remaining,item[2])
    local name=item[1]:lower()
    eq(_G.DGHUD.runes.values[name],item[2]); eq(_G.DGHUD.runes[name],item[2]); eq(rawget(_G,name),item[2])
    eq(_G.DGHUD.runes.get(name).remaining,item[2]); eq(_G.DGHUD.runes.getRemaining(name),item[2])
  end
  eq(#_G.DGHUD.runes.all(),3)
  for index=5,#runeGlobalNames do
    local name=runeGlobalNames[index]
    eq(rawget(_G,name),nil); eq(_G.DGHUD.runes[name],nil); eq(_G.DGHUD.runes.values[name],nil)
    eq(_G.DGHUD.runes.get(name),nil); eq(_G.DGHUD.runes.getRemaining(name),nil)
  end
end
local function elementalLines(hud)
  for _,line in ipairs({runeHeader,""," force - 97 weaves remain   disruption - 61 weaves remain",
      " vigor - 0 weaves remain",""}) do hud.collector:onLine(line) end
end
local function fireRenewal(hud,f)
  local operation=assert(hud.quick_actions.current)
  local timer=assert(operation.timer,"Expected a delayed renewal")
  local callback=assert(f.timers[timer.id]); f.timers[timer.id]=nil; callback()
end

for _,name in ipairs({"shoprenew","shoprenewall"}) do
  test(name.." alias requests and sends info magick once through outgoing events",function()
    withRuneRuntime(function(hud,f)
      local requests={}; local request=hud.collector.request
      function hud.collector:request(command,done)
        requests[#requests+1]=command; return request(self,command,done)
      end
      function f:sendCommand(command)
        self.sent[#self.sent+1]=command
        for _,event in pairs(self.events) do if event.name=="sysDataSendRequest" then event.fn(nil,command) end end
        return true
      end
      local alias
      for _,entry in pairs(f.aliases) do if entry.pattern=="^(?i:"..name..")$" then alias=entry.fn end end
      assert(alias); assert(alias())
      eq(#requests,1); eq(requests[1],"info magick")
      eq(#f.sent,1); eq(f.sent[1],"info magick"); eq(hud.collector.active.command,"info magick")
      eq(hud.quick_actions:busy(),true)
      for _,line in ipairs({runeHeader," force - 0 weaves remain",">"}) do hud.collector:onLine(line) end
      eq(#f.sent,1); fireRenewal(hud,f)
      hud.collector:onLine(">")
      eq(#requests,1); eq(#f.sent,2); eq(f.sent[2],"shop renew force"); eq(hud.quick_actions:busy(),false)
    end)
  end)
end

test("shoprenewall clears old variables and publishes elementals once before the full magic tail finishes",function()
  withRuneRuntime(function(hud,f)
    hud.collector:onOutgoing("info magick")
    for _,line in ipairs({runeHeader," force - 3 weaves remain   healing - 14 weaves remain",">"}) do hud.collector:onLine(line) end
    eq(_G.force,3); eq(_G.healing,14)
    assert(hud:runQuickAction("shoprenewall")); eq(f.sent[1],"info magick")
    eq(_G.force,nil); eq(_G.healing,nil); eq(next(_G.DGHUD.runes.values),nil)
    eq(_G.DGHUD.runes.getRemaining("force"),nil); eq(#_G.DGHUD.runes.all(),0)
    eq(#f.view.state.runes.items,0)
    local clearedUpdates=f.view.updates
    elementalLines(hud)
    eq(f.view.updates,clearedUpdates); eq(#f.view.state.runes.items,0)
    eq(hud.quick_actions.current.timer,nil); eq(#f.sent,1)
    local active=hud.collector.active
    hud.collector:onLine(modifierHeading)
    eq(hud.collector.active,active); eq(f.view.updates,clearedUpdates+1)
    assertElementalRunes(hud,f); eq(_G.healing,nil)
    eq(hud.quick_actions.current.timer,nil); eq(#f.sent,1)
    for _,line in ipairs({""," small average","",shapeHeading,""," aura blast chi mist eagle body"," spirit","",runeFooter,""}) do
      hud.collector:onLine(line)
      eq(hud.collector.active,active); eq(f.view.updates,clearedUpdates+1)
      eq(hud.quick_actions.current.timer,nil); eq(#f.sent,1)
    end
    assertElementalRunes(hud,f)
    hud.collector:onLine("[199] 301/301 hp, 173/173 ftg >")
    eq(hud.collector.active,nil); eq(f.view.updates,clearedUpdates+1); eq(#f.sent,1)
    assertElementalRunes(hud,f)
    for index,name in ipairs({"disruption","force","vigor"}) do fireRenewal(hud,f); eq(f.sent[index+1],"shop renew "..name) end
    eq(#f.sent,4); eq(hud.quick_actions:busy(),false)
  end)
end)
test("manual info magick immediately refreshes sidebar and legacy rune APIs at each recognized boundary",function()
  for _,command in ipairs({"info mag","info magic","info magick"}) do
    for _,heading in ipairs({modifierHeading,shapeHeading,runeFooter}) do
      withRuneRuntime(function(hud,f)
        hud.collector:onOutgoing(command)
        local clearedUpdates=f.view.updates
        elementalLines(hud)
        eq(#f.view.state.runes.items,0); eq(f.view.updates,clearedUpdates)
        local active=hud.collector.active
        hud.collector:onLine(heading)
        eq(hud.collector.active,active); eq(f.view.updates,clearedUpdates+1)
        assertElementalRunes(hud,f)
        if heading==modifierHeading then hud.collector:onLine(" small average")
        elseif heading==shapeHeading then hud.collector:onLine(" aura spirit") end
        hud.collector:onLine(""); eq(hud.collector.active,active)
        eq(f.view.updates,clearedUpdates+1); eq(#f.sent,0)
        hud.collector:onLine(">")
        eq(hud.collector.active,nil); eq(f.view.updates,clearedUpdates+1)
        assertElementalRunes(hud,f); eq(#f.sent,0)
      end)
    end
  end
end)
test("shoprenewall never publishes partial elemental rows or schedules renewals from them",function()
  for _,row in ipairs({" disruption - 6 weaves rem"," disruption - -1 weaves remain"," force - 97 weaves remain suffix"}) do
    withRuneRuntime(function(hud,f)
      assert(hud:runQuickAction("shoprenewall")); local clearedUpdates=f.view.updates
      for _,line in ipairs({runeHeader," force - 97 weaves remain",row,"",modifierHeading," small average",shapeHeading," spirit",runeFooter}) do hud.collector:onLine(line) end
      eq(f.view.updates,clearedUpdates); eq(#f.view.state.runes.items,0)
      eq(next(_G.DGHUD.runes.values),nil); eq(_G.force,nil)
      eq(hud.quick_actions.current.timer,nil); eq(#f.sent,1)
      hud.collector:onLine(">")
      eq(hud.collector.active,nil); eq(hud.quick_actions:busy(),false)
      eq(#f.sent,1); eq(#f.view.state.runes.items,0)
    end)
  end
end)
test("shoprenewall retains early elemental display but fails closed on an unsafe magic tail",function()
  for _,row in ipairs({" small - 0 weaves remain"," 1 2 3"," spirit; shop renew force"}) do
    withRuneRuntime(function(hud,f)
      assert(hud:runQuickAction("shoprenewall")); elementalLines(hud)
      hud.collector:onLine(modifierHeading); assertElementalRunes(hud,f)
      local publishedUpdates=f.view.updates
      hud.collector:onLine(row); hud.collector:onLine(shapeHeading); hud.collector:onLine(" spirit")
      eq(hud.quick_actions.current.timer,nil); eq(#f.sent,1)
      hud.collector:onLine(">")
      eq(hud.collector.active,nil); eq(hud.quick_actions:busy(),false)
      eq(f.view.updates,publishedUpdates); eq(#f.sent,1); assertElementalRunes(hud,f)
    end)
  end
end)
test("conflicting rune counts fail closed in the sidebar variables and legacy API",function()
  for _,owned in ipairs({false,true}) do
    withRuneRuntime(function(hud,f)
      hud.collector:onOutgoing("info magick"); elementalLines(hud)
      hud.collector:onLine(modifierHeading); hud.collector:onLine(">")
      assertElementalRunes(hud,f)
      if owned then assert(hud:runQuickAction("shoprenewall")) else hud.collector:onOutgoing("info magick") end
      for _,line in ipairs({runeHeader," force - 3 weaves remain   force - 4 weaves remain",modifierHeading}) do hud.collector:onLine(line) end
      local function assertCleared()
        eq(#hud.collector.snapshot.runes.items,0); eq(#hud.last_state.runes.items,0); eq(#f.view.state.runes.items,0)
        eq(next(_G.DGHUD.runes.values),nil); eq(#_G.DGHUD.runes.all(),0)
        for _,name in ipairs({"force","disruption","vigor"}) do
          eq(rawget(_G,name),nil); eq(_G.DGHUD.runes[name],nil)
          eq(_G.DGHUD.runes.get(name),nil); eq(_G.DGHUD.runes.getRemaining(name),nil)
        end
      end
      assertCleared(); assert(hud.collector.active)
      if owned then eq(hud.quick_actions.current.timer,nil) end
      hud.collector:onLine(" small average"); hud.collector:onLine(shapeHeading)
      hud.collector:onLine(" spirit"); hud.collector:onLine(">")
      eq(hud.collector.active,nil); eq(hud.quick_actions:busy(),false)
      assertCleared(); hud:refresh(); assertCleared()
      eq(#f.sent,owned and 1 or 0)
    end)
  end
end)
test("validated rune refresh preserves owned counts and unrelated or user edited globals",function()
  withRuneRuntime(function(hud,f)
    _G.force=777; _G.DGHUD.runes.force=888
    hud.collector:onOutgoing("info magick"); elementalLines(hud)
    hud.collector:onLine(modifierHeading); hud.collector:onLine(">")
    for _=1,3 do
      hud:refresh()
      eq(#f.view.state.runes.items,3); eq(#_G.DGHUD.runes.all(),3)
      eq(_G.force,777); eq(_G.DGHUD.runes.force,888)
      eq(_G.disruption,61); eq(_G.vigor,0)
      eq(_G.DGHUD.runes.values.force,97); eq(_G.DGHUD.runes.getRemaining("force"),97)
      eq(_G.DGHUD.runes.values.disruption,61); eq(_G.DGHUD.runes.get("disruption").remaining,61)
    end
    _G.disruption=12345; hud:refresh()
    eq(_G.disruption,12345); eq(_G.DGHUD.runes.values.disruption,61)
    hud.collector:onOutgoing("info magick")
    eq(next(_G.DGHUD.runes.values),nil); eq(#_G.DGHUD.runes.all(),0)
    eq(_G.DGHUD.runes.getRemaining("force"),nil); eq(_G.DGHUD.runes.getRemaining("disruption"),nil)
    eq(_G.force,777); eq(_G.DGHUD.runes.force,888); eq(_G.disruption,12345); eq(_G.vigor,nil)
    eq(#f.view.state.runes.items,0); eq(#f.sent,0)
  end)
end)
test("legacy rune API rejects injected conflicts without mutating valid exported globals",function()
  withRuneRuntime(function(hud,f)
    hud.collector:onOutgoing("info magick"); elementalLines(hud)
    hud.collector:onLine(modifierHeading); hud.collector:onLine(">")
    assertElementalRunes(hud,f)
    local rows={{name="Force",remaining=3},{name="force",remaining=4}}
    local valid,err=Main.syncRunesApi({runes={items=rows}})
    eq(valid,nil); eq(type(err),"string")
    eq(#_G.DGHUD.runes.all(),0); eq(next(_G.DGHUD.runes.by_name),nil); eq(next(_G.DGHUD.runes.remaining),nil)
    eq(_G.DGHUD.runes.get("force"),nil); eq(_G.DGHUD.runes.getRemaining("force"),nil)
    eq(_G.force,97); eq(_G.disruption,61); eq(_G.vigor,0)
    eq(_G.DGHUD.runes.values.force,97); eq(_G.DGHUD.runes.force,97)
    eq(#rows,2); eq(rows[1].remaining,3); eq(rows[2].remaining,4)
    eq(rows[1].name,"Force"); eq(rows[2].name,"force")
    hud:refresh(); assertElementalRunes(hud,f); eq(#f.sent,0)
  end)
end)
test("legacy rune sync preserves exporter keys after whitespace normalization and deduplication",function()
  withRoot(function()
    _G.DGHUD={}
    local environment={}
    local exporter=require("rune_variables").new(_G.DGHUD,environment)
    local rows={{name="  Stone\t  Skin  ",remaining=0},{name="STONE SKIN",remaining=0},{name=" Force ",remaining=97}}
    assert(exporter:save(rows)); Main.installRunesApi(_G.DGHUD)
    local api=_G.DGHUD.runes; local values=api.values
    eq(api.getRemaining("stone skin"),0); eq(api.get("stone skin").name,"Stone Skin")
    for _=1,3 do
      local valid,err=Main.syncRunesApi({runes={items=rows}})
      eq(valid,true); eq(err,nil); eq(api.values,values)
      eq(#api.all(),2); eq(api.all()[1].name,"Stone Skin"); eq(api.all()[2].name,"Force")
      eq(api.get("STONE SKIN").name,"Stone Skin"); eq(api.getRemaining("stone skin"),0)
      eq(api.by_name["stone skin"].remaining,0); eq(api.remaining["stone skin"],0)
      eq(api.getRemaining("force"),97); eq(values.stone_skin,0); eq(api.stone_skin,0); eq(environment.stone_skin,0)
      local count=0; for _ in pairs(api.by_name) do count=count+1 end; eq(count,2)
      local item=api.get("stone skin"); item.name="Edited"; item.remaining=99
      local all=api.all(); all[1].remaining=88; all[2]=nil
      eq(api.get("stone skin").name,"Stone Skin"); eq(api.getRemaining("stone skin"),0); eq(#api.all(),2)
    end
    eq(rows[1].name,"  Stone\t  Skin  "); eq(rows[2].name,"STONE SKIN"); eq(#rows,3)
    exporter:clear(); eq(environment.stone_skin,nil); eq(api.getRemaining("stone skin"),nil)
  end)
end)
test("legacy rune sync rejects malformed lists without changing owned exports and recovers on refresh",function()
  withRuneRuntime(function(hud,f)
    hud.collector:onOutgoing("info magick"); elementalLines(hud)
    hud.collector:onLine(modifierHeading); hud.collector:onLine(">")
    for _,rows in ipairs({{[2]={name="Force",remaining=3}},setmetatable({},{}),{{name="Force",remaining="3"}}}) do
      local valid,err=Main.syncRunesApi({runes={items=rows}})
      eq(valid,nil); eq(type(err),"string")
      eq(#_G.DGHUD.runes.all(),0); eq(next(_G.DGHUD.runes.by_name),nil); eq(next(_G.DGHUD.runes.remaining),nil)
      eq(_G.DGHUD.runes.get("force"),nil); eq(_G.DGHUD.runes.getRemaining("force"),nil)
      eq(_G.DGHUD.runes.values.force,97); eq(_G.DGHUD.runes.force,97); eq(_G.force,97)
      hud:refresh(); assertElementalRunes(hud,f)
    end
    eq(#f.sent,0)
  end)
end)
test("legacy rune sync rejects an explicit false list instead of treating it as empty",function()
  withRuneRuntime(function(hud,f)
    hud.collector:onOutgoing("info magick"); elementalLines(hud)
    hud.collector:onLine(modifierHeading); hud.collector:onLine(">")
    local valid,err=Main.syncRunesApi({runes={items=false}})
    eq(valid,nil); eq(type(err),"string")
    eq(#_G.DGHUD.runes.all(),0); eq(_G.DGHUD.runes.getRemaining("force"),nil)
    eq(_G.DGHUD.runes.values.force,97); eq(_G.DGHUD.runes.force,97); eq(_G.force,97)
    hud:refresh(); assertElementalRunes(hud,f); eq(#f.sent,0)
  end)
end)
test("a valid capture after a rejected refresh restores sidebar and rune API parity",function()
  for _,owned in ipairs({false,true}) do
    withRuneRuntime(function(hud,f)
      hud.collector:onOutgoing("info magick"); elementalLines(hud)
      hud.collector:onLine(modifierHeading); hud.collector:onLine(">")
      assertElementalRunes(hud,f)
      if owned then assert(hud:runQuickAction("shoprenewall")) else hud.collector:onOutgoing("info magick") end
      for _,line in ipairs({runeHeader," force - 3 weaves remain   force - 4 weaves remain",modifierHeading,">"}) do hud.collector:onLine(line) end
      eq(hud.collector.active,nil); eq(hud.quick_actions:busy(),false)
      eq(#f.view.state.runes.items,0); eq(#_G.DGHUD.runes.all(),0); eq(_G.force,nil)
      if owned then assert(hud:runQuickAction("shoprenewall")) else hud.collector:onOutgoing("info magick") end
      for _,line in ipairs({runeHeader," force - 0 weaves remain",modifierHeading}) do hud.collector:onLine(line) end
      eq(#f.view.state.runes.items,1); eq(f.view.state.runes.items[1].remaining,0)
      eq(_G.force,0); eq(_G.DGHUD.runes.values.force,0); eq(_G.DGHUD.runes.force,0)
      eq(_G.DGHUD.runes.get("force").remaining,0); eq(_G.DGHUD.runes.getRemaining("force"),0); eq(#_G.DGHUD.runes.all(),1)
      eq(_G.disruption,nil); eq(_G.vigor,nil); eq(_G.DGHUD.runes.getRemaining("disruption"),nil)
      local updates=f.view.updates
      if owned then eq(hud.quick_actions.current.timer,nil) end
      hud.collector:onLine(">"); eq(f.view.updates,updates)
      if owned then fireRenewal(hud,f); eq(f.sent[3],"shop renew force") end
      eq(hud.quick_actions:busy(),false); eq(#f.sent,owned and 3 or 0)
      hud:refresh(); eq(_G.force,0); eq(_G.DGHUD.runes.getRemaining("force"),0); eq(#f.view.state.runes.items,1)
    end)
  end
end)
test("identical rune counts deduplicate display variables legacy API and renewal targets",function()
  withRuneRuntime(function(hud,f)
    assert(hud:runQuickAction("shoprenewall"))
    for _,line in ipairs({runeHeader," force - 3 weaves remain   Force - 3 weaves remain",modifierHeading}) do hud.collector:onLine(line) end
    eq(#hud.collector.snapshot.runes.items,1); eq(#f.view.state.runes.items,1)
    eq(_G.force,3); eq(_G.DGHUD.runes.values.force,3); eq(_G.DGHUD.runes.getRemaining("force"),3)
    eq(#_G.DGHUD.runes.all(),1); eq(hud.quick_actions.current.timer,nil); eq(#f.sent,1)
    hud.collector:onLine(" small average"); hud.collector:onLine(">")
    eq(#hud.collector.snapshot.runes.items,1); eq(#f.view.state.runes.items,1)
    fireRenewal(hud,f)
    eq(f.sent[2],"shop renew force"); eq(#f.sent,2); eq(hud.quick_actions:busy(),false)
  end)
end)
test("native skill lookups before trainall never supply another character's zero-use rows",function()
  withRoot(function()
    _G.DGHUD={}
    local hud,f=runtime({display={skill_filter=false}})
    local c=hud.collector
    c:onOutgoing("skill Other"); c:onLine(">"); c:onLine("")
    assert(not hud:runQuickAction("trainall")); eq(#f.sent,0)
    c:onOutgoing("skill"); eq(c.active,nil)
    for _,v in ipairs({"Skill  Remain Level","Stealth   0   3",">"}) do c:onLine(v) end
    assert(not hud:runQuickAction("trainall")); eq(c.snapshot.skills,nil)
    for _,v in ipairs({"Skill  Remain Level","Clawing   9   3",""}) do c:onLine(v) end
    eq(c.snapshot.skills,nil); eq(#f.sent,0)
    assert(hud:runQuickAction("trainall")); eq(#f.sent,1); eq(f.sent[1],"skill")
    for _,v in ipairs({"Skill  Remain Level","Clawing   9   3",">"}) do c:onLine(v) end
    eq(c.snapshot.skills.items[1].name,"Clawing"); eq(#f.sent,1)
    c:onOutgoing("skill Unknown"); function f:epoch() return 111 end
    c:onOutgoing("skill"); eq(c.active.command,"skill")
    assert(hud:shutdown())
  end)
end)

test("trainall uses fresh authoritative game IDs independently of skill filters and stops on settings changes",function()
  withRoot(function()
    _G.DGHUD={}
    local f=fake(); local delays={}
    local originalSchedule=f.schedule
    function f:schedule(delay,fn) local id=originalSchedule(self,delay,fn); delays[id]=delay; return id end
    local hud=runtime({display={skill_filter=false}},f)
    assert(hud:runQuickAction("trainall")); eq(f.sent[1],"skill")
    for _,line in ipairs({"Skill Remain Level","Sharp Weapons 0 4","Pole Weapons 0 2",
      "Identify Armor Quality 0 2","Swimming 10 2","Future Unknown Skill 0 1",">"}) do hud.collector:onLine(line) end
    local function nextQuick()
      for id,delay in pairs(delays) do if delay==1 and f.timers[id] then
        local fn=f.timers[id]; f.timers[id]=nil; delays[id]=nil; return fn
      end end
      error("No queued quick timer")
    end
    eq(table.concat(hud.quick_actions.current.queue,","),"train raise 4,train raise 50,train raise 2")
    nextQuick()(); eq(f.sent[2],"train raise 4")
    local stale=nextQuick()
    local config=hud:skillSettings(); config.trainall=false
    assert(hud:setSkillSettings(config)); eq(f.saved.trainall,false); eq(f.saved.shoprenew,true)
    stale(); eq(#f.sent,2); eq(hud.quick_actions:busy(),false)
    local ok,err=hud:runQuickAction("trainall"); eq(ok,nil); assert(type(err)=="string"); eq(#f.sent,2)
    assert(hud:shutdown())
  end)
end)
test("quick settings retain explicit OFF through unrelated saves and request interruption cancels spending",function()
  withRoot(function()
    _G.DGHUD={user_settings={}}
    local hud,f=runtime()
    local config=hud:skillSettings(); config.shoprenew=false; config.shoprenewall=false; config.trainall=false
    assert(hud:setSkillSettings(config)); eq(_G.DGHUD.user_settings.display.shoprenew,false)
    eq(hud:setDisplayTextSize("small"),"small")
    eq(f.saved.shoprenew,false); eq(f.saved.shoprenewall,false); eq(f.saved.trainall,false)
    assert(hud:shutdown())
    local restored,g=runtime({display=f.saved}); eq(restored:quickActionEnabled("shoprenew"),false)
    eq(restored:runQuickAction("shoprenew"),nil); eq(#g.sent,0)
    local enabled=restored:skillSettings(); enabled.shoprenew=true; assert(restored:setSkillSettings(enabled))
    assert(restored:runQuickAction("shoprenew")); eq(g.sent[1],"info magick")
    restored.collector:onOutgoing("skill")
    eq(restored.quick_actions:busy(),false)
    restored.collector:onLine("Skill Remain Level"); restored.collector:onLine("Sharp Weapons 0 2"); restored.collector:onLine(">")
    eq(#g.sent,1); assert(restored:shutdown())
  end)
end)
test("combined panel controller starts with defaults and syncs persisted tab without sending commands",function()
  local hud,f=runtime()
  eq(f.view.combined,true); eq(f.view.tab,"skills"); eq(f.saves,0); eq(#f.sent,0); assert(hud:shutdown())
  local saved,g=runtime({display={combine_skills_runes=false,skills_runes_tab="runes"}})
  eq(g.view.combined,false); eq(g.view.tab,"runes"); eq(g.saves,0); eq(#g.sent,0); assert(saved:shutdown())
end)

test("combined panel setters save before touching active user or view state",function()
  withRoot(function()
    local hud,f=runtime({display={personal="keep"},update={auto_apply=true}})
    _G.DGHUD={user_settings={display={personal="keep"},update={auto_apply=true},custom="keep"}}
    f.onSave=function(candidate)
      eq(candidate.combine_skills_runes,false); eq(candidate.skills_runes_tab,"skills")
      eq(hud.settings.display.combine_skills_runes,true); eq(_G.DGHUD.user_settings.display.combine_skills_runes,nil); eq(f.view.combined,true)
    end
    eq(hud:setCombinedSkillsRunes(false),false)
    eq(hud.settings.display.combine_skills_runes,false); eq(_G.DGHUD.user_settings.display.combine_skills_runes,false); eq(f.view.combined,false)
    f.onSave=function(candidate)
      eq(candidate.combine_skills_runes,false); eq(candidate.skills_runes_tab,"runes")
      eq(hud.settings.display.skills_runes_tab,"skills"); eq(_G.DGHUD.user_settings.display.skills_runes_tab,nil); eq(f.view.tab,"skills")
    end
    eq(hud:setSkillsRunesTab("runes"),"runes")
    eq(hud.settings.display.skills_runes_tab,"runes"); eq(_G.DGHUD.user_settings.display.skills_runes_tab,"runes"); eq(f.view.tab,"runes")
    eq(hud.settings.display.personal,"keep"); eq(_G.DGHUD.user_settings.custom,"keep"); eq(_G.DGHUD.user_settings.update.auto_apply,true); eq(#f.sent,0)
    assert(hud:shutdown())
  end)
end)

test("combined panel rejects invalid setter arguments before saving or applying",function()
  local hud,f=runtime(); local count=f.view_sets
  for _,invalid in ipairs({"false","true",0,1,{},function() end}) do
    local result,err=hud:setCombinedSkillsRunes(invalid); eq(result,nil); assert(err:find("ON or OFF",1,true))
    result,err=hud:setSkillsRunesTab(invalid); eq(result,nil); assert(err:find("Skills, Runes, Spells or Tactical",1,true))
  end
  for _,invalid in ipairs({"SKILLS","RUnes","inventory","","skills; runes"}) do eq(hud:setSkillsRunesTab(invalid),nil) end
  eq(hud:setCombinedSkillsRunes(nil),nil); eq(hud:setSkillsRunesTab(nil),nil)
  eq(f.saves,0); eq(f.view_sets,count); eq(hud:combinedSkillsRunesEnabled(),true); eq(hud:skillsRunesTab(),"skills"); eq(#f.sent,0)
  assert(hud:shutdown())
end)

test("combined panel save failures preserve active user and view state without leaking raw errors",function()
  withRoot(function()
    for _,failure in ipairs({"nil","false","throw","missing"}) do
      local hud,f=runtime({display={combine_skills_runes=false,skills_runes_tab="runes"}})
      _G.DGHUD={user_settings={display={combine_skills_runes=false,skills_runes_tab="runes",personal="keep"},update={auto_apply=true}}}
      local display=hud.settings.display; local user=_G.DGHUD.user_settings; local userDisplay=user.display; local count=f.view_sets
      f.failure=failure; if failure=="missing" then f.saveDisplaySettings=nil end
      for _,call in ipairs({function() return hud:setCombinedSkillsRunes(true) end,function() return hud:setSkillsRunesTab("skills") end}) do
        local result,err=call(); eq(result,nil); eq(err,"Could not save Skills / Runes settings. Try again."); eq(f.error,err)
        eq(hud.settings.display,display); eq(_G.DGHUD.user_settings,user); eq(user.display,userDisplay)
        eq(display.combine_skills_runes,false); eq(display.skills_runes_tab,"runes"); eq(userDisplay.combine_skills_runes,false); eq(userDisplay.skills_runes_tab,"runes")
        eq(f.view.combined,false); eq(f.view.tab,"runes"); eq(f.view_sets,count); eq(userDisplay.personal,"keep"); eq(user.update.auto_apply,true)
      end
      eq(#f.sent,0); assert(hud:shutdown())
    end
    local hud,f=runtime(); _G.DGHUD={}; f.failure="nil"
    eq(hud:setSkillsRunesTab("runes"),nil); eq(_G.DGHUD.user_settings,nil); assert(hud:shutdown())
  end)
end)

test("options combine toggle and tab clicks use controller without requesting game data",function()
  local hud,f=runtime()
  eq(f.options("combine_skills_runes"),false); eq(f.view.combined,false)
  eq(f.view:clickTab("runes"),"runes"); eq(f.view.tab,"runes")
  eq(f.options("combine_skills_runes"),true); eq(f.view.combined,true); eq(f.view.tab,"runes")
  eq(f.view:clickTab("skills"),"skills"); eq(f.view.tab,"skills"); eq(f.saves,4); eq(#f.sent,0)
  f.failure="nil"; eq(f.view:clickTab("runes"),nil); eq(f.view.tab,"skills"); eq(f.options("combine_skills_runes"),nil); eq(f.view.combined,true)
  assert(hud:shutdown())
end)

test("unrelated display and auto update saves preserve combined panel choices",function()
  withRoot(function()
    for _,autoApply in ipairs({true,false}) do
      local hud,f=runtime({display={combine_skills_runes=false,skills_runes_tab="runes"},update={auto_apply=autoApply}})
      _G.DGHUD={user_settings={display={combine_skills_runes=false,skills_runes_tab="runes"},update={auto_apply=autoApply}}}
      local function preserved()
        eq(f.saved.combine_skills_runes,false); eq(f.saved.skills_runes_tab,"runes")
        eq(hud.settings.display.combine_skills_runes,false); eq(hud.settings.display.skills_runes_tab,"runes")
        eq(_G.DGHUD.user_settings.display.combine_skills_runes,false); eq(_G.DGHUD.user_settings.display.skills_runes_tab,"runes")
        eq(hud.settings.update.auto_apply,autoApply); eq(_G.DGHUD.user_settings.update.auto_apply,autoApply)
      end
      eq(hud:setDisplayTextSize("small"),"small"); preserved()
      eq(hud:setMainSkillsEnabled(false),false); preserved()
      eq(hud:setMainConsoleAutoWrap(false),false); preserved()
      eq(hud:setMainInputAligned(true),true); preserved()
      local config=hud:skillSettings(); config.skill_filter=false; config.main_skill_sort.primary="uses"; assert(hud:setSkillSettings(config)); preserved()
      eq(f.options("auto_update"),not autoApply); eq(f.savedUpdate.auto_apply,not autoApply)
      eq(hud:setSkillsRunesTab("skills"),"skills"); eq(hud.settings.update.auto_apply,not autoApply); eq(_G.DGHUD.user_settings.update.auto_apply,not autoApply)
      eq(f.saved.combine_skills_runes,false); eq(f.saved.skills_runes_tab,"skills")
      assert(hud:shutdown())
    end
  end)
end)

test("combined preferences survive character exit reload and package replacement resolution",function()
  local hud,f=runtime(); eq(hud:setCombinedSkillsRunes(false),false); eq(hud:setSkillsRunesTab("runes"),"runes")
  local saved=Settings.merge({},f.saved)
  assert(hud:onCharacterEntry("First Character")); assert(hud:onCharacterEntry("Another Character")); hud:refresh()
  eq(hud:combinedSkillsRunesEnabled(),false); eq(hud:skillsRunesTab(),"runes"); eq(f.view.tab,"runes")
  assert(hud:reload()); eq(f.view.combined,false); eq(f.view.tab,"runes"); eq(f.saved.skills_runes_tab,"runes")
  hud.update_handoff=true; assert(hud:shutdown())
  local cold,g=runtime({display=saved,version="old",update={auto_apply=true}})
  eq(cold.settings.version,defaults.version); eq(cold.settings.edition,defaults.edition)
  eq(g.view.combined,false); eq(g.view.tab,"runes"); eq(cold.settings.update.auto_apply,true); eq(#g.sent,0)
  assert(cold:shutdown())
end)

test("compatible live view reuse rebinds controller and restores saved combined choices without changing auto update",function()
  withRoot(function()
    local hud,f=runtime({update={auto_apply=true}})
    _G.DGHUD={user_settings={update={auto_apply=true}}}
    eq(hud:setCombinedSkillsRunes(false),false); eq(hud:setSkillsRunesTab("runes"),"runes")
    local contract=string.rep("a",64); hud.settings.view_contract=contract; hud.view.view_contract=contract
    local view=hud.view; local handoff={schema=hud.settings.view_schema,contract=contract,settings_contract=hud.settings.view_settings_contract,view=view}
    local saves=f.saves
    hud.update_handoff=true; hud.update_preserve_view=true; assert(hud:shutdown())
    -- The startup sync must repair even a stale but structurally reusable view.
    view.combined=true; view.tab="skills"
    local installed=Settings.merge(defaults,{view_contract=contract})
    local settings=Settings.resolve(installed,{schema=1,display=f.saved,update={auto_apply=true},chat={enabled=false},mapper={enabled=false},roller={auto_start_on_name=false}})
    local replacement=Main.new(f,settings,handoff); assert(replacement:start())
    eq(replacement.view,view); eq(f.view_creates,1); eq(f.view_adoptions,1)
    eq(view.combined,false); eq(view.tab,"runes"); eq(f.saves,saves)
    eq(replacement.settings.update.auto_apply,true); eq(_G.DGHUD.user_settings.update.auto_apply,true)
    eq(view:clickTab("skills"),"skills"); eq(replacement.settings.display.skills_runes_tab,"skills")
    eq(hud.settings.display.skills_runes_tab,"runes"); eq(#f.sent,0)
    assert(replacement:shutdown())
  end)
end)

test("character report owns live totals and reads only the latest self skill list",function()
  withRoot(function()
    local hud,f=runtime()
    assert(hud:onCharacterEntry("Dace"))
    local function incoming(line) for _,trigger in pairs(f.triggers) do trigger(line) end end
    incoming("You now feel more skilled in Biting.")
    incoming("Your will has increased!")
    f.gmcp={Room={Info={num=78,name="Town",area=1}},Char={Status={name="Dace"},Vitals={}}}
    for _,ev in pairs(f.events) do if ev.name=="gmcp.Room.Info" then ev.fn(); ev.fn() end end
    hud.collector.snapshot.skills={items={{name="Biting",remain=0,level=4},{name="Clawing",remain=1,level=5}}}
    local n=#f.sent
    local r=f.options("character_insights")
    eq(r.name,"Dace"); eq(r.session.unique_rooms,1); eq(r.session.skill_gains,1); eq(r.session.attribute_gains,1)
    eq(#r.ready_now,1); eq(r.ready_now[1].id,46); eq(#f.sent,n)
    hud.collector.snapshot.skills.items[1].remain=1
    eq(#hud:characterReport().ready_now,0)
    hud:onCharacterExit()
    hud:onCharacterEntry("Other")
    eq(hud:characterReport().name,"Other"); eq(hud:characterReport().session.skill_gains,0)
    eq(hud:characterReport().skills_known,false)
    hud:shutdown()
  end)
end)
test("Tactical is a persistent choice with a single explicit in-world refresh",function()
  local hud,f=runtime()
  assert(hud:setSkillsRunesTab("tactical"))
  eq(f.saved.skills_runes_tab,"tactical")
  eq(f.options("tactical_refresh"),nil)
  hud:onCharacterEntry("Dace")
  hud.collector:cancelActive()
  local count=#f.sent
  assert(f.options("tactical_refresh"))
  eq(#f.sent,count+1); eq(f.sent[#f.sent],"tac"); eq(f.options("tactical_refresh"),nil); eq(#f.sent,count+1)
  hud:shutdown()
end)
test("mini map area search is temporary, unambiguous and sends no movement",function()
  local hud,f=runtime()
  local action
  hud.world_mini={ready=true,snapshot={areas={["1"]="Spur",["2"]="Spur - Outskirts",["3"]="Emjedah"}},send=function(_,a) action=a;return true end}
  eq(hud:browseMapArea("sp"),nil); eq(action,nil)
  assert(hud:browseMapArea("SPUR")); eq(action.area,1)
  assert(hud:browseMapArea("emje")); eq(action.area,3)
  assert(hud:browseMapArea("here")); eq(action.op,"center")
  eq(#f.sent,0)
  hud.world_mini=nil
  hud:shutdown()
end)

test("active rolling never advances an Assign board or counts it as an offer",function()
  local hud,f=runtime()
  assert(hud.roller:start())
  local n=#f.sent
  for _,line in ipairs({"┌─ Step 7 of 10 · Characteristics ───────────┐",
      "1. Assign (default) Build your characteristics from the ground up.",
      "2. Roll and arrange (under review)","3. Roll in place The classic way -- what the dice give, you keep",
      "Method (1-3) [1] ?","STR INT WIS DEX AGI CON","Awful Poor Awful Awful Awful Awful",
      "CHA WIL PRE PER LUK","Awful Awful Awful Awful Awful",
      "Potential [################] Fit for a RuneMage: Awful primes: INT CON WIL",
      "raise <stat> lower <stat> reset done ? help"}) do
    for _,trigger in pairs(f.triggers) do trigger(line) end
  end
  eq(hud.assign:isAssign(),true)
  eq(hud.roller.state.active,false); eq(hud.roller:start(),nil)
  eq(#f.sent,n)
  local report=f.options("roller_insights",{})
  eq(report.count,0); assert(#report.assign_lines>0)
  hud:shutdown()
end)
test("saved rule presets and the existing build attribution share the rr alias",function()
  local hud,f=runtime()
  local rr
  for _,item in pairs(f.aliases) do if item.pattern:sub(1,3)=="^rr" then rr=item.fn end end
  assert(rr)
  local builds=require("roll_builds")
  local existing=builds.command
  local handled
  builds.command=function(h,action)
    if action=="build list" then handled=action; return true end
    return existing(h,action)
  end
  local success=rr("build list")
  builds.command=existing
  assert(success);eq(handled,"build list")
  assert(rr("build Usil Elf / RuneMage"))
  eq(hud.roller.context.class,"RuneMage")
  eq(hud.roller.context.race,"Usil Elf")
  hud:shutdown()
end)

test("a manual info runespell after the free shop renewal updates Spells without stopping renewal",function()
  withRuneRuntime(function(hud,f)
    hud:onCharacterEntry("Alpha"); hud.collector:cancelActive()
    f.sent={}
    function f:sendCommand(command)
      self.sent[#self.sent+1]=command
      for _,event in pairs(self.events) do
        if event.name=="sysDataSendRequest" then event.fn(nil,command) end
      end
      return true
    end
    local function incoming(line) for _,fn in pairs(f.triggers) do fn(line) end end
    assert(hud:runQuickAction("shoprenewall"))
    hud.collector:onLine(runeHeader)
    hud.collector:onLine("  blindness - 19 weaves remain   force - 20 weaves remain")
    hud.collector:onLine("  vigor - 82 weaves remain")
    hud.collector:onLine(">")
    fireRenewal(hud,f);eq(f.sent[2],"shop renew blindness")
    incoming("You step forward and speak with the proprietor...")
    incoming("The RuneMage waves away your coins (there is no charge today) and presses a glowing tube against the rune.  There is a slight stinging sensation and then the tube is removed.")
    local pending=hud.quick_actions.current.timer.id
    f:sendCommand("info runespell")
    eq(hud.quick_actions:busy(),true)
    eq(hud.quick_actions.current.timer.id,pending)
    for _,line in ipairs({"You have prepared the following corridors...","","Corridor   Name Name Al #cast",
        "1          Force fist           (fist    )[N] 4","",">"}) do hud.collector:onLine(line) end
    eq(f.view.state.spells.items[1].alias,"fist")
    fireRenewal(hud,f);eq(f.sent[4],"shop renew force")
    local last=hud.quick_actions.current.timer.id
    local stale=f.timers[last]
    local stop
    for _,alias in pairs(f.aliases) do if alias.pattern=="^(?i:shoprenewstop)$" then stop=alias.fn end end
    assert(stop and stop());eq(f.timers[last],nil);stale()
    eq(hud.quick_actions:busy(),false);eq(#f.sent,4)
    local batch=hud:characterReport().shopping.batch
    eq(batch.requested,2);eq(batch.refused,0)
    incoming("The blindness rune has been renewed as requested.")
    eq(batch.confirmed,1);eq(#batch.pending,1);eq(batch.pending[1].name,"force")
  end)
end)

test("shop shortcut tracks only sent requests once, stops on refusal, and isolates old acknowledgments",function()
  withRuneRuntime(function(hud,f)
    hud:onCharacterEntry("Alpha"); hud.collector:cancelActive()
    f.sent={}
    local function incoming(line) for _,fn in pairs(f.triggers) do fn(line) end end
    function f:sendCommand(cmd)
      self.sent[#self.sent+1]=cmd
      for _,ev in pairs(self.events) do if ev.name=="sysDataSendRequest" then ev.fn(nil,cmd) end end
      return true
    end
    local function fire()
      local t=hud.quick_actions.current.timer.id
      local fn=assert(f.timers[t]); f.timers[t]=nil; fn()
    end
    assert(hud:runQuickAction("shoprenewall"))
    hud.collector:onLine(runeHeader)
    hud.collector:onLine("  force - 19 weaves remain  light - 28 weaves remain")
    hud.collector:onLine("  divine - 0 weaves remain")
    hud.collector:onLine(">")
    assert(hud.last_state.runes_read_at)
    eq(f.options("shopping","weaves"),nil)
    fire(); eq(f.sent[2],"shop renew divine")
    incoming("The divine rune has been renewed as requested.")
    fire(); eq(f.sent[3],"shop renew force")
    local pending=hud.quick_actions.current.timer.id
    incoming("You don't have enough money to renew that rune!")
    eq(hud.quick_actions:busy(),false); eq(f.timers[pending],nil); eq(#f.sent,3)
    local b=hud:characterReport().shopping.batch
    eq(b.requested,2); eq(b.confirmed,1); eq(b.refused,1)
    f:sendCommand("shop renew light"); eq(b.requested,3)
    hud:onCharacterExit()
    hud:onCharacterEntry("Beta")
    incoming("The light rune has been renewed as requested.")
    eq(hud:characterReport().shopping.totals.renew.count,0)
    eq(hud:characterReport().shopping.batch,nil)
  end)
end)

test("shopping refresh buttons never run together or run on read and aliases stay local",function()
  withRoot(function()
    local hud,f=runtime()
    local alias
    for _,entry in pairs(f.aliases) do if entry.pattern=="^dghud shop(?: (.*))?$" then alias=entry.fn end end
    assert(alias); eq(alias(""),false); eq(#f.sent,0)
    hud:onCharacterEntry("Alpha"); hud.collector:cancelActive(); f.sent={}
    function f.view:showCharacterInsights(page) eq(page,"shopping"); return true end
    assert(alias("want Boots")); assert(alias("find Boots")); assert(alias(""))
    eq(#hud:characterReport().shopping.wanted,1)
    eq(#f.sent,0)
    assert(f.options("shopping","bags")); eq(f.sent[1],"inventory")
    eq(f.options("shopping","weaves"),nil); eq(#f.sent,1)
    hud.collector:cancelActive()
    assert(f.options("shopping","weaves")); eq(f.sent[2],"info magick")
    eq(f.options("shopping","bags"),nil); eq(#f.sent,2)
    hud:shutdown()
  end)
end)

test("startup uses full INFO subjects once and skips incomplete spells without a recovery Enter",function()
  withRoot(function()
    local hud,f=runtime()
    function f:sendCommand(command)
      self.sent[#self.sent+1]=command
      for _,event in pairs(self.events) do
        if event.name=="sysDataSendRequest" then event.fn(event.name,command) end
      end
      return true
    end
    local c=hud.collector
    assert(hud:onCharacterEntry("Tester"))
    for i=1,5 do c:finish(nil) end
    eq(table.concat(f.sent,","),"inventory,stat,info,info religion,info magick,info runespells")
    eq(hud.spells.pending.waiting,1); eq(c.prompt_nudge,nil)
    c:onLine("You have prepared the following corridors...")
    c:onLine("Corridor Name Name Al #cast")
    c:onLine("1 Force fist (fist)[N] 4")
    local late=assert(f.timers[c.timeout]); late()
    eq(f.sent[7],"skill"); eq(c.active.command,"skill"); eq(hud.spells.pending,nil)
    c:onLine(""); late(); eq(#f.sent,7); eq(hud.spells:status().known,false)
    c:onLine("Skill Remain Level"); c:onLine("Clawing 9 2"); c:onLine(">")
    eq(f.sent[8],"info languages"); c:onLine("Current language: Common."); c:onLine(">")
    eq(f.sent[9],"time"); eq(c.snapshot.skills.items[1].name,"Clawing")
    assert(hud:shutdown())
  end)
end)

test("named character entry ends with who all while HUD reattachment only refreshes data",function()
  for _,login in ipairs({true,false}) do
    local hud,f=runtime()
    if login then hud.collector:onLine("Welcome to Dragon's Gate, Tester!")
    else hud:onCharacterEntry() end
    for _,cmd in ipairs({"inventory","stat","info","info religion","info magick","info runespells","skill","info languages","time"}) do
      eq(hud.collector.active.command,cmd)
      if cmd=="info runespells" then
        for _,line in ipairs({"You have prepared the following corridors...","","Corridor   Name Name Al #cast",
            "1 Force fist (fist    )[N] 4",""}) do hud.collector:onLine(line) end
        eq(f.view.state.spells.items[1].alias,"fist")
      else hud.collector:finish(nil) end
    end
    eq(#f.sent,login and 10 or 9)
    eq(table.concat(f.sent,","),"inventory,stat,info,info religion,info magick,info runespells,skill,info languages,time"..(login and ",who all" or ""))
    eq(hud.collector.active,nil)
    hud:shutdown()
  end
end)

test("Tactical refresh and typed tac both reach the HUD before a practice-room prompt",function()
  withRoot(function()
    local hud,f=runtime()
    assert(hud:onCharacterEntry("Dace")); hud.collector:cancelActive()
    assert(hud:setSkillsRunesTab("tactical"))
    local function incoming(line) for _,fn in pairs(f.triggers) do fn(line) end end
    local function outgoing(cmd)
      for _,event in pairs(f.events) do if event.name=="sysDataSendRequest" then event.fn(event.name,cmd) end end
    end
    local sent=#f.sent
    assert(f.options("tactical_refresh"))
    for i=1,2 do
      outgoing("tac")
      incoming("Standing in front of you at 5 UDs, is:")
      incoming(string.rep("practice target, ",7-i).."practice target")
      incoming("Standing in this rank is:")
      incoming("Dace")
      if i==1 then incoming("") else outgoing("q c") end
      local s=f.view.state.tactical
      eq(s.pending,false); eq(#s.ranks,2); eq(s.ranks[1].groups[1].count,8-i)
      eq(s.ranks[2].groups[1].name,"Dace")
    end
    eq(#f.sent,sent+1); eq(f.sent[#f.sent],"tac")
    hud:shutdown()
  end)
end)

test("Character Insights refreshes only from complete personal skill tables",function()
  withRoot(function()
    local hud,f=runtime()
    assert(hud:onCharacterEntry("Dace"));local c=hud.collector;c:cancelActive()
    local function sheet(cmd,value)
      c:onOutgoing(cmd);c:onLine("Skill    Remain Level");c:onLine("Clawing   "..value.."    3");c:onLine(">")
    end
    local sent=#f.sent
    sheet("skill",77)
    hud.insights:onLine("You now feel prepared to train further in Clawing.")
    c.native_skill_arguments=true;sheet("skill Other",0)
    eq(#hud:characterReport().ready_alerts,1);eq(#hud:characterReport().ready_now,0)
    c:onOutgoing("skill");c:onLine("Skill  Remain Level");c:onLine("Clawing   0    3");c:cancelActive()
    eq(#hud:characterReport().ready_alerts,1);eq(#hud:characterReport().skill_changes,0)
    sheet("skill",0)
    local s=hud:characterReport()
    eq(#s.ready_alerts,0);eq(#s.ready_now,1);eq(s.skill_changes[1].used,77)
    eq(#f.sent,sent)
    hud:shutdown()
  end)
end)

test("movement buttons are opt-in, persist with Spells, and stay unchanged if saving fails",function()
  withRoot(function()
    local hud,f=runtime()
    local sent=#f.sent
    function f.view:setMovementButtons(value) self.buttons=value end
    eq(hud:displayPreferences().movement_buttons,false)
    eq(hud:setMovementButtons("yes"),nil)
    assert(f.options("movement_buttons")); eq(f.view.buttons,true); eq(f.saved.movement_buttons,true)
    eq(f.options("skills_runes_tab","spells"),"spells")
    eq(f.saved.movement_buttons,true); eq(f.saved.skills_runes_tab,"spells")
    eq(hud:skillsRunesTab(),"spells")
    f.failure="throw"
    eq(f.options("movement_buttons"),nil);eq(f.view.buttons,true);eq(hud:displayPreferences().movement_buttons,true)
    f.failure=nil
    eq(f.options("movement_buttons"),false);eq(f.view.buttons,false);eq(f.saved.movement_buttons,false)
    eq(f.saved.skills_runes_tab,"spells"); eq(#f.sent,sent)
    hud:shutdown()
  end)
end)

test("manually queued skill, tac, info rune and info mag populate separate sidebar lists",function()
  for _,blanks in ipairs({true,false}) do
    withRoot(function()
      local hud,f=runtime();assert(hud:onCharacterEntry("Tester"));hud.collector:cancelActive()
      local sent=#f.sent
      local function outgoing(cmd)
        for _,event in pairs(f.events) do if event.name=="sysDataSendRequest" then event.fn(event.name,cmd) end end
      end
      local function incoming(line)
        if line=="" and not blanks then return end
        for index=1,f.next do if f.triggers[index] then f.triggers[index](line) end end
      end
      for _,cmd in ipairs({"skill","tac",blanks and "info rune" or "INFO RUNESPELLS",blanks and "info mag" or "INFO MAGICK"}) do outgoing(cmd) end
      for _,line in ipairs({
        "","Skill                     Remain Level","*Sharp Weapons 0 5"," Thrown Weapons 141 5","",
        "Standing in front of you at 4 UDs, is:","practice target, practice target, practice target",
        "Standing in this rank is:","Tester","",
        "You have prepared the following corridors...","","Corridor   Name                 Name       Al #cast",
        "1          Force fist           (fist    )[N] 4",
        "2          Warrior's agility    (or      )[N] 4","",
        "You have the following elemental runes available to you...","",
        "   force       -  62 weaves remain   metal       -  59 weaves remain","",
        "You may use the following modifier runes upon them...","None.",
        "You may use them with the following shapes...","  armor  aura  blast",
        "See INFO RUNESPELLS for memorized corridors."
      }) do incoming(line) end
      local state=f.view.state
      eq(#state.skills.items,2);eq(state.skills.items[2].remain,141)
      eq(#state.tactical.ranks,2);eq(state.tactical.ranks[1].groups[1].count,3)
      eq(#state.spells.items,2);eq(state.spells.items[2].alias,"or");eq(state.spells.items[1].casts,4)
      eq(#state.runes.items,2);eq(state.runes.items[1].remaining,59)
      eq(hud.collector.active,nil);eq(#f.sent,sent)
      hud:onCharacterExit();hud:refresh()
      eq(#f.view.state.spells.items,0);eq(f.view.state.spells.known,false)
      hud:shutdown()
    end)
  end
end)

-- Real event registration order with the silent adapter capability enabled.
local refreshCommands="skills,tac,status,inventory,delay,info,info religion,info runespells,info languages,time,info magick"
local fullCount=#Settings.refreshCommands
local serverTime="Server local time is: Thu Dec 24 18:03:59 2026 PST."
local worldTime="Today is the 47th day of Rina in the year 362. The time is 20:07."
local sessionTime="You have been adventuring for 2 hrs, 54 mins, 37 secs this session."
local function quietRuntime(reload,format,display)
  local f=fake()
  if format then
    function f:replaceSkillOutput(rows) self.changedRows=rows;return true end
  end
  f.clock=200; f.quiet={}; f.hidden={}; f.visible={}; f.reports={}
  function f:reportRefreshResult(ok,message)
    self.reports[#self.reports+1]={ok=ok,message=message,deleted=self.deleted}
  end
  function f:hideRefreshPrompt(source,_,allowVitals)
    assert(source:match("^%s*>%s*$") or allowVitals and require("command_parser").isRefreshVitalsPrompt(source))
    return self:hideRefreshLine(source)
  end
  f.connected=reload==true
  function f:epoch() return self.clock end
  function f:isCharacterActive() return self.connected end
  function f:startClockTimer(fn) self.tick=fn; return 101 end
  function f:stopClockTimer() self.tick=nil end
  function f:event(name,value)
    for id=1,self.next do
      local event=self.events[id]
      if event and event.name==name then event.fn(name,value) end
    end
  end
  function f:sendCommand(cmd)
    self.sent[#self.sent+1]=cmd
    self:event("sysDataSendRequest",cmd)
    return true
  end
  function f:sendRefreshCommand(cmd)
    self.quiet[#self.quiet+1]=cmd
    self:event("sysDataSendRequest",cmd)
    return cmd~=self.fail
  end
  f.addRefreshTrigger=f.addLineTrigger
  function f:hideRefreshLine(line)
    eq(line,self.line); self.hidden[#self.hidden+1]=line; self.deleted=true; return true
  end
  function f:input(line)
    self.deleted=false; self.line=line; self.number=(self.number or 0)+1
    for id=1,self.next do if self.triggers[id] then self.triggers[id](line,self.number) end end
    if not self.deleted then self.visible[#self.visible+1]=line end
    return self.deleted
  end
  function f:advance(n)
    self.clock=self.clock+n; self.tick()
  end
  function f:login()
    self.connected=true; self:input("Welcome to Dragon's Gate, Tester Example!")
  end
  -- Existing timing scenarios use a profile saved at 30s. Pass {} for a fresh profile.
  local hud=runtime({display=display or {auto_refresh_seconds=30}},f)
  return hud,f
end
test("trainall receives trainer lines through Main and retires the reply timer on character exit",function()
  withRoot(function()
    _G.DGHUD={}
    local hud,f=quietRuntime()
    local notes={}
    function f:reportQuickAction(message) notes[#notes+1]=message end
    local function sendQueue()
      assert(hud:runQuickAction("trainall"))
      for _,line in ipairs({"Skill Remain Level","*Dodging 0 1","*Shield Use 0 1","*Channeling 0 2",">"}) do f:input(line) end
      for i=1,2 do
        local id=hud.quick_actions.current.timer.id
        local fn=f.timers[id]; f.timers[id]=nil; fn()
        if i==1 then f:input("You step forward and speak with a trainer..."); f:input("We do not offer that skill here.") end
      end
    end
    sendQueue()
    eq(table.concat(f.sent,","),"skill,train raise 7,train raise 41")
    f:input("There you are given advanced instruction in the Channeling skill until your return.")
    eq(notes[3],"trainall finished. 2 sent, 1 successful, 1 refused, 0 unanswered.")
    sendQueue()
    local id=hud.quick_actions.current.timer.id
    local stale=f.timers[id]
    f:input("Dragon's Gate Menu")
    eq(f.timers[id],nil); eq(hud.quick_actions:busy(),false)
    stale(); eq(#notes,6); assert(notes[6]:find("character changed",1,true))
    assert(hud:shutdown())
  end)
end)
local quietLines={
  "Skill                     Remain Level"," Biting   749  5","*Dodging   0   1","",
  "Standing in front of you at 3 UDs, is:","practice target, practice target, practice target",
  "Standing in this rank is:","Tester",
  "Body Armor: 4%.","","OR:  33  DR: 97  Move Rate: 9/9 UDs  Dam Bonus: Good/None  Stance: Aggressive","",
  "You are towards the back of the area at 3 UDs from center!","",
  "You are still protected by the 80 hour novice protection.","","  ::: Equipment Readied :::","",
  "  A wooden boomerang.","","Items equipped:","","  A wooden boomerang [1.1 lb] (right hand)","",
  "Items carried:","","  Some tin armor [22.0 lbs]","","You have 59 silver pieces and 0 gold pieces.",
  "You are carrying a total net worth of 59 silver.","","Your inventory totals 23.1 lbs.","","You have 3 second(s) remaining!","",
  [[You are Tester Example, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.  You are 7'0" and weigh 247 lbs.  You are ]],
  "thirsty.","","HP: 213 of 213  Ftg:  39 of  80  Carry: 23.1 of 365.0 lbs.","",
  " Str   Int   Wis   Dex   Agi   Con   Cha   Wil   Pre   Per   Luk","Excel Good  Great Super Great Excel Good  Great Good  Great Excel ","",
  "Use: INFO <subject> for more info.","(Valid subjects: RELIGION, MAGICK, LANGUAGES, MARTIALARTS, MONEY, RUNESPELLS, TITLES, DISGUISE, PSIONICS)","",
  "You are a Devoted follower of Unknown.","","You have earned 40000 favors.","","You are Balanced within your Entropic alignment.","",
  "You have prepared the following corridors...","","Corridor   Name                 Name       Al #cast",
  "1          Force fist           (fist    )[N] 4","2          Warrior's agility    (or      )[N] 4","",
  "Current language: Monitanian.","","Known languages:","","  Monitanian","",
  serverTime,"",worldTime,"",sessionTime,"",
  "You have the following elemental runes available to you...","",
  "   force       -  62 weaves remain   metal       -  59 weaves remain","",
  "You may use the following modifier runes upon them...","","None.","","You may use them with the following shapes...","",
  " armor       aura        burst       chant       fist        shield     "," strike     ","",
  "See INFO RUNESPELLS for memorized corridors."
}
test("account sheets consume only the completed character refresh and scoped room and vitals events without sending commands",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f:login()
    for _,line in ipairs(quietLines) do f:input(line) end
    local a=hud.sheets.active.parts
    eq(#a.skills.rows,2);eq(#a.spells.rows,2);eq(#a.runes.rows,2)
    eq(#a.gear.rows,1);eq(#a.pack.rows,1);eq(a.wallet.rows[1][2],"0 gold  ·  59 silver")
    eq(a.stance.rows[1][2],"Aggressive");eq(#a.attributes.rows,11);eq(a.faith.rows[3][2],"40000")
    f.gmcp={Char={Status={name="Other"},Vitals={hp=1,hp_max=100}},Room={Info={name="Bank",num=66}}}
    f:event("gmcp.Char.Vitals");eq(a.hp.rows[1][2],"213 / 213")
    f.gmcp.Char.Status.name="Tester";f:event("gmcp.Char.Vitals");eq(a.hp.rows[1][2],"1 / 100")
    f:event("gmcp.Room.Info");eq(a.room.rows[1][1],"Bank  #66")
    f:input("You approach a teller and quietly request your safety deposit box...")
    f:input("The teller hands you a closed steel box.")
    f:event("sysDataSendRequest","l in box")
    f:input("Inside the open steel box you see a blue cloak.")
    eq(a.box66.rows[2][1],"a blue cloak")
    eq(table.concat(f.quiet,","),refreshCommands);eq(table.concat(f.sent,","),"who all")
    f:input("Dragon's Gate Menu")
    eq(hud.sheets.active,nil);eq(a.exit.rows[1][1],"Bank  #66")
    hud:shutdown()
  end)
end)
test("Barbarian Berserk updates the HUD and Account Info on quiet refresh and manual status stays visible",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f:login()
    for _,line in ipairs(quietLines) do
      local row,n=line:gsub("Stance: Aggressive","Stance: BERSERK!")
      local hidden=f:input(row)
      if n>0 then assert(hidden) end
    end
    eq(f.view.state.combat.stance,"Berserk");eq(hud.sheets.active.parts.stance.rows[1][2],"Berserk")
    eq(f:input("Attack strategy set to: Normal"),false)
    eq(f.view.state.combat.stance,"Normal")
    f:sendCommand("status")
    eq(f:input("Stance: BERSERK!"),false)
    eq(f.view.state.combat.stance,"Berserk");f:input(">")
    eq(f:input("Stance: Defensive"),false);eq(f.view.state.combat.stance,"Defensive")
    assert(hud:shutdown())
  end)
end)

test("quiet login and refresh batch all eleven reads once and preserve unrelated lines",function()
  for _,mode in ipairs({"plain","no blanks","prompts"}) do
    withRoot(function()
      local hud,f=quietRuntime()
      f:advance(90); eq(#f.quiet,0)
      f:login(); f:login()
      eq(table.concat(f.quiet,","),refreshCommands); eq(table.concat(f.sent,","),"who all")
      eq(hud.collector.active,nil); eq(hud.collector.prompt_nudge,nil); eq(hud.roundtime_check.pending[1],nil)
      assert(not hud:runQuickAction("trainall")); assert(not hud:runQuickAction("shoprenewall"))
      eq(f:input(""),true)
      for _,line in ipairs(quietLines) do
        if line=="Items equipped:" then
          for _,extra in ipairs({'Friend says, "Hello!"',"You throw your simple wooden boomerang at the practice target!","[3 sec. delay]","I don't see what you are referring to."}) do
            eq(f:input(extra),false)
          end
        end
        if line~="" or mode~="no blanks" then
          local hidden=f:input(line)
          if line~="" then assert(hidden,"unexpected visible line "..line) end
          if mode=="prompts" and line=="" then f:input(">") end
        end
      end
      eq(hud.quiet_refresh.active,nil)
      local s=f.view.state
      eq(#s.skills.items,2); eq(#s.tactical.ranks,2); eq(s.tactical.ranks[1].groups[1].count,3)
      eq(s.combat.stance,"Aggressive"); eq(s.combat.or_rating,33); eq(#s.equipment.items,1)
      eq(#s.inventory.items,2); eq(s.vitals.roundtime,3); eq(s.character.physical.age,28)
      eq(s.character.favors,40000); eq(s.character.religion,"Devoted"); eq(s.character.language,"Monitanian")
      eq(s.clock.game_time,"8:07 PM");eq(s.clock.period,"Night")
      eq(#s.spells.items,2); eq(s.spells.items[2].alias,"or"); eq(#s.runes.items,2); eq(s.runes.items[1].remaining,59)
      eq(f:input(""),true); eq(f:input("You notice 19 adventurers."),false); eq(f:input("With a crash, everything it was carrying falls to the ground before you."),false)
      eq(f:input(">"),false); eq(#f.sent,1)
      f:advance(29); eq(#f.quiet,fullCount); f:advance(1); eq(#f.quiet,2*fullCount)
      for _,v in ipairs(quietLines) do
        if v=="You have 3 second(s) remaining!" then eq(f:input("You may act at any time!"),true)
        else f:input(v) end
      end
      eq(f.view.state.vitals.roundtime,0)
      assert(hud:refreshCharacterData()); eq(#f.quiet,3*fullCount)
      eq(table.concat(f.quiet,","),table.concat({refreshCommands,refreshCommands,refreshCommands},","))
      eq(#f.sent,1); f:input("Dragon's Gate Menu"); f:advance(32); eq(#f.quiet,3*fullCount)
      assert(hud:shutdown())
    end)
  end
end)
test("quiet timer survives missing footer and skips work in progress, exit and disconnect",function()
  withRoot(function()
    local hud,f=quietRuntime(true);eq(#f.quiet,fullCount);eq(#f.sent,0)
    f:input("Skill Remain Level"); f:input("Swimming 12 2")
    f:advance(11);eq(hud.quiet_refresh.active,nil);eq(#f.sent,0)
    eq(f:input("Swimming 12 2"),false)
    f:sendCommand("SKILL"); f:advance(19); eq(#f.quiet,fullCount)
    for _,v in ipairs({"Skill Remain Level","Swimming 12 2",">"}) do eq(f:input(v),false) end
    eq(f.view.state.skills.items[1].remain,12)
    f:advance(30);eq(#f.quiet,2*fullCount)
    f:event("sysDisconnectionEvent"); f:advance(90); eq(#f.quiet,2*fullCount)
    eq(f:input("Skill Remain Level"),false)
    f:login();eq(#f.quiet,3*fullCount);eq(f.sent[#f.sent],"who all")
    local late=f.tick;assert(hud:shutdown());late();eq(#f.quiet,3*fullCount)
  end)
end)
test("manual commands stay visible during quiet requests and full spellings update individually",function()
  for _,cmd in ipairs({"skill","SKILLS","tac","STATUS","stat","inventory","delay","info","info religion","info language","info rune","info magick"}) do
    withRoot(function()
      local hud,f=quietRuntime(true)
      f:sendCommand(cmd)
      local row=({skill="Skill Remain Level",SKILLS="Skill Remain Level",tac="Standing in this rank is:",
        STATUS="Body Armor: 4%.",stat="Body Armor: 4%.",inventory="Items equipped:",delay="You have 3 second(s) remaining!",
        info="You are Tester Example, a character.",["info religion"]="You are a Devoted follower of Unknown.",
        ["info language"]="Current language: Common.",["info rune"]="You have prepared the following corridors...",["info magick"]="You have the following elemental runes available to you..."})[cmd]
      eq(f:input(row),false);eq(#f.sent,1);eq(f.sent[1],cmd)
      if cmd=="SKILLS" then
        eq(f:input("Biting 11 5"),false);eq(f:input(">"),false);eq(f.view.state.skills.items[1].remain,11)
      elseif cmd=="STATUS" then
        eq(f:input("OR:  33  DR: 97  Move Rate: 9/9 UDs  Dam Bonus: Good/None  Stance: Frenzied"),false)
        f:input(">");eq(f.view.state.combat.stance,"Frenzied")
      end
      assert(hud:shutdown())
    end)
  end
end)

local function groupReply(f,skip)
  for _,line in ipairs(quietLines) do if not skip or not skip(line) then f:input(line) end end
end
local packHeading="Inside the open large leather backpack you see "
local function packReply(f,first,second)
  groupReply(f,function(row)
    if row:find("Some tin armor",1,true) then
      eq(f:input("  "..(first or "An open large leather backpack").." [22.0 lbs]"),true)
      if second then eq(f:input("  An open large leather backpack [0.8 lb]"),true) end
      return true
    end
  end)
  f:advance(1)
end
test("login, timer and refresh read only the first open backpack and commit complete replies",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();packReply(f,nil,true)
    eq(f.quiet[fullCount+1],"look in backpack");eq(#f.quiet,fullCount+1)
    eq(f:input("[sent] look in backpack"),true)
    eq(f:input('Someone says, "Backpack!"'),false)
    eq(f:input(packHeading.."a broken leather mail, a broken leather mail, a damaged"),true)
    eq(h.last_state.inventory.backpack,nil)
    eq(f:input("bone shield, a secia"),true)
    eq(f:input("leaf, and a wooden torch."),true)
    eq(f:input(">"),true)
    local inv=h.last_state.inventory
    eq(#inv.items,3);eq(inv.total_weight,23.1)
    eq(#inv.backpack.items,5);eq(inv.backpack.items[3].name,"a damaged bone shield")
    eq(inv.backpack.items[4].name,"a secia leaf")
    f:advance(29);packReply(f)
    eq(f.quiet[#f.quiet],"look in backpack");eq(#f.quiet,2*(fullCount+1))
    eq(f:input(packHeading.."some hard rations and a large waterskin."),true)
    eq(#h.last_state.inventory.backpack.items,2)
    eq(h.collector:restartRefresh(),true);packReply(f)
    eq(f:input("There is nothing inside that."),true)
    eq(#h.last_state.inventory.backpack.items,0)
    h:onCharacterExit();h:refresh()
    eq(h.last_state.inventory.backpack,nil)
    h:shutdown()
  end)
end)
test("bell-prefixed quiet backpack replies are captured without hiding manual looks or warnings",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();packReply(f)
    f:sendCommand("invoke 1 at target")
    eq(f:input("* Type-ahead queue full.  Command not processed."),false)
    eq(f:input("\7"..packHeading.."a pelt, a pelt, a pelt, and a buckler."),true)
    local inv=h.last_state.inventory
    eq(#inv.backpack.items,4);eq(inv.backpack.items[4].name,"a buckler")
    f:advance(5) -- queue rejection cooldown before the next background read
    assert(h:refreshCharacterData());packReply(f)
    eq(f:input("\27[32m\7\7"..packHeading.."a broken bone shield and a wooden"),true)
    eq(f:input("\7boomerang.\27[0m"),true)
    local saved=h.last_state.inventory.backpack
    eq(saved.items[2].name,"a wooden boomerang")
    assert(h:refreshCharacterData());packReply(f)
    f:sendCommand("l in 2 back")
    eq(f:input("\7"..packHeading.."a second bag."),false)
    eq(h.last_state.inventory.backpack,saved)
    assert(h:shutdown())
  end)
end)

test("smart refresh verifies the first pack under sustained combat and reuses unchanged results",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{auto_refresh_seconds=15,smart_refresh=true,refresh_profile="Normal"})
    local q=h.quiet_refresh
    local function reply()
      local wanted=q.active.wanted
      assert(wanted.inventory)
      local omit=false
      groupReply(f,function(row)
        if row:find("^You are a Devoted") then omit=not wanted["info religion"] end
        if row:find("^You have prepared") then omit=not wanted["info runespells"] end
        if row:find("^Current language") then omit=false end
        if row:find("Some tin armor",1,true) then
          eq(f:input("  An open large leather backpack [78.3 lbs]"),true)
          return true
        end
        return omit
      end)
    end
    local swing="The 8th novice mercenary swings a short wooden sword at you!"
    f:login();eq(f:input(swing),false);reply()
    local sent={}
    for i=1,66 do
      if i%2==0 then eq(f:input(swing),false) end
      local before=#f.quiet
      f:advance(1)
      if #f.quiet>before then
        if f.quiet[#f.quiet]=="look in backpack" then
          eq(#f.quiet,before+1)
          sent[#sent+1]=i
          eq(f:input(packHeading.."a broken iron shield, a broken copper armor, a copper armor, a small lantern, a short iron rapier, a wooden "),true)
          eq(f:input("torch, a jagged quartz rock, a short iron mace, and a bloody hound leg."),true)
          local items=h.last_state.inventory.backpack.items
          eq(#items,9);eq(items[1].name,"a broken iron shield");eq(items[6].name,"a wooden torch")
        else reply() end
      end
    end
    eq(table.concat(sent,","),"3")
    h:shutdown()
  end)
end)
test("another script inspecting a spare delays an unsent check without supplying its contents",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{auto_refresh_seconds=0})
    f:login();packReply(f)
    eq(f:input(packHeading.."a damaged iron shield."),true)
    local prior=h.last_state.inventory.backpack
    eq(h.collector:restartRefresh(),true)
    groupReply(f,function(row)
      if row:find("Some tin armor",1,true) then f:input("  An open large leather backpack [22.0 lbs]");return true end
    end)
    f:sendCommand("look in back")
    eq(f:input(packHeading.."a wooden torch."),false)
    f:advance(3);f:sendCommand("l in 2 backpack")
    eq(f:input(packHeading.."a broken bone shield."),false)
    f:advance(9)
    eq(f.quiet[#f.quiet],"info magick")
    eq(h.last_state.inventory.backpack,prior)
    f:advance(1);eq(f.quiet[#f.quiet],"look in backpack")
    eq(f:input(packHeading.."a broken iron shield."),true)
    eq(h.last_state.inventory.backpack.items[1].name,"a broken iron shield")
    local count=#f.quiet
    f:sendCommand("look in backpack");eq(f:input(packHeading.."a dagger."),false)
    f:advance(12);eq(#f.quiet,count)
    eq(h.last_state.inventory.backpack.items[1].name,"a broken iron shield")
    h:shutdown()
  end)
end)
test("a competing report only disqualifies its own section for a backpack read",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();f:sendCommand("delay");packReply(f)
    eq(f.quiet[#f.quiet],"look in backpack")
    eq(f:input(packHeading.."a copper armor."),true)
    local count=#f.quiet
    assert(h.collector:restartRefresh());f:sendCommand("inventory")
    groupReply(f,function(row)
      if row:find("Some tin armor",1,true) then f:input("  An open large leather backpack [22.0 lbs]");return true end
    end)
    f:advance(4);eq(#f.quiet,count+fullCount)
    eq(h.last_state.inventory.backpack.items[1].name,"a copper armor")
    h:shutdown()
  end)
end)
test("a first backpack timeout gives a retry hint and refresh can recover",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();packReply(f)
    f:advance(10)
    assert(h.last_state.inventory.backpack.note:find("dghud refresh",1,true))
    eq(f:input(packHeading.."a dagger."),false)
    assert(h.collector:restartRefresh());packReply(f)
    eq(f:input(packHeading.."a bone shield."),true)
    eq(h.last_state.inventory.backpack.items[1].name,"a bone shield")
    eq(h.last_state.inventory.backpack.note,nil)
    h:shutdown()
  end)
end)
test("manual unnumbered, numbered and overlapping looks cannot replace a HUD backpack",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();packReply(f)
    eq(f:input(packHeading.."a broken bone shield."),true)
    local prior=h.last_state.inventory.backpack
    for _,cmd in ipairs({"look in backpack","l in 2 back","LOOK   IN   2 BACKPACK","look in pouch"}) do
      f:sendCommand(cmd)
      eq(f:input(packHeading.."a wooden torch."),false)
      eq(f:input("There is nothing inside that."),false)
      eq(f:input(">"),false)
      eq(h.last_state.inventory.backpack,prior)
    end
    eq(h.collector:restartRefresh(),true);packReply(f)
    eq(f.quiet[#f.quiet],"info magick")
    f:advance(11)
    eq(f.quiet[#f.quiet],"look in backpack")
    eq(h.last_state.inventory.backpack,prior)
    eq(f:input(packHeading.."a bone shield,"),true)
    f:sendCommand("look in 2 backpack")
    eq(f:input("and a wooden torch."),false)
    eq(f:input(packHeading.."a damaged iron helm."),false)
    eq(h.last_state.inventory.backpack,prior)
    f:advance(11)
    eq(h.collector:restartRefresh(),true);groupReply(f,function(row)
      if row:find("Some tin armor",1,true) then f:input("  An open large leather backpack [22.0 lbs]");return true end
    end)
    f:sendCommand("look in backpack");f:advance(1)
    eq(f.quiet[#f.quiet],"info magick")
    eq(f:input(packHeading.."a broken sword."),false)
    eq(h.last_state.inventory.backpack,prior)
    h:shutdown()
  end)
end)
test("no guessing or opening a closed backpack, no fallback to a second bag and no manual inventory probes",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();packReply(f)
    eq(f:input(packHeading.."a broken copper armor."),true)
    eq(h.collector:restartRefresh(),true);packReply(f,"A closed large leather backpack",true)
    eq(f.quiet[#f.quiet],"info magick");eq(#h.last_state.inventory.backpack.items,0)
    eq(h.last_state.inventory.backpack.note,"Backpack is closed.")
    eq(h.collector:restartRefresh(),true);groupReply(f);f:advance(1)
    eq(h.last_state.inventory.backpack.note,"No backpack in inventory.")
    local n=#f.quiet
    f:sendCommand("inventory")
    for _,row in ipairs({"Items equipped:","Items carried:","  An open large leather backpack [1.0 lb]",
        "Your inventory totals 1.0 lb.",">"}) do eq(f:input(row),false) end
    f:advance(2);eq(#f.quiet,n)
    h:shutdown()
  end)
end)
test("timed out, interrupted and failed look replies leave the last good backpack alone and rest blocks reads",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{auto_refresh_seconds=0})
    f:login();packReply(f)
    eq(f:input(packHeading.."a broken bone shield."),true)
    local prior=h.last_state.inventory.backpack
    eq(h.collector:restartRefresh(),true);packReply(f)
    eq(f:input(packHeading.."a bone shield,"),true)
    eq(f:input("You tend your wounds."),false)
    eq(f:input("and a leather mail."),false)
    eq(h.last_state.inventory.backpack,prior)
    eq(h.collector:restartRefresh(),true);packReply(f)
    f:advance(11);eq(f:input(packHeading.."a damaged mace."),false)
    eq(h.last_state.inventory.backpack,prior)
    f.fail="look in backpack"
    eq(h.collector:restartRefresh(),true);packReply(f)
    eq(f:input(packHeading.."a dagger."),false);eq(h.last_state.inventory.backpack,prior)
    f.fail=nil
    eq(h.collector:restartRefresh(),true)
    groupReply(f,function(row)
      if row:find("Some tin armor",1,true) then f:input("  An open large leather backpack [22.0 lbs]");return true end
    end)
    f:sendCommand("rest");f:input("You settle in to rest.");f:advance(1)
    eq(f.quiet[#f.quiet],"info magick")
    h:shutdown()
  end)
end)
test("inventory repair keeps the last good condition list until a completed empty report replaces it",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    f:login();groupReply(f)
    f:sendCommand("inventory")
    f:input("Items equipped:");f:input("  A damaged leather mail [1.1 lbs] (body armor)")
    f:input("Items carried:");f:input("  A broken leather mail [1.1 lbs]")
    f:input("Your inventory totals 2.2 lbs.");f:input(">")
    local items=f.view.state.inventory.items
    eq(#items,2);eq(items[1].name,"A damaged leather mail");eq(items[2].name,"A broken leather mail")
    f:sendCommand("inventory");f:input("Items equipped:");f:input("Items carried:")
    eq(f.view.state.inventory.items,items)
    f:input("Your inventory totals 0.0 lbs.");f:input(">")
    eq(#f.view.state.inventory.items,0)
    assert(h:shutdown())
  end)
end)
test("a visible empty shop report refreshes the Repair tab without sending any commands",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{})
    f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={hp=10,hp_max=10}},
      Room={Info={num=1633,name="The Hammer and Anvil"}}}
    f:login();groupReply(f)
    f.view.inventory_active="repair"
    f:input("The smithy accepts your 4gp+90sp and takes your copper armor to repair it.  Return in 1 day and 6 hours to pick it up.")
    eq(#f.view.state.inventory.repairs,1)
    local count,quiet=#f.sent,#f.quiet
    local prev=f.view.state
    f:sendCommand("shop claim")
    for _,s in ipairs({"You step forward and speak with the proprietor...","",
        "You have nothing waiting to be claimed at this shop.",">"}) do eq(f:input(s),false) end
    assert(f.view.state~=prev)
    eq(#f.view.state.inventory.repairs,0);eq(f.view.state.inventory.repair_history.spent,490)
    eq(#f.sent,count+1);eq(#f.quiet,quiet)
    assert(h:shutdown())
  end)
end)

test("inventory repair captures a visible shop claim without hiding or confusing a second equipped copy",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{})
    f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={hp=10,hp_max=10}},
      Room={Info={num=1633,name="The Hammer and Anvil"}}}
    f:login();groupReply(f)
    local count=#f.sent
    f:sendCommand("shop claim")
    for _,s in ipairs({"You step forward and speak with the proprietor...","",
      "You can claim your leather mail in 1 hr, 57 mins, 58 secs.",">"}) do eq(f:input(s),false) end
    local ticket=assert(f.view.state.inventory.repairs[1])
    eq(ticket.due,h.server_time:now()+7078);eq(ticket.room,1633)
    f:sendCommand("inv")
    for _,s in ipairs({"Items equipped:","  A damaged leather mail [8.4 lbs] (body armor)",
        "Items carried:","Your inventory totals 8.4 lbs.",">"}) do eq(f:input(s),false) end
    eq(f.view.state.inventory.items[1].name,"A damaged leather mail")
    eq(f.view.state.inventory.repairs[1],ticket);eq(#f.sent,count+2)
    assert(h:shutdown())
  end)
end)
test("the Repair tab removes each confirmed shop pickup immediately without extra fees or game commands",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{})
    f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={hp=10,hp_max=10}},
      Room={Info={num=1633,name="The Hammer and Anvil"}}}
    f:login();groupReply(f)
    local inv=function() return f.view.state.inventory end
    for _,item in ipairs({"leather mail","leather mail","bone shield"}) do
      f:input("The smithy accepts your 5sp and takes your "..item.." to repair it. Return in 1 sec to pick it up.")
    end
    eq(#inv().repairs,3)
    f:advance(1)
    local n=#f.sent
    f:sendCommand("shop claim")
    eq(f:input("You step forward and speak with the proprietor..."),false)
    eq(f:input(""),false)
    eq(f:input("You claim your leather mail."),false);eq(#inv().repairs,2)
    eq(f:input("You claim your leather mail."),false);eq(#inv().repairs,1)
    eq(inv().repairs[1].name,"bone shield")
    eq(f:input("You claim your bone shield."),false);eq(#inv().repairs,0)
    eq(#f.sent,n+1);eq(inv().repair_history.count,3);eq(inv().repair_history.spent,15)
    assert(h:shutdown())
  end)
end)
test("inventory quiet refresh clears missing gear, retains smithy orders and syncs server TIME immediately",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{})
    f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={hp=10,hp_max=10}},
      Room={Info={num=1633,name="The Hammer and Anvil"}}}
    local sample="Server local time is: Sat Dec 26 04:56:38 2026 PST."
    f:login()
    groupReply(f,function(line)
      if line==serverTime then
        eq(f:input(sample),true);eq(h.server_time:now(),1798289798);return true
      elseif line:find("A wooden boomerang [",1,true) then
        eq(f:input("  A damaged bone shield [1.1 lb] (shield arm)"),true);return true
      elseif line:find("Some tin armor",1,true) then
        eq(f:input("  A broken leather mail [22.0 lbs]"),true);return true
      end
    end)
    local inv=f.view.state.inventory
    eq(#inv.items,2);eq(inv.items[1].name,"A damaged bone shield");eq(inv.items[2].name,"A broken leather mail")
    eq(f:input("The smithy accepts your 5gp+56sp and takes your leather mail to repair it.  Return in 13 hours to pick it up."),false)
    local order=f.view.state.inventory.repairs[1]
    eq(order.room,1633);eq(order.due,1798336598)
    f.gmcp.Room.Info={num=10539,name="Academy Pawn"}
    f:advance(60)
    groupReply(f,function(line)
      if line==serverTime then eq(f:input(sample:gsub("04:56:38","04:57:42")),true);return true end
    end)
    eq(h.server_time:now(),1798289862)
    inv=f.view.state.inventory
    eq(#inv.items,2);eq(inv.items[1].name,"A wooden boomerang");eq(inv.items[2].name,"Some tin armor")
    eq(inv.repairs[1],order);eq(order.shop,"The Hammer and Anvil");eq(order.due,1798336598)
    f:sendCommand("time");eq(f:input(sample:gsub("04:56:38","17:56:38")),false)
    eq(f:input(worldTime),false);eq(f:input(sessionTime),false)
    eq(order.ready,true)
    local n=#f.sent
    f.options("repair_collected",order)
    eq(#f.view.state.inventory.repairs,0);eq(#f.sent,n)
    h:onCharacterExit();eq(#f.view.state.inventory.items,0)
    assert(h:shutdown())
  end)
end)
local function runeShop()
  local h,f=quietRuntime()
  f.gmcp={Char={Status={name="Tester",class="RuneMage"},Vitals={hp=10,hp_max=10}}}
  f:login();groupReply(f)
  local store={writes=0,values={}}
  function store:load(name,class)
    eq(name,"tester");eq(class,"runemage");return self.values
  end
  function store:save(name,class,values)
    eq(name,"tester");eq(class,"runemage");self.writes=self.writes+1;self.values=values;return true
  end
  h.rune_learning.store=store
  return h,f,store
end
test("classless Dragon renewals survive reload and only a fresh deficit costs coins",function()
  withRoot(function()
    local h,f,store=runeShop()
    f.gmcp.Char.Status={name="Tester",race="Dragon",class="None"}
    function store:load(name,class)
      eq(name,"tester");eq(class,"dragon");return self.values
    end
    function store:save(name,class,values)
      eq(name,"tester");eq(class,"dragon");self.values=values;return true
    end
    local function report(vigor)
      f:input(runeHeader)
      f:input(" dragon - 100 weaves remain   vigor - "..vigor.." weaves remain")
      f:input(runeFooter);f:input(">")
    end
    assert(h:runQuickAction("shoprenewall"));report(39)
    for _,rune in ipairs({"dragon","vigor"}) do
      fireRenewal(h,f);eq(f.sent[#f.sent],"shop renew "..rune)
      f:input("You step forward and speak with the proprietor...")
      f:input("The RuneMage accepts your 9sp and presses a glowing tube against the rune.  There is a slight stinging sensation and then the tube is removed.")
      f:sendCommand("info runespell");f:sendCommand("info magic")
      f:input("The "..rune.." rune has been renewed as requested.")
      f:input(">");f:input("You have prepared the following corridors...");f:input(">")
      report(rune=="vigor" and 100 or 39)
    end
    -- The last INFO was requested before the receipt. A later fresh
    -- report is required to learn that last rune.
    f:advance(3);eq(f.quiet[fullCount+1],"info magick");report(100)
    eq(store.values.dragon,100);eq(store.values.vigor,100)
    h.rune_learning:reset();f.gmcp.Char.Status.class=nil
    local before=#f.sent
    assert(h:runQuickAction("shoprenewmissing"));report(100)
    eq(#f.sent,before+1);eq(f.sent[#f.sent],"info magick");eq(h.quick_actions:busy(),false)
    assert(h:runQuickAction("shoprenewmissing"));report(98)
    fireRenewal(h,f);eq(f.sent[#f.sent],"shop renew vigor");eq(h.quick_actions:busy(),false)
    assert(h:shutdown())
  end)
end)
test("shoprenewmissing reports a missing identity only once and sends nothing",function()
  withRoot(function()
    local h,f=runeShop()
    local notes={}
    function f:reportQuickAction(message) notes[#notes+1]=message end
    function f:reportCommandError(message) notes[#notes+1]=message end
    f.gmcp.Char.Status.class=nil
    local before=#f.sent
    for _,entry in pairs(f.aliases) do
      if entry.pattern=="^(?i:shoprenewmissing)$" then assert(not entry.fn()) end
    end
    eq(#notes,1);eq(#f.sent,before);eq(h.quick_actions:busy(),false)
    assert(h:shutdown())
  end)
end)
test("shoprenewmissing learns only confirmed rune maxima in one quiet check and spends only on a fresh deficit",function()
  withRoot(function()
    local h,f,store=runeShop()
    local due=h.quiet_refresh.due
    assert(h:runQuickAction("shoprenewall"))
    f:input(runeHeader);f:input(" force - 1 weave remain   metal - 59 weaves remain")
    f:input(" war - 2 weaves remain");f:input(">")
    fireRenewal(h,f);eq(f.sent[#f.sent],"shop renew force")
    f:input("The force rune has been renewed as requested.")
    f:advance(1);eq(#f.quiet,fullCount)
    fireRenewal(h,f);eq(f.sent[#f.sent],"shop renew metal")
    f:advance(1);eq(#f.quiet,fullCount)
    fireRenewal(h,f);eq(f.sent[#f.sent],"shop renew war")
    f:input("The war rune has been renewed as requested.")
    f:advance(1);eq(#f.quiet,fullCount+1);eq(f.quiet[fullCount+1],"info magick")
    eq(f:input(runeHeader),true)
    eq(f:input(" force - 100 weaves remain   metal - 59 weaves remain"),true)
    eq(f:input(" war - 65 weaves remain"),true)
    eq(store.writes,0);eq(f:input(runeFooter),true)
    eq(store.writes,1);eq(store.values.force,100);eq(store.values.war,65);eq(store.values.metal,nil)
    eq(h.quiet_refresh.due,due)
    f:advance(2);eq(#f.quiet,fullCount+1)
    h.rune_learning:reset()
    assert(h:runQuickAction("shoprenewmissing"))
    f:input(runeHeader);f:input(" force - 99 weaves remain   metal - 0 weaves remain")
    f:input(" war - 65 weaves remain");f:input(">")
    fireRenewal(h,f);eq(f.sent[#f.sent],"shop renew force");eq(h.quick_actions:busy(),false)
    assert(h:shutdown())
  end)
end)
test("shoprenewmissing never pays again after a failed maximum update or ambiguous report",function()
  withRoot(function()
    local h,f,store=runeShop()
    store.values={force=100,["cure-all"]=100}
    function store:save() return nil,"disk full" end
    f:sendCommand("shop renew force");f:input("The force rune has been renewed as requested.")
    assert(h:runQuickAction("shoprenewmissing"))
    f:input(runeHeader);f:input(" force - 65 weaves remain");f:input(">")
    eq(h.quick_actions:busy(),false)
    assert(h:runQuickAction("shoprenewmissing"))
    f:input(runeHeader);f:input(" force - 65 weaves remain");f:input(">")
    eq(h.quick_actions:busy(),false)
    assert(h:runQuickAction("shoprenewmissing"))
    f:input(runeHeader);f:input(" cure-all - 1 weave remain   cure all - 1 weave remain")
    f:input(modifierHeading);f:input(runeFooter);f:input(">")
    eq(h.quick_actions:busy(),false);eq(#f.sent,5)
    assert(h:shutdown())
  end)
end)
test("a confirmed manual implant or renewal can use a visible self report without duplicate checks",function()
  withRoot(function()
    local h,f,store=runeShop()
    f:sendCommand("shop implant war")
    f:input("The war rune has been implanted as requested.")
    f:sendCommand("shop renew force")
    f:input("The force rune has been renewed as requested.")
    f:sendCommand("info magick")
    eq(f:input(runeHeader),false)
    eq(f:input(" war - 65 weaves remain   force - 100 weaves remain"),false)
    f:input(">")
    f:advance(2);eq(#f.quiet,fullCount)
    eq(store.writes,1);eq(store.values.force,100);eq(store.values.war,65)
    assert(h:shutdown())
  end)
end)
test("a rejected, interrupted, incomplete or unsolicited renewal never teaches a cap or retries a purchase",function()
  withRoot(function()
    local h,f,store=runeShop()
    f:input("The force rune has been renewed as requested.")
    f:sendCommand("shop renew war");f:input("You don't have enough money to renew that rune!")
    f:advance(2);eq(#f.quiet,fullCount)
    f:sendCommand("shop renew force");f:input("The force rune has been renewed as requested.")
    f:sendCommand("cast force");f:advance(2);eq(#f.quiet,fullCount)
    f:sendCommand("shop renew metal");f:input("The metal rune has been renewed as requested.")
    f:advance(2);eq(#f.quiet,fullCount+1)
    f:input(runeHeader);f:input(" metal - 97 weaves remain")
    f:advance(11);f:advance(1);eq(store.writes,0);eq(#f.quiet,fullCount+1);eq(#f.sent,5)
    assert(h:shutdown())
  end)
end)
test("refresh announces only a fully read login or button response, never the timer",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login(); eq(#f.reports,0); groupReply(f)
    eq(#f.reports,1); eq(f.reports[1].ok,true); eq(f.reports[1].deleted,true)
    eq(f:input("You notice 8 adventurers."),false);eq(f:input(">"),false)
    f:advance(30); groupReply(f);eq(#f.reports,1)
    for i=1,fullCount do eq(f:input(i%2==0 and "> " or ">"),true) end
    eq(f:input(">"),false)
    assert(h:refreshCharacterData()); eq(#f.reports,1); groupReply(f)
    eq(#f.reports,2); eq(f.reports[2].ok,true)
    eq(f:input(">look"),false); eq(f:input(">"),false)
    assert(h:shutdown())
  end)
end)
test("refresh errors identify missing data or failed send, ignore stale snapshots, and preserve quiet retries",function()
  withRoot(function()
    local h,f=quietRuntime(); f:login(); groupReply(f)
    assert(h:refreshCharacterData())
    groupReply(f,function(s) return s:find("second(s)",1,true) or s:find("corridors...",1,true) end)
    eq(#f.reports,2);eq(f.reports[2].ok,false)
    assert(f.reports[2].message:find("DELAY") and f.reports[2].message:find("INFO RUNESPELLS"))
    eq(#h.spells.items,2)
    assert(h:refreshCharacterData());f:input("Skill Remain Level");f:advance(11)
    eq(#f.reports,3);eq(f.reports[3].ok,false)
    f.fail="status";assert(not h:refreshCharacterData());assert(f.error:find("STATUS"))
    f:advance(30);eq(#f.reports,3)
    h:shutdown()
    local other,g=quietRuntime();g.fail="inventory";g:login()
    eq(#g.reports,1);eq(g.reports[1].ok,false);assert(g.reports[1].message:find("INVENTORY"))
    g:advance(30);eq(#g.reports,1);other:shutdown()
  end)
end)
test("prompt cleanup needs matching reports, expires rapidly and yields to user input",function()
  withRoot(function()
    local h,f=quietRuntime(true)
    eq(f:input(">"),false);f:input(quietLines[1]);eq(f:input(">"),true)
    eq(f:input(">"),false)
    f:sendCommand("look");eq(f:input(">"),false);groupReply(f)
    eq(f:input(">"),false);eq(#f.reports,0)
    f:advance(30);groupReply(f);f:advance(2);eq(f:input(">"),false)
    f:advance(30);groupReply(f);eq(f:input("[9006] 299/299 hp, 188/188 ftg >"),false);eq(f:input(">"),false)
    f:advance(30);groupReply(f);f:sendCommand("skill");eq(f:input(">"),false)
    h:shutdown()
  end)
end)
test("practice restart quietly establishes a fresh baseline and keeps the current session",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f)
    local function data() return f.options("character_insights").practice end
    eq(data().session.uses.Biting,0)
    f:input("You claw at the practice target!");f:input("The attack misses.")
    eq(data().session.misses,1)
    assert(f.options("practice_reset"));eq(data().interval.misses,0)
    eq(data().session.misses,1);eq(#f.quiet,2*fullCount);eq(data().waiting,true)
    for _,s in ipairs(quietLines) do f:input((s:gsub("749","740"))) end
    eq(data().waiting,false);eq(data().session.uses.Biting,9);eq(data().interval.uses.Biting,0)
    f:advance(30);for _,s in ipairs(quietLines) do f:input((s:gsub("749","738"))) end
    eq(data().interval.uses.Biting,2);eq(#f.reports,1);eq(#f.sent,1)
    assert(h:shutdown())
  end)
end)

test("only real matching Char.Vitals events supply healing samples without extra commands",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f)
    local v={hp=100,hp_max=213}
    f.gmcp={Char={Status={name="Tester"},Vitals=v}}
    local function data() return f.options("character_insights").practice.session end
    local function aid() f:input("You tend your wounds.");f:input("You feel a little better.") end
    f:event("gmcp.Char.Vitals");aid();v.hp=112;h:refresh();f:advance(3)
    eq(data().aidSamples,0)
    f:event("gmcp.Char.Vitals");f:advance(3)
    aid();v.hp=121;f:event("gmcp.Char.Vitals");f:advance(3)
    eq(data().aidSamples,1);eq(data().aidTotal,9)
    aid();v.hp=140;f.gmcp.Char.Status.name="Other";f:event("gmcp.Char.Vitals");f:advance(3)
    eq(data().aidSamples,1);eq(data().aidTotal,9)
    eq(#f.quiet,fullCount);eq(#f.sent,1)
    assert(h:shutdown())
  end)
end)

test("dghud practice close is local and leaves the current practice interval alone",function()
  withRoot(function()
    local h,f=quietRuntime()
    local close
    function f.view:hidePracticePanel() self.practice_visible=false; return true end
    f.view.practice_visible=true
    for _,a in pairs(f.aliases) do if a.pattern=="^dghud practice close$" then close=a.fn end end
    local run=h.insights.run
    assert(close());eq(f.view.practice_visible,false)
    assert(close());eq(h.insights.run,run);eq(#f.sent,0);eq(#f.quiet,0)
    assert(h:shutdown())
  end)
end)

test("one insights alias opens the overview or a named practice tab without sending",function()
  withRoot(function()
    local h,f=quietRuntime()
    function f.view:showCharacterInsights(page) return page or "summary" end
    local open
    for _,entry in pairs(f.aliases) do
      if entry.pattern=="^dghud insights(?: (combat|skills|hunting|alerts))?$" then open=entry.fn end
    end
    eq(open({}),"summary");eq(open({"dghud insights combat","combat"}),"combat")
    eq(open("skills"),"skills");eq(#f.sent,0);eq(#f.quiet,0)
    assert(h:shutdown())
  end)
end)

test("hunt shortcuts and Options share one local tracker and send nothing to the game",function()
  withRoot(function()
    local h,f=quietRuntime()
    local open,hunt
    for _,entry in pairs(f.aliases) do
      if entry.pattern=="^dghud insights(?: (combat|skills|hunting|alerts))?$" then open=entry.fn end
      if entry.pattern=="^dghud hunt(?: (on|off|reset|finish))?$" then hunt=entry.fn end
    end
    local messages={}
    function f:reportHunt(message) messages[#messages+1]=message end
    function f.view:showCharacterInsights(page) return page end
    local function data() return f.options("character_insights").hunt end
    eq(hunt({}),"hunting");eq(open("hunting"),"hunting")
    eq(hunt("on"),false)
    f:login();groupReply(f)
    eq(data().running,false);assert(hunt({"dghud hunt on","on"}))
    f:input("You pick up 15 silver coins.")
    f:input("You claw at the ork!");f:input("The attack is a good slash to the head.")
    f:input("The ork scrabbles at the ground and squeals before becoming still.")
    eq(data().silver,15);eq(data().kills,1)
    assert(f.options("hunt","off"));f:input("You pick up 1 gold coin.")
    eq(data().gold,0);eq(data().silver,15)
    assert(hunt("reset"));eq(data().running,false);eq(data().silver,0)
    assert(f.options("hunt","on"));eq(data().running,true)
    assert(hunt("off"));eq(data().running,false)
    eq(#messages,3);eq(#f.quiet,fullCount);eq(#f.sent,1)
    assert(h:shutdown())
  end)
end)

local function quietBoundary(line)
  return line:find("^Standing in front") or line:find("^Body Armor") or line=="Items equipped:"
    or line:find("^You have 3 second") or line:find("^You are Tester") or line:find("^You are a Devoted")
    or line:find("^You have prepared") or line:find("^Current language:") or line==serverTime or line:find("^You have the following elemental")
end
local quietPrompt="[9006] 299/299 hp, 100/100 ftg >"
local function reloadedQuietRuntime()
  local h,f=quietRuntime(true)
  -- A reload has no welcome name. Supply an independent identity for self INFO.
  f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={}}}
  return h,f
end
test("a matched roll stays protected through review, naming, menu and stale GMCP until welcome",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    f.sent={};f.quiet={}
    h.roller.cfg.target_total=55
    assert(h.roller:command("start"))
    f:advance(60)
    for _,line in ipairs({"STR INT WIS DEX AGI CON","Great Great Great Great Great Great",
        "CHA WIL PRE PER LUK","Great Great Great Great Great","reroll  done  ? help"}) do f:input(line) end
    assert(h.roller.state.result_held and not h.roller.state.active)
    f:advance(60)
    eq(#f.quiet,0)
    f:event("sysDataSendRequest","done")
    for _,line in ipairs({"Step 8 of 10 - Appearance","Step 9 of 10 - Deity",
        "┌─ Step 10 of 10 · Review ───┐","Finally, please select a first and last name for your character.",
        "First name ?","Last name ?",">","Dragon's Gate Menu"}) do
      f:input(line)
      f:event("gmcp.Char.Status"); f:event("gmcp.Char.Vitals")
      f:advance(240)
      eq(#f.quiet,0);eq(#f.sent,0)
    end
    assert(not h:onCharacterEntry())
    eq(#f.quiet,0)
    f:login();eq(table.concat(f.quiet,","),refreshCommands);eq(table.concat(f.sent,","),"who all")
    groupReply(f);f:login();eq(#f.quiet,fullCount)
    f:advance(30);eq(#f.quiet,2*fullCount)
    h:shutdown()
  end)
end)

test("creator detection retires stale reads and cannot be undone by stop, refresh, or reload",function()
  for _,signal in ipairs({"First name ?","\27[32mLast name ?\27[0m","┌─ Step 7 of 10 · Characteristics ─┐",
      "Dragon's Gate Character Creator","reroll  done  ? help","How would you like to begin (1-2) [1] ?"}) do
    withRoot(function()
      local h,f=reloadedQuietRuntime()
      local q=h.quiet_refresh
      assert(q.active)
      f.quiet={};f.sent={}
      f:input(signal)
      eq(q.active,nil);eq(q:status(),"Paused · Character creation")
      h.roller:command("stop");h.roller:command("reset")
      q.loginPending=true;q.pending.tac={at=f.clock,retry=true};q.pack.queued=true
      h.equipped.light={queued=true}
      q:settingsChanged();f:advance(300)
      assert(not q:request(true));assert(not q:single("inventory"));assert(not h:refreshCharacterData())
      f:event("sysDataSendRequest","inventory");eq(h.collector.prompt_nudge,nil)
      eq(#f.sent,0);eq(#f.quiet,0)
      assert(h:reload());f:advance(60)
      eq(#f.sent,0);eq(#f.quiet,0)
      f:input("\27[31mWelcome to Dragon's Gate, Tester Example!\27[0m")
      eq(#f.quiet,fullCount);eq(table.concat(f.sent,","),"who all")
      h:shutdown()
    end)
  end
end)

test("an automatic hit without the banner blocks queued work, but chat about naming never starts a pause",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f);f.sent={};f.quiet={}
    f:input([[Someone says, "First name ?"]]);f:input([[Someone says, "Step 8 of 10 - Appearance"]])
    f:advance(30);eq(#f.quiet,fullCount);groupReply(f);f.quiet={}
    h.roller.cfg.auto_start_on_name=true;h.roller.cfg.target_total=55
    for _,line in ipairs({"STR INT WIS DEX AGI CON","Great Great Great Great Great Great",
        "CHA WIL PRE PER LUK","Great Great Great Great Great","reroll  done  ? help"}) do f:input(line) end
    assert(h.roller.state.result_held)
    f:input("Step 8 of 10 - Appearance");f:input(">");f:advance(60)
    eq(#f.quiet,0);eq(#f.sent,0)
    f:input([[Someone says, "Welcome to Dragon's Gate, Tester!"]]);f:advance(60);eq(#f.quiet,0)
    h.settings.display.refresh_on_login=false
    f:login();eq(#f.quiet,0);eq(#f.sent,0)
    f:advance(30);eq(#f.quiet,fullCount)
    h:shutdown()
  end)
end)

test("creator cancels startup recovery Enter and a delayed update cannot restart it",function()
  withRoot(function()
    local h,f=runtime()
    local c=h.collector
    c:onLine("Welcome to Dragon's Gate, Tester!")
    eq(f.sent[1],"inventory")
    local nudge,timeout=assert(f.timers[c.prompt_nudge]),assert(f.timers[c.timeout])
    assert(h.roller:start())
    nudge();timeout()
    c:onOutgoing("inventory");c:onLine("First name ?");c:onLine(">")
    assert(not c:forceRefresh());eq(c.active,nil);eq(#f.sent,1)
    c:onLine("Welcome to Dragon's Gate, Tester!")
    eq(#f.sent,2);eq(f.sent[2],"inventory")
    h:shutdown()
  end)
  withRoot(function()
    local h,f=quietRuntime()
    local callback
    h.settings.update.auto_apply=true
    h.updater={update=function(_,fn) callback=fn;return true end}
    f:login()
    assert(callback)
    f:input("┌─ Step 1 of 3 · Quick start ─┐")
    callback();f:advance(120)
    eq(#f.quiet,0);eq(#f.sent,0)
    h:shutdown()
  end)
end)

test("creation can interrupt the first quiet send and cancel WHO ALL and delay probes",function()
  withRoot(function()
    local h,f=quietRuntime()
    local first=f.sendRefreshCommand
    function f:sendRefreshCommand(cmd)
      first(self,cmd)
      self:input("First name ?")
      return true
    end
    function f:sendRoundtimeCheck() self.sent[#self.sent+1]="delay";return true end
    f:login()
    eq(table.concat(f.quiet,","),"skills");eq(#f.sent,0)
    assert(not h.roundtime_check:onDelay(3))
    f:advance(120);eq(#f.quiet,1);eq(#f.sent,0)
    h:shutdown()
  end)
end)

test("a cached character on a name prompt cannot start the HUD's reload refresh",function()
  withRoot(function()
    local h,f=quietRuntime()
    function f:inCharacterCreation() return true end
    f.connected=true
    assert(h:reload())
    f:advance(120)
    eq(#f.sent,0);eq(#f.quiet,0)
    f:login();eq(table.concat(f.quiet,","),refreshCommands)
    h:shutdown()
  end)
end)

local function periodicOnly(h,...)
  local enabled={}
  for cmd in refreshCommands:gmatch("[^,]+") do enabled[cmd]=false end
  for _,cmd in ipairs({...}) do enabled[cmd]=nil end
  h.settings.display.auto_refresh_sections=enabled
  h.quiet_refresh:settingsChanged()
end

test("language changes immediately from the game even with chat and polling off",function()
  withRoot(function()
    local hud,f=quietRuntime(false,false,{auto_refresh_seconds=0,refresh_on_login=false})
    f:input("You are now speaking Common.")
    eq(hud.collector.snapshot.language,nil)
    f:login()
    eq(f:input("You are now speaking Secti."),false)
    eq(f.view.state.character.language,"Secti")
    for _,row in ipairs({'Friend says to Tester in Dragon, "Hello."','Friend says, "You are now speaking Dragon."',
      'Tester Example says, "A friend speaks in Dragon."',"You are now speaking Made Up.","You cannot speak Dragon.",">speak Dragon"}) do
      eq(f:input(row),false)
      eq(f.view.state.character.language,"Secti")
    end
    eq(f:input("[123] 10/10 hp, 10/10 ftg >\27[32mYou are now speaking Go-blin-al.\27[0m"),false)
    eq(f.view.state.character.language,"Go-blin-al")
    f:input(">You are now speaking Common.")
    eq(f.view.state.character.language,"Common")
    eq(#f.quiet,0);eq(#f.sent,0)
    f:input("Dragon's Gate Menu"); f:input("You are now speaking Secti.")
    eq(hud.collector.snapshot.language,nil)
    assert(hud:shutdown())
  end)
end)

test("only the active character's live language-tagged speech corrects a stale reading",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={hp=10,hp_max=10}}}
    f:login();groupReply(f)
    local sent,quiet=#f.sent,#f.quiet
    for _,sample in ipairs({
        {'Tester says to Lira in Secti, "Hello."',"Secti"},
        {'Tester asks Lira in Common, "Ready?"',"Common"},
        {'Tester Example says in Secti, "Hello."',"Secti"},
        {'You ask Lira in Dragon, "Yes?"',"Dragon"},
        {'You say in Secian to Lira, "Yes."',"Secian"},
        {'You say in Common, "Good morning."',"Common"},
        {'Tester says to Lira, "Hello."',"Common"},
        {'Lira says to Tester in Secti, "Hello."',"Common"},
        {'Testerly says to Lira in Secti, "Hello."',"Common"}}) do
      eq(f:input(sample[1]),false)
      eq(f.view.state.character.language,sample[2])
    end
    f.gmcp.Char.Status.surname="Other"
    f:input('Tester asks Lira in Dragon, "Ready?"')
    eq(f.view.state.character.language,"Common")
    eq(#f.quiet,quiet);eq(#f.sent,sent)
    assert(hud:shutdown())
  end)
end)

test("a buffered language report cannot undo a later switch or a repeated confirmation",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f:login()
    groupReply(f,function(row)
      if row==serverTime then
        eq(f:input("You are now speaking Secti."),false)
        eq(f.view.state.character.language,"Secti")
      end
    end)
    eq(f.view.state.character.language,"Secti")
    assert(hud.quiet_refresh.updated["info languages"])
    periodicOnly(hud,"info languages");f:advance(30)
    eq(f:input("Current language: Common."),true)
    eq(f:input("You are now speaking Secti."),false)
    eq(f:input("Known languages:"),true)
    eq(f:input("  Common      Secti"),true)
    eq(f:input(""),true)
    eq(hud.quiet_refresh.lastAuto.result,"1/1")
    eq(f.view.state.character.language,"Secti")
    f:sendCommand("info languages");f:input("Current language: Common.")
    eq(f.view.state.character.language,"Common")
    assert(hud:shutdown())
  end)
end)

test("language follows self reports only and clears on character exit",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f:login(); groupReply(f)
    eq(f.view.state.character.language,"Monitanian")
    for _,cmd in ipairs({"info lang","INFO LANGUAGE","info languages"}) do
      f:sendCommand(cmd)
      eq(f:input("\27[33mCurrent language: Go-blin-al.\27[0m"),false)
      eq(f.view.state.character.language,"Go-blin-al")
      eq(f:input("Known languages:"),false)
      eq(f:input("  Common      Eldari      Paean"),false)
      eq(f:input(">"),false)
    end
    f:sendCommand("info languages Other")
    eq(f:input("Current language: Eldari."),false)
    f:sendCommand("info language")
    f:sendCommand("info Other languages")
    eq(f:input("Current language: Paean."),false)
    eq(f.view.state.character.language,"Go-blin-al")
    f:input("Dragon's Gate Menu"); hud:refresh()
    eq(f.view.state.character.language,nil)
    assert(hud:shutdown())
  end)
end)

test("automatic language reports consume the whole staff table but keep conversation and combat",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f:login(); groupReply(f)
    periodicOnly(hud,"info languages"); f.quiet={}; f:advance(30)
    eq(table.concat(f.quiet,","),"info languages")
    eq(f:input("[sent] info languages"),true)
    eq(f:input("Current language: Common."),true)
    eq(f:input(""),true)
    eq(f:input("Known languages:"),true)
    eq(f:input(""),true)
    eq(f:input("  Common      Eldari      Paean       Secti       Caneer      Battle    "),true)
    eq(f:input([[Friend says, "Current language: Dragon."]]),false)
    eq(f:input("  Anthian     Alarian     Arachnian   Drag-al     Dragon      Firian    "),true)
    eq(f:input("  Your light tin armor absorbs some of the damage!"),false)
    eq(f:input("  Sanene      Usilin      Frontacian  Flerian     Go-blin-al  Wyvern"),true)
    eq(f:input("  Hithual     Human       Leuian      Monitanian  Muatana-al  Oog-ra"),true)
    eq(f:input("  Penthanian  Psycian     Secian      Thugian"),true)
    eq(f:input(""),true)
    eq(f.view.state.character.language,"Common")
    eq(hud.quiet_refresh.lastAuto.result,"1/1")
    eq(f:input("  Common"),false)
    eq(f:input("Current language: Dragon."),false)
    eq(f.view.state.character.language,"Common")
    f:advance(30)
    f:sendCommand("info lang")
    eq(f:input("Current language: Dragon."),false)
    eq(f:input("Known languages:"),false); eq(f:input("  Dragon"),false)
    eq(f.view.state.character.language,"Dragon")
    assert(hud:shutdown())
  end)
end)

test("language refresh preference preserves older all-off profiles and permits explicit full checks",function()
  withRoot(function()
    local prior={}
    for _,cmd in ipairs(Settings.refreshCommands) do if cmd~="info languages" then prior[cmd]=false end end
    eq(Settings.refreshSections(prior)["info languages"],false)
    prior.time=nil
    eq(Settings.refreshSections(prior)["info languages"],false)
    eq(Settings.refreshSections(prior).time,false)
    prior.info=true
    eq(Settings.refreshSections(prior)["info languages"],true)
    local hud,f=quietRuntime()
    assert(f.options("auto_refresh","info languages"))
    eq(f.saved.auto_refresh_sections["info languages"],false)
    f:login();groupReply(f)
    eq(f.view.state.character.language,"Monitanian")
    f.quiet={};f:advance(30)
    eq(#f.quiet,fullCount-1)
    assert(not table.concat(f.quiet,","):find("info languages",1,true))
    groupReply(f,function(row) return row:find("^Current language") or row=="Known languages:" or row=="  Monitanian" end)
    f.quiet={}
    assert(hud:refreshCharacterData());eq(table.concat(f.quiet,","),refreshCommands)
    for _,row in ipairs(quietLines) do
      f:input(row=="Current language: Monitanian." and "Current language: Common." or row)
    end
    eq(f.view.state.character.language,"Common")
    assert(hud:shutdown())
  end)
end)

test("rest suppresses pending, periodic, retry, event, rune and delay checks until a confirmed wake",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f)
    f.quiet={};f.sent={}
    function f:sendRoundtimeCheck() error("unexpected delay check") end
    f:advance(29)
    assert(h.roundtime_check:onDelay(3))
    local fn=f.timers[h.roundtime_check.probe_timer.id]
    f:sendCommand("REST")
    fn()
    eq(h.roundtime_check.suspended,false)
    f:advance(1)
    eq(#f.quiet,0)
    eq(f:input("You lie down."),false)
    eq(f:input("You settle in to rest."),false)
    eq(f:input(" ** Current hit points: 162 out of 166"),false)
    eq(f:input(" ** Current fatigue: 8 out of 57"),false)
    eq(f:input([[Friend says, "You stir from your rest."]]),false)
    eq(h.roundtime_check:onDelay(3),false)
    h.quiet_refresh:onEvent("inventory")
    h.quiet_refresh:afterRenewal()
    h.quiet_refresh.pending.tac={retry=true,room=h.tactical.room}
    eq(h.quiet_refresh:request(false,false,false,true),false)
    for i=1,5 do f:advance(60);eq(#f.quiet,0) end
    eq(table.concat(f.sent,","),"REST")
    eq(h.quiet_refresh:status(),"Paused · Resting")
    eq(h:roundtimeHandoff().resting,true)
    f:sendCommand("info lang")
    eq(f:input("Current language: Common."),false)
    eq(f.view.state.character.language,"Common")
    f:advance(10);eq(#f.quiet,0)
    eq(f:input("[123] 162/166 hp, 8/57 ftg >You stir from your rest."),false)
    f:advance(1);eq(table.concat(f.quiet,","),refreshCommands)
    groupReply(f); f:advance(2);eq(#f.quiet,fullCount)
    eq(h:roundtimeHandoff().resting,false)
    assert(h:shutdown())
  end)
end)

test("rest handles an unconfirmed request, an early retry, character exit and standing",function()
  withRoot(function()
    local h,f=quietRuntime(); f:login(); groupReply(f)
    f.quiet={}; f:advance(29);f:sendCommand("rest");f:advance(2)
    eq(#f.quiet,0);f:advance(10);eq(#f.quiet,fullCount)
    groupReply(f);f.quiet={}
    f:input("\27[32mYou settle in to rest.\27[0m")
    h.quiet_refresh:onEvent("inventory")
    f:advance(4);eq(#f.quiet,0)
    f:input("You stand up.");f:advance(1)
    eq(table.concat(f.quiet,","),"inventory")
    f:input("You settle in to rest.");f:input("Dragon's Gate Menu")
    eq(h.posture:restProtected(),false)
    f.quiet={}; f:login();eq(#f.quiet,fullCount)
    assert(h:shutdown())
  end)
end)

test("a disguise note only belongs to background INFO inside its biography",function()
  withRoot(function()
    local h,f=quietRuntime()
    local notice="You are disguised.  (See INFO DISGUISE.)"
    f:login()
    eq(f:input(notice),false)
    for _,row in ipairs(quietLines) do
      if row=="thirsty." then
        eq(f:input("thirsty."),true)
        eq(f:input(notice),true)
      else f:input(row) end
    end
    eq(f:input(notice),false)
    eq(f.view.state.character.physical.age,28)
    f:sendCommand("info");eq(f:input(notice),false)
    assert(h:shutdown())
  end)
end)


test("periodic refresh overlapping gameplay hides only its own ten or eleven separators",function()
  for _,action in ipairs({"treat Tester","lay hands on Tester","look","ready torch"}) do
    withRoot(function()
      local h,f=reloadedQuietRuntime();groupReply(f)
      f.quiet={}
      local skipBags=action=="treat Tester"
      if skipBags then
        -- A recent visible inventory leaves ten commands for this cycle.
        f:advance(29)
        f:sendCommand("inventory")
        for _,row in ipairs({"Items equipped:","Items carried:","  A broken copper armor [33.0 lbs]",
          "You have 40 silver pieces and 7 gold pieces.","You are carrying a total net worth of 740 silver.",
          "Your inventory totals 74.2 lbs.",">"}) do eq(f:input(row),false) end
        f:advance(1)
      else f:advance(30) end
      eq(#f.quiet,skipBags and fullCount-1 or fullCount)
      if action=="ready torch" then f:sendCommand("remove shield") end
      f:sendCommand(action)
      eq(f:input(">"..action),false)
      local section,hidden,leaks=1,0,0
      local function separator()
        if f:input(">") then hidden=hidden+1 else leaks=leaks+1 end
      end
      for _,line in ipairs(quietLines) do
        if quietBoundary(line) then
          if section~=4 or not skipBags then separator() end
          section=section+1
        end
        if section~=4 or not skipBags then f:input(line) end
      end
      separator()
      eq(leaks,0);eq(hidden,#f.quiet)
      eq(h.quiet_refresh.active,nil)
      eq(h.quiet_refresh.lastAuto.result,skipBags and "10/10" or "11/11")
      if skipBags then eq(f.view.state.inventory.items[1].name,"A broken copper armor") end
      for _,line in ipairs({"You tend your wounds.","You feel a little better.","The slash across your torso is healed.",
          "[7 sec. delay]",">","I don't see what you are referring to.","[Practice Yard]",">"}) do
        eq(f:input(line),false)
      end
      assert(h:shutdown())
    end)
  end
end)

test("periodic inventory followed by a visible self check shows only the requested list",function()
  for _,cmd in ipairs({"inventory","INV","i"}) do
    withRoot(function()
      local h,f=reloadedQuietRuntime();groupReply(f);f:advance(30)
      f:sendCommand(cmd)
      eq(f:input(">"..cmd),false)
      local prompts=0
      for _,line in ipairs(quietLines) do
        if quietBoundary(line) and prompts<8 then
          eq(f:input(">"),true);prompts=prompts+1
        end
        if line=="Items carried:" then eq(f:input('Friend says, "Hi!"'),false) end
        local hidden=f:input(line)
        if line~="" then assert(hidden,line) end
      end
      eq(prompts,8);eq(h.quiet_refresh.active,nil)
      for _,line in ipairs({"Items equipped:","Items carried:","  A new cloak [1.0 lb]",
          "Your inventory totals 1.0 lb.",">"}) do eq(f:input(line),false) end
      eq(#f.sent,1)
      if cmd~="i" then eq(f.view.state.inventory.items[1].name,"A new cloak") end
      assert(h:shutdown())
    end)
  end
end)

test("periodic refresh overlap protects command prompts, chat, health changes and manual reads",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);f:advance(30)
    f:input("Skill Remain Level");f:input("Biting 42 5")
    f:sendCommand("look")
    eq(f:input(">"),false) -- the earlier report cannot hide a new prompt
    eq(f:input("Standing in this rank is:"),true);eq(f:input("Tester"),true)
    eq(f:input(quietPrompt),false);eq(f:input(">"),false)
    eq(f:input("Body Armor: 4%."),true)
    eq(f:input('Friend says, "Wait!"'),false);eq(f:input(">"),false)
    eq(f:input("Items equipped:"),true);eq(f:input("Items carried:"),true)
    eq(f:input("Your inventory totals 0.0 lbs."),true)
    eq(f:input(">"),true);eq(f:input(">"),false)
    eq(f:input("You have 3 second(s) remaining!"),true)
    eq(f:input("Your torso takes 8 points of slash damage!"),false);eq(f:input(">"),false)
    f:sendCommand("info magick")
    for _,row in ipairs({runeHeader," force - 8 weaves remain",runeFooter,">"}) do eq(f:input(row),false) end
    assert(h:shutdown())
  end)
end)

test("three quiet prompts before a queued manual TAC do not hide the player's rank or prompt",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f)
    periodicOnly(h,"status","inventory","delay");f:advance(30)
    f:sendCommand("tac")
    eq(f:input(">tac"),false);eq(f:input(">"),false)
    for _,row in ipairs({"Body Armor: 4%.","Items equipped:","Items carried:","Your inventory totals 0.0 lbs.",
      "You may act at any time!",">","",">","","",">"}) do assert(f:input(row),row) end
    eq(f:input(">"),false)
    for _,row in ipairs({"Standing in this rank is:","Tester","Standing behind you at 7 UDs, is:","silver golem",">"}) do
      assert(not f:input(row),row)
    end
    eq(h.tactical.ranks[2].groups[1].name,"silver golem")
    eq(f:input(quietPrompt),false);eq(f:input('Friend says, "Wait!"'),false)
    assert(h:shutdown())
  end)
end)

test("an overlapping timed TAC keeps both ambiguous rosters public, then hides only unrelated separators",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f)
    periodicOnly(h,"tac","status","inventory","delay","info magick");f:advance(30)
    f:sendCommand("tac")
    for _,row in ipairs({"Standing in this rank is:","Tester",">"}) do eq(f:input(row),false) end
    for _,row in ipairs({"Body Armor: 4%.",">","Items equipped:","Items carried:","Your inventory totals 0.0 lbs.",">",
      "You may act at any time!",">"}) do assert(f:input(row),row) end
    for _,row in ipairs({"Standing in this rank is:","Tester",">","",">"}) do eq(f:input(row),false) end
    assert(h:shutdown())
  end)
end)

local function withoutRanks(line)
  return line:match("^Standing ") or line=="Tester" or line:match("^practice target")
end
test("login waits for the current character's hidden INFO before deciding to retry a missing TAC",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login()
    eq(f.sent[1],"who all")
    groupReply(f,function(row)
      if row=="thirsty." then f:input("hidden. You are thirsty."); return true end
      return withoutRanks(row)
    end)
    eq(h.visibility:status().status,"hidden")
    local q=h.quiet_refresh
    eq(q.pending.tac,nil)
    eq(q:history()[1].missing,"TAC");eq(q:history()[1].retrying,false)
    eq(q:sectionAges().tac,"—");eq(h.tactical.ranks,nil)
    assert(f.reports[1].message:find("hidden") and not f.reports[1].message:find("retry"))
    for _,line in ipairs({"Full who list activated!","Current Adventurers","You notice 43 adventurers."}) do
      eq(f:input(line),false)
    end
    f:advance(4);eq(#f.quiet,fullCount)
    f:sendCommand("tac")
    eq(f:input(">tac"),false);eq(f:input(">"),false)
    assert(h:refreshCharacterData())
    groupReply(f);eq(#f.quiet,2*fullCount);eq(f.reports[2].ok,true)
    eq(h.tactical:status().pending,false);eq(h.tactical:status().stale,false)
    eq(h.tactical.ranks[2].groups[1].name,"Tester")
    assert(h:shutdown())
  end)
end)

test("prompt-only typed TAC lets a manual refresh proceed without waiting for a timeout",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f)
    local recorded=h.tactical.recorded
    f:advance(1)
    f:sendCommand("tac")
    eq(f:input(">tac"),false);eq(f:input(">"),false)
    assert(h:refreshCharacterData())
    eq(h.tactical.pending,nil);eq(h.tactical.recorded,recorded);assert(h.tactical.stale)
    groupReply(f);eq(h.tactical.stale,nil);eq(#f.quiet,2*fullCount)
    f:sendCommand("tac")
    eq(f:input("Standing in this rank is:"),false)
    eq(h:refreshCharacterData(),nil)
    eq(f:input("Tester"),false);eq(f:input(">"),false)
    eq(h.tactical.ranks[1].groups[1].name,"Tester")
    assert(h:shutdown())
  end)
end)

test("a manual TAC takes precedence over an already dispatched standalone TAC retry",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f,withoutRanks)
    f:advance(5);eq(#f.quiet,fullCount+1);eq(f.quiet[#f.quiet],"tac")
    f:sendCommand("tac")
    eq(f:input(">"),false)
    eq(h.quiet_refresh.active,nil)
    assert(f.options("tactical_refresh"))
    for _,line in ipairs({"Standing in this rank is:","Tester",">"}) do eq(f:input(line),false) end
    eq(h.tactical.ranks[1].groups[1].name,"Tester")
    assert(h:refreshCharacterData());groupReply(f)
    assert(h:shutdown())
  end)
end)

test("a full refresh can supersede a prompt-only automatic retry but never a rank in progress",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f,withoutRanks)
    f:advance(5);eq(f.quiet[#f.quiet],"tac")
    eq(f:input(">"),false)
    assert(h:refreshCharacterData());groupReply(f,withoutRanks)
    f:advance(5);eq(f.quiet[#f.quiet],"tac")
    f:input(">");f:input("Standing in this rank is:")
    eq(h:refreshCharacterData(),nil)
    f:input("Tester");f:input(">")
    eq(h.tactical.ranks[1].groups[1].name,"Tester")
    assert(h:shutdown())
  end)
end)

test("hidden status never excuses a genuine partial TAC, an unrelated failure or a stale reading",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();h.visibility:apply("hidden")
    groupReply(f,function(row) return row=="Tester" end)
    assert(f.reports[1].message:find("incomplete"));assert(h.quiet_refresh.pending.tac)
    assert(h:refreshCharacterData())
    groupReply(f,function(row) return withoutRanks(row) or row=="You have 3 second(s) remaining!" end)
    assert(f.reports[2].message:find("DELAY"));assert(h.quiet_refresh.pending.delay)
    eq(h.quiet_refresh.pending.tac,nil)
    assert(h:refreshCharacterData())
    groupReply(f,function(row)
      if row=="Tester" then f:input("Standing in this rank nearby:") end
      return withoutRanks(row)
    end)
    assert(f.reports[3].message:find("heading"));assert(h.quiet_refresh.pending.tac)
    h.visibility:setStaleAfter(1);f.clock=f.clock+2
    assert(h:refreshCharacterData());groupReply(f,withoutRanks)
    assert(f.reports[4].message:find("heading"));assert(h.quiet_refresh.pending.tac)
    assert(h:shutdown())
  end)
end)

test("an announced missing TAC identifies login or manual, explains the failure and obeys timer OFF",function()
  withRoot(function()
    local h,f=quietRuntime(false,false,{auto_refresh_seconds=60,smart_refresh=false})
    local function omitTac(line) return line:match("^Standing ") or line=="Tester" or line:match("^practice target") end
    f:login();groupReply(f,omitTac)
    local msg=f.reports[1].message
    assert(msg:find("Login") and msg:find("TAC") and msg:find("heading") and msg:find("retry once"),msg)
    assert(h.quiet_refresh.pending.tac)
    assert(h:changeAutoRefresh(0));eq(h.quiet_refresh.pending.tac,nil)
    f:advance(121);eq(#f.quiet,fullCount)
    assert(h:refreshCharacterData());groupReply(f,omitTac)
    msg=f.reports[2].message
    assert(msg:find("Manual") and msg:find("TAC") and not msg:find("retry once"),msg)
    eq(h.quiet_refresh.pending.tac,nil);f:advance(121);eq(#f.quiet,2*fullCount)
    assert(h:shutdown())
  end)
end)

test("a manual rune report keeps its text and prompt during independent background checks",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);periodicOnly(h,"status","inventory","delay")
    f:advance(30);f:sendCommand("info runespell");f:sendCommand("info magic")
    eq(f:input("The heal rune has been renewed as requested."),false)
    eq(f:input(">"),false)
    for _,row in ipairs({"Body Armor: 4%.",">","Items equipped:","Items carried:","Your inventory totals 0.0 lbs.",">",
      "You may act at any time!",">"}) do assert(f:input(row),row) end
    for _,row in ipairs({"You have prepared the following corridors...",">",runeHeader," fire - 7 weaves remain",runeFooter,">"}) do
      assert(not f:input(row),row)
    end
    assert(h:shutdown())
  end)
end)

test("spaced tail prompts spend only confirmed periodic report credits",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);f:advance(30);groupReply(f)
    for i=1,fullCount do eq(f:input(""),true);eq(f:input(">"),true) end
    eq(f:input(">"),false);eq(f:input(">look"),false)
    assert(h:shutdown())
  end)
end)

test("Turn all off is atomic, clears deferred login and retries, and allows manual checks",function()
  withRoot(function()
    local h,f=quietRuntime(false,false,{auto_refresh_seconds=15,smart_refresh=true,refresh_profile="Adaptive"})
    f:login();groupReply(f)
    local q=h.quiet_refresh
    q.loginPending=true;q.pending.tac={retry=true,at=0}
    local save=f.saveDisplaySettings
    function f:saveDisplaySettings() return nil end
    assert(not h:changeAutoRefresh("stop_all"))
    assert(q.loginPending and q.pending.tac and h.settings.display.smart_refresh)
    f.saveDisplaySettings=save
    local result=assert(h:changeAutoRefresh("stop_all"))
    eq(result.smart_refresh,false);eq(result.refresh_on_login,false);eq(result.auto_refresh_seconds,0)
    eq(q.loginPending,nil);eq(next(q.pending),nil);eq(q.due,nil)
    f.quiet={};f.sent={};q:onEvent("inventory");q:activity("Roster")
    h.equipped.light={id="torch",queued=true,command="look at torch"}
    f:advance(300);eq(#f.quiet,0);eq(#f.sent,0)
    assert(not q:request(false));assert(h:refreshCharacterData());eq(#f.quiet,fullCount);groupReply(f)
    h:onCharacterExit();f:login();f:advance(300)
    eq(#f.sent,0);eq(#f.quiet,fullCount)
    assert(h:shutdown())
  end)
end)

test("login OFF survives reload with a timer, or stays manual with no automatic reads",function()
  for _,period in ipairs({0,30}) do
    withRoot(function()
      local h,f=quietRuntime(true,false,{auto_refresh_seconds=period,refresh_on_login=false})
      eq(#f.quiet,0);eq(#f.sent,0)
      f:advance(29);eq(#f.quiet,0);f:advance(1)
      eq(#f.quiet,period==0 and 0 or fullCount)
      assert(h:shutdown())
    end)
  end
end)

test("a fresh profile refreshes every 60 seconds and all interval choices reschedule from selection",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{})
    eq(h:displayPreferences().auto_refresh_seconds,60)
    f:login();groupReply(f)
    h.view.refresh_page=true
    eq(h:clockDisplay().auto_refresh,"Next 60s")
    local function checkPeriod(seconds)
      for cycle=1,2 do
        local before=#f.quiet
        f:advance(seconds-1);eq(#f.quiet,before)
        f:advance(1);eq(#f.quiet,before+fullCount);groupReply(f)
      end
    end
    checkPeriod(60)
    for _,seconds in ipairs({15,30,60,120,240}) do
      assert(f.options("auto_refresh",seconds))
      eq(f.saved.auto_refresh_seconds,seconds)
      checkPeriod(seconds)
    end
    assert(f.options("auto_refresh",0))
    local before=#f.quiet
    f:advance(480);eq(#f.quiet,before)
    assert(h:refreshCharacterData());eq(#f.quiet,before+fullCount)
    groupReply(f);assert(h:shutdown())
  end)
end)

test("period changes restart the clock and off still permits full login, timeout and button reads",function()
  withRoot(function()
    local h,f=quietRuntime()
    local d=h.settings.display
    d.auto_refresh_seconds=0;periodicOnly(h)
    f:login();eq(table.concat(f.quiet,","),refreshCommands);eq(table.concat(f.sent,","),"who all")
    groupReply(f);f:advance(240);eq(#f.quiet,fullCount)
    assert(h:refreshCharacterData());eq(#f.quiet,2*fullCount)
    f:advance(11);eq(h.quiet_refresh.active,nil);eq(f.reports[2].ok,false)
    assert(h:refreshCharacterData());groupReply(f);eq(#f.quiet,3*fullCount);eq(#f.sent,1)
    d.auto_refresh_seconds=60;periodicOnly(h);f:advance(60);eq(h.quiet_refresh.active,nil)
    eq(#f.quiet,3*fullCount);d.auto_refresh_sections=nil
    for _,period in ipairs({60,120,30,1,"30"}) do
      d.auto_refresh_seconds=period;h.quiet_refresh:settingsChanged()
      local n=#f.quiet
      f:advance((period==30 and 30 or period==120 and 120 or 60)-1);eq(#f.quiet,n)
      f:advance(1);eq(#f.quiet,n+fullCount);groupReply(f)
    end
    f:advance(29);d.auto_refresh_seconds=120;h.quiet_refresh:settingsChanged()
    f:advance(119);eq(h.quiet_refresh.active,nil);f:advance(1);assert(h.quiet_refresh.active)
    d.auto_refresh_seconds=0;h.quiet_refresh:settingsChanged();groupReply(f)
    f:advance(240);eq(h.quiet_refresh.active,nil);eq(#f.quiet,9*fullCount);h:shutdown()
  end)
end)

test("each periodic section works alone and earns exactly one prompt even without the rune footer",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f)
    local index=0
    for cmd in refreshCommands:gmatch("[^,]+") do
      index=index+1;periodicOnly(h,cmd);f.quiet={};f:advance(30)
      eq(table.concat(f.quiet,","),cmd)
      local part=1
      for _,row in ipairs(quietLines) do
        if quietBoundary(row) then part=part+1 end
        if part==index then assert(f:input(row),cmd.." leaked "..row) end
      end
      eq(f:input(">"),true);eq(h.quiet_refresh.active,nil);eq(f:input(">"),false)
    end
    eq(#f.sent,0);eq(#f.reports,0);h:shutdown()
  end)
end)

test("recent manual sections skip one cycle, preserve other reads and never grant extra prompts",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f)
    periodicOnly(h,"skills","tac","delay","info runespells","info magick")
    f:advance(28)
    f:sendCommand(" SKILL ");f:input("Skill Remain Level");f:input("Biting 24 5");f:input(">")
    f:sendCommand("info runeSPELL");f:input("You have prepared the following corridors...");f:input("None.");f:input(">")
    f:sendCommand("info mag");f:input(runeHeader);f:input(" force - 1 weave remain");f:input(">")
    f.quiet={};f:advance(2);eq(table.concat(f.quiet,","),"tac,delay")
    for _,row in ipairs({"Standing in this rank is:","Tester",quietPrompt,"You may act at any time!","",quietPrompt}) do
      assert(f:input(row),"short group leaked "..row)
    end
    eq(h.quiet_refresh.active,nil);eq(f:input(quietPrompt),false)
    eq(f.view.state.skills.items[1].remain,24);eq(f.view.state.runes.items[1].remaining,1)
    f.quiet={};f:advance(30);eq(table.concat(f.quiet,","),"skills,tac,delay,info runespells,info magick")
    eq(#f.sent,3);h:shutdown()
  end)
end)

test("omitted or manual rows, continuations, blanks and prompts remain public during a short group",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);periodicOnly(h,"skills","info magick");f:advance(30)
    eq(f:input("Skill Remain Level"),true);eq(f:input("Biting 33 5"),true)
    eq(f:input('Friend says, "Wait!"'),false);eq(f:input(""),false)
    for _,line in ipairs({"Standing in this rank is:","Tester","","Biting 99 5",">"}) do eq(f:input(line),false) end
    f:sendCommand("INFO MAGICK")
    for _,line in ipairs({runeHeader,""," force - 8 weaves remain",runeFooter,">"}) do eq(f:input(line),false) end
    eq(f.view.state.skills.items[1].remain,33);eq(f.view.state.runes.items[1].remaining,8)
    eq(#f.sent,1);h:shutdown()
  end)
end)

test("a manual command arriving after a short group's last row still wins the display check",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);periodicOnly(h,"delay");f:advance(30)
    local q=h.quiet_refresh
    local hide=q.hide
    function q:hide(value)
      self.hide=hide
      f:sendCommand("delay")
      return hide(self,value)
    end
    eq(f:input("You may act at any time!"),false);eq(q.active,nil)
    eq(f:input("You have 2 second(s) remaining!"),false);eq(f:input(">"),false)
    eq(#f.sent,1);h:shutdown()
  end)
end)

test("recent actions protect prompts and aimed attacks can only defer to a fixed deadline",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);periodicOnly(h,"delay");f.quiet={}
    f:advance(29);f:sendCommand("open pouch");f:advance(0.5)
    eq(#f.quiet,0)
    f:sendCommand("turn wight");f:advance(0.5);eq(#f.quiet,0)
    f:input("The 2nd lesser wight claws at you!");f:advance(1);eq(#f.quiet,0)
    f:input("You try to bite the dark hound!");f:advance(1);eq(#f.quiet,0)
    f:input("Someone waves at you!");f:advance(1);eq(#f.quiet,1)
    eq(f:input("\7You have 8 second(s) remaining!"),true)
    eq(f:input(">"),true);eq(f:input(">"),false)
    h:shutdown()
  end)
end)

test("combat and movement defer periodic reads without catch-up bursts or blocking a full refresh",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);periodicOnly(h,"delay");f.quiet={}
    f:advance(29);f:sendCommand("north");f:advance(1);eq(#f.quiet,0)
    f.gmcp.Room={Info={num=102}};f:event("gmcp.Room.Info");f:advance(2);eq(#f.quiet,0)
    f:sendCommand("attack troll");eq(f:input("The grumpy troll scratches at you!"),false)
    f:advance(1);eq(#f.quiet,1);eq(f:input("You may act at any time!"),true)
    f:advance(26);eq(#f.quiet,1);f:advance(1);eq(#f.quiet,2);f:input("You may act at any time!")
    f:input("The troll attacks you!");assert(h:refreshCharacterData());eq(#f.quiet,fullCount+2)
    groupReply(f);eq(#f.sent,2);h:shutdown()
  end)
end)

test("sustained combat keeps a 30-second rhythm and shows only confirmed counts on the refresh page",function()
  withRoot(function()
    local h,f=quietRuntime()
    f.gmcp={Char={Status={name="Tester",surname="Example"},Vitals={}}}
    f:login();groupReply(f);f.quiet={}
    h.view.refresh_page=true
    eq(h:clockDisplay().auto_refresh,"Next 30s")
    local times={}
    for i=1,150 do
      if i%5==0 and i<=120 then eq(f:input("The grumpy troll scratches at you!"),false) end
      f:advance(1)
      if i==30 then eq(h:clockDisplay().auto_refresh,"Brief pause") end
      if #f.quiet>0 then
        times[#times+1]=i;eq(table.concat(f.quiet,","),refreshCommands)
        eq(h:clockDisplay().auto_refresh,"Refreshing…")
        groupReply(f);f.quiet={}
        assert(h:clockDisplay().auto_refresh:find("11/11",1,true),h:clockDisplay().auto_refresh)
      end
    end
    eq(table.concat(times,","),"33,63,93,123,150")
    eq(#f.reports,1);eq(#f.sent,1)
    f:advance(30);groupReply(f,function(line) return line:find("second(s)",1,true) end)
    eq(h.quiet_refresh.lastAuto.result,"10/11")
    f:advance(30);f:advance(11);eq(h.quiet_refresh.lastAuto.result,"Timeout")
    f.fail="tac";f:advance(19);eq(h.quiet_refresh.lastAuto.result,"Failed")
    h:onCharacterExit();eq(h.quiet_refresh.lastAuto,nil)
    h:shutdown()
  end)
end)

test("real work holds a due batch past the activity cap and releases only one group",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);f.quiet={}
    local old=h.quick_actions.busy
    function h.quick_actions:busy() return true end
    f:advance(30);eq(h.quiet_refresh:status(),"Quick command")
    f:advance(125);eq(#f.quiet,0)
    h.quick_actions.busy=old
    f:advance(1);eq(#f.quiet,fullCount);groupReply(f)
    f:advance(29);eq(#f.quiet,fullCount)
    f:advance(1);eq(#f.quiet,2*fullCount);groupReply(f);h:shutdown()
  end)
end)

test("manual skill updates the sidebar during queue recovery even after the collector times out",function()
  for _,mode in ipairs({"immediate","late","blank","other report","staff","expired","exit","rejected","malformed"}) do
    withRoot(function()
      _G.DGHUD={}
      local h,f=quietRuntime(false,true,{refresh_on_login=false,refresh_profile="Practice",smart_refresh=true,auto_refresh_seconds=15})
      local q=h.quiet_refresh
      f:login();eq(#f.quiet,0)
      local warn="* Type-ahead queue full.  Command not processed."
      for n=1,7 do eq(f:input(warn),false) end
      f:sendCommand("skill")
      local function fire()
        local id=assert(h.collector.timeout)
        local fn=assert(f.timers[id])
        f.timers[id]=nil;fn()
      end
      if mode=="other report" then f:sendCommand("status")
      elseif mode~="immediate" then
        fire();fire();fire();eq(h.collector.active,nil)
        f.clock=f.clock+7
        eq(f:input(warn),false)
      end
      if mode=="staff" then
        h.collector.native_skill_arguments=true;f:sendCommand("skill Other")
      elseif mode=="expired" then f.clock=f.clock+30
      elseif mode=="exit" then h:onCharacterExit()
      elseif mode=="rejected" then
        eq(q.updated.skill,nil);eq(#f.quiet,0)
        h:shutdown();return
      end
      local second=mode=="malformed" and "First Aid   ??  3" or "*First Aid  0  3"
      for _,row in ipairs({"Skill                     Remain Level"," Biting   83  4",second,mode=="blank" and "" or ">"}) do
        eq(f:input(row),false)
      end
      if mode=="staff" or mode=="expired" or mode=="exit" or mode=="malformed" then eq(q.updated.skill,nil)
      else
        assert(q.updated.skill==f.clock,mode.." manual skills missed")
        eq(h.last_state.skills.items[1].remain,83)
        eq(q:indicators().skills.state,"Fresh")
        eq(q:takeTrainingSkills(),nil)
      end
      eq(#f.quiet,0)
      h:shutdown()
    end)
  end
end)

test("an early manual request does not cost a whole later interval",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f);periodicOnly(h,"skills");f.quiet={}
    f:advance(1);f:sendCommand("skills")
    f:input("Skill Remain Level");f:input("Biting 24 5");f:input(">")
    f:advance(29);eq(table.concat(f.quiet,","),"skills");h:shutdown()
  end)
end)

local function vitalsReply(f,intercept)
  local boundaries=0
  local function feed(line,index)
    if not (intercept and intercept(line,index)) then eq(f:input(line),true) end
  end
  for _,line in ipairs(quietLines) do
    if quietBoundary(line) then
      boundaries=boundaries+1
      feed(quietPrompt,boundaries)
    end
    feed(line)
  end
  eq(boundaries,fullCount-1)
end

local function vitalsRuntime()
  local h,f=reloadedQuietRuntime()
  groupReply(f)
  f.gmcp.Room={Info={num=2564}}
  f.gmcp.Char.Vitals={hp=201,hp_max=201,fatigue=104,fatigue_max=104}
  h:refresh()
  return h,f,"[2564] 201/201 hp, 104/104 ftg >"
end

test("timed feeding status, the rune footer and the separate automatic backpack read stay quiet",function()
  withRoot(function()
    local h,f,prompt=vitalsRuntime()
    local fed="You last fed 1 hr, 26 mins ago."
    f.quiet={};f:advance(30)
    for _,line in ipairs(quietLines) do
      if quietBoundary(line) then eq(f:input(prompt),true) end
      if line:find("::: Equipment",1,true) then eq(f:input(fed),true);eq(f:input(""),true) end
      if line:find("Some tin armor",1,true) then line="  An open large leather backpack [22.0 lbs]" end
      eq(f:input(line),true)
    end
    eq(h.quiet_refresh.lastAuto.result,"11/11")
    eq(f:input(prompt),true);eq(f:input(prompt),false)
    f:advance(1)
    eq(table.concat(f.quiet,","),refreshCommands..",look in backpack")
    eq(f:input(packHeading.."a dagger."),true);eq(f:input(""),true);eq(f:input(prompt),true)
    eq(f:input(" ** Lira Example has left the world."),false);eq(f:input(prompt),false)
    eq(#f.sent,0);eq(h.last_state.inventory.backpack.items[1].name,"a dagger")
    f:sendCommand("status")
    for _,row in ipairs({"OR: 20 DR: 99",fed,"","You have no equipment readied.",prompt}) do eq(f:input(row),false) end
    eq(#f.sent,1);assert(h:shutdown())
  end)
end)

test("three delayed health prompts consume only three earned replies, before or after the last report",function()
  withRoot(function()
    local h,f,prompt=vitalsRuntime()
    local function burst()
      for _,row in ipairs({prompt,"",prompt,prompt}) do eq(f:input(row),true) end
    end
    for _,index in ipairs({3,8,fullCount}) do
      f:advance(30)
      local boundary=0
      for _,line in ipairs(quietLines) do
        if quietBoundary(line) then
          boundary=boundary+1
          if boundary==index then burst()
          elseif boundary<index-2 or boundary>index then eq(f:input(prompt),true) end
        end
        assert(f:input(line),line)
      end
      if index==fullCount then burst() else eq(f:input(prompt),true) end
      eq(f:input(prompt),false)
      eq(f:input(" ** Lira Example has left the world."),false)
      eq(h.quiet_refresh.lastAuto.result,"11/11")
    end
    eq(#f.sent,0);h:shutdown()
  end)
end)

test("a short automatic group can finish across a second boundary without consuming changed vitals",function()
  withRoot(function()
    local h,f,prompt=vitalsRuntime()
    local fraction=0.95
    function f:chatSoundTime() return self.clock+fraction end
    periodicOnly(h,"inventory","delay","time")
    for _,action in ipairs({"same","health","fatigue","room","typed","chat","stale","expired","missing"}) do
      if action=="missing" then f.gmcp.Room=nil end
      f:advance(30);fraction=0.95
      for _,row in ipairs({"Items equipped:","Items carried:","Your inventory totals 0.0 lbs.",
          "You may act at any time!",serverTime,worldTime,sessionTime}) do eq(f:input(row),true) end
      eq(h.quiet_refresh.lastAuto.result,"3/3")
      fraction=0.05;f:advance(1)
      if action=="same" then
        for _,row in ipairs({prompt,prompt,"",prompt}) do eq(f:input(row),true) end
      elseif action=="health" then eq(f:input("[2564] 199/201 hp, 104/104 ftg >"),false)
      elseif action=="fatigue" then eq(f:input("[2564] 201/201 hp, 103/104 ftg >"),false)
      elseif action=="room" then eq(f:input("[2565] 201/201 hp, 104/104 ftg >"),false)
      elseif action=="typed" then f:sendCommand("look")
      elseif action=="chat" then eq(f:input('Friend says, "Hello!"'),false)
      elseif action=="stale" then f.gmcp.Char.Vitals.hp=190
      elseif action=="expired" then f:advance(1) end
      eq(f:input(prompt),false);f.gmcp.Char.Vitals.hp=201
    end
    h:shutdown()
  end)
end)

test("a single automatic check hides only its own unchanged health prompt",function()
  withRoot(function()
    local h,f,prompt=vitalsRuntime()
    f:advance(5)
    assert(h.quiet_refresh:request(false,false,false,false,{inventory={retry=true}}))
    for _,row in ipairs({"Items equipped:","Items carried:","Your inventory totals 0.0 lbs.",prompt}) do eq(f:input(row),true) end
    eq(f:input(prompt),false)
    f:sendCommand("inventory")
    for _,row in ipairs({"Items equipped:","Items carried:","Your inventory totals 0.0 lbs.",prompt}) do eq(f:input(row),false) end
    h:shutdown()
  end)
end)

test("a missing TAC cannot expose later verified prompts or grant one of its own",function()
  withRoot(function()
    local h,f,prompt=vitalsRuntime()
    periodicOnly(h,"tac","status","inventory","delay")
    f:advance(30)
    for _,row in ipairs({"OR: 20 DR: 99","You last fed 14 secs ago.","You have no equipment readied.",
        "Items equipped:","Items carried:","Your inventory totals 0.0 lbs.","You may act at any time!"}) do
      assert(f:input(row),row)
    end
    eq(h.quiet_refresh.lastAuto.result,"3/4")
    eq(h.quiet_refresh:history()[1].missing,"TAC")
    for i=1,3 do eq(f:input(prompt),true) end
    eq(f:input(prompt),false)
    h:shutdown()
  end)
end)

test("a changed first health prompt during a timed read stays visible",function()
  withRoot(function()
    local h,f,prompt=vitalsRuntime()
    f:advance(30)
    eq(f:input("Skill Remain Level"),true);eq(f:input("Biting 33 5"),true)
    eq(f:input("[2564] 199/201 hp, 104/104 ftg >"),false)
    eq(f:input("Standing in this rank is:"),true);eq(f:input("Tester"),true)
    eq(f:input(prompt),false);eq(f:input("The attack misses."),false)
    h:shutdown()
  end)
end)

test("only a periodic ten-report reply hides one identical final vitals prompt",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();vitalsReply(f);eq(f:input(quietPrompt),false)
    assert(h:refreshCharacterData());vitalsReply(f);eq(f:input(quietPrompt),false)
    assert(f.options("practice_reset"));vitalsReply(f);eq(f:input(quietPrompt),false)
    f:advance(30);vitalsReply(f);eq(h.quiet_refresh.active,nil)
    eq(f:input(quietPrompt),true);eq(f:input(quietPrompt),false)
    f:advance(30);vitalsReply(f);eq(f:input(""),true)
    eq(f:input(quietPrompt),true);eq(f:input(">"),false)
    eq(#f.reports,2);eq(#f.quiet,5*fullCount);eq(table.concat(f.sent,","),"who all")
    assert(h:shutdown())
  end)
end)

test("a periodic final prompt yields to changed vitals, other output, input or expiration",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    vitalsReply(f);eq(f:input(quietPrompt),false) -- in-world reload
    f:advance(30);vitalsReply(f);eq(f:input(quietPrompt),true)
    f:advance(30);groupReply(f);eq(f:input(quietPrompt),false)
    for _,row in ipairs({"[9006] 298/299 hp, 100/100 ftg >", "[9006] 299/299 hp, 99/100 ftg >",
        "[9007] 299/299 hp, 100/100 ftg >",quietPrompt.."look",'Friend says, "Hello!"'}) do
      f:advance(30);vitalsReply(f)
      eq(f:input(row),false);eq(f:input(quietPrompt),false)
    end
    f:advance(30);vitalsReply(f);f:sendCommand("look");eq(f:input(quietPrompt),false)
    f:advance(30);vitalsReply(f);f:advance(1);eq(f:input(quietPrompt),false)
    f:advance(30);vitalsReply(f);eq(f:input(">"),true);eq(f:input(quietPrompt),false)
    f:advance(30);vitalsReply(f);f:event("sysDisconnectionEvent");eq(f:input(quietPrompt),false)
    assert(h:shutdown())
  end)
end)

test("periodic vitals cleanup needs an uninterrupted, validated group and nine matching separators",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f)
    local function visibleFinal(intercept)
      f:advance(30);vitalsReply(f,intercept);eq(f:input(quietPrompt),false)
    end
    visibleFinal(function(line) return line:find("Biting") or line:find("Dodging") end)
    visibleFinal(function(line) if line==runeFooter then eq(f:input("The attack misses."),false) end end)
    visibleFinal(function(line) if line==runeFooter then f:sendCommand("look") end end)
    visibleFinal(function(line) if line==runeFooter then f:advance(11);eq(f:input(line),false);return true end end)
    visibleFinal(function(_,index) return index==3 end)
    visibleFinal(function(_,index) if index==3 then eq(f:input(">"),true);return true end end)
    visibleFinal(function(_,index)
      if index==fullCount-1 then eq(f:input("[9006] 298/299 hp, 100/100 ftg >"),false);return true end
    end)
    visibleFinal(function(line,index)
      if line:find("Biting") then eq(f:input(quietPrompt),true) end
      return index==1 -- a prompt inside the skill table cannot stand in for its separator
    end)
    assert(h:shutdown())
  end)
end)

test("a command between the refresh reader and the last display trigger preserves the prompt",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime();groupReply(f)
    f:advance(30);vitalsReply(f)
    local quiet=h.quiet_refresh
    local hide=quiet.hide
    function quiet:hide(value)
      f:sendCommand("look")
      return hide(self,value)
    end
    eq(f:input(quietPrompt),false)
    assert(h:shutdown())
  end)
end)

test("automatic group hides staff vitals separators, starred TAC, invisible INFO and expanded shapes",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    local prompt=quietPrompt
    local function quiet(row) assert(f:input(row),"leaked "..row) end
    local function reply(staff,hideFinal)
      local boundaries=0
      for _,line in ipairs(quietLines) do
        if quietBoundary(line) then
          quiet(staff and prompt or ">");boundaries=boundaries+1
        end
        if line=="Tester" then line=staff and "Tester*" or "Tester, demonic possessed gopher, demonic possessed gopher"
        elseif staff and line:find("^You are Tester") then
          line=[[You are Tester Example, a light boned and muscular bodied 57 year old Entropic Male young Elder.  You are 7'7" and weigh 239 lbs.  You are invisible.  You are ]]
        elseif staff and line=="thirsty." then line="satiated.  Your thirst is quenched."
        elseif staff and line=="None." then
          quiet(" small       average     large       mighty      heroic      fast       ")
          line=" slow       "
        elseif staff and line==" strike     " then
          quiet(" web         whip        word        dove        drake       eagle      ")
          line=" rabbit      body        spirit      paint      "
        end
        quiet(line)
      end
      eq(boundaries,fullCount-1);eq(f:input(staff and prompt or ">look"),hideFinal)
      eq(h.quiet_refresh.active,nil);eq(#f.view.state.runes.items,2)
      eq(f.view.state.character.physical.age,staff and 57 or 28)
      local groups=f.view.state.tactical.ranks[2].groups
      if staff then eq(groups[1].name,"Tester*") else eq(groups[2].count,2) end
    end
    reply(true,false);f:advance(30);reply(true,true);f:advance(30);reply(false,false)
    eq(#f.quiet,3*fullCount);eq(#f.sent,0);eq(#f.reports,0)
    assert(h:shutdown())
  end)
end)

test("starred current rank with two syraat warriors confirms refresh and stays visible on typed TAC",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    local roster="Tester*, syraat warrior, syraat warrior"
    local function reply()
      for _,line in ipairs(quietLines) do
        -- Only the current rank is present. A stale snapshot must not prove success.
        if line=="Tester" then
          eq(f:input("The swing misses."),false)
          eq(f:input("    Your right leg takes 4 points of impact damage!"),false)
          eq(f:input(roster),true)
          -- Interleaved damage makes the changed health prompt player output.
          eq(f:input("[9006] 295/299 hp, 100/100 ftg >"),false)
        elseif not line:find("^Standing in front") and not line:find("^practice target") then
          f:input(line)
        end
      end
      f:advance(1)
      local ranks=f.view.state.tactical.ranks
      eq(#ranks,1);eq(ranks[1].offset,0)
      local groups=ranks[1].groups
      eq(#groups,2);eq(groups[1].name,"Tester*")
      eq(groups[2].name,"syraat warrior");eq(groups[2].count,2)
    end
    assert(h:refreshCharacterData());reply()
    eq(#f.reports,1);eq(f.reports[1].ok,true)
    f:advance(30);reply()
    eq(#f.reports,1);eq(#f.quiet,3*fullCount);eq(#f.sent,0)
    f:sendCommand("tac")
    for _,line in ipairs({"Standing in this rank is:",roster,quietPrompt}) do eq(f:input(line),false) end
    assert(h:shutdown())
  end)
end)

test("blight raven refresh confirms TAC and repeats silently every 30 seconds",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    local row="Tester, iridescent blight raven"
    local function reply()
      groupReply(f,function(line)
        if line=="Tester" then
          eq(f:input('Friend says, "iridescent blight raven"'),false)
          eq(f:input(row),true)
          return true
        end
        return line:find("^Standing in front") or line:find("^practice target")
      end)
      local ranks=f.view.state.tactical.ranks
      eq(#ranks,1);eq(ranks[1].offset,0)
      local groups=ranks[1].groups
      eq(#groups,2);eq(groups[1].name,"Tester")
      eq(groups[2].name,"iridescent blight raven");eq(groups[2].count,1)
    end
    assert(h:refreshCharacterData());reply()
    eq(#f.reports,1);eq(f.reports[1].ok,true)
    for seconds=1,60 do
      local sent=#f.quiet
      f:advance(1)
      if seconds%30==0 then
        eq(#f.quiet,sent+fullCount);eq(f.quiet[sent+2],"tac")
        reply()
      else eq(#f.quiet,sent) end
    end
    eq(#f.reports,1);eq(#f.sent,0)
    f:sendCommand("tac")
    for _,line in ipairs({"Standing in this rank is:",row,">"}) do eq(f:input(line),false) end
    assert(h:shutdown())
  end)
end)

test("periodic TAC hides a lone rear player missing from Room.Players and keeps typed tac visible",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    local rear="Standing behind you at 1 UDs, is:"
    local row="Tester, skeleton, skeleton, skeleton, skeleton"
    for i=1,2 do
      f:advance(30)
      groupReply(f,function(line)
        if line=="Tester" then
          eq(f:input(row),true)
          eq(f:input(rear),true)
          eq(f:input("Lira"),true)
          eq(f:input("The skeleton advances towards Lira."),false)
          eq(f:input('Lira says, "Hello!"'),false)
          return true
        end
        return line:find("^Standing in front") or line:find("^practice target")
      end)
      local ranks=f.view.state.tactical.ranks
      eq(#ranks,2);eq(ranks[1].groups[2].count,4)
      eq(ranks[2].offset,-1);eq(ranks[2].groups[1].name,"Lira")
      eq(f:input("Lira"),false)
    end
    f:advance(30)
    f:sendCommand("tac")
    for _,line in ipairs({"Standing in this rank is:",row,rear,"Lira",">"}) do eq(f:input(line),false) end
    assert(h:shutdown())
  end)
end)

test("periodic TAC hides starred creatures and keeps their markers and counts in the sidebar",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    h.settings.display.auto_refresh_seconds=60
    h.quiet_refresh:settingsChanged()
    local row="Tester*, shadow spawn*, shadow spawn*, shadow spawn*"
    local rear="Standing behind you at 1 UD, is:"
    for i=1,2 do
      f:advance(60)
      groupReply(f,function(line)
        if line=="Tester" then
          eq(f:input("The attack misses."),false)
          eq(f:input(row),true)
          eq(f:input(rear),true)
          eq(f:input('Friend says, "shadow spawn*"'),false)
          eq(f:input("shadow spawn*"),true)
          return true
        end
        return line:find("^Standing in front") or line:find("^practice target")
      end)
      local ranks=f.view.state.tactical.ranks
      eq(#ranks,2);eq(ranks[1].offset,0);eq(ranks[1].groups[1].name,"Tester*")
      eq(ranks[1].groups[2].name,"shadow spawn*");eq(ranks[1].groups[2].count,3)
      eq(ranks[2].offset,-1);eq(ranks[2].groups[1].name,"shadow spawn*")
      eq(h.quiet_refresh.lastAuto.result,"11/11")
    end
    f:sendCommand("tac")
    for _,line in ipairs({"Standing in this rank is:",row,rear,"shadow spawn*",quietPrompt}) do
      eq(f:input(line),false)
    end
    assert(h:shutdown())
  end)
end)

test("unknown TAC creatures populate ranks without hiding chat or overlapping manual commands",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    local front="dusk quill, dusk quill"
    local row="Tester*, amber-tipped midge, luma"
    local rear="silver fen glider"
    assert(h:refreshCharacterData())
    groupReply(f,function(line)
      if line:find("^practice target") then
        eq(f:input("The dusk quill attacks you!"),false)
        eq(f:input(front),true)
      elseif line=="Tester" then
        eq(f:input('Friend says, "amber-tipped midge"'),false)
        eq(f:input("I don't see what you are referring to."),false)
        eq(f:input(row),true)
        eq(f:input("Standing behind you at 1 UD, is:"),true)
        eq(f:input(rear),true)
        eq(f:input(row),false)
      else return false end
      return true
    end)
    eq(#f.reports,1);eq(f.reports[1].ok,true)
    local ranks=f.view.state.tactical.ranks
    eq(#ranks,3);eq(ranks[1].groups[1].count,2)
    eq(ranks[2].groups[2].name,"amber-tipped midge");eq(ranks[2].groups[3].name,"luma")
    eq(ranks[3].offset,-1);eq(ranks[3].groups[1].name,rear)
    f:advance(30)
    eq(f:input("Standing in this rank is:"),true)
    eq(f:input(">"),true)
    eq(f:input(row),false)
    eq(f:input("Standing behind you at 2 UDs, is:"),true)
    f:sendCommand("customalias")
    eq(f:input("customalias"),false)
    f:sendCommand("tac")
    for _,line in ipairs({"Standing in this rank is:",row,">"}) do eq(f:input(line),false) end
    assert(h:shutdown())
  end)
end)

test("timer captures troll and cemetery rosters while manual TAC and combat stay visible",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    for _,line in ipairs(quietLines) do f:input(line) end
    local cave="Tester, grumpy troll, grumpy troll"
    for _,roster in ipairs({cave,"Tester, lesser spirit, skeleton, zombie"}) do
      f:advance(30)
      for _,line in ipairs(quietLines) do
        if line=="Tester" then
          eq(f:input("The grumpy troll scratches at you!"),false)
          eq(f:input('Friend says, "Hello!"'),false)
          line=roster
        elseif line:find("^practice target") then line="grumpy troll" end
        assert(f:input(line),"unexpected visible refresh row "..line)
      end
      local ranks=f.view.state.tactical.ranks
      eq(#ranks,2);eq(ranks[1].groups[1].name,"grumpy troll")
      local groups=ranks[2].groups
      if roster==cave then
        eq(groups[2].name,"grumpy troll");eq(groups[2].count,2)
      else
        eq(#groups,4);eq(groups[2].name,"lesser spirit")
        eq(groups[3].name,"skeleton");eq(groups[4].name,"zombie")
      end
    end
    eq(#f.quiet,3*fullCount);eq(#f.sent,0)
    f:advance(30)
    f:sendCommand("tac")
    for _,line in ipairs({"Standing in this rank is:",cave,">"}) do eq(f:input(line),false) end
    assert(h:shutdown())
  end)
end)

test("refresh settings change scheduling only after a successful save and persist with other options",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    eq(h:displayPreferences().auto_refresh_seconds,30)
    eq(f.options("auto_refresh",9),nil)
    eq(f.options("auto_refresh","quit"),nil)
    assert(f.options("auto_refresh",60))
    assert(f.options("auto_refresh","tac"))
    assert(f.options("movement_buttons"))
    assert(h:setSkillSettings(h:displayPreferences()))
    eq(f.saved.auto_refresh_seconds,60);eq(f.saved.auto_refresh_sections.tac,false)
    eq(DGHUD.user_settings.display.auto_refresh_sections.tac,false)
    f.failure="throw"
    eq(f.options("auto_refresh",0),nil);eq(f.options("auto_refresh","tac"),nil)
    eq(h.settings.display.auto_refresh_sections.tac,false)
    f.failure=nil
    f:advance(59);eq(#f.quiet,fullCount);f:advance(1);eq(#f.quiet,2*fullCount-1)
    eq(f.quiet[fullCount+1],"skills");eq(f.quiet[fullCount+2],"status")
    groupReply(f,function(line) return line:find("^Standing ") or line=="Tester" or line:find("^practice target") end)
    assert(f.options("auto_refresh",0))
    f:advance(240);eq(#f.quiet,2*fullCount-1)
    assert(h:refreshCharacterData());eq(#f.quiet,3*fullCount-1);eq(f.quiet[2*fullCount+1],"tac");groupReply(f)
    assert(h:shutdown())
  end)
end)

test("automatic STATUS hides rapier and minute-only dose while manual results stay visible",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    local item="  A short iron rapier."
    local dose="It has been 11 days, 7 hrs, 45 mins since your last dose of the drug."
    f:advance(30)
    groupReply(f,function(line)
      if line=="  ::: Equipment Readied :::" then
        f:sendCommand("open pouch")
        eq(f:input(dose),true)
        eq(f:input("You open the closed striped burlap pouch."),false)
      elseif line=="  A wooden boomerang." then
        eq(f:input(" ** Current fatigue: 70 out of 80"),false)
        eq(f:input(item),true)
        eq(f:input("  An obsidian flamberge."),true)
        f:sendCommand("look")
        for _,row in ipairs({"[Shadowy Paths of Taath]","A long bronze dagger and a steel helm are here.",
            "You find its silver coins.", "The ork scratches at you!", "The attack misses."}) do
          eq(f:input(row),false)
        end
        return true
      end
    end)
    eq(f.view.state.equipment.items[1],"A short iron rapier")
    eq(f.view.state.equipment.items[2],"An obsidian flamberge")
    eq(f:input(item),false);eq(f:input(dose),false)
    f:advance(30)
    f:sendCommand("status")
    for _,row in ipairs({"Body Armor: 4%.",dose,"  ::: Equipment Readied :::",item,">"}) do
      eq(f:input(row),false)
    end
    assert(h:shutdown())
  end)
end)

test("periodic TAC and STATUS hide undead and enchanted boots but retain both snapshots",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    f:advance(30)
    local boots="A pair of gilded crimson leather boots of wandering"
    vitalsReply(f,function(line)
      if line=="Tester" then
        eq(f:input("Tester, wight"),true)
        eq(f:input("Standing behind you at 1 UD, is:"),true)
        eq(f:input("vengeful presence"),true)
        return true
      elseif line=="  A wooden boomerang." then
        eq(f:input("  "..boots.."."),true)
        return true
      end
    end)
    eq(f:input(quietPrompt),true)
    local ranks=f.view.state.tactical.ranks
    eq(#ranks,3);eq(ranks[2].groups[2].name,"wight")
    eq(ranks[3].groups[1].name,"vengeful presence")
    eq(f.view.state.equipment.items[1],boots)
    f:advance(30)
    f:sendCommand("TAC");f:sendCommand("status")
    for _,line in ipairs({"Standing in this rank is:","Tester, wight","Standing behind you at 1 UD, is:",
        "vengeful presence","Body Armor: 4%.","  ::: Equipment Readied :::","  "..boots..".",">"}) do
      eq(f:input(line),false)
    end
    assert(h:shutdown())
  end)
end)

test("repeated quiet STATUS hides enchanted boots while movement and recovery remain visible",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    local item="A pair of gilded crimson leather boots of wandering"
    for i,dir in ipairs({"n","e","w","sw"}) do
      local row=(i%2==1 and "" or "  ")..item.."."
      f:advance(30)
      groupReply(f,function(line)
        if line~="  A wooden boomerang." then return end
        eq(f:input(row),true)
        eq(f:input(" ** Current hit points: 165 out of 166"),false)
        eq(f:input(" ** Current fatigue: 63 out of 70"),false)
        f:sendCommand(dir)
        for _,row in ipairs({">"..dir,"[Upper Graveyard]","An open steel gate is here.",
            "This area is not illuminated.","Obvious paths: east south southwest."}) do
          eq(f:input(row),false)
        end
        return true
      end)
      eq(h.quiet_refresh.active,nil)
      eq(f.view.state.equipment.items[1],item)
      eq(f:input(row),false) -- the same text outside a report stays visible
    end
    eq(#f.quiet,5*fullCount);eq(#f.sent,4)
    assert(h:shutdown())
  end)
end)

test("a manual request between reading and hiding a matching refresh row preserves it",function()
  for _,cmd in ipairs({"tac","stat"}) do
    withRoot(function()
      local h,f=reloadedQuietRuntime()
      if cmd=="tac" then eq(f:input("Standing in this rank is:"),true)
      else eq(f:input("Body Armor: 4%."),true);eq(f:input("  ::: Equipment Readied :::"),true) end
      local quiet=h.quiet_refresh
      local hide=quiet.hide
      function quiet:hide(value)
        f:sendCommand(cmd)
        return hide(self,value)
      end
      eq(f:input(cmd=="tac" and "Tester, ork" or "  A wooden shield."),false)
      assert(h:shutdown())
    end)
  end
end)

test("login, timed and button refreshes publish cure-all and clear an explicit empty elemental list",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime()
    local function reply(rows)
      groupReply(f,function(line)
        if line:find("force       -",1,true) then
          for _,row in ipairs(rows) do assert(f:input(row),"leaked rune "..row) end
          return true
        elseif line==" strike     " then
          assert(f:input(" essence     net         protection  rabbit     "))
          return true
        end
      end)
    end
    f:login()
    reply({"   comfort - 100 weaves remain   cure-all - 19 weaves remain","   restore - 70 weaves remain"})
    eq(f.reports[1].ok,true);eq(#f.view.state.runes.items,3)
    eq(f.view.state.runes.items[1].name,"Cure-all")
    eq(_G.DGHUD.runes.getRemaining("cure-all"),19);eq(_G.DGHUD.runes.values.cure_all,19)
    eq(_G.DGHUD.runes.getRemaining("all"),nil)
    f:advance(30)
    reply({"   cure-all - 1 weave remain   restore - 69 weaves remain"})
    eq(#f.reports,1);eq(#f.view.state.runes.items,2);eq(f.view.state.runes.items[1].remaining,1)
    eq(_G.DGHUD.runes.getRemaining("cure-all"),1)
    assert(h:refreshCharacterData());reply({"None."})
    eq(f.reports[2].ok,true);eq(#f.view.state.runes.items,0)
    eq(_G.DGHUD.runes.getRemaining("cure-all"),nil);eq(_G.DGHUD.runes.values.cure_all,nil)
    eq(table.concat(f.sent,","),"who all");eq(#f.quiet,3*fullCount)
    assert(h:shutdown())
  end)
end)

test("damaged or contradictory quiet rune tables cannot replace the last confirmed counts",function()
  withRoot(function()
    local h,f=reloadedQuietRuntime()
    groupReply(f)
    for i,rows in ipairs({{},{"None."," force - 1 weave remain"},{" force - 1 weave remain","None."},
        {" force - 1 weave remain","   cure-all - ??? weaves remain"},
        {" force - 1 weave remain","   life-force - 3 weaves remain"}}) do
      assert(h:refreshCharacterData())
      groupReply(f,function(line)
        if not line:find("force       -",1,true) then return end
        for _,row in ipairs(rows) do f:input(row) end
        return true
      end)
      eq(f.reports[i].ok,false);assert(f.reports[i].message:find("INFO MAGICK",1,true))
      eq(#f.view.state.runes.items,2);eq(f.view.state.runes.items[1].remaining,59)
    end
    eq(#f.sent,0);assert(h:shutdown())
  end)
end)

test("manually typed INFO MAGICK stays visible and publishes the full hyphenated name",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=reloadedQuietRuntime();groupReply(f)
    f:sendCommand("INFO MAGICK")
    for _,line in ipairs({runeHeader,"  comfort - 91 weaves remain   cure-all - 4 weaves remain",
        modifierHeading," small average",shapeHeading," essence",runeFooter,">"}) do eq(f:input(line),false) end
    eq(#f.view.state.runes.items,2);eq(f.view.state.runes.items[1].name,"Cure-all")
    eq(_G.DGHUD.runes.getRemaining("cure-all"),4);eq(_G.DGHUD.runes.getRemaining("all"),nil)
    assert(h:shutdown())
  end)
end)


test("full health prompts require an owned section, and manual INFO MAG stays visible during a refresh",function()
  withRoot(function()
    local h,f=quietRuntime(true)
    local prompt="[9006] 299/299 hp, 100/100 ftg >"
    eq(f:input(prompt),false);eq(f:input("Skill Remain Level"),true)
    eq(f:input(prompt),true);eq(f:input(prompt),false)
    eq(f:input("Standing in this rank is:"),true);eq(f:input("Tester*"),true)
    eq(f:input(prompt.."look"),false);eq(f:input(prompt),false)
    eq(f:input("Body Armor: 4%."),true)
    eq(f:input('Someone says, "Hello!"'),false);eq(f:input(prompt),false)
    eq(f:input("Items equipped:"),true)
    f:sendCommand("info mag");eq(f:input(prompt),false)
    for _,line in ipairs({"You have the following elemental runes available to you...",
      "   force - 62 weaves remain","You may use the following modifier runes upon them...",
      " small average large mighty heroic fast"," slow","You may use them with the following shapes...",
      " jackal tiger vulture bear net protection","See INFO RUNESPELLS for memorized corridors.",prompt}) do
      eq(f:input(line),false)
    end
    assert(h:shutdown())
  end)
end)

test("quiet STATUS and INFO update posture and switched characters never inherit it",function()
  withRoot(function()
    local h,f=quietRuntime()
    function f:setPostureVariables(s) self.standing,self.sitting=s.standing,s.sitting end
    f:login()
    f:input("You stand up.");eq(f.standing,true);eq(f.sitting,false)
    for _,row in ipairs(quietLines) do
      f:input(row)
      if row:find("of the area",1,true) then eq(f:input("You are seated."),true) end
    end
    eq(f.standing,false);eq(f.sitting,true);eq(f.view.state.vitals.sitting,true)
    f:input("You are already standing!");eq(f.standing,true);eq(f.sitting,false)
    f:advance(30)
    for _,row in ipairs(quietLines) do
      f:input((row:gsub("247 lbs%.","247 lbs. You are seated.")))
    end
    eq(f.standing,false);eq(f.sitting,true)
    h:onCharacterExit();eq(f.standing,nil);eq(f.sitting,nil)
    assert(h:shutdown())
  end)
end)

test("smart alerts wait until quiet rows finish, never send commands, and drop on character exit",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login()
    local notices,sounds={},0
    function f:reportSmartAlert(msg) notices[#notices+1]=msg end
    h.chat_sounds={play=function(_,key) eq(key,"combat");sounds=sounds+1 end}
    local smart=h.insights.smart
    smart.data.modes.hp="sound";smart.data.modes.fatigue="sound"
    local v={hp=90,hp_max=100,fatigue=80,fatigue_max=100}
    f.gmcp={Char={Status={name="Tester"},Vitals=v}}
    f:event("gmcp.Char.Vitals")
    v.hp,v.fatigue=20,20
    f:event("gmcp.Char.Vitals");f:advance(1);eq(#notices,0)
    groupReply(f);f:advance(1);eq(#notices,2);eq(sounds,1)
    f:event("gmcp.Char.Vitals");f:advance(1);eq(#notices,2)
    eq(#f.sent,1);eq(#f.quiet,fullCount)
    v.hp=90;f:event("gmcp.Char.Vitals");v.hp=10;f:event("gmcp.Char.Vitals")
    h:onCharacterExit();f:advance(1);eq(#notices,2)
    assert(h:shutdown())
  end)
end)

test("Gains uses confirmed training between silent SKILLS reports without sending extra commands",function()
  withRoot(function()
    local hud,f=quietRuntime()
    local function refresh(row)
      for i,line in ipairs(quietLines) do
        f:input(i==2 and row or line)
      end
      eq(hud.quiet_refresh.active,nil)
    end
    f.gmcp={Char={Status={name="Tester",class="Cleric"},Vitals={hp=10,hp_max=10}}}
    f:login();eq(hud:characterReport().showLayHands,true)
    refresh("*Channeling                0      2")
    eq(hud:characterReport().showLayHands,true)
    f:input(">train raise 9");f:input("We do not offer that skill here.")
    f:input(">train raise 41");f:input("[DGHUD Quick Commands] trainall finished.")
    f:input("You step forward and speak with a trainer...")
    f:input("There you are given advanced instruction in the Channeling skill until your return.")
    f:input("");f:input("Due to your diligent training, you have gained additional fatigue!")
    f:input("");eq(f:input("Your intelligence has increased!"),false)
    local row=hud:characterReport().session.raises[1]
    eq(row.skill,"Channeling");eq(row.from,2);eq(row.to,nil)
    f:advance(30);refresh(" Channeling                203    3")
    local s=hud:characterReport().session
    eq(s.attributes.Intelligence,1);eq(#s.raises,1);eq(s.raises[1].to,3)
    f.gmcp.Char.Status.class="Fighter"
    local hidden=hud:characterReport()
    eq(hidden.showLayHands,false);eq(hidden.session.raises[1].skill,nil)
    eq(hidden.session.attributes.Intelligence,1);eq(#hidden.stat_progress.groups[1].skills,0)
    f.gmcp.Char.Status.class="Cleric"
    eq(hud:characterReport().session.raises[1].skill,"Channeling")
    eq(#f.sent,1);eq(#f.quiet,2*fullCount)
    assert(hud:shutdown())
  end)
end)

test("list pins update sidebar data in place without sending or touching collected skills or runes",function()
  withRoot(function()
    local h,f=runeShop()
    local smart=h.insights.smart
    local pinned={}
    function smart:pins(owner) eq(owner,"tester");return pinned end
    function smart:pin(owner,name) eq(owner,"tester");pinned[name]=not pinned[name] or nil;return true end
    local store={runes={},spells={}}
    function store:load(owner) eq(owner,"tester");return {runes=self.runes,spells=self.spells} end
    function store:toggle(owner,kind,name)
      eq(owner,"tester");self[kind][name:lower()]=true;return true
    end
    h.list_pins.store=store;h.list_pins:reset()
    local quiet,sent=#f.quiet,#f.sent
    local report=assert(f.options("list_pins"))
    eq(report.owner,"tester");eq(#report.skills,2)
    eq(#report.runes,2);eq(#report.spells,2)
    eq(f.view.state.runes.items[1].name:lower(),"metal")
    local function add(kind,label)
      for _,row in ipairs(report[kind]) do
        if row.name:lower()==label then
          return assert(f.options("toggle_pin",kind,{owner=report.owner,name=row.name}))
        end
      end
      error("Missing "..label)
    end
    add("runes","force");add("spells","warrior's agility")
    eq(f.view.state.runes.items[1].remaining,62)
    eq(f.view.state.spells.items[1].alias,"or")
    eq(h.collector.snapshot.runes.items[1].remaining,59)
    eq(h.spells.items[1].alias,"fist")
    add("skills","biting");eq(f.view.state.skill_pins.biting,true)
    assert(f.options("pin_skill","Biting"));eq(f.view.state.skill_pins.biting,nil)
    eq(#f.quiet,quiet);eq(#f.sent,sent)
    h:onCharacterExit();eq(f.options("list_pins"),nil)
    h:shutdown()
  end)
end)

test("manual magic reports use the same character pins as the sidebar and quiet reports never rewrite the main display",function()
  withRoot(function()
    local h,f=quietRuntime(false,true)
    f.gmcp={Char={Status={name="Tester",class="RuneMage"},Vitals={hp=10,hp_max=10}}}
    h.list_pins.store={load=function() return {runes={metal=true},spells={["warrior's agility"]=true}} end}
    f:login();groupReply(f)
    local display=assert(h.skill_display.magic)
    eq(display.runes,nil);eq(display.spells,nil);eq(f.changedRows,nil)
    local function check(kind,command,lines)
      f:sendCommand(command)
      for _,line in ipairs(lines) do eq(f:input(line),false) end
      local timer=assert(display[kind].timer)
      local run=assert(f.timers[timer]);f.timers[timer]=nil;run()
      local rows=assert(f.changedRows);f.changedRows=nil
      return rows
    end
    local m=check("runes","info magick",{runeHeader,""," force - 6 weaves remain   metal - 99 weaves remain","","You may use the following modifier runes upon them...","None.",runeFooter,">"})
    eq(m[1].display_text," metal - 99 weaves remain   force - 6 weaves remain")
    eq(f.view.state.runes.items[1].remaining,99)
    local s=check("spells","info runespells",{"You have prepared the following corridors...","","Corridor   Name                 Name       Al #cast","1 Force fist (fist)[N] 4","2 Warrior's agility (or)[N] 2","",">"})
    eq(s[1].display_text,"2 Warrior's agility (or)[N] 2")
    eq(f.view.state.spells.items[1].casts,2)
    f:advance(30);groupReply(f)
    eq(display.runes,nil);eq(display.spells,nil);eq(f.changedRows,nil)
    eq(#f.quiet,2*fullCount);h:shutdown()
  end)
end)

test("refresh clock reads game time through combat and manual TIME remains visible with or without a prompt",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login();groupReply(f)
    eq(h:clockDisplay().game_time,"8:07 PM")
    eq(h.collector.snapshot.time.day,47)
    eq(h.collector.snapshot.time.month_name,"Rina")
    periodicOnly(h,"time");f.quiet={}
    f:advance(29);eq(#f.quiet,0);f:advance(1);eq(#f.quiet,1);eq(f.quiet[1],"time")
    eq(f:input(serverTime),true)
    eq(f:input('Friend says, "The time is 9:36."'),false)
    eq(f:input("The grumpy troll scratches at you!"),false)
    eq(f:input("Today is the 62nd day of Majus in the year 362. The time is 5:32."),true)
    eq(f:input("You have been adventuring for 1 sec this session."),true)
    eq(h:clockDisplay().game_time,"5:32 AM");eq(h.collector.snapshot.time.day,62)
    eq(h.quiet_refresh.lastAuto.result,"1/1")
    eq(f:input(">"),true);eq(f:input(">"),false)
    f:advance(30);eq(f.quiet[2],"time");f:sendCommand("TIME")
    for _,line in ipairs({serverTime,"",worldTime,"",sessionTime}) do eq(f:input(line),false) end
    eq(h:clockDisplay().game_time,"8:07 PM")
    eq(f:input("Target is the 1st skeleton."),false)
    eq(f:input(">"),false);eq(h.collector.active,nil);eq(h.collector.prompt_nudge,nil)
    f:advance(11);eq(table.concat(f.sent,","),"who all,TIME")
    eq(#f.reports,1)
    h:shutdown()
  end)
end)

test("time section accepts historical server clocks and never uses real time for bad replies",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login()
    groupReply(f,function(s) return s==worldTime end)
    eq(f.reports[1].ok,false);assert(f.reports[1].message:find("TIME",1,true))
    eq(h:clockDisplay().game_time,"—");eq(#f.view.state.runes.items,2)
    assert(h:refreshCharacterData());groupReply(f)
    eq(f.reports[2].ok,true);eq(h:clockDisplay().game_time,"8:07 PM")
    periodicOnly(h,"time");f:advance(30)
    for _,line in ipairs({"Current time is: Wed Sep  2 00:40:30 2026 EST.",
        "It is now 3:22 am on the 4th day of the 8th month in the year 362.",
        "You have been adventuring for 14 secs this session.",">"}) do eq(f:input(line),true) end
    eq(h:clockDisplay().game_time,"3:22 AM")
    f:advance(30)
    eq(f:input("Server local time is: Mon Sep 14 01:13:51 2026 (pacific)."),true)
    eq(f:input("Today is the 59th day of Majus in the year 362. The time is 30:86."),false)
    eq(f:input(sessionTime),true)
    eq(h.quiet_refresh.lastAuto.result,"0/1")
    eq(h:clockDisplay().game_time,"3:23 AM")
    eq(f:input("You have been adventuring for 1 sec this session."),false)
    h:shutdown()
  end)
end)

test("Game Time switch affects only periodic checks and respects existing all-disabled profiles",function()
  withRoot(function()
    local off={}
    for _,cmd in ipairs(Settings.refreshCommands) do if cmd~="time" then off[cmd]=false end end
    eq(Settings.refreshSections(off).time,false)
    off.skills=true;eq(Settings.refreshSections(off).time,true)
    local h,f=quietRuntime()
    f:login();groupReply(f);f.quiet={}
    assert(f.options("auto_refresh","time"));eq(f.saved.auto_refresh_sections.time,false)
    f:advance(30);eq(#f.quiet,fullCount-1)
    for _,command in ipairs(f.quiet) do assert(command~="time") end
    groupReply(f,function(s) return s==serverTime or s==worldTime or s==sessionTime end)
    eq(h:clockDisplay().game_time,"8:08 PM")
    f.quiet={};assert(h:refreshCharacterData());eq(table.concat(f.quiet,","),refreshCommands)
    groupReply(f);eq(h:clockDisplay().game_time,"8:07 PM")
    eq(table.concat(f.sent,","),"who all")
    h:shutdown()
  end)
end)

test("a confirmed local trainer list narrows the fresh zero-use queue without sending another list",function()
  withRoot(function()
    _G.DGHUD={}
    local hud,f=quietRuntime()
    f.gmcp={Room={Info={num=184}},Char={Status={name="Tester"}}}
    hud.trainers:start("Tester")
    f:event("sysDataSendRequest","train list")
    for _,line in ipairs({"New skills we can teach you:","None.","Existing skills we can train you in (when you are ready):",
      "  7. Shield Use          42. First Aid ","We can only train through rank 5 in any skill we offer here."}) do f:input(line) end
    assert(hud.trainers:report():find("Room 184"))
    assert(hud:runQuickAction("trainall"))
    for _,line in ipairs({"Skill Remain Level","*Dodging 0 1","*Shield Use 0 4","*Channeling 0 1","*First Aid 0 2","Quickdraw 9 1",">"}) do f:input(line) end
    local op=hud.quick_actions.current
    eq(#op.queue,2);eq(op.queue[1],"train raise 42");eq(op.queue[2],"train raise 7")
    eq(table.concat(f.sent,","),"skill")
    hud:shutdown()
  end)
end)

test("timer ticks keep walker and ready state current without a full refresh",function()
  local scheduled,walked,shown=nil,{},{}
  local rt=3
  local h={roundtime_display=rt,adapter={schedule=function(_,n,fn) eq(n,1);scheduled=fn;return 99 end},
    roundtime={tick=function() rt=rt-1;return rt end},
    view={updateCountdown=function(_,n) shown[#shown+1]=n;return true end},
    walker={onRoundtime=function(_,n) walked[#walked+1]=n end},
    refresh=function() error("full update on timer") end}
  h.scheduleRoundtimeTick=Main.scheduleRoundtimeTick
  h:scheduleRoundtimeTick()
  for i=1,3 do local fn=scheduled;scheduled=nil;fn() end
  eq(scheduled,nil);eq(table.concat(shown,","),"2,1,0");eq(table.concat(walked,","),"2,1,0")
end)

test("smart mode saves per profile without changing interval, sections or explicit refresh",function()
  withRoot(function()
    _G.DGHUD={}
    local h,f=quietRuntime(false,false,{})
    eq(h:displayPreferences().smart_refresh,false)
    assert(f.options("auto_refresh","smart"))
    eq(f.saved.smart_refresh,true);eq(h.settings.display.smart_refresh,true)
    eq(f.saved.auto_refresh_seconds,60);eq(f.saved.auto_refresh_sections.tac,true)
    f:login();eq(table.concat(f.quiet,","),refreshCommands);groupReply(f)
    assert(f.options("auto_refresh",120));eq(f.saved.smart_refresh,true)
    assert(f.options("auto_refresh","smart"));eq(f.saved.smart_refresh,false)
    assert(h:shutdown())
  end)
end)

test("Account Info records the personal level before Insights consumes it without extra commands",function()
  withRoot(function()
    _G.DGHUD={}
    local hud,f=quietRuntime()
    f.gmcp={Char={Status={name="Tester",class="Cleric"},Vitals={hp=10,hp_max=10}}}
    f:login()
    for i,line in ipairs(quietLines) do f:input(i==2 and "*Channeling                0      7" or line) end
    eq(hud.insights:trainingLevel("other","Channeling"),nil)
    local sent,quiet=#f.sent,#f.quiet
    f:input("There you are given advanced instruction in the Channeling skill until your return.")
    f:input("Your intelligence has increased!")
    f:input("It will take about 1 hr, 30 mins (real-time) to complete your training...")
    f:input("As this character is out-of-play until Mon Dec 28 14:18:06 2026 PST, you are being returned to the menu...")
    local row=hud.training_returns.rows.tester
    eq(row.skill,"Channeling");eq(row.targetLevel,8);eq(row.totalSeconds,5400)
    eq(hud:characterReport().session.raises[1].from,7)
    eq(hud.insights:trainingLevel("tester","Channeling"),nil)
    eq(#f.sent,sent);eq(#f.quiet,quiet)
    assert(hud:shutdown())
  end)
end)

test("quiet refresh consumes each matching sent marker once without counting it as report data",function()
  withRoot(function()
    local hud,f=quietRuntime()
    eq(f:input("[sent] info"),false)
    f:login()
    local batch=hud.quiet_refresh.active
    for _,command in ipairs(Settings.refreshCommands) do
      eq(f:input("[sent] "..command),true)
    end
    eq(batch.prompts,0);eq(next(batch.seen),nil);eq(next(batch.rows),nil)
    eq(f:input("[sent] status"),false)
    eq(f:input("[sent] who all"),false)
    eq(f:input("[sent] info Rath"),false)
    eq(f:input('Lira says, "[sent] tac"'),false)
    for _,line in ipairs(quietLines) do
      if line:find("You are Tester",1,true) then
        line=[[You are Tester Example, a heavy boned and muscular bodied 24 year old Orderly Male 2nd stage, winged blue Dragon. You are 7'8" and]]
      elseif line=="thirsty." then line="weigh 262 lbs. You are currently 15 feet above the ground." end
      local hidden=f:input(line)
      if line~="" then assert(hidden,line) end
    end
    eq(hud.quiet_refresh.active,nil);eq(f.view.state.character.physical.age,24)
    eq(hud.collector.snapshot.info.physical.weight,262)
    eq(table.concat(f.sent,","),"who all")
    eq(f:input("[sent] info"),false)
    hud:shutdown()
  end)
end)

test("quiet INFO updates a winged Dragon and leaves manual INFO and combat visible",function()
  withRoot(function()
    local hud,f=quietRuntime()
    local first=[[You are Tester Example, a heavy boned and muscular bodied 24 year old Orderly Male 2nd Stage,]]
    local second=[[winged Dragon. You are 7'8" and weigh 262 lbs. You are lying down. You are immobilized.]]
    f:login()
    for _,line in ipairs(quietLines) do
      if line:find("You are Tester",1,true) then
        eq(f:input(first),true)
        eq(f:input("The guard strikes you!"),false)
      elseif line=="thirsty." then
        eq(f:input(second),true)
        eq(f:input("You are immobilized."),false)
      else f:input(line) end
    end
    eq(hud.quiet_refresh.active,nil)
    local data=hud.collector.snapshot.info
    eq(data.character.race,"Dragon")
    eq(data.physical.life_stage,"2nd Stage, winged")
    eq(data.physical.weight,262)
    f:advance(30)
    assert(hud.quiet_refresh.active)
    f:sendCommand("info")
    eq(f:input(first),false)
    eq(f:input(second),false)
    hud:shutdown()
  end)
end)

test("typed INFO during a background read keeps its echo and the entire biography visible",function()
  withRoot(function()
    local hud,f=quietRuntime()
    f:login()
    f:event("sysDataSendRequest","info")
    eq(f:input("[sent] info"),false)
    local line=[[You are Tester Example, a light boned and skinny bodied 28 year old Orderly Male young Leuian. You are 7'8" and weigh 262 lbs. You are unconscious.]]
    eq(f:input(line),false)
    eq(f:input("HP: 20 of 35 Ftg: 30 of 42 Carry: 16 of 290 lbs."),false)
    eq(f:input("You are unconscious."),false)
    hud:shutdown()
  end)
end)

test("late sent receipts never become INFO content or consume the player's prompt",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login()
    local b=h.quiet_refresh.active
    local title=[[You are Tester Example, a light boned and skinny bodied 28 year old Orderly Male young Leuian. You are 7'8" and weigh 262 lbs.]]
    eq(f:input(title),true)
    eq(f:input("[sent] tac"),true)
    eq(f:input("[sent] info"),true)
    eq(f:input("[sent] info"),false)
    eq(#b.rows.info,1);eq(b.rows.info[1],title);eq(b.prompts,1)
    f:event("sysDataSendRequest","look")
    eq(f:input(">"),false)
    h:shutdown()
  end)
end)

test("login refresh populates equipment and one quiet fuel check without extra sends",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login()
    for _,line in ipairs(quietLines) do
      if line:find("(right hand)",1,true) then
        for _,row in ipairs({"  A short iron dagger [1.1 lb] (right hand)",
            "  A glowing small lantern [2.5 lbs] (left hand)","  A copper armor [33.0 lbs] (body armor)"}) do
          assert(f:input(row))
        end
      else f:input(line) end
    end
    local function slots() return f.view.state.equipment.slots end
    eq(slots().right,"A short iron dagger");eq(slots().left,"A glowing small lantern");eq(slots().armor,"A copper armor")
    f:advance(1);eq(f.quiet[fullCount+1],"look at lantern")
    eq(f:input("[sent] look at lantern"),true)
    eq(f:input("It looks like a glowing small lantern."),true)
    eq(f:input("The eagle claws at you!"),false)
    eq(f:input("It appears to have 340 minute(s) worth of light left."),true)
    eq(f:input(">"),true);eq(slots().seconds,340*60)
    f:advance(8);eq(slots().seconds,340*60-8);eq(#f.quiet,fullCount+1)
    f:sendCommand("look at lantern")
    eq(f:input("It looks like a glowing small lantern."),false)
    eq(f:input("It appears to have 235 minute(s) worth of light left."),false)
    eq(f:input("You extinguish your glowing small lantern."),false)
    eq(slots().left,nil);eq(slots().seconds,nil)
    f:input("You strap the iron shield to your left arm.");eq(slots().left,"iron shield")
    h:shutdown()
  end)
end)

test("light check waits through rest and cancels on character exit",function()
  withRoot(function()
    local h,f=quietRuntime();f:login()
    for _,line in ipairs(quietLines) do f:input(line) end
    f:input("You light the wooden torch.")
    f:input("You settle in to rest.");f:advance(3);eq(#f.quiet,fullCount)
    f:input("You stir from your rest.");f:advance(1);eq(f.quiet[fullCount+1],"look at torch")
    f:input("Dragon's Gate Menu")
    eq(f:input("It looks like a flaming wooden torch."),false)
    eq(f:input("It appears to have 10 minute(s) worth of light left."),false)
    eq(h.equipped:display(f.clock).left,nil)
    h:shutdown()
  end)
end)

test("an earlier inventory in the refresh cannot restore a light removed before the batch ends",function()
  withRoot(function()
    local h,f=quietRuntime()
    f:login()
    f:input("You light the wooden torch.")
    for _,row in ipairs(quietLines) do
      if row:find("(right hand)",1,true) then
        f:input("  A flaming wooden torch [1.0 lb] (left hand)")
      else f:input(row) end
      if row=="You have 3 second(s) remaining!" then
        f:input("You extinguish your flaming wooden torch.")
      end
    end
    f:advance(1)
    eq(h.last_state.equipment.slots.left,nil)
    eq(#f.quiet,fullCount)
    f:sendCommand("inventory")
    for _,row in ipairs({"Items equipped:","  A wooden shield [3.0 lbs] (shield arm)",
      "Items carried:","  A wooden torch [1.0 lb]","Your inventory totals 4.0 lbs.",">"}) do
      eq(f:input(row),false)
    end
    eq(h.last_state.equipment.slots.left,"A wooden shield")
    h:shutdown()
  end)
end)

test("sustained lag combines redraws, spaces saves and recovers after twelve seconds",function()
  local load=require("hud_load")
  local t,draws,writes=100,0,0
  local h={started=true,view={},sheets={flush=function() writes=writes+1 end}}
  h.adapter={chatSoundTime=function() return t end,
    schedule=function(_,delay,fn) eq(delay,0.08);return fn end}
  function h:refresh(kind) eq(kind,"vitals");draws=draws+1 end
  load.pulse(h);eq(load.queue(h),false)
  t=t+2;load.pulse(h);eq(load.queue(h),false)
  t=t+2;load.pulse(h);assert(h.view.reduced_load)
  assert(load.queue(h));local frame=h.vitalFrame
  for i=1,10 do assert(load.queue(h));eq(h.vitalFrame,frame) end
  frame();eq(draws,1)
  for i=1,4 do t=t+1;load.pulse(h) end
  eq(writes,3)
  t=t+1;load.pulse(h);eq(writes,4)
  for i=1,7 do t=t+1;load.pulse(h) end
  eq(h.reduced_load,nil);eq(h.view.reduced_load,nil);eq(load.queue(h),false)
  load.done(h,t-.1);load.done(h,t-.1);assert(load.queue(h))
  frame=h.vitalFrame;load.reset(h);frame();eq(draws,1)
  t=t+300;load.pulse(h);eq(h.reduced_load,nil)
end)
