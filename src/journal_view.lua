local Sort=require("skill_sort")
local Journal=require("journal")
local M={}
local function names(rows)
  local keys={}
  for k in pairs(rows) do keys[#keys+1]=k end
  table.sort(keys)
  return keys
end
local function ratio(n,d,scale,suffix)
  if not d or d<=0 then return "—" end
  return ("%.1f"):format((n or 0)*(scale or 1)/d)..(suffix or "")
end
local function elapsed(n)
  n=n or 0
  return ("%dh %02dm %02ds"):format(math.floor(n/3600),math.floor(n/60)%60,n%60)
end
local function psionics(scope,add)
  add("Ability · skill · stance","Paid / tried","PSI spent",true)
  if not next(scope.psi) then add("Use PSI in game to start recording attempts.") end
  for _,name in ipairs(names(scope.psi)) do
    local a=scope.psi[name]
    local paid,fail,dead=a.paid or 0,a.fail or 0,a.dead or 0
    add(name,paid.."/"..a.tries,a.cost or 0)
    add("Focus · "..fail.." failed",ratio(paid,paid+fail,100,"%"),ratio(a.cost,paid,1,"/cast"))
    add("Dead targets · "..dead,"Unresolved",a.tries-paid-fail-dead)
  end
  add("Focus rate uses paid casts and concentration failures only.")
  add("PSI spent confirms a cost. Hits and damage need separate evidence.")
end
local function efficiency(scope,add,data,p)
  local a=scope.efficiency.all or {}
  local skills=data.practice[p.scope]
  add("Paired results","Amount","Rate",true)
  add("Damage per RT second",a.timed or 0,ratio(a.timed,a.seconds))
  add("Damage per fatigue",a.paired or 0,ratio(a.paired,a.fatigue))
  for _,k in ipairs(data.showLayHands and {"aid","hands"} or {"aid"}) do
    local gain,seconds=0,0
    for _,r in pairs(data.outcomes[p.scope][k] or {}) do
      gain=gain+(r.pairedHP or 0)
      seconds=seconds+(r.pairedSeconds or 0)
    end
    add((k=="aid" and "First Aid" or "Lay Hands").." HP / RT s",gain,ratio(gain,seconds))
  end
  add("Time in roundtime",elapsed(a.wait))
  add("Low energy to fatigue gain",elapsed(a.recovery),(a.waits or 0).." waits")
  add("First confirmed gain within 90s of an insufficient-energy message.")
  add("Weapon · stance · opponent","Hits / tries","Damage",true)
  for _,name in ipairs(names(scope.match)) do
    local r=scope.match[name]
    add(name,r.hits.."/"..(r.hits+r.misses),r.measured>0 and r.damage or "—")
  end
  add("Known creatures only. Other targets are grouped without names.")
  local tries=skills.hits+skills.misses+skills.fumbles
  add("Skill · "..tries.." attacks","Uses","Per 100",true)
  for _,name in ipairs(Sort.prioritize(names(skills.uses))) do
    local n=skills.uses[name]
    if n>0 then add(name,n,ratio(n,tries,100)) end
  end
  add("Uses include practice outside combat. Ratios need measured samples.")
end
local function records(q,add)
  local r=q.best
  add(q.lifetime and "Character records · includes current session" or "Session records",nil,nil,true)
  add("Highest measured hit",(r.damage or 0)>0 and r.damage or "—")
  add("Largest self-heal estimate",(r.heal or 0)>0 and r.heal or "—")
  add("Best block rate",ratio(r.blocks,r.contacts,100,"%"),(r.contacts or 0).." hits")
  add("Includes partial blocks. Requires 25 incoming hits in one session.")
  add("Best saved hunt · net",(r.hunts or 0)>0 and ((r.profit or 0)-(r.loss or 0)).." sp" or "—")
  add("Fastest skill progress",Sort.nameById(r.paceID) or "—",ratio(r.paceUses,r.paceSeconds,3600,"/h"))
  add("Requires five uses and one minute. Uses the whole session.")
  add("Longest survival",elapsed(r.streak))
  add("Current streak",elapsed(r.current))
  add("Survival counts signed-in time until a confirmed death.")
end
local function maintenance(scope,add,data,p)
  local q=data.journal
  local worn,rows={},{}
  for name in pairs(scope.gear) do rows[name]=true end
  for _,g in pairs(q.worn or {}) do
    rows[g.name]=true
    if worn[g.name]~=nil then worn[g.name]=false else worn[g.name]=g end
  end
  add("Item","Repairs","Cost · sp",true)
  for _,name in ipairs(names(rows)) do
    local r=scope.gear[name] or {}
    local g=worn[name]
    add(name,r.repairs or 0,r.fees or 0)
    local cycles=r.cycles or 0
    add("Wear cycles · "..cycles,"Repairs/h",ratio(r.repairs,data.practice[p.scope].seconds,3600))
    if cycles>=3 then
      add("Mean hits to damage",ratio(r.hits,cycles),elapsed(math.floor(r.seconds/cycles)))
      if g and g.condition=="intact" then
        local n=math.max(0,math.floor(r.hits/cycles)-(data.practice.session.takenHits-g.first))
        add("Estimated hits left",n==0 and "Check now" or "~"..n)
      end
    elseif g then add(g.condition.." · Need 3 observed wear cycles for estimates.") end
  end
  if not next(rows) then add("Waiting for equipped items or confirmed repairs.") end
  add("Estimates use incoming hits while worn. Durability is unknown.")
end
local labels={{"psi","Psionics"},{"efficiency","Efficiency"},{"wear","Maintenance"},{"records","Records"}}
function M.draw(data,p,add,action)
  local q=data.journal
  if not q then return false end
  local show=false
  for i,v in ipairs(labels) do
    if p.metric==v[1] then show=true end
  end
  if p.metric and not show then return false end
  for i=1,4,2 do
    local line=add(labels[i][2],labels[i+1][2])
    line.buttons={}
    for index=i,i+1 do
      local key=labels[index][1]
      local selected=p.metric==key
      line.buttons[index-i+1]=action("metric_page",key,selected and "Back to combat" or labels[index][2],selected)
      if selected then line[index-i+1]="‹ "..labels[index][2] end
    end
  end
  if q.error then add(q.error) end
  if not show then return false end
  local scope=q[p.scope]
  if p.metric=="records" then records(q,add)
  elseif not scope then add("No journal readings available for this period.")
  elseif p.metric=="psi" then psionics(scope,add)
  elseif p.metric=="efficiency" then efficiency(scope,add,data,p)
  elseif p.metric=="wear" then maintenance(scope,add,data,p) end
  return true
end
function M.sessions(q,line,t)
  if not q.tools.h.insights.enabled then line("Character History is off.","",t.muted);return end
  local list=Journal.saved(q.tools.store,q.key)
  if not list then q.readError=true;return end
  if #list==0 then line("No completed sessions yet.","Saved at character exit.",t.muted);return end
  for _,s in ipairs(list) do
    local ok,date=pcall(os.date,"%b %d %Y · %H:%M",s.ended)
    line(ok and date or "Session ended",elapsed(s.seconds),t.accent,true)
    line(s.kills.." kills · "..s.deaths.." deaths",s.damage.." damage")
    line("Earned "..s.gross.." sp · spent "..s.spent.." sp","Net "..(s.gross-s.spent).." sp")
    if s.unknown>0 then line("Unpriced transactions",s.unknown,t.muted) end
    line(s.uses.." skill uses · "..s.gains.." gains",s.raises.." stat increases")
    line(s.healed.." successful heals",s.hp.." estimated self HP")
    if s.casts>0 then line(s.casts.." PSI attempts",s.spentPSI.." PSI spent") end
    line("Equipment condition declines",s.damaged)
  end
end
return M
