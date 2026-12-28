-- Controller owns identity, live input, disconnects and checkpoint scheduling.
-- Store only per-character metrics and structured details, never raw lines.
local Storage=require("character_storage")
local Import=require("stat_import")
local Progress=require("stat_progress")
local SkillSort=require("skill_sort")
local Combat=require("combat_events")
local Recovery=require("recovery_events")
local Hunt=require("hunt")
local History=require("hunt_history")
local Dashboard=require("character_dashboard")
local Training=require("training_assistant")
local Records=require("practice_records")
local Levels=require("skill_outcomes")
local Stances=require("stance_insights")
local Details=require("combat_details")
local Smart=require("smart_alerts")
local Estimate=require("healing_estimate")
local Journal=require("journal")
local Insights={}
Insights.__index=Insights

local function now(self)
  local ok,t=pcall(self.clock)
  if ok and type(t)=="number" and t>=0 and t<1e12 then return math.floor(t) end
end

local function active(self)
  return self.running and self.run and self.run.lease==self.lease
end

-- Keep a high-water mark across clock corrections. Never serialize a login
-- time or extrapolate elapsed time across a disconnect or process restart.
local function advance(self)
  if not active(self) then return end
  local t=now(self)
  if not t then self.last=nil; return end
  if not self.last then self.last=t; return end
  if t<=self.last then return end
  local elapsed=t-self.last
  self.last=t
  local run=self.run
  Journal.time(run,t-elapsed,t)
  if run.hunt.running then run.hunt.seconds=run.hunt.seconds+elapsed end
  if run.stances.current~="Unknown" then Stances.event(run.stances,{seconds=elapsed}) end
  run.session.seconds=run.session.seconds+elapsed
  run.session.practice.seconds=run.session.practice.seconds+elapsed
  run.session.practice.efficiencySeconds=run.session.practice.efficiencySeconds+elapsed
  run.interval.efficiencySeconds=run.interval.efficiencySeconds+elapsed
  run.interval.seconds=run.interval.seconds+elapsed
  run.session.practice.healSeconds=run.session.practice.healSeconds+elapsed
  run.session.practice.detailSeconds=run.session.practice.detailSeconds+elapsed
  run.interval.healSeconds=run.interval.healSeconds+elapsed
  run.interval.detailSeconds=run.interval.detailSeconds+elapsed
  if run.lifetime then
    Dashboard.elapsed(run.lifetime,t-elapsed,t)
    run.lifetime.practice.efficiencySeconds=run.lifetime.practice.efficiencySeconds+elapsed
    run.lifetime.seconds=run.lifetime.seconds+elapsed
    run.lifetime.practice.seconds=run.lifetime.practice.seconds+elapsed
    run.lifetime.practice.healSeconds=run.lifetime.practice.healSeconds+elapsed
    run.lifetime.practice.detailSeconds=run.lifetime.practice.detailSeconds+elapsed
    run.dirty=true
  end
end

function Insights.new(options)
  options=options or {}
  local store=Storage.new(options)
  local enabled,err,retry=store:preference()
  return setmetatable({retryPreference=retry,store=store,history=History.new(options),smart=Smart.new(options),enabled=enabled==true,preferenceError=err,
    trainingPeriod=options.trainingPeriod,
    clock=options.clock or os.time,healClock=options.healClock or options.clock or os.time,
    pending=options.handoff,lease={},adapter=options.adapter},Insights)
end

local function loadLifetime(self)
  local run=self.run
  run.lifetime,run.expected,run.dirty,run.error,run.retryRead=nil,nil,false,nil,nil
  run.lifetimeSamples={}
  run.huntHistory=nil
  if not self.enabled then return end
  local data,bytes,retry=self.store:load(run.key)
  if data then
    run.lifetime,run.expected=data,bytes
    local history,err=self.history:load(run.key)
    run.huntHistory=history or {entries={},error=err}
  else run.error,run.retryRead=bytes,retry end
end

local function result(self)
  local err=self.preferenceError or (self.run and self.run.error)
  if err then return nil,err end
  return true
end

