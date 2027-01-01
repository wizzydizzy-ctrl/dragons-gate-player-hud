local Collector={}; Collector.__index=Collector
local Visibility=require("visibility_tracker")
local SPECS={inventory={parser="parseInventory",snapshot="inventory"},stat={parser="parseStat",snapshot="stat"},info={parser="parseInfo",snapshot="info"},["info religion"]={parser="parseReligion",snapshot="religion"},["info languages"]={parser="parseLanguages",snapshot="language"},["info magick"]={parser="parseRunes",snapshot="runes"},skill={parser="parseSkills",snapshot="skills"},time={parser="parseTime",snapshot="time"}}
-- TIME now returns a complete prompt on its own. Nudging it injects visible,
-- duplicate prompts on Dragon's Gate 4.0.9.4 and later.
local PROMPT_NUDGE={inventory=true,stat=true,info=true,["info religion"]=true,["info magick"]=true}
local RESPONSE_WAIT={inventory=2.5,stat=2,info=2.5,["info religion"]=2,["info magick"]=2.5,skill=3,time=2}
local RECOVERY_WAIT={inventory=2.5,stat=2,info=2.5,["info religion"]=2,["info magick"]=2.5,skill=3,time=2}
function Collector.new(adapter,parser,onChange,onRoundtime,onCharacterEntry,onCharacterExit)
  return setmetatable({adapter=adapter,parser=parser,onChange=onChange,onRoundtime=onRoundtime,onCharacterEntry=onCharacterEntry,onCharacterExit=onCharacterExit,snapshot={},sequence={"inventory","stat","info","info religion","info magick","skill","info languages","time"},runtime={triggers={},events={}},started=false,refreshed=false,prompt_nudge_delay=.15,drain_delay=.5},Collector)
end
-- Spell reports have their own reader, independent of elemental weaves.
-- Wait for a complete report during startup without requesting extra prompts.
local SPELLS="info runespells"
function Collector:attachSpells(tracker)
  if not self.spells then table.insert(self.sequence,6,SPELLS) end
  self.spells=tracker
