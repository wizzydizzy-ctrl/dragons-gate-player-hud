-- Counts describe the player's own observed raises. They do not measure how
-- many training attempts failed, or the probability of the next raise.
local SkillSort=require("skill_sort")
local Progress={}

function Progress.report(data,saved)
  local groups,byStat={},{}
  for stat,total in pairs(data and data.attributes or {}) do
    local group={stat=stat,total=total,unknown=total,skills={},counts={}}
    groups[#groups+1]=group
    byStat[stat]=group
  end
  for _,row in ipairs(data and data.raises or {}) do
    local group=byStat[row.stat]
    if group and row.skill then
      local name=SkillSort.canonicalName(row.skill) or row.skill
      group.counts[name]=(group.counts[name] or 0)+1
      group.unknown=group.unknown-1
    end
  end
  table.sort(groups,function(a,b) return a.stat<b.stat end)
  for _,group in ipairs(groups) do
    local best=0
    for name,count in pairs(group.counts) do
      best=math.max(best,count)
      group.skills[#group.skills+1]={name=name,count=count,
        confidence=count>=6 and "Strong" or (count>=3 and "Moderate" or "Limited")}
    end
    group.counts=nil
    table.sort(group.skills,function(a,b)
      if a.count==b.count then return a.name<b.name end
      return a.count>b.count
    end)
    group.skills=SkillSort.prioritize(group.skills)
    for _,skill in ipairs(group.skills) do skill.recommended=skill.count==best end
  end
  return {scope=saved and "Lifetime" or "Session",groups=groups}
end

return Progress
