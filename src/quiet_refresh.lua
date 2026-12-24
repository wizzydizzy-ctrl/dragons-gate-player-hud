-- One group of read-only commands. Never share a reply with a spending
-- shortcut. Keep unrecognised text and all ambiguous manual replies visible.
local Reports=require("refresh_reports")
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
end
function Quiet:owned(command)
  return self.sending and type(command)=="string" and self.sending==command:lower():match("^%s*(.-)%s*$")
end
function Quiet:onOutgoing(command)
  if self:owned(command) then return true end
  self.tail=nil
  local batch=self.active
  if batch then
    local key=report(command)
    if key then
      -- A typed command (or another script) wins. The game provides no
      -- request ID, so never hide either copy of an ambiguous response.
      batch.interrupted=true
      batch.visible[key]=true
      batch.rows[key]=nil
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
function Quiet:request(login)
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
  local batch={reader=Reports.new(),rows={},visible={},expires=now(self)+DEADLINE,
    room=h.tactical.room,count=0}
  self.active=batch
  h.collector.refreshed=true
  for _,command in ipairs(COMMANDS) do
    if self.active~=batch then break end
    self.sending=command
    local ok,sent=pcall(self.adapter.sendRefreshCommand,self.adapter,command)
    self.sending=nil
    if not ok or not sent then
      self.active=nil
      break
    end
  end
  -- Queue WHO behind the nine reads, once on a real welcome only. It uses
  -- the normal visible send and has no section in the quiet report reader.
  if login and h.character_entry_started then self.adapter:sendCommand("who all") end
  return self.active==batch or batch.completed==true
end

local function publish(h,batch,key,lines)
  if not lines or #lines==0 or batch.visible[key] then return end
  if key=="tac" then
    if batch.room~=h.tactical.room or h.tactical.pending then return end
    local t=Tactical.new(h.adapter)
    t:onOutgoing("tac")
    for _,line in ipairs(lines) do t:onLine(line) end
    t:onLine(">")
    if t.ranks then
      h.tactical.ranks=t.ranks; h.tactical.recorded=t.recorded
      h.tactical.stale=nil; h.tactical.failure=nil
    end
  elseif key=="info runespells" then
    local s=Spells.new(h.adapter)
    s:onOutgoing(key)
    for _,line in ipairs(lines) do s:onLine(line) end
    s:onLine(">")
    if s.items then h.spells.items=s.items end
  else
    -- A confirmed next report or rune footer ends the previous section.
    -- This sentinel is local parser input only. It never sends an Enter.
    lines[#lines+1]=">"
    h.collector:acceptSection(key,lines)
  end
end
function Quiet:finish(batch,complete)
  if self.active~=batch then return end
  batch.completed=complete
  self.active=nil
  self.applying=true
  for _,command in ipairs(COMMANDS) do
    local key=report(command)
    if key~="delay" and (complete or key~=batch.last) then
      -- A bad section cannot take out unrelated panels.
      pcall(publish,self.hud,batch,key,batch.rows[key])
    end
  end
  self.applying=nil
  self.hud:refresh()
end
function Quiet:tick()
  local h=self.hud
  if not self.due or not h.started or not h.character_entry_started then return end
  local clock=now(self)
  if self.active and clock>=self.active.expires then self:finish(self.active,false) end
  if clock<self.due then return end
  self.due=clock+PERIOD
  if self.adapter.isCharacterActive and not self.adapter:isCharacterActive() then return end
  if self:busy() then self.due=clock+1; return end
  self:request(self.loginPending)
end
function Quiet:onLine(value)
  self.row=nil
  local batch=self.active
  -- Some servers surround the whole response with several blank rows.
  -- Limit cleanup to the immediate separators. Never consume a prompt.
  local blank=value:match("^[ \t\r]*$")~=nil
  if not batch then
    if blank and self.tail and self.tail.clock==now(self) and self.tail.left>0 then
      self.tail.left=self.tail.left-1; self.row=value; return true
    end
    self.tail=nil
    return false
  end
  batch.count=batch.count+1
  if batch.count>1024 or #value>4096 or now(self)>=batch.expires then
    self:finish(batch,false)
    return false
  end
  local ok,key,done=pcall(batch.reader.line,batch.reader,value)
  if not ok then self.active=nil; return false end
  if not key then
    if blank and not batch.interrupted and batch.count<=3 then self.row=value; return true end
    return false
  end
  batch.last=key
  local owned=not batch.visible[key]
  if owned then
    self.row=value
    if key=="delay" then
      local seconds=RoundtimeCheck.remaining(value)
      if seconds then self.hud:onRoundtime(seconds,"delay") end
    else
      local rows=batch.rows[key] or {}
      batch.rows[key]=rows
      rows[#rows+1]=value
    end
  end
  if done then
    if not batch.interrupted then self.tail={clock=now(self),left=3} end
    self:finish(batch,true)
  end
  return owned
end
function Quiet:hide(value)
  local expected=self.row
  self.row=nil
  if expected~=nil and value==expected then
    pcall(self.adapter.hideRefreshLine,self.adapter,value)
  end
end
return Quiet
