local Posture={}; Posture.__index=Posture

local Visibility=require("visibility_tracker")
local standing={"You stand up%f[%A]","You are already standing[.!]$","You are standing[.!]$","You rise to your feet[.!]$"}
local sitting={"You sit down%f[%A]","You sit up%.","You are already seated[.!]$","You are already sitting[.!]$","You are seated[.!]$","You are sitting[.!]$","You are lying down[.!]$","You lie down%.","You fall back and lie down%."}
-- These are direct combat replies. A knockback alone can leave the player standing.
local knockdown={
  ["You trip while attempting to step back!"]=true,
  ["You stumble and fall down!"]=true,
  ["You are knocked down!"]=true,
  ["You are knocked down."]=true,
}
local collapse={"You pass out!","You pass out from blood loss%.","You pass out from the drain!","You faint dead away%.","You lose consciousness%."}
local unconsciousOn={"You fall asleep%.","You are unconscious, you can't do that!"}

local function contains(line,patterns)
  for _,pattern in ipairs(patterns) do if line:find("^"..pattern) then return true end end
  return false
end

function Posture.new(adapter,onChange,selfProvider)
  local state={standing=nil,sitting=nil,unconscious=nil}
  if adapter.getPostureVariables then
    local ok,existing=pcall(adapter.getPostureVariables,adapter)
    if ok and type(existing)=="table" then
      if existing.sitting==true and existing.standing~=true then state.sitting=true; state.standing=false
      elseif existing.standing==true and existing.sitting~=true then state.standing=true; state.sitting=false end
      if type(existing.unconscious)=="boolean" then state.unconscious=existing.unconscious end
    end
  end
  local self=setmetatable({adapter=adapter,onChange=onChange,state=state,selfProvider=selfProvider},Posture)
  if adapter.setPostureVariables then pcall(adapter.setPostureVariables,adapter,self.state) end
  return self
end
-- Only acknowledge a posture change from a reply. Let scripts avoid queuing it twice.
function Posture:onOutgoing(command)
  local cmd=tostring(command):lower():match("^%s*(.-)%s*$")
  -- Cover the gap between REST and the game's acknowledgement, including
  -- queued commands. A refused request must not pause the HUD indefinitely.
  if cmd=="rest" then self.restUntil=self.adapter:epoch()+10
  elseif cmd=="sit" or cmd=="stand" then
    self.request=cmd
    self.expires=self.adapter:epoch()+6
  elseif cmd=="q c" or cmd=="queue clear" then self.request=nil; self.restUntil=nil end
end
function Posture:restProtected()
  return self.resting==true or (self.restUntil~=nil and self.adapter:epoch()<self.restUntil)
end
function Posture:pending()
  if self.request and self.adapter:epoch()>=self.expires then self.request=nil end
  return self.request
end
function Posture:needs(command)
  if self.state.unconscious or self:pending() then return false end
  return (command=="sit" and self.state.standing==true) or (command=="stand" and self.state.sitting==true)
end
function Posture:cancelSync()
  local id=self.syncTimer
  self.syncTimer=nil
  if id then pcall(self.adapter.cancelTimer,self.adapter,id) end
end

-- Other line triggers can mark a prone player as neither standing nor sitting.
-- Reconcile just that case once after the line, leaving later confirmations alone.
function Posture:syncKnockdown()
  local adapter=self.adapter
  if self.syncTimer or not (adapter.schedule and adapter.cancelTimer and
      adapter.getPostureVariables and adapter.setPostureVariables) then return end
  local id
  id=adapter:schedule(0,function()
    if not id or self.syncTimer~=id then return end
    self.syncTimer=nil
    if not self.state.sitting or self.state.standing then return end
    local current=adapter:getPostureVariables()
    if current and current.standing==false and current.sitting==false then
      current.sitting=true
      adapter:setPostureVariables(current)
    end
  end)
  self.syncTimer=id
end

function Posture:publish()
  if not self.state.sitting then self:cancelSync() end
  self.request=nil
  if self.adapter.setPostureVariables then self.adapter:setPostureVariables(self.state) end
  if self.onChange then self.onChange(self:status()) end
  return true
end
function Posture:reset()
  self.resting,self.restUntil=nil,nil
  self.state={}
  self.pending_info,self.info_discard=nil,nil
  return self:publish()
end
-- Only a complete, self-owned biography can override posture. Never infer a
-- change from a queued command, a room description or an absent condition.
function Posture:onInfo(parsed)
  if type(parsed)~="table" or type(parsed.condition_text)~="string"
      or not Visibility.infoOwned(parsed,Visibility.selfIdentity(self.selfProvider),false) then return false end
  local text=" "..parsed.condition_text:gsub("%s+"," ").." "
  local s=self.state
  local seated=text:find(" You are seated. ",1,true) or text:find(" You are sitting. ",1,true)
    or text:find(" You are lying down. ",1,true)
  local upright=text:find(" You are standing. ",1,true)
  if (seated and upright) or not (seated or upright) then return false end
  s.standing,s.sitting=upright~=nil,seated~=nil
  if s.standing then s.unconscious=false end
  return self:publish()
end
function Posture:onLine(line,observeInfo,quietRow)
  local message=Visibility.content(line):gsub("^prompt>%s*","")
  -- Combat and stand confirmations can arrive in the middle of INFO.
  -- Descriptive lines like "You are standing." still need an identity check.
  local fell=knockdown[message]
  local collapsed=contains(message,collapse)
  local direct=fell or message=="You stand up." or collapsed or message=="You regain consciousness."
  if quietRow and not direct then return false end
  if message=="You settle in to rest." or message=="You are already resting." then
    self.resting,self.restUntil=true,nil
    return false
  elseif message=="You stir from your rest." or message=="You stand up." or message=="You sit up." then
    self.resting,self.restUntil=nil,nil
  elseif message=="Command Queue Cleared." then self.restUntil=nil end
  if direct then
    -- Never let a biography started before this event restore an old posture.
    if self.pending_info then self.pending_info=nil; self.info_discard=true end
  elseif self.selfProvider and observeInfo~=false then
    local handled,parsed=Visibility.observeInfo(self,line,"output",true)
    if handled then return parsed and self:onInfo(parsed) or false end
  elseif observeInfo==false then
    self.pending_info,self.info_discard=nil,nil
    if message:match("^You are %a") then return false end
  end
  line=message
  local s=self.state
  if line:find("Command Queue Cleared.",1,true) then self.request=nil; return false end
  if contains(line,standing) then s.standing=true; s.sitting=false; s.unconscious=false
  elseif collapsed then s.sitting=true; s.standing=false; s.unconscious=true
  elseif fell or contains(line,sitting) then s.sitting=true; s.standing=false
  elseif contains(line,unconsciousOn) then s.unconscious=true
  elseif line:find("^You regain consciousness%.") then s.unconscious=false
  else return false end
  self:publish()
  if fell then self:syncKnockdown() end
  return true
end
function Posture:status() return {standing=self.state.standing,sitting=self.state.sitting,unconscious=self.state.unconscious} end

return Posture
