-- The package is a read-only source. Only Main's normal collection transactions
-- may install a working copy or change the selected map.
local Collections = require("map_collections")
local Transfer = require("map_transfer")
local Converter = require("world_import")
local Layout = require("world_label_layout")

local DIGEST = "__WORLD_MAP_SHA256__"
-- Published map digests and minimum native room counts, for forward upgrades only.
local PREVIOUS = {
  ["56aea9456f102945f16dfdf93950262c204f8950299a4c84d4b3fc0b2015e834"]=6144, -- v0.4.48 through v0.4.72
  ["e7132f3f8fe4fe9de66704d8727fc1409a8e1714096f164b8a346cfb5cd65147"]=4377, -- v0.4.0
  ["a5b6967afacc0af70b914f08c3e545e7350bf1045c323513352e2ab0bb41d631"]=4807, -- v0.4.7
  ["4624cef4088cd22660f7220ecc5a6529c83d4c7e0b3beb71e0e6ace32b4aa646"]=4856, -- v0.4.29
  ["dbdedd86c36858eab253f6dcd9810f36a007a85a2faf2f1cb70669f6cafa91c6"]=4856, -- v0.4.31
  ["080fcf09b201ff3be22af727d2a229d305ffa6b0edb6c510947006338d737e31"]=6114, -- v0.4.42
  ["882372f2fbd1934d9630fe71f753354883a05d13b3aab912e56249b2c50eb115"]=6135, -- v0.4.45
  ["d2edaad12491419d64ca588b7d1b4e2386921277072bb68e8653903064ddbb06"]=6143, -- v0.4.46
}
local TITLE, PUBLISHER, SLUG = "Dragons Gate World Map", "DGHUD", "dghud-world-map"
local MAX_BYTES = 10 * 1024 * 1024
local INTRO = "world-map-introduced-v1"
local INVALID = "The packaged World Map is missing or invalid."
local STORAGE = "Could not verify the saved map collections."
local UNSAFE = "Could not verify the current map. Keep using the native map."
local DIRECTIONS = {n=1, ne=2, nw=3, e=4, w=5, s=6, se=7, sw=8, up=9, down=10, ["in"]=11, out=12}

local function readPackage(path)
  local lfs=require("character_storage").filesystem()
  if lfs and lfs.symlinkattributes and lfs.symlinkattributes(path, "mode") ~= "file" then return end
  local file = io.open(path, "rb")
  if not file then return end
  local ok, bytes = pcall(file.read, file, MAX_BYTES + 1)
  if file:close() and ok then return bytes end
end

local function verified(hud, path, bytes, digest)
  if hud.adapter and hud.adapter.verifyWorldData then
    return hud.adapter:verifyWorldData(path, bytes, digest)
  end
  return require("sha256").hex(bytes) == digest
end

-- Only the reviewed interchange fields are allowed. In particular a raw export
-- containing an owner, notes or pins is not a release input, even if rehashed.
local HEADER = {format=true,version=true,game=true,zones=true}
local ZONE = {id=true,zone=true,rooms=true,labels=true}
local ROOM = {id=true,x=true,y=true,z=true,name=true,area=true,env=true,flags=true,
  exits=true,walked=true,special=true,falls=true,callouts=true,services=true,water=true,drink=true,altarOf=true}
local LABEL = {id=true,x=true,y=true,z=true,text=true,align=true}
local EDGE = {cmd=true,to=true,guess=true}
local function only(value, allowed)
  if type(value) ~= "table" then return false end
  for key in pairs(value) do if not allowed[key] then return false end end
  return true
end

local function text(value, limit)
  return type(value) == "string" and #value <= limit and value:find("%S") and not value:find("%c")
end

