-- Views use snapshots only. Unknown levels and unconfirmed results never
-- enter the comparison between two levels.
local M={}
local Stances=require("stance_insights")
local titles={disarm="Disarming",aid="First Aid",hands="Channeling (lay hands)",turn="Turn Undead"}
local function names(rows)
  local keys={}
  for name in pairs(rows) do keys[#keys+1]=name end
  table.sort(keys)
  return keys
end
local function ratio(a,b)
  return b>0 and string.format("%.1f",a/b) or "—"
end
local function percent(r)
  if r and r.success and r.success+r.fails>0 then return 100*r.success/(r.success+r.fails) end
end
local function rate(r)
  local pct=percent(r)
  return pct and string.format("%.1f%%",pct) or "—"
end
local function sums(rows)
  local total={}
  for _,r in pairs(rows) do
    for k,n in pairs(r) do total[k]=(total[k] or 0)+n end
  end
  return total
end
local function summary(add,kind,r)
  if not r or not r.attempts then return end
  add("Succeeded / failed",r.success,r.fails)
  if kind=="disarm" then
    add("Already unarmed",r.unarmed or 0,"")
    add("Unconfirmed",r.attempts-r.success-r.fails-(r.unarmed or 0),"")
    add("Success per attempt",string.format("%.1f%%",100*r.success/math.max(r.attempts,1)),"")
    return
  end
  add("Unconfirmed",r.attempts-r.success-r.fails,"")
  add("Avg delay (s) / samples",ratio(r.seconds,r.timed),r.timed)
  if kind=="turn" then
    add("Dust / immobilized",r.dust,r.frozen)
    add("Frightened",r.fear,"")
  else
    add("Already at full HP",r.full,"")
    add("Avg HP / samples",ratio(r.hp,r.measured),r.measured)
    add("HP per delay second",ratio(r.pairedHP,r.pairedSeconds),r.paired.." pairs")
  end
end
local function compare(p,rows,add,action,blocks)
  local keys=names(rows)
  if keys[1]==-1 then table.remove(keys,1) end
  local a,b=p.levelA,p.levelB
  if not rows[a] then a=keys[1] end
  if not rows[b] then b=keys[#keys] end
  if #keys>=2 then
    local x,y=rows[a],rows[b]
    add("Compare levels","A · "..a,"B · "..b,true)
    add(blocks and "Block rate" or "Success rate",rate(x),rate(y))
    if blocks then add("Shield blocks",x.success,y.success) end
    add(blocks and "Total hits" or "Confirmed",x.success+x.fails,y.success+y.fails)
    local px,py=percent(x),percent(y)
    if px and py and a~=b then
      add(string.format("Level %d → %d   %+.1f percentage points",a,b,py-px),nil,nil,true)
    else add("Select two levels with confirmed outcomes.") end
    add("Observed change only. Small samples, targets and conditions can affect the result.")
  end
  add(blocks and "Level · blocks / hits · rate" or "Level · successes / confirmed · rate",#keys>1 and "Base" or "",#keys>1 and "Compare" or "",true)
  for _,level in ipairs(keys) do
    local r=rows[level]
    local caption=string.format("%d · %d/%d · %s",level,r.success,r.success+r.fails,rate(r))
    if #keys>1 then
      local line=add(caption,"A","B")
      line.buttons={[2]=action("level_a",level,"Use level "..level.." as baseline",level==a),
                    [3]=action("level_b",level,"Compare against level "..level,level==b)}
    else add(caption) end
  end
  if rows[-1] then add("Unknown level · "..rows[-1].attempts.." attempts excluded from level history.") end
  if #keys<2 then add("Two known levels are needed to compare rates. Use Lifetime for previous sessions.") end
end
local function armor(d,add)
  add("Absorption messages","Gear","Natural",true)
  add("Full or partial",d.equipment,d.natural)
  add("Hits with both layers",d.layers,"")
  for _,pair in ipairs({{"Armor",d.armor},{"Body location",d.locations}}) do
    add(pair[1],"Hits","Avg dmg",true)
    for _,name in ipairs(names(pair[2])) do
      local r=pair[2][name]
      add(name,r.count,ratio(r.total,r.count))
    end
  end
  add("Damage uses reported amounts. Armor uses the absorption message or last equipped body armor. Attacks can vary.")
end
function M.costs(d,costs,add)
  if not d then return end
  local totals,fp,n={},0,0
  for name,r in pairs(costs) do totals[name]=r.cost end
  add("Casting","Payments","Fatigue",true)
  for _,name in ipairs(names(d.casts)) do
    local r=d.casts[name]
    add(name,r.count,r.total)
    totals[name]=(totals[name] or 0)+r.total
    fp,n=fp+r.total,n+r.count
  end
  add("Casting total",n,fp)
  add("Casting + upkeep","","Fatigue",true)
  local total=0
  for _,name in ipairs(names(totals)) do
    total=total+totals[name]
    add(name,"",totals[name])
  end
  add("Combined fatigue","",total)
end
-- Sum contacts, never percentages. The same cells supply both cross-sections.
local function blockStats(scope)
  local report={byLevel={},byStance={},cells={}}
  local function count(row,r)
    row=row or {success=0,fails=0,full=0,partial=0}
    row.full,row.partial=row.full+r.full,row.partial+r.partial
    row.success=row.full+row.partial
    row.fails=row.fails+r.hits-r.full-r.partial
    return row
  end
  for key,r in pairs(scope and scope.shield or {}) do
    local stance,level=key:match("^(%a+) (.+)$")
    level=tonumber(level) or -1
    report.total=count(report.total,r)
    report.byLevel[level]=count(report.byLevel[level],r)
    report.byStance[stance]=count(report.byStance[stance],r)
    report.cells[level]=report.cells[level] or {}
    report.cells[level][stance]=count(nil,r)
  end
  return report
end
local function blockPair(r)
  return r and (r.success.." / "..(r.success+r.fails)) or "0 / 0",rate(r)
end
local function stanceBlocks(report,add)
  add("Shield by stance","Blocks / hits","Rate",true)
  for _,name in ipairs(Stances.order) do
    local r=report.byStance[name]
    if r then add(name,blockPair(r)) end
  end
end
function M.stanceBlocks(scope,add)
  if scope and next(scope.shield or {}) then stanceBlocks(blockStats(scope),add) end
end
local function shieldRows(scope,level,p,add,action)
  local report=blockStats(scope)
  local total=report.total
  local selected=p.metric=="shield"
  add("Defense","Blocks / hits","Rate",true)
  local line=add(selected and "‹ Back · Shield blocks" or "Shield blocks",blockPair(total))
  line.buttons={action("metric_page","shield",selected and "Back to combat" or "Compare Shield Use levels and stances",selected)}
  if not selected then return false end
  add("Shield Use · level "..(level or "?").." now. Each full or partial shield or buckler defense counts once. Misses and fumbles are excluded.")
  if not total then add("No incoming hits recorded in this period.");return true end
  add("Total hits",total.success+total.fails,"")
  add("Full / partial blocks",total.full,total.partial)
  add("Hits without a shield block",total.fails,"")
  stanceBlocks(report,add)
  local levels=report.byLevel
  local unknown=levels[-1]
  levels[-1]=nil
  if unknown then add("Unknown level",blockPair(unknown)) end
  if next(levels) then
    compare(p,levels,add,action,true)
    add("Shield Use · stance","Blocks / hits","Rate",true)
    for _,n in ipairs(names(levels)) do
      for _,stance in ipairs(Stances.order) do
        local r=report.cells[n][stance]
        if r then add("Level "..n.." · "..stance,blockPair(r)) end
      end
    end
  end
  if unknown or report.byStance.Unknown then
    add("Run SKILLS and STATUS to identify future hits. Earlier unknowns stay in the total.")
  end
  return true
end

function M.show(data,p,add,action)
  local book=data.outcomes
  if not book or p.extra then return false end
  if require("journal_view").draw(data,p,add,action) then return true end
  local scope=book[p.scope]
  local detail=data.records and data.records.details and data.records.details[p.scope]
  if p.metric=="armor" and not detail then p.metric=nil end
  if book.error then add(book.error) end
  if not scope then return false end
  if shieldRows(scope,book.levels.shield,p,add,action) then return true end
  add("Skill · current level","Attempts","Success",true)
  local kinds=data.showLayHands and {"turn","aid","hands","disarm"} or {"turn","aid","disarm"}
  for _,kind in ipairs(kinds) do
    local total=(scope[kind] or {})[book.levels[kind] or -1] or {}
    local label=titles[kind].." · level "..(book.levels[kind] or "?")
    local selected=p.metric==kind
    local line=add(selected and "‹ Back · "..label or label,total.attempts or 0,rate(total))
    line.buttons={[1]=action("metric_page",kind,selected and "Back to combat" or "Compare levels",selected)}
  end
  if detail and (not p.metric or p.metric=="armor") then
    local selected=p.metric=="armor"
    add(selected and "‹ Back · Armor" or "Armor effectiveness").buttons={
      action("metric_page","armor",selected and "Back to combat" or "Damage by armor and body location",selected)}
    if selected then armor(detail,add);return true end
  end
  local kind=p.metric
  if not kind then return false end
  local rows=scope[kind] or {}
  local total=sums(rows)
  if not total.attempts then add("No attempts recorded in this period.");return true end
  add("Only confirmed outcomes count toward success. The top rows show results at your current skill levels.")
  compare(p,rows,add,action)
  local heading=false
  for _,level in ipairs(names(rows)) do
    for _,stance in ipairs(Stances.order) do
      local r=scope.byStance and scope.byStance[stance.." "..kind.." "..level]
      if r then
        if not heading then add("Stance at attempt","Attempts","Success",true);heading=true end
        add(stance.." · level "..level,r.attempts,rate(r))
      end
    end
  end
  add("All levels in this period","Attempts","Success",true)
  add("Total",total.attempts,rate(total))
  local stats=data.practice and data.practice[p.scope]
  add("Attempts per hour",ratio(total.attempts*3600,stats and stats.seconds or 0),"")
  summary(add,kind,total)
  if kind=="disarm" then
    add("Opponent","Won / tried","Success",true)
    for _,name in ipairs(names(scope.opponents or {})) do
      local r=scope.opponents[name]
      add(name,r.success.."/"..(r.success+r.fails),rate(r))
    end
    add("Only your confirmed results count here. Unarmed targets and unresolved commands stay separate.")
    return true
  end
  if kind~="turn" then
    add("Healing by level","Avg HP","HP/s",true)
    for _,n in ipairs(names(rows)) do
      local r=rows[n]
      if n>=0 then add("Level "..n.." · "..r.measured.." samples",ratio(r.hp,r.measured),ratio(r.pairedHP,r.pairedSeconds)) end
    end
  end
  if kind=="turn" then
    add("Undead","Attempts","Success",true)
    for _,name in ipairs(names(scope.targets)) do
      local r=scope.targets[name]
      add(name,r.attempts,rate(r))
    end
  else
    add("HP estimates exclude heals that reach full health. HP/s requires an isolated gain and a matching delay.")
  end
  return true
end
return M
