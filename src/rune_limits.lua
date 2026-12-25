-- Profile settings, independent of Character History. Only learned maxima
-- are stored. Each identity must load its own snapshot before replacement.
local Storage=require("character_storage")
local Runes=require("rune_variables")
local Limits={}
Limits.__index=Limits

local LIMIT=24*1024
local INVALID="Invalid character or class for rune limits."
local UNAVAILABLE="Could not read rune limits safely. The existing file was preserved."
local FAILED="Could not save rune limits. Reload the settings and try again."

-- Storage.key excludes digits. Escape punctuation one-for-one so even two
-- 48-byte keys fit the 150-byte companion limit with a hex character name.
local escapes={["'"]="1",["-"]="2",[" "]="3"}
local function filename(firstName,className)
  local first,class=Storage.key(firstName),Storage.key(className)
  if not first or first:find(" ",1,true) or not class then return end
  return Storage.filename(first,"r"..class:gsub("[' %-]",escapes).."-")
end

local function encode(leaf,values)
  if type(values)~="table" or getmetatable(values)~=nil then return end
  local rows,seen={},{}
  for name,n in next,values do
    if #rows>=256 or not Runes.validName(name) or type(n)~="number"
        or not (n>=1 and n<=999999 and n%1==0) then return end
    local label=name:lower()
    -- Match the variable namespace too (Cure-all and Cure all collide).
    local key=label:gsub("[ %-]","_")
    if seen[key] then return end
    seen[key]=true
    rows[#rows+1]=label.."\t"..string.format("%d",n).."\n"
  end
  table.sort(rows)
  local body=table.concat(rows)
  return "DGHUD-RuneLimits-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
end

local function decode(leaf,bytes)
  if bytes==false then return {} end
  if not bytes or bytes:sub(-1)~="\n" then return end
  local pos=bytes:match("^DGHUD%-RuneLimits%-1\t%x%x%x%x%x%x%x%x\n()")
  if not pos then return end
  local values={}
  for row in bytes:sub(pos):gmatch("([^\n]*)\n") do
    if #row>87 then return end
    local name,n=row:match("^([a-z %-]+)\t([1-9]%d*)$")
    if not name or #n>6 or values[name] then return end
    values[name]=tonumber(n)
  end
  -- Verify canonical ordering, spelling, value bounds and identity checksum.
  if encode(leaf,values)==bytes then return values end
end

function Limits.new(options)
  return setmetatable({store=Storage.new(options),expected={}},Limits)
end

function Limits:load(firstName,className)
  local leaf=filename(firstName,className)
  if not leaf then return nil,INVALID end
  self.expected[leaf]=nil
  local bytes=self.store:readData(leaf,LIMIT)
  local values=decode(leaf,bytes)
  if not values then return nil,UNAVAILABLE end
  self.expected[leaf]=bytes
  return values
end

function Limits:save(firstName,className,values)
  local leaf=filename(firstName,className)
  if not leaf then return nil,INVALID end
  local expected=self.expected[leaf]
  if expected==nil then return nil,"Load rune limits for this character and class first." end
  local bytes=encode(leaf,values)
  if not bytes then return nil,"Invalid rune limits." end
  if bytes==expected then
    if self.store:readData(leaf,LIMIT)~=expected then return nil,FAILED end
  elseif not self.store:writeData(leaf,expected,bytes,LIMIT) then return nil,FAILED end
  self.expected[leaf]=bytes
  return true
end

return Limits
