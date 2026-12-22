local Layout = {font_size=14,label_zoom=26}

local CELL_SIZE = 4
local ROOM_HALF_SIZE = 0.5
local LABEL_MARGIN = 0.25
local FALLBACK_GAP = 0.5
local SEARCH_STEP = 0.25
local SEARCH_RADIUS = 6

-- Mudlet 5.1.2 TMap measures a QFont in logical pixels and divides
-- the bounds by the label creation zoom. T2DMap uses those map units when
-- noScaling is false. Estimate the glyph advances at 96 DPI and allow for
-- wide glyphs, font fallback and the extra height of multiline text.
local EM = Layout.font_size * (96 / 72) / Layout.label_zoom
local function textExtent(text)
  local widest, lines = 0, 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local width = 0
    -- Match ASCII bytes and UTF-8 leading bytes. Continuation bytes do not
    -- represent additional glyphs. Non-ASCII glyphs get the wide allowance.
    for glyph in line:gmatch("[%z\1-\127\192-\255]") do
      if glyph == " " then
        width = width + 0.4
      elseif glyph:byte() >= 192 or glyph:match("[MmWw@%%&]") then
        width = width + 1.2
      else
        width = width + 0.85
      end
    end
    widest = math.max(widest, width)
    lines = lines + 1
  end
  return (widest + 0.25) * EM, (1.4 * lines + 0.15) * EM
end

