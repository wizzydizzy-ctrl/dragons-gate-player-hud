-- Local chart annotations. A marker never grants permission to walk an edge.
local Places = {name="DGHUD Room Details"}
local priority = {"heal","bank","religion","magick","psi","martial","train","runes","shop","sign"}
-- Keep glyphs legible with the fonts bundled by Mudlet. Store a full text
-- description too, so a single symbol never hides a second service.
local symbols = {
  heal={"+","Healer"}, bank={"$","Bank"}, religion={"‡","Religion"}, magick={"*","Magick"},
  psi={"π","Psionics"}, martial={"X","Martial arts"}, train={"T","Trainer"}, runes={"R","Runes"},
  shop={"¤","Shop"}, store={"G","General store"}, pawnshop={"P","Pawnshop"}, tavern={"U","Tavern"},
  gems={"◊","Gems"}, herbalist={"H","Herbalist"}, sign={"i","Sign"}, altar={"†","Altar"},
  water={"~","Water"}, fountain={"F","Fountain"}, pond={"O","Pond or pool"}, well={"W","Well"},
  stream={"≈","Stream"}, drink={"o","Drinking water"}, stairs={"=","Stairs"}, ladder={"#","Ladder"},
  trapdoor={"V","Trapdoor"}, hole={"@","Hole"}, fall={"!","Drop"},
}
-- Observed swimming or treading water. Match the game ID and title so a
-- personal room that reuses an ID does not inherit a swimming marker.
-- Apply these at display time too. Existing map copies keep edits and pins.
local swimming={}
local function mark(name,ids)
  for _,id in ipairs(ids) do swimming[id]=name end
end
mark("New South Lake",{1083,1086,1088,1089,1090,1093,1095,1112,1114})
mark("Croston Lagoon",{7745,7753,7761,7769,7776,7784,7788})
mark("Edgewater Lake",{7856,7861,7864,7871})
mark("Spurian Cadet Academy, Swimming Pond",{8381,8382,8383})

local swimLabel="Swimming (aqua)"
-- The maps and the walker share both the built-in markers and those
-- learned locally. A freshwater environment alone can be walkable.
function Places.isSwim(id,name,detail)
  return (type(name)=="string" and name:gsub("%.$","")==swimming[id])
    or (type(detail)=="string" and detail:find(swimLabel,1,true)~=nil)
end
function Places.swimMarker(id,name,symbol,detail)
  if not Places.isSwim(id,name,detail) then
    return symbol,detail
  end
  if not symbol or symbol=="" or symbol=="~" then symbol="≋" end
  if not detail or detail=="" then detail=swimLabel
  elseif not detail:find(swimLabel,1,true) then detail=detail.." · "..swimLabel end
  return symbol,detail
end

local function text(value,limit)
  if type(value)=="string" and #value<=limit and value:find("%S") and not value:find("[%z\1-\31\127]") then
    return value:match("^%s*(.-)%s*$")
  end
end

local function shopType(name)
  if name:find("pawn") then return "pawnshop" end
  if name:find("tavern") or name:find("%f[%a]inn%f[%A]") then return "tavern" end
  if name:find("gem ?shop") then return "gems" end
  if name:find("%f[%a]store%f[%A]") then return "store" end
  if name:find("herbalist") then return "herbalist" end
  return "shop"
end

local function drinkType(value)
  local name=value:lower()
  if name:find("fountain") then return "fountain" end
  if name:find("well") then return "well" end
  if name:find("pool") or name:find("pond") then return "pond" end
  if name:find("stream") or name:find("brook") then return "stream" end
  return "drink"
end

local deities={"Taath","Sa","Set","Elindale","Rinanni","Odarous","Unknown"}
local templeMarks={temple_taath="†",temple_sa="S",temple_set="§",temple_elindale="E",
  temple_rinanni="∞",temple_odarous="Ω",temple_unknown="?"}
local function temple(name)
  name=name:lower()
  if not name:find("%f[%a]temple%f[%A]") and not name:match("^altar of ") then return end
  for _,deity in ipairs(deities) do
    if name:find("%f[%a]"..deity:lower().."%f[%A]") then return deity end
  end
end

local function crossing(command)
  if command:find("portal") then return end
  if command:find("trap ?door") then return "trapdoor" end
  if command:find("stair") then return "stairs" end
  if command:find("ladder") then return "ladder" end
  if command:find("hole") then return "hole" end
end

