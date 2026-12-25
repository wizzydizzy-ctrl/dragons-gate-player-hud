-- A fifteen-minute rolling sample, independent of lifetime and session totals.
-- Anchor on a confirmed list, not on the age of the saved skill.
local SkillSort=require("skill_sort")
local Training={}
local WINDOW,GAP=900,100
function Training.observe(run,current)
  local t=run.session.seconds
  local fresh={}
  for name,item in pairs(current) do
    local samples=run.training and run.training[name] or {}
    local last=samples[#samples]
    if last and (item.level~=last.level or item.remain>last.remain or t-last.t>GAP or t<last.t) then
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
  for name,samples in pairs(run and run.training or {}) do
    local first,last=samples[1],samples[#samples]
    local row={name=name,level=last.level,remain=last.remain,pinned=pins and pins[name]==true or false}
    local span,used=last.t-first.t,first.remain-last.remain
    if #samples>=3 and span>=60 and used>0 and run.session.seconds-last.t<=GAP then
      row.rate=used*3600/span
      if last.remain>0 then row.minutes=math.ceil(last.remain*span/(60*used)) end
    end
    rows[#rows+1]=row
  end
  table.sort(rows,function(a,b)
    if a.pinned~=b.pinned then return a.pinned end
    return a.name<b.name
  end)
  return {rows=SkillSort.prioritize(rows)}
end
return Training