end
local function fullCommand(command)
  local subject=command:match("^info%s+(lan%a*)$")
  if subject and ("languages"):sub(1,#subject)==subject then return "info languages" end
  if command=="info mag" or command=="info magic" then return "info magick" end
  return command
end
local function completeRequest(active,result,err)
  local done=active and active.onComplete
  if done then active.onComplete=nil; done(result,err) end
end
function Collector:cancelActive(reason)
  local active=self.active
  if active and active.spellReply and self.spells.pending==active.spellReply then self.spells.pending=nil end
  self:cancelSkillBoundary()
  if self.timeout then self.adapter:cancelTimer(self.timeout); self.timeout=nil end
  if self.prompt_nudge then self.adapter:cancelTimer(self.prompt_nudge); self.prompt_nudge=nil end
  self.active=nil; self.sequence_index=nil; self.retry_startup=false; self.login_who=nil
  completeRequest(active,nil,reason or "Request cancelled; no actions were sent.")
end
function Collector:cancelSkillBoundary()
  if self.skill_boundary then self.adapter:cancelTimer(self.skill_boundary); self.skill_boundary=nil end
end
function Collector:queueSkillBoundary(active)
  if self.skill_boundary then return end
  local ok,result=pcall(self.parser.parseSkills,active.lines,true)
  if not ok or not result then return end
  -- The server terminates SKILL with blank lines even without a prompt. Wait
  -- only for this output burst to finish, not for another command/Enter.
  local timer
  timer=self.adapter:schedule(0,function()
    if self.skill_boundary~=timer or self.active~=active then return end
    self.skill_boundary=nil; self:finish(active.lines,true)
  end)
  self.skill_boundary=timer
end
local function resting(self)
  return self.posture and self.posture:restProtected()
end
function Collector:schedulePromptNudge(command)
  if not PROMPT_NUDGE[command] then return end
  local active=self.active; local timer
  timer=self.adapter:schedule(self.prompt_nudge_delay,function()
    if self.prompt_nudge~=timer or self.active~=active then return end
    self.prompt_nudge=nil
    if active and active.command==command and not resting(self) then self.adapter:sendCommand("") end
  end)
  self.prompt_nudge=timer
end
function Collector:scheduleTimeout(active,delay,fn)
  local timer
  timer=self.adapter:schedule(delay,function()
    if self.timeout~=timer or self.active~=active then return end
    self.timeout=nil
    fn()
  end)
  self.timeout=timer
end
function Collector:startRecovery(active)
  active.timeout_stage="recovery"
  -- Keep the same capture active: a delayed response must never become input for
  -- the following command. A second blank prompt request is safe and cheap.
  if not active.batch and PROMPT_NUDGE[active.command] and not resting(self) then self.adapter:sendCommand("") end
  self:scheduleTimeout(active,RECOVERY_WAIT[active.command] or 2.5,function() self:startDrain(active) end)
end
function Collector:startDrain(active)
  active.timeout_stage="drain"
  self:scheduleTimeout(active,self.drain_delay,function() self:finish(nil) end)
end
-- A native targeted SKILL response has the same columns as the player's.
-- Keep it out of personal snapshots and trainall, even when the lookup was
-- sent first. This observer never stores the target name or its skill rows.
local function skillClock(self)
  return self.adapter.epoch and self.adapter:epoch() or os.time()
end
local function pendingLookup(self)
  if self.lookup and skillClock(self)>=self.lookup.expires then self.lookup=nil end
  return self.lookup
end
function Collector:lookupPending() return pendingLookup(self)~=nil end
local function observeLookup(self,plain)
  local lookup=pendingLookup(self)
  if not lookup then return end
  if plain:match("^Skill%s+Remain%s+Level$") then lookup.inTable=true
  elseif lookup.inTable then
    if plain:match("^.+%s+%d+%s+%d+$") then lookup.row=true
    elseif lookup.row and (plain=="" or self.parser.isPrompt(plain)) then
      lookup.count=lookup.count-1
      lookup.row,lookup.inTable=nil,nil
      if lookup.count==0 then self.lookup=nil end
    end
  end
end
function Collector:begin(command,startup,batch)
  if self.creating and self.creating() then return false end
  if startup and resting(self) then
    self:cancelActive()
    return false
  end
  if command=="skill" and pendingLookup(self) then
    if startup then self.sequence_index,self.login_who,self.retry_startup=nil,nil,false end
    return false
  end
  if self.active then return false end
  self.active={command=command,lines={},startup=startup==true,batch=batch==true,timeout_stage="initial"}
  local active=self.active
  if self.onCaptureBegin then self.onCaptureBegin(command,active) end
  if startup and command==SPELLS then
    self.spells:onOutgoing(SPELLS)
    active.spellReply=self.spells.pending
    self:scheduleTimeout(active,3,function() self:finish(nil) end)
  else
    self:scheduleTimeout(active,RESPONSE_WAIT[command] or 2.5,function() self:startRecovery(active) end)
  end
  if startup then self.sending_startup_command=command; self.adapter:sendCommand(command); self.sending_startup_command=nil end
  if not active.batch then self:schedulePromptNudge(command) end
  return true
end
function Collector:request(command,done)
  if type(command)~="string" or type(done)~="function" then return nil,"Invalid data request." end
  local canonical=fullCommand(command:match("^%s*(.-)%s*$"):lower())
  if self.quiet and self.quiet.active then return nil,"Wait for the current refresh to finish." end
  if not SPECS[canonical] then return nil,"Unsupported data request." end
  if canonical=="skill" and pendingLookup(self) then
    return nil,"Wait for the other skill list to finish, then try again."
  end
  if self.active or self.sequence_index then return nil,"Character data is still refreshing. Wait, then try again." end
  if not self:begin(canonical,false) then return nil,"Another data request is running." end
  local active=self.active; active.onComplete=done
  self.sending_requested_command=canonical
  -- Expand HUD-owned INFO requests only. Manual command sends are untouched.
  local requested=(canonical=="info magick" or canonical=="info languages") and canonical or command
  local called,sent,err=pcall(self.adapter.sendCommand,self.adapter,requested)
  self.sending_requested_command=nil
  if not called or sent==false or (sent==nil and err~=nil) then
    if self.active==active then self:cancelActive("Could not request fresh data. Try again.") end
    return nil,"Could not request fresh data. Try again."
  end
  return true
end
function Collector:refresh(login)
  if self.creating and self.creating() then return false end
  if self.quiet then
    if self.refreshed then return false end
    return self.quiet:request(login)
  end
  if self.active or self.refreshed or pendingLookup(self) then return false end
  self.login_who=login==true
  self.refreshed=true; self.sequence_index=1
  return self:begin(self.sequence[1],true)
end
function Collector:forceRefresh()
  if self.active then return false end
  self.refreshed=false
  return self:refresh()
end
function Collector:restartRefresh()
  if self.quiet then return self.quiet:request(false,true) end
  self:cancelActive()
  self.refreshed=false
  return self:refresh()
end
function Collector:mergeStat(parsed)
  local stat=self.snapshot.stat or {}; self.snapshot.stat=stat; local delta={}
  for key,value in pairs(parsed) do
    local previous=stat[key]; local changed=previous~=value
    if key=="move" and type(value)=="table" and type(previous)=="table" then
      changed=tonumber(previous.current)~=tonumber(value.current) or tonumber(previous.maximum)~=tonumber(value.maximum)
    end
    if changed then stat[key]=value; delta[key]=value end
  end
  return stat,delta
end
function Collector:publishRuneTable(active)
  if self.active~=active or active.runes_published then return false end
  -- A named tail section closes the elemental list. Update the sidebar now,
  -- but keep owning the trailing output and wait for the prompt before any
  -- automated renewals or startup advancement can begin.
  local called,valid,_,vetted=pcall(self.parser.validateActionResponse,"info magick",active.lines,true)
  if not called or not valid then return false end
  local ok,result=pcall(self.parser.parseRunes,vetted,true)
  if not ok or not result then return false end
  active.runes_published=true
  self.snapshot.runes=result; self.onChange(self.snapshot,"runes",result)
  return true
end
-- Publish using the same parsers and identity checks for manual and grouped
-- reads. Background sections never own callbacks or advance command queues.
function Collector:parseSection(active,lines,tableBoundary)
  local completed,requestError
  if active.info_quarantine then
    lines=nil; requestError=active.info_quarantine
  end
  if lines and (active.onComplete or active.onValidated) and (active.command=="skill" or active.command=="info magick") then
    local called,valid,err,vetted=pcall(self.parser.validateActionResponse,active.command,lines)
    if called and valid then lines=vetted or lines
    else lines=nil; requestError=called and err or "The game response could not be confirmed. Try again; no actions were sent." end
  end
  if lines then
    local spec=SPECS[active.command]; local fn=spec and self.parser[spec.parser]
    local ok,result=pcall(fn,lines,active.command=="skill" and tableBoundary==true)
    if ok and result and spec.snapshot=="info" then
      local identity=Visibility.selfIdentity(self.selfProvider or function() return self.active_character end)
      -- Attribute-only deltas from a bare self INFO remain supported. A named
      -- biography, even a partial one, must belong to the independently known self.
      local named=result.character and result.character.full_name or active.info_name
      if named and not Visibility.infoOwned({character={full_name=named}},identity,self.selfProvider==nil) then
        result=nil; requestError="INFO belongs to another character. Self data was not changed."
      end
    end
    if ok and result then
      local parsed=result
      if spec.snapshot=="stat" then result=self:mergeStat(result)
      elseif spec.snapshot=="info" and type(self.snapshot.info)=="table" then
        local previous=self.snapshot.info
        for key,value in pairs(result) do
          if (key=="attributes" and type(value)=="table" and next(value)~=nil)
              or (key=="attribute_values" and type(value)=="table") then
            -- A game-format change must not leave retired characteristic names
            -- beside the current ones in the retained INFO snapshot.
            previous[key]=value
          elseif type(value)=="table" and type(previous[key])=="table" then
            for child,childValue in pairs(value) do previous[key][child]=childValue end
          else previous[key]=value end
        end
        result=previous
      end
      self.snapshot[spec.snapshot]=result
      if spec.snapshot~="runes" or not active.runes_published then self.onChange(self.snapshot,spec.snapshot,parsed) end
      if active.onValidated and self.snapshot[spec.snapshot]==parsed then pcall(active.onValidated,parsed) end
      completed=parsed
    end
  end
  return completed,requestError
end
function Collector:acceptSection(command,lines)
  if command=="skill" or command=="info magick" then
    local valid,_,vetted=self.parser.validateActionResponse(command,lines)
    if not valid then return end
    lines=vetted or lines
  end
  return self:parseSection({command=command},lines)
end
function Collector:finish(lines,tableBoundary)
  local active=self.active; if not active then return end
  if self.timeout then self.adapter:cancelTimer(self.timeout); self.timeout=nil end
  if self.prompt_nudge then self.adapter:cancelTimer(self.prompt_nudge); self.prompt_nudge=nil end
  self:cancelSkillBoundary()
  self.active=nil
  if active.spellReply and self.spells.pending==active.spellReply then self.spells.pending=nil end
  local completed,requestError=self:parseSection(active,lines,tableBoundary)
  if not completed and not requestError then requestError="The game response was incomplete. Try again; no actions were sent." end
  completeRequest(active,completed,requestError)
  if active.magic_follows then
    -- The user already sent this command. Observe its reply without sending
    -- another command, an Enter, or authorizing any quick actions.
    self:begin("info magick",false,true)
  elseif self.retry_startup and self.sequence_index then
    self.retry_startup=false; self:begin(self.sequence[self.sequence_index],true)
  elseif active.startup or self.sequence_index then
    self.sequence_index=(self.sequence_index or 1)+1; local command=self.sequence[self.sequence_index]
    if command then
      self:begin(command,true)
    else
      -- WHO is display-only. Release TIME before sending it, even when the
      -- adapter delivers outgoing events and new output synchronously.
      local showWho=self.login_who and active.startup and active.command=="time"
      self.sequence_index,self.login_who=nil,nil
      if showWho and not resting(self) then self.adapter:sendCommand("who all") end
    end
  end
end
function Collector:onLine(value)
  value=tostring(value or "")
  local plain=value:gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%s*(.-)%s*$")
  if self.onCreation and self.parser.isCreationScreen(plain) then
    self.onCreation()
    return
  end
  if plain=="Dragon's Gate Menu" or plain:find("Dragon's Gate Character Creator",1,true) then
    self:cancelActive(); self.lookup=nil; self.refreshed=false; self.active_character=nil
    if self.onCharacterExit then self.onCharacterExit() end
    return
  end
  local character=plain:match("^Welcome to Dragon's Gate, (.+)!$")
  if not character and self.creating and self.creating() then return end
  if self.quiet and self.quiet:onLine(value) then return end
  if self.spells and self.spells.pending then
    pcall(self.spells.onLine,self.spells,value)
  end
  if self.lookup then observeLookup(self,plain) end
  if self.onRoundtime then
    for marker in plain:gmatch("%[(%d+%.?%d*)%s+sec%.%s+delay%]") do
      local delay=tonumber(marker); if delay then self.onRoundtime(delay,{source="text"}) end
    end
  end
  if character then
    if self.active_character==character then return end
    self:cancelActive(); self.lookup=nil; self.refreshed=false; self.active_character=character; self.snapshot={}; self.onChange(self.snapshot,"reset")
    if self.onCharacterEntry then self.onCharacterEntry(character) else self:refresh(true) end
    return
  end
  local stance=self.parser.parseStance and self.parser.parseStance(value)
  if stance then
    local _,delta=self:mergeStat({stance=stance})
    if next(delta) then self.onChange(self.snapshot,"stat",delta) end
  end
  if not self.active then return end
  if self.active.command==SPELLS then
    if self.spells.pending~=self.active.spellReply then self:finish(nil) end
    return
  end
  -- A group of manual requests may arrive without any intervening prompts.
  -- A new report heading also closes the immediately preceding skill table.
  if self.active.magic_follows and (self.parser.runeHeader(plain)
      or plain:match("^Standing in this rank is:$") or plain:match("^Standing .-you at %d+ UDs?, is:$")
      or plain:match("^You have prepared the following corridors%.+$")) then
    local lines=self.active.lines
    lines[#lines+1]=""
    local valid,_,vetted=self.parser.validateActionResponse("skill",lines,true)
    self:finish(valid and vetted or nil,true)
  end
  if not self.active then return end
  if self.active.batch and #self.active.lines==0 and not self.parser.runeHeader(plain) then return end
  if self.active.command=="info" then
    local active=self.active
    if not active.info_quarantine then
      local content=Visibility.content(value)
      local full=content:match('^You are ([^,"]+),')
      if full then
        if active.info_name then active.info_quarantine="INFO contains multiple biographies. Self data was not changed."
        else active.info_name=full end
      end
      active.info_bytes=(active.info_bytes or 0)+#value
      if #active.lines>=64 or active.info_bytes>16384 then
        active.info_quarantine="INFO exceeded the capture limit. Self data was not changed."
      end
    end
    if active.info_quarantine then
      -- Retain ownership until the terminal prompt or existing bounded timeout.
      -- Do not retain additional lines, publish conditions, or overwrite INFO.
      if self.parser.isPrompt(value) then self:finish(nil) end
      return
    end
  end
  -- Lines remain owned by the timed-out command throughout recovery/drain. A
  -- complete delayed response can still succeed before the bounded drain ends.
  if #self.active.lines==1 and self.parser.isPrompt(self.active.lines[1]) and not self.parser.isPrompt(value) then self.active.lines={} end
  self.active.lines[#self.active.lines+1]=value
  if self.active.command=="info magick" and self.parser.runeSectionBoundary and self.parser.runeSectionBoundary(plain) then
    self:publishRuneTable(self.active)
    if self.active and self.active.batch and self.parser.runeSectionBoundary(plain)=="footer" then
      -- The elemental table was already published if valid. Never promote
      -- an invalid subset using the more permissive manual prompt parser.
      self:cancelActive()
      return
    end
  end
  if self.active.command=="skill" then
    if plain=="" then self:queueSkillBoundary(self.active)
    elseif plain:match("^%s*(.-)%s+(%d+)%s+(%d+)%s*$")
        or plain:match("^Skill%s+Remain%s+Level$") then
      -- A later row in the same burst makes an earlier blank non-terminal.
      self:cancelSkillBoundary()
    end
  end
  if self.active.command=="stat" and self.parser.parseStatCombat then
    local ok,parsed=pcall(self.parser.parseStatCombat,self.active.lines)
    -- Publish only changed, recognized combat fields before a prompt or interruption.
    -- Completion callbacks still fire normally; equipment stays inside completed STAT.
    if ok and parsed then
      local _,delta=self:mergeStat(parsed)
      if next(delta) then self.onChange(self.snapshot,"stat",delta) end
    end
  end
  -- A manual language report can arrive without a prompt during combat.
  -- Its first line is authoritative. Leave the entire reply visible.
  if self.active.command=="info languages" and not self.active.startup and self.parser.languageLine(value) then
    self:finish(self.active.lines)
    return
  end
  -- In combat the session-duration line can be followed directly by more
  -- action. Finish a manual TIME locally without sending a blank command.
  if self.active.command=="time" and not self.active.startup and self.parser.timeFooter(plain) then
    local lines=self.active.lines
    lines[#lines+1]=">"
    self:finish(lines)
  elseif self.parser.isComplete(self.active.command,self.active.lines) then self:finish(self.active.lines)
  elseif self.active.command=="time" and #self.active.lines>1 and self.parser.isPrompt(value) then
    -- A natural terminal prompt ends TIME even if a future server format cannot
    -- be parsed. Never stall startup or manufacture another prompt with Enter.
    self:finish(nil)
  end
end
function Collector:onOutgoing(command)
  if self.creating and self.creating() then return false end
  command=tostring(command or ""):match("^%s*(.-)%s*$"):lower()
  if self.quiet and self.quiet:onOutgoing(command) then return end
  if command=="rest" and self.active and self.active.startup then self:cancelActive() end
  if command=="skills" then command="skill" elseif command=="status" then command="stat" end
  command=fullCommand(command)
  if self.spells and not (command==SPELLS and self.sending_startup_command==SPELLS) then
    self.spells:onOutgoing(command)
  end
  if command:match("^info%s+.+$") and not SPECS[command] then
    -- A targeted staff lookup has no owner on the reply line.
    if self.active and self.active.command=="info languages" then self:cancelActive() end
    if self.active and self.active.command=="info" then
      local active=self.active
      active.info_quarantine="Self INFO was interrupted by a targeted INFO request. Self data was not changed."
      if self.timeout then self.adapter:cancelTimer(self.timeout); self.timeout=nil end
      if self.prompt_nudge then self.adapter:cancelTimer(self.prompt_nudge); self.prompt_nudge=nil end
      -- The foreign response owns this capture until its prompt/timeout. No
      -- recovery Enter may manufacture a boundary before that response arrives.
      self:scheduleTimeout(active,(RESPONSE_WAIT.info+RECOVERY_WAIT.info),function() self:finish(nil) end)
    end
    return
  end
  if (self.native_skill_arguments and command:match("^skill%s+.+$")) or command:match("^skills%s+.+$")
      or (command=="skill" and pendingLookup(self)) then
    local lookup=pendingLookup(self) or {count=0}
    lookup.count=lookup.count+1
    lookup.expires=skillClock(self)+10
    self.lookup=lookup
    -- Native staff requests inspect someone else's skills. Do not let their
    -- response replace this character's saved list if a prior SKILL is pending.
    -- HUD filters send bare skill, so they never take this path.
    if self.active and self.active.command=="skill" then self:cancelActive() end
    return
  end
  if command=="inv" then command="inventory" end
  if not SPECS[command] or self.sending_startup_command==command or self.sending_requested_command==command then return end
  if self.active and self.active.info_quarantine then return end
  -- Keep the current self SKILL reader alive for "skill; tac; info runespells;
  -- info magick". Exclude startup, training and other callback-owned requests.
  local active=self.active
  if command=="info magick" and active and active.command=="skill"
      and not active.onComplete and not active.startup and not self.sequence_index
      and active.timeout_stage=="initial" then
    active.magic_follows=true
    return
  end
  if self.active then
    if self.active.command=="skill" and self.skill_boundary and not self.active.onComplete then
      -- Another tracked command can start before the zero-delay boundary fires.
      -- Retain its already-complete table before transferring capture ownership;
      -- do not send or advance startup commands from this interruption path.
      local ok,result=pcall(self.parser.parseSkills,self.active.lines,true)
      if ok and result then self.snapshot.skills=result; self.onChange(self.snapshot,"skills",result) end
    end
    if self.active.startup then self.retry_startup=true end
    if self.timeout then self.adapter:cancelTimer(self.timeout); self.timeout=nil end
    if self.prompt_nudge then self.adapter:cancelTimer(self.prompt_nudge); self.prompt_nudge=nil end
    self:cancelSkillBoundary()
    local interrupted=self.active; self.active=nil
    completeRequest(interrupted,nil,"Data request interrupted. Try again; no actions were sent.")
  end
  self:begin(command,false)
end
function Collector:start()
  if self.started then return true end
  self.runtime.triggers[1]=self.adapter:addLineTrigger(function(value) self:onLine(value) end)
  self.runtime.events[1]=self.adapter:addEvent("sysDataSendRequest",function(_,command) self:onOutgoing(command) end)
  self.runtime.events[2]=self.adapter:addEvent("sysDisconnectionEvent",function() self:cancelActive(); self.lookup=nil; self.refreshed=false; self.active_character=nil end)
  self.started=true; return true
end
function Collector:shutdown()
  self.lookup=nil
  self:cancelActive()
  for _,id in ipairs(self.runtime.triggers) do self.adapter:killTrigger(id) end
  for _,id in ipairs(self.runtime.events) do self.adapter:killEvent(id) end
  self.runtime={triggers={},events={}}; self.refreshed=false; self.active_character=nil; self.started=false; return true
end
return Collector
