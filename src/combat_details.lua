-- Session and practice observations. Targets, command text and unidentified
-- spell names never leave the line handler.
local M={}
local function empty()
  return {armor={},locations={},casts={},natural=0,equipment=0,layers=0}
end
function M.reset(run)
  run.details=run.details or {session=empty()}
  local d=run.details
  d.interval,d.layer,d.cast=empty(),nil,nil
end
local function bucket(tableOfRows,name)
  local r=tableOfRows[name]
  if r then return r end
  local n=0
  for _ in pairs(tableOfRows) do n=n+1 end
  if n>=48 then name="Other" end
  r=tableOfRows[name] or {count=0,total=0}
  tableOfRows[name]=r
  return r
end

-- Resolve only an unambiguous prepared spell number, exact name or alias.
function M.outgoing(run,command,spells,t)
  local arg=command:match("^invoke%s+([%w_%-]+)") or command:match("^invok?%s+([%w_%-]+)")
  if not arg or not t then return end
  local name
  for _,item in ipairs(spells or {}) do
    if type(item.name)=="string" and #item.name<=64 and item.name:match("^[%w '%-]+$")
      and (item.number and tostring(item.number)==arg or type(item.alias)=="string" and item.alias:lower()==arg or item.name:lower()==arg) then
      if name then name=nil;break end
      name=item.name:lower()
    end
  end
  local d=run.details
  local ambiguous=d.cast and t>=d.cast.at and t-d.cast.at<=5
  d.cast={name=not ambiguous and name or nil,at=t,left=12}
end
local function mark(scope,name,n)
  local r=bucket(scope,name)
  r.count,r.total=r.count+1,r.total+n
end
function M.observe(run,line,e,t)
  local d=run.details
  if d.cast then
    local a=d.cast
    a.left=a.left-1
    if not t or t<a.at or t-a.at>5 or a.left<0 or line==">" or line:match("^%[%d+ sec%. delay%]$")
      or line:match("^you fail") or line:match("^you cannot") or line:match("^you don't") then d.cast=nil end
  end
  local fp=line:match("^weaving those runes cost you (%d+) fps?%.$")
  if fp and #fp<=6 then
    local label=d.cast and d.cast.name or "Unmatched"
    for _,scope in ipairs({d.session,d.interval}) do mark(scope.casts,label,tonumber(fp)) end
    d.cast=nil
  end
  local a=d.layer
  d.layer=nil
  local armor=e and (e.absorbedFull or e.absorbedPartial) and line:match("^your ([%w '%-]+) absorbs ")
  if armor then
    a=a or {}
    local natural=armor=="natural protection"
    a[natural and "natural" or "equipment"]=true
    if not natural then a.armor=armor end
    for _,scope in ipairs({d.session,d.interval}) do
      local k=natural and "natural" or "equipment"
      scope[k]=scope[k]+1
    end
    d.layer=a
  elseif e and e.takenAmounts==1 and e.takenDamage then
    local g=run.gear and run.gear["body armor"]
    local name=a and a.armor or (g and ((g.condition=="intact" and "" or g.condition.." ")..g.name)) or "Unknown"
    for _,scope in ipairs({d.session,d.interval}) do
      if a and a.equipment and a.natural then scope.layers=scope.layers+1 end
      mark(scope.armor,name,e.takenDamage)
      for part,n in pairs(e.locations or {}) do mark(scope.locations,part,n) end
    end
  end
end
function M.line(raw)
  if type(raw)~="string" or #raw>512 then return "" end
  return (raw:gsub("\27%[[0-9;]*m",""):gsub("\7",""):gsub("%s+"," "):lower()
    :gsub("^ ",""):gsub(" $",""):gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *","")
    :gsub("^> +",""):gsub("^>(%a)","%1"))
end
return M
