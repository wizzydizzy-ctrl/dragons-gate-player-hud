-- Bind each result to the personal SKILLS reading at the start of the action.
-- Only numeric counters and known creature types enter this character ledger.
local Storage=require("character_storage")
local Hunt=require("hunt")
local M={}
local Stances=require("stance_insights")
local limit=524288
local skills={aid="First Aid",hands="Channeling",turn="Turn Undead",disarm="Disarming"}
local fields={"attempts","success","fails","dust","frozen","fear","timed","seconds","full","measured","hp","paired","pairedHP","pairedSeconds"}
local disarmFields={"attempts","success","fails","unarmed"}
local function row()
  local r={unarmed=0}
  for _,k in ipairs(fields) do r[k]=0 end
  return r
end
local shieldFields={"hits","full","partial"}
local function empty() return {aid={},hands={},turn={},targets={},byStance={},shield={},disarm={},opponents={}} end
local function record(data,kind,key)
  data[kind]=data[kind] or {} -- live handoff from an older release
  if not data[kind][key] then data[kind][key]=row() end
  return data[kind][key]
end
local function schema(kind,key)
  if kind=="shield" then return shieldFields end
  if kind=="disarm" or kind=="opponents" or kind=="byStance" and key and key:find(" disarm ",1,true) then return disarmFields end
  return fields