local function hints(values)
  if values == nil then return true end
  if type(values) ~= "table" then return false end
  local count, last = 0, 0
  for key, value in pairs(values) do
    if type(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > 32 or not text(value,80) then return false end
    count, last = count+1, math.max(last,key)
  end
  return count == last
end

local function reviewed(document)
  if not only(document, HEADER) then return false end
  for _, zone in ipairs(document.zones) do
    if not only(zone, ZONE) or not text(zone.zone,160) then return false end
    for _, label in ipairs(zone.labels or {}) do
      if not only(label, LABEL) then return false end
    end
    for _, room in ipairs(zone.rooms) do
      if not only(room, ROOM) or not hints(room.services) or not hints(room.callouts)
          or (room.water ~= nil and type(room.water) ~= "boolean")
          or (room.drink ~= nil and not text(room.drink,120))
          or (room.altarOf ~= nil and not text(room.altarOf,60)) then return false end
      if room.walked ~= nil then
        if type(room.walked) ~= "table" then return false end
        for dir, value in pairs(room.walked) do
          if type(value) ~= "boolean" or not room.exits or room.exits[dir] == nil then return false end
        end
      end
      for _, edge in ipairs(room.special or {}) do
        if not only(edge, EDGE) or (edge.guess ~= nil and edge.guess ~= false) then return false end
      end
    end
  end
  return true
end

local function convert(bytes, digest, options)
  local decode = options.decode or yajl.to_value
  local document = decode(bytes)
  local model, details = Converter.convert(document, {
    artifact_id=digest, json_null=options.json_null or (yajl and yajl.null),
  })
  if not model or not reviewed(document) then return nil, INVALID end
  -- The general importer tolerates damaged input. A reviewed package should
  -- never need to discard a label, command or destination during conversion.
  local stats = details.stats
  if stats.skipped_labels + stats.unknown_directions + stats.invalid_destinations +
      stats.dangling_exits + stats.quarantined_special + stats.ambiguous_special +
      stats.guessed_exits + stats.duplicate_special + stats.fall_exits > 0 then
    return nil, INVALID
  end
  model.provenance.publisher, model.provenance.slug = PUBLISHER, SLUG
  model = Transfer.new():validate(model)
  if not model then return nil, INVALID end
  return model, details
end

local function targets(edges, unique)
  local values, seen = {}, {}
  for _, edge in ipairs(edges) do
    if not unique or not seen[edge.to] then
      values[#values+1], seen[edge.to] = edge.to, true
    end
  end
  if #values == 0 then return end
  table.sort(values)
  return values
end

local function previewData(model, details)
  -- No native measurement: even a temporary label would edit the active map.
  local layout = Layout.place(model.rooms, details.zones)
  local data = {rooms={}, areas={}, labels={}, current=nil}
  local areas, stubs = {}, {}
  for id, zone in ipairs(details.zones) do
    areas[zone.key] = id
    data.areas[tostring(id)] = zone.name
    for index, label in ipairs(layout[zone.key]) do
      data.labels[#data.labels+1] = {area=id, text=label.text, x=label.x, y=label.y, z=label.z,
        width=label.width, height=label.height, align=zone.labels[index].align}
    end
  end
  for _, stub in ipairs(details.stubs) do
    local list = stubs[stub.room] or {}
    list[#list+1] = assert(DIRECTIONS[stub.direction])
    stubs[stub.room] = list
  end
  for _, room in ipairs(model.rooms) do
    local place = details.places[room.id] or {}
    local list = stubs[room.id]
    if list then table.sort(list) end
    local flight,detail,symbol=nil,place.detail,place.symbol
    for _,edge in ipairs(room.special_exits) do
      if require("mapper_model").flight(edge.command) then
        flight=edge.command
        detail=(detail and detail~="" and detail.." · " or "").."Flight "..flight:sub(5)
        symbol=symbol or "↟"
        break
      end
    end
    data.rooms[#data.rooms+1] = {id=room.id, area=areas[room.partition], x=room.x, y=room.y, z=room.z,flight=flight,
      name=room.name ~= "" and room.name or "Room", symbol=symbol,
      falls=details.falls[room.id],detail=Converter.describeFalls(detail,details.falls[room.id]),
      exits=targets(room.exits), special=targets(room.special_exits, true), stubs=list}
  end
  return data
end

-- An empty directory is an exclusive, persistent flag. Never truncate a file,
-- follow an existing marker to write data, or add fields to the shared index.
local function introduction(hud, fs, acknowledge)
  local dir = hud.adapter:mapCollectionDirectory()
  if type(dir) ~= "string" or dir == "" then return nil, STORAGE end
  local path, clean, seen = dir.."/"..INTRO, true, false
  for entry in fs.dir(dir) do
    if entry == INTRO then seen = true
    elseif entry ~= "." and entry ~= ".." and entry ~= "collections.json" then clean = false end
  end
  if seen then
    if (fs.symlinkattributes or fs.attributes)(path, "mode") ~= "directory" then return nil, STORAGE end
    return true
  end
  if not acknowledge then return false, clean end
  if not fs.mkdir(path) then return nil, "Could not save the World Map introduction preference." end
  return true
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

-- The collection index survives upgrades even when an empty marker directory
-- was dropped during migration. A name alone is not evidence of a selection.
local function worldSource(source)
  return source and source.kind == "library" and source.publisher == PUBLISHER and source.slug == SLUG
end

local function busy(hud)
  local auto = hud.automapper
  if not auto or not hud.walker or hud.walker:active() ~= false or hud.walker.expected or auto.pending
      or (auto.queue and next(auto.queue)) or (auto.direction_queue and next(auto.direction_queue))
      or (hud.special_transition and hud.special_transition:pending()) then
    return "Finish moving before switching maps."
  end
  if hud.pending_map_import or (hud.cleanup and (hud.cleanup.busy or hud.cleanup:pending())) then
    return "Finish the current map operation first."
  end
end

local function safety(hud, explicit)
  if hud.started ~= true or hud.update_handoff or hud.map_collection_unsafe or not hud.map_collections then
    return nil, UNSAFE
  end
  if hud:mapperEnabled() ~= true then return nil, "Enable the mapper to use the World Map." end
  if hud.canChangeMap then
    local allowed, reason = hud:canChangeMap()
    if allowed ~= true then return nil, reason or UNSAFE end
  end
  local why=busy(hud)
  if why then return nil,why end
  local manager = hud.map_collections
  local current = manager:active()
  local saved, err = hud.adapter:loadMapCollectionIndex()
  if not current or not saved or err or not same(manager:exportState(), Collections.validate(saved)) then
    return nil, STORAGE
  end
  local source = current.source
  if worldSource(source) and hud.adapter.mapCollectionMarker and hud.adapter:mapCollectionMarker() ~= current.id then
    return nil, UNSAFE
  end
  -- listRooms filters out foreign rooms, so it cannot prove emptiness.
  local rooms, readErr = hud.map.api.getRooms()
  if type(rooms) ~= "table" or readErr then return nil, UNSAFE end
  local count=0
  for id, name in pairs(rooms) do
    count=count+1
    if type(id) ~= "number" or id < 1 or id % 1 ~= 0 or type(name) ~= "string" then return nil, UNSAFE end
    -- Only a player request can leave a mixed/native map. Main saves and
    -- verifies Mudlet's complete binary snapshot before replacing the view.
    if not explicit and not hud.map:isOwned(id) then return nil, UNSAFE end
  end
  if not next(rooms) and current.snapshot and current.snapshot.room_count > 0 then return nil, UNSAFE end
  return current, count == 0, count
end

local function pristine(hud, current)
  if hud.world_new_profile ~= true or #hud.map_collections:list() ~= 1
      or current.source.kind ~= "local_map" or current.forked_from or current.snapshot or current.backup
      or not current.editable or current.name ~= "My Maps" or current.created_at ~= current.updated_at then
    return false
  end
  local api = hud.map.api
  local metadata, err = api.getAllMapUserData()
  if type(metadata) ~= "table" or err then return false end
  for key, value in pairs(metadata) do
    if key ~= "dghud.legacy_room_names_schema" or value ~= "1" then return false end
  end
  local areas, areaErr = api.getAreaTable()
  if type(areas) ~= "table" or areaErr then return false end
  for _, id in pairs(areas) do
    if id ~= -1 then return false end
    local labels, labelErr = api.getMapLabels(id)
    if type(labels) ~= "table" or labelErr or next(labels) then return false end
  end
  return true
end

local function guarded(failure, fn, ...)
  local ok, result, err = pcall(fn, ...)
  if not ok then return nil, failure end
  return result, err
end

local function selectCopy(hud, current, digest, load, reset)
  local source = {kind="library", publisher=PUBLISHER, slug=SLUG, artifact_id=digest}
  local items = hud.map_collections:list()
  local names, found = {}, nil
  for _, item in ipairs(items) do
    names[item.name:lower()] = true
    -- Forks inherit every source field, and names may be changed at any time.
    if not item.forked_from and same(item.source, source) then
      if found then return nil, "Multiple World Map copies match. Choose one under My Maps." end
      found = item
    end
  end
  if found then
    if not found.editable or not found.snapshot then return nil, STORAGE end
    if not reset then
      if current.id == found.id then return found end
      return hud:switchMapCollection(found.id)
    end
  end
  if #items >= 100 then return nil, "There is no room for another map collection." end
  -- Only a new installation needs to decode the bundled file. An existing
  -- editable snapshot is verified by switchMapCollection before loading.
  local model, details = guarded(INVALID, load, hud)
  if not model then return nil, details end
  local name, number = TITLE, 1
  while names[name:lower()] do
    number = number + 1
    name = TITLE.." ("..number..")"
  end
  -- Even a previous revision with the original name may contain local edits.
  -- A different digest always gets a separate, editable working copy.
  local item, err = hud:installMapCollection(name, source, model, details, found and found.id)
  return item, err, true
end

local function refresh(hud, installed, enabling)
  if installed and hud.callAutomapper then hud:callAutomapper("onDisconnect") end
  if enabling then
    -- This applies the current room and redraws the newly enabled panel.
    hud:applyMapperEnabled(false)
  elseif installed and hud.callAutomapper then
    local data = hud.adapter:getGMCP()
    local info = data and data.Room and data.Room.Info
    if hud:mapperEnabled() and info then hud:callAutomapper("onRoom", info) end
  end
  if installed and hud.syncMapSpecialLines then hud:syncMapSpecialLines(true) end
  if installed and hud.refresh then hud:refresh() end
  if hud.presentMapCollections then hud:presentMapCollections() end
end

-- Each instance owns its verified byte cache. Tests can supply an in-memory
-- profile, decoder, file reader and expected digest without touching Mudlet.
local function new(options)
  options = options or {}
  local digest = options.digest or DIGEST
  local previous = options.previous or PREVIOUS
  local verifiedBytes, verifiedPath, areaAt
  local World = {}

  local function load(hud, probe)
    if type(digest) ~= "string" or #digest ~= 64 or not digest:match("^[0-9a-f]+$") then return nil, INVALID end
    local home = (options.home or getMudletHomeDir)()
    if type(home) ~= "string" or home == "" then return nil, INVALID end
    local path = home:gsub("[/\\]+$", "").."/DragonsGateHUD/WorldMap.json"
    local read = options.read or readPackage
    local bytes = read(path)
    if type(bytes) ~= "string" or #bytes == 0 or #bytes > MAX_BYTES then return nil, INVALID end
    if path ~= verifiedPath or bytes ~= verifiedBytes then
      local ok, why = verified(hud, path, bytes, digest)
      if ok ~= true then return nil, why or "The World Map checksum does not match." end
      -- A native verifier may hash the path. Refuse a package changed during verification.
      if hud.adapter and hud.adapter.verifyWorldData and read(path) ~= bytes then return nil, INVALID end
    elseif probe then return true end
    local model, details = convert(bytes, digest, options)
    if not model then return nil, details end
    verifiedBytes, verifiedPath = bytes, path
    return model, details
  end

  -- Only the bundled working copy shares stars across releases. A fork
  -- inherits its parent's metadata but remains a separate personal map.
  function World.favoriteSource(item)
    if not item or item.forked_from or not worldSource(item.source) then return end
    local hash=item.source.artifact_id
    if hash==digest then return "current" end
    if previous[hash] then return "previous" end
  end

  function World.available(hud)
    local available, why = guarded(INVALID, load, hud, true)
    if not available then return false, why end
    return true
  end

  -- Build the game-area index only on review. Recheck the package on each
  -- request, even when we can reuse the index for the same verified digest.
  function World.areaLookup(hud)
    local model = guarded(INVALID, load, hud, areaAt ~= nil)
    if not model then return end
    if not areaAt then
      local areas = {}
      for _, room in ipairs(model.rooms) do areas[room.id] = room.area end
      areaAt = function(id) return areas[id] end
    end
    return areaAt
  end

  function World.preview(hud)
    local model, details = guarded(INVALID, load, hud)
    if not model then return nil, details end
    return guarded(INVALID, previewData, model, details)
  end

  function World.keep(hud)
    return guarded(STORAGE, introduction, hud, options.fs or require("character_storage").filesystem(), true)
  end

  local function activate(hud, current, reset, enabling)
    local item, err, installed = selectCopy(hud, current, digest, reset or load, reset)
    if not item then
      if type(err) ~= "string" then return nil, "Could not open the World Map." end
      return nil, err
    end
    -- The transaction has committed. A UI failure cannot turn it into a failed install.
    local marked, why = World.keep(hud)
    local updated = pcall(refresh, hud, installed, enabling)
    if hud.reportMapTransfer and (not updated or not marked) then
      pcall(hud.reportMapTransfer, hud, why or "World Map loaded. Could not refresh the map display.", true)
    end
    return item
  end

  local function open(hud, reset, enabling)
    local current, err, count = safety(hud, true)
    if not current then return nil, err end
    if reset and current.snapshot and count < current.snapshot.room_count then
      return nil, "The current map looks incomplete. Its saved copy was kept. Check My Maps."
    end
    return activate(hud, current, reset, enabling)
  end

  function World.use(hud)
    return guarded(UNSAFE, open, hud, false)
  end

  -- Reset is explicitly confirmed. Delay layout, mapping the current room and
  -- startup offers until the verified switch succeeds, even after an offline start.
  function World.reset(hud)
    if not hud.started or hud.update_handoff or hud.map_collection_unsafe or not hud.map_collections
        or hud.world_restore_timer then return nil, UNSAFE end
    local why = busy(hud)
    if why then return nil, why end
    -- Validate and decode exactly once, before altering the profile.
    local model, details = guarded(INVALID, load, hud)
    if not model then return nil, details end
    local function fresh() return model, details end
    if hud:mapperEnabled() then return guarded(UNSAFE, open, hud, fresh) end
    local enabled, reason = hud:storeMapperEnabled(true)
    if not enabled then return nil, reason end
    local item, problem = guarded(UNSAFE, function()
      if hud.deferred_restore then hud.deferred_restore() end
      return open(hud, fresh, true)
    end)
    if not item then
      local restored, detail = hud:storeMapperEnabled(false)
      if not restored then return nil, tostring(problem).." "..tostring(detail) end
      return nil, problem
    end
    return item
  end

  local function introduce(hud)
    local seen, clean = introduction(hud, options.fs or require("character_storage").filesystem(), false)
    if seen ~= false then return seen, clean end
    -- Any saved edition (including renamed copies and forks) means the
    -- player already chose. Never switch away from a personal map on login.
    for _, item in ipairs(hud.map_collections:list()) do
      if worldSource(item.source) and item.snapshot and item.snapshot.room_count > 0 then
        return true
      end
    end
    local current, empty = safety(hud)
    if not current then return nil, empty end
    if clean and empty and pristine(hud, current) then
      return activate(hud, current)
    end
    local available, why = World.available(hud)
    if not available then return nil, why end
    local shown, err
    if type(hud.worldPicker) == "function" then
      shown, err = hud:worldPicker(true)
    elseif hud.reportMapTransfer then
      shown, err = hud:reportMapTransfer(TITLE.." is ready. Your current map is still active. "..
        "Try dghud map world preview, dghud map world use or dghud map world keep.", false)
    else return end
    if not shown then return nil, err end
    return World.keep(hud)
  end

  -- Only advance a published, default-named working copy. A fork inherits
  -- its source and a rollback may open a newer map than the current package.
  local function candidate(hud)
    local active=hud.map_collections:active()
    if not active or not worldSource(active.source) or active.forked_from or not active.editable
        or not active.snapshot or active.source.artifact_id==digest then return end
    local minimum=previous[active.source.artifact_id]
    if not minimum or active.snapshot.room_count<minimum then return end
    if active.name~=TITLE and not active.name:match("^"..TITLE.." %([1-9]%d*%)$") then return end
    for _,item in ipairs(hud.map_collections:list()) do
      -- A user who switched back to an earlier copy made a deliberate choice.
      if worldSource(item.source) and item.source.artifact_id==digest then return end
    end
    return active,minimum
  end

  local function updateCopy(hud, active, minimum)
    local current,err,count=safety(hud)
    if not current then return nil,err end
    if current.id~=active.id or not hud.adapter.mapCollectionMarker then return nil,UNSAFE end
    -- Never snapshot a partial native restore over a larger saved map. A
    -- larger live graph is normal when the player explored since the last save.
    if count<math.max(minimum,current.snapshot.room_count) then return nil,UNSAFE end
    return activate(hud,current)
  end

  local function defer(hud, manager, active, minimum)
    local attempts=0
    local function try()
      hud.world_intro_timer=nil
      if not hud.started or hud.update_handoff or hud.map_collections~=manager
          or hud.map_collection_unsafe or not hud:mapperEnabled() or hud.world_update_cancelled then return end
      local current=candidate(hud)
      if not current or current.id~=active.id or current.name~=active.name then return end
      if hud.world_restore_timer or hud.deferred_restore or hud.world_use_timer or hud.world_widgets
          or hud.native_map or hud.large_map_view_id or busy(hud)
          or (hud.view and (hud.view.map_library_visible or hud.view.map_settings_visible)) then
        attempts=attempts+1
        if attempts<16 then hud.world_intro_timer=hud.adapter:schedule(2,try) end
        return
      end
      local item,why=guarded(UNSAFE,updateCopy,hud,current,minimum)
      if hud.reportMapTransfer then
        if item then
          hud:reportMapTransfer("World Map updated. Your previous map and edits are in My Maps under "..active.name..".",false)
        else
          hud:reportMapTransfer("World Map update paused. "..tostring(why or UNSAFE)..
            " Check My Maps or run dghud map world use when ready.",true)
        end
      end
    end
    return hud.adapter:schedule(0.5,try)
  end

  function World.offerUpdate(hud)
    if not hud.started or hud.update_handoff or not hud.character_entry_started
        or not hud.map_collections or hud.map_collection_unsafe or not hud:mapperEnabled()
        or not hud.reportMapTransfer or hud.world_offer_checked then return end
    if candidate(hud) then return end
    local fs=options.fs or require("character_storage").filesystem()
    local prior=false
    for _,item in ipairs(hud.map_collections:list()) do
      if worldSource(item.source) and item.snapshot and item.snapshot.room_count>0 then
        if item.source.artifact_id==digest then return end
        prior=true
      end
    end
    if not prior and not introduction(hud,fs,false) then return end
    local active=hud.map_collections:active()
    if not prior and not (active and active.snapshot and active.snapshot.room_count>0) then return end
    hud.world_offer_checked=true
    local dir=hud.adapter:mapCollectionDirectory()
    if not dir or not fs.mkdir(dir.."/world-map-offered-"..digest) then return end
    return hud:reportMapTransfer("New World Map available. Your current map is unchanged. "..
      "Use dghud map world preview to look or dghud map world use to open a separate copy.",false)
  end

  function World.start(hud)
    if not hud.started or hud.update_handoff or hud:mapperEnabled() ~= true then return end
    local manager = hud.map_collections
    if not manager or hud.map_collection_unsafe or hud.world_intro_timer then return end
    local active,minimum=candidate(hud)
    if active then return defer(hud,manager,active,minimum) end
    return hud.adapter:schedule(0, function()
      hud.world_intro_timer=nil
      if hud.started ~= true or hud.map_collections ~= manager or hud.update_handoff then return end
      local ok, why = guarded(UNSAFE, introduce, hud)
      if not ok and why and why == hud.adapter.mapCheckTimeout and hud.reportMapTransfer then
        hud:reportMapTransfer(why, true)
      end
    end)
  end

  return World
end

local World = new()
World.new = new
return World
