-- Standalone from the Player repo, or via the normal test/eq runner.
local standalone = type(test) ~= "function"
if standalone then package.path = "src/?.lua;"..package.path end
local total = 0
local test = test or function(name, fn)
  fn()
  total = total+1
  print("ok "..total.." - "..name)
end
local eq = eq or function(actual, expected)
  if actual ~= expected then error("expected "..tostring(expected)..", got "..tostring(actual),2) end
end
local Assign = require("assign_assistant")
local function contains(text, part)
  assert(text and text:find(part,1,true), "missing "..part.." in "..tostring(text))
end
local function feed(a, lines)
  for _,line in ipairs(lines) do
    eq(type(a:observe(line)), "boolean")
    local summary = a:summary()
    eq(summary.active, a:notice() ~= nil)
    eq(#a:lines() > 0, summary.active)
  end
end

local banner = "┌─ Step 7 of 10 · Characteristics ───────────┐"
local assign = "1. Assign (default) Build your characteristics from the ground up."
local arrange = "2. Roll and arrange Roll eleven values, place each one (staff)"
local restricted = "2. Roll and arrange (under review)"
local inPlace = "3. Roll in place The classic way -- what the dice give, you keep"
local method = "Method (1-3) [1] ?"
local actions = "raise <stat> lower <stat> reset done ? help"
local h1, h2 = "STR INT WIS DEX AGI CON", "CHA WIL PRE PER LUK"
local low, rest = "Awful Poor Awful Awful Awful Awful", "Awful Awful Awful Awful Awful"
local ceiling = "Intelligence is as high as it goes."
local budget = "You can't stretch Luck any further with what you have left."
local warning = "You still have potential unspent; it is lost once you move on."
local function bar(n, fit)
  return "Potential ["..string.rep("#",n)..string.rep(".",16-n).."] Fit for a RuneMage: "..(fit or "Awful").." primes: INT CON WIL"
end
local function board(a, one, two, potential)
  feed(a,{h1,one,"",h2,two,potential,actions})
end
local function start()
  local a = Assign.new()
  feed(a,{banner,assign,arrange,inPlace,method})
  board(a,low,rest,bar(16))
  return a
end

test("Assign requires creator evidence and ignores chat, input echoes and unrelated tables", function()
  local a = Assign.new()
  feed(a,{"[Chat] "..banner, "Someone says, 'Step 7 of 10 - Characteristics'", assign,
    restricted, method.." 2", "That method is not open to you!", "INT: Poor to Low.", ceiling, budget, warning})
  board(a,low,rest,bar(16))
  eq(a:summary().phase,"idle"); eq(a:notice(),nil); eq(a:availability("pool"),nil)
  feed(a,{"\27[34m Step 7   of 10 - Characteristics\27[0m\r", "Someone says, '"..restricted.."'",
    "2. Roll and arrange (under review) apparently", actions, ceiling, budget, warning, "> raise int"})
  eq(a:summary().phase,"menu"); eq(a:availability("pool"),nil); eq(a:notice(),nil)
  eq(a:observe(nil),false); eq(a:observe({}),false)
end)

test("Oct 4 menu distinguishes explicit restrictions, offered options and unknown methods", function()
  local a = Assign.new()
  feed(a,{banner,assign,restricted,inPlace,method.." 2","","That method is not open to you!"})
  local available, why = a:availability("pool")
  eq(available,false); eq(why,"under review"); eq(a:availability("assign"),true)
  eq(a:availability("stats"),true); eq(a:availability("other"),nil)
  contains(a:notice(),"Roll and arrange unavailable"); contains(a:lines()[1],"under review")
  feed(a,{method.." 3",h1,"Poor Fair Aver Fair Good Poor",h2,"Good Fair Fair Low Aver",
    "Fit for a Psion: Awful primes: INT WIS WIL","reroll  done  ? help"})
  eq(a:summary().phase,"stats"); eq(a:availability("pool"),false)
  eq(a:isAssign(),false); eq(a:notice(),nil); eq(a:summary().stats.INT,nil)
  feed(a,{method})
  eq(a:summary().phase,"menu"); eq(a:availability("pool"),false)
  contains(a:notice(),"under review")
  feed(a,{banner})
  eq(a:availability("stats"),nil); eq(a:availability("pool"),nil)
end)

test("Sep 27 menu offers arrange and the pool never supplies Assign grades", function()
  local a = Assign.new()
  feed(a,{banner,assign,arrange,inPlace,method.." 2",h1,"-- -- -- -- -- --",h2,"-- -- -- -- --",
    "Pool: Good Good Good Fair Fair Aver Aver Aver Aver Low Poor",
    "Fit for a Fighter: Awful primes: STR DEX","<stat> <label> auto reset reroll done ? help"})
  eq(a:summary().phase,"pool"); eq(a:availability("pool"),true); eq(a:notice(),nil)
  feed(a,{bar(16),actions,ceiling,warning})
  eq(a:isAssign(),false); eq(next(a:summary().stats),nil)
  feed(a,{"Step 8 of 10 - Appearance"})
  eq(a:availability("pool"),nil)
end)

test("a rejection applies only to the immediately identified method", function()
  local a = Assign.new()
  local denied = "That method is not open to you!"
  feed(a,{banner,method,denied})
  eq(a:availability("assign"),nil)
  feed(a,{method.." 2","Someone says, 'no'",denied})
  eq(a:availability("pool"),nil)
  feed(a,{method,"> 2","",denied})
  local offered, why = a:availability("pool")
  eq(offered,false); eq(why,"not open to you")
  feed(a,{method.." 3",denied})
  eq(a:availability("stats"),false)
end)

test("Dec 11 Assign retains confirmed changes and separates a cap from temporary affordability", function()
  local a = start()
  local s = a:summary()
  eq(s.phase,"assign"); eq(a:isAssign(),true); eq(s.class,"RuneMage"); eq(s.fit,"Awful")
  eq(s.primes,"INT CON WIL"); eq(s.marks,16); eq(s.bar,"################")
  eq(s.stats.INT,"Poor"); eq(s.stats.LUK,"Awful"); eq(s.last,nil)
  contains(s.suggestion,"CON"); contains(a:notice(),"16/16 marks")
  local before = "Poor"
  for i,after in ipairs({"Low","Aver","Fair","Good","Great","Excel"}) do
    feed(a,{"> raise int","INT: "..before.." to "..after.."."})
    board(a,"Awful "..after.." Awful Awful Awful Awful",rest,bar(({16,16,15,15,14,12})[i]))
    eq(a:summary().last.from,before); eq(a:summary().last.to,after)
    before = after
  end
  eq(a:summary().caps.INT,nil)
  feed(a,{"> raise int",ceiling,bar(12),actions})
  eq(a:summary().caps.INT,"Excel"); eq(a:summary().unaffordable,nil)
  contains(a:notice(),"INT cap Excel"); eq(a:observe(ceiling),false)
  board(a,"Fair Excel Fair Aver Aver Aver","Aver Aver Aver Awful Aver",bar(1,"Poor"))
  feed(a,{"LUK: Aver to Fair.",h1,"Fair Excel Fair Aver Aver Aver",h2,"Aver Aver Aver Awful Fair",
    bar(1,"Poor"),actions,"> raise luk",budget,bar(1,"Poor"),actions})
  s = a:summary()
  eq(s.marks,1); eq(s.fit,"Poor"); eq(s.unaffordable,"LUK"); eq(s.caps.LUK,nil)
  eq(s.caps.INT,"Excel"); eq(s.last.stat,"LUK"); eq(s.last.from,"Aver"); eq(s.last.to,"Fair")
  contains(a:notice(),"LUK unaffordable"); contains(s.suggestion,"STR")
  local details = table.concat(a:lines(),"\n")
  for _,text in ipairs({"[#...............]","RuneMage","CON Aver","WIL Aver","Last change","INT Excel","LUK unaffordable"}) do
    contains(details,text)
  end
  feed(a,{"> done"})
  eq(a:summary().unspent,false)
  eq(a:observe(warning),true); eq(a:summary().phase,"confirm"); eq(a:summary().unspent,true)
  eq(a:isAssign(),true); contains(a:notice(),"Unspent"); eq(a:summary().suggestion,nil)
  feed(a,{"","┌─ Step 8 of 10 · Appearance ─────┐"})
  eq(a:isAssign(),false); eq(a:notice(),nil); eq(a:summary().unspent,false)
  eq(next(a:summary().caps),nil)
end)

test("grade decreases clear affordability and keep the observed cap for this build", function()
  local a = start()
  feed(a,{ceiling,budget,"INT: Poor to Awful.",bar(16),actions})
  local s = a:summary()
  eq(s.unaffordable,nil); eq(s.last.to,"Awful"); eq(s.stats.INT,"Awful")
  eq(s.caps.INT,"Poor"); contains(s.suggestion,"INT")
  feed(a,{"> reset"})
  eq(a:summary().last.stat,"INT")
  feed(a,{"Everything is back at its floor."})
  eq(a:summary().marks,nil); eq(a:summary().last,nil); eq(next(a:summary().stats),nil)
  board(a,low,rest,bar(16))
  eq(a:summary().stats.INT,"Poor")
  a:reset()
  eq(a:summary().phase,"idle"); eq(a:notice(),nil); eq(next(a:summary().methods),nil)
end)

test("bars have exactly sixteen ordered marks and known class, Fit and unique modern primes", function()
  local a = start()
  local valid = bar(4)
  for _,line in ipairs({
    valid:gsub("#","",1), valid:gsub("#","##",1), valid:gsub("####","#.##"),
    valid:gsub("RuneMage","Someone"), valid:gsub("Awful","Okay"), valid:gsub("INT CON","INT INT"),
    valid:gsub("WIL","MP"),valid:gsub("WIL","XYZ"),valid.." extra", "You say "..valid,
    "text\n"..valid,string.rep(" ",513)..valid,valid.."\0"
  }) do
    eq(a:observe(line),false); eq(a:summary().marks,16)
  end
  for n=0,16 do
    feed(a,{"\27[32m"..bar(n).."\27[0m",actions})
    local s=a:summary()
    eq(s.marks,n); eq(#s.bar,16); eq(s.unspent,false)
    eq(a:observe(bar(n)),false)
  end
end)

test("partial tables, quoted failures, invalid changes and repeated grade echoes cannot overwrite evidence", function()
  local a = start()
  feed(a,{h1,"Great Superb Great Great Great Great","[Chat] hello",h2,rest,bar(15),actions,
    h1,"Great Superb Great Great Great",h2,rest,bar(15),actions,
    h1,low,"CHA WIL VOI PER APP MP","Superb Superb Superb Superb Superb Superb",bar(15),actions,
    "INT: Poor to Great.","INT: Low to Aver.","FOO: Poor to Low.","INT: Poor to Low. Extra",
    "[Room] "..ceiling,"> "..budget,"Someone says, '"..warning.."'","[Chat] Step 8 of 10 - Appearance",
    "Step 7 of 10 - Characteristics are fun","Step 8 of 10 - Just kidding","┌─ Step 8 of 10 · Appearance ─ more text┐"})
  local s = a:summary()
  eq(s.stats.INT,"Poor"); eq(s.stats.CHA,"Awful"); eq(s.caps.INT,nil); eq(s.unaffordable,nil)
  eq(s.last,nil); eq(s.phase,"assign")
  eq(a:observe("INT: Poor to Low."),true)
  eq(a:observe("INT: Poor to Low."),false)
  eq(a:summary().last.to,"Low")
end)

test("suggestions respect raised non-primes, confirmed limits and changes of build", function()
  local a = Assign.new()
  feed(a,{banner,assign,arrange,inPlace,method})
  board(a,"Great Poor Low Low Low Low",rest,bar(4))
  feed(a,{budget})
  contains(a:summary().suggestion,"Review non-prime")
  feed(a,{"WIS: Low to Aver.",bar(3),budget})
  contains(a:summary().suggestion,"WIS")
  eq(a:summary().suggestion:find("STR",1,true),nil)
  feed(a,{"Constitution is as high as it goes."})
  eq(a:summary().caps.CON,"Low")
  contains(a:summary().suggestion,"WIL")
  local assassin = "Potential [###.............] Fit for an Assassin: Great primes: DEX AGI PER"
  board(a,"Great Poor Low Low Low Low",rest,assassin)
  local s = a:summary()
  eq(s.class,"Assassin"); eq(s.primes,"DEX AGI PER"); eq(s.fit,"Great")
  eq(s.last,nil); eq(s.caps.CON,nil); eq(s.unaffordable,nil)
  contains(s.suggestion,"PER")
  feed(a,{budget})
  contains(a:summary().suggestion,"Review non-prime")
end)

test("a bar with its own prompt can identify Assign without borrowing a rolling table", function()
  local a = Assign.new()
  feed(a,{banner,h1,low,h2,rest,"Fit for a Fighter: Great primes: STR DEX",bar(9),"another line",actions})
  eq(a:isAssign(),false)
  feed(a,{bar(9),actions})
  eq(a:isAssign(),true); eq(a:summary().marks,9); eq(next(a:summary().stats),nil)
  eq(a:summary().suggestion,nil)
  feed(a,{banner,assign,restricted,inPlace})
  eq(a:isAssign(),false); eq(a:availability("pool"),false); eq(a:summary().bar,nil)
end)

test("instances and returned summaries are isolated and the observer never drives the game", function()
  local saved, calls = {}, 0
  local hooks = {"send","sendAll","expandAlias","tempTimer","cecho","echo"}
  for _,key in ipairs(hooks) do saved[key] = _G[key]; _G[key] = function() calls=calls+1 end end
  local ok, err = pcall(function()
    local a, b = start(), Assign.new()
    feed(a,{"INT: Poor to Low.",ceiling,budget})
    local s = a:summary()
    s.methods.pool = false; s.caps.INT = nil; s.stats.INT = "Superb"; s.last.stat = "CHA"
    eq(a:availability("pool"),true); eq(a:summary().caps.INT,"Low")
    eq(a:summary().stats.INT,"Low"); eq(a:summary().last.stat,"INT")
    eq(b:summary().phase,"idle"); eq(b:notice(),nil)
    feed(a,{warning,"Step 8 of 10 - Appearance"})
  end)
  for _,key in ipairs(hooks) do _G[key] = saved[key] end
  if not ok then error(err,0) end
  eq(calls,0)
end)

if standalone then print(total.." tests, 0 failures") end