end
local function encode(data)
  local lines={}
  for kind,rows in pairs(data) do
    for key,r in pairs(rows) do
      local line={kind,key}
      for _,k in ipairs(schema(kind,key)) do line[#line+1]=r[k] end
      lines[#lines+1]=table.concat(line,"\t")
    end
  end
  table.sort(lines)
  local body=table.concat(lines,"\n").."\n"
  return "DGHUD-Levels-1\t"..Storage.checksum(body).."\n"..body
end
local function decode(bytes)
  local body=bytes:match("^DGHUD%-Levels%-1\t%x+\n(.*)$")
  if not body then return end
  local data=empty()
  for line in body:gmatch("([^\n]+)\n") do
    local a={}
    for f in line:gmatch("[^\t]+") do a[#a+1]=f end
    local kind,key=a[1],a[2]
    local columns=schema(kind,key)
    if #a~=#columns+2 then return end
    if kind=="shield" then
      local stance,level=key:match("^(%a+) ([%d?]+)$")
      if not stance or Stances.name(stance)~=stance or (level~="?" and
          (#level>9 or tostring(tonumber(level))~=level)) then return end
    elseif kind=="byStance" then
      local stance,skill,level=key:match("^(%a+) (%a+) (%d+)$")
      if not stance or stance=="Unknown" or Stances.name(stance)~=stance or not skills[skill]
          or #level>9 or tostring(tonumber(level))~=level then return end
    elseif kind=="targets" or kind=="opponents" then
      if key~="other" and not Hunt.isKnownCreature(key) then return end
    elseif not skills[kind] or #key>9 or not key:match("^%d+$") then return
    else key=tonumber(key) end
    if data[kind][key] then return end
    local r={}
    data[kind][key]=r
    for i,k in ipairs(columns) do
      local v=a[i+2]
      if #v>12 or not v:match("^%d+$") then return end
      r[k]=tonumber(v)
    end
    if kind=="shield" then
      if r.hits==0 or r.full+r.partial>r.hits then return end
    elseif columns==disarmFields then
      if r.success+r.fails+r.unarmed>r.attempts then return end
    elseif r.success+r.fails>r.attempts or r.measured>r.success or r.paired>r.measured
      or r.timed>r.attempts or r.pairedSeconds>r.seconds or r.pairedHP>r.hp then return end
  end
  if encode(data)==bytes then return data end
end

function M.open(run,store)
  local d=run.levelStats or {session=empty(),interval=empty()}
  run.levelStats=d
  d.pending,d.heal,d.wait,d.disarms=nil,nil,nil,nil
  d.history,d.error,d.file,d.expected,d.dirty=nil,nil,nil,nil,nil
  if not run.lifetime then return end
  local path=Storage.filename(run.key,"levels-")
  local bytes=store:readData(path,limit)
  local data=bytes==false and empty() or bytes and decode(bytes)
  if not data then d.error="Level history unavailable. Original file preserved.";return end
  d.history,d.file,d.expected=data,path,bytes
end
function M.flush(run,store)
  local d=run.levelStats
  if not d or not d.dirty or not d.history or not run.lifetime then return true end
  local bytes=encode(d.history)
  if #bytes>limit or not decode(bytes) or store:preference()~=true
      or not store:writeData(d.file,d.expected,bytes,limit) then
    d.error="Could not save level history. Previous file preserved."
    return nil,d.error
  end
  d.expected,d.dirty,d.error=bytes,nil,nil
  return true
end
function M.reset(run)
  local d=run.levelStats
  d.interval,d.pending,d.heal,d.wait,d.disarms=empty(),nil,nil,nil,nil
end
function M.move(run)
  local d=run.levelStats
  d.pending,d.wait,d.disarms=nil,nil,nil
end

local function start(run,kind,t,target)
  local d=run.levelStats
  local level=run.lastLevels and run.lastLevels[skills[kind]]
  local actor=target and target:gsub("^%d+%a%a ","")
  if actor and not Hunt.isKnownCreature(actor) then actor="other" end
  local a={kind=kind,t=t,rows={},target=target,left=14}
  local function collect(scope)
    a.rows[#a.rows+1]=record(scope,kind,level or -1)
    -- Record the stance at the attempt. A later delay or HP sample may
    -- arrive after a stance change and still belongs to the same action.
    if level and run.stances.current~="Unknown" then
      scope.byStance=scope.byStance or {}
      a.rows[#a.rows+1]=record(scope,"byStance",run.stances.current.." "..kind.." "..level)
    end
    if actor then a.rows[#a.rows+1]=record(scope,"targets",actor) end
  end
  collect(d.session);collect(d.interval)
  if level and d.history then collect(d.history);a.ledger=d end
  if kind~="disarm" then d.wait=a end
  for _,r in ipairs(a.rows) do r.attempts=r.attempts+1 end
  if a.ledger then d.dirty=true end
  return a
end
local function add(a,key,n)
  for _,r in ipairs(a.rows) do r[key]=r[key]+(n or 1) end
  if a.ledger then a.ledger.dirty=true end
end
-- Store only counts. A player name or command argument never becomes an
-- opponent key. A queued attempt keeps its original level and stance.
function M.outgoing(run,text,t)
  if not t or not text:match("^disarm%s+[%w '%-]+$") then return end
  local d=run.levelStats
  local queue=d.disarms or {}
  d.disarms=queue
  if #queue>=16 then table.remove(queue,1) end
  local a=start(run,"disarm",t)
  queue[#queue+1]=a
end

local function disarm(run,s,t)
  local d=run.levelStats
  local queue=d.disarms
  while queue and queue[1] and (not t or t<queue[1].t or t-queue[1].t>10) do table.remove(queue,1) end
  local name=s:match("^you successfully disarm the ([%w '%-]+) and its [%w '%-]+ falls to the ground!$")
  local key="success"
  if not name then
    name=s:match("^you fail to disarm the ([%w '%-]+)!$")
    key="fails"
  end
  local a=queue and queue[1]
  if not name then
    if not a or s~="but the target is not armed!" then return end
    key="unarmed"
  end
  if a then table.remove(queue,1)
  else
    -- An explicit personal outcome is enough even without a command echo.
    a=start(run,"disarm",t)
  end
  add(a,key)
  if not name then return end
  name=name:gsub("^%d+%a%a ","")
  if not Hunt.isKnownCreature(name) then name="other" end
  for _,scope in ipairs({d.session,d.interval,a.ledger and d.history}) do
    local r=record(scope,"opponents",name)
    r.attempts=r.attempts+1
    r[key]=r[key]+1
  end
end

local function pair(a)
  if a.delay and a.gain and not a.paired then
    a.paired=true
    add(a,"paired");add(a,"pairedHP",a.gain);add(a,"pairedSeconds",a.delay)
  end
end
function M.gain(run,event)
  local a=run.levelStats.heal
  if not a or not a.success or a.gain then return end
  local gain=event[a.kind.."Total"] or event[a.kind.."CappedHP"]
  if not gain then return end
  a.gain=gain
  add(a,"measured");add(a,"hp",gain);pair(a)
end
local effects={
  ["writhes in great agony and is turned to dust!"]="dust",
  ["is suddenly immobilized!"]="frozen",
  ["suddenly takes on a very wild-eyed look!"]="fear",
  ["seems unaffected by the attempt to turn it!"]="fails",
  ["ignores the attempt to turn it!"]="fails",
  ["is seemingly unimpressed by the attempt to turn it!"]="fails",
  ["smiles wickedly after the attempt to turn it!"]="fails",
}
local function live(a,t)
  if not a or not a.t or not t or t<a.t or t-a.t>6 then return false end
  a.left=a.left-1
  return a.left>=0
end
-- Each incoming result contributes to just one cell. Unknown observations
-- stay separate even after the next STATUS or SKILLS reading arrives.
local function shieldHit(run,d,event)
  local level=run.lastLevels and run.lastLevels["Shield Use"]
  local key=run.stances.current.." "..(level or "?")
  for _,scope in ipairs({d.session,d.interval,d.history}) do
    scope.shield=scope.shield or {} -- pre-upgrade session
    local r=scope.shield[key] or {hits=0,full=0,partial=0}
    scope.shield[key]=r
    r.hits=r.hits+event.shieldHits
    r.full=r.full+(event.shieldFull or 0)
    r.partial=r.partial+(event.shieldPartial or 0)
  end
  if d.history then d.dirty=true end
end

function M.observe(run,s,event,t)
  local d=run.levelStats
  if event and event.shieldHits then shieldHit(run,d,event) end
  if s:find("disarm",1,true) or s=="but the target is not armed!" then
    disarm(run,s,t)
  elseif d.disarms and (s=="you need only to search or strip the dead."
      or s=="you try, but find you don't have enough energy to do that!") then
    -- Keep the attempt unresolved. Do not bind the next result to it.
    table.remove(d.disarms,1)
  end
  local kind=event and (event.aidAttempts and "aid" or event.handsAttempts and "hands")
  local target=s:match("^you call out the name of your deity and point to the ([a-z%d '%-]+)!$")
  if target then
    d.pending=start(run,"turn",t,target)
    return
  end
  if kind then
    d.pending=nil
    d.heal=start(run,kind,t)
    if run.estimate.notes[kind]=="Full HP" then add(d.heal,"full") end
  end
  local h=d.heal
  if event and h and not h.resolved then
    if event[h.kind.."Success"] then
      h.resolved,h.success=true,true;add(h,"success")
    elseif event[h.kind.."Failures"] then h.resolved=true;add(h,"fails") end
  end
  local delay=s:match("^%[(%d+) sec%. delay%]$")
  local w=d.wait
  if w then
    if not live(w,t) or s==">" then d.wait=nil
    elseif delay then
      d.wait=nil
      local n=tonumber(delay)
      if n>0 and n<=300 and not w.awaitingDrop and (w.kind=="turn" or w.resolved) then
        w.delay=n;add(w,"timed");add(w,"seconds",n);pair(w)
      end
    elseif w.kind=="turn" and w.resolved and s~="" and s~="you feel more tired." then
      -- A local trigger may echo once between the dust and dropped loot.
      if w.dust and s=="with a crash, everything it was carrying falls to the ground before you." then
        w.awaitingDrop=nil
      elseif w.dust and not w.echo and s:match("^[a-z]+$") then
        w.echo,w.awaitingDrop=true,true
      else d.wait=nil end
    elseif w.kind~="turn" and w.resolved and not kind and s~=""
        and s~="you now feel prepared to train further in first aid."
        and not (event and (event.aidFailures or event.aidSuccess or event.handsSuccess or event.handsFailures
          or event.aidWounds or event.handsWounds)) then
      d.wait=nil
    end
  end
  local a=d.pending
  if not a then return end
  -- The echo, delay and prompt can precede an immobilization or fear result.
  if (w~=a and not live(a,t)) or not t or not a.t or t<a.t or t-a.t>6 or a.left<0 then d.pending=nil;return end
  local prefix="the "..a.target.." "
  local result=s:sub(1,#prefix)==prefix and effects[s:sub(#prefix+1)]
  if result then
    if result~="fails" then add(a,"success") end
    a.resolved,a.dust=true,result=="dust"
    add(a,result);d.pending=nil
  elseif s~="" and s~=">" and not delay and s~="you feel more tired."
      and s~="you now feel prepared to train further in turn undead."
      and not s:match("^%*%* current hit points: %d+ out of %d+$")
      and not s:match("^%*%* current fatigue: %d+ out of %d+$") then
    if d.wait==a then d.wait=nil end
    d.pending=nil
  end
end
local function clone(v)
  if type(v)~="table" then return v end
  local r={}
  for k,n in pairs(v) do r[k]=clone(n) end
  return r
end
function M.report(run)
  local d=run.levelStats
  local levels={}
  for k,name in pairs(skills) do levels[k]=run.lastLevels and run.lastLevels[name] end
  levels.shield=run.lastLevels and run.lastLevels["Shield Use"]
  return {levels=levels,session=clone(d.session),interval=clone(d.interval),
    lifetime=clone(d.history),error=d.error}
end
return M
