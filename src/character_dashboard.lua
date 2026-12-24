-- Two adjacent seven-day windows on the player's local calendar. Keep only
-- per-day totals and the best day for each metric. No clock or event log.
local Dashboard={}
local fields={"seconds","kills","hits","misses","damage","healing","uses"}
local function blank()
  local out={}
  for _,field in ipairs(fields) do out[field]=0 end
  return out
end

local function day(t)
  local d=os.date("*t",t)
  local y=d.year-1
  return y*365+math.floor(y/4)-math.floor(y/100)+math.floor(y/400)+d.yday
end

local function bucket(data,key)
  data.days=data.days or {}
  data.records=data.records or blank()
  if data.days[key] then return data.days[key] end
  local latest=data.latestDay or key
  if key<latest-13 then return end
  data.latestDay=math.max(latest,key)
  for id in pairs(data.days) do
    if id<data.latestDay-13 then data.days[id]=nil end
  end
  data.days[key]=blank()
  return data.days[key]
end

local function add(data,key,field,n)
  if not n or n<=0 then return end
  local row=bucket(data,key)
  if not row then return end
  row[field]=row[field]+n
  data.records[field]=math.max(data.records[field],row[field])
end

function Dashboard.elapsed(data,start,stop)
  if not data or stop<=start then return end
  -- Midnight itself belongs to the next interval. Local calendar dates
  -- keep the split exact through 23- and 25-hour days.
  for _=1,14 do
    local d=os.date("*t",stop-1)
    local midnight=os.time({year=d.year,month=d.month,day=d.day,hour=0,min=0,sec=0})
    add(data,day(stop-1),"seconds",stop-math.max(midnight,start))
    if start>=midnight then return end
    stop=midnight
  end
end

local function healing(p)
  return (p.aidTotal or 0)+(p.handsTotal or 0)+(p.aidCappedHP or 0)+(p.handsCappedHP or 0)+(p.healingDone or 0)
end
function Dashboard.event(data,t,event)
  if not data or not t then return end
  local key=day(t)
  for _,field in ipairs({"hits","misses","damage","uses","kills"}) do add(data,key,field,event[field]) end
  add(data,key,"healing",healing(event))
end
local function totals(data)
  if not data then return end
  local p=data.practice
  local row={seconds=data.seconds,kills=data.kills,hits=p.hits,misses=p.misses,damage=p.damage,
    healing=healing(p),uses=0}
  for _,n in pairs(p.uses) do row.uses=row.uses+n end
  return row
end
local function sum(days,key,count)
  local row=blank()
  for i=0,count-1 do
    local d=days[key-i]
    if d then for _,k in ipairs(fields) do row[k]=row[k]+d[k] end end
  end
  return row
end
function Dashboard.snapshot(run,t)
  if not run then return end
  local out={session=totals(run.session),lifetime=totals(run.lifetime)}
  if not run.lifetime or not t then return out end
  local key,days=day(t),run.lifetime.days or {}
  out.today=sum(days,key,1)
  out.yesterday=sum(days,key-1,1)
  out.week=sum(days,key,7)
  out.priorWeek=sum(days,key-7,7)
  out.records=blank()
  for k,v in pairs(run.lifetime.records or {}) do out.records[k]=v end
  return out
end

-- The caller validates the entire record by re-encoding and comparing bytes.
function Dashboard.encode(data,rows,valid)
  local keys={0}
  for k in pairs(data.days or {}) do
    if not valid(k,20000000) or k==0 or #keys>=15 then return false end
    keys[#keys+1]=k
  end
  table.sort(keys)
  if #keys>1 and keys[#keys]-keys[2]>=14 then return false end
  local records=data.records or blank()
  for _,k in ipairs(keys) do
    local vals={"d",k}
    local row=k==0 and records or data.days[k]
    for _,field in ipairs(fields) do
      local n=row[field]
      if not valid(n,999999999999) or n>records[field] then return false end
      vals[#vals+1]=string.format("%.0f",n)
    end
    rows[#rows+1]=table.concat(vals,"\t")
  end
  return true
end
function Dashboard.decode(t,line)
  local key=line:match("^d\t(%d+)\t")
  if not key then return false end
  local id=tonumber(key)
  if id>20000000 or (id~=0 and not t.records) then return false end
  local row=id==0 and blank() or bucket(t,id)
  if not row then return false end
  if id==0 then t.records=row end
  local i=0
  for n in line:sub(4+#key):gmatch("%d+") do
    i=i+1
    if not fields[i] then return false end
    row[fields[i]]=tonumber(n)
  end
  return i==#fields
end
return Dashboard
