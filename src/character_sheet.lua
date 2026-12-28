-- Last confirmed character readings. No commands, account identifiers, source
-- lines or serialized game tables. All timestamps here are real local time.
local Storage=require("character_storage")
local Bank=require("bank_observer")
local Sheet={}
Sheet.__index=Sheet
local LIMIT=1024*1024
local allowed={}
for key in ("exit room wallet hp fatigue carry web psi body attributes combat faith skills spells runes gear pack weight food water stance"):gmatch("%a+") do
  allowed[key]=true
end
local function validKey(k)
  return allowed[k] or #k<=18 and (k:match("^balance%d+$") or k:match("^box%d+$") or k:match("^moves%d+$"))
end
local function cell(s)
  return type(s)=="string" and #s<=384 and not s:find("[%c<>]")
end
local function encode(key,parts)
  local blocks={}
  for k,p in pairs(parts) do
    local lines={"@"..k.."\t"..p.at.."\n"}
    for _,row in ipairs(p.rows) do lines[#lines+1]=row[1].."\t"..row[2].."\n" end
    blocks[#blocks+1]=table.concat(lines)
  end
  table.sort(blocks)
  local body=table.concat(blocks)
  return "DGHUD-Sheet-1\t"..Storage.checksum(key.."\n"..body).."\n"..body
end

local function decode(key,bytes)
  if bytes==false then return {} end
  if type(bytes)~="string" or #bytes>LIMIT then return end
  local parts,p={}
  for a,b in bytes:gmatch("\n([^\t\n]+)\t([^\t\n]*)") do
    if a:sub(1,1)=="@" then
      local k,at=a:sub(2),tonumber(b)
      if not validKey(k) or parts[k] or not at or at<1 or at>4102444800 then return end
      p={at=at,rows={}}; parts[k]=p
    else
      if not p or not cell(a) or not cell(b) or #p.rows>=2048 then return end
      p.rows[#p.rows+1]={a,b}
    end
  end
  if encode(key,parts)==bytes then return parts end
end

local function loadSheet(store,key)
  local file=Storage.filename(key,"sheet-")
  local bytes=store:readData(file,LIMIT)
  local parts=decode(key,bytes)
  return {key=key,file=file,expected=parts and bytes,parts=parts or {},unsaved=not parts,revision=0}
end
function Sheet.new(store,enabled)
  return setmetatable({store=store,enabled=enabled~=false},Sheet)
end

function Sheet:setSaving(enabled)
  if enabled==self.enabled then return end
  self.enabled=enabled
  self.offline=nil
  if self.active then self.active.stock=nil end
  -- Never backfill readings collected during a History-off interval.
  if self.active and enabled then self.active=loadSheet(self.store,self.active.key) end
end

function Sheet:read(key)
  if not key or Storage.key(key)~=key then return end
  if self.active and self.active.key==key then return self.active end
  if not self.offline or self.offline.key~=key then self.offline=loadSheet(self.store,key) end
  return self.offline
end

function Sheet:start(name)
  local key=Storage.key(name)
  if self.active and self.active.key==key then return end
  self:finish(true)
  if key then self.active=loadSheet(self.store,key) end
end

local function replace(s,k,rows)
  if not s or not validKey(k) or #rows>2048 then return end
  local old,now=s.parts[k],os.time()
  local same=old and #old.rows==#rows
  for i,row in ipairs(rows) do
    if not cell(row[1]) or row[1]=="" or row[1]:sub(1,1)=="@" or not cell(row[2]) then return end
    if same and (row[1]~=old.rows[i][1] or row[2]~=old.rows[i][2]) then same=false end
  end
  -- Persist freshness on exit. Identical frequent packets should never
  -- rewrite an entire inventory or disturb a reader's scroll position.
  s.touched=true
  if same and math.floor(now/60)==math.floor(old.at/60) then old.at=now;return end
  s.parts[k]={at=now,rows=rows}
  s.revision=s.revision+1
  s.due=s.due or now+(same and 60 or 4)
  if not same then s.due=math.min(s.due,now+4) end
end

function Sheet:flush(force)
  local s=self.active
  if not self.enabled or not s or not s.touched or (not force and (not s.due or s.due>os.time())) then return end
  s.due=nil
  if s.expected==nil then return end
  local bytes=encode(s.key,s.parts)
  if bytes==s.expected or (#bytes<=LIMIT and self.store:writeData(s.file,s.expected,bytes,LIMIT)) then
    s.expected,s.touched,s.unsaved=bytes,nil,false
  else
    s.unsaved=true
    s.due=os.time()+60
  end
end

function Sheet:finish(exiting)
  local s=self.active
  if exiting and s then replace(s,"exit",{{s.location or "Room not reported",""}}) end
  self:flush(true)
  self.active,self.offline=nil,nil
end

function Sheet:room(info)
  local s=self.active
  local n=info and tonumber(info.num)
  if not s or not n or n<=0 or n>999999999 or n%1~=0 then
    if s then
      s.bank,s.location=nil,nil
      if s.stock then s.stock.pending=nil end
    end
    return
  end
  local name=cell(info.name) and info.name:gsub("%s+$","") or ""
  local location=(name~="" and name.."  " or "").."#"..n
  if not s.bank or location~=s.location then
    if s.stock then s.stock.pending=nil end
    s.location=location
    s.bank=Bank.new(location,function(k,rows)
      local moves="moves"..n
      if k=="moves" then
        -- A receipt is reliable evidence of a transfer, not a new item
        -- count. Keep the last 25 since inspection, newest first.
        local old=s.parts[moves]
        local log={{location,"Latest transfers"},rows}
        for i=2,math.min(25,old and #old.rows or 0) do log[#log+1]=old.rows[i] end
        replace(s,moves,log)
      else
        if k=="box" and s.parts[moves] then
          s.parts[moves]=nil;s.revision=s.revision+1;s.due=os.time()+4
        end
        replace(s,k..n,rows)
      end
    end)
  end
  replace(s,"room",{{location,""}})
end
function Sheet:stock(s)
  if not s.stock then s.stock=require("shop_stock").new(self.store,s.key,self.enabled) end
  return s.stock
end
function Sheet:line(line)
  local s=self.active
  if s and s.bank then s.bank:line(line) end
  if s and s.stock and s.stock.pending and s.stock:line(line) then s.revision=s.revision+1 end
end
function Sheet:outgoing(cmd)
  local s=self.active
  if s and s.bank then s.bank:outgoing(cmd) end
  if s and (s.stock or type(cmd)=="string" and cmd:lower():match("^%s*shop%s+list")) then
    self:stock(s):request(cmd,s.location)
  end
end

local function number(x)
  local n=tonumber(x)
  if n and n>=0 and n<=1e15 then return tostring(n) end
end
local vitals={hp="Health",fatigue="Fatigue",psi="Psi",web="Web",carry="Carry (lb)"}
function Sheet:vitals(v)
  if not self.active or type(v)~="table" then return end
  local g,s=number(v.gold),number(v.silver)
  if g and s then replace(self.active,"wallet",{{"On hand",g.." gold  ·  "..s.." silver"}}) end
  for k,label in pairs(vitals) do
    local x,max=number(v[k]),number(v[k.."_max"])
    if x and max then replace(self.active,k,{{label,x.." / "..max}}) end
  end
end
local function add(rows,label,value)
  if value~=nil and (type(value)=="number" or cell(value)) then rows[#rows+1]={label,tostring(value)} end
end
local function record(s,k,rows)
  if #rows>0 then replace(s,k,rows) end
end
-- The needs tracker emits enums and the original line. Only copy the enums.
local needs={ok=true,full=true,satiated=true,starving=true,hungry=true,ravenous=true,sloshing=true,
  quenched=true,dehydrated=true,parched=true,very_thirsty=true,thirsty=true}
function Sheet:needs(status)
  local function save(k,label,reading)
    local state=reading and reading.status
    if needs[state] then
      local value=state:gsub("_"," "):gsub("^%l",string.upper)
      local old=self.active.parts[k]
      if not old or not old.rows[1] or value~=old.rows[1][2] or reading.timestamp~=self.active[k] then
        self.active[k]=reading.timestamp
        replace(self.active,k,{{label,value}})
      end
    end
  end
  if self.active and status then
    save("food","Food",status.hunger)
    save("water","Water",status.thirst)
  end
end

function Sheet:capture(key,d)
  local s=self.active
  if not s or type(d)~="table" then return end
  local rows={}
  if key=="info" then
    local full=d.character and d.character.full_name
    if full and Storage.key(full:match("^%S+"))~=s.key then return end
    local p=d.physical or {}
    add(rows,"Age",p.age);add(rows,"Sex",p.sex);add(rows,"Life stage",p.life_stage)
    add(rows,"Height",p.height);add(rows,"Weight (lb)",p.weight)
    add(rows,"Alignment",d.character and d.character.alignment)
    record(s,"body",rows)
    rows={}
    for stat in ("STR INT WIS DEX AGI CON CHA WIL PRE VOI PER APP LUK MP"):gmatch("%a+") do
      local rank=d.attributes and d.attributes[stat]
      local n=d.attribute_values and number(d.attribute_values[stat])
      if rank then add(rows,stat,rank..(n and "  ·  "..n or "")) end
    end
    record(s,"attributes",rows)
    self:vitals(d.vitals)
  elseif key=="religion" then
    add(rows,"Deity",d.deity);add(rows,"Devotion",d.rank);add(rows,"Favors",d.favors)
    record(s,"faith",rows)
  elseif key=="stat" then
    if d.stance then replace(s,"stance",{{"Stance",d.stance}}) end
    if not d.or_rating or not d.dr then return end
    add(rows,"Offense / Defense",d.or_rating.." / "..d.dr)
    add(rows,"Body armor",d.body_armor and d.body_armor.."%");add(rows,"Damage bonus",d.damage_bonus)
    record(s,"combat",rows)
  elseif type(d.items)=="table" then
    if key=="inventory" then
      if not number(d.total_weight) then return end
      self:vitals(d)
      local gear,pack={},{}
      for _,item in ipairs(d.items) do
        local out=(item.section=="equipped" or item.location) and gear or pack
        add(out,item.name,(item.location and item.location.."  ·  " or "")..item.weight.." lb")
      end
      if d.incomplete or #d.items==0 and d.total_weight>0 then return end
      replace(s,"gear",gear);replace(s,"pack",pack)
      replace(s,"weight",{{"Inventory weight",d.total_weight.." lb"}})
    elseif key=="skills" then
      for _,item in ipairs(d.items) do add(rows,item.name,"Lv "..item.level.."  ·  "..(item.remain==0 and "0 left" or item.remain.." left")) end
      record(s,key,rows)
    elseif key=="runes" then
      for _,item in ipairs(d.items) do add(rows,item.name,item.remaining.." weaves") end
      replace(s,key,rows)
    elseif key=="spells" then
      for _,item in ipairs(d.items) do
        add(rows,item.number..". "..item.name,item.alias.."  ["..item.alignment.."]  ·  "..item.casts.." casts")
      end
      replace(s,key,rows)
    end
  end
end
return Sheet
