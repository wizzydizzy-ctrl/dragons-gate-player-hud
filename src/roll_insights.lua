-- Replay complete, prompt-confirmed offers without touching timers, commands or settings.
local Rules=require("roll_rules")
local Insights={}; Insights.__index=Insights
local History=require("roll_history")
local cap=10000
local sessionSerial=0
local function copy(t)
  local out={}
  for k,v in pairs(t) do out[k]=type(v)=="table" and copy(v) or v end
  return out
end
local function normalize(s) return (s or ""):lower():gsub("%s+"," ") end
local function key(r) return normalize(r.race).."/"..normalize(r.class) end
local function bucket(r)
  return {race=r.race,class=r.class,primes=r.primes or "",stats={},pool={}}
end
local function remember(groups,r,number)
  local id=key(r)
  local b=groups[id] or bucket(r); groups[id]=b
  if r.primes and r.primes~="" then b.primes=r.primes end
  local list=b[r.kind]
  list[#list+1]={values=r.values,number=number or (#list+1),fit=r.fit,session=r.session,primes=r.primes}
  return b
end
function Insights.new(adapter,order,labels)
  local self=setmetatable({order=order,labels=labels},Insights)
  self:reset()
  if adapter.dataBase then
    local ok,base=pcall(adapter.dataBase)
    if ok and type(base)=="string" and base~="" then self.store=History.new(base) end
  end
  return self
end
function Insights:reset()
  self.session=nil; self.latest=nil; self.cache=nil; self.savedCache=nil
  self.sessionId=nil
end
function Insights:historyGroups()
  if not self.history then
    local list,err
    if self.store then
      local ok
      ok,list,err=pcall(self.store.load,self.store)
      if not ok then list=nil; err=true end
    end
    if err then self.storageError=true end
    self.history={}; self.length=0; self.raceCache=nil
    for _,r in ipairs(list or {}) do remember(self.history,r); self.length=self.length+1 end
  end
  return self.history
end
function Insights:record(roll,number,context,logging)
  -- Older tables have different characteristics. Do not align them by position.
  if #roll.order~=#self.order then self:reset(); return end
  local values={}
  for i,name in ipairs(self.order) do
    if roll.order[i]~=name then self:reset(); return end
    values[i]=roll.pool and roll.pool[i] or roll.stats[name]
  end
  if roll.pool then table.sort(values,function(a,b) return a>b end) end
  if not self.sessionId and os and os.time then
    sessionSerial=(sessionSerial+1)%100000
    self.sessionId=string.format("%d%05d",os.time(),sessionSerial)
  end
  local r={kind=roll.pool and "pool" or "stats",race=context.race,class=context.class,
    primes=context.primes or "",values=table.concat(values),session=self.sessionId}
  if not roll.pool and self.labels[roll.fit] then r.fit=roll.fit end
  if not self.session or key(r)~=key(self.session) then self.session=bucket(r) end
  self.latest=r.kind
  local b=self.session
  if r.primes~="" then b.primes=r.primes end
  local list=b[r.kind]
  if #list>=cap then
    -- Trim in batches to avoid shifting 10,000 rows on every update.
    list={}; for i=501,cap do list[#list+1]=b[r.kind][i] end; b[r.kind]=list
  end
  list[#list+1]={values=r.values,number=number,fit=r.fit,session=r.session,primes=r.primes}
  if logging and r.race and r.class and self.store then
    local ok,saved=pcall(self.store.append,self.store,r)
    if not ok or not saved then self.storageError=true; return end
    if self.history then
      if self.length>=cap then self.history=nil
      else remember(self.history,r); self.length=self.length+1 end
    end
  end
end

-- All rows are scored independently. The first actual stop also respects the
-- cap and missing-Fit safety check, using the retained sample in display order.
local function tally()
  return {n=0,hits=0,normal=0,hard=0,qualified=0,reviews=0,fitCount=0,goodFit=0,
    fitGrades={},qualifiedFit=0,qualifiedGood=0,sessionIds={},sessions=0,unknownSessions=0,
    blocked={total=0,fit=0,stats=0,pool=0},belowAfterMinimums=0}
end
local function unpackRoll(row,pool)
  local values,total={},0
  for i,name in ipairs(Rules.order) do
    local v=row.values:byte(i)-48
    values[pool and i or name]=v
    total=total+v
  end
  local roll={total=total,maximum=99,order=Rules.order}
  if pool then roll.pool=values else roll.stats=values; roll.fit=row.fit end
  return roll
end
local function offer(row,roll,kind,reason,cfg)
  return {number=row.number,values=row.values,total=roll.total,fit=roll.fit,kind=kind,
    reason=Rules.explain(cfg,roll,kind,reason)}
end
local function score(a,row,cfg,pool,short)
  local roll=unpackRoll(row,pool)
  a.n=a.n+1
  if short==0 then a.hits=a.hits+1 end
  if row.session then
    if not a.sessionIds[row.session] then a.sessions=a.sessions+1; a.sessionIds[row.session]=true end
  else a.unknownSessions=a.unknownSessions+1 end
  if roll.fit then
    a.fitCount=a.fitCount+1
    if roll.fit>=6 then a.goodFit=a.goodFit+1 end
  end
  local kind,reason,block=Rules.decide(cfg,roll)
  if kind=="normal" or kind=="hard" then
    a.qualified=a.qualified+1; a[kind]=a[kind]+1
    if roll.fit then
      a.qualifiedFit=a.qualifiedFit+1
      if roll.fit>=6 then a.qualifiedGood=a.qualifiedGood+1 end
    end
    if not a.first then a.first=offer(row,roll,kind,reason,cfg) end
  elseif kind=="review" then a.reviews=a.reviews+1
  elseif block then
    a.blocked[block]=a.blocked[block]+1
    if block=="total" and short==0 then a.belowAfterMinimums=a.belowAfterMinimums+1 end
  end
  -- Keep missing Fit distinct, even on a total override. Pools have no
  -- confirmed placement here, so never treat their provisional Fit as real.
  if not pool then
    local grade=roll.fit or 0
    local bucket=a.fitGrades[grade] or {seen=0,qualified=0}
    a.fitGrades[grade]=bucket
    bucket.seen=bucket.seen+1
    if kind=="normal" or kind=="hard" then
      bucket.qualified=bucket.qualified+1
      local best=a.bestQualifiedFit
      if roll.fit and (not best or grade>best.grade or (grade==best.grade and roll.total>best.total)) then
        a.bestQualifiedFit={grade=grade,total=roll.total,values=row.values,primes=row.primes,kind=kind,number=row.number}
      end
    end
  end
  if not a.firstStop then
    local stop,why=Rules.decide(cfg,roll,a.n)
    if stop~="reject" then
      a.firstStop=offer(row,roll,stop,why,cfg)
      if stop=="hard" or stop=="normal" then a.firstHold=a.firstStop end
    end
  end
  return roll,kind
end
local function summary(a)
  local out={count=a.n,matches=a.hits}
  for _,k in ipairs({"qualified","hard","normal","reviews","fitCount","goodFit","fitGrades","bestQualifiedFit","qualifiedFit",
      "qualifiedGood","sessions","unknownSessions","first","firstStop","firstHold","blocked","belowAfterMinimums"}) do
    local v=a[k]; out[k]=type(v)=="table" and copy(v) or v
  end
  return out
end

local function better(r,old)
  if not old or r.short~=old.short then return not old or r.short<old.short end
  if r.misses~=old.misses then return r.misses<old.misses end
  if r.fit~=old.fit then return (r.fit or 0)>(old.fit or 0) end
  return r.total>old.total
end
local function addRoll(a,row,cfg,pool,locks)
  local short,misses,missing,blocked=0,0,nil,false
  for i,c in ipairs(a.cols) do
    local v=row.values:byte(i)-48
    c.sum=c.sum+v; c.freq[v]=(c.freq[v] or 0)+1
    if v>c.high then c.high=v; c.first=row.number end
    if v>=c.target then c.hits=c.hits+1
    else
      short=short+c.target-v; misses=misses+1; missing=i
      if locks[Rules.order[i]] then blocked=true end
    end
  end
  local roll,kind=score(a,row,cfg,pool,short)
  local total=roll.total
  a.sum=a.sum+total
  if total>a.best then
    a.best=total; a.bestNumber=row.number; a.bestValues=row.values; a.bestTotalFit=roll.fit
  end
  if roll.fit and (not a.bestFit or roll.fit>a.bestFit or (roll.fit==a.bestFit and total>a.bestFitTotal)) then
    a.bestFit=roll.fit; a.bestFitTotal=total; a.bestFitNumber=row.number; a.bestFitValues=row.values
  end
  if short==1 and not blocked then
    local c=a.cols[missing]; c.gain=c.gain+1
  end
  local candidate={short=short,total=total,number=row.number,values=row.values,misses=misses,fit=roll.fit}
  if not a.closest or short<a.closest.short or (short==a.closest.short and total>a.closest.total) then
    a.closest=candidate
  end
  if not pool and not blocked and short>0 and better(candidate,a.nearest) then a.nearest=candidate end
  if not pool and not blocked and short>0 and kind=="reject" and Rules.requireMinimums(cfg,false)
      and better(candidate,a.admit) and Rules.decide(a.withoutMinimums,roll)=="normal" then
    a.admit=candidate
  end
end

local function initialTargets(cfg,names,pool)
  local goals={}
  for i,name in ipairs(names) do goals[i]=cfg.use_min_stats and tonumber((cfg.min_stats or {})[name]) or 0 end
  if pool then table.sort(goals,function(a,b) return a>b end) end
  return goals
end
local function primaryStats(primes)
  local p={}
  for name in (primes or ""):gmatch("%u+") do p[name]=true end
  return p
end

-- Start from all-off. Raise a single floor for a balanced build, or for the
-- reported prime stats only. Every candidate must have occurred together.
local rates={balanced=0.05,realistic=0.10,exceptional=0.01,class=0.05}
local function preset(list,names,primes,style,locks,base)
  local rate=rates[style]
  if not rate then return nil,"Unknown preview." end
  if #list<100 then return nil,"Presets need at least 100 rolls for this build." end
  local eligible,targets,subset={},{},{}
  for i,name in ipairs(names) do
    targets[i]=locks[name] and base[i] or 0
    if not locks[name] and (style~="class" or primes[name]) then eligible[#eligible+1]=i end
  end
  if #eligible==0 then return nil,"No unlocked stats available for this preset. Check locks and class primes." end
  local need=math.ceil(rate*#list)
  for _,row in ipairs(list) do
    local fits=true
    for i,v in ipairs(targets) do if row.values:byte(i)<v+48 then fits=false; break end end
    if fits then subset[#subset+1]=row end
  end
  if #subset<need then return nil,"Too few rolls meet your locked targets for this preset." end
  -- Round robin keeps the build broad. Start each pass with the least
  -- restrictive step, then keep only the complete rolls still matching.
  for rank=2,9 do
    local candidates={}
    for _,i in ipairs(eligible) do
      if rank==2 or targets[i]==rank-1 then
        local count=0
        for _,r in ipairs(subset) do if r.values:byte(i)>=48+rank then count=count+1 end end
        if count>=need then candidates[#candidates+1]={i=i,count=count} end
      end
    end
    if #candidates==0 then break end
    table.sort(candidates,function(a,b) if a.count==b.count then return a.i<b.i end; return a.count>b.count end)
    for _,candidate in ipairs(candidates) do
      local i=candidate.i; local keep={}
      for _,r in ipairs(subset) do if r.values:byte(i)>=48+rank then keep[#keep+1]=r end end
      if #keep>=need then targets[i]=rank; subset=keep end
    end
  end
  if not table.concat(targets):find("[1-9]") then return nil,"No supported targets yet." end
  return targets
end

local numeric={"target_total","hard_stop","minimum_fit","max_rolls","minimum_greats","minimum_good_plus"}
local function ruleSet(cfg,overrides)
  local rules={arrange_mode=cfg.arrange_mode or "manual",use_min_stats=cfg.use_min_stats==true,
    require_min_stats_to_stop=cfg.require_min_stats_to_stop~=false,min_stats={}}
  for _,k in ipairs(numeric) do
    local raw=cfg[k]
    if overrides and overrides[k]~=nil then raw=overrides[k] end
    rules[k]=Rules.limit(raw)
  end
  if overrides and overrides.require_min_stats_to_stop~=nil then
    rules.require_min_stats_to_stop=overrides.require_min_stats_to_stop==true
  end
  for _,name in ipairs(Rules.order) do rules.min_stats[name]=Rules.minimumFor(cfg,name) end
  return rules
end
local function signature(cfg,targets,locks)
  local parts={table.concat(targets),cfg.arrange_mode,tostring(cfg.use_min_stats),tostring(cfg.require_min_stats_to_stop)}
  for _,k in ipairs(numeric) do parts[#parts+1]=cfg[k] or 0 end
  if cfg.sorted_slots then parts[#parts+1]="slots" end
  if locks then for _,name in ipairs(Rules.order) do if locks[name] then parts[#parts+1]=name end end end
  return table.concat(parts,"/")
end
local function setTargets(cfg,targets)
  cfg.use_min_stats=false
  for i,name in ipairs(Rules.order) do
    cfg.min_stats[name]=targets[i]>0 and targets[i] or nil
    if targets[i]>0 then cfg.use_min_stats=true end
  end
end
local function replayRow(a,row,cfg,pool,targets)
  local short=0
  for i,v in ipairs(targets) do if row.values:byte(i)<v+48 then short=1; break end end
  score(a,row,cfg,pool,short)
end
local function replay(cache,list,cfg,pool,targets)
  local id=signature(cfg,targets)
  local a=cache[list]
  if not a or a.id~=id then a=tally(); a.id=id; cache[list]=a end
  for n=a.n+1,#list do replayRow(a,list[n],cfg,pool,targets) end
  return summary(a)
end

-- Only compare recorded, in-place offers with the same reported prime set.
-- A class can appear with or without spaces. Count each race just once.
local function primeKey(text)
  local stats,names=primaryStats(text),{}
  for _,name in ipairs(Rules.order) do if stats[name] then names[#names+1]=name end end
  return table.concat(names," ")
end
local function compareRaces(self,groups,keys,group,rules,targets)
  local primes=primeKey(group.primes)
  local result={rows={},minimum=100,eligible=0,ready=false,primes=primes}
  if primes=="" or not group.class then return result end
  local class=normalize(group.class):gsub(" ","")
  local id=class.."/"..primes.."/"..signature(rules,targets)
  local cache=self.raceCache
  if not cache or cache.id~=id then
    cache={id=id,seen={},samples={},primary=primaryStats(primes)}
    self.raceCache=cache
  end
  -- History lists are append-only until a trim reloads all groups.
  local included={}
  for _,key in ipairs(keys) do
    local b=groups[key]
    if normalize(b.class):gsub(" ","")==class then
      local race=normalize(b.race)
      local a=cache.samples[race]
      if not a then
        a=tally(); a.sums={}; a.excluded=0; a.race=b.race; cache.samples[race]=a
      end
      if not included[race] then
        result.rows[#result.rows+1]={race=a.race,current=race==normalize(group.race)}
        included[race]=true
      end
      for n=(cache.seen[key] or 0)+1,#b.stats do
        local row=b.stats[n]
        if row.session and primeKey(row.primes)==primes and (not rules.minimum_fit or row.fit) then
          replayRow(a,row,rules,false,targets)
          for i,name in ipairs(Rules.order) do
            if cache.primary[name] then a.sums[i]=(a.sums[i] or 0)+row.values:byte(i)-48 end
          end
        else a.excluded=a.excluded+1 end
      end
      cache.seen[key]=#b.stats
    end
  end
  for _,row in ipairs(result.rows) do
    local a=cache.samples[normalize(row.race)]
    row.count=a.n; row.sessions=a.sessions; row.excluded=a.excluded
    if a.n>=result.minimum then result.eligible=result.eligible+1 end
  end
  result.ready=result.eligible>=2
  for _,row in ipairs(result.rows) do
    if result.ready and row.count>=result.minimum then
      local a=cache.samples[normalize(row.race)]
      row.matches=a.hits; row.qualified=a.qualified; row.fitCount=a.fitCount; row.goodFit=a.goodFit
      row.fitGrades=copy(a.fitGrades)
      if a.bestQualifiedFit then row.bestQualifiedFit=copy(a.bestQualifiedFit) end
      row.averages={}
      for i,name in ipairs(Rules.order) do
        if a.sums[i] then row.averages[#row.averages+1]={name=name,value=a.sums[i]/a.n} end
      end
    end
  end
  return result
end

-- Lower only the missed ranks of one real offer. Replaying that vector gives
-- the exact gain without combining unrelated single-stat counterfactuals.
local function suggestion(a,candidate,cfg,targets)
  if not candidate then return end
  local nextTargets,changes={},{}
  for i,value in ipairs(targets) do
    local v=math.min(value,candidate.values:byte(i)-48)
    nextTargets[i]=v
    if v<value then changes[#changes+1]={name=Rules.order[i],target=v} end
  end
  local rules=copy(cfg)
  setTargets(rules,nextTargets)
  local nextScore=replay(a.suggestions,a.list,rules,false,nextTargets)
  return {targets=nextTargets,changes=changes,number=candidate.number,fit=candidate.fit,
    matches=nextScore.matches,qualified=nextScore.qualified,extra=nextScore.matches-a.hits,
    extraQualified=nextScore.qualified-a.qualified,extraGood=nextScore.qualifiedGood-a.qualifiedGood,
    extraFit=nextScore.qualifiedFit-a.qualifiedFit}
end

function Insights:report(request,cfg,context)
  request=request or {}
  local history=request.history==true
  local pool=(request.kind or self.latest)=="pool"
  local kind=pool and "pool" or "stats"
  local group=self.session or bucket(context)
  local groups=history and self:historyGroups() or nil
  local keys,index={},1
  if history then
    for id,b in pairs(groups) do if #b[kind]>0 then keys[#keys+1]=id end end
    table.sort(keys)
    for i,id in ipairs(keys) do if id==(request.key or key(group)) then index=i end end
    if #keys>0 then
      index=(index-1+(request.step or 0))%#keys+1
      group=groups[keys[index]]
    else group=bucket({}) end
  end
  local list=group[kind]
  local primaries=primaryStats(group.primes)
  local locks=not pool and request.locks or {}
  local rules=ruleSet(request.draft or cfg,request.rules)
  local goals=request.targets or initialTargets(rules,self.order,pool)
  local targets,notice={}
  for i=1,#self.order do
    local n=tonumber(goals[i]); targets[i]=self.labels[n] and n or 0
  end
  if pool then table.sort(targets,function(a,b) return a>b end) end
  if request.preset then
    if pool then notice="Presets use assigned stats. Pools are unassigned."
    else
      local proposed
      proposed,notice=preset(list,self.order,primaries,request.preset,locks,targets)
      if proposed then targets=proposed end
    end
  end
  -- A sorted pool preview tests slot feasibility, never named assignments.
  -- Keep the original names for live-plan explanations when slots are unedited.
  if request.targets or (request.preset and not notice) then
    setTargets(rules,targets)
    if pool then rules.sorted_slots=true end
  end
  local fingerprint=signature(rules,targets,locks)
  local a=self.cache
  if not a or a.list~=list or a.fingerprint~=fingerprint then
    a=tally()
    a.list=list; a.fingerprint=fingerprint; a.sum=0; a.best=0; a.cols={}; a.suggestions={}
    a.withoutMinimums=copy(rules); a.withoutMinimums.use_min_stats=false
    for i,v in ipairs(targets) do a.cols[i]={target=v,sum=0,high=0,freq={},hits=0,gain=0} end
    self.cache=a
  end
  for i=a.n+1,#list do addRoll(a,list[i],rules,pool,locks) end
  local result=summary(a)
  result.kind=kind; result.history=history; result.key=key(group); result.index=index; result.groups=#keys
  result.race=group.race; result.class=group.class; result.primes=group.primes
  result.targets=targets; result.notice=notice; result.rules=rules
  result.average=a.n>0 and a.sum/a.n or nil
  for _,k in ipairs({"best","bestNumber","bestValues","bestTotalFit","bestFit","bestFitNumber","bestFitTotal","bestFitValues"}) do
    result[k]=a[k]
  end
  result.required=0; result.enabled=0; result.rows={}; result.changes={}
  result.logging=cfg.logging_enabled~=false; result.storageError=self.storageError; result.unavailable=self.store==nil
  result.requireMinimums=Rules.requireMinimums(rules,pool)
  local saved=ruleSet(cfg)
  local savedTargets=initialTargets(saved,self.order,pool)
  if signature(saved,savedTargets)~=signature(rules,targets) then
    self.savedCache=self.savedCache or setmetatable({},{__mode="k"})
    result.saved=replay(self.savedCache,list,saved,pool,savedTargets)
    result.saved.rules=saved
  end
  if history and request.sameClass and not pool then
    result.raceComparison=compareRaces(self,groups,keys,group,rules,targets)
  elseif history then
    self.comparisonCache=self.comparisonCache or setmetatable({},{__mode="k"})
    result.comparisons={}
    for _,id in ipairs(keys) do
      local b=groups[id]
      local sample=b==group and summary(a) or replay(self.comparisonCache,b[kind],rules,pool,targets)
      sample.key=id; sample.race=b.race; sample.class=b.class
      result.comparisons[#result.comparisons+1]=sample
    end
  end
  for i,c in ipairs(a.cols) do
    local typical,top,tie=nil,0,false
    for v,n in pairs(c.freq) do
      if n>top then typical=v; top=n; tie=false elseif n==top then tie=true end
    end
    local name=pool and ("#"..i) or self.order[i]
    result.required=result.required+math.max(1,c.target)
    if c.target>0 then result.enabled=result.enabled+1 end
    local row={name=name,prime=not pool and primaries[name] or false,target=c.target,locked=locks[name]==true,
      average=a.n>0 and c.sum/a.n or nil,mode=tie and "Tie" or self.labels[typical],
      high=c.high,first=c.first,hits=c.target>0 and c.hits or nil,gain=c.gain}
    result.rows[i]=row
    if c.gain>0 then result.changes[#result.changes+1]={index=i,name=name,target=c.target-1,matches=a.hits+c.gain} end
  end
  table.sort(result.changes,function(x,y) if x.matches==y.matches then return x.index<y.index end; return x.matches>y.matches end)
  if a.closest then result.closest=copy(a.closest) end
  result.suggestion=suggestion(a,a.admit or a.nearest,rules,targets)
  if pool and a.n>0 and not request.targets and rules.use_min_stats then
    local row=a.firstHold or a.closest
    local plan,remaining=Rules.assignmentPlan(rules,unpackRoll(row,true).pool,self.order)
    result.placement={number=row.number,plan=plan,remaining=remaining}
  end
  return result
end

function Insights.headline(r)
  if r.count==0 then return (r.enabled>0 and ("Minimum "..r.required.."/99   ·   ") or "").."Waiting for complete rolls." end
  if r.enabled==0 then return "No individual targets selected." end
  local gap=r.required-r.best
  return string.format("Minimum %d/99   •   All together %d/%d%s",r.required,r.matches,r.count,
    gap>0 and ("   •   At least "..gap.." points short") or "")
end
function Insights.bestText(r,labels)
  local text=string.format("Best total #%d · %d/99",r.bestNumber,r.best)
  if r.kind=="pool" then return text end
  return text.." · Fit "..(labels[r.bestTotalFit] or "unknown")
end
function Insights.fitText(r,labels)
  if not r.bestFit then return "No confirmed Fit in this sample." end
  return string.format("Best Fit #%d · %s · %d/99   |   Fit known for %d/%d",r.bestFitNumber,
    labels[r.bestFit],r.bestFitTotal,r.fitCount,r.count)
end
-- Each example is one qualifying offer. Never combine individual highs
-- or attach the current build's primes to an older unidentified offer.
function Insights.fitDetails(sample,labels)
  local grades={}
  for grade=#labels,0,-1 do
    local bucket=sample.fitGrades and sample.fitGrades[grade]
    if bucket then
      grades[#grades+1]=string.format("%s %d/%d",labels[grade] or "Unknown",bucket.qualified,bucket.seen)
    end
  end
  local best=sample.bestQualifiedFit
  if not best then return table.concat(grades," · ") end
  local details={"Best qualifying Fit "..labels[best.grade],best.total.."/99"}
  if best.kind=="hard" then details[#details+1]="total override" end
  local primes=primaryStats(best.primes)
  for i,name in ipairs(Rules.order) do
    if primes[name] then details[#details+1]=name.." "..labels[tonumber(best.values:sub(i,i))] end
  end
  return table.concat(grades," · "),table.concat(details," · ")
end
function Insights.stopText(r,labels)
  local stop=r.firstStop
  if not stop then return "No hold in this sample." end
  local fit=stop.fit and (" · Fit "..labels[stop.fit]) or ""
  return (r.firstHold and "First hold" or "Safety stop").." #"..stop.number.." · "..stop.total.."/99"..fit.." · "..stop.reason
end
function Insights.countText(r)
  return string.format("%d/%d qualify · %d normal · %d hard",r.qualified,r.count,r.normal,r.hard)
end
-- Describe the retained sample only. Callers may have stopped at the first
-- success, so even a large count is not an unbiased time-to-next-roll model.
function Insights.frequencyText(r)
  if r.count==0 then return end
  if r.reviews>0 then return "Fit is missing on some offers. Frequency is unavailable." end
  if r.qualified==0 then return "No matches yet. This sample cannot establish a limit." end
  if r.count<100 or r.qualified<5 then return "Too few comparable results for a typical frequency." end
  return string.format("Observed %.1f%% · about 1 in %.1f offers in this sample. Future rolls may differ.",
    100*r.qualified/r.count,r.count/r.qualified)
end
function Insights.blockText(r)
  local parts={}
  if r.rules.target_total and r.enabled>0 and r.belowAfterMinimums>0 then
    parts[#parts+1]=r.belowAfterMinimums.." met minimums but fell below "..r.rules.target_total
  elseif r.rules.target_total and r.blocked.total>0 then
    parts[#parts+1]=r.blocked.total.." below total"
  end
  if r.blocked.fit>0 then parts[#parts+1]=r.blocked.fit.." below Fit" end
  if r.blocked.stats>0 then parts[#parts+1]=r.blocked.stats.." missed required stats" end
  if r.blocked.pool>0 then parts[#parts+1]=r.blocked.pool.." failed pool rules" end
  if #parts>0 then return table.concat(parts," · ") end
end
function Insights.suggestionText(s,labels)
  local parts={}
  for i,c in ipairs(s.changes) do parts[i]=c.name.." to "..labels[c.target] end
  local fit=s.extraFit>0 and string.format(" · %d/%d Good+ Fit among new qualifiers with Fit",s.extraGood,s.extraFit) or ""
  return string.format("#%d · %s → +%d minimum matches, +%d qualify%s",s.number,
    table.concat(parts,", "),s.extra,s.extraQualified,fit)
end
function Insights.lines(r,labels)
  local lines={string.format("ROLL INSIGHTS   %s / %s   %s   %d rolls",r.race or "Race unknown",r.class or "Class unknown",
    r.kind=="pool" and "Sorted pool" or "In place",r.count),Insights.headline(r)}
  if r.count==0 then return lines end
  lines[#lines+1]=string.format("Average %.2f   ",r.average)..Insights.bestText(r,labels)
  if r.kind~="pool" then lines[#lines+1]=Insights.fitText(r,labels) end
  lines[#lines+1]=Insights.countText(r)
  lines[#lines+1]=Insights.stopText(r,labels)
  lines[#lines+1]=Insights.blockText(r)
  if r.suggestion then lines[#lines+1]=Insights.suggestionText(r.suggestion,labels) end
  lines[#lines+1]=string.format("%-6s %-7s %-6s %-7s %-7s %s",r.kind=="pool" and "Slot" or "Stat","Target","Avg","Typical","Best","At target")
  for _,row in ipairs(r.rows) do
    lines[#lines+1]=string.format("%-6s %-7s %-6.2f %-7s %-7s %s",row.name..(row.prime and "*" or ""),
      labels[row.target] or "Off",row.average,row.mode,labels[row.high],row.hits and string.format("%d/%d (%.1f%%)",row.hits,r.count,100*row.hits/r.count) or "--")
  end
  if r.enabled>0 then
    local c=r.closest; local parts={}
    for i,row in ipairs(r.rows) do parts[i]=row.name.." "..c.values:sub(i,i) end
    lines[#lines+1]=string.format("Closest #%d   %d short   %s",c.number,c.short,table.concat(parts,"  "))
    for _,change in ipairs(r.changes) do
      lines[#lines+1]=string.format("Try %s %s   %d/%d together",change.name,labels[change.target],change.matches,r.count)
    end
  end
  return lines
end
return Insights
