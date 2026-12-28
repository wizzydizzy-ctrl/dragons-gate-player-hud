-- One profile roster, keyed like Character Insights. Only character names,
-- race and class are kept. Never store the source line or a GMCP table.
local Storage=require("character_storage")
local Roster={}
Roster.__index=Roster
local file,limit="character-roster.tsv",65536
local function encode(all)
  local rows={}
  for _,r in pairs(all) do
    rows[#rows+1]=table.concat({r.display,r.race or "-",r.class or "-"},"\t").."\n"
  end
  table.sort(rows)
  local body=table.concat(rows)
  return "DGHUD-Roster-1\t"..Storage.checksum(body).."\n"..body
end
local function field(s)
  return Storage.key(s) and s or nil
end
local function merge(all,name,race,class)
  if not field(name) then return end
  local key=Storage.key(name:match("^%S+"))
  if not key then return end
  local row=all[key] or {}
  local display,oldRace,oldClass=row.display,row.race,row.class
  if not row.display or name:find(" ",1,true) then row.display=name end
  row.race=field(race) or row.race
  row.class=field(class) or row.class
  all[key]=row
  return display~=row.display or oldRace~=row.race or oldClass~=row.class
end
local function read(bytes)
  local all={}
  if bytes==false then return all end
  if type(bytes)~="string" or #bytes>limit then return end
  for name,race,class in bytes:gmatch("\n([^\t\n]+)\t([^\t\n]+)\t([^\t\n]+)") do
    merge(all,name,race,class)
  end
  if bytes==encode(all) then return all end
end
function Roster.new(store)
  local bytes=store:readData(file,limit)
  local rows=read(bytes)
  return setmetatable({store=store,rows=rows or {},expected=rows and bytes,unsaved=not rows,retryRead=bytes==nil},Roster)
end
function Roster:save()
  self.cache=nil
  local bytes=encode(self.rows)
  if bytes==self.expected then self.unsaved=false;return end
  if self.expected~=nil and self.store:writeData(file,self.expected,bytes,limit) then
    self.expected,self.unsaved=bytes,false
  else self.unsaved=true end
end
function Roster:retry()
  if not self.unsaved then return end
  if self.retryRead then
    local bytes=self.store:readData(file,limit)
    local saved=read(bytes)
    if not saved then return end
    for _,row in pairs(self.rows) do merge(saved,row.display,row.race,row.class) end
    self.rows,self.expected,self.retryRead=saved,bytes,false
    self.cache,self.indexed=nil,nil
    if not next(saved) then self.unsaved=false;return true end
  end
  if self.expected~=nil then self:save();return not self.unsaved end
end

function Roster:entered(first,status)
  if not field(first) then return end
  self.list=nil
  local changed
  if type(status)=="table" and Storage.key(status.name)==Storage.key(first) then
    local name=field(status.surname) and (first.." "..status.surname) or first
    changed=merge(self.rows,field(name) or first,status.race,status.class)
  else changed=merge(self.rows,first) end
  if changed then self:save() end
end

-- The account may change between visits to the character selection menu.
-- Merge complete numbered lists, without assigning accounts to characters.
function Roster:menu(raw)
  if type(raw)~="string" or #raw>256 then self.list=nil; return end
  if not self.list and not raw:find("You have the following characters:",1,true) then return end
  local line=raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%s*(.-)%s*$")
  if line=="You have the following characters:" then self.list={}; return end
  local list=self.list
  self.list=nil
  if not list then return end
  if line=="" and #list==0 then self.list=list; return end
  if line=="" or line:match("^Which one do you want to select *%?") then
    if #list>0 then
      for _,name in ipairs(list) do merge(self.rows,name) end
      self:save()
    end
    return
  end
  local n,name=line:match("^(%d+)%. +(.+)$")
  if tonumber(n)==#list+1 and field(name) then list[#list+1]=name; self.list=list end
end

function Roster:report(returns,active)
  if not self.indexed then
    self.indexed=true
    for _,name in ipairs(self.store:characterNames()) do
      if not self.rows[name] then merge(self.rows,(name:gsub("^%l",string.upper))) end
    end
  end
  local now=returns.now and returns:now() or os.time()
  local c=self.cache
  if c and c.returns==returns and c.revision==returns.revision and c.active==active
      and now>=c.at and now<c.expires then return c.rows,c.warn end
  local rows,warn=returns:report()
  local expires=now+60
  for _,r in ipairs(rows) do
    if r.seconds and r.seconds>0 and r.seconds<=60 then expires=math.min(expires,now+1)
    elseif r.due and r.minutes>0 then expires=math.min(expires,r.due-60*(r.minutes-1)) end
  end
  local known,others={},{}
  local function details(r,key,profile)
    r.key=key
    r.active=key==Storage.key(active)
    if profile then
      r.name=profile.display
      r.details=table.concat({profile.race or "—",profile.class or "—"}," · ")
    end
    known[key]=true
  end
  for _,r in ipairs(rows) do
    local key=Storage.key(r.name)
    details(r,key,self.rows[key])
  end
  for key,profile in pairs(self.rows) do
    if not known[key] then
      local row={}
      details(row,key,profile)
      others[#others+1]=row
    end
  end
  table.sort(others,function(a,b) return a.name<b.name end)
  for _,r in ipairs(others) do rows[#rows+1]=r end
  self.cache={at=now,expires=expires,returns=returns,revision=returns.revision,active=active,rows=rows,warn=warn or self.unsaved}
  return rows,warn or self.unsaved
end
return Roster
