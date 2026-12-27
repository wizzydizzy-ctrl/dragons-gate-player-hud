-- A fifteen-minute rolling sample, independent of lifetime and session totals.
-- Anchor on a confirmed list, not on the age of the saved skill.
local SkillSort=require("skill_sort")
local Training={}
local WINDOW=900

-- Vitals packets have no action identifier. Show observed losses for the
-- practice interval only. Never assign a room-wide loss to one skill.
function Training.vitals(run,v,t)
  local prior=run.fatigueReading
  run.fatigueReading=nil
  if not t or type(v)~="table" then return end
  local n,cap=tonumber(v.fatigue),tonumber(v.fatigue_max)
  if not n or not cap or n%1~=0 or cap%1~=0 or n<0 or cap<1 or n>cap or cap>999999 then return end
  run.fatigueReading={at=t,n=n,cap=cap}
  if not prior or cap~=prior.cap or t<prior.at or t-prior.at>10 then return end
  local f=run.trainingFatigue or {spent=0,drops=0,recovered=0}
  run.trainingFatigue=f
  if n<prior.n then
    f.spent=f.spent+prior.n-n
    f.drops=f.drops+1
  elseif n>prior.n then f.recovered=f.recovered+n-prior.n end
end

function Training.observe(run,current,period)
  -- A normal two- or four-minute refresh must not discard every sample.
  local gap=math.max(100,math.min(240,period or 0)+20)
  run.trainingGap=gap
  local t=run.session.seconds
  local fresh={}
  for name,item in pairs(current) do
    local samples=run.training and run.training[name] or {}
    local last=samples[#samples]
    if last and (item.level~=last.level or item.remain>last.remain or t-last.t>gap or t<last.t) then
      samples={}
    end
    if #samples>0 and samples[#samples].t==t then table.remove(samples) end
    while #samples>0 and (samples[1].t<t-WINDOW or #samples>=128) do table.remove(samples,1) end
    samples[#samples+1]={t=t,remain=item.remain,level=item.level}
    fresh[name]=samples
  end
  run.training=fresh
end

function Training.snapshot(run,pins)
  local rows={}
  local gap=run and run.trainingGap or 100
  for name,samples in pairs(run and run.training or {}) do
    local first,last=samples[1],samples[#samples]
    local row={name=name,level=last.level,remain=last.remain,pinned=pins and pins[name]==true or false}
    local span,used=last.t-first.t,first.remain-last.remain
    row.used=run.interval.uses[name] or 0
    row.samples=#samples
    row.stale=run.session.seconds-last.t>gap
    if #samples>=3 and span>=60 and used>0 and not row.stale then
      row.rate=used*3600/span
      if last.remain>0 then row.minutes=math.ceil(last.remain*span/(60*used)) end
    end
    rows[#rows+1]=row
  end
  table.sort(rows,function(a,b)
    if a.pinned~=b.pinned then return a.pinned end
    return a.name<b.name
  end)
  local report={rows=SkillSort.prioritize(rows)}
  if run then
    local f=run.trainingFatigue
    report.seconds=run.interval.seconds
    report.used=0
    for _,n in pairs(run.interval.uses) do report.used=report.used+n end
    report.fatigue=f and {spent=f.spent,drops=f.drops,recovered=f.recovered}
  end
  return report
end
return Training