local function place(room,source,callouts,incoming,deity,transition)
  local flags,parts,primary={},{},nil
  for _,key in ipairs(callouts or {}) do flags[key]=true end
  if type(source.services)=="table" then
    for i=1,32 do
      local key=source.services[i]
      if key==nil then break end
      if type(key)=="string" then flags[key=="trainer" and "train" or key]=true end
    end
  end
  if incoming then flags.shop=true end
  local function add(key,description)
    primary=primary or key
    parts[#parts+1]=description or symbols[key][2]
  end
  -- This metadata can mark a drop even when the landing is unknown.
  -- Keep the warning alongside any existing service description.
  if flags.fall then add("fall","Fall risk") end
  for _,key in ipairs(priority) do
    if flags[key] then
      if key=="shop" then key=incoming or shopType(room.name:lower()) end
      add(key)
    end
  end
  if deity then add("altar","Altar of "..deity) end
  local drink=text(source.drink,120)
  if drink then add(drinkType(drink),drink:gsub("^%l",string.upper))
  elseif transition and not (flags.fall and transition=="fall") then add(transition)
  elseif flags.water or source.water==true then add("water") end
  if not primary then return end
  local kind=primary=="altar" and "temple_"..deity:lower() or primary
  return {kind=kind,symbol=templeMarks[kind] or symbols[primary][1],detail=table.concat(parts," · ")}
end

function Places.collect(rooms,sources,callouts)
  local indexed,temples,reverse,entrances,altar,queue={},{},{},{},{},{}
  local incoming,transition,result={},{},{}
  for _,room in ipairs(rooms) do
    local id=room.id
    indexed[id]=room
    temples[id]=temple(room.name)
    if temples[id] and room.name:lower():match("^altar of ") then
      altar[id]=true; queue[#queue+1]=id
    end
    for _,tag in ipairs(callouts[id] or {}) do
      if tag=="altar" and temples[id] and not altar[id] then altar[id]=true; queue[#queue+1]=id; break end
    end
  end
  -- Mark a temple entrance only if that wing has no reachable named altar.
  -- Walk the reverse edges once, even for large cyclic maps.
  for _,room in ipairs(rooms) do
    local id=room.id
    for _,list in ipairs({room.exits,room.special_exits}) do
      for _,edge in ipairs(list) do
        local to=edge.to
        if temples[id] then
          if not temples[to] then entrances[id]=true
          elseif temples[to]==temples[id] then
            reverse[to]=reverse[to] or {}
            table.insert(reverse[to],id)
          end
        end
        if edge.command then
          local kind=shopType(edge.command)
          if kind~="shop" and not incoming[to] then incoming[to]=kind end
          if room.partition~=indexed[to].partition then
            transition[id]=transition[id] or crossing(edge.command)
          end
        elseif edge.direction=="up" or edge.direction=="down" then
          transition[id]="ladder"
        end
      end
    end
    -- A fall is a warning only. It never enters the walking graph.
    local special=sources[id].special
    if type(special)=="table" then
      for _,edge in ipairs(special) do
        if type(edge)=="table" and edge.cmd=="fall" and not edge.guess then
          local to=indexed[tonumber(edge.to)]
          if to and room.partition~=to.partition then transition[id]="fall" end
        end
      end
    end
  end
  local reachable={}
  for id in pairs(altar) do reachable[id]=true end
  local index=1
  while index<=#queue do
    for _,from in ipairs(reverse[queue[index]] or {}) do
      if not reachable[from] then reachable[from]=true; queue[#queue+1]=from end
    end
    index=index+1
  end
  for _,room in ipairs(rooms) do
    local id=room.id
    local deity=text(sources[id].altarOf,60)
    if temples[id] then
      deity=(altar[id] or entrances[id] and not reachable[id]) and temples[id] or nil
    end
    local item=place(room,sources[id],callouts[id],incoming[id],deity,transition[id])
    local symbol,detail=Places.swimMarker(id,room.name,item and item.symbol,item and item.detail)
    if symbol then
      result[id]={kind=symbol=="≋" and "swimming" or item.kind,symbol=symbol,detail=detail}
    end
  end
  return result
end

function Places.apply(map,places)
  local api=map.api
  for id,item in pairs(places or {}) do
    if not map:isOwned(id) then return nil,"Chart marker belongs to an unrelated room." end
    local ok,err=api.setRoomUserData(id,"dghud.chart.detail",item.detail)
    if not ok then return nil,err end
    if api.getRoomChar and api.setRoomChar and api.getRoomChar(id)=="" then
      local set,why=api.setRoomChar(id,item.symbol)
      if not set then return nil,why end
      if api.setRoomCharColor then
        local color=item.kind=="swimming" and {52,224,218} or item.kind=="bank" and {255,221,84} or item.kind=="heal" and {127,255,179}
          or item.kind=="shop" and {255,240,184} or {181,235,255}
        api.setRoomCharColor(id,color[1],color[2],color[3])
      end
    end
  end
  return true
end

-- The native 2D renderer supplies its own selection in each view. Read only
-- the named room, with no polling, mouse overlay, or commands sent to the game.
function Places.describe(map,id,count)
  if count~=1 or not id or not map:isOwned(id) then return "" end
  local read=map.api.getRoomUserData
  local name=text(read(id,"dghud.room_name"),512) or "Room"
  local detail=text(read(id,"dghud.chart.detail"),512)
  local _,shown=Places.swimMarker(id,name,nil,detail)
  return name:gsub("%.$","").." ("..id..")"..(shown and "\n"..shown or ""),true,false,255,226,159
end

function Places.install(map)
  local api=map.api
  if not (api.registerMapInfo and api.enableMapInfo and api.killMapInfo and api.getMapInfo) then return end
  local existing=api.getMapInfo()
  if not existing or existing[Places.name]~=nil then return end
  if not api.registerMapInfo(Places.name,function(...) return Places.describe(map,...) end) then return end
  if not api.enableMapInfo(Places.name) then api.killMapInfo(Places.name); return end
  -- A one-step increase over Mudlet's default leaves custom sizes alone.
  local resized=api.getConfig and api.setConfig and api.getConfig("mapRoomSize")==5
  if resized then api.setConfig("mapRoomSize",6) end
  return function()
    api.killMapInfo(Places.name)
    if resized and api.getConfig("mapRoomSize")==6 then api.setConfig("mapRoomSize",5) end
  end
end

return Places