local nearby = {}
local steps = SEARCH_RADIUS / SEARCH_STEP
for dx = -steps, steps do
  for dy = -steps, steps do
    local distance = dx * dx + dy * dy
    if distance > 0 and distance <= steps * steps then
      nearby[#nearby + 1] = {dx = dx * SEARCH_STEP, dy = dy * SEARCH_STEP, distance = distance}
    end
  end
end
table.sort(nearby, function(a, b)
  if a.distance ~= b.distance then return a.distance < b.distance end
  if math.abs(a.dx) ~= math.abs(b.dx) then return math.abs(a.dx) < math.abs(b.dx) end
  if a.dy ~= b.dy then return a.dy > b.dy end
  return a.dx > b.dx
end)

local function cell(coordinate)
  return math.floor(coordinate / CELL_SIZE)
end

local function reserve(floor, box)
  floor.left = math.min(floor.left, box.left)
  floor.right = math.max(floor.right, box.right)
  floor.bottom = math.min(floor.bottom, box.bottom)
  floor.top = math.max(floor.top, box.top)
  for x = cell(box.left), cell(box.right) do
    local column = floor.cells[x]
    if not column then
      column = {}
      floor.cells[x] = column
    end
    for y = cell(box.bottom), cell(box.top) do
      local bucket = column[y]
      if not bucket then
        bucket = {}
        column[y] = bucket
      end
      bucket[#bucket + 1] = box
    end
  end
end

local function overlaps(floor, box)
  for x = cell(box.left), cell(box.right) do
    local column = floor.cells[x]
    if column then
      for y = cell(box.bottom), cell(box.top) do
        local bucket = column[y]
        if bucket then
          for _, other in ipairs(bucket) do
            if box.left < other.right and box.right > other.left
              and box.bottom < other.top and box.top > other.bottom then
              return true
            end
          end
        end
      end
    end
  end
  return false
end

local function setLabelBox(box, label, x, y)
  -- T2DMap draws from the top-left anchor, with screen Y inverted.
  box.left = x - LABEL_MARGIN
  box.right = x + label.width + LABEL_MARGIN
  box.bottom = y - label.height - LABEL_MARGIN
  box.top = y + LABEL_MARGIN
end

local function tryAnchor(floor, label, box, x, y, placement)
  setLabelBox(box, label, x, y)
  if overlaps(floor, box) then return false end
  label.x, label.y, label.placement = x, y, placement
  reserve(floor, box)
  return true
end

local function placeNearby(floor, label)
  local box = {}
  for _, offset in ipairs(nearby) do
    if tryAnchor(floor, label, box, label.x + offset.dx, label.y + offset.dy, "nearby") then
      return
    end
  end
end

local function placeOutside(floor, label)
  -- Move the padded box past the closest side of the occupied bounds.
  -- Updating those bounds gives each fallback a clear position in one step,
  -- even if every label in the zone starts with the same anchor.
  local box = {}
  setLabelBox(box, label, label.x, label.y)
  local north = math.max(0, floor.top - box.bottom + FALLBACK_GAP)
  local south = math.max(0, box.top - floor.bottom + FALLBACK_GAP)
  local east = math.max(0, floor.right - box.left + FALLBACK_GAP)
  local west = math.max(0, box.right - floor.left + FALLBACK_GAP)
  local distance = math.min(north, south, east, west)
  if distance == north then
    label.y = label.y + north
  elseif distance == south then
    label.y = label.y - south
  elseif distance == east then
    label.x = label.x + east
  else
    label.x = label.x - west
  end
  label.placement = "fallback"
  setLabelBox(box, label, label.x, label.y)
  reserve(floor, box)
end

-- Measure using the same renderer as the final labels. A temporary label is
-- never saved, and lives only for the synchronous measurement on import.
function Layout.nativeMeasure(api, area)
  if not (area and api.getMapLabel and api.deleteMapLabel and api.createMapLabel) then return end
  local cache = {}
  return function(text)
    if not cache[text] then
      local id = api.createMapLabel(area, text, 0, 0, 0, 235,207,153,22,30,26,
        Layout.label_zoom,Layout.font_size,false,false,"",255,0,true)
      if type(id) ~= "number" or id < 0 then return end
      local ok, bounds = pcall(api.getMapLabel, area, id)
      assert(api.deleteMapLabel(area, id), "Could not retire a temporary chart label")
      if not ok or not bounds or not (bounds.Width > 0 and bounds.Height > 0) then return end
      cache[text] = {bounds.Width, bounds.Height}
    end
    return cache[text][1], cache[text][2]
  end
end

-- Accepts the converted room and zone arrays, with room and label X/Y in
-- the same final map coordinates. Zone keys and label IDs within a zone are
-- unique and Z is integral. Returns layout[zone.key] as an array in original
-- label order with id, text, native x/y/z, estimated width/height (map units),
-- and placement (authored, nearby or fallback). Inputs are read-only.
function Layout.place(rooms, zones, measure)
  local layout, floorsByZone = {}, {}
  for _, zone in ipairs(zones) do
    local floors = {}
    layout[zone.key], floorsByZone[zone.key] = {}, floors
    for _, label in ipairs(zone.labels) do
      if not floors[label.z] then
        floors[label.z] = {cells = {}, left = math.huge, right = -math.huge, bottom = math.huge, top = -math.huge}
      end
    end
  end
  for _, room in ipairs(rooms) do
    local floors = floorsByZone[room.partition]
    local floor = floors and floors[room.z]
    if floor then
      reserve(floor, {
        left = room.x - ROOM_HALF_SIZE, right = room.x + ROOM_HALF_SIZE,
        bottom = room.y - ROOM_HALF_SIZE, top = room.y + ROOM_HALF_SIZE,
      })
    end
  end

  for _, zone in ipairs(zones) do
    local floors = floorsByZone[zone.key]
    local labels = layout[zone.key]
    local ordered = {}
    for index, source in ipairs(zone.labels) do
      local width, height
      if measure then width, height = measure(source.text) end
      if not width or not height then width, height = textExtent(source.text) end
      -- DGHUD anchors the first line at its vertical midpoint. Native
      -- labels start at the upper left of the entire block.
      local x, y = source.x, source.y
      if source.align then
        local _, breaks = source.text:gsub("\n", "")
        y = y + height / (2 * (breaks + 1))
        if source.align == "center" then x = x - width / 2
        elseif source.align == "right" then x = x - width end
      end
      local label = {id = source.id, text = source.text, x = x, y = y, z = source.z,
        width = width, height = height}
      labels[index], ordered[index] = label, label
    end
    table.sort(ordered, function(a, b) return a.id < b.id end)

    -- Give clear authored anchors priority over any relocated labels.
    for _, label in ipairs(ordered) do
      tryAnchor(floors[label.z], label, {}, label.x, label.y, "authored")
    end
    for _, label in ipairs(ordered) do
      if not label.placement then placeNearby(floors[label.z], label) end
    end
    -- Reserve the outside space only after all nearby placements are known.
    for _, label in ipairs(ordered) do
      if not label.placement then placeOutside(floors[label.z], label) end
    end
  end
  return layout
end

return Layout
