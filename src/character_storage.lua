-- Local, profile-scoped data only. No evaluation of file contents. Only the
-- confirmed character key (hex encoded) can select a history filename.
local Dashboard=require("character_dashboard")
local Storage = {}
Storage.__index = Storage
local MAX_BYTES, MAX_ROOMS, MAX_SKILLS = 1024*1024, 65536, 256
Storage.maxSkills = MAX_SKILLS
Storage.maxRaises = 1024
local UNSAFE = "Character history storage is unavailable or unsafe."
local DAMAGED = "Character history is invalid. The existing file was preserved."
local CHANGED = "Character history changed on disk. The existing file was preserved."
local FAILED = "Could not save character history."
local PREF = "character-history.pref"
local fields = {"seconds","visits","unique_rooms","skill_gains","train_ready","attribute_gains",
  "fatigue_gains","deaths","knockouts","fumbles","kills"}
local lists = {skills="skill_gains", ready="train_ready", attributes="attribute_gains"}
local attributes = {["Manual Dexterity"]=true}
for name in ("Strength Intelligence Wisdom Dexterity Agility Constitution Charisma Will Voice Perception Appearance Presence Luck"):gmatch("%a+") do
  attributes[name] = true
end

-- Each version stores a fixed prefix in canonical order. Fields introduced
-- later start at zero, including the clocks for each new set of measurements.
local practiceFields,practiceCount={},{}
local function addPracticeFields(version,keys)
  for _,key in ipairs(keys) do practiceFields[#practiceFields+1]=key end
  practiceCount[version]=#practiceFields
end
addPracticeFields(2,{"seconds","hits","misses","damage","damagingHits","fumbles",
  "takenHits","takenMisses","takenDamage","takenAmounts"})
addPracticeFields(3,{"detailSeconds","peakDamage","takenPeak","peaks","takenPeaks","takenFumbles",
  "shieldFull","shieldPartial","absorbedFull","absorbedPartial",
  "aidAttempts","aidSuccess","aidFailures","restored","healingDone","healingReceived","doneAmounts","receivedAmounts"})
-- Only aggregate self-heals. Capped HP is separate from samples and a zero
-- minimum means no uncapped positive measurement has been observed.
addPracticeFields(4,{"healSeconds","handsAttempts","handsSuccess","handsFailures",
  "aidSamples","aidTotal","aidMin","aidMax","aidCapped","aidCappedHP","aidWounds",
  "handsSamples","handsTotal","handsMin","handsMax","handsCapped","handsCappedHP","handsWounds"})
addPracticeFields(5,{"closing","retreats","lowFatigue","noEnergy","efficiencySeconds"})
practiceCount[6]=practiceCount[5]
Storage.practiceFields=practiceFields
-- Keep a bounded set of damage categories. Never persist targets or raw messages.
local combat=require("combat_events")
local categories={"locations","types"}
function Storage.practice(source)
  local out={uses={}}
  for _,key in ipairs(practiceFields) do out[key]=source and source[key] or 0 end
  for _,group in ipairs(categories) do
    out[group]={}
    if source and source[group] then
      for _,key in ipairs(combat[group]) do out[group][key]=source[group][key] end
    end
  end
  if source then for name,n in pairs(source.uses) do out.uses[name]=n end end
  return out
end

function Storage.empty()
  local t = {skills={}, ready={}, attributes={}, raises={}, rooms={}, visited={}, practice=Storage.practice()}
  for _,field in ipairs(fields) do t[field] = 0 end
  return t
end

-- Avoid copying the visited-room index on every repaint.
function Storage.summary(t)
  local out = {}
  for _,field in ipairs(fields) do out[field] = t and t[field] or 0 end
  for field in pairs(lists) do
    local values = {}
    if t then for k,v in pairs(t[field]) do values[k] = v end end
    out[field] = values
  end
  out.raises={}
  for i,row in ipairs(t and t.raises or {}) do
    out.raises[i]={stat=row.stat,time=row.time,skill=row.skill,from=row.from,to=row.to,sessionOnly=row.sessionOnly}
  end
  return out
end

function Storage.visit(t, id)
  t.visits = t.visits + 1
  if t.visited[id] then return true end
  if t.unique_rooms >= MAX_ROOMS then return false end
  t.unique_rooms = t.unique_rooms + 1
  t.visited[id], t.rooms[t.unique_rooms] = true, id
  return true
end

function Storage.attribute(label) return attributes[label] == true end
function Storage.skill(label)
  return type(label) == "string" and #label <= 64 and label:match("^[A-Za-z][A-Za-z '/%-]*$")
    and not label:find("[ '/%-][ '/%-]") and not label:find("[ '/%-]$") and not label:find("%z")
end
function Storage.key(name)
  if type(name) ~= "string" or #name > 48 or not name:match("^[A-Za-z][A-Za-z' %-]*$")
      or name:find("[' %-][' %-]") or name:find("[' %-]$") then return end
  local key = name:lower()
  if key ~= "unknown" and key ~= "none" and key ~= "nil" then return key end
end
local function filename(key,prefix)
  if not key or Storage.key(key) ~= key then return end
  local hex = key:gsub(".",function(c) return ("%02x"):format(c:byte()) end)
  return (prefix or "character-")..hex..".tsv"
end

local function integer(v,max)
  return type(v)=="number" and v>=0 and v<=max and v%1==0
end
-- Normalize signed zero and avoid precision loss for large shopping totals.
local function decimal(n)
  if n==0 then return "0" end
  return ("%.0f"):format(n)
end
-- Detect accidental damage, including valid-looking changed digits.
local function checksum(bytes)
  local a,b = 1,0
  for i=1,#bytes do
    a = (a+bytes:byte(i))%65521
    b = (b+a)%65521
  end
  return ("%04x%04x"):format(b,a)
end

-- A detail row belongs to an existing gain. Older saves only have totals.
-- Retain a bounded history without ever reducing the lifetime counters.
local function encodeRaises(t,rows)
  if #t.raises==0 then return false end
  local counts={}
  for i,r in ipairs(t.raises) do
    if i>Storage.maxRaises or not attributes[r.stat] or r.sessionOnly
        or (r.skill and not Storage.skill(r.skill))
        or (not r.skill and (r.from or r.to or r.awaiting))
        or (r.time and not integer(r.time,999999999999))
        or (r.from and not integer(r.from,999999999))
        or (r.to and (not integer(r.to,999999999) or r.awaiting or (r.from and r.to~=r.from+1))) then return false end
    counts[r.stat]=(counts[r.stat] or 0)+1
    if counts[r.stat]>(t.attributes[r.stat] or 0) then return false end
    rows[#rows+1]=table.concat({"a",r.stat,r.time or "-",r.skill or "-",r.from or "-",r.to or "-",r.awaiting and 1 or 0},"\t")
  end
  return true
end

local function encode(t,version)
  -- An in-place update may hand us an older session without any details.
  version=version or (t.raises and #t.raises>0 and 6 or 5)
  local rows = {}
  for _,field in ipairs(fields) do
    if not integer(t[field],999999999999) then return end
    rows[#rows+1] = field.."\t"..t[field]
  end
  for _,field in ipairs({"skills","ready","attributes"}) do
    local names,total = {},0
    for name,n in pairs(t[field]) do
      if #names>=MAX_SKILLS or not Storage.skill(name) or (field=="attributes" and not attributes[name])
          or not integer(n,999999999999) or n==0 then return end
      names[#names+1],total = name,total+n
    end
    if total~=t[lists[field]] then return end
    table.sort(names)
    for _,name in ipairs(names) do rows[#rows+1]=field.."\t"..name.."\t"..t[field][name] end
  end
  if version>=6 and not encodeRaises(t,rows) then return end
  if t.unique_rooms~=#t.rooms or t.unique_rooms>MAX_ROOMS or t.unique_rooms>t.visits then return end
  for _,id in ipairs(t.rooms) do
    if not integer(id,2147483647) or id==0 then return end
    rows[#rows+1]="r\t"..id
  end
  if version>=2 then
    local p=t.practice
    if type(p)~="table" or type(p.uses)~="table" then return end
    for i=1,practiceCount[version] do
      local key=practiceFields[i]
      if not integer(p[key],999999999999) then return end
      rows[#rows+1]="p\t"..key.."\t"..decimal(p[key])
    end
    if version>=3 then
      for _,group in ipairs(categories) do
        if type(p[group])~="table" then return end
        for _,key in ipairs(combat[group]) do
          local n=p[group][key]
          if n~=nil then
            if not integer(n,999999999999) then return end
            rows[#rows+1]=group.."\t"..key.."\t"..n
          end
        end
      end
    end
    if version>=5 and not Dashboard.encode(t,rows,integer) then return end
    local names={}
    for name,n in pairs(p.uses) do
      if #names>=MAX_SKILLS or not Storage.skill(name) or not integer(n,999999999999) then return end
      names[#names+1]=name
    end
    table.sort(names)
    for _,name in ipairs(names) do rows[#rows+1]="u\t"..name.."\t"..p.uses[name] end
  end
  local body = table.concat(rows,"\n").."\n"
  return "DGHUD-Character-"..version.."\t"..checksum(body).."\n"..body
end

local function decode(bytes)
  if bytes==false then return Storage.empty() end
  local version,digest,pos = bytes:match("^DGHUD%-Character%-([123456])\t(%x%x%x%x%x%x%x%x)\n()")
  if not pos or bytes:sub(-1)~="\n" or checksum(bytes:sub(pos))~=digest then return end
  version=tonumber(version)
  local t,i = Storage.empty(),0
  for row in bytes:sub(pos):gmatch("([^\n]*)\n") do
    i=i+1
    if #row>120 then return end
    if i<=#fields then
      local key,n=row:match("^([a-z_]+)\t(%d+)$")
      if key~=fields[i] then return end
      t[key]=tonumber(n)
    elseif version>=6 and row:sub(1,2)=="a\t" then
      local stat,time,skill,before,after,waiting=row:match("^a\t([%a ]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([01])$")
      if not stat or #t.raises>=Storage.maxRaises then return end
      t.raises[#t.raises+1]={stat=stat,time=tonumber(time),skill=skill~="-" and skill or nil,
        from=tonumber(before),to=tonumber(after),awaiting=waiting=="1"}
    elseif version>=2 and row:sub(1,2)=="p\t" then
      local key,n=row:match("^p\t(%a+)\t(%d+)$")
      if not key or type(t.practice[key])~="number" then return end
      t.practice[key]=tonumber(n)
    elseif version>=3 and (row:sub(1,10)=="locations\t" or row:sub(1,6)=="types\t") then
      local group,key,n=row:match("^(%a+)\t([a-z %-]+)\t(%d+)$")
      if not key or t.practice[group][key] then return end
      t.practice[group][key]=tonumber(n)
    elseif version>=5 and row:sub(1,2)=="d\t" then
      if not Dashboard.decode(t,row) then return end
    elseif version>=2 and row:sub(1,2)=="u\t" then
      local name,n=row:match("^u\t([^\t]+)\t(%d+)$")
      if not name or t.practice.uses[name] then return end
      t.practice.uses[name]=tonumber(n)
    elseif row:sub(1,2)=="r\t" then
      local id=tonumber(row:match("^r\t(%d+)$") or "")
      if not id or t.visited[id] or #t.rooms>=MAX_ROOMS then return end
      t.visited[id],t.rooms[#t.rooms+1]=true,id
    else
      local key,name,n=row:match("^(%a+)\t([^\t]+)\t(%d+)$")
      if not lists[key] or t[key][name] then return end
      t[key][name]=tonumber(n)
    end
  end
  -- Canonical encoding also validates field bounds, counts and labels.
  if i>=#fields and encode(t,version)==bytes then return t end
end

local function call(fn,...)
  local ok,v,err,code=pcall(fn,...)
  if ok then return v,err,code end
end

local function normalize(home,separator)
  if type(home)~="string" or #home>4000 or home:find("[%z\1-\31\127]") then return end
  local drive=home:match("^[A-Za-z]:[/\\]")
  if drive then
    if separator=="/" then return end
    home=home:gsub("\\","/")
  elseif separator=="\\" or home:sub(1,1)~="/" then return end
  home=home:gsub("/+$","")
  local rest=home:sub(drive and 4 or 2)
  if rest=="" or home:find("//",1,true) or rest:find("[:\\]") then return end
  for part in rest:gmatch("[^/]+") do
    if part=="." or part==".." or (drive and part:find("[. ]$")) then return end
  end
  return home
end

-- Some Mudlet installations expose LuaFileSystem only via require.
-- Resolve per use so loading a package never changes the global environment.
function Storage.filesystem()
  local fs=rawget(_G,"lfs")
  if type(fs)~="table" then fs=call(require,"lfs") end
  if type(fs)=="table" then return fs end
end

function Storage.new(options)
  options=options or {}
  -- Load the profile filesystem directly even when no map package has run.
  local native=rawget(_G,"lfs")
  if not options.fs and (type(native)~="table" or type(native.symlinkattributes)~="function") then
    local module=call(require,"lfs")
    if type(module)=="table" then native=module end
  end
  if type(native)~="table" then native={} end
  local fs=options.fs or {symlinkattributes=native.symlinkattributes,attributes=native.attributes,mkdir=native.mkdir,dir=native.dir,
    open=io and io.open,rename=os and os.rename,remove=os and os.remove}
  local getter=options.fs and fs.getHome or getMudletHomeDir
  local sep=fs.separator or (package and package.config or ""):sub(1,1)
  local home=normalize(options.home or call(getter),sep)
  local parents={}
  if home then
    for pos in (home.."/"):gmatch("()/") do
      if pos> (home:sub(2,2)==":" and 3 or 1) then parents[#parents+1]=home:sub(1,pos-1) end
    end
  end
  return setmetatable({home=home,parents=parents,base=home and home.."/DGHUDData",
    fs=fs,getter=getter,separator=sep},Storage)
end

-- A failed inspection never means "absent". Request individual attributes
-- because some Windows LuaFileSystem builds fail fetching the full table.
local function mode(fs,path)
  local kind,err,code=call(fs.symlinkattributes,path,"mode")
  if kind then return kind end
  if code~=nil then
    if tonumber(code)==2 or code=="ENOENT" then return "missing" end
    return
  end
  if type(err)=="string" then
    local message=err:lower():gsub("%s+$","")
    if message:match("no such file or directory%.?$") or message:match("cannot find the file specified%.?$")
        or message:match("cannot find the path specified%.?$") then return "missing" end
  end
end

-- Never print OS error text. It can contain the profile and character paths.
-- Only an inconclusive inspection can be retried at a later checkpoint.
local function unavailable(s,what,kind)
  if kind then
    s.problem="History paused. Unexpected "..what..". Keep it and contact support."
  else
    s.retryRead=true
    s.problem="History paused. Can't check "..what..". Will retry."
  end
end

local function directory(s,create)
  s.retryRead=nil
  s.problem="History paused. Reopen the same Mudlet profile and try again."
  if not s.home or (s.getter and normalize(call(s.getter),s.separator)~=s.home) then return end
  for _,parent in ipairs(s.parents) do
    local kind=mode(s.fs,parent)
    if kind~="directory" then unavailable(s,"profile folder",kind);return end
  end
  local kind=mode(s.fs,s.base)
  if kind=="missing" then
    if not create then s.problem=nil;return false end
    call(s.fs.mkdir,s.base)
    kind=mode(s.fs,s.base)
    if kind=="missing" then s.problem="History paused. Couldn't create DGHUDData. Check folder permissions.";return end
  end
  if kind=="directory" then s.problem=nil;return true end
  unavailable(s,"DGHUDData folder",kind)
end

-- Some builds provide file metadata only via attributes. Never follow a
-- link for the mode check or assume a missing link count means one.
local function fileValue(fs,path,key)
  local value,err,code=call(fs.symlinkattributes,path,key)
  if value~=nil or code~=nil then return value end
  if err and err~="unsupported" and err~="not supported" then return end
  if type(fs.attributes)~="function" or mode(fs,path)~="file" then return end
  value=call(fs.attributes,path,key)
  if mode(fs,path)=="file" then return value end
end

local function size(fs,path,limit)
  local kind=mode(fs,path)
  if kind=="missing" then return false end
  if kind~="file" or fileValue(fs,path,"nlink")~=1 then return end
  local n=fileValue(fs,path,"size")
  if integer(n,limit) then return n end
end

-- Index character history filenames once, without loading gameplay history.
function Storage:characterNames()
  local names={}
  if directory(self,false) and type(self.fs.dir)=="function" then
    pcall(function()
      for leaf in self.fs.dir(self.base) do
        local hex=leaf:match("^character%-([a-f0-9]+)%.tsv$")
        if hex and #hex<=96 and #hex%2==0 then
          local key=hex:gsub("..",function(h) return string.char(tonumber(h,16)) end)
          if filename(key)==leaf and size(self.fs,self.base.."/"..leaf,MAX_BYTES) then
            names[#names+1]=key
          end
        end
      end
    end)
  end
  return names
end

-- Imports only read ordinary, dated text logs under this same profile.
-- Recheck the profile and directory before opening each file.
function Storage:logDirectory()
  if directory(self,false)==nil or type(self.fs.dir)~="function" then return end
  local path=self.home.."/log"
  if mode(self.fs,path)=="directory" then return path end
end

function Storage:openLog(leaf)
  local dir=self:logDirectory()
  if not dir or not leaf:match("^%d%d%d%d%-%d%d%-%d%d#%d%d%-%d%d%-%d%d%.txt$") then return end
  local path=dir.."/"..leaf
  local bytes=size(self.fs,path,128*1024*1024)
  if not bytes or bytes==0 then return end
  local modified=call(self.fs.symlinkattributes,path,"modification")
  local file=call(self.fs.open,path,"rb")
  if file then return file,bytes,modified end
end

local function read(fs,path,limit)
  local n=size(fs,path,limit)
  if n==false then return false end
  if not n or n==0 then return end
  local file=call(fs.open,path,"rb")
  if not file then return end
  local data,err=call(file.read,file,n+1)
  local closed=call(file.close,file)
  if closed and not err and type(data)=="string" and #data==n and size(fs,path,limit)==n then return data end
end

-- false = proven absent, nil = unsafe/unreadable. Never start a new history
-- over an interrupted replacement, especially a missing opt-out preference.
local function current(s,leaf,limit)
  if not leaf then return end
  local ready=directory(s,false)
  if not ready then return ready end
  local path=s.base.."/"..leaf
  local backup,temp=mode(s.fs,path..".bak"),mode(s.fs,path..".tmp")
  if backup~="missing" or temp~="missing" then
    if backup=="file" or temp=="file" then
      s.problem="History save interrupted. Keep the files and contact support."
    else
      local name=leaf==PREF and "settings " or "history "
      if backup~="missing" then unavailable(s,name.."backup",backup)
      else unavailable(s,name.."temporary file",temp) end
    end
    return
  end
  local bytes=read(s.fs,path,limit)
  if bytes==nil then s.problem="History file could not be verified. Keep the file and contact support." end
  return bytes
end

local function replace(s,leaf,expected,bytes,limit)
  if not leaf or not bytes or #bytes>limit or expected==nil then return nil,UNSAFE end
  if not directory(s,true) then return nil,s.problem or UNSAFE end
  local fs,path=s.fs,s.base.."/"..leaf
  local before=current(s,leaf,limit)
  if before==nil then return nil,s.problem or UNSAFE end
  if before~=expected then return nil,CHANGED end
  local temp,backup=path..".tmp",path..".bak"
  local file=call(fs.open,temp,"wb")
  if not file then return nil,FAILED end
  local ok=call(file.write,file,bytes) and call(file.flush,file)
  local closed=call(file.close,file)
  local function discard()
    if directory(s,false) and size(fs,temp,limit) then call(fs.remove,temp) end
    return nil,FAILED
  end
  if not ok or not closed or not directory(s,false) or read(fs,temp,limit)~=bytes
      or read(fs,path,limit)~=expected or mode(fs,backup)~="missing" then return discard() end
  -- Windows rename cannot overwrite an existing destination. Retain the
  -- last verified primary until the new one has been installed.
  if expected and not call(fs.rename,path,backup) then return discard() end
  if not call(fs.rename,temp,path) then
    if expected and directory(s,false) and mode(fs,path)=="missing" and read(fs,backup,limit)==expected then
      call(fs.rename,backup,path)
    end
    return discard()
  end
  if expected and (not directory(s,false) or read(fs,backup,limit)~=expected or not call(fs.remove,backup)) then
    return nil,FAILED
  end
  return true
end

-- Companion ledgers use the same guarded, compare-before-replace profile storage.
Storage.filename,Storage.checksum=filename,checksum
local function companion(name,limit)
  return type(name)=="string" and #name<=150 and name:match("^[%a][%w%-]*%.tsv$")
    and integer(limit,MAX_BYTES) and limit>0
end
function Storage:readData(name,limit)
  if companion(name,limit) then return current(self,name,limit) end
end
function Storage:writeData(name,expected,bytes,limit)
  if not companion(name,limit) or type(bytes)~="string" or #bytes==0 then return nil,UNSAFE end
  return replace(self,name,expected,bytes,limit)
end

function Storage:preference()
  local value=current(self,PREF,8)
  if value==false or value=="on\n" then return true end
  if value=="off\n" then return false end
  return nil,self.problem or "History setting unreadable. Keep the file and contact support.",self.retryRead
end

function Storage:setPreference(enabled)
  if type(enabled)~="boolean" then return nil,UNSAFE end
  local old=current(self,PREF,8)
  if old==nil or (old and old~="on\n" and old~="off\n") then return nil,self.problem or "History setting unreadable. Keep the file and contact support." end
  local bytes=enabled and "on\n" or "off\n"
  if old==bytes or (old==false and enabled) then return true end
  return replace(self,PREF,old,bytes,8)
end

function Storage:load(key)
  local bytes=current(self,filename(key),MAX_BYTES)
  if bytes==nil then return nil,self.problem or UNSAFE,self.retryRead end
  local data=decode(bytes)
  if not data then return nil,DAMAGED end
  return data,bytes
end

function Storage:save(key,data,expected)
  if self:preference()~=true then return nil,self.problem or UNSAFE end
  local bytes=encode(data)
  if not bytes then return nil,DAMAGED end
  local ok,err=replace(self,filename(key),expected,bytes,MAX_BYTES)
  if not ok then return nil,err end
  return bytes
end

-- Separate opt-in for receipt details. Totals are independent of the visits
-- currently retained, including after a visit is cleared or ages out.
local SHOP_BYTES,MAX_VISITS,MAX_ROWS=384*1024,30,64
local MAX_INT=9007199254740991 -- last safe integer in Lua 5.1's double
local kinds={"buy","sell","renew"}
local kindFields={buy=true,sell=true,renew=true}
local shoppingFields={history=true,totals=true,visits=true}
local totalFields={gold=true,silver=true,count=true,unknown=true}
local visitFields={time=true,room=true,shop=true,area=true,rows=true}
local rowFields={kind=true,name=true,quantity=true,gold=true,silver=true}
local INVALID_SHOP="Invalid shopping history. The existing file was preserved."

function Storage.emptyShopping()
  local data={history=false,totals={},visits={}}
  for _,kind in ipairs(kinds) do
    data.totals[kind]={gold=0,silver=0,count=0,unknown=0}
  end
  return data
end

local function record(t,allowed)
  if type(t)~="table" or getmetatable(t)~=nil then return false end
  for k in pairs(t) do if not allowed[k] then return false end end
  return true
end

local function arrayLength(t,limit)
  if type(t)~="table" or getmetatable(t)~=nil then return end
  local count,last=0,0
  for k in pairs(t) do
    if not integer(k,limit) or k==0 then return end
    count,last=count+1,math.max(last,k)
  end
  if count==last then return count end
end

local function label(s,limit)
  return type(s)=="string" and #s<=limit and not s:find("[%z\1-\31\127<>]")
end

-- TSV needs no escaping because labels cannot contain tabs or line breaks.
local function encodeShopping(data)
  if not record(data,shoppingFields) or type(data.history)~="boolean"
      or not record(data.totals,kindFields) then return end
  local count=arrayLength(data.visits,MAX_VISITS)
  if not count or (not data.history and count~=0) then return end
  local lines={data.history and "1" or "0"}
  for _,kind in ipairs(kinds) do
    local t=data.totals[kind]
    if not record(t,totalFields) or not integer(t.gold,MAX_INT) or not integer(t.silver,MAX_INT)
        or not integer(t.count,MAX_INT) or not integer(t.unknown,MAX_INT) then return end
    lines[#lines+1]=table.concat({kind,decimal(t.gold),decimal(t.silver),decimal(t.count),decimal(t.unknown)},"\t")
  end
  local previous=0
  for i=1,count do
    local v=data.visits[i]
    if not record(v,visitFields) or not integer(v.time,MAX_INT) or v.time<previous
        or not integer(v.room,MAX_INT) or not label(v.shop,96) or not label(v.area,96) then return end
    previous=v.time
    local n=arrayLength(v.rows,MAX_ROWS)
    if not n then return end
    lines[#lines+1]=table.concat({"v",decimal(v.time),decimal(v.room),v.shop,v.area},"\t")
    for j=1,n do
      local r=v.rows[j]
      if not record(r,rowFields) or not kindFields[r.kind] or not label(r.name,128)
          or not r.name:find("%S") or not integer(r.quantity,MAX_INT) or r.quantity==0 then return end
      local gold,silver="-","-"
      if r.gold~=nil or r.silver~=nil then
        if not integer(r.gold,MAX_INT) or not integer(r.silver,MAX_INT) then return end
        gold,silver=decimal(r.gold),decimal(r.silver)
      end
      lines[#lines+1]=table.concat({r.kind,decimal(r.quantity),gold,silver,r.name},"\t")
    end
  end
  local body=table.concat(lines,"\n").."\n"
  return "DGHUD-Shopping-1\t"..checksum(body).."\n"..body
end

local function decodeShopping(bytes)
  local pos=bytes:match("^DGHUD%-Shopping%-1\t%x%x%x%x%x%x%x%x\n()")
  if not pos or bytes:sub(-1)~="\n" then return end
  local data=Storage.emptyShopping()
  local index,visit=0,nil
  for line in bytes:sub(pos):gmatch("([^\n]*)\n") do
    -- Longest line is a visit with two 16-digit integers and two 96-byte labels.
    if #line>229 then return end
    index=index+1
    if index==1 then
      if line~="0" and line~="1" then return end
      data.history=line=="1"
    elseif index<=1+#kinds then
      local kind,g,s,c,u=line:match("^(%a+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)$")
      if kind~=kinds[index-1] then return end
      data.totals[kind]={gold=tonumber(g),silver=tonumber(s),count=tonumber(c),unknown=tonumber(u)}
    elseif line:sub(1,2)=="v\t" then
      if not data.history or #data.visits>=MAX_VISITS then return end
      local time,room,shop,area=line:match("^v\t(%d+)\t(%d+)\t([^\t]*)\t([^\t]*)$")
      if not time then return end
      visit={time=tonumber(time),room=tonumber(room),shop=shop,area=area,rows={}}
      data.visits[#data.visits+1]=visit
    else
      if not visit or #visit.rows>=MAX_ROWS then return end
      local kind,q,g,s,name=line:match("^(%a+)\t(%d+)\t([^\t]+)\t([^\t]+)\t([^\t]+)$")
      if not kindFields[kind] then return end
      local row={kind=kind,quantity=tonumber(q),name=name}
      if g~="-" or s~="-" then
        if not g:match("^%d+$") or not s:match("^%d+$") then return end
        row.gold,row.silver=tonumber(g),tonumber(s)
      end
      visit.rows[#visit.rows+1]=row
    end
  end
  -- Exact re-encoding verifies the checksum, all bounds and canonical numbers.
  if encodeShopping(data)==bytes then return data end
end

-- Pass the returned bytes (false for a missing file) to saveShopping.
-- After each successful save, its return value becomes the new expectation.
function Storage:loadShopping(key)
  local bytes=current(self,filename(key,"shopping-"),SHOP_BYTES)
  if bytes==false then return Storage.emptyShopping(),false end
  if not bytes then return nil,UNSAFE end
  local data=decodeShopping(bytes)
  if not data then return nil,INVALID_SHOP end
  return data,bytes
end

-- The caller governs lifetime tracking. An explicit clear or opt-out must
-- still replace the previous shopping file with tracking switched off.
function Storage:saveShopping(key,data,expected)
  if expected~=false and (type(expected)~="string" or #expected>SHOP_BYTES) then return nil,UNSAFE end
  local bytes=encodeShopping(data)
  if not bytes then return nil,INVALID_SHOP end
  local ok,err=replace(self,filename(key,"shopping-"),expected,bytes,SHOP_BYTES)
  if not ok then return nil,err end
  return bytes
end

return Storage
