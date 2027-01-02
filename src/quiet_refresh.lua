-- A completed self SKILLS section can supply one trainall. Never share
-- an in-flight response or use a displayed, manual or targeted list.
local Reports=require("refresh_reports")
local Pack=require("backpack")
local Parser=require("command_parser")
local Tactical=require("tactical")
local Spells=require("prepared_spells")
local RoundtimeCheck=require("roundtime_check")
local Quiet={}; Quiet.__index=Quiet
local Settings=require("settings")
local Policy=require("refresh_policy")
local function precise(self)
  if self.adapter.chatSoundTime then return self.adapter:chatSoundTime() end
  return self.adapter:epoch()
end
-- Several reports can finish before their prompts arrive. For extra or
-- standalone prompts require a matching room and both complete GMCP bars
-- at send and at display. Never use a previous character's saved HUD data.
local function liveVitals(self)
  local data=self.adapter.getGMCP and self.adapter:getGMCP()
  local r=type(data)=="table" and type(data.Room)=="table" and data.Room.Info
  local v=type(data)=="table" and type(data.Char)=="table" and data.Char.Vitals
  if type(r)~="table" or type(v)~="table" then return end
  local room,hp,cap,ftg,max=tonumber(r.num),tonumber(v.hp),tonumber(v.hp_max),tonumber(v.fatigue),tonumber(v.fatigue_max)
  if room and room>0 and hp and cap and cap>0 and ftg and max and max>0 then
    return "["..room.."]"..hp.."/"..cap.."hp,"..ftg.."/"..max.."ftg>"
  end
end
local function matchesLive(self,owner,value)
  return owner.live==value:gsub(" ","") and owner.live==liveVitals(self)
end
local function promptInTime(self,at)
  local age=precise(self)-at
  return age>=0 and age<0.75
end
local COMMANDS=Settings.refreshCommands
local DEADLINE=10
local ACTIVITY_GRACE=3
local MANUAL_FRESH=5
local MANUAL_SKILL_WINDOW=15
local SETTLE,EVENT_INTERVAL=2,10
local function preferences(h)
  local d=h.settings and h.settings.display
  if type(d)~="table" then return Settings.refreshSeconds() end
  return Settings.refreshSeconds(d.auto_refresh_seconds),
    type(d.auto_refresh_sections)=="table" and d.auto_refresh_sections or nil
end
local aliases={skill="skill",skills="skill",tac="tac",tactics="tac",tactical="tac",
  stat="stat",status="stat",inventory="inventory",inv="inventory",i="inventory",delay="delay",time="time"}
