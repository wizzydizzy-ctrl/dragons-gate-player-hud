local Pins=require("magic_pins")
local Storage=require("character_storage")

-- Exercise the real guarded read/replace code against an in-memory profile.
local function fixture(windows)
  local root=windows and "C:/profiles" or "/profiles"
  local fs={home=root.."/Test",files={},modes={[root]="directory"},writes=0,separator=windows and "\\" or "/"}
  fs.modes[fs.home]="directory"
  function fs.getHome() return fs.home end
  function fs.symlinkattributes(path,key)
    if fs.fail=="inspect" then error(fs.home) end
    local kind=fs.modes[path] or (fs.files[path] and "file")
    if not kind then return nil,"missing",2 end
    if key=="mode" then return kind end
    if key=="size" then return #fs.files[path] end
    if key=="nlink" then return path==fs.link and 2 or 1 end
  end
  function fs.mkdir(path) fs.modes[path]="directory";return true end
  function fs.open(path,mode)
    if mode=="wb" then
      assert(path:sub(-4)==".tmp" and not fs.files[path])
      fs.path=path:sub(1,-5)
      fs.writes=fs.writes+1
    else assert(mode=="rb" and fs.files[path]) end
    return {
      read=function(_,n) return fs.files[path]:sub(1,n) end,
      write=function(_,bytes)
        fs.files[path]=bytes
        if fs.fail=="race" then fs.files[fs.path]="external change" end
        return true
      end,
      flush=function() return fs.fail~="flush" end,
      close=function() return true end
    }
  end
  function fs.rename(a,b)
    if fs.files[b] or (fs.fail=="install" and a:sub(-4)==".tmp") then return nil end
    fs.files[b],fs.files[a]=fs.files[a],nil
    return true
  end
  function fs.remove(path) fs.files[path]=nil;return true end
  return Pins.new({fs=fs}),fs
end

