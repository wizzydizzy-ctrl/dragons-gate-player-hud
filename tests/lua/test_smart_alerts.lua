local Smart=require("smart_alerts")
local Storage=require("character_storage")
local Parser=require("command_parser")
local Needs=require("needs_tracker")

-- Exercise the real profile storage checks using only an in-memory filesystem.
local function fixture(...)
  local f={home="/profiles/One",separator="/",files={},dirs={["/profiles"]=true,["/profiles/One"]=true,
    ["/profiles/Two"]=true},notes={},writes=0}
  f.path=f.home.."/DGHUDData/alerts.tsv"
  function f.getHome() return f.home end
  function f.symlinkattributes(path,key)
    if f.link==path then return "link" end
    if f.dirs[path] then return "directory" end
    if not f.files[path] then return nil,"absent",2 end
    if key=="nlink" then return 1 end
    if key=="size" then return #f.files[path] end
    return "file"
  end
  function f.mkdir(path) f.dirs[path]=true; return true end
  function f.open(path,mode)
    if mode=="wb" then
      assert(not f.files[path] and path:sub(-4)==".tmp")
      f.writes=f.writes+1
      f.files[path]=""
    else assert(mode=="rb" and f.files[path]) end
    return {
      read=function(_,n) return f.files[path]:sub(1,n) end,
      write=function(_,bytes) f.files[path]=bytes; return true end,
      flush=function() return true end,
      close=function() return true end,
    }
  end
  function f.remove(path) f.files[path]=nil; return true end
  function f.rename(from,to)
    if f.files[to] or not f.files[from] or (f.fail and from:sub(-4)==".tmp") then return nil end
    f.files[to],f.files[from]=f.files[from],nil
    return true
  end
  function f:new()
    return Smart.new({fs=self,notify=function(message,sound)
      self.notes[#self.notes+1]={message=message,sound=sound}
      if self.throw then error("notification failed") end
    end})
  end
  local s=f:new()
  for _,key in ipairs({...}) do assert(s:cycle(key)) end
  return s,f.notes,f
end

local function contains(note,part) assert(note.message:find(part,1,true),note.message) end
local function rejected(ok,err)
  eq(ok,nil); assert(type(err)=="string" and #err>0 and not err:find("/profiles",1,true))
end

test("Smart alerts start off, cycle and persist only valid profile settings",function()
  local s,notes,f=fixture()
  local d=s:snapshot()
  for _,key in ipairs({"hp","fatigue","gear","runes","hunger","thirst","ready","recovery"}) do
    eq(d.modes[key],"off")
  end
  eq(d.thresholds.hp,25); eq(d.thresholds.fatigue,25); eq(d.thresholds.runes,20)
  d.modes.hp="sound"; d.thresholds.hp=100
  eq(s:snapshot().modes.hp,"off"); eq(s:snapshot().thresholds.hp,25)
  rejected(s:cycle("other")); rejected(s:threshold("gear")); rejected(s:threshold(nil))
  eq(f.writes,0); eq(next(f.files),nil)
  for _,mode in ipairs({"visual","sound","off"}) do
    assert(s:cycle("recovery")); eq(f:new():snapshot().modes.recovery,mode)
  end
  for _,key in ipairs({"hp","fatigue","runes"}) do
    local original=s:snapshot().thresholds[key]
    local seen={[original]=true}
    for i=1,12 do
      assert(s:threshold(key))
      local n=f:new():snapshot().thresholds[key]
      eq(n,s:snapshot().thresholds[key])
      if n==original then assert(i>1); break end
      assert(not seen[n]); seen[n]=true
    end
    eq(s:snapshot().thresholds[key],original)
  end
  assert(s:cycle("hp"))
  f.home="/profiles/Two"
  eq(f:new():snapshot().modes.hp,"off"); rejected(s:cycle("hp"))
  f.home="/profiles/One"
  eq(f:new():snapshot().modes.hp,"visual"); eq(#notes,0)
end)

test("Training pins are independent, canonical, persistent and returned by value",function()
  local s,_,f=fixture("ready")
  rejected(s:pin("Unknown","First Aid")); rejected(s:pin("../Alpha","First Aid"))
  rejected(s:pin("Alpha","A\nB")); rejected(s:pin("Alpha","<bad>"))
  eq(next(s:pins(nil)),nil)
  assert(s:pin("Alpha","Blunts")); assert(s:pin("alpha","Identify Gems/Minerals"))
  assert(s:pin("Beta","First Aid")); assert(s:threshold("hp"))
  s:pins("alpha")["Blunt Weapons"]=nil
  s:reset()
  eq(s:pins("ALPHA")["Blunt Weapons"],true)
  eq(s:pins("alpha")["First Aid"],nil)
  local reload=f:new()
  eq(reload:pins("Alpha")["Identify Gems/Minerals"],true)
  eq(reload:pins("Beta")["First Aid"],true)
  assert(reload:pin("Alpha","Blunt Weapons")); assert(reload:pin("Beta","First Aid"))
  eq(f:new():pins("alpha")["Blunt Weapons"],nil); eq(next(f:new():pins("beta")),nil)
  eq(f:new():snapshot().modes.ready,"visual")
  f.home="/profiles/Two"; eq(next(f:new():pins("alpha")),nil)
end)

test("Smart alerts use the normalized Windows profile path",function()
  local _,_,f=fixture()
  f.separator="\\"; f.home="C:\\profiles\\Test Player\\"
  f.dirs["C:/profiles"]=true; f.dirs["C:/profiles/Test Player"]=true
  local s=f:new()
  assert(s:cycle("ready")); assert(s:pin("O'Neill","First Aid"))
  assert(f.files["C:/profiles/Test Player/DGHUDData/alerts.tsv"])
  eq(f:new():pins("o'neill")["First Aid"],true)
end)

test("Smart alerts preserve bad files and reject unsafe reads without overwriting",function()
  local _,_,f=fixture("hp")
  local bytes=f.files[f.path]
  local writes=f.writes
  local function checked(body) return "DGHUD-Alerts-1\t"..Storage.checksum(body).."\n"..body end
  local body=bytes:match("^[^\n]+\n(.*)$")
  for _,bad in ipairs({"",bytes:sub(1,-2),bytes:gsub("visual","sound"),checked(body:gsub("visual","on")),
      checked(body:gsub("25","26")),checked(body.."pin\t../Alpha\tFirst Aid\n"),string.rep("z",131073)}) do
    f.files[f.path]=bad
    local s=f:new()
    eq(s:snapshot().modes.hp,"off"); assert(s:snapshot().error)
    rejected(s:cycle("hp")); rejected(s:pin("Alpha","Healing"))
    eq(f.writes,writes); eq(f.files[f.path],bad)
  end
  f.files[f.path]=bytes; f.link=f.path
  rejected(f:new():threshold("hp")); f.link=nil
  f.files[f.path..".bak"]=bytes
  rejected(f:new():cycle("hp")); eq(f.writes,writes); eq(f.files[f.path],bytes)
end)

test("Smart alerts leave live choices intact on stale and failed replacements",function()
  local s,_,f=fixture("gear")
  local stale=f:new()
  assert(s:pin("Alpha","First Aid"))
  local bytes=f.files[f.path]
  rejected(stale:cycle("gear")); eq(stale:snapshot().modes.gear,"visual")
  f.fail=true
  rejected(s:threshold("hp")); rejected(s:pin("Alpha","First Aid"))
  eq(s:snapshot().thresholds.hp,25); eq(s:pins("Alpha")["First Aid"],true)
  eq(f.files[f.path],bytes); eq(f.files[f.path..".bak"],nil); eq(f.files[f.path..".tmp"],nil)
  f.fail=false; assert(s:cycle("gear")); eq(f:new():snapshot().modes.gear,"sound")
end)

test("Smart vitals accept GMCP numbers and decimal strings, with independent crossings",function()
  local s,notes,f=fixture("hp","fatigue","fatigue")
  local writes=f.writes
  local function read(hp,ft) s:vitals({hp=hp,hp_max="200",fatigue=ft,fatigue_max=80}) end
  read("49",0); read(40,1); eq(#notes,0)
  read(51,21); read("50",21); read(49,"20"); read(1,0)
  eq(#notes,2); contains(notes[1],"HP"); contains(notes[1],"50/200"); eq(notes[1].sound,false)
  contains(notes[2],"fatigue"); eq(notes[2].sound,true)
  read(100,75); read(0,74); eq(#notes,3)
  eq(f.writes,writes)
end)

test("Smart vitals ignore invalid values, refreshes and setting changes",function()
  local s,notes,f=fixture()
  local function read(n) s:vitals({hp=n,hp_max=100}) end
  read(90); read(20); assert(s:cycle("hp")); read(20); eq(#notes,0)
  read(29); assert(s:threshold("hp")); read(29); eq(#notes,0)
  read(31)
  for _,n in ipairs({false,"",0/0,math.huge,-1,1.1,"0x1","4e0",{},101}) do read(n) end
  s:vitals({hp=0,hp_max=0}); s:vitals({hp=1}); s:vitals(nil)
  eq(#notes,0); f.throw=true; read(30); read(29); eq(#notes,1)
  assert(s:cycle("hp")); assert(s:cycle("hp")); read(70); read(5); eq(#notes,1)
end)

test("Full recovery requires both resources together at unchanged maxima",function()
  local s,notes=fixture("recovery")
  local function read(hp,ft,cap) s:vitals({hp=hp,hp_max=cap or 100,fatigue=ft,fatigue_max=50}) end
  read(100,50); read(100,50); read(90,40); read(100,41); read(nil,50)
  read(100,nil); read(101,50); eq(#notes,0)
  read(100,50); read(100,50); eq(#notes,1); contains(notes[1],"recovered")
  read(80,50); read(80,50,80); eq(#notes,1)
  read(80,0,80); read(80,50,80); eq(#notes,2)
end)

test("Smart rune alerts match the sidebar cutoff, including zero, and group a refresh",function()
  local s,notes=fixture("runes")
  local function read(a,b)
    local parsed=assert(Parser.parseRunes({"You have the following elemental runes available to you...",
      "  Force - "..a.." weaves remain     Life Force - "..b.." weaves remain",">"}))
    s:runes(parsed.items)
  end
  read(2,0); read(0,0); read(20,21); read(20,20); eq(#notes,0)
  read(19,0); read(19,0); read(1,0)
  eq(#notes,1); contains(notes[1],"Force (19)"); contains(notes[1],"Life Force (0)")
  read(19,25); read(18,10); eq(#notes,2)
  read(23,23); assert(s:threshold("runes")); read(23,23); eq(#notes,2)
  read(25,20); read(24,20); eq(#notes,3)
end)

test("Smart rune and skill alerts reject ambiguous or malformed reports",function()
  local s,notes=fixture("runes","ready")
  local rune={name="Force",remaining=0}
  local skill={name="First Aid",remain=0,level=2}
  s:runes({{name="Force",remaining=20}})
  s:skills({{name="First Aid",remain=3,level=2}})
  s:runes({rune,{name="force",remaining=21}}); s:runes({{name="Force",remaining=-2}})
  s:runes({{name="Force\n",remaining=0}})
  s:skills({skill,{name="First Aid",level=2,remain=1}})
  s:skills({{name="First Aid",remain=0}}); s:skills({{name="First Aid",level=2,remain=-1}})
  s:skills({[2]=skill}); s:runes({[2]=rune})
  s:skills({}); s:runes({}); eq(#notes,0)
  s:skills({skill}); s:runes({rune}); eq(#notes,2)
end)

test("Smart skill readiness needs a positive-to-zero transition at the same level",function()
  local s,notes=fixture("ready","ready")
  local function read(name,level,left,other)
    local parsed=assert(Parser.parseSkills({"Skill  Remain  Level",
      "  *"..name.."  "..left.."  "..level," First Aid  "..other.."  10",">"}))
    s:skills(parsed.items)
  end
  read("Blunts",1,0,0); read("Blunts",1,1,0); read("Blunts",2,0,0); eq(#notes,0)
  read("Blunts",2,1,2); read("Blunt Weapons",2,0,0); read("Blunt Weapons",2,0,0)
  eq(#notes,1); contains(notes[1],"Blunt Weapons"); contains(notes[1],"First Aid"); eq(notes[1].sound,true)
  read("Blunts",3,2,0); read("Blunts",3,0,0); eq(#notes,2)
end)

test("Smart gear alerts use equipped inventory only and rearm after repair",function()
  local s,notes=fixture("gear")
  local function inventory(name)
    local parsed=assert(Parser.parseInventory({"Items equipped:","  "..name.." [2.0 lbs] (right hand)",
      "Items carried:",'  A damaged sword [2.0 lbs] (right hand)',"Your inventory totals 4.0 lbs."}))
    s:equipment(parsed.items)
  end
  inventory("A damaged spear"); inventory("A damaged spear"); inventory("An undamaged spear")
  inventory("A shield of the Damaged King"); inventory("A clean spear")
  s:equipment({{name="A damaged spear",location="right hand"}}); eq(#notes,0)
  inventory("A damaged spear"); inventory("A badly damaged spear")
  eq(#notes,1); contains(notes[1],"spear"); eq(notes[1].message:find("sword",1,true),nil)
  s:equipment({{section="equipped"}}); inventory("A damaged spear"); eq(#notes,1)
  inventory("A clean spear"); inventory("A damaged spear"); eq(#notes,2)
end)

test("Smart gear accepts STAT readied descriptions, ignores prose and missing deltas",function()
  local s,notes=fixture("gear")
  local function stat(line)
    s:equipment(assert(Parser.parseStat({"Body Armor: 8%.","::: Equipment Readied :::","  "..line..".",">"})).equipment)
  end
  stat("A shield"); stat("A goblin swings a damaged sword"); eq(#notes,0)
  stat("Some damaged boots"); s:equipment(nil); stat("Some damaged boots"); eq(#notes,1)
  s:equipment({}); stat("Some damaged boots"); eq(#notes,1)
  stat("Some boots"); stat("Some damaged boots"); eq(#notes,2)
end)

test("STAT and inventory do not double alert or rearm one another on partial refresh",function()
  local s,notes=fixture("gear")
  local function inventory(name) s:equipment({{section="equipped",name=name}}) end
  s:equipment({"A helm"}); inventory("A damaged sword")
  s:equipment({}); inventory("A damaged sword"); eq(#notes,0)
  s:equipment({"A helmet"}); inventory("A sword")
  s:equipment({"A damaged sword"}); inventory("A damaged sword"); eq(#notes,1)
  s:equipment({"A helm"}); inventory("A damaged sword")
  s:equipment({"A damaged sword"}); inventory("A damaged sword"); eq(#notes,1)
  inventory("A sword"); inventory("A damaged sword"); eq(#notes,2)
end)

test("Smart needs consume tracker status records and strings without repeating severity changes",function()
  local s,notes=fixture("hunger","thirst","thirst")
  local n=Needs.new({epoch=function() return 1 end},function(state) s:needs(state.hunger,state.thirst) end)
  s:needs("unknown","unknown")
  assert(n:onLine("You are hungry. You are parched.")); eq(#notes,0)
  assert(n:onLine("You are satiated. Your thirst is quenched."))
  n:onLine('Zed says, "You are hungry. You are thirsty."')
  n:onLine("[OOC] You are starving. You are thirsty.")
  eq(#notes,0)
  assert(n:onLine("You are hungry.")); assert(n:onLine("You are very thirsty."))
  s:needs("ravenous","dehydrated"); s:needs("unknown","unknown"); s:needs("starving","thirsty")
  eq(#notes,2); contains(notes[1],"hungry"); eq(notes[1].sound,false)
  contains(notes[2],"thirsty"); eq(notes[2].sound,true)
  s:needs("ok","sloshing"); s:needs("starving",nil); s:needs(nil,"parched"); eq(#notes,4)
  contains(notes[3],"starving"); contains(notes[4],"parched")
end)

test("Character reset quiets each first sample and preserves profile choices",function()
  local s,notes,f=fixture("hp","fatigue","runes","gear","ready","recovery","hunger","thirst")
  assert(s:pin("Alpha","Brawling"))
  local function feed(current,n)
    current:vitals({hp=n,hp_max=100,fatigue=n,fatigue_max=100})
    current:needs(n==0 and "hungry" or "ok",n==0 and "thirsty" or "ok")
    current:runes({{name="Healing",remaining=n}})
    current:skills({{name="Brawling",remain=n,level=10}})
    current:equipment({{section="equipped",name=n==0 and "A damaged helm" or "A helm"}})
  end
  feed(s,100); s:reset(); feed(s,0); feed(s,0); eq(#notes,0)
  s:reset(); feed(s,100); eq(#notes,0)
  feed(s,0); eq(#notes,7); eq(s:pins("alpha").Brawling,true)
  feed(f:new(),100); eq(#notes,7)
end)
