-- Session-only scheduling. Never retain raw commands, combat lines or character names.
local Settings=require("settings")
local Policy={}
Policy.__index=Policy

function Policy.new()
  return setmetatable({sent={},warnings=0,failures=0,retries=0,complete=0,
    batches=0,duration=0,replies=0},Policy)
end
local commands={
  buy="Shopping",sell="Shopping",shop="Shopping",list="Shopping",deposit="Shopping",withdraw="Shopping",
  train="Training",practice="Training",treat="Training",study="Training",
  kill="Combat",attack="Combat",invoke="Combat",shoot="Combat",retreat="Combat",cast="Combat",
  go="Exploring",swim="Exploring",climb="Exploring",search="Exploring"
}
function Policy:activity(name,clock)
  -- Incoming swings take precedence over movement during a fight.
  if self.activityName=="Combat" and name=="Exploring" and clock<self.activityUntil then return end
  self.activityName=name
  self.activityUntil=clock+((name=="Combat" and 20) or (name=="Exploring" and 30) or 60)
end
function Policy:outgoing(command,clock)
  local mode=commands[command:match("^(%a+)")]
  if mode then self:activity(mode,clock) end
end
function Policy:mode(display,clock)
  local mode=Settings.profile(display.refresh_profile)
  if mode~="Adaptive" then return mode end
  if self.activityUntil and clock<self.activityUntil then return self.activityName end
  return "Idle"
end

-- Due times are rounded to actual periodic ticks. Use the same cadence
-- for sending, the sidebar's stale marker and the options countdown.
function Policy:interval(display,key,clock)
  local period=Settings.refreshSeconds(display.auto_refresh_seconds)
  if period==0 then period=60 end
  local mode=self:mode(display,clock)
  local min=Settings.cadence(mode,key,period)
  if display.smart_refresh and (key=="info religion" or key=="info runespells") then
    min=math.max(min,math.min(period*3,240))
  end
  return math.ceil(min/period)*period
end
-- A rejection has no command ID. A burst of gameplay commands can
-- produce many warnings without the HUD having sent a single request.
function Policy:warn(clock)
  self.warnings=self.warnings+1
  if not self.paceUntil or clock>=self.paceUntil or clock<self.warningAt then
    self.resume=clock+5
    self.probe=false
  else
    -- Hold while the server is still rejecting commands. Don't restart
    -- the original wait or double it for each line in the same burst.
    self.resume=math.max(self.resume,clock+2)
    self.probe=true
  end
  self.warningAt=clock
  self.paceUntil=self.resume+30
  self.nextGroup=nil
end
function Policy:groupSize(clock)
  if self.paceUntil and clock<self.paceUntil then return self.probe and 1 or 3 end
end
function Policy:wait(clock)
  if self.resume and self.resume>clock then return self.resume-clock,"Queue full" end
  if self.nextGroup and self.nextGroup>clock then return self.nextGroup-clock,"Pacing" end
  return 0
end
function Policy:count(clock)
  local total=0
  for t,n in pairs(self.sent) do
    if clock-t>=60 or t>clock then self.sent[t]=nil else total=total+n end
  end
  return total
end
function Policy:sentOne(clock)
  if not self.sent[clock] then self:count(clock) end
  self.sent[clock]=(self.sent[clock] or 0)+1
end
function Policy:record(batch,result,missing,elapsed,retries)
  if result=="Cancelled" or result=="Interrupted" then return end
  self.batches=self.batches+1
  self.retries=self.retries+retries
  if batch.completed then
    self.duration=self.duration+elapsed
    self.replies=self.replies+1
  end
  if batch.completed and #missing==0 and result~="Failed" then
    self.complete=self.complete+1
    if not batch.rejected and not batch.announce and not batch.direct then self.probe=false end
  else
    self.failures=self.failures+1
  end
end
function Policy:summary(display,clock,reduced)
  local rate=self.batches>0 and math.floor(self.complete*100/self.batches+0.5)..'%' or "—"
  local average=self.replies>0 and string.format("%.2fs",self.duration/self.replies) or "—"
  return {
    self:mode(display,clock).." · "..(reduced and "Reduced load" or "Normal load"),
    self:count(clock).." reads in 60s · "..self.warnings.." queue warnings",
    rate.." complete · "..average.." avg group time",
    self.failures.." failed groups · "..self.retries.." retries"
  }
end
return Policy
