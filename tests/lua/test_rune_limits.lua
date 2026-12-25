local Limits=require("rune_limits")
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
  return Limits.new({fs=fs}),fs
end

local function refused(value,err)
  eq(value,nil);eq(type(err),"string");assert(#err>0)
end

test("rune limits replace, reload and clear independently of history and caller tables",function()
  local s,fs=fixture()
  refused(s:save("Tester","RuneMage",{light=1}))
  eq(next(assert(s:load("Tester","RuneMage"))),nil)
  eq(next(fs.files),nil);eq(fs.writes,0)
  assert(Storage.new({fs=fs}):setPreference(false))
  local values={["Cure-all"]=1,["Life Force"]=999999}
  eq(s:save("TESTER","runemage",values),true)
  local path,bytes=fs.path,fs.files[fs.path]
  eq(bytes:match("\n(.*)$"),"cure-all\t1\nlife force\t999999\n")
  values["Life Force"]=2
  local saved=assert(s:load("tester","RUNEMAGE"))
  eq(getmetatable(saved),nil);eq(saved["cure-all"],1);eq(saved["life force"],999999)
  saved["life force"]=3
  eq(assert(s:load("Tester","RuneMage"))["life force"],999999)
  local writes=fs.writes
  assert(s:save("Tester","RuneMage",{["life force"]=999999,["CURE-ALL"]=1}))
  eq(fs.writes,writes)
  assert(s:save("Tester","RuneMage",{light=19}))
  local fresh=Limits.new({fs=fs})
  local map=assert(fresh:load("Tester","RuneMage"))
  eq(map.light,19);eq(map["cure-all"],nil);eq(fs.path,path)
  assert(fresh:save("Tester","RuneMage",{}))
  eq(next(assert(s:load("Tester","RuneMage"))),nil)
  eq(Storage.new({fs=fs}):preference(),false)
end)

test("rune limits isolate portable character and class filenames and profile homes",function()
  local s,fs=fixture(true)
  local ids={{"A-B","RuneMage"},{"A'B","RuneMage"},{"A-B","Rune Mage"},{"A-B","Rune-Mage"},
    {"A-B","Rune'Mage"},{string.rep("Z",48),string.rep("X",48)}}
  local paths={}
  for i,id in ipairs(ids) do
    refused(s:save(id[1],id[2],{light=i}))
    eq(next(assert(s:load(id[1],id[2]))),nil)
    assert(s:save(id[1],id[2],{light=i}))
    local leaf=assert(fs.path:match("/DGHUDData/([a-z][a-z0-9%-]*%.tsv)$"))
    assert(#leaf<=150 and not paths[fs.path]);paths[fs.path]=true
  end
  for path in pairs(fs.files) do assert(paths[path]) end
  for i,id in ipairs(ids) do eq(assert(s:load(id[1],id[2])).light,i) end
  fs.home="C:/profiles/Other";fs.modes[fs.home]="directory"
  refused(s:save("A-B","RuneMage",{light=99}))
  refused(s:load("A-B","RuneMage"))
  eq(next(assert(Limits.new({fs=fs}):load("A-B","RuneMage"))),nil)
end)

test("rune limits reject malformed identities, alias collisions and invalid or excessive maxima",function()
  local s,fs=fixture()
  for _,bad in ipairs({false,7,{},"","Unknown","NONE","Nil","../Tester","A\\B","a\0b","A  B",string.rep("x",49)}) do
    refused(s:load(bad,"Mage"));refused(s:load("Test",bad))
    refused(s:save(bad,"Mage",{}));refused(s:save("Test",bad,{}))
  end
  refused(s:load("Test Surname","Mage"))
  assert(s:load("Test","Mage"))
  for _,bad in ipairs({0,-1,1000000,1.5,math.huge,0/0,"1",false,{}}) do
    refused(s:save("Test","Mage",{light=bad}))
  end
  for _,bad in ipairs({false,"data",{1},{Light=1,light=1},{["Cure all"]=1,["cure-all"]=2},
      {["life-force"]=1},{[" force"]=1},{["life  force"]=2},{["light\n"]=2},{["a\0b"]=1},
      {["a;quit"]=1},setmetatable({},{__index=function() error("unexpected lookup") end})}) do
    refused(s:save("Test","Mage",bad))
  end
  eq(fs.writes,0)
  local many={}
  for i=0,255 do many[string.rep("a",78)..string.char(97+math.floor(i/26),97+i%26)]=999999 end
  assert(s:save("Test","Mage",many))
  many.extra=1
  refused(s:save("Test","Mage",many))
  eq(assert(s:load("Test","Mage"))[string.rep("a",80)],999999)
end)

test("rune limits refuse stale snapshots even on identical saves and preserve concurrent writes",function()
  local s,fs=fixture()
  local other=Limits.new({fs=fs})
  assert(s:load("Test","Mage"));assert(other:load("Test","Mage"))
  assert(s:save("Test","Mage",{light=1}))
  refused(other:save("Test","Mage",{light=2}))
  assert(other:load("Test","Mage"));assert(other:save("Test","Mage",{light=3}))
  refused(s:save("Test","Mage",{light=1}));refused(s:save("Test","Mage",{light=4}))
  eq(assert(s:load("Test","Mage")).light,3)
  local path,original=fs.path,fs.files[fs.path]
  for _,fault in ipairs({"flush","install"}) do
    fs.fail=fault;refused(s:save("Test","Mage",{light=5}))
    eq(fs.files[path],original);eq(fs.files[path..".tmp"],nil);eq(fs.files[path..".bak"],nil)
  end
  fs.fail="race";refused(s:save("Test","Mage",{light=6}))
  eq(fs.files[path],"external change")
end)

test("rune limits reject unsafe or damaged files and invalidate previously loaded snapshots",function()
  local s,fs=fixture()
  assert(s:load("Test","Mage"));assert(s:save("Test","Mage",{light=7}))
  local path,original=fs.path,fs.files[fs.path]
  local leaf=path:match("[^/]+$")
  local function file(body)
    return "DGHUD-RuneLimits-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
  end
  for _,bad in ipairs({"",original:sub(1,-2),original:gsub("light\t7","light\t8"),string.rep("x",24577),
      file("light\t7\nlight\t7\n"),file("light\t07\n"),file("Light\t7\n"),file("light\t0\n"),
      file("light\t1000000\n"),file("cure all\t1\ncure-all\t1\n"),file("return {}\n")}) do
    fs.files[path]=bad;refused(s:load("Test","Mage"));eq(fs.files[path],bad)
    fs.files[path]=original;refused(s:save("Test","Mage",{}));assert(s:load("Test","Mage"))
  end
  fs.link=path;refused(s:load("Test","Mage"));fs.link=nil
  fs.modes[path]="link";refused(s:load("Test","Mage"));fs.modes[path]=nil
  fs.files[path..".bak"]=original;refused(s:load("Test","Mage"));fs.files[path..".bak"]=nil
  fs.fail="inspect";refused(s:load("Test","Mage"))
  eq(fs.writes,1);eq(fs.files[path],original)
end)