local function refused(value,err)
  eq(value,nil);eq(type(err),"string");assert(#err>0)
end


test("magic pins are independent settings and reads never create or rewrite files",function()
  local s,fs=fixture()
  local empty=assert(s:load("Tester"))
  eq(next(empty.runes),nil);eq(next(empty.spells),nil)
  eq(next(fs.files),nil);eq(fs.modes[fs.home.."/DGHUDData"],nil)
  assert(Storage.new({fs=fs}):setPreference(false))
  local base=fs.home.."/DGHUDData/"
  fs.files[base.."alerts.tsv"]="existing skill pins"
  fs.files[base.."rrunemage-746573746572.tsv"]="existing limits"
  local first=assert(s:toggle("Tester","runes","Cure-all"))
  eq(first.runes["cure-all"],true)
  first.runes["cure-all"]=nil;first.spells.unwanted=true
  local second=assert(s:toggle("TESTER","Spell","Warrior's agility"))
  eq(second.runes["cure-all"],true);eq(second.spells.unwanted,nil)
  eq(second.spells["warrior's agility"],true)
  local writes=fs.writes
  local fresh=Pins.new({fs=fs})
  local data=assert(fresh:load("tester"))
  data.spells["warrior's agility"]=nil
  eq(assert(fresh:load("TESTER")).spells["warrior's agility"],true)
  eq(fs.writes,writes)
  local after=assert(fresh:toggle("tester","RUNE","CURE-ALL"))
  eq(next(after.runes),nil);eq(after.spells["warrior's agility"],true)
  assert(fresh:toggle("tester","spells","WARRIOR'S AGILITY"))
  eq(next(assert(s:load("tester")).spells),nil)
  eq(fs.files[base.."alerts.tsv"],"existing skill pins")
  eq(fs.files[base.."rrunemage-746573746572.tsv"],"existing limits")
  eq(Storage.new({fs=fs}):preference(),false)
end)

test("magic pins keep both kinds across profile and character switches and use full spell names",function()
  local s,fs=fixture(true)
  local spells=require("prepared_spells").new()
  spells:onOutgoing("info rune")
  for _,line in ipairs({"You have prepared the following corridors...","Corridor Name Name Al #cast",
      "2 Dragon-strike 2 (unnamed)[N] 7","4 Life Force (unnamed)[N] 1",">"}) do spells:onLine(line) end
  assert(s:toggle("O'Neil","rune","Life Force"))
  local path=fs.path
  assert(path:match("/magic%-pins%-%x+%.tsv$"))
  assert(s:toggle("O-Neil","spell","War cry"))
  assert(fs.path~=path)
  for _,row in ipairs(spells:status().items) do assert(s:toggle("O'NEIL","spells",row.name)) end
  local data=assert(s:load("o'neil"))
  eq(data.spells["dragon-strike 2"],true);eq(data.spells["life force"],true)
  eq(data.runes["life force"],true);eq(data.spells.unnamed,nil);eq(data.spells["war cry"],nil)
  eq(assert(s:load("O-Neil")).spells["war cry"],true)
  fs.home="C:/profiles/Other";fs.modes[fs.home]="directory"
  refused(s:toggle("O'Neil","runes","Force"));refused(s:load("O'Neil"))
  local other=Pins.new({fs=fs})
  eq(next(assert(other:load("O'Neil")).runes),nil)
  assert(other:toggle("O'Neil","rune","Force"))
  fs.home="C:/profiles/Test";eq(assert(s:load("O'Neil")).runes.force,nil)
end)

test("magic pins validate character keys, rune names and parsed spell labels before writing",function()
  local s,fs=fixture()
  for _,key in ipairs({"","Unknown","none","Nil","../Test","a/b","a\0b",false,{},string.rep("a",49)}) do
    refused(s:load(key));refused(s:toggle(key,"rune","War"))
  end
  for _,kind in ipairs({"skill","other","",false,{}}) do refused(s:toggle("Alpha",kind,"War")) end
  for _,bad in ipairs({""," War","War ","Life  Force","x\0y","a\tb","a\nb","x;quit","<b>x","A_B",1,false,{}}) do
    refused(s:toggle("Alpha","runes",bad));refused(s:toggle("Alpha","spells",bad))
  end
  for _,bad in ipairs({"life-force","War 2","War's",string.rep("a",81)}) do refused(s:toggle("Alpha","rune",bad)) end
  for _,bad in ipairs({"1 War","-War","War (w)",string.rep("a",65)}) do refused(s:toggle("Alpha","spell",bad)) end
  eq(fs.writes,0)
  assert(s:toggle("Alpha","rune",string.rep("a",80)))
  assert(s:toggle("Alpha","spell",string.rep("b",64)))
end)

test("magic pins reject stale changes and merge both kinds after a reload",function()
  local s,fs=fixture()
  local other=Pins.new({fs=fs})
  assert(s:load("Alpha"));assert(other:toggle("Alpha","spell","War cry"))
  refused(s:toggle("Alpha","rune","Vigor"))
  assert(s:load("Alpha"));assert(s:toggle("Alpha","rune","Vigor"))
  refused(other:toggle("Alpha","spell","War cry"))
  local merged=assert(other:load("Alpha"))
  eq(merged.runes.vigor,true);eq(merged.spells["war cry"],true)
  local path,original=fs.path,fs.files[fs.path]
  for _,failure in ipairs({"flush","install"}) do
    fs.fail=failure;refused(s:toggle("Alpha","rune","Vigor"))
    eq(fs.files[path],original);eq(fs.files[path..".tmp"],nil);eq(fs.files[path..".bak"],nil)
  end
  fs.fail=nil;eq(assert(s:toggle("Alpha","rune","Light")).runes.vigor,true)
  fs.fail="race";refused(s:toggle("Alpha","spell","War cry"))
  eq(fs.files[path],"external change")
end)

test("magic pins preserve corrupt, noncanonical, misplaced or unsafe files",function()
  local s,fs=fixture()
  assert(s:toggle("Alpha","rune","Light"))
  local path,original=fs.path,fs.files[fs.path]
  local leaf=path:match("[^/]+$")
  local function file(body)
    return "DGHUD-MagicPins-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
  end
  for _,bad in ipairs({"",original:sub(1,-2),original:gsub("light","might"),string.rep("x",49153),
      file("runes\tlight\nrunes\tlight\n"),file("runes\tLight\n"),file("spells\t1 bad\n"),
      file("skills\tclimbing\n"),file("runes\tlife-force\n"),file("return {}\n")}) do
    fs.files[path]=bad;refused(s:load("Alpha"));refused(s:toggle("Alpha","runes","War"))
    eq(fs.files[path],bad)
  end
  fs.files[path]=original
  fs.files[fs.home.."/DGHUDData/"..Storage.filename("beta","magic-pins-")]=original
  refused(s:load("Beta"))
  fs.link=path;refused(s:load("Alpha"));fs.link=nil
  fs.modes[path]="link";refused(s:toggle("Alpha","rune","Force"));fs.modes[path]=nil
  fs.files[path..".bak"]=original;refused(s:load("Alpha"));fs.files[path..".bak"]=nil
  fs.fail="inspect";refused(s:load("Alpha"))
  eq(fs.files[path],original);eq(fs.writes,1)
end)


test("manual list positions and magic sort settings survive reload with guarded per-character writes",function()
  local Order=require("list_order")
  for _,windows in ipairs({false,true}) do
    local _,fs=fixture(windows)
    local store=Order.new({fs=fs})
    local layouts=assert(store:load("tester"))
    eq(fs.writes,0)
    layouts.skills.slots["first aid"]=2
    layouts.skills.top["sharp weapons"]=1
    assert(store:save("tester","skills",layouts.skills))
    local spells=layouts.spells
    spells.slots["warrior's agility"]=1
    spells.sort=Order.rules()
    spells.sort.primary,spells.sort.secondary,spells.sort.tertiary="casts","alias","name"
    spells.sort.tertiary_direction="desc"
    assert(store:save("tester","spells",spells))
    local second=Order.new({fs=fs})
    eq(next(assert(second:load("other")).skills.top),nil)
    local restored=assert(second:load("tester"))
    eq(restored.spells.slots["warrior's agility"],1)
    eq(restored.spells.sort.tertiary_direction,"desc")
    eq(restored.skills.slots["first aid"],2);eq(restored.skills.top["sharp weapons"],1)
    local path=fs.path
    local original=fs.files[path]
    restored.skills.slots["brawling"]=2
    refused(second:save("tester","skills",restored.skills))
    eq(fs.files[path],original)
    fs.files[path]=original.."bad data\n"
    refused(store:save("tester","runes",{top={},slots={war=1}}))
    refused(second:load("tester"));eq(fs.files[path],original.."bad data\n")
  end
end)
