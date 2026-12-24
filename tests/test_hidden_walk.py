"""Replay hidden passages on complete routes in the packaged World Map."""
from collections import deque
import json
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


def route(origin, destination):
    world = json.loads((ROOT / "data" / "WorldMap.json").read_bytes())
    rooms = {int(r["id"]): r for zone in world["zones"] for r in zone["rooms"]}
    queue, seen = deque([(origin, [])]), {origin}
    while queue:
        current, path = queue.popleft()
        if current == destination:
            return path
        room = rooms[current]
        edges = list(room.get("exits", {}).items())
        edges.extend((edge["cmd"], edge["to"]) for edge in room.get("special", []))
        for command, target in edges:
            if target and int(target) not in seen:
                seen.add(int(target))
                queue.append((int(target), path + [(command, int(target))]))
    raise AssertionError("Destination missing or disconnected")


REPLAY = r"""
package.path = './src/?.lua;'..package.path
local Walker = require('world_walker')
local pending, sent, current = nil, {}, route.rooms[1]
local adapter = {}
function adapter:confirmedRoom() return current end
function adapter:validateStep(origin,to,command)
  for i,c in ipairs(route.commands) do
    if route.rooms[i]==origin then return c==command and route.rooms[i+1]==to end
  end
end
function adapter:sendCommand(command,generated)
  assert(generated)
  sent[#sent+1]=command
  return true
end
function adapter:schedule(delay,fn)
  assert(not pending)
  pending={delay=delay,fn=fn}
  return 1
end
function adapter:cancelTimer(id) assert(id==1); pending=nil end
local function advance(seconds)
  local old=assert(pending)
  pending=nil
  assert(old.delay>=seconds)
  old.fn()
end
local w=Walker.new(adapter)
assert(w:start(route))
local crossing=route.commands[1]
assert(sent[1]==crossing)
w:onLine("I don't see what you are referring to.",false,crossing)
for attempt=1,attempts do
  advance(attempt==1 and 0 or 5)
  assert(sent[attempt+1]=="search room for "..crossing:sub(4))
  w:onLine("You search the area thoroughly.")
  w:onLine("")
  w:onLine(attempt==attempts and result or "You find nothing.")
  w:onRoundtime(5)
  w:onLine("[5 sec. delay]")
  w:onLine(">")
  assert(#sent==attempt+1)
  w:onRoundtime(0)
end
advance(5)
for i,command in ipairs(route.commands) do
  assert(sent[#sent]==command and w.expected==route.rooms[i+1])
  current=route.rooms[i+1]
  assert(w:onRoom(current))
  if i<#route.commands then advance(0) end
end
assert(current==route.rooms[#route.rooms] and not w:active() and not pending)
assert(#sent==#route.commands+attempts+1)
"""


class HiddenWalkTest(unittest.TestCase):
    def check_walk(self, start, destination, crossing, result):
        path = route(start, destination)
        self.assertEqual(path[0], crossing)
        ids = [start] + [target for _, target in path]
        commands = [cmd for cmd, _ in path]
        for attempt in (1, 2, 3):
            with self.subTest(found_on=attempt):
                source = (
                    'local route={rooms={' + ','.join(map(str, ids)) + '},commands={'
                    + ','.join(map(json.dumps, commands)) + '}}\n'
                    + f'local attempts,result={attempt},{json.dumps(result)}\n'
                    + REPLAY
                )
                check = subprocess.run(["lua", "-"], input=source, cwd=ROOT, text=True, capture_output=True)
                self.assertEqual(check.returncode, 0, check.stderr)

    def test_wraith_rim_to_alchemy_shop(self):
        self.check_walk(5891, 8326, ("go shaft", 7163), "  You find a dark shaft.")

    def test_thicket_to_treehaven(self):
        self.check_walk(2678, 2805, ("go path", 2680), "  You find a path.")
