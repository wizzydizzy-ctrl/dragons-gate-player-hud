-- Read-only replay of complete, prompt-confirmed rolls. Keep this independent
-- of the live qualification, timers and send paths.
local Insights={}; Insights.__index=Insights
local History=require("roll_history")
local cap=10000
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
  list[#list+1]={values=r.values,number=number or (#list+1)}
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
  self.session=nil; self.latest=nil; self.cache=nil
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
    self.history={}; self.length=0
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
  local r={kind=roll.pool and "pool" or "stats",race=context.race,class=context.class,
    primes=context.primes or "",values=table.concat(values)}
  if not self.session or key(r)~=key(self.session) then self.session=bucket(r) end
  self.latest=r.kind
  local b=self.session
  if r.primes~="" then b.primes=r.primes end
  local list=b[r.kind]
  if #list>=cap then
    -- Trim in batches to avoid shifting 10,000 rows on every update.
    list={}; for i=501,cap do list[#list+1]=b[r.kind][i] end; b[r.kind]=list
  end
  list[#list+1]={values=r.values,number=number}
  if logging and r.race and r.class and self.store then
    local ok,saved=pcall(self.store.append,self.store,r)
    if not ok or not saved then self.storageError=true; return end
    if self.history then
      if self.length>=cap then self.history=nil
      else remember(self.history,r); self.length=self.length+1 end
    end
  end
end

local function addRoll(a,row)
  local total,short,misses,missing=0,0,0,nil
  for i,c in ipairs(a.cols) do
    local v=row.values:byte(i)-48
    total=total+v; c.sum=c.sum+v; c.freq[v]=(c.freq[v] or 0)+1
    if v>c.high then c.high=v; c.first=row.number end
    if v>=c.target then c.hits=c.hits+1
    else short=short+c.target-v; misses=misses+1; missing=i end
  end
  a.n=a.n+1; a.sum=a.sum+total
  if total>a.best then a.best=total; a.bestNumber=row.number; a.bestValues=row.values end
  if short==0 then a.hits=a.hits+1 end
  if short==1 then
    -- For sorted pools lowering one slot must still leave a sorted list.
    -- If adjacent targets tie, only the last one can be the sole miss.
    local c=a.cols[missing]; c.gain=c.gain+1
  end
  if not a.closest or short<a.closest.short or (short==a.closest.short and total>a.closest.total) then
    a.closest={short=short,total=total,number=row.number,values=row.values,misses=misses}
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
local function preset(list,names,primes,style)
  local rate=rates[style]
  if not rate then return nil,"Unknown preview." end
  if #list<100 then return nil,"Presets need at least 100 rolls for this build." end
  local eligible={}
  for i,name in ipairs(names) do if style~="class" or primes[name] then eligible[#eligible+1]=i end end
  if #eligible==0 then return nil,"Waiting for the game's class primes." end
  local need=math.ceil(rate*#list)
  local targets,subset={},list
  for i=1,#names do targets[i]=0 end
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
  local goals,notice
  if request.preset then
    if pool then notice="Presets use assigned stats. Pools are unassigned."
    else goals,notice=preset(list,self.order,primaries,request.preset) end
  end
  goals=goals or request.targets or initialTargets(cfg,self.order,pool)
  local targets={}
  for i=1,#self.order do
    local n=tonumber(goals[i]); targets[i]=self.labels[n] and n or 0
  end
  if pool then table.sort(targets,function(a,b) return a>b end) end
  local fingerprint=table.concat(targets)
  local a=self.cache
  if not a or a.list~=list or a.fingerprint~=fingerprint then
    a={list=list,fingerprint=fingerprint,n=0,sum=0,best=0,hits=0,cols={}}
    for i,v in ipairs(targets) do a.cols[i]={target=v,sum=0,high=0,freq={},hits=0,gain=0} end
    self.cache=a
  end
  for i=a.n+1,#list do addRoll(a,list[i]) end
  local result={kind=kind,history=history,key=key(group),index=index,groups=#keys,
    race=group.race,class=group.class,primes=group.primes,count=a.n,targets=targets,notice=notice,
    best=a.best,bestNumber=a.bestNumber,bestValues=a.bestValues,average=a.n>0 and a.sum/a.n or nil,
    matches=a.hits,required=0,enabled=0,rows={},changes={},logging=cfg.logging_enabled~=false,
    storageError=self.storageError,unavailable=self.store==nil}
  for i,c in ipairs(a.cols) do
    local typical,top,tie=nil,0,false
    for v,n in pairs(c.freq) do
      if n>top then typical=v; top=n; tie=false elseif n==top then tie=true end
    end
    local name=pool and ("#"..i) or self.order[i]
    result.required=result.required+math.max(1,c.target)
    if c.target>0 then result.enabled=result.enabled+1 end
    local row={name=name,prime=not pool and primaries[name] or false,target=c.target,
      average=a.n>0 and c.sum/a.n or nil,mode=tie and "Tie" or self.labels[typical],
      high=c.high,first=c.first,hits=c.target>0 and c.hits or nil,gain=c.gain}
    result.rows[i]=row
    if c.gain>0 then result.changes[#result.changes+1]={index=i,name=name,target=c.target-1,matches=a.hits+c.gain} end
  end
  table.sort(result.changes,function(x,y) if x.matches==y.matches then return x.index<y.index end; return x.matches>y.matches end)
  if a.closest then
    local r=a.closest
    result.closest={number=r.number,total=r.total,short=r.short,values=r.values,misses=r.misses}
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
function Insights.lines(r,labels)
  local lines={string.format("ROLL INSIGHTS   %s / %s   %s   %d rolls",r.race or "Race unknown",r.class or "Class unknown",
    r.kind=="pool" and "Sorted pool" or "In place",r.count),Insights.headline(r)}
  if r.count==0 then return lines end
  lines[#lines+1]=string.format("Average %.2f   Best %d/99   Minimums only, independent of other stop rules.",r.average,r.best)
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