function Insights:start(name)
  local key=Storage.key(name)
  if active(self) and key==self.run.key then return result(self) end
  local token=self.pending
  self.pending=nil
  local ok,err=self:stop()
  self.run=nil
  if not key then return nil,"A confirmed character is required." end

  -- A token is transferable once, only in the same profile. A retired HUD can
  -- no longer deliver callbacks or checkpoint the new owner's session.
  local old=type(token)=="table" and token.run
  if type(old)=="table" and self.store.home and token.home==self.store.home
      and old.key==key and old.lease==token.lease and type(token.lease)=="table"
      and type(old.session)=="table" then
    self.run=old
    old.lease=self.lease
    -- A failed opt-out must not quietly resume writes on a package reload.
    if token.unsavedOptOut then
      self.retryPreference=nil
      self.enabled=false
      self.preferenceError="History is off for this session. Could not save that preference."
    end
    if not self.enabled or not old.lifetime then loadLifetime(self)
    elseif not old.huntHistory then
      local history,err=self.history:load(old.key)
      old.huntHistory=history or {entries={},error=err}
    end
  else
    self.run={name=name,key=key,session=Storage.empty(),lease=self.lease}
    loadLifetime(self)
  end
  -- Update handoff may contain a prior release's unextended session.
  local run=self.run
  run.session.practice=Storage.practice(run.session.practice)
  if run.lifetime then run.lifetime.practice=Storage.practice(run.lifetime.practice) end
  run.interval=Storage.practice(run.interval)
  run.samples=run.samples or {}
  run.intervalSamples=run.intervalSamples or {}
  run.lifetimeSamples=run.lifetimeSamples or {}
  run.hunt=Hunt.new(run==old and token.hunt or run.hunt)
  run.hunt:location(run.lastRoom,run.lastRoomName)
  run.upkeep=run.upkeep or {}
  run.intervalUpkeep=run.intervalUpkeep or {}
  if not run.stances or not self.enabled then Stances.open(run,self.store) end
  Journal.start(run,self.store)
  if not run.levelStats or not self.enabled then Levels.open(run,self.store)
  else Levels.move(run);run.levelStats.heal=nil end
  if not run.details then Details.reset(run) else run.details.layer,run.details.cast=nil,nil end
  if not run.book or not self.enabled then Records.open(run,self.store) end
  self.smart:reset()
  run.combat,run.recovery,run.estimate=Combat.new(run.combat),Recovery.new(),Estimate.new()
  run.fatigueReading=nil
  self.last=now(self)
  self.running=true
  if not ok then return nil,err end
  return result(self)
end

-- A failed initial read has no lifetime baseline to save. Retry the read
-- on the existing timer, never by toggling History or replacing pending data.
local function resumeRead(self,run)
  if run.lifetime or not (self.retryPreference or run.retryRead) then return end
  local enabled,err,retry=self.store:preference()
  if enabled==nil then
    if self.retryPreference then self.preferenceError,self.retryPreference=err,retry
    else run.error,run.retryRead=err,retry end
    return
  end
  self.enabled,self.preferenceError,self.retryPreference=enabled,nil,nil
  loadLifetime(self)
  if not run.lifetime then return end
  -- Preserve session observations. Start saved deltas from this point only.
  local prior=run.journal
  run.journal=nil
  Journal.start(run,self.store)
  run.journal.session,run.journal.interval=prior.session,prior.interval
  Records.open(run,self.store)
  Levels.open(run,self.store)
  Stances.open(run,self.store)
end

function Insights:checkpoint(closing)
  if not active(self) then return true end
  self:tickHealing()
  advance(self)
  local run=self.run
  if not closing then resumeRead(self,run) end
  local ok,err=Records.flush(run,self.store)
  local saved,why=Stances.flush(run,self.store)
  if not saved then ok,err=nil,why end
  saved,why=Journal.flush(run,self.store)
  if not saved then ok,err=nil,why end
  saved,why=Levels.flush(run,self.store)
  if not saved then ok,err=nil,why end
  if self.enabled and run.lifetime and run.dirty then
    local bytes,err=self.store:save(run.key,run.lifetime,run.expected)
    if not bytes then run.error=err; return nil,err end
    run.expected,run.dirty,run.error=bytes,false,nil
  end
  if not ok then return nil,err end
  return result(self)
end

local function cancelImport(self)
  Import.cancel(self.import)
  self.import=nil
end

function Insights:statImport(action)
  if action=="cancel" then cancelImport(self);return true end
  if not active(self) or not self.enabled or not self.run.lifetime or self.store:preference()~=true then
    cancelImport(self)
    return nil,"Enter the world and turn on History before importing."
  end
  if action=="apply" then return Import.apply(self.import,self.run) end
  if action~="scan" or not self.adapter or not self.adapter.schedule then
    return nil,"Log scanning is unavailable."
  end
  cancelImport(self)
  self.import=Import.start(self.store,self.run,self.adapter)
  if self.import.state=="error" then return nil,self.import.message end
  return true
end

function Insights:stop()
  cancelImport(self)
  self.pending=nil
  if not active(self) then return true end
  if not self.transferring then
    self:tickHealing()
    advance(self)
    Journal.stop(self.run,self.last)
  end
  local ok,err=self:checkpoint(true)
  self.run.hunt:control("off")
  self.running,self.last=false,nil
  return ok,err
end

