-- Stances come only from the personal STATUS / attack-strategy collector.
-- SKILLS reports the change between two readings, not when it happened.
local Storage=require("character_storage")
local M={order={"Defensive","Careful","Normal","Aggressive","Frenzied","Berserk","Unknown"}}
local valid={}
for _,name in ipairs(M.order) do valid[name:lower()]=name end
function M.name(value)
  return type(value)=="string" and valid[value:lower()] or "Unknown"
end
local limit=196608
local fields={"seconds","hits","misses","damage","damagingHits","takenHits","takenMisses",
  "takenDamage","takenAmounts","fumbles","shieldFull","shieldPartial","lowFatigue","retreats"}
local function bucket(scope,name)
  if not scope[name] then
    local r={uses={}}
    for _,key in ipairs(fields) do r[key]=0 end
    scope[name]=r
  end
  return scope[name]
end
local function encode(scope)
  local lines={}
  for _,name in ipairs(M.order) do
    local r=scope[name]
    if r then
      local line={name}
      for _,k in ipairs(fields) do line[#line+1]=r[k] end
      lines[#lines+1]=table.concat(line,"\t")
      local skills={}
      for skill in pairs(r.uses) do skills[#skills+1]=skill end
      table.sort(skills)
      for _,skill in ipairs(skills) do lines[#lines+1]=skill.."\t"..r.uses[skill] end
    end
  end
  local body=table.concat(lines,"\n").."\n"
  return "DGHUD-Stances-1\t"..Storage.checksum(body).."\n"..body
end
local function number(s)
  if #s<=12 and s:match("^%d+$") then return tonumber(s) end
end
local function decode(bytes)
  local body=bytes:match("^DGHUD%-Stances%-1\t%x+\n(.*)$")
  if not body then return end
  local scope,r,count={}
  for line in body:gmatch("([^\n]+)\n") do
    local parts={}
    for s in line:gmatch("[^\t]+") do parts[#parts+1]=s end
    local name=parts[1]
    if #parts==#fields+1 and M.name(name)==name and not scope[name] then
      r,count=bucket(scope,name),0
      for i,k in ipairs(fields) do
        r[k]=number(parts[i+1])
        if not r[k] then return end
      end
    elseif #parts==2 and r and Storage.skill(name) and count<Storage.maxSkills then
      local n=number(parts[2])
      if not n or n==0 or r.uses[name] then return end
      r.uses[name],count=n,count+1
    else return end
  end
  if encode(scope)==bytes then return scope end
end

function M.open(run,store)
  local old=run.stances or {}
  local d={session=old.session or {},interval=old.interval or {},current=old.current or "Unknown",epoch=old.epoch or 0}
  run.stances=d
  if not run.lifetime then return end
  local file=Storage.filename(run.key,"stances-")
  local bytes=store:readData(file,limit)
  local data=bytes==false and {} or bytes and decode(bytes)
  if not data then d.error="Stance history unavailable. Original file preserved.";return end
  d.lifetime,d.file,d.expected=data,file,bytes
end
function M.flush(run,store)
  local d=run.stances
  if not d.dirty or not d.lifetime or not run.lifetime then return true end
  local bytes=encode(d.lifetime)
  if #bytes>limit or not decode(bytes) or store:preference()~=true
      or not store:writeData(d.file,d.expected,bytes,limit) then
    d.error="Could not save stance history. Previous file preserved."
    return nil,d.error
  end
  d.expected,d.dirty,d.error=bytes,nil,nil
  return true
end
function M.event(d,event)
  local a,b,c
  for _,k in ipairs(fields) do
    local n=event[k]
    if n and n>0 then
      if not a then
        a,b=bucket(d.session,d.current),bucket(d.interval,d.current)
        if d.lifetime then c=bucket(d.lifetime,d.current);d.dirty=true end
      end
      a[k],b[k]=a[k]+n,b[k]+n
      if c then c[k]=c[k]+n end
    end
  end
end
function M.use(d,scope,first,name,n)
  if not d[scope] then return end
  -- Even a round trip to the original stance breaks attribution.
  local key=first.epoch==d.epoch and d.current or "Unknown"
  local uses=bucket(d[scope],key).uses
  uses[name]=(uses[name] or 0)+n
  if scope=="lifetime" then d.dirty=true end
end
local function copy(scope)
  if not scope then return end
  local result={}
  for name,r in pairs(scope) do
    local row=bucket(result,name)
    for _,key in ipairs(fields) do row[key]=r[key] end
    for skill,n in pairs(r.uses) do row.uses[skill]=n end
  end
  return result
end
function M.report(d)
  return {current=d.current,session=copy(d.session),interval=copy(d.interval),
    lifetime=copy(d.lifetime),error=d.error}
end
return M
