-- Local character observations only. Store counters and short labels, never
-- raw commands, target arguments, credentials, chat or game output.
local Storage=require("character_storage")
local Hunt=require("hunt")
local Repairs=require("repairs")
local J={}
local LIMIT=384*1024
local columns={
  psi="tries paid cost fail dead",
  match="hits misses damage measured",
  gear="cycles seconds hits fees repairs",
  records="damage heal blocks contacts profit loss hunts paceID paceUses paceSeconds streak current",
  session="casts spentPSI ended seconds kills gross spent unknown uses gains raises healed deaths damaged hp attempts hits blocks contacts damage",
  efficiency="wait recovery waits timed seconds fatigue paired"
}
local limits={psi=256,match=192,gear=128,records=1,session=20,efficiency=1}
local function fresh()
  return {psi={},match={},gear={},records={},session={},efficiency={}}
end
local function valid(label)
  return type(label)=="string" and #label>0 and #label<=160 and not label:find("[%c<>]")
end
local function bucket(rows,key,max)
  if not valid(key) then return end
  if rows[key] then return rows[key] end
  local n=0
  for _ in pairs(rows) do n=n+1 end
  if n>=max then return end
  rows[key]={}
  return rows[key]
end
local function encode(key,data)
  local lines={}
  for k,fields in pairs(columns) do
    for name,row in pairs(data[k]) do
      local parts={k,tostring(name)}
      for f in fields:gmatch("%a+") do parts[#parts+1]=string.format("%.0f",row[f] or 0) end
      lines[#lines+1]=table.concat(parts,"\t").."\n"
    end
  end
  table.sort(lines)
  local body=table.concat(lines)
  return "DGHUD-Journal-1\t"..Storage.checksum(key.."\n"..body).."\n"..body
end
local function decode(key,bytes)
  local data=fresh()
  if bytes==false then return data end
  if type(bytes)~="string" or #bytes>LIMIT then return end
  for line in bytes:gmatch("\n([^\n]+)") do
    local kind,name,nums=line:match("^(%a+)\t([^\t]+)\t([%d\t]+)$")
    if not columns[kind] or not valid(name) then return end
    local row={}
    local read=nums:gmatch("%d+")
    for f in columns[kind]:gmatch("%a+") do
      local n=read()
      if not n or #n>15 then return end
      row[f]=tonumber(n)
    end
    if kind=="session" then
      name=tonumber(name)
      if not name or name%1~=0 or name<1 or name>20 or row.ended>4102444800 then return end
    elseif not bucket(data[kind],name,limits[kind]) then return end
    if (kind=="records" and name~="best") or (kind=="efficiency" and name~="all") then return end
    data[kind][name]=row
  end
  for i=1,20 do if data.session[i] and i>1 and not data.session[i-1] then return end end
  if encode(key,data)==bytes then return data end
end
local function load(store,key)
  if not key or Storage.key(key)~=key or not store.readData then return end
  local file=Storage.filename(key,"journal-")
  local bytes=store:readData(file,LIMIT)
  return decode(key,bytes),file,bytes
end
function J.saved(store,key)
  local data=load(store,key)
  return data and data.session
end
local function inc(row,k,n) row[k]=(row[k] or 0)+(n or 1) end
local function best(row,k,n) row[k]=math.max(row[k] or 0,n or 0) end
local function records(j)
  local scope=j.history or j.session
  return bucket(scope.records,"best",1)
end
function J.start(run,store)
  if run.journal then
    local j=run.journal
    j.cast,j.attack,j.untilRT,j.wait,j.reading=nil,nil,nil,nil,nil
    if not run.lifetime then j.history=nil end
    return
  end
  local j={session=fresh(),interval=fresh(),loot={gold=0,silver=0,loot=0,bagGold=0,bagSilver=0,bags={},byRoom={},roomCount=0},
    summary={},baseline=run.session.seconds}
  local s=run.session
  j.first={kills=s.kills,raises=s.attribute_gains,gains=s.skill_gains,deaths=s.deaths,uses={}}
  -- Lifetime skill deltas already exclude gaps while History is off.
  for name,n in pairs((run.lifetime or s).practice.uses) do j.first.uses[name]=n end
  run.journal=j
  if run.lifetime then
    j.history,j.file,j.bytes=load(store,run.key)
    j.bad=not j.history
    if j.history then
      local r=records(j)
      local stats=run.lifetime.practice
      best(r,"damage",stats.peakDamage)
      best(r,"heal",math.max(stats.handsMax,stats.aidMax))
      if (r.hunts or 0)==0 then
        for _,hunt in ipairs(run.huntHistory and run.huntHistory.entries or {}) do
          J.hunt(run,{gold=0,silver=hunt.silver,sold=hunt.sold,spent=hunt.spent})
        end
      end
    end
  end
end
function J.reset(run)
  local j=run.journal
  if j then j.interval=fresh(); j.cast,j.attack,j.wait,j.reading=nil,nil,nil,nil end
end
local function each(j,kind,key,fn)
  local function update(scope)
    local row=bucket(scope[kind],key,limits[kind])
    if row then fn(row) else j.full=true end
  end
  update(j.session);update(j.interval)
  if j.history then update(j.history);j.dirty=true end
end
function J.time(run,start,finish)
  local j=run.journal
  if not j then return end
  local r=records(j)
  if not run.dead then inc(r,"current",finish-start) end
  best(r,"streak",r.current)
  j.dirty=true
  local elapsed=math.min(finish,j.untilRT or start)-start
  if elapsed>0 then each(j,"efficiency","all",function(a) inc(a,"wait",elapsed) end) end
end
function J.roundtime(run,now,seconds)
  if run and run.journal and now and seconds and seconds>=0 and seconds<=86400 then
    run.journal.untilRT=now+math.floor(seconds)
  end
end
function J.outgoing(run,cmd,t)
  local j=run.journal
  if not j or not t then return end
  local code,rest=cmd:match("^psi%w*%s+([a-z]+)(.*)$")
  if not code or #code>12 or not (cmd:match("^psi%s") or cmd:match("^psionic%s"))
      or (rest~="" and not rest:match("^%s+at%s+%S")) then return end
  local key=code:upper().." · Lv "..(run.lastLevels and run.lastLevels.Psionics or "?").." · "..run.stances.current
  inc(j.summary,"casts")
  each(j,"psi",key,function(r) inc(r,"tries") end)
  -- With overlapping, unacknowledged sends no result can be assigned reliably.
  local ambiguous=j.cast and t>=j.cast.at and t-j.cast.at<=6
  j.cast={key=not ambiguous and key or nil,at=t,left=20,ambiguous=ambiguous}
end
local function psi(j,line,t)
  local a=j.cast
  if not a then return end
  a.left=a.left-1
  if not t or t<a.at or t>a.at+6 or a.left<0 or line==">" then j.cast=nil;return end
  local n=line:match("^you expend (%d+) psi points?%.$")
  local result=n and #n<=6 and "paid" or line=="you fail to focus your concentration properly." and "fail"
    or line=="the dead make poor targets." and "dead"
  if not result then return end
  j.cast=nil
  if not a.ambiguous then
    if n then inc(j.summary,"spentPSI",tonumber(n)) end
    each(j,"psi",a.key,function(r) inc(r,result);if n then inc(r,"cost",tonumber(n)) end end)
  end
end
local function efficiency(j,a)
  if not a.resolved or a.unmeasured then return end
  if a.delay and not a.timed then
    a.timed=true
    each(j,"efficiency","all",function(r) inc(r,"timed",a.damage);inc(r,"seconds",a.delay) end)
  end
  if a.cost and not a.paired then
    a.paired=true
    each(j,"efficiency","all",function(r) inc(r,"paired",a.damage);inc(r,"fatigue",a.cost) end)
  end
end
-- Measure only a shortage followed by an observed gain in fatigue.
-- Ignore long gaps, changed capacity and interrupted waits.
function J.fatigue(run,a,vitals,t)
  local j=run.journal
  if not j then return end
  local n,cap
  if type(vitals)=="table" then n,cap=tonumber(vitals.fatigue),tonumber(vitals.fatigue_max) end
  if t and n and cap and n>=0 and n<=cap and cap>0 then
    local w=j.wait
    if w then
      if t<w.at or t-w.at>90 or cap~=w.cap or n<w.before then j.wait=nil
      elseif n>w.before then
        each(j,"efficiency","all",function(r)
          inc(r,"waits");inc(r,"recovery",math.floor(t-w.at+.5))
        end)
        j.wait=nil
      end
    end
    j.reading={n=n,cap=cap,at=t}
  end
  if not j.attack or j.attack.source~=a then return end
  j.attack.cost=a.sampled
  if j.attack.delay then efficiency(j,j.attack) end
end
local function opponent(name)
  name=(name or ""):gsub("^the ",""):gsub("^an? ",""):gsub("^%d+%a%a ","")
  if name=="practice target" or Hunt.isKnownCreature(name) then return name end
  return "Other"
end
function J.observe(run,line,e,t)
  local j=run.journal
  if not j then return end
  if j.cast then psi(j,line,t) end
  if line:match("^you pick up ") or line:match("^you remove ") or line:match("^you drop ")
    or line:match("^you put ") or line:match("^you give ") then
    Hunt.observeLoot(j.loot,line)
  end
  local v=j.reading
  if e and e.noEnergy and t and v and t>=v.at and t-v.at<=6 and v.n<v.cap then
    if not j.wait or t-j.wait.at>90 then j.wait={before=v.n,at=t,cap=v.cap} end
  end
  local source=run.combat.attack
  if source and source~=j.source and source.at then
    j.source,j.wait=source,nil
    j.attack={source=source,at=source.at,damage=0,
      key=source.name.." · "..run.stances.current.." · "..opponent(source.opponent)}
  end
  local a=j.attack
  if not a then return end
  if not t or t<a.at or t>a.at+6 or source~=a.source or line==">" or not source.at
     or e and (e.aidAttempts or e.handsAttempts or e.takenAmounts) then j.attack=nil;return end
  if e and (e.hits or e.misses or e.damage) then
    each(j,"match",a.key,function(r)
      for _,k in ipairs({"hits","misses","damage"}) do inc(r,k,e[k] or 0) end
      inc(r,"measured",e.damagingHits or 0)
    end)
    a.resolved=true
    a.damage=a.damage+(e.damage or 0)
  end
  local delay=tonumber(line:match("^%[(%d+) sec%. delay%]$"))
  if delay and delay>0 and delay<=300 and not a.delay then
    a.delay=delay
    a.unmeasured=source.measured~=source.hits or source.fumble
    a.cost=source.sampled
    efficiency(j,a)
  end
end
function J.event(run,e)
  local j=run.journal
  if not j then return end
  local r=records(j)
  best(r,"damage",e.peakDamage)
  best(r,"heal",math.max(e.aidMax or 0,e.handsMax or 0))
  local s=j.summary
  inc(s,"contacts",e.shieldHits or 0)
  inc(s,"blocks",(e.shieldFull or 0)+(e.shieldPartial or 0))
  inc(s,"hp",(e.aidTotal or 0)+(e.aidCappedHP or 0)+(e.handsTotal or 0)+(e.handsCappedHP or 0))
  inc(s,"healed",(e.handsSuccess or 0)+(e.aidSuccess or 0))
  inc(s,"damage",e.damage or 0)
  inc(s,"hits",e.hits or 0)
  inc(s,"attempts",(e.hits or 0)+(e.misses or 0)+(e.fumbles or 0))
  j.dirty=true
end
function J.money(run,kind,gold,silver)
  local j=run and run.journal
  if not j or not (kind=="buy" or kind=="sell" or kind=="renew" or kind=="repair") then return end
  if not gold and not silver then inc(j.summary,"unknown");return end
  inc(j.summary,kind=="sell" and "gross" or "spent",(gold or 0)*100+(silver or 0))
end
function J.repair(run,order)
  if not run or not run.journal or not order or not order.fee then return end
  J.money(run,"repair",0,order.fee)
  local _,_,base=Repairs.condition(order.name)
  local name=base or order.name:lower():gsub("^an? ",""):gsub("^pair of ","")
  each(run.journal,"gear",name,function(r) inc(r,"repairs");inc(r,"fees",order.fee) end)
end
function J.gear(run)
  local j=run.journal
  if not j then return end
  local seen={}
  for slot,g in pairs(run.gear or {}) do
    local prior=j.worn and j.worn[slot]
    local hits=run.session.practice.takenHits
    if prior and prior.name==g.name and g.at>=prior.at and g.at-prior.at<=300 then
      if (prior.condition=="intact" and g.condition~="intact") or (prior.condition=="damaged" and g.condition=="broken") then
        inc(j.summary,"damaged")
        if prior.condition=="intact" and hits>prior.first and g.at>prior.start then
          each(j,"gear",g.name,function(r)
            inc(r,"cycles");inc(r,"seconds",g.at-prior.start);inc(r,"hits",hits-prior.first)
          end)
        end
      elseif g.condition==prior.condition then
        g.first,g.start=prior.first,prior.start
      end
    end
    seen[slot]={name=g.name,at=g.at,condition=g.condition,first=g.first or hits,start=g.start or g.at}
  end
  j.worn=seen
end

function J.hunt(run,hunt)
  local j=run.journal
  local r=records(j)
  local net=hunt.gold*100+hunt.silver+hunt.sold-hunt.spent
  if (r.hunts or 0)==0 or net>(r.profit or 0)-(r.loss or 0) then
    r.profit,r.loss=math.max(0,net),math.max(0,-net)
  end
  inc(r,"hunts")
  j.dirty=true
end
function J.clearHunts(run)
  local r=records(run.journal)
  r.profit,r.loss,r.hunts=0,0,0
  run.journal.dirty=true
end
function J.death(run)
  run.journal.wait,run.journal.reading=nil,nil
  records(run.journal).current=0
  run.journal.dirty=true
end
local SkillSort=require("skill_sort")
local function summary(run,r)
  local j,s=run.journal,run.session
  local b=j.first
  local row={}
  for k,v in pairs(j.summary) do row[k]=v end
  row.seconds=s.seconds-j.baseline
  row.kills,row.deaths=s.kills-b.kills,s.deaths-b.deaths
  row.gross=(row.gross or 0)+j.loot.gold*100+j.loot.silver
  row.uses,row.gains,row.raises=0,s.skill_gains-b.gains,s.attribute_gains-b.raises
  for name,n in pairs((run.lifetime or s).practice.uses) do
    local used=math.max(0,n-(b.uses[name] or 0))
    row.uses=row.uses+used
    local id=SkillSort.skillId(name)
    if id and used>=5 and row.seconds>=60 and ((r.paceSeconds or 0)==0
        or used*r.paceSeconds>(r.paceUses or 0)*row.seconds) then
      r.paceUses,r.paceSeconds,r.paceID=used,row.seconds,id
    end
  end
  local blocks,contacts=row.blocks or 0,row.contacts or 0
  if contacts>=25 and ((r.contacts or 0)==0 or blocks*r.contacts>(r.blocks or 0)*contacts) then
    r.blocks,r.contacts=blocks,contacts
  end
  return row
end
function J.stop(run,at)
  local j=run.journal
  if not j or not j.history or j.ended or not at then return end
  local row=summary(run,records(j))
  if row.seconds==0 and row.uses+row.gross+row.kills+row.gains+row.raises+row.deaths==0 and not next(j.summary) then return end
  row.ended=at
  table.insert(j.history.session,1,row)
  j.history.session[21]=nil
  j.dirty,j.ended=true,true
end
function J.flush(run,store)
  local j=run.journal
  if not j or not j.dirty or not j.history or not run.lifetime then return true end
  local bytes=encode(run.key,j.history)
  if #bytes>LIMIT or not decode(run.key,bytes) or store:preference()~=true
      or (bytes~=j.bytes and not store:writeData(j.file,j.bytes,bytes,LIMIT)) then
    j.error="Session journal could not be saved. Previous file preserved."
    return nil,j.error
  end
  j.dirty,j.bytes,j.error=false,bytes,nil
  return true
end
function J.report(run)
  local j=run.journal
  if not j then return end
  local r={}
  for k,v in pairs(records(j)) do r[k]=v end
  return {best=r,summary=summary(run,r),session=j.session,interval=j.interval,lifetime=j.history,worn=j.worn,
    error=j.error or j.bad and "Journal unavailable. Original file preserved." or j.full and "Journal breakdown limit reached."}
end
return J