local function report(command)
  local verb,subject=command:match("^(%S+)%s*(%S*)")
  if verb~="info" then return aliases[verb] end
  if #subject>=3 then
    for _,word in ipairs({"religion","runespells","languages","magick"}) do
      if word:sub(1,#subject)==subject then return "info "..word end
    end
  end
  -- Protect targeted INFO in either argument order.
  local suffix=command:match("^info%s+%S+%s+(%a+)$")
  return suffix and report("info "..suffix) or "info"
end
local function now(self) return self.adapter:epoch() end
local function smart(h)
  return h.settings and h.settings.display and h.settings.display.smart_refresh==true
end
local function responsive(h)
  local d=h.settings and h.settings.display
  return d and (d.smart_refresh==true or d.refresh_profile=="Adaptive")
end
local function room(h)
  return h.tactical.room or (h.last_state and h.last_state.room and h.last_state.room.num)
end

function Quiet.new(hud)
  local self=setmetatable({hud=hud,adapter=hud.adapter},Quiet)
  self:reset()
  return self
end
function Quiet:reset()
  self.policy=Policy.new()
  self.pack=Pack.new()
  self.late=nil
  self.trainingSkills=nil
  self.active=nil; self.row=nil; self.due=nil; self.sending=nil; self.loginPending=nil; self.tail=nil; self.lookVitals=nil
  self.prompt=nil; self.notice=nil; self.rowKey=nil
  self.recent={}; self.deferUntil=nil; self.manualSkill=nil
  self.lastAuto=nil; self.lastSuccess=nil; self.waiting=nil; self.historyRows={}
  self.updated={}; self.failures={}; self.pending={}; self.eventAfter=nil; self.lookupUntil=nil
end

-- Bind the read to the same character at request, completion and use.
-- Only a dedicated refresh owns these rows. Sidebar contents may be stale,
-- filtered or replaced by a staff lookup.
local function trainingOwner(self)
  local h=self.hud
  if not h.started or not h.character_entry_started or not h.characterName then return end
  local name=h:characterName()
  local first=type(name)=="string" and name:lower():match("^%s*(%S+)")
  if not first or (h.insight_identity and first~=h.insight_identity:lower()) then return end
  if self.adapter.getGMCP then
    local data=self.adapter:getGMCP()
    local char=type(data)=="table" and data.Char
    local status=type(char)=="table" and char.Status
    local current=type(status)=="table" and status.name
    if type(current)~="string" or first~=current:lower():match("^%s*(%S+)") then return end
  end
  return first
end

local function invalidateSkills(self)
  self.trainingSkills=nil
  if self.active then self.active.skillOwner=nil end
end

function Quiet:takeTrainingSkills()
  local saved=self.trainingSkills
  self.trainingSkills=nil
  if not saved or self.active or self.applying then return end
  local clock=now(self)
  local age=clock-saved.at
  if age<0 or age>=60 or saved.owner~=trainingOwner(self)
      or (self.lookupUntil and clock<self.lookupUntil) or self.hud.collector:lookupPending()
      or (self.adapter.isCharacterActive and not self.adapter:isCharacterActive()) then return end
  return saved,age
end

-- Report age is session-only. Outgoing commands have a separate short
-- exclusion window and are never evidence of a successful read.
local sidebar={skills="skill",inventory="inventory",runes="info magick",spells="info runespells",tactical="tac"}
function Quiet:indicators()
  local out,clock={},now(self)
  local display=self.hud.settings.display or {}
  for tab,key in pairs(sidebar) do
    local tac=key=="tac" and self.hud.tactical
    local last=tac and tac.recorded or self.updated[key]
    local age=last and math.max(0,math.floor(clock-last))
    local limit=self.policy:interval(display,key,clock)
    local failed=self.failures[key]
    if tac and tac.recorded and failed and tac.recorded>failed then failed=nil end
    local state=self.active and self.active.wanted and self.active.wanted[key] and "Checking"
      or (failed or tac and tac.failure) and "Failed" or not age and "Unknown"
      or (age>limit+3 or tac and tac.stale) and "Stale" or "Fresh"
    out[tab]={state=state,age=age}
  end
  return out
end
function Quiet:sectionAges()
  local clock,ages=now(self),{}
  for _,command in ipairs(COMMANDS) do
    local at=self.updated[report(command)]
    if command=="tac" then
      local t=self.hud.tactical
      at=(at or self.recent.tac) and t.stale~="Movement" and t.recorded
    end
    local n=at and math.max(0,math.floor(clock-at))
    ages[command]=not n and "—" or n<60 and n.."s" or n<3600 and math.floor(n/60).."m"
      or n<86400 and math.floor(n/3600).."h" or math.floor(n/86400).."d"
  end
  return ages
end

local snapshotKeys={skills="skill",stat="stat",inventory="inventory",info="info",religion="info religion",language="info languages",
  runes="info magick",time="time",spells="info runespells",delay="delay"}
function Quiet:recordManual(snapshot,parsed)
  local h,key=self.hud,snapshotKeys[snapshot]
  if not key or self.applying or not h.started or not h.character_entry_started then return end
  if key=="skill" then invalidateSkills(self) end
  if snapshot~="spells" and snapshot~="delay" and type(parsed)~="table" then return end
  -- STAT also publishes stance changes and incremental combat deltas.
  if key=="stat" and (h.collector.active or not (parsed.body_armor or parsed.or_rating)) then return end
  if snapshot=="runes" and h.collector.snapshot.runes~=parsed then return end
  if snapshot=="spells" and not h.spells.items then return end
  if key=="skill" then self.manualSkill=nil end
  self.failures[key]=nil
  self.updated[key]=now(self)
  if self.pending[key] and (self.pending[key].retry or self.pending[key].smart) then self.pending[key]=nil end
end

local events={inventory="inventory",buy="inventory",sell="inventory",training="skills",renew="info magick"}
-- Optional integration for an existing personal RuneMage trigger. Use the
-- regular quiet scheduler so a batch, an upcoming timer and manual reads
-- share one freshness/ownership check, even with learning enabled.
function Quiet:afterRenewal()
  local h=self.hud
  local period,sections=preferences(h)
  if not h.started or not h.character_entry_started or period==0 then return end
  self.eventAfter=math.max(self.eventAfter or 0,now(self)+SETTLE)
  for _,key in ipairs({"info runespells","info magick"}) do
    if not sections or sections[key]~=false then self.pending[key]={renewal=true} end
  end
end
function Quiet:onEvent(kind,message)
  if kind=="quick" and type(message)=="string" and message:match("^trainall finished%. %d+ sent, [1-9]%d* successful,") then
    kind="training"
  end
  if kind=="training" then invalidateSkills(self) end
  local h,command=self.hud,events[kind]
  if not command or not h.started or not h.character_entry_started then return end
  if kind=="buy" or kind=="sell" or kind=="renew" then self.policy:activity("Shopping",now(self))
  elseif kind=="training" then self.policy:activity("Training",now(self)) end
  -- The receipt owner already requests exactly one verification after the
  -- queue drains. Never turn an invalidated learning sample into another read.
  if kind=="renew" and h.rune_learning and h.rune_learning.pending then return end
  local period,sections=preferences(h)
  if period==0 or (sections and sections[command]==false) then return end
  self.eventAfter=math.max(self.eventAfter or 0,now(self)+SETTLE)
  self.pending[report(command)]={}
end
-- A short status for the open Refresh Settings panel. A send is never
-- treated as proof that the server supplied a usable result.
local function resting(h)
  return h.posture and h.posture:restProtected()
end
function Quiet:congested()
  return self.policy:wait(now(self))>0
end

-- A recent command protects a manual response for a few seconds. Only
-- confirmed results can extend this wait. Both the scheduler and the
-- displayed next check use this calculation.
local function eligibleAt(self,key,t,period)
  local eligible=self.recent[key] and self.recent[key]+MANUAL_FRESH or 0
  if key=="skill" and self.manualSkill then eligible=math.max(eligible,self.manualSkill.expires) end
  if self.pending[key] or period==0 then return eligible end
  local h=self.hud
  local d=h.settings and h.settings.display or {}
  local at=self.updated[key]
  local cadence=self.policy:interval(d,key,t)
  if cadence>period and at and t>=at then eligible=math.max(eligible,at+cadence-ACTIVITY_GRACE) end
  if smart(h) then
    if key=="tac" then
      local tac=h.tactical
      if tac.stale or tac.pending or tac.failure then return eligible end
      at=tac.recorded
    end
    if at and t>=at then
      local horizon=period/2
      if key=="info religion" or key=="info runespells" then horizon=math.min(240,period*3)-2 end
      eligible=math.max(eligible,at+horizon)
    end
  end
  return eligible
end

-- The countdown is an estimate. Pending work can run earlier than the
-- next regular tick, and a player action or a rest can delay any read.
function Quiet:diagnostics()
  local h,t=self.hud,now(self)
  local period,enabled=preferences(h)
  local d=h.settings.display or {}
  local wait,why=self.policy:wait(t)
  local nextRead={}
  for _,command in ipairs(COMMANDS) do
    local key=report(command)
    local job=self.pending[key]
    local eligible=eligibleAt(self,key,t,period)
    local due=self.due or t
    if period>0 and eligible>due then due=due+math.ceil((eligible-due)/period)*period end
    if job and self.due and self.due>t+MANUAL_FRESH then
      local early=job.at or self.eventAfter or t
      if job.smart then early=math.max(early,self.eventAfter or 0) end
      early=math.max(early,eligible)
      if early+MANUAL_FRESH<self.due then due=math.min(due,early) end
    end
    local seconds=math.max(wait,due-t)
    nextRead[command]=self.active and self.active.wanted[key] and "Checking"
      or (period==0 or enabled and enabled[command]==false) and "Off"
      or resting(h) and "Resting" or not self.due and "Waiting"
      or seconds<=0 and (self.waiting or "Due") or "Next ~"..math.ceil(seconds).."s"
  end
  local summary=self.policy:summary(d,t,h.reduced_load)
  if wait>0 then summary[#summary+1]=why.." · "..math.ceil(wait).."s"
  elseif resting(h) then summary[#summary+1]="Paused while resting"
  elseif self.waiting then summary[#summary+1]=self.waiting
  elseif self.policy.paceUntil and t<self.policy.paceUntil then summary[#summary+1]="Recovering · small groups" end
  return {summary=summary,nextRead=nextRead}
end
function Quiet:status()
  if self.hud.creation_paused then return "Paused · Character creation" end
  if resting(self.hud) then return "Paused · Resting" end
  local clock=now(self)
  local wait,why=self.policy:wait(clock)
  if wait>0 then return why.." · wait "..math.ceil(wait).."s" end
  if self.active then return "Refreshing…" end
  if not self.hud.character_entry_started or not self.due then return "Waiting for character" end
  local current=self.lastAuto
  local last=""
  if current then
    local age=math.max(0,math.floor(clock-current.at))
    local when=age<60 and age.."s" or math.floor(age/60).."m"
    last=current.result.." · "..when.." ago · "
  end
  if self.waiting then return last..self.waiting end
  return last.."Next "..math.max(0,math.ceil(self.due-clock)).."s"
end
function Quiet:settingsChanged()
  self.pack:cancel()
  self.late=nil
  self.waiting=nil
  self.pending={}
  if self.active then self.active.cancelled=true end
  local period=preferences(self.hud)
  local display=self.hud.settings and self.hud.settings.display
  if display and display.refresh_on_login==false then self.loginPending=nil end
  if not self.loginPending then self.due=period>0 and now(self)+period or nil end
end
-- Merge repeated changes into one idle read. A busy room must not drive
-- TAC polling. Only the open tactical panel requests an early snapshot.
function Quiet:changed(key,command)
  if key=="skill" then invalidateSkills(self) end
  local h=self.hud
  if not responsive(h) or not h.started or not h.character_entry_started then return end
  local period,sections=preferences(h)
  if period==0 or (sections and sections[command]==false) or self.pending[key] then return end
  if key=="tac" and not (h.view and h.view.skills_runes_active=="tactical") then return end
  local t=now(self)
  local last=self.updated[key]
  if key=="tac" then last=h.tactical.recorded end
  self.pending[key]={smart=true,room=room(h),at=math.max(t+SETTLE,(last or t-period)+math.max(10,period/2))}
end
function Quiet:activity(reason,firstRoom)
  if reason=="Combat" or reason=="Movement" then
    self.policy:activity(reason=="Movement" and "Exploring" or "Combat",now(self))
  end
  if reason=="Roster" then
    if self.active and self.active.seen.tac then self.active.rosterChanged=true end
    self:changed("tac","tac")
    return
  end
  if reason=="Movement" then
    self.pending.tac=nil
    local batch=self.active
    -- Welcome can precede the first Room.Info. Bind this login to that
    -- room only before TAC starts. An actual move always retires the roster.
    if batch then batch.hiddenTacAt=nil end
    if self.tail then self.tail.hiddenTacAt=nil end
    if batch and batch.login and firstRoom and not batch.moved and not batch.seen.tac then
      batch.room=firstRoom
    elseif batch then batch.moved=true end
  end
  local wait=reason=="Combat" and 10 or 3
  self.deferUntil=math.max(self.deferUntil or 0,now(self)+wait)
end
function Quiet:owned(command)
  return self.sending and type(command)=="string" and self.sending==command:lower():match("^%s*(.-)%s*$")
end
local function yieldReport(batch,key,independent)
  batch.interrupted=true
  if not independent then batch.preservePrompts=true end
  batch.visible[key]=true
  batch.rows[key]=nil
end
function Quiet:onOutgoing(command)
  if self:owned(command) then return true end
  self.lookVitals=nil
  if self.hud.equipped then self.hud.equipped:manual(command) end
  self.policy:outgoing(command,now(self))
  if self.pack:onOutgoing(command,now(self)) and responsive(self.hud) then
    self:onEvent("inventory")
  end
  local key=report(command)
  if key then self.late=nil end
  if key=="skill" or command:match("^train%s+raise%s") then invalidateSkills(self) end
  if key=="skill" then
    local c=self.hud.collector
    self.manualSkill=nil
    if aliases[command]=="skill" and not c.sending_requested_command and not c.sending_startup_command
        and not c:lookupPending() and self.hud.character_entry_started then
      self.manualSkill={expires=now(self)+MANUAL_SKILL_WINDOW}
    end
  end
  -- Allow a command in flight to return its own prompt before the next
  -- periodic group. Explicit login and button refreshes bypass this guard.
  if not key then self.deferUntil=math.max(self.deferUntil or 0,now(self)+1) end
  -- Targeted lookups and HUD probes are not fresh self reports.
  local check=self.hud.roundtime_check
  if key then
    self.pending[key]=nil
    if not (aliases[command] or command=="info" or (key~="info" and command:match("^info%s+%a+$"))) then
      self.lookupUntil=now(self)+DEADLINE
    elseif not (key=="delay" and check and check.sending) and not self.hud.collector.sending_requested_command then
      self.recent[key]=now(self)
    end
  end
  self.tail=nil
  -- Another trigger can send between classification and the late display check.
  if self.prompt or (key and self.rowKey==key) then self.row=nil; self.prompt=nil end
  local batch=self.active
  if batch then
    batch.hiddenTacAt=nil
    -- A plain inventory queued behind a periodic group will follow its
    -- later reports. Only use that ordering when inventory is in the middle
    -- of the group. Targeted lookups and ambiguous replies stay public.
    local queued=key=="inventory" and aliases[command]=="inventory" and batch.periodic
      and not batch.discard and not batch.interrupted and not batch.rejected
      and batch.wanted.inventory and batch.commands[1]~="inventory" and batch.final~="inventory"
    if queued then batch.queuedInventory=true end
    -- A plain TAC or rune read can overlap a periodic group. Keep every
    -- possible match public. Only NEW, unrelated reports can earn a bare
    -- separator. Targeted reads and out-of-order replies stay conservative.
    local independent=batch.periodic and not batch.discard and not batch.rejected and
      (aliases[command]=="tac" or ((key=="info runespells" or key=="info magick")
        and command:match("^info%s+%a+$")))
    if not (batch.who and command=="who all") then
      if batch.periodic and (not key or queued or independent) then
        -- An action can be queued behind the whole quiet group. Discard
        -- earlier separators, but let newly recognized hidden reports
        -- account for their own bare prompts. Vitals stay public.
        batch.gameplay=true
        batch.prompts=0
        batch.expectPrompt=nil
        batch.trackVitals=nil
      else
        -- A competing report could be either reply. Keep its prompts too.
        batch.preservePrompts=true
      end
      batch.public=true
      batch.reader:rankBoundary()
    end
    if key and not queued then yieldReport(batch,key,independent) end
    -- A typed TAC owns any matching rows. A TAC-only retry now has
    -- nothing left to collect and must not lock the refresh button.
    if aliases[command]=="tac" and #batch.commands==1 and batch.wanted.tac then
      self:finish(batch,false)
    end
  end
  return false
end
local function coreTraining()
  local core=rawget(_G,"DGCore")
  return core and core.trainall and core.trainall.busy()
end

function Quiet:busy()
  local h=self.hud
  local c=h.collector
  local check=h.roundtime_check
  local display=h.skill_display
  return h.creation_paused or self.active or self.pack.request or (h.equipped and h.equipped.request) or not c or c.active or c.sequence_index or c:lookupPending()
    or (self.lookupUntil and now(self)<self.lookupUntil)
    or coreTraining() or (h.quick_actions and h.quick_actions:busy())
    or (display and (display.response or display.pending or display:filterPending()))
    or h.tactical.pending or h.spells.pending
    or (check and (check.pending[1] or check.probe_timer or check.sending))
    or (h.roller and h.roller.state and h.roller.state.active)
    or (h.walker and h.walker:active()) or h.update_handoff or (h.updater and h.updater.lock)
end
local function notify(self,ok,message,partial)
  if self.adapter.reportRefreshResult then
    pcall(self.adapter.reportRefreshResult,self.adapter,ok,message,partial)
  end
end

-- Extra reads have no combat grace override. Only the periodic group
-- can run through sustained activity to maintain the saved cadence.
local function idle(self,clock)
  local h=self.hud
  local who,wealth=h.who_display,h.wealth_display
  return clock>=(self.deferUntil or 0)
    and (h.roundtime and h.roundtime:display() or h.roundtime_display or 0)<=0
    and not (who and (who.response or who.pending))
    and not (wealth and (wealth.response or wealth.pending))
end

-- Never store reply text. A new list also lets an open options page redraw
-- only when another check completes.
local function remember(self,batch,result,missing,retrying)
  if not (batch.periodic or batch.jobs or batch.announce) then return end
  local at=now(self)
  local retried={}
  for _,command in ipairs(batch.commands) do
    local job=batch.jobs and batch.jobs[report(command)]
    if job and job.retry and not batch.direct then retried[#retried+1]=command:upper() end
  end
  self.policy:record(batch,result,missing,math.max(0,precise(self)-(batch.preciseStart or batch.startedAt)),#retried)
  local rows={{at=at,seconds=math.max(0,at-batch.startedAt),result=result,
    kind=batch.direct and "Panel" or batch.login and "Login" or batch.announce and "Refresh" or batch.periodic and "Auto" or #retried>0 and "Retry" or "Event",
    reason=batch.reason,
    missing=table.concat(missing,", "),retrying=retrying, retried=table.concat(retried,", ")}}
  for i=1,math.min(19,#self.historyRows) do rows[i+1]=self.historyRows[i] end
  self.historyRows=rows
end
function Quiet:history() return self.historyRows end

-- Explicit requests still use the quiet reader and its manual-output protection.
function Quiet:single(tab)
  local key=sidebar[tab]
  if not key or self.loginPending or self:busy() or not self.hud.character_entry_started then
    return nil,"Wait for the current action to finish."
  end
  if self.recent[key] and now(self)-self.recent[key]<MANUAL_FRESH then return nil,"A manual report was just requested." end
  local who,wealth=self.hud.who_display,self.hud.wealth_display
  if (who and (who.response or who.pending)) or (wealth and (wealth.response or wealth.pending)) then
    return nil,"Wait for the open report to finish."
  end
  return self:request(false,false,false,false,{[key]={retry=true}},true)
end
function Quiet:request(login,manual,periodic,verifyRunes,jobs,direct)
  local h=self.hud
  if h.creation_paused or not h.character_entry_started or not h.started then return false end
  local clock=now(self)
  local period,sections=preferences(h)
  -- A manual-only profile never starts a background group, even from
  -- a queued practice baseline or delayed verification.
  if not manual and not direct and Settings.manualRefreshOnly(h.settings and h.settings.display) then return false end
  -- Gate every background source here, including event reads, rune checks,
  -- missing-report retries and a reload in an already active session.
  -- A typed command, the refresh button and explicit sidebar reads stay manual.
  if not manual and not direct and (resting(h) or self:congested()) then
    if login then self.loginPending=true end
    if not self.due and (login or period>0) then self.due=clock+1 end
    return false
  end
  login=login or self.loginPending
  periodic=periodic and not (login or manual)
  if not direct and (verifyRunes or jobs) then
    if login or period==0 or not idle(self,clock) then return false end
    if self.due and clock+MANUAL_FRESH>=self.due then return false end
    if verifyRunes and sections and sections["info magick"]==false then return false end
  end
  if periodic and period==0 then self.due=nil; self.waiting=nil; return false end
  -- Keep the original deadline. Moving it on every action lets repeated
  -- attacks postpone the entire group for the duration of a hunt.
  local scheduled=periodic and self.due or clock
  if manual and self.active and self.active.soloTacPrompt and not self.active.seen.tac then
    self.active.interrupted=true
    self:finish(self.active,false)
  end
  if self:busy() then
    if login then self.loginPending=true; self.due=clock+1 end
    if periodic then
      self.waiting=h.walker and h.walker:active() and "Walking"
        or h.roller and h.roller.state and h.roller.state.active and "Rolling"
        or h.quick_actions and h.quick_actions:busy() and "Quick command"
        or self.pack.request and "Checking bag" or "Busy"
    end
    return false
  end
  if periodic and self.deferUntil and clock<self.deferUntil and clock<scheduled+ACTIVITY_GRACE then
    self.waiting="Brief pause"
    return false
  end
  self.loginPending=nil; self.tail=nil; self.waiting=nil
  -- Small delays do not shift the cadence. After a long hold, start a
  -- fresh interval and never issue a burst to make up missed checks.
  if not verifyRunes and not jobs then
    local anchor=clock-scheduled<=ACTIVITY_GRACE and scheduled or clock
    self.due=period>0 and anchor+period or nil
  end
  local commands,wanted={},{}
  for _,command in ipairs(verifyRunes and {"info magick"} or COMMANDS) do
    local key=report(command)
    local last=self.recent[key]
    local skip=periodic and clock<eligibleAt(self,key,clock,period)
      or jobs and not direct and key=="skill" and self.manualSkill and clock<self.manualSkill.expires
    if not skip and (not jobs or jobs[key]) and (direct or not (periodic or jobs) or
        ((not sections or sections[command]~=false) and (not last or clock-last>=MANUAL_FRESH))) then
      commands[#commands+1]=command
      wanted[key]=true
    end
  end
  if #commands==0 then return false end
  -- After a queue rejection, send only a few ordered reports at a time.
  -- Each group has its own reader and deadline. No delayed send callbacks
  -- can fire after a manual command, logout, character swap or rest.
  local limit=(periodic or jobs and not direct) and self.policy:groupSize(clock)
  if limit then
    self.policy.nextGroup=clock+2
    -- In sustained combat there may be no idle gaps between periodic
    -- ticks. Give earlier deferred reads a turn, still in wire order.
    if #commands>limit then
      local priority,keep={},{}
      for i,command in ipairs(commands) do
        local job=self.pending[report(command)]
        priority[i]={index=i,at=job and job.at or clock}
      end
      table.sort(priority,function(a,b)
        if a.at==b.at then return a.index<b.index end
        return a.at<b.at
      end)
      for i=1,limit do keep[priority[i].index]=true end
      for i=#commands,1,-1 do
        if not keep[i] then
          local key=report(table.remove(commands,i))
          self.pending[key]=self.pending[key] or {at=clock+2,room=room(h),paced=true}
          wanted[key]=nil
        end
      end
    end
  end
  local current=h.last_state and h.last_state.room
  local reader=Reports.new(h.characterName and h:characterName(),current and current.players)
  local batch={startedAt=clock,preciseStart=precise(self),reader=reader,rows={},visible={},received={},echoes={},expires=clock+DEADLINE,
    commands=commands,wanted=wanted,final=report(commands[#commands]),
    room=room(h),login=login,count=0,announce=login or manual,seen={},prompts=0,jobs=jobs,
    periodic=periodic,direct=direct,trackVitals=periodic or (not direct and (jobs~=nil or verifyRunes))}
  if batch.trackVitals then batch.live=liveVitals(self) end
  -- A hidden character can get a prompt with no rank text. Only a timed
  -- read or its background follow-up may own that otherwise ambiguous row.
  if batch.trackVitals and wanted.tac and h.visibility and batch.room and not h.tactical.pending then
    local visibility=h.visibility:status()
    if visibility.status=="hidden" and not visibility.stale then batch.hiddenTacAt=batch.preciseStart end
  end
  if wanted["info magick"] and h.rune_learning then batch.runeCheck=h.rune_learning:take() end
  if verifyRunes and not batch.runeCheck then return false end
  for key in pairs(wanted) do
    self.pending[key]=nil
    if jobs and not jobs[key].retry and not jobs[key].paced then self.eventAfter=clock+EVENT_INTERVAL end
  end
  if wanted.tac then h.tactical.late=nil end
  if wanted.skill then
    self.manualSkill=nil
    self.trainingSkills=nil
    batch.skillOwner=trainingOwner(self)
  end
  self.late=nil
  self.active=batch
  h.collector.refreshed=true
  for _,command in ipairs(commands) do
    if self.active~=batch or h.creation_paused then break end
    batch.echoes[command]=report(command)
    self.sending=command
    local ok,sent=pcall(self.adapter.sendRefreshCommand,self.adapter,command)
    self.sending=nil
    if ok and sent then self.policy:sentOne(clock) end
    if not ok or not sent then
      self.active=nil
      self.failures[report(command)]=clock
      batch.failedCommand=command:upper()
      batch.error="Refresh failed. Could not send "..command:upper()..". Run dghud refresh to retry."
      break
    end
  end
  -- Queue WHO behind the full group, once on a real welcome only. It uses
  -- the normal visible send and has no section in the quiet report reader.
  if login and not h.creation_paused and h.character_entry_started and not resting(h) then
    batch.who=true
    self.adapter:sendCommand("who all")
    batch.who=nil
  end
  if batch.error then
    remember(self,batch,"Send failed",{batch.failedCommand},false)
    if periodic then self.lastAuto={at=clock,result="Failed"} end
    if login then notify(self,false,batch.error) end
    return nil,batch.error
  end
  return self.active==batch or batch.completed==true
end

local function publish(h,batch,key,lines)
  if not lines or #lines==0 or batch.visible[key] then return end
  -- A live switch after this row wins. Still validate the buffered report
  -- independently so a missing or malformed reply cannot count as complete.
  if key=="info languages" and batch.newerLanguage then return Parser.parseLanguages(lines) end
  if key=="info magick" and (not batch.reader.sawElements or batch.reader.badElement) then return end
  if key=="tac" then
    if batch.moved or batch.room~=room(h) or h.tactical.pending then return end
    local t=Tactical.new(h.adapter)
    t:onOutgoing("tac")
    for _,line in ipairs(lines) do t:onLine(line) end
    t:onLine(">")
    if t.ranks then
      h.tactical:accept(t.ranks,batch.received[key])
      if batch.rosterChanged then h.tactical.stale="Targets changed" end
      return true
    end
  elseif key=="info runespells" then
    local s=Spells.new(h.adapter)
    s:onOutgoing(key)
    for _,line in ipairs(lines) do s:onLine(line) end
    s:onLine(">")
    if s.items then
      h.spells.items=s.items
      if h.sheets then h.sheets:capture("spells",s) end
      return true
    end
  else
    -- A confirmed next report or rune footer ends the previous section.
    -- This sentinel is local parser input only. It never sends an Enter.
    lines[#lines+1]=">"
    local result=h.collector:acceptSection(key,lines)
    -- A failed publication can clear the parsed values during onChange.
    if key=="info magick" and h.collector.snapshot.runes~=result then return end
    return result
  end
end
function Quiet:finish(batch,complete)
  if self.active~=batch then return end
  batch.completed=complete
  self.active=nil
  if batch.discard then return end
  self.applying=true
  local missing,clock,retrying={},now(self),false
  local confirmedTail,confirmed=0,{}
  local period,sections=preferences(self.hud)
  -- A silent server can return an entire group after the timeout. Don't
  -- queue a second copy behind it. Keep only enough to recognize the first
  -- header up to the next cycle or 20s from send, whichever comes first.
  local silent=not complete and batch.periodic and not batch.last and not batch.interrupted
    and not batch.cancelled and batch.commands[1]=="skills" and #batch.commands>1 and period>0
  if silent and batch.skillOwner then
    self.late={owner=batch.skillOwner,wanted=batch.wanted,final=batch.final,
      expires=batch.startedAt+math.min(period,2*DEADLINE)}
  end
  for _,command in ipairs(batch.commands) do
    local key=report(command)
    local valid=key=="delay" and batch.delay and not batch.visible[key]
    if key~="delay" and (complete or key~=batch.last or key=="time" or batch.closed==key) then
      -- Never use a previous snapshot as proof of a fresh reply.
      local ok,result=pcall(publish,self.hud,batch,key,batch.rows[key])
      valid=ok and result
      -- publish() rejects visible or competing inventory output. A
      -- different report (e.g. DELAY) cannot invalidate this inventory.
      if key=="inventory" and valid and complete and not batch.cancelled then
        local reuse=not batch.announce and not batch.direct and responsive(self.hud)
        self.pack:inventory(result,clock,reuse)
      end
      if key=="skill" and valid and complete and not batch.interrupted and not batch.cancelled
          and batch.skillOwner and batch.skillOwner==trainingOwner(self) and batch.received.skill
          and type(result)=="table" and result.items and #result.items>0 then
        -- acceptSection has already validated the action response. Copy only
        -- the fields needed to rebuild the queue with today's trainer list.
        local items={}
        for i,row in ipairs(result.items) do
          items[i]={name=row.name,remain=row.remain,level=row.level}
        end
        self.trainingSkills={items=items,owner=batch.skillOwner,at=batch.received.skill}
      end
      if key=="info magick" and valid and complete and not batch.interrupted and batch.runeCheck then
        pcall(self.hud.rune_learning.observe,self.hud.rune_learning,batch.runeCheck,result)
      end
    end
    confirmedTail=valid and confirmedTail+1 or 0
    confirmed[key]=valid
  end
  -- On login INFO comes after TAC. Wait for validated self INFO before
  -- deciding whether a missing heading warrants a retry. A hidden player
  -- can get just a prompt, which is never evidence of an empty room.
  local hiddenTac=false
  if complete and batch.wanted.tac and not batch.seen.tac and not batch.visible.tac and not batch.unfamiliarTac
      and not batch.moved and batch.room==room(self.hud) and not batch.rejected
      and not batch.interrupted and not batch.cancelled and not self.hud.tactical.pending then
    local visibility=self.hud.visibility and self.hud.visibility:status()
    hiddenTac=visibility and visibility.status=="hidden" and not visibility.stale
    if hiddenTac then
      local t=self.hud.tactical
      t.failure="No ranks while hidden"
      if t.ranks then t.stale="Incomplete" end
    end
  end
  for _,command in ipairs(batch.commands) do
    local key=report(command)
    if confirmed[key] then
      self.failures[key]=nil
      self.updated[key]=batch.received[key]
    else
      if not batch.cancelled and not batch.visible[key] and not (key=="tac" and batch.moved) then self.failures[key]=clock end
      missing[#missing+1]=command:upper()
      if key=="tac" or key=="info magick" then
        local reason
        if batch.visible[key] then reason="Manual report took precedence"
        elseif key=="tac" and (batch.moved or batch.room~=room(self.hud)) then reason="Room changed"
        elseif key=="tac" and hiddenTac then reason="No ranks while hidden"
        elseif not batch.seen[key] then reason="No matching header"
        elseif key=="info magick" and batch.reader.badElement then reason="Unrecognized weave row"
        elseif key=="info magick" and not batch.reader.sawElements then reason="No confirmed rune list"
        elseif not complete then reason="Reply timed out"
        else reason="Incomplete report" end
        batch.reason=(batch.reason and batch.reason.." · " or "")..command:upper().." — "..reason
      end
      local prior=batch.jobs and batch.jobs[key]
      -- With no rank text while hidden, leave TAC unconfirmed. The next
      -- normal cycle will check again without immediately repeating TAC.
      local quietTac=key=="tac" and complete and not batch.seen.tac and not batch.rejected
        and not batch.unfamiliarTac and (hiddenTac or batch.emptyTac or batch.hiddenTacAt and (not batch.wanted.skill or batch.seen.skill))
      if not quietTac and not silent and not (prior and prior.retry) and not self.pending[key] and not batch.interrupted
          and not batch.cancelled and period>0 and (not sections or sections[command]~=false)
          and (key~="tac" or not batch.moved and batch.room==room(self.hud)) then
        self.pending[key]={at=clock+SETTLE,retry=true,room=batch.room}
        retrying=true
      end
    end
  end
  if self.tail and #missing==1 and missing[1]=="TAC" and batch.hiddenTacAt and not batch.rejected
      and not batch.interrupted and (not batch.wanted.skill or batch.seen.skill) then
    self.tail.hiddenTacAt=batch.hiddenTacAt
    self.tail.room=batch.room
  end
  self.applying=nil
  local rendered,updated=pcall(self.hud.refresh,self.hud)
  -- Reuse the last exact separator for a single final prompt. Multiple
  -- deferred prompts, or a report with no earlier sample, also need GMCP.
  -- An earlier missing report (such as TAC) cannot contribute a prompt.
  if complete and rendered and updated and self.tail and confirmedTail>=batch.prompts
      and (#missing==0 or batch.live) and not batch.rejected and not batch.cancelled
      and batch.trackVitals and not batch.preservePrompts and not batch.moved
      and batch.expectPrompt and batch.prompts>0 then
    self.tail.vitals=batch.vitals
    self.tail.live=batch.live
    self.tail.finishedAt=precise(self)
  end
  if complete and #missing==0 and rendered and updated and not batch.interrupted and not batch.cancelled and not batch.jobs then
    self.lastSuccess=clock
  end
  if batch.periodic or batch.jobs or batch.announce then
    local count=#batch.commands
    local result="Failed"
    if rendered and updated then
      result=complete and ((count-#missing).."/"..count) or "Timeout"
    end
    remember(self,batch,batch.cancelled and "Cancelled" or batch.interrupted and "Interrupted" or result,missing,retrying)
    if batch.periodic then self.lastAuto={at=now(self),result=result} end
  end
  if not batch.announce then return end
  local message
  local partial=hiddenTac and #missing==1 and rendered and updated
  if partial then message="No TAC ranks while hidden. Other reports updated."
  elseif not complete then message="Refresh incomplete. The full reply never arrived."
  elseif #missing==1 and missing[1]=="TAC" then
    local why=batch.visible.tac and "your own TAC took priority"
      or (batch.moved or batch.room~=room(self.hud)) and "your location changed"
      or not batch.seen.tac and "the rank heading was missing or unfamiliar"
      or "the rank list was incomplete"
    message=(batch.login and "Login" or "Manual").." refresh could not confirm TAC because "..why.."."
  elseif #missing>0 then message="Refresh incomplete. Could not confirm "..table.concat(missing,", ").."."
  elseif not rendered or not updated then message="Refresh failed. Could not update the display." end
  if message and not partial then
    if #missing==1 and missing[1]=="TAC" and complete then
      if retrying then message=message.." TAC will retry once when idle."
      elseif not batch.visible.tac then message=message.." Type tac to check now." end
    else
      message=message..(retrying and " Missing enabled reports will retry once when idle." or " Run dghud refresh to retry.")
    end
  end
  -- Printing before the last trigger could move the cursor off the rune footer.
  if self.row then self.notice={ok=not message,message=message,partial=partial}
  else notify(self,not message,message,partial) end
end
function Quiet:tick()
  local h=self.hud
  if h.creation_paused or not h.started or not h.character_entry_started then return end
  local clock=now(self)
  if self.notice then
    local notice=self.notice; self.notice=nil
    notify(self,notice.ok,notice.message,notice.partial)
  end
  if self.manualSkill and clock>=self.manualSkill.expires then self.manualSkill=nil end
  local checking=self.pack.request or self.pack.queued
  self.pack:expire(clock)
  if checking and not (self.pack.request or self.pack.queued) and self.pack:unconfirmed() then
    h:refresh()
  end
  local gear=h.equipped
  if gear then gear:expire(clock) end
  local inspect=gear and gear.light and gear.light.queued and not Settings.manualRefreshOnly(h.settings and h.settings.display)
  if not (inspect or self.active or self.pack.queued or self.pack.request or next(self.pending) or self.due and clock>=self.due) then return end
  if self.adapter.isCharacterActive and not self.adapter:isCharacterActive() then
    self:reset()
    self:settingsChanged()
    return
  end
  if self.active and clock>=self.active.expires then self:finish(self.active,false) end
  -- Drain replies already in flight. Leave overdue reads for one normal
  -- group after waking instead of issuing a catch-up request per interval.
  if resting(h) or self:congested() then return end
  -- One read per equipped light, outside the inventory batch. A timer
  -- refresh must never wake the player or resend a LOOK on every tick.
  if inspect and not self.loginPending and not self:busy() then
    self.tail=nil
    self.lookVitals=liveVitals(self)
    self.sending=gear:begin(clock)
    local ok,sent=pcall(self.adapter.sendRefreshCommand,self.adapter,self.sending)
    self.sending=nil
    if not ok or not sent then gear.request=nil else self.policy:sentOne(clock) end
    return
  end
  if self.due and clock>=self.due then
    self:request(self.loginPending,false,true)
    return
  end
  -- Inspect the first pack only after this character's inventory was
  -- confirmed. Keep this optional read outside the fixed report group.
  if self.pack:ready(clock,self.deferUntil,ACTIVITY_GRACE) and not self.loginPending and not self:busy() then
    self.tail=nil
    self.lookVitals=liveVitals(self)
    self.pack:begin(clock)
    self.sending=Pack.command
    local ok,sent=pcall(self.adapter.sendRefreshCommand,self.adapter,self.sending)
    self.sending=nil
    if ok and sent then self.policy:sentOne(clock) else
      self.pack:cancel()
      if self.pack:unconfirmed() then h:refresh() end
    end
    return
  end
  -- Let an imminent regular group absorb pending reads. Never pull its
  -- deadline forward, push it back or issue WHO for a partial update.
  if self.active or not next(self.pending) or self.loginPending or h.travelRecovery then return end
  local jobs={}
  for key,job in pairs(self.pending) do
    if key=="tac" and (job.room~=room(h) or job.smart and not (h.view and h.view.skills_runes_active=="tactical")) then self.pending[key]=nil
    elseif clock>=(job.at or self.eventAfter) and (not job.smart or clock>=(self.eventAfter or 0)) then
      jobs[key]=job
    end
  end
  if next(jobs) then self:request(false,false,false,false,jobs) end
end
local function completed(self,batch,clock)
  -- A player can queue TAC while a short group is still arriving.
  -- Its own rows stay visible. Only separators earned by the subsequent
  -- unrelated reports can follow that group's last line.
  if not batch.interrupted or (batch.periodic and batch.gameplay and not batch.preservePrompts
      and not batch.public and not batch.rejected and batch.prompts>0) then
    self.tail={clock=clock,left=3,prompts=batch.prompts,expires=clock+1,preservePrompts=batch.preservePrompts}
  end
  self:finish(batch,true)
end
-- Whole, personal acknowledgements only. A command, a quoted link or a
-- combat message is not an inventory change. Trainall owns its own summary.
local function observe(self,value)
  if #value>512 or not (value:find("You ",1,true) or value:find("There you ",1,true)) then return end
  local line=value:gsub("\27%[[%d;]*m",""):gsub("^\7+",""):match("^%s*(.-)%s*$")
  if line:match("^You now feel prepared to train further in [%a\' /%-]+[.!]$")
      or line:match("^You now feel more skilled in [%a\' /%-]+[.!]$") then
    self.policy:activity("Training",now(self))
    self:changed("skill","skills")
  elseif line:match("^You pick up an? [%a][%w '%-]*%.$") or line:match("^You drop an? [%a][%w '%-]*%.$")
      or line:match("^You pick up [1-9]%d* gold coins?%.$") or line:match("^You pick up [1-9]%d* silver coins?%.$") then
    self:onEvent("inventory")
  elseif line:match("^There you are given advanced instruction in the [%a' /%-]+ skill until your return%.$")
      and not coreTraining() and not (self.hud.quick_actions and self.hud.quick_actions:busy()) then
    self:onEvent("training")
  end
end
local function finishLook(self,clock)
  self.tail={clock=clock,left=1,prompts=1,expires=clock+1,live=self.lookVitals,finishedAt=precise(self)}
  self.lookVitals=nil
  self.hud:refresh()
end
-- A manual SKILL can wait behind gameplay for longer than the normal
-- collector timeout, or lose its reader to another report. Listen only for
-- its exact table, without keeping the collector busy or sending anything.
local function manualSkillLine(self,value)
  local read,c=self.manualSkill,self.hud.collector
  local clock=now(self)
  if clock>=read.expires or clock<read.expires-MANUAL_SKILL_WINDOW or #value>1024
      or c:lookupPending() or not self.hud.character_entry_started then
    self.manualSkill=nil
    return
  end
  local line=value:gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%s*(.-)%s*$")
  if not read.rows then
    if not line:match("^Skill%s+Remain%s+Level$") then return end
    if c.active and c.active.command=="skill" then
      self.manualSkill=nil -- the original reader still owns this reply
    else
      read.rows={line}
    end
    return
  end
  if c.parser.isPrompt(line) or line=="" then
    if #read.rows==1 and line=="" then return end
    self.manualSkill=nil
    read.rows[#read.rows+1]=">"
    -- Reuse strict validation. No callback, training cache or display gag.
    c:acceptSection("skill",read.rows)
  elseif #read.rows>=128 or not line:match("^%*?[A-Za-z][A-Za-z /'%-]*%s+%d+%s+%d+$") then
    self.manualSkill=nil
  else
    read.rows[#read.rows+1]=line
  end
end

function Quiet:onLine(value)
  self.row=nil; self.prompt=nil; self.rowKey=nil
  observe(self,value)
  local gear=self.hud.equipped
  if gear and gear.request then
    local clock=now(self)
    local owned,complete=gear:reply(value,clock)
    if owned then
      self.row=value
      if complete then finishLook(self,clock) end
      return true
    end
  end
  if self.pack.request then
    local clock=now(self)
    local owned,complete=self.pack:onLine(value,clock)
    if not owned and not self.pack.request and self.pack:unconfirmed() then self.hud:refresh() end
    if owned then
      self.row=value; self.rowKey=Pack.command
      if complete then finishLook(self,clock) end
      return true
    end
  end
  if self.lookVitals and not value:match("^%s*$") then self.lookVitals=nil end
  local batch=self.active
  local clock=(batch or self.tail or self.late) and now(self)
  -- The first response can beat the timer tick after a long stall.
  if batch and clock>=batch.expires then self:finish(batch,false); batch=nil end
  local late=self.late
  if late then
    if clock>=late.expires then self.late=nil
    elseif #value<256 and value:gsub("\27%[[%d;]*m",""):match("^%s*Skill%s+Remain%s+Level%s*$") then
      self.late=nil
      if not self:busy() and late.owner==trainingOwner(self) then
        -- Display filter only. A delayed result cannot drive training,
        -- rune learning, sidebar state or the roundtime clock.
        batch={reader=Reports.new(self.hud:characterName()),discard=true,periodic=true,
          wanted=late.wanted,final=late.final,expires=math.min(late.expires,clock+3),
          count=0,visible={},rows={},received={},seen={},prompts=0,trackVitals=true}
        self.active=batch
      end
    end
  end
  if #value<256 and value:find("Type-ahead queue full.",1,true) and
      value:gsub("\27%[[%d;]*m",""):gsub("^\7+",""):match("^%s*>?%s*%*?%s*Type%-ahead queue full%.%s+Command not processed%.%s*$") then
    self.policy:warn(now(self))
    self.tail=nil
    if batch then
      batch.rejected=true
      batch.hiddenTacAt=nil
      batch.reason="Queue full"
      if batch.queuedInventory then yieldReport(batch,"inventory") end
    end
    return false
  end
  if self.manualSkill then manualSkillLine(self,value) end
  -- Some clients also pass a tagged send receipt through normal triggers.
  -- Consume at most one exact receipt per issued command in this batch.
  -- A receipt is not report data and must never confirm a refresh.
  if batch and batch.echoes and #value<=128 and value:find("[",1,true) then
    local cmd=value:gsub("\27%[[%d;]*m",""):lower():match("^%s*%[sent%]%s+([a-z ]-)%s*$")
    local key=batch.echoes[cmd]
    if key and not batch.visible[key] and not (key=="inventory" and batch.queuedInventory) then
      batch.echoes[cmd]=nil
      self.row=value; self.rowKey=key
      return true
    end
  end
  local owner=batch or self.tail
  -- Spend real report separators first. One more bare prompt can be the
  -- empty TAC, either in place or grouped at the end of the same reply.
  -- It never verifies a roster, earns a vitals prompt or extends a deadline.
  if owner and owner.hiddenTacAt and owner.prompts==0 and value:match("^ *> *$")
      and not owner.preservePrompts and promptInTime(self,owner.hiddenTacAt)
      and owner.room==room(self.hud) and not self.hud.tactical.pending
      and (not batch or not batch.wanted.skill or batch.seen.skill) then
    owner.hiddenTacAt=nil
    if batch then
      batch.emptyTac=true
      batch.reader:promptBoundary()
      if batch.final=="tac" then completed(self,batch,clock) end
    end
    self.row=value; self.prompt=true
    return true
  end
  local vitals=false
  if owner and owner.prompts>0 and not owner.preservePrompts and Parser.isRefreshVitalsPrompt(value) then
    if (owner.vitals and owner.vitals~=value) or (owner.live and not matchesLive(self,owner,value)) then
      owner.preservePrompts=true
    elseif batch then
      vitals=not batch.gameplay and (batch.expectPrompt or
        (batch.live and batch.trackVitals and batch.promptAt and promptInTime(self,batch.promptAt)))
    elseif owner.finishedAt and promptInTime(self,owner.finishedAt) then
      vitals=owner.live~=nil or (owner.prompts==1 and owner.vitals==value)
    end
  end
  -- A bare prompt can arrive between reports, or several may arrive together
  -- just after the last line. Spend at most one per recognized report.
  if owner and not owner.preservePrompts and owner.prompts>0
      and (batch and clock<batch.expires or not batch and clock<=owner.expires)
      and (vitals or value:gsub("\27%[[0-9;]*m",""):match("^[ \t]*>[ \t\r]*$")) then
    -- A consumed prompt never reaches Reports:line.
    if batch then
      if batch.expectPrompt and batch.last~="info magick" then batch.closed=batch.last end
      batch.reader:promptBoundary()
    end
    if batch and batch.trackVitals then
      if vitals then
        batch.vitals=value
        if batch.expectPrompt then batch.promptAt=precise(self) end
      else batch.trackVitals=nil end
    elseif not batch and vitals and owner.prompts==1 then
      self.tail=nil
    end
    owner.prompts=owner.prompts-1
    -- A burst can include blank spacers between each pair of prompts.
    -- Renew only the spacer allowance, never the time limit or prompt count.
    if not batch and owner.prompts>0 then owner.left=3 end
    owner.expectPrompt=nil
    self.row=value; self.prompt=vitals and "vitals" or true
    if batch and batch.last==batch.final and batch.final~="info magick" then
      completed(self,batch,clock)
    end
    return true
  end
  -- Some servers surround the whole response with several blank rows.
  -- Limit cleanup to the immediate separators.
  local blank=value:match("^[ \t\r]*$")~=nil
  if not batch then
    if blank and self.tail and self.tail.left>0 and (self.tail.clock==clock
        or self.tail.prompts>0 and clock<=self.tail.expires and not self.tail.preservePrompts) then
      self.tail.left=self.tail.left-1; self.row=value; return true
    end
    self.tail=nil
    return false
  end
  batch.count=batch.count+1
  local overflow=batch.count>1024 or #value>4096
  if overflow then
    batch.cancelled=true
    self:finish(batch,false)
    return false
  end
  local ok,key,done=pcall(batch.reader.line,batch.reader,value,batch.wanted)
  if not ok then batch.cancelled=true; self:finish(batch,false); return false end
  if blank and batch.public then return false end
  if not key then
    if not blank then
      if batch.wanted.tac and not batch.seen.tac then
        if #batch.commands==1 and Parser.isPrompt(value) then batch.soloTacPrompt=true end
        if value:match("^%s*Standing .-rank") or value:match("^%s*Standing .-you at ") then batch.unfamiliarTac=true end
      end
      batch.hiddenTacAt=nil
      if batch.last=="skill" then batch.skillOwner=nil end
      batch.expectPrompt=nil; batch.trackVitals=nil
      -- A visible result after an action owns its prompt. Resume only
      -- when the next distinct background report is recognized.
      if batch.gameplay then batch.prompts=0 end
      if batch.last then batch.public=true end
    end
    if batch.reader.foreign then batch.interrupted=true; batch.preservePrompts=true end
    if blank and not batch.interrupted and batch.count<=3 then self.row=value; return true end
    return false
  end
  if key=="inventory" and batch.queuedInventory and (not batch.last or batch.interrupted) then
    -- No preceding quiet section, or another report broke the sequence.
    yieldReport(batch,key)
  end
  if key=="tac" then batch.hiddenTacAt=nil end
  batch.last=key
  local owned=not batch.visible[key]
  batch.public=not owned
  if not owned and batch.gameplay then
    batch.prompts=0
    batch.expectPrompt=nil
  end
  if owned then
    if not blank then batch.received[key]=clock end
    if batch.reader:ended(blank) then batch.closed=key
    elseif not blank then batch.closed=nil end
    if not batch.seen[key] then
      if key=="inventory" and gear then gear.changedDuringRead=nil end
      batch.seen[key]=true
      -- A competing inventory can arrive mid-list. Only the weight total
      -- earns a separator in this case, even with chat between item rows.
      if key~="inventory" or not batch.queuedInventory then
        batch.prompts=batch.prompts+1
        batch.expectPrompt=true
      end
    elseif key=="inventory" and batch.queuedInventory and not blank and batch.reader.part=="total" then
      batch.prompts=batch.prompts+1
      batch.expectPrompt=true
    elseif not blank and not batch.expectPrompt then
      -- More report text after a prompt means it was not a section boundary.
      batch.trackVitals=nil
    end
    self.row=value; self.rowKey=key
    if key=="delay" then
      local seconds=not batch.discard and RoundtimeCheck.remaining(value)
      if seconds then batch.delay=self.hud:onRoundtime(seconds,"delay") end
    elseif not batch.discard then
      local rows=batch.rows[key] or {}
      batch.rows[key]=rows
      rows[#rows+1]=value
    end
  end
  -- Short groups may not include the rune footer. Prefer a definite
  -- terminator, otherwise wait for the final report's physical prompt.
  if done or (owned and key==batch.final and batch.closed==key) then
    completed(self,batch,clock)
  end
  return owned
end
function Quiet:hide(value)
  local expected,prompt,notice=self.row,self.prompt,self.notice
  self.row=nil; self.prompt=nil; self.notice=nil
  if expected~=nil and value==expected then
    if prompt then pcall(self.adapter.hideRefreshPrompt,self.adapter,value,nil,prompt=="vitals")
    else pcall(self.adapter.hideRefreshLine,self.adapter,value) end
  end
  if notice then notify(self,notice.ok,notice.message,notice.partial) end
end
return Quiet
