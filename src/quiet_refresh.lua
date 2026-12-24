-- One group of read-only commands. Never share a reply with a spending
-- shortcut. Keep unrecognised text and all ambiguous manual replies visible.
local Reports=require("refresh_reports")
local Parser=require("command_parser")
local Tactical=require("tactical")
local Spells=require("prepared_spells")
local RoundtimeCheck=require("roundtime_check")
local Quiet={}; Quiet.__index=Quiet
local COMMANDS={"skills","tac","status","inventory","delay","info","info religion","info runespells","info magick"}
local PERIOD,DEADLINE=30,10
local aliases={skill="skill",skills="skill",tac="tac",tactics="tac",tactical="tac",
  stat="stat",status="stat",inventory="inventory",inv="inventory",i="inventory",delay="delay"}
local function report(command)
  local verb,subject=command:match("^(%S+)%s*(%S*)")
  if verb~="info" then return aliases[verb] end
  if #subject>=3 then
    for _,word in ipairs({"religion","runespells","magick"}) do
      if word:sub(1,#subject)==subject then return "info "..word end
    end
  end
  return "info"
end
local function now(self) return self.adapter:epoch() end

function Quiet.new(hud)
  return setmetatable({hud=hud,adapter=hud.adapter},Quiet)
end
function Quiet:reset()
  self.active=nil; self.row=nil; self.due=nil; self.sending=nil; self.loginPending=nil; self.tail=nil
  self.prompt=nil; self.notice=nil
end
function Quiet:owned(command)
  return self.sending and type(command)=="string" and self.sending==command:lower():match("^%s*(.-)%s*$")
end
function Quiet:onOutgoing(command)
  if self:owned(command) then return true end
  self.tail=nil
  -- Another trigger can send between classification and the late display check.
  if self.prompt=="vitals" then self.row=nil; self.prompt=nil end
  local batch=self.active
  if batch then
    -- No command IDs. Once the player sends anything, preserve all prompts.
    if not (batch.who and command=="who all") then
      batch.preservePrompts=true
      batch.reader:rankBoundary()
    end
    local key=report(command)
    if key then
      -- A typed command (or another script) wins. The game provides no
      -- request ID, so never hide either copy of an ambiguous response.
      batch.interrupted=true
      batch.visible[key]=true
      batch.rows[key]=nil
      -- A manual request can arrive after this row was classified but
      -- before the final display trigger runs.
      if batch.last==key then self.row=nil end
    end
  end
  return false
end
function Quiet:busy()
  local h=self.hud
  local c=h.collector
  local check=h.roundtime_check
  local display=h.skill_display
  return self.active or not c or c.active or c.sequence_index or c:lookupPending()
    or (h.quick_actions and h.quick_actions:busy())
    or (display and (display.response or display.pending or display:filterPending()))
    or h.tactical.pending or h.spells.pending
    or (check and (check.pending[1] or check.probe_timer or check.sending))
    or (h.roller and h.roller.state and h.roller.state.active)
    or (h.walker and h.walker:active()) or h.update_handoff or (h.updater and h.updater.lock)
end
local function notify(self,ok,message)
  if self.adapter.reportRefreshResult then
    pcall(self.adapter.reportRefreshResult,self.adapter,ok,message)
  end
end

function Quiet:request(login,manual,periodic)
  local h=self.hud
  if not h.character_entry_started or not h.started then return false end
  if self:busy() then
    if login then self.loginPending=true end
    if login or not self.due then self.due=now(self)+1 end
    return false
  end
  login=login or self.loginPending
  self.loginPending=nil; self.tail=nil
  self.due=now(self)+PERIOD
  local room=h.last_state and h.last_state.room
  local reader=Reports.new(h.characterName and h:characterName(),room and room.players)
  local batch={reader=reader,rows={},visible={},expires=now(self)+DEADLINE,
    room=h.tactical.room,count=0,announce=login or manual,seen={},prompts=0,
    trackVitals=periodic and not (login or manual)}
  self.active=batch
  h.collector.refreshed=true
  for _,command in ipairs(COMMANDS) do
    if self.active~=batch then break end
    self.sending=command
    local ok,sent=pcall(self.adapter.sendRefreshCommand,self.adapter,command)
    self.sending=nil
    if not ok or not sent then
      self.active=nil
      batch.error="Refresh failed. Could not send "..command:upper()..". Run dghud refresh to retry."
      break
    end
  end
  -- Queue WHO behind the nine reads, once on a real welcome only. It uses
  -- the normal visible send and has no section in the quiet report reader.
  if login and h.character_entry_started then
    batch.who=true
    self.adapter:sendCommand("who all")
    batch.who=nil
  end
  if batch.error then
    if login then notify(self,false,batch.error) end
    return nil,batch.error
  end
  return self.active==batch or batch.completed==true
end

local function publish(h,batch,key,lines)
  if not lines or #lines==0 or batch.visible[key] then return end
  if key=="info magick" and (not batch.reader.sawElements or batch.reader.badElement) then return end
  if key=="tac" then
    if batch.room~=h.tactical.room or h.tactical.pending then return end
    local t=Tactical.new(h.adapter)
    t:onOutgoing("tac")
    for _,line in ipairs(lines) do t:onLine(line) end
    t:onLine(">")
    if t.ranks then
      h.tactical.ranks=t.ranks; h.tactical.recorded=t.recorded
      h.tactical.stale=nil; h.tactical.failure=nil
      return true
    end
  elseif key=="info runespells" then
    local s=Spells.new(h.adapter)
    s:onOutgoing(key)
    for _,line in ipairs(lines) do s:onLine(line) end
    s:onLine(">")
    if s.items then h.spells.items=s.items; return true end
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
  self.applying=true
  local missing={}
  for _,command in ipairs(COMMANDS) do
    local key=report(command)
    local valid=key=="delay" and batch.delay
    if key~="delay" and (complete or key~=batch.last) then
      -- Never use a previous snapshot as proof of a fresh reply.
      local ok,result=pcall(publish,self.hud,batch,key,batch.rows[key])
      valid=ok and result
    end
    if not valid then missing[#missing+1]=command:upper() end
  end
  self.applying=nil
  local rendered,updated=pcall(self.hud.refresh,self.hud)
  -- Each validated section earns one prompt. With only the last one left,
  -- the eight previous sections must all have ended in matching vitals.
  if complete and #missing==0 and rendered and updated and self.tail
      and batch.trackVitals and not batch.preservePrompts
      and batch.expectPrompt and batch.prompts==1 then
    self.tail.vitals=batch.vitals
  end
  if not batch.announce then return end
  local message
  if not complete then message="Refresh incomplete. The full reply never arrived."
  elseif #missing>0 then message="Refresh incomplete. Could not confirm "..table.concat(missing,", ").."."
  elseif not rendered or not updated then message="Refresh failed. Could not update the display." end
  if message then message=message.." Run dghud refresh to retry." end
  -- Printing before the last trigger could move the cursor off the rune footer.
  if self.row then self.notice={ok=not message,message=message}
  else notify(self,not message,message) end
end
function Quiet:tick()
  local h=self.hud
  if not self.due or not h.started or not h.character_entry_started then return end
  local clock=now(self)
  if self.notice then
    local notice=self.notice; self.notice=nil
    notify(self,notice.ok,notice.message)
  end
  if self.active and clock>=self.active.expires then self:finish(self.active,false) end
  if clock<self.due then return end
  self.due=clock+PERIOD
  if self.adapter.isCharacterActive and not self.adapter:isCharacterActive() then return end
  if self:busy() then self.due=clock+1; return end
  -- Reload and practice reset are also silent, but only the timer owns a final prompt.
  self:request(self.loginPending,false,true)
end
function Quiet:onLine(value)
  self.row=nil; self.prompt=nil
  local batch=self.active
  local owner=batch or self.tail
  local clock=owner and now(self)
  local vitals=batch and batch.expectPrompt and Parser.isRefreshVitalsPrompt(value)
  if vitals and batch.vitals and value~=batch.vitals then
    batch.preservePrompts=true
  elseif not batch and owner and owner.vitals==value and owner.clock==clock then
    -- Exact match to a strict physical row, in the footer's own clock second.
    vitals=true
  end
  -- A bare prompt can arrive between reports, or all nine may arrive together
  -- just after the last line. Spend at most one per recognized report.
  if owner and not owner.preservePrompts and owner.prompts>0
      and (batch and clock<batch.expires or not batch and clock<=owner.expires)
      and (vitals or value:gsub("\27%[[0-9;]*m",""):match("^[ \t]*>[ \t\r]*$")) then
    -- A consumed prompt never reaches Reports:line.
    if batch then batch.reader:rankBoundary() end
    if batch and batch.trackVitals then
      if vitals then batch.vitals=value else batch.trackVitals=nil end
    elseif not batch and vitals then
      self.tail=nil
    end
    owner.prompts=owner.prompts-1
    owner.expectPrompt=nil
    self.row=value; self.prompt=vitals and "vitals" or true
    return true
  end
  -- Some servers surround the whole response with several blank rows.
  -- Limit cleanup to the immediate separators.
  local blank=value:match("^[ \t\r]*$")~=nil
  if not batch then
    if blank and self.tail and self.tail.clock==clock and self.tail.left>0 then
      self.tail.left=self.tail.left-1; self.row=value; return true
    end
    self.tail=nil
    return false
  end
  batch.count=batch.count+1
  if batch.count>1024 or #value>4096 or clock>=batch.expires then
    self:finish(batch,false)
    return false
  end
  local ok,key,done=pcall(batch.reader.line,batch.reader,value)
  if not ok then self:finish(batch,false); return false end
  if not key then
    if not blank then batch.expectPrompt=nil; batch.trackVitals=nil end
    if blank and not batch.interrupted and batch.count<=3 then self.row=value; return true end
    return false
  end
  batch.last=key
  local owned=not batch.visible[key]
  if owned then
    if not batch.seen[key] then
      batch.seen[key]=true; batch.prompts=batch.prompts+1
      batch.expectPrompt=true
    elseif not blank and not batch.expectPrompt then
      -- More report text after a prompt means it was not a section boundary.
      batch.trackVitals=nil
    end
    self.row=value
    if key=="delay" then
      local seconds=RoundtimeCheck.remaining(value)
      if seconds then self.hud:onRoundtime(seconds,"delay"); batch.delay=true end
    else
      local rows=batch.rows[key] or {}
      batch.rows[key]=rows
      rows[#rows+1]=value
    end
  end
  if done then
    if not batch.interrupted then
      self.tail={clock=clock,left=3,prompts=batch.prompts,expires=clock+1,preservePrompts=batch.preservePrompts}
    end
    self:finish(batch,true)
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
  if notice then notify(self,notice.ok,notice.message) end
end
return Quiet
