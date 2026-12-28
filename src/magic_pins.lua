-- Per-character preferences. Only full rune and spell names go to disk.
local Storage=require("character_storage")
local Runes=require("rune_variables")
local Pins={}
Pins.__index=Pins

local LIMIT=48*1024
local kinds={rune="runes",runes="runes",spell="spells",spells="spells"}
local INVALID="Choose a valid character for magic pins."
local UNAVAILABLE="Could not read magic pins safely. The existing file was preserved."
local FAILED="Could not save magic pins. Reload the pins and try again."

local function filename(character)
  return Storage.filename(Storage.key(character),"magic-pins-")
end

local function valid(kind,name)
  if kind=="runes" then return Runes.validName(name) end
  -- prepared_spells parses the full corridor label after folding whitespace.
  -- Aliases and corridor numbers are not stable spell identifiers.
  return kind=="spells" and type(name)=="string" and #name<=64
    and name:match("^%a[%w '%-]*$") and not name:find("  ",1,true) and name:sub(-1)~=" "
end

Pins.validName=valid

local function encode(leaf,pins)
  local rows={}
  for kind,names in pairs(pins) do
    local count=0
    for name in pairs(names) do
      count=count+1
      if count>256 then return end
      rows[#rows+1]=kind.."\t"..name.."\n"
    end
  end
  table.sort(rows)
  local body=table.concat(rows)
  return "DGHUD-MagicPins-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
end

local function decode(leaf,bytes)
  local pins={runes={},spells={}}
  if bytes==false then return pins end
  if not bytes or bytes:sub(-1)~="\n" then return end
  local pos=bytes:match("^DGHUD%-MagicPins%-1\t%x%x%x%x%x%x%x%x\n()")
  if not pos then return end
  for row in bytes:sub(pos):gmatch("([^\n]*)\n") do
    local kind,name=row:match("^([a-z]+)\t([^\t]+)$")
    if not valid(kind,name) or name~=name:lower() or pins[kind][name] then return end
    pins[kind][name]=true
  end
  -- Require the exact canonical file, including its identity-bound checksum.
  if encode(leaf,pins)==bytes then return pins end
end

function Pins.new(options)
  return setmetatable({store=Storage.new(options),expected={}},Pins)
end

function Pins:load(character)
  local leaf=filename(character)
  if not leaf then return nil,INVALID end
  self.expected[leaf]=nil
  local bytes=self.store:readData(leaf,LIMIT)
  local pins=decode(leaf,bytes)
  if not pins then return nil,UNAVAILABLE end
  self.expected[leaf]=bytes
  return pins
end

function Pins:toggle(character,kind,name)
  local leaf=filename(character)
  if not leaf then return nil,INVALID end
  kind=type(kind)=="string" and kinds[kind:lower()]
  if not valid(kind,name) then return nil,"Choose a valid rune or spell name." end

  -- Decode a private copy. Caller edits and failed writes cannot change the
  -- snapshot used for the next toggle, including across character switches.
  local expected=self.expected[leaf]
  if expected==nil then expected=self.store:readData(leaf,LIMIT) end
  local pins=decode(leaf,expected)
  if not pins then return nil,UNAVAILABLE end
  local names,key=pins[kind],name:lower()
  if names[key] then names[key]=nil else names[key]=true end
  local bytes=encode(leaf,pins)
  if not bytes then return nil,"Too many pins. Unpin a rune or spell of the same kind first." end
  if not self.store:writeData(leaf,expected,bytes,LIMIT) then return nil,FAILED end
  self.expected[leaf]=bytes
  return pins
end

return Pins