function Insights:handoff()
  cancelImport(self)
  if not active(self) then return end
  self.transferring=true
  advance(self)
  return {home=self.store.home,run=self.run,lease=self.lease,hunt=self.run.hunt:snapshot(),
    unsavedOptOut=not self.enabled and not self.retryPreference and self.preferenceError~=nil}
end

function Insights:setEnabled(value)
  if type(value)~="boolean" then return nil,"Choose a history preference." end
  if value==self.enabled and not self.preferenceError then return result(self) end
  advance(self)
  cancelImport(self)
  self.retryPreference=nil
  local ok,err=self.store:setPreference(value)
  self.preferenceError=err
  -- Disabling takes effect in memory even if the preference cannot be saved.
  -- Never backfill a disabled interval or write a history file on opt-out.
  self.enabled=ok==true and value
  if self.run and self.run.lease==self.lease then
    self.run.recovery,self.run.estimate=Recovery.new(),Estimate.new()
    loadLifetime(self)
    Records.open(self.run,self.store)
    Levels.open(self.run,self.store)
    Stances.open(self.run,self.store)
    self.run.journal=nil
    Journal.start(self.run,self.store)
  end
  return result(self)
end

local function skillName(label)
  return SkillSort.canonicalName(label) or label
end

-- The trainer consumes this level when recording stat gains. Read it once
-- on the instruction line, before that happens, and only for its owner.
function Insights:trainingLevel(key,skill)
  if not active(self) or self.run.key~=key then return end
  local levels=self.run.lastLevels
  return levels and levels[skillName(skill)]
end

-- Independent baselines prevent attributing a pre-reset or history-off
-- interval to a new measurement. A refresh is an observation, not a use.
local function sample(stats,previous,current,d,scope)
  local count,used=0,0
  for _ in pairs(stats.uses) do count=count+1 end
  for name,item in pairs(current) do
    if stats.uses[name] or count<Storage.maxSkills then
      if not stats.uses[name] then stats.uses[name]=0; count=count+1 end
      local first=previous[name]
      if not first or item.level>first.level or (item.level==first.level and item.remain==first.remain) then
        previous[name]=item
      elseif item.level==first.level and item.remain<first.remain then
        Stances.use(d,scope,first,name,first.remain-item.remain)
        used=used+first.remain-item.remain
        stats.uses[name]=stats.uses[name]+first.remain-item.remain
        previous[name]=item
      end
    end
  end
  return used
end
function Insights:restartPractice()
  if not active(self) then return nil,"Enter the world first." end
  advance(self)
  self.run.interval=Storage.practice()
  self.run.intervalSamples={}
  self.run.woundInterval={}
  Journal.reset(self.run)
  Records.restart(self.run)
  Levels.reset(self.run)
  self.run.stances.interval={}
  Details.reset(self.run)
  self.run.training=nil
  self.run.trainingFatigue,self.run.fatigueReading=nil,nil
  self.run.combat,self.run.recovery,self.run.estimate=Combat.new(self.run.combat,true),Recovery.new(),Estimate.new()
  return true
end

-- The trainer names the skill but does not report its new level. Keep the
-- observed starting level and confirm the result from a personal list, even
-- when training disconnected the character. Never reuse a later level-up.
local function confirmRaises(data,current,t)
  for _,row in ipairs(data.raises or {}) do
    if row.awaiting then
      local item=current[row.skill]
      if not t or not row.time or t<row.time or t-row.time>86400 then
        row.awaiting=nil
      elseif item then
        if row.from then
          if item.level==row.from+1 then row.to=item.level end
          if item.level~=row.from then row.awaiting=nil end
        elseif item.remain>0 then
          row.to=item.level
          row.awaiting=nil
        end
      end
    end
  end
end

-- Use the first complete personal SKILL list of this run as a baseline.
-- A new level resets uses. Never infer how many uses crossed that boundary.
function Insights:onStance(value)
  if not active(self) or not value then return end
  local d=self.run.stances
  local name=Stances.name(value)
  if d.current==name then return end
  advance(self)
  d.current,d.epoch=name,d.epoch+1
end

