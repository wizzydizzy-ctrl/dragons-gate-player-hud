local Chart = require("world_import")
local Transfer = require("map_transfer")

local function room(id, x, y)
  return {id = id, name = "Synthetic Room", x = x, y = y, z = 2, env = "Indoors", flags = {}}
end

local function zone(id, rooms, labels)
  return {id = id, zone = "Practice Grounds", rooms = rooms, labels = labels}
end

local function chart(zones)
  return {format = "dghud-world", version = 1, game = "dragons-gate", zones = zones}
end

local function reject(source, message)
  local value, err = Chart.convert(source)
  eq(value, nil)
  assert(err:find(message, 1, true), err)
end

test("DGHUD chart preserves canonical rooms and directed cross-zone exits through MapTransfer", function()
  local one, two = room("17", 3, -4), room(21, 3, -4)
  one.area, two.area = 1, 1.0
  one.exits = {north = 21, southwest = "21", up = 21, ["in"] = 21}
  two.exits = {east = 17}
  one.flags = {"lit", "safe", "lit"}
  local first, second = zone("east", {one}), zone("west", {two})
  local map, metadata = Chart.convert(chart({second, first}), {artifact_id = "local:synthetic"})
  assert(map, metadata)
  local validated = assert(Transfer.new():validate(map))
  local converted = validated.rooms[1]
  eq(converted.id, 17)
  eq(converted.x, 9)
  eq(converted.y, 12)
  eq(converted.z, 2)
  eq(converted.name, "Synthetic Room")
  eq(converted.environment, "Indoors")
  eq(table.concat(converted.flags, ","), "lit,safe")
  eq(converted.partition, "dghud:east")
  eq(converted.area, "1")
  eq(validated.rooms[2].area, "1")
  eq(validated.rooms[2].partition, "dghud:west")
  local directions = {}
  for _, edge in ipairs(converted.exits) do
    directions[#directions + 1] = edge.direction
    eq(edge.to, 21)
  end
  eq(table.concat(directions, ","), "in,n,sw,up")
  eq(#validated.rooms[2].exits, 1)
  eq(validated.rooms[2].exits[1].direction, "e")
  eq(validated.rooms[2].exits[1].to, 17)
  eq(validated.provenance.artifact_id, "local:synthetic")
  eq(validated.provenance.verified, false)
  eq(metadata.stats.ordinary_exits, 5)
  eq(metadata.stats.zones, 2)
  eq(metadata.stats.rooms, 2)
  eq(metadata.zones[1].display_name, "Practice Grounds [dghud:east]")
  eq(metadata.zones[2].display_name, "Practice Grounds [dghud:west]")
  local _, reordered = Chart.convert(chart({first, second}))
  eq(reordered.zones[1].display_name, metadata.zones[1].display_name)
  eq(reordered.zones[2].display_name, metadata.zones[2].display_name)
  eq(one.id, "17")
  eq(one.y, -4)
  eq(one.exits.southwest, "21")
end)

test("DGHUD chart keeps mixed game areas in one import partition and falls back to unknown", function()
  local null = "synthetic-null"
  local rooms = {room(1, 1, 0)}
  local areas = {
    {value = "Practice Grounds", expected = "Practice Grounds"},
    {value = 0, expected = "0"},
    {value = 4294967296, expected = "4294967296"},
    {value = null, expected = "unknown"},
    {value = -1, expected = "unknown"},
    {value = 1.5, expected = "unknown"},
    {value = math.huge, expected = "unknown"},
    {value = 9007199254740992, expected = "unknown"},
    {value = "bad\narea", expected = "unknown"},
    {value = string.rep("a", 161), expected = "unknown"},
  }
  for index, entry in ipairs(areas) do
    local source = room(index + 1, index + 1, 0)
    source.area = entry.value
    rooms[#rooms + 1] = source
  end
  local map, metadata = Chart.convert(chart({zone("one", rooms)}), {json_null = null})
  assert(map, metadata)
  local validated = assert(Transfer.new():validate(map))
  eq(validated.rooms[1].area, "unknown")
  for index, entry in ipairs(areas) do
    eq(validated.rooms[index + 1].area, entry.expected)
    eq(validated.rooms[index + 1].partition, metadata.zones[1].key)
  end
end)

test("DGHUD chart counts null stubs, unknown directions and invalid or dangling links", function()
  local null = {}
  local one = room(1, 0, 0)
  one.exits = {north = null, east = 900, south = "0001", unknown = 1, e = 1, down = "2"}
  local map, metadata = Chart.convert(chart({zone("one", {one, room(2, 2, 0)})}), {json_null = null})
  assert(map, metadata)
  eq(#map.rooms[1].exits, 1)
  eq(map.rooms[1].exits[1].direction, "down")
  eq(map.rooms[1].exits[1].to, 2)
  eq(metadata.stats.unexplored_exits, 1)
  eq(metadata.stats.unknown_directions, 2)
  eq(metadata.stats.invalid_destinations, 1)
  eq(metadata.stats.dangling_exits, 1)
end)

test("DGHUD chart quarantines special commands and removes every ambiguous link from its source", function()
  local one, two, three = room(1, 0, 0), room(2, 1, 0), room(3, 2, 0)
  one.special = {
    {cmd = "go blue arch", to = 3}, {cmd = " GO  Blue Arch ", to = "3"},
    {cmd = "go red arch", to = 2}, {cmd = "GO RED ARCH", to = 3},
    {cmd = "go glass arch", to = 2}, {cmd = "go glass arch", to = 999},
    {cmd = "go missing arch", to = 999}, {cmd = "go broken arch", to = "2.0"},
    {cmd = "fall", to = 3}, {cmd = "enter gate", to = 3},
    {cmd = "go gate;;quit", to = 3}, {cmd = "go gate\nquit", to = 3},
    {cmd = "go\tgate", to = 3}, {cmd = "go gate2", to = 3},
    {cmd = "go", to = 3}, {to = 3}, {cmd = "go guessed arch", to = 3, guess = true},
  }
  two.special = {{cmd = "go red arch", to = 1}}
  one.exits = {east = 2}
  local map, metadata = Chart.convert(chart({zone("one", {one, two}), zone("two", {three})}))
  assert(map, metadata)
  local validated = assert(Transfer.new():validate(map))
  eq(#validated.rooms[1].exits, 1)
  eq(#validated.rooms[1].special_exits, 2)
  eq(validated.rooms[1].special_exits[1].command, "go blue arch")
  eq(validated.rooms[1].special_exits[1].to, 3)
  eq(validated.rooms[1].special_exits[2].command, "go gate2")
  eq(validated.rooms[2].special_exits[1].command, "go red arch")
  eq(#validated.rooms[3].special_exits, 0)
  eq(metadata.stats.special_exits, 3)
  eq(metadata.stats.fall_exits, 1)
  eq(metadata.stats.guessed_exits, 1)
  eq(metadata.stats.ambiguous_special, 4)
  eq(metadata.stats.quarantined_special, 6)
  eq(metadata.stats.duplicate_special, 1)
  eq(metadata.stats.dangling_exits, 1)
  eq(metadata.stats.invalid_destinations, 1)
end)

test("DGHUD chart returns separate validated labels with fractional coordinates and flipped Y", function()
  local labels = {
    {id = "a", text = "Practice\nGrounds", x = 1.25, y = -3.5, z = 2, rot = 180},
    {id = "b", text = "Control\tCharacters", x = 1, y = 0, z = 2},
    {id = "c", text = "Invalid coordinates", x = math.huge, y = 0, z = 0},
    {id = "d", text = "Duplicate", x = 1, y = 0, z = 2},
    {id = "d", text = "Other duplicate", x = 2, y = 0, z = 2},
  }
  local map, metadata = Chart.convert(chart({zone("one", {room(1, 0, 0)}, labels)}))
  assert(map, metadata)
  eq(map.labels, nil)
  eq(metadata.stats.labels, 1)
  eq(metadata.stats.skipped_labels, 4)
  local label = metadata.zones[1].labels[1]
  eq(label.id, "a")
  eq(label.text, "Practice\nGrounds")
  eq(label.x, 3.75)
  eq(label.y, 10.5)
  eq(label.z, 2)
  eq(label.rot, nil)
end)

test("DGHUD chart rejects the wrong header, sparse structures and oversized lists", function()
  local source = chart({zone("one", {room(1, 0, 0)})})
  source.version = "1"
  reject(source, "version 1")
  source.version, source.game = 1, "other"
  reject(source, "version 1")
  reject(chart({[2] = zone("one", {room(1, 0, 0)})}), "zones must be")
  reject(chart({zone("one", {[3] = room(1, 0, 0)})}), "rooms must be")
  reject(chart({zone("one", {[20001] = room(1, 0, 0)})}), "room limit")
  reject(chart({zone("one", {room(1, 0, 0)}, {[5001] = {}})}), "labels must be")
  local one = room(1, 0, 0)
  one.flags = {[2] = "lit"}
  reject(chart({zone("one", {one})}), "flags must be")
  one.flags, one.special = {}, {[257] = {cmd = "go arch", to = 1}}
  reject(chart({zone("one", {one})}), "special exits must be")
  one.special, one.exits = nil, {[1] = 1}
  reject(chart({zone("one", {one})}), "invalid or oversized exit object")
end)

test("DGHUD chart rejects invalid IDs, duplicate zones and coordinate collisions", function()
  for _, id in ipairs({0, -1, 1.5, 1000000000, math.huge, "1e2", "01", "1.0", " 1"}) do
    reject(chart({zone("one", {room(id, 0, 0)})}), "invalid canonical room ID")
  end
  reject(chart({zone("one", {room(1, 0, 0)}), zone("two", {room("1", 0, 0)})}), "duplicate canonical")
  reject(chart({zone("one", {room(1, 0, 0)}), zone("one", {room(2, 0, 0)})}), "duplicate ID")
  reject(chart({zone("one", {room(1, 0, 0), room(2, 0, 0)})}), "collides")
  reject(chart({zone("one", {room(1, 0, 1000001)})}), "invalid room coordinates")
  local map = assert(Chart.convert(chart({zone("one", {room(999999999, 0, 0)})})))
  eq(map.rooms[1].id, 999999999)
end)

test("only bounded vertical flight commands survive conversion and native validation",function()
  local a,b=room(1,0,0),room(2,1,0)
  a.special={{cmd="fly up 20",to=2},{cmd="fly down 0",to=2},{cmd="fly up 100",to=2},
    {cmd="fly up 1;look",to=2},{cmd="fly east 20",to=2},{cmd="fly up",to=2}}
  local model,meta=Chart.convert(chart({zone("sky",{a,b})}))
  assert(model,meta)
  eq(meta.stats.quarantined_special,5)
  eq(meta.stats.special_exits,1)
  assert(Transfer.new():validate(model))
  model.rooms[1].special_exits[1].command="fly up 1;quit"
  eq(Transfer.new():validate(model),nil)
end)
