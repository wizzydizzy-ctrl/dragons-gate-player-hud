-- Also runnable with lua5.1 tests/lua/test_roll_history.lua from the repo root.
local standalone = type(test) ~= "function"
if standalone then package.path = "src/?.lua;"..package.path end
local total, failed = 0, 0
local test = test or function(name, fn)
  total = total+1
  local ok, err = pcall(fn)
  if not ok then failed = failed+1 end
  print((ok and "ok " or "not ok ")..total.." - "..name..(ok and "" or "\n  "..tostring(err)))
end
local eq = eq or function(actual, expected)
  if actual ~= expected then error("expected "..tostring(expected)..", got "..tostring(actual), 2) end
end
local History = require("roll_history")
local root = (package.config or ""):sub(1,1) == "\\" and "C:/profiles" or "/profiles"
local function paths(prefix)
  local home = prefix.."/Test Profile"
  local base = home.."/DGHUDData"
  local path = base.."/roll-history.tsv"
  return home, base, path, path..".tmp"
end
local home, base, path, temp = paths(root)
local line = "Usil Elf\tRuneMage\tstats\t45678912345\tINT CON WIL\n"
local pool = "Oog-ra\tFighter\tpool\t99988554431\t\n"
local function record()
  return {race="Usil Elf", class="RuneMage", kind="stats", values="45678912345", primes="INT CON WIL"}
end
local function rejected(value, err)
  eq(value, nil)
  assert(type(err) == "string" and err ~= "" and not err:find(home,1,true), "expected a safe error")
end

-- No profile or installed LuaFileSystem needed. Track the exact paths, data
-- and read sizes, including failure paths that are hard to force on disk.
local function fixture(fn, prefix)
  local root = prefix or root
  local home, base, path, temp = paths(root)
  local function staging(p) return p == temp or p == temp..".2" end
  local oldFs, oldHome, oldIo, oldOs = lfs, getMudletHomeDir, io, os
  local f = {modes={[root]="directory",[home]="directory"}, files={}, reads=0, opens=0,
    writes=0, closes=0, renames=0, removes=0}
  getMudletHomeDir = function() return home.."/" end
  lfs = {}
  function lfs.symlinkattributes(p, key)
    if f.fault == "inspect" then error(home) end
    if f.fault == "denied" and p == path then return nil,"No such file or directory",13 end
    local mode = f.modes[p] or (f.files[p] and "file")
    if not mode then return nil,"missing",2 end
    if key == "mode" then return mode end
    if key == "size" then return f.size or #f.files[p] end
    if key == "nlink" then return f.links or 1 end
    error("unexpected inspection")
  end
  function lfs.mkdir(p)
    eq(p, base)
    if f.fault == "mkdir" then return nil,home end
    f.modes[p] = "directory"
    return true
  end
  io = {}
  function io.open(p, how)
    f.opens = f.opens+1
    assert(p == path or staging(p))
    if f.fault == "open" or (f.fault == "stageOpen" and staging(p)) then return nil,home end
    if how == "wb" then assert(staging(p)); f.files[p] = ""
    elseif how == "ab" then eq(p,path); f.files[p] = f.files[p] or ""
    else eq(how,"rb"); eq(p,path); assert(f.files[p]) end
    return {
      read=function(_, n)
        f.reads = f.reads+1
        assert(type(n) == "number" and n > 0 and n <= 1440001, "unbounded read")
        if f.fault == "read" then error(home) end
        if f.fault == "short" then return f.files[p]:sub(1,-2) end
        if f.fault == "swap" then f.modes[path] = "link" end
        return f.files[p]:sub(1,n)
      end,
      write=function(_, bytes)
        f.writes = f.writes+1
        if f.fault == "write" then error(home) end
        if f.fault == "partial" then f.files[p] = f.files[p]..bytes:sub(1,9); return nil,home end
        f.files[p] = f.files[p]..bytes
        return true
      end,
      flush=function()
        if f.fault == "flush" then return nil,home end
        return true
      end,
      close=function()
        f.closes = f.closes+1
        if f.fault == "close" or (f.fault == "stageClose" and p == temp) then error(home) end
        return true
      end
    }
  end
  os = {}
  function os.rename(source, target)
    assert(staging(source)); eq(target,path)
    f.renames = f.renames+1
    if f.fault == "rename" then return nil,home end
    f.files[path], f.files[source] = f.files[source], nil
    return true
  end
  function os.remove(p)
    assert(staging(p)); f.removes = f.removes+1; f.files[p] = nil
    return true
  end
  local ok, err = pcall(fn, f, History.new(base))
  lfs, getMudletHomeDir, io, os = oldFs, oldHome, oldIo, oldOs
  if not ok then error(err,0) end