function Insights:onSkills(items)
  if not active(self) or type(items)~="table" or #items==0 or #items>Storage.maxSkills then return end
  local run=self.run
  local current,duplicates={},{}
  for _,item in ipairs(items) do
    if Storage.skill(item.name) and type(item.level)=="number" and type(item.remain)=="number"
        and item.remain>=0 and item.remain<1e9 and item.remain%1==0
        and item.level>=0 and item.level<1e9 and item.level%1==0 then
      local name=skillName(item.name)
      if current[name] then duplicates[name]=true end
      current[name]={level=item.level,remain=item.remain,epoch=run.stances.epoch}
    end
  end
  for name in pairs(duplicates) do current[name]=nil end
  if not next(current) then return end
  advance(self)
  run.lastLevels={}
  for name,item in pairs(current) do run.lastLevels[name]=item.level end
  confirmRaises(run.session,current,self.last)
  if run.lifetime then confirmRaises(run.lifetime,current,self.last) end
  Training.observe(run,current,self.trainingPeriod and self.trainingPeriod())
  run.hunt:skills(current)
  self.smart:skills(items)
  sample(run.session.practice,run.samples,current,run.stances,"session")
  sample(run.interval,run.intervalSamples,current,run.stances,"interval")
  if run.lifetime then
    local used=sample(run.lifetime.practice,run.lifetimeSamples,current,run.stances,"lifetime")
    if used>0 then Dashboard.event(run.lifetime,self.last,{uses=used}) end
    run.dirty=true
  end
  local changes={}
  for name,last in pairs(current) do
    if run.readyAlerts then run.readyAlerts[name]=nil end
    local first=run.skillBaseline and run.skillBaseline[name]
    if first then
      if last.level>first.level then
        changes[#changes+1]={name=name,from=first.level,to=last.level}
      elseif last.level==first.level and last.remain<first.remain then
        changes[#changes+1]={name=name,used=first.remain-last.remain,left=last.remain}
      end
    end
  end
  table.sort(changes,function(a,b) return a.name<b.name end)
  run.skillBaseline=run.skillBaseline or current
  run.skillChanges=SkillSort.prioritize(changes)
end

function Insights:controlHunt(action)
  if not active(self) then return nil,"Enter the world first." end
  advance(self)
  local run=self.run
  if action~="finish" and action~="clear" then return run.hunt:control(action) end
  if not self.enabled or not run.lifetime or self.store:preference()~=true then
    return nil,"Turn on Character History to manage saved hunts."
  end
  local saved,err
  if action=="finish" then
    local hunt=run.hunt:snapshot()
    if hunt.seconds<1 then return nil,"Track a hunt for at least one second first." end
    saved,err=self.history:finish(run.key,hunt,now(self))
    if saved then Journal.hunt(run,hunt); run.hunt:control("off"); run.hunt:control("reset") end
  else
    saved,err=self.history:clear(run.key)
    if saved then Journal.clearHunts(run) end
  end
  if not saved then return nil,err end
  run.huntHistory=saved
  return true
end

function Insights:onInventory(items)
  if not active(self) then return end
  advance(self)
  Records.inventory(self.run,items,self.last)
  Journal.gear(self.run)
end

function Insights:practiceAction(action,key)
  if not active(self) then return nil,"Enter the world first." end
  self:tickHealing()
  advance(self)
  return Records.change(self.run,self.store,action,key,self.last)
end

function Insights:pin(name)
  if not active(self) or not self.run.training or not self.run.training[name] then
    return nil,"Refresh your skills first."
  end
  return self.smart:pin(self.run.key,name)
end

local function huntHistory(self,run)
  if not run or not run.lifetime or not self.enabled then return {entries={},error="Character history is off."} end
  local h=run.huntHistory or {entries={}}
  local out={entries={},bestKills=h.bestKills,bestRate=h.bestRate,bestSilverRate=h.bestSilverRate,error=h.error}
  for i,row in ipairs(h.entries) do
    local copy={}
    for k,v in pairs(row) do copy[k]=v end
    copy.locations={}
    for j,location in ipairs(row.locations or {}) do
      local part={}
      for k,v in pairs(location) do part[k]=v end
      copy.locations[j]=part
    end
    out.entries[i]=copy
  end
  return out
end

-- This is a display rule. Show the panel for all clerics as soon as
-- GMCP identifies the current character, even before a skill refresh.
local function isCleric(self)
  if not active(self) or not self.adapter or not self.adapter.getGMCP then return false end
  local data=self.adapter:getGMCP()
  local char=type(data)=="table" and data.Char
  local status=type(char)=="table" and char.Status
  local name=type(status)=="table" and status.name
  if type(name)~="string" or Storage.key(name:match("^%s*(%S+)"))~=self.run.key then return false end
  if type(status.class)~="string" then return false end
  local class=status.class:lower():gsub("%s+"," "):match("^%s*(.-)%s*$")
  if class=="cleric" then return true end
  local order=class:match("^(%a+) cleric$") or class:match("^cleric of the (%a+)$")
    or class:match("^order of the (%a+)$")
  return order=="heart" or order=="sword" or order=="hand"
end

local function omitChanneling(rows)
  for i=#rows,1,-1 do
    local row=rows[i]
    if (type(row)=="table" and row.name or row)=="Channeling" then table.remove(rows,i) end
  end
end

function Insights:practicePanel()
  if not active(self) then return end
  advance(self)
  local training=Training.snapshot(self.run,self.smart:pins(self.run.key))
  if not isCleric(self) then omitChanneling(training.rows) end
  return training
end

function Insights:snapshot()
  self:tickHealing()
  advance(self)
  local run=self.run
  if run and run.lease~=self.lease then run=nil end
  local alerts,changes={},{}
  local recent={}
  if run and active(self) then
    recent.parts={}
    for scope,counts in pairs({session=run.woundSession,interval=run.woundInterval}) do
      local parts={}
      for part,row in pairs(counts) do parts[part]={aid=row.aid,hands=row.hands} end
      recent.parts[scope]=parts
    end
    for kind,note in pairs(run.estimate.notes) do recent[kind]={note=note} end
    for kind,row in pairs(run.estimate.latest) do
      recent[kind]={before=row.before,after=row.after,capped=row.capped}
    end
    for name in pairs(run.readyAlerts or {}) do alerts[#alerts+1]=name end
    table.sort(alerts)
    alerts=SkillSort.prioritize(alerts)
    for i,row in ipairs(run.skillChanges or {}) do
      changes[i]={name=row.name,from=row.from,to=row.to,used=row.used,left=row.left}
    end
  end
  local saved=run and self.enabled and run.lifetime
  local function practice(stats,scope)
    local copy=Storage.practice(stats)
    copy.weapons=run.combat:weapons(scope)
    return copy
  end
  return {active=active(self)==true,name=run and run.name,enabled=self.enabled,
    stat_import=Import.snapshot(self.import),
    stat_progress=Progress.report(saved or (run and run.session),not not saved),
    hunt=run and run.hunt:snapshot() or Hunt.new():snapshot(),
    alerts=self.smart:snapshot(),hunt_history=huntHistory(self,run),
    training=Training.snapshot(run,run and self.smart:pins(run.key)),
    records=run and Records.snapshot(run),
    journal=run and Journal.report(run),
    outcomes=run and Levels.report(run),
    stances=run and Stances.report(run.stances),
    dashboard=Dashboard.snapshot(run,self.last),
    recent_heals=recent,ready_alerts=alerts,skill_changes=changes,
    practice=run and {session=practice(run.session.practice,"session"),
      lifetime=run.lifetime and Storage.practice(run.lifetime.practice) or nil,
      interval=practice(run.interval,"interval"),waiting=next(run.intervalSamples)==nil} or nil,
    error=self.preferenceError or (run and (run.error or run.limitError)),
    session=Storage.summary(run and run.session),lifetime=Storage.summary(run and run.lifetime)}
end

-- Only change presentation copies. A temporary lack of class or skill
-- data must never erase a character's saved observations.
function Insights:report()
  local data=self:snapshot()
  data.showLayHands=isCleric(self)
  if data.showLayHands then return data end
  omitChanneling(data.training.rows)
  omitChanneling(data.ready_alerts)
  omitChanneling(data.skill_changes)
  for _,scope in ipairs({"session","interval","lifetime"}) do
    local stats=data.practice and data.practice[scope]
    if stats then stats.uses.Channeling=nil end
    for _,row in pairs(data.stances and data.stances[scope] or {}) do row.uses.Channeling=nil end
  end
  local best=data.journal and data.journal.best
  if best and SkillSort.nameById(best.paceID)=="Channeling" then
    best.paceID,best.paceUses,best.paceSeconds=nil,nil,nil
  end
  local changed=false
  local function hideSource(row)
    if row.skill=="Channeling" then
      row.skill,row.from,row.to=nil,nil,nil
      changed=true
    end
  end
  for _,summary in ipairs({data.session,data.lifetime}) do
    summary.skills.Channeling,summary.ready.Channeling=nil,nil
    for _,row in ipairs(summary.raises) do hideSource(row) end
  end
  for _,row in ipairs(data.stat_import.rows) do hideSource(row) end
  if changed then
    local saved=data.enabled and data.practice and data.practice.lifetime~=nil
    data.stat_progress=Progress.report(saved and data.lifetime or data.session,not not saved)
  end
  return data
end

function Insights:onRoom(info)
  if not active(self) then return false end
  local id=info
  if type(id)=="table" then id=rawget(id,"num") end
  if type(id)=="string" and #id<=10 and id:match("^%d+$") then id=tonumber(id) end
  local run=self.run
  if type(id)~="number" or id<1 or id>2147483647 or id%1~=0 then return false end
  local name=type(info)=="table" and rawget(info,"name")
  run.lastRoomName=Hunt.roomName(name)
  run.hunt:location(id,run.lastRoomName)
  if id==run.lastRoom then return false end
  run.combat:interrupt(true)
  Levels.move(run)
  run.details.layer,run.details.cast=nil,nil
  run.lastRoom=id
  run.hunt:room()
  local tracked=Storage.visit(run.session,id)
  if run.lifetime then
    tracked=Storage.visit(run.lifetime,id) and tracked
    run.dirty=true
  end
  if not tracked then run.limitError="Unique room history is full." end
  return true
end

local knockouts={
  ["you lose consciousness."]=true, ["you pass out!"]=true,
  ["you pass out from blood loss."]=true, ["you pass out from the drain!"]=true,
  ["you faint dead away."]=true, ["you have been knocked unconscious!"]=true,
  ["you have been knocked out!"]=true, ["you are knocked unconscious!"]=true,
  ["you are knocked out!"]=true,
}
local recovery={
  ["you regain consciousness."]=true, ["you stand up."]=true,
  ["you are already standing!"]=true, ["you return to life!"]=true,
}
local weapon={["Sharp Weapons"]=true,["Blunt Weapons"]=true,["Thrown Weapons"]=true,
  ["Missile Weapons"]=true,["Piercing Weapons"]=true}
local function title(label)
  return (label:gsub("[a-z][a-z']*",function(word)
    if word=="of" or word=="the" then return word end
    return word:sub(1,1):upper()..word:sub(2)
  end))
end

local function progression(line)
  if line=="due to your diligent training, you have gained additional fatigue!" then
    return "fatigue_gains"
  end
  local attr=line:match("^your ([a-z ]+) has increased!$")
  if attr and Storage.attribute(title(attr)) then return "attribute_gains","attributes",title(attr) end
  local gain=line:match("^you now feel more skilled in (.+)%.$")
    or line:match("^you have improved your skill at (.+)!$")
    or line:match("^you have improved your skill with your (.+)!$")
    or line:match("^you have improved your skill in (.+)!$")
  local skill=gain or line:match("^you now feel prepared to train further in (.-)[.!]?$")
    or line:match("^you are ready to train your skill in (.-)[.!]?$")
  if not Storage.skill(skill) then return end
  skill=skill:gsub("^the ","")
  if gain then return "skill_gains","skills",title(skill) end
  return "train_ready","ready",title(skill)
end

-- A live notice and the following recap may use different wording, case,
-- punctuation or a generic weapon description. Only compare a short adjacent
-- group of progression notices. A later training action can count again.
local function repeated(run,kind,label,t)
  local batch=run.batch
  if not batch or not t or t<batch.at or t-batch.at>2 or batch.count>=32 then
    batch={at=t or 0,count=0,seen={}}
    run.batch=batch
  end
  batch.count=batch.count+1
  local key=kind..":"..(label or "")
  if batch.seen[key] then return true end
  batch.seen[key]=true
  if kind=="skill_gains" then
    if label=="Primary Weapon" and batch.weapon then batch.paired=true; return true end
    if weapon[label] then
      batch.weapon=true
      if batch.seen["skill_gains:Primary Weapon"] and not batch.paired then
        batch.paired=true
        return true
      end
    end
  end
  return false
end

-- Only an accepted trainer response starts a group. A queued trainall,
-- a rejected command or a ready notice is not evidence of training.
local function beginTraining(run,name,t)
  name=skillName(title(name))
  local levels=run.lastLevels
  run.batch={at=t or 0,count=0,seen={},skill=name,from=levels and levels[name]}
  if levels then levels[name]=nil end
  -- If the same skill trains twice between lists, the next observation
  -- cannot tell us the result of the earlier training.
  for _,data in ipairs({run.session,run.lifetime}) do
    for _,row in ipairs(data.raises or {}) do
      if row.awaiting and row.skill==name then
        row.awaiting=nil
        if data==run.lifetime then run.dirty=true end
      end
    end
  end
end

local function recordRaise(run,stat,t)
  local batch=run.batch
  local row={stat=stat,time=t,skill=batch.skill,from=batch.from,
    awaiting=batch.skill~=nil,sessionOnly=not run.lifetime}
  for _,data in ipairs({run.session,run.lifetime}) do
    data.raises=data.raises or {}
    if #data.raises>=Storage.maxRaises then table.remove(data.raises,1) end
    data.raises[#data.raises+1]=row
  end
end

local function canAdd(t,field,label)
  if not field or t[field][label] then return true end
  local count=0
  for _ in pairs(t[field]) do count=count+1 end
  return count<Storage.maxSkills
end
local function increment(t,kind,field,label)
  t[kind]=t[kind]+1
  if field then t[field][label]=(t[field][label] or 0)+1 end
end

-- Never strip speech, channel, staff or narration prefixes to look for a
-- matching substring. Only the game's prompt and terminal controls are framing.
local function content(raw,continuation)
  if type(raw)~="string" or #raw>512 then return end
  if raw=="" then return "" end
  if not continuation and not raw:find("^[YyTtDdIi%[%*>p%s\27\7]") then return end
  local line=raw:gsub("\27%[[0-9;]*m",""):gsub("\7",""):gsub("[\r\n]+$","")
  if line:find('[%z\r\n"]') then return end
  line=line:match("^%s*(.-)%s*$")
  line=line:gsub("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>%s*","")
    :gsub("^prompt>%s*",""):gsub("^>%s*","")
  if line=="" then return "" end
  if not continuation and not line:find("^[YyTtDdIi*]") then return end
  return (line:lower():gsub("[ \t]+"," "))
end

local function death(line)
  -- Some confirmations are banners. Never unwrap chat or arbitrary prose.
  line=line:match("^%*%*%** *(you [a-z ]+[.!]+) *%*%*%**$") or line
  return line=="you just died!" or line=="unfortunately, you have died and departed from the world."
    or line:match("^you have died[.!]+$") or line:match("^you die[.!]+$")
    or line:match("^you are dead[.!]+$") or line:match("^you have been killed[.!]+$")
    or line:match("^you have been slain[.!]+$")
    or line:match("^you have been slain by [a-z][a-z '%-]+[.!]$")
    or line:match("^you have been killed by [a-z][a-z '%-]+[.!]$")
end

local function kill(line)
  local target=line:match("^you have slain ([a-z][a-z '%-]+)[.!]$")
    or line:match("^you have killed ([a-z][a-z '%-]+)[.!]$")
  if not target then
    local numbered=line:match("^you have slain (.+)[.!]$") or line:match("^you have killed (.+)[.!]$")
    if numbered then
      local suffix=numbered:gsub("^the ",""):match("^[1-9]%d?%d?(%a%a) [a-z][a-z '%-]+$")
      if suffix=="st" or suffix=="nd" or suffix=="rd" or suffix=="th" then target=numbered end
    end
  end
  return target and target~="yourself" and target~="nothing" and target~="no one"
    and target~="nobody" and not target:match("^yourself ") and target
end

local function recordCombat(stats,event)
  for _,key in ipairs(Storage.practiceFields) do
    local n=event[key]
    if n then
      if key=="aidMin" or key=="handsMin" then
        if stats[key]==0 or n<stats[key] then stats[key]=n end
      elseif key=="aidMax" or key=="handsMax" then
        stats[key]=math.max(stats[key],n)
      elseif key=="peakDamage" or key=="takenPeak" then
        stats[key]=math.max(stats[key],n)
        local seen=key=="peakDamage" and "peaks" or "takenPeaks"
        stats[seen]=stats[seen]+1
      else stats[key]=stats[key]+n end
    end
  end
  for _,group in ipairs({"locations","types"}) do
    if event[group] then
      for key,n in pairs(event[group]) do stats[group][key]=(stats[group][key] or 0)+n end
    end
  end
end
local function recordAll(self,event)
  local run=self.run
  Journal.event(run,event)
  Dashboard.event(run.lifetime,now(self),event)
  Stances.event(run.stances,event)
  recordCombat(run.session.practice,event)
  recordCombat(run.interval,event)
  if run.lifetime then recordCombat(run.lifetime.practice,event); run.dirty=true end
end

-- The HP stream is independent of the parsed INFO fallback and the HUD
-- repaint loop. Use fractional arrival times, not character playtime.
function Insights:tickHealing()
  if not active(self) then return end
  local ok,t=pcall(self.healClock)
  if not ok or type(t)~="number" or not (t>=0 and t<1e12) then t=nil end
  local event=self.run.estimate:tick(t)
  if event then Levels.gain(self.run,event);recordAll(self,event) end
  return t
end

function Insights:onVitals(vitals)
  local t=self:tickHealing()
  if active(self) then
    self.run.combat:vitals(vitals,t)
    Journal.fatigue(self.run,self.run.combat.attack,vitals,t)
    Training.vitals(self.run,vitals,t)
  end
  if t then
    self.run.estimate:vitals(vitals,t)
    self.smart:vitals(vitals)
  end
end

function Insights:onRoundtime(value)
  if not active(self) then return end
  advance(self)
  Journal.roundtime(self.run,self.last,value)
end

function Insights:onOutgoing(command,spells)
  if not active(self) or type(command)~="string" or #command>128 then return end
  local text=command:lower():match("^%s*(.-)%s*$")
  if text:match("^psi") then Journal.outgoing(self.run,text,self:tickHealing()) end
  if text:match("^disarm%s") then Levels.outgoing(self.run,text,self:tickHealing()) end
  if text:match("^invo") then Details.outgoing(self.run,text,spells,self:tickHealing()) end
  if not text:match("^lay%s") and not text:match("^treat%s") then return end
  local t=self:tickHealing()
  self.run.recovery:outgoing(command,self.run.key,t)
  local hands=text:match("^lay%s+hands%s+on%s+([%a'%-]+)$")
  local target=hands or text:match("^treat%s+([%a'%-]+)$")
  local personal=target=="self" or target=="me" or target==self.run.key
  -- gmcp is a mutable cache. Cross-check the active character at send
  -- time, without treating a cache read as a new Char.Vitals event.
  local live
  if personal and self.adapter and self.adapter.getGMCP then
    local data=self.adapter:getGMCP()
    local char=type(data)=="table" and data.Char
    local status=type(char)=="table" and char.Status
    local name=type(status)=="table" and status.name
    live=type(name)=="string" and name:lower():match("^%s*(%S+)")==self.run.key
      and type(char.Vitals)=="table" and char.Vitals or false
  end
  self.run.estimate:request(personal and (hands and "hands" or "aid") or nil,t,live)
end

function Insights:onLine(raw)
  if not active(self) then return false end
  local run=self.run
  local t=self:tickHealing()
  local event,target=run.combat:line(raw,t)
  local treatment,conflict,part=run.recovery:line(raw,t)
  if part and treatment then
    if not ({head=true,torso=true,["left arm"]=true,["right arm"]=true,["left leg"]=true,["right leg"]=true})[part] then part="other" end
    local kind=treatment.aidWounds and "aid" or "hands"
    run.woundSession=run.woundSession or {}
    run.woundInterval=run.woundInterval or {}
    for _,counts in ipairs({run.woundSession,run.woundInterval}) do
      counts[part]=counts[part] or {aid=0,hands=0}
      counts[part][kind]=counts[part][kind]+1
    end
  end
  if treatment or conflict then run.combat:interrupt(true)
  elseif event and event.takenAmounts then run.combat:interrupt() end
  if treatment then
    if not event then event=treatment
    else for key,n in pairs(treatment) do event[key]=n end end
  end
  if t and (event or conflict) then run.estimate:observe(event or {},t,conflict) end
  local normalized=Details.line(raw)
  if t and run.estimate.pending then run.estimate:feedback(normalized,t) end
  Levels.observe(run,normalized,event,t)
  Details.observe(run,normalized,event,t)
  Journal.observe(run,normalized,event,t)
  if event then recordAll(self,event) end
  local line=content(raw,run.hunt.pending and run.hunt.pending.remainder)
  if line and line:sub(1,11)=="you expend " then Records.upkeep(run,line) end
  local confirmed=line and kill(line)
  if run.hunt.running then
    local observed=raw=="" and "" or line
    if line=="" and raw:find(">",1,true) then observed=nil end
    run.hunt:line(observed,t,event,target,confirmed)
  end
  if line=="" then
    if run.batch and run.batch.skill and raw:find(">",1,true) then run.batch=nil end
    return false
  end
  if not line then run.batch=nil; return event~=nil end
  local instruction=line:match("^there you are given advanced instruction in the (.+) skill until your return%.$")
  if instruction and Storage.skill(instruction) then
    beginTraining(run,instruction,now(self))
    return false
  end
  local kind,field,label=progression(line)
  if kind then
    if run.batch and run.batch.skill and (kind=="train_ready" or kind=="skill_gains") then run.batch=nil end
    local at=now(self)
    if repeated(run,kind,label,at) then return false end
    if kind=="attribute_gains" then recordRaise(run,label,at) end
  else
    run.batch=nil
    local actor,result=line:match("^the (%a+) (.+)[.!]$")
    if (actor=="attack" or actor=="swing" or actor=="shot") and (result=="fumbles" or result=="badly fumbles") then
      kind="fumbles" -- occurrence only; the actor is unknown
    elseif recovery[line] then
      run.down,run.dead=nil,nil
      return false
    elseif knockouts[line] then
      if run.down then return false end
      run.down=true
      kind="knockouts"
    elseif death(line) then
      if run.dead then return false end
      advance(self)
      run.dead=true
      Journal.death(run)
      if run.hunt.running then run.hunt.deaths=run.hunt.deaths+1 end
      kind="deaths"
    elseif confirmed then
      kind="kills" -- target text is never retained
    else return event~=nil end
  end
  if not canAdd(run.session,field,label) or (run.lifetime and not canAdd(run.lifetime,field,label)) then
    run.limitError="Skill history is full."
    return false
  end
  if kind=="train_ready" then
    run.readyAlerts=run.readyAlerts or {}
    run.readyAlerts[skillName(label)]=true
  end
  if kind=="kills" then Dashboard.event(run.lifetime,now(self),{kills=1}) end
  increment(run.session,kind,field,label)
  if run.lifetime then increment(run.lifetime,kind,field,label); run.dirty=true end
  return true
end
return Insights
