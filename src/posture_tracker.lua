local Posture={}; Posture.__index=Posture

local standing={"You stand up%f[%A]","You are already standing!"}
local sitting={"You sit down%f[%A]","You sit up%.","You are already seated!","You are seated%.","You lie down%.","You stumble and fall down!","You fall back and lie down%."}
local collapse={"You pass out!","You pass out from blood loss%.","You pass out from the drain!","You faint dead away%.","You lose consciousness%."}
local unconsciousOn={"You fall asleep%.","You are unconscious, you can't do that!"}

local function contains(line,patterns)
  for _,pattern in ipairs(patterns) do if line:find("^"..pattern) then return true end end
  return false
end

function Posture.new(adapter,onChange)
  local state={standing=nil,sitting=nil,unconscious=nil}
  if adapter.getPostureVariables then
    local ok,existing=pcall(adapter.getPostureVariables,adapter)
    if ok and type(existing)=="table" then
      if existing.sitting==true and existing.standing~=true then state.sitting=true; state.standing=false
      elseif existing.standing==true and existing.sitting~=true then state.standing=true; state.sitting=false end
      if type(existing.unconscious)=="boolean" then state.unconscious=existing.unconscious end
    end
  end
  local self=setmetatable({adapter=adapter,onChange=onChange,state=state},Posture)
  if adapter.setPostureVariables then pcall(adapter.setPostureVariables,adapter,self.state) end
  return self
end
function Posture:publish()
  if self.adapter.setPostureVariables then self.adapter:setPostureVariables(self.state) end
  if self.onChange then self.onChange(self:status()) end
  return true
end
function Posture:reset()
  self.state={}
  return self:publish()
end
function Posture:onLine(line)
  line=tostring(line or ""):gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""):gsub("^%s+","")
  line=line:gsub("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>%s*",""):gsub("^prompt>%s*",""):gsub("^>%s*","")
  local s=self.state
  if contains(line,standing) then s.standing=true; s.sitting=false; s.unconscious=false
  elseif contains(line,collapse) then s.sitting=true; s.standing=false; s.unconscious=true
  elseif contains(line,sitting) then s.sitting=true; s.standing=false
  elseif contains(line,unconsciousOn) then s.unconscious=true
  elseif line:find("^You regain consciousness%.") then s.unconscious=false
  else return false end
  return self:publish()
end
function Posture:status() return {standing=self.state.standing,sitting=self.state.sitting,unconscious=self.state.unconscious} end

return Posture