end

test("roll history round-trips the original five fields, oldest first, across restarts", function()
  fixture(function(f, store)
    eq(#assert(store:load()),0); eq(f.modes[base],nil); eq(f.opens,0)
    local r = record()
    r.name, r.chat, r.path = "Private Name", "private message", "/outside"
    eq(store:append(r),true)
    eq(store:append({race="Oog-ra",class="Fighter",kind="pool",values="99988554431",primes=""}),true)
    eq(f.files[path],line..pool); eq(f.reads,0)
    local rows = assert(History.new(base):load())
    eq(#rows,2)
    for k,v in pairs(record()) do eq(rows[1][k],v) end
    eq(rows[1].name,nil); eq(rows[1].chat,nil); eq(rows[1].path,nil)
    eq(rows[2].race,"Oog-ra"); eq(rows[2].kind,"pool"); eq(rows[2].primes,"")
    rows[1].values = "changed"
    eq(assert(store:load())[1].values,r.values)
    eq(f.opens,f.closes)
  end)
end)

test("roll history keeps old rows, optional Fit and anonymous sessions through repair", function()
  fixture(function(f, store)
    local r=record()
    assert(store:append(r))
    r.fit=9; assert(store:append(r))
    r.fit=4; r.session="123456"; assert(store:append(r))
    r.kind="pool"; rejected(store:append(r)); r.fit=nil; assert(store:append(r))
    r.kind="stats"
    for _,bad in ipairs({0,10,1.5,"6","Great",true}) do r.fit=bad; rejected(store:append(r)) end
    r.fit=nil
    for _,bad in ipairs({"","abc","1\t2",string.rep("1",17),123}) do r.session=bad; rejected(store:append(r)) end
    f.files[path]=f.files[path]..line:gsub("\n","\t0\n")..pool:gsub("\n","\t6\n")..line:gsub("\n","\t5\tbad\n").."torn"
    assert(store:append(record()))
    local rows=assert(History.new(base):load())
    eq(#rows,5); eq(rows[1].fit,nil); eq(rows[1].session,nil)
    eq(rows[2].fit,9); eq(rows[3].fit,4); eq(rows[3].session,"123456")
    eq(rows[4].kind,"pool"); eq(rows[4].fit,nil); eq(rows[4].session,"123456")
    eq(rows[5].fit,nil)
  end)
end)

test("roll history accepts the creator's Assassin profession and all creator races", function()
  fixture(function(f, store)
    local r = record()
    r.class, r.primes = "Assassin", "DEX AGI PER"
    local races = {"Anthian","Arachnian","Drag-al","Dragon","Fir Elf","San Elf","Usil Elf",
      "Frontacian","Flerian","Go-blin-al","Hithual","Human","Leuian","Monitanian",
      "Oog-ra","Penthanian","Psycian","Secian","Thugian"}
    for _,name in ipairs(races) do r.race = name; assert(store:append(r)) end
    for _,class in ipairs({"Fighter","Cleric","Bard","Thief","Barbarian","Forester","RuneMage","Psion"}) do
      r.class, r.primes = class, ""
      assert(store:append(r))
    end
    local rows = assert(store:load())
    eq(#rows,#races+8)
    for i,name in ipairs(races) do
      eq(rows[i].race,name); eq(rows[i].class,"Assassin"); eq(rows[i].primes,"DEX AGI PER")
    end
  end)
end)

test("roll history loads without package.config and verifies both profile path formats", function()
  local config, loaded = package.config, package.loaded.roll_history
  package.config, package.loaded.roll_history = nil, nil
  local ok, err = pcall(function()
    local module = require("roll_history")
    for _,prefix in ipairs({"/profiles", "C:/profiles"}) do
      fixture(function(f)
        local home, base, path = paths(prefix)
        if prefix:sub(2,2) == ":" then
          home = home:gsub("/", "\\")
          base = home.."/DGHUDData"
          getMudletHomeDir = function() return home end
        end
        local store = module.new(base)
        assert(store:append(record())); eq(f.files[path],line)
        eq(assert(store:load())[1].class,"RuneMage")
        getMudletHomeDir = function() return prefix.."/Other" end
        rejected(store:append(record()))
      end, prefix)
    end
  end)
  package.config, package.loaded.roll_history = config, loaded
  if not ok then error(err,0) end
end)

test("roll history validates labels, values and prime tokens before any file access", function()
  fixture(function(f, store)
    rejected(store:append(nil)); rejected(store:append(false))
    rejected(store:append(setmetatable({}, {__index=function() error("unexpected lookup") end})))
    for field, bad in pairs({
      race={"", "Unknown", "Some Player", "Fighter", "Usil Elf\n", "Human\0", "../Human", string.rep("A",41)},
      class={"unknown", "Human", "Private Message", "RuneMage\t", "RuneMage2", string.rep("B",41)},
      kind={"other", "Stats", "stats\n", {}},
      values={"", "4567891234", "456789123456", "45678902345", "4567891234x", 45678912345},
      primes={"INT CON WIL ", "INT  WIL", "INT\tWIL", "INT INT", "INT BAD", "INT\nCON", "int", false}
    }) do
      local r = record(); r[field] = nil; rejected(store:append(r))
      for _,v in ipairs(bad) do r[field] = v; rejected(store:append(r)) end
    end
    eq(f.opens,0); eq(f.modes[base],nil)
    local r = record(); r.race="Go-blin-Al"; r.class="SwordCleric"; r.primes="STR DEX"
    assert(store:append(r))
    eq(assert(store:load())[1].class,"SwordCleric")
  end)
end)

test("roll history skips corrupt and torn rows without executing or joining them", function()
  fixture(function(f, store)
    assert(store:append(record()))
    local bad = "error('never execute')\n"..string.rep("x",100000).."\n"..
      line:gsub("Usil Elf","Some Player")..line:gsub("RuneMage","Unknown")..
      line:gsub("stats","chat")..line:gsub("456","000")..line:gsub("INT","NOT")..
      line:gsub("\n","\tPrivate Name\n")
    f.files[path] = line..bad..pool..line:sub(1,-2)
    local rows = assert(store:load())
    eq(#rows,2); eq(rows[1].kind,"stats"); eq(rows[2].kind,"pool")
    eq(f.renames,0)
    assert(store:append(record()))
    eq(f.files[path],line..pool..line); eq(f.files[temp],nil)
    f.fault = "partial"; rejected(store:append(record()))
    f.fault = nil; assert(store:append(record()))
    eq(f.files[path],line..pool..line..line)
  end)
end)

test("roll history rejects traversal, arbitrary destinations and another profile", function()
  fixture(function(f, store)
    getMudletHomeDir = nil
    for _,bad in ipairs({false, {}, "", "DGHUDData", "profile/DGHUDData", "/DGHUDData",
      home, base.."/file", base..".bak", home.."/../DGHUDData", home.."/./DGHUDData",
      home.."//DGHUDData", home.."\\..\\other/DGHUDData", home.."\0/DGHUDData", home.."\n/DGHUDData"}) do
      local unsafe = History.new(bad)
      rejected(unsafe:load()); rejected(unsafe:append(record()))
    end
    getMudletHomeDir = function() return root.."/Other" end
    rejected(store:load()); rejected(store:append(record()))
    eq(f.opens,0); eq(f.modes[base],nil)
  end)
end)

test("roll history rechecks ancestors, file type, links and inspection failures", function()
  fixture(function(f, store)
    assert(store:append(record()))
    for _,p in ipairs({root, home, base, path}) do
      local old = f.modes[p]; f.modes[p] = "link"
      rejected(store:load()); rejected(store:append(record()))
      f.modes[p] = old
    end
    f.modes[path] = "directory"; rejected(store:append(record())); f.modes[path] = nil
    f.links = 2; rejected(store:load()); rejected(store:append(record())); f.links = nil
    for _,fault in ipairs({"inspect","denied"}) do
      f.fault = fault; rejected(store:load()); rejected(store:append(record()))
    end
    lfs = {}; rejected(History.new(base):append(record()))
    eq(f.opens,1); eq(f.files[path],line)
    f.fault = "swap"; rejected(store:append(record())); eq(f.writes,1)
  end)
end)

test("roll history rejects oversized, unreadable and incomplete files without rewriting", function()
  fixture(function(f, store)
    f.fault = "mkdir"; rejected(store:append(record()))
    f.fault = nil; assert(store:append(record()))
    f.size = 1440001; rejected(store:load()); rejected(store:append(record())); eq(f.opens,1)
    f.size = nil
    for _,fault in ipairs({"read","short","close","open"}) do
      f.fault = fault
      rejected(store:load()); rejected(store:append(record()))
    end
    eq(f.files[path],line); eq(f.writes,1); eq(f.renames,0)
  end)
end)

test("roll history counts both kinds together and trims 500 only at capacity", function()
  fixture(function(f, store)
    f.modes[base] = "directory"
    f.files[path] = line:rep(500)..pool..line:rep(9497)
    assert(store:append(record())); eq(f.reads,1)
    assert(store:append(record())); eq(f.reads,1); eq(f.renames,0)
    eq(f.files[path],line:rep(500)..pool..line:rep(9499))
    assert(store:append(record())); eq(f.reads,2); eq(f.renames,1)
    eq(f.files[path],pool..line:rep(9500)); eq(f.files[temp],nil)
    for _=1,499 do assert(store:append(record())) end
    eq(f.reads,2); eq(f.renames,1)
    local rows = assert(History.new(base):load())
    eq(#rows,10000); eq(rows[1].kind,"pool"); eq(rows[10000].kind,"stats")
    assert(store:append(record())); eq(f.renames,2)
    eq(f.files[path],line:rep(9501)); eq(f.opens,f.closes)
  end)
end)

test("roll history bounds an overfull file and recovers past abandoned staging", function()
  fixture(function(f, store)
    f.modes[base] = "directory"
    f.files[path] = line:rep(2)..pool..line:rep(9998)..pool
    f.files[temp] = "left by an interrupted save"
    local rows = assert(store:load())
    eq(#rows,10000); eq(rows[1].kind,"pool"); eq(rows[2].kind,"stats"); eq(rows[10000].kind,"pool")
    eq(f.renames,0)
    assert(store:append(record()))
    eq(f.files[path],line:rep(9499)..pool..line)
    eq(f.files[temp],"left by an interrupted save"); eq(f.files[temp..".2"],nil)
  end)
end)

test("roll history refuses unsafe staging and preserves the original on failed compaction", function()
  fixture(function(f, store)
    assert(store:append(record()))
    local original = line.."torn"
    f.files[path] = original
    f.modes[temp] = "link"; rejected(store:append(record()))
    eq(f.writes,1); eq(f.removes,0); f.modes[temp] = nil
    for _,fault in ipairs({"stageOpen","write","partial","flush","stageClose","rename"}) do
      f.fault = fault; rejected(store:append(record()))
      eq(f.files[path],original); eq(f.files[temp],nil)
    end
    f.fault = nil; assert(store:append(record()))
    eq(f.files[path],line..line); eq(f.opens,f.closes+1) -- one open failed
  end)
end)

if standalone then
  print(string.format("%d tests, %d failures",total,failed))
  if failed > 0 then os.exit(1) end
end
