-- Coalesce only the visual work. Every incoming vital sample still reaches
-- healing, insight, roundtime and movement tracking in its original order.
local Load={}
local function clock(h)
  local a=h.adapter
  if a.chatSoundTime then return a:chatSoundTime() end
  return a:epoch()
end
Load.clock=clock
local function pressure(h,t)
  if not h.loadSample or t<h.loadSample or t-h.loadSample>6 then h.loadStrikes=0 end
  h.loadSample=t
  h.loadStrikes=(h.loadStrikes or 0)+1
  if h.loadStrikes>=2 then
    h.reduced_load=true
    h.loadUntil=t+12
  end
end
function Load.done(h,t)
  local finish=clock(h)
  if finish-t>=0.08 then pressure(h,finish) end
end
function Load.cancel(h)
  local id=h.vitalFrame
  h.vitalFrame,h.vitalToken=nil,nil
  if id and h.adapter.cancelTimer then pcall(h.adapter.cancelTimer,h.adapter,id) end
end
function Load.reset(h)
  Load.cancel(h)
  h.reduced_load,h.lastPulse,h.loadSample,h.loadUntil,h.loadStrikes,h.flushDue=nil,nil,nil,nil,nil,nil
  if h.view then h.view.reduced_load=nil end
end
function Load.pulse(h)
  local t=clock(h)
  -- Ignore time spent asleep or a clock correction.
  local gap=h.lastPulse and t-h.lastPulse
  h.lastPulse=t
  if gap and gap>1.5 and gap<10 then pressure(h,t) end
  if h.reduced_load and (not h.loadUntil or t>=h.loadUntil or gap and gap<0) then
    h.reduced_load,h.loadSample,h.loadStrikes,h.flushDue=nil,nil,nil,nil
  end
  if h.view then h.view.reduced_load=h.reduced_load end
  -- Only space out noncritical periodic sheet writes. Explicit saves,
  -- character exit, profile shutdown and the insights checkpoint are unchanged.
  if not h.reduced_load or not h.flushDue or t>=h.flushDue then
    h.flushDue=h.reduced_load and t+5 or nil
    if h.sheets then h.sheets:flush() end
  end
end
function Load.queue(h)
  if not h.reduced_load or not h.started or not h.adapter.schedule then return false end
  if h.vitalFrame then return true end
  -- Timer IDs can be reused across characters. Retire callbacks by identity.
  local token={}
  local ok,id=pcall(h.adapter.schedule,h.adapter,0.08,function()
    if h.vitalToken~=token then return end
    h.vitalFrame,h.vitalToken=nil,nil
    if h.started then h:refresh("vitals") end
  end)
  if not ok or not id then return false end
  h.vitalFrame,h.vitalToken=id,token
  return true
end
return Load
