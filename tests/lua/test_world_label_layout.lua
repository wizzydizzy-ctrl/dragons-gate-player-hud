local Layout = require("world_label_layout")

local function room(id, x, y, z, partition)
  return {id = id, x = x, y = y, z = z or 0, partition = partition or "town"}
end

local function label(id, x, y, text, z)
  return {id = id, x = x, y = y, z = z or 0, text = text or "A"}
end

local function town(labels)
  return {key = "town", labels = labels}
end

local function assertClear(rooms, layout)
  for key, labels in pairs(layout) do
    for index, current in ipairs(labels) do
      for _, obstacle in ipairs(rooms) do
        if obstacle.partition == key and obstacle.z == current.z then
          assert(current.x >= obstacle.x + 0.74 or current.x + current.width <= obstacle.x - 0.74
            or current.y <= obstacle.y - 0.74 or current.y - current.height >= obstacle.y + 0.74,
            current.id .. " intersects room " .. obstacle.id)
        end
      end
      for i = 1, index - 1 do
        local other = labels[i]
        if other.z == current.z then
          assert(current.x >= other.x + other.width + 0.49 or current.x + current.width <= other.x - 0.49
            or current.y <= other.y - other.height - 0.49 or current.y - current.height >= other.y + 0.49,
            current.id .. " intersects label " .. other.id)
        end
      end
    end
  end
end

test("native label measurements respect DGHUD horizontal alignment and first-line centering",function()
  local a,b,c=label("a",10,10),label("b",10,20,"one\ntwo"),label("c",10,30)
  a.align,b.align,c.align="left","center","right"
  local calls,removed=0,0
  local measure=Layout.nativeMeasure({
    createMapLabel=function(...) calls=calls+1; eq(select(19,...),true); return 0 end,
    getMapLabel=function() return {Width=6,Height=2} end,
    deleteMapLabel=function(area,id) eq(area,2); eq(id,0); removed=removed+1; return true end,
  },2)
  local result=Layout.place({},{town({a,b,c})},measure).town
  eq(result[1].x,10); eq(result[2].x,7); eq(result[3].x,4)
  eq(result[1].y,11); eq(result[2].y,20.5); eq(result[3].y,31)
  eq(calls,2); eq(removed,2); eq(a.x,10); eq(b.y,20)
end)

test("chart labels retain clear fractional upper-left anchors without changing inputs", function()
  local source = label("square", -3.75, -2.25, "Market", -2)
  local rooms = {room(1, -2, -1, -2), room(2, -5, -4, -2)}
  local zone = town({source})
  local result = Layout.place(rooms, {zone, {key = "empty", labels = {}}})
  local placed = result.town[1]
  eq(placed.x, -3.75)
  eq(placed.y, -2.25)
  eq(placed.z, -2)
  eq(placed.id, "square")
  eq(placed.text, "Market")
  eq(placed.placement, "authored")
  eq(#result.empty, 0)
  assert(placed ~= source)
  eq(source.placement, nil)
  eq(source.width, nil)
  assertClear(rooms, result)
end)

test("chart labels avoid rooms east and south of their native anchor across cell boundaries", function()
  local source = label("market", 3.75, -3.75, "WW")
  local rooms = {room(1, 5, -4)}
  local result = Layout.place(rooms, {town({source})})
  local placed = result.town[1]
  eq(placed.placement, "nearby")
  assert(math.abs(placed.x - source.x) <= 2)
  assert(math.abs(placed.y - source.y) <= 2)
  eq(source.x, 3.75)
  eq(source.y, -3.75)
  eq(rooms[1].x, 5)
  eq(rooms[1].y, -4)
  assertClear(rooms, result)
end)

test("chart labels collide only within their own zone and floor", function()
  local rooms = {room(1, 0, 0, 1), room(2, 0, 0, 0, "forest")}
  local result = Layout.place(rooms, {
    town({label("sign", 0, 0), label("upstairs", 0, 0, "A", 2)}),
    {key = "swamp", labels = {label("sign", 0, 0)}},
    {key = "forest", labels = {label("sign", 0, 0)}},
  })
  eq(result.town[1].placement, "authored")
  eq(result.town[2].placement, "authored")
  eq(result.swamp[1].placement, "authored")
  eq(result.forest[1].placement, "nearby")
  assertClear(rooms, result)
end)

test("chart labels reserve authored positions before relocation and break ties by ID", function()
  local a = label("a", 0, 0)
  local b = label("b", 1, 0)
  local c = label("c", 1, 0)
  local rooms = {room(1, 0, 0), room(2, -1, 0)}
  local forward = {town({a, b, c}), {key = "empty", labels = {}}}
  local backward = {forward[2], town({c, b, a})}
  local first = Layout.place(rooms, forward)
  local second = Layout.place({rooms[2], rooms[1]}, backward)
  eq(first.town[1].placement, "nearby")
  eq(first.town[2].placement, "authored")
  eq(first.town[3].placement, "nearby")
  for index, placed in ipairs(first.town) do
    eq(placed.id, forward[1].labels[index].id)
    eq(second.town[4 - index].id, placed.id)
    eq(second.town[4 - index].x, placed.x)
    eq(second.town[4 - index].y, placed.y)
    eq(second.town[4 - index].placement, placed.placement)
  end
  assertClear(rooms, first)
  assertClear(rooms, second)
end)

test("chart label extents account for wide glyphs and the longest line", function()
  local result = Layout.place({}, {town({
    label("narrow", 0, 0, "ii"),
    label("wide", 0, 5, "MW"),
    label("multiline", 0, 10, "\nMW\n"),
    label("utf8", 0, 20, "界界"),
  })})
  local narrow, wide, multiline, utf8 = result.town[1], result.town[2], result.town[3], result.town[4]
  assert(wide.width > narrow.width)
  eq(multiline.width, wide.width)
  assert(multiline.height > 2 * wide.height)
  eq(utf8.width, wide.width)
  assertClear({}, result)
end)

test("chart labels all receive clear outside positions when the local search is blocked", function()
  local rooms, labels = {}, {}
  for x = -7, 7 do
    for y = -7, 7 do
      rooms[#rooms + 1] = room(#rooms + 1, x, y)
    end
  end
  for i = 1, 24 do
    labels[i] = label(tostring(i), 0, 0, "Spacious\nMarket")
  end
  local result = Layout.place(rooms, {town(labels)})
  eq(#result.town, #labels)
  for i, placed in ipairs(result.town) do
    eq(placed.id, labels[i].id)
    eq(placed.placement, "fallback")
    assert(placed.x > 7.5 or placed.x + placed.width < -7.5
      or placed.y < -7.5 or placed.y - placed.height > 7.5)
  end
  assertClear(rooms, result)
end)
