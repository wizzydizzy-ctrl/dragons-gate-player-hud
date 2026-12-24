-- Pure rules used by both the live roller and historical replay.
local Rules={}
Rules.order={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
Rules.labels={"Awful","Poor","Low","Aver","Fair","Good","Great","Excel","Superb"}
local paired={PRE="VOI",LUK="APP",VOI="PRE",APP="LUK"}

function Rules.limit(value)
  value=tonumber(value)
  return value and value>=1 and value==math.floor(value) and value or nil
end
local limit=Rules.limit
function Rules.minimumFor(cfg,name)
  local minimums=cfg.min_stats or {}
  local value=minimums[name]
  if value==nil and paired[name] then value=minimums[paired[name]] end
  return tonumber(value)
end

function Rules.minimumFailures(cfg,stats,names)
  local out={}
  if cfg.use_min_stats~=true then return out end
  for _,name in ipairs(names or Rules.order) do
    local needed=Rules.minimumFor(cfg,name)
    if needed and stats[name]~=nil and stats[name]<needed then
      out[#out+1]=name.." "..stats[name].."<"..needed
    end
  end
  return out
end

function Rules.assignmentPlan(cfg,pool,names)
  if type(pool)=="table" and #pool==#Rules.order then names=names or Rules.order end
  if type(pool)~="table" or not names then return nil,"the pool is incomplete" end
  local wanted={}
  if cfg.use_min_stats==true then
    for index,name in ipairs(names) do
      local needed=Rules.minimumFor(cfg,name)
      if needed then wanted[#wanted+1]={name=name,needed=needed,index=index} end
    end
  end
  table.sort(wanted,function(a,b) if a.needed~=b.needed then return a.needed>b.needed end; return a.index<b.index end)
  local available,plan={},{}
  for i,value in ipairs(pool) do available[i]=value end
  table.sort(available,function(a,b) return a>b end)
  for _,entry in ipairs(wanted) do
    if not available[1] or available[1]<entry.needed then
      local name=cfg.sorted_slots and ("Slot #"..entry.index) or entry.name
      return nil,name.." cannot reach "..entry.needed
    end
    local value=table.remove(available,1)
    plan[#plan+1]={stat=entry.name,value=value,label=Rules.labels[value]}
  end
  return plan,available
end

function Rules.requireMinimums(cfg,pool)
  if cfg.use_min_stats~=true then return false end
  if not pool then return cfg.require_min_stats_to_stop~=false end
  local mode=cfg.arrange_mode or "manual"
  return mode=="minimums" or (mode=="manual" and cfg.require_min_stats_to_stop~=false)
end

function Rules.poolFailures(cfg,pool,names)
  local out,greats,goodPlus={},0,0
  for _,value in ipairs(pool or {}) do
    if value>=7 then greats=greats+1 end
    if value>=6 then goodPlus=goodPlus+1 end
  end
  local neededGreats,neededGoodPlus=limit(cfg.minimum_greats),limit(cfg.minimum_good_plus)
  if neededGreats and greats<neededGreats then out[#out+1]="Greats "..greats.."<"..neededGreats end
  if neededGoodPlus and goodPlus<neededGoodPlus then out[#out+1]="Good+ "..goodPlus.."<"..neededGoodPlus end
  if Rules.requireMinimums(cfg,true) then
    local plan,err=Rules.assignmentPlan(cfg,pool,names)
    if not plan then out[#out+1]=err end
  end
  return out
end

-- Omit position for an independent qualification count. With a position the
-- cap preempts even a hard stop, exactly as it does at the live prompt.
function Rules.decide(cfg,roll,position)
  local cap=limit(cfg.max_rolls)
  if position and cap and position>=cap then return "cap","Reached max rolls "..cap end
  local hard,target=limit(cfg.hard_stop),limit(cfg.target_total)
  if position and not cap and not ((target and target<=roll.maximum) or (hard and hard<=roll.maximum)) then
    return "unreachable","Configured total cannot be reached by this "..roll.maximum.."-point roll format"
  end
  if hard and roll.total>=hard then return "hard","hard stop "..hard end
  local floor=not roll.pool and limit(cfg.minimum_fit)
  if floor and not Rules.labels[roll.fit] then
    return "review","Fit missing or ambiguous. Rolling paused for manual review."
  end
  if not target or roll.total<target then return "reject","below target "..tostring(target or "disabled"),"total" end
  if floor and roll.fit<floor then return "reject","Fit "..Rules.labels[roll.fit].." below "..Rules.labels[floor],"fit" end
  if roll.pool or Rules.requireMinimums(cfg,false) then
    local failures=roll.pool and Rules.poolFailures(cfg,roll.pool,roll.order) or Rules.minimumFailures(cfg,roll.stats,roll.order)
    if #failures>0 then return "reject",table.concat(failures,", "),roll.pool and "pool" or "stats" end
  end
  return "normal","target "..target
end

-- A replay also asks whether the offer would pass without a total override.
-- Keep the goal (including 1 for Minimums Only), Fit and placement rules.
-- This snapshot never participates in the live stop decision.
function Rules.criteriaOnly(cfg)
  local criteria={min_stats={}}
  for name,value in pairs(cfg) do
    if name~="hard_stop" and name~="max_rolls" and name~="min_stats" then criteria[name]=value end
  end
  -- Reports expose their own rule tables. Keep append-only replay caches
  -- independent of later edits to those tables.
  for name,value in pairs(cfg.min_stats or {}) do criteria.min_stats[name]=value end
  return criteria
end

function Rules.explain(cfg,roll,kind,reason)
  if kind~="hard" and kind~="normal" then return reason end
  local parts={kind=="normal" and ("normal "..reason) or reason}
  if kind=="hard" then
    local target=limit(cfg.target_total)
    if not target then parts[#parts+1]="normal target off"
    elseif roll.total<target then parts[#parts+1]="below target "..target end
    if roll.pool then
      for _,failure in ipairs(Rules.poolFailures(cfg,roll.pool,roll.order)) do parts[#parts+1]=failure end
    elseif Rules.requireMinimums(cfg,false) then
      for _,name in ipairs(roll.order or Rules.order) do
        local goal=Rules.minimumFor(cfg,name)
        if goal and roll.stats[name] and roll.stats[name]<goal then parts[#parts+1]=name.." missed "..Rules.labels[goal] end
      end
    end
    local floor=not roll.pool and limit(cfg.minimum_fit)
    if floor and (not roll.fit or roll.fit<floor) then parts[#parts+1]="Fit override" end
  else
    if Rules.requireMinimums(cfg,roll.pool) then parts[#parts+1]="minimums met" end
    if not roll.pool and limit(cfg.minimum_fit) then parts[#parts+1]="Fit met" end
  end
  return table.concat(parts," · ")
end
return Rules
