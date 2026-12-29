local Log = require("stat_log")
local Storage = require("character_storage")
local welcome = "Welcome to Dragon's Gate, Alpha!"
local other = "Welcome to Dragon's Gate, Beta!"
local info = "You are Alpha Tester, a light boned and stocky bodied 28 year old Entropic Male young Monitanian."
local header = "Skill                     Remain Level"
local fatigue = "Due to your diligent training, you have gained additional fatigue!"
local dex = "Your manual dexterity has increased!"
local will = "Your will has increased!"

local function trainer(skill)
  return "There you are given advanced instruction in the "..skill.." skill until your return."
end
local function feed(p,...)
  for i=1,select("#",...) do p:line((select(i,...))) end
end
local function sheet(p,...)
  feed(p,">skill","",header)
  feed(p,...)
  p:line("")
end
local function check(p,expected)
  local rows = p:finish()
  eq(#rows,#expected)
  for i,want in ipairs(expected) do
    local row = rows[i]
    eq(row.stat,want[1])
    eq(row.skill,want[2])
    eq(row.from,want[3])
    eq(row.to,want[4])
    for field in pairs(row) do
      eq(field=="stat" or field=="skill" or field=="from" or field=="to",true)
    end
  end
end

test("stat log requires an exact personal welcome or INFO biography",function()
  local p = Log.new("alpha")
  for _,line in ipairs({"",">info","'Alpha Tester' (1) selected!",">"..welcome,
      "Welcome to Dragon's Gate, Alpha","Welcome to Dragon's Gate, Alphabet!",
      'Someone says, "'..welcome..'"',"[Staff] "..info,info:sub(1,-2),"You are Alpha Tester, a traveler."}) do
    feed(p,line,trainer("Hiding"),will)
  end
  feed(p,">info Alpha","",info,trainer("Hiding"),will)
  feed(p,">info","",info..[[  You are 5'9" and weigh 150 lbs.  You are hungry.]],trainer("First Aid"),will)
  feed(p,info:gsub("Alpha","Beta"),trainer("Hiding"),will)
  feed(p,welcome,trainer("Hiding"),dex)
  check(p,{{"Will","First Aid"},{"Manual Dexterity","Hiding"}})
end)

test("stat log recognizes full winged Dragon INFO and still respects targeted lookups",function()
  local p=Log.new("alpha")
  local bio=info:gsub("young Monitanian","2nd stage, winged Dragon")
  feed(p,">info Alpha",bio,trainer("Hiding"),will)
  feed(p,">info",bio:sub(1,-2),trainer("Hiding"),will)
  feed(p,">info",bio,trainer("First Aid"),will)
  feed(p,bio:gsub("Alpha","Beta"),trainer("Hiding"),dex)
  check(p,{{"Will","First Aid"}})
end)

test("stat log ends personal capture at logout, a menu, disconnect or another character",function()
  for _,boundary in ipairs({">logout","exit","    Dragon's Gate Menu","Returning to menu...",
      "[ ALERT ] - Socket got disconnected.","\7 *** Disconnecting due to inactivity.",
      "Dragon's Gate Character Creator",other}) do
    local p = Log.new("alpha")
    feed(p,welcome)
    sheet(p,"*First Aid  0  3")
    feed(p,trainer("Hiding"),boundary,will,trainer("First Aid"),will)
    sheet(p,"First Aid 200 4")
    feed(p,info,trainer("First Aid"),dex)
    check(p,{{"Manual Dexterity","First Aid"}})
  end
end)

test("stat log accepts only an immediate complete trainer and known stat",function()
  local p = Log.new("alpha")
  local train = trainer("First Aid")
  feed(p,welcome,will,">train raise 42",will,"We do not offer that skill here.",will)
  for _,bad in ipairs({">"..train,'Someone says, "'..train..'"',train:sub(1,-2),
      train.." extra",trainer("Unlisted Skill"),trainer("*Hiding"),"[Staff] "..train}) do
    feed(p,bad,will)
  end
  for _,bad in ipairs({">",">"..will,will:sub(1,-2),will.."!",will.."\0",will.."\n"..will,
      'Someone says, "'..will..'"',"Your skill has increased!",fatigue:sub(1,-2),
      "You now feel more skilled in First Aid.",string.rep(" ",1024)}) do
    feed(p,train,bad,will)
  end
  feed(p,train,fatigue,fatigue,will,train,"","","","","","",will)
  feed(p,train,"",fatigue,"  ",dex,dex,train,will)
  check(p,{{"Manual Dexterity","First Aid"},{"Will","First Aid"}})
end)

test("stat log matches personal raw tables across different trainers in raise order",function()
  local p = Log.new("alpha")
  feed(p,welcome,"skill","",header,"*Pole Weapons              0      1     ",
    "*First Aid                 0      4     ","*Identify Gems/Minerals 0 3","")
  feed(p,trainer("Pole Weapons"),"",dex,trainer("First Aid"),will,info,
    trainer("Identify Gems/Minerals"),"Your perception has increased!")
  feed(p,">SKILLS\r","\r",header.."\r"," Identify Gems/Minerals 400 4",
    " First Aid 550 5"," Piercing Weapons 200 2","[123] 30/30 hp, 40/40 ftg >")
  sheet(p,"First Aid 680 6")
  check(p,{{"Manual Dexterity","Piercing Weapons",1,2},{"Will","First Aid",4,5},
    {"Perception","Identify Gems/Minerals",3,4}})
end)

test("stat log confirms a recorded raise only after the same character returns",function()
  local p = Log.new("alpha")
  feed(p,welcome)
  sheet(p,"*Throw Weapons 0 6")
  feed(p,trainer("Thrown Weapons"),"",dex,"It will take about 1 hr (real-time) to complete your training...",
    "    Dragon's Gate Menu")
  sheet(p,"Thrown Weapons 850 7")
  feed(p,other,trainer("Thrown Weapons"),will)
  sheet(p,"Thrown Weapons 850 7")
  eq(p:finish()[1].to,nil)

  p = Log.new("alpha")
  feed(p,welcome)
  sheet(p,"*Throw Weapons 0 6")
  feed(p,trainer("Thrown Weapons"),dex,">logout",other,trainer("Thrown Weapons"),will)
  sheet(p,"Thrown Weapons 825 5")
  feed(p,welcome)
  sheet(p,"Thrown Weapons 850 7")
  check(p,{{"Manual Dexterity","Thrown Weapons",6,7}})
end)

test("stat log ignores staff, unsolicited, quoted and interrupted skill reports",function()
  local p = Log.new("alpha")
  feed(p,welcome)
  for _,cmd in ipairs({"",">skill Beta","skills Beta","[40] 30/30 hp, 20/20 ftg >SKILL Beta",
      "[Staff] skill","Someone says, skill"}) do
    feed(p,cmd,"",header,"*Hiding 0 9","")
  end
  feed(p,">skill Beta","skill","",header,"*Hiding 0 8","")
  feed(p,">skill","You step away.",header,"*Hiding 0 7","",trainer("Hiding"),will)
  feed(p,">skill",">skills Beta","",header,"Hiding 550 5","")
  sheet(p,"Hiding 200 2")
  feed(p,">skill Beta","",header,"Hiding 900 8","",trainer("Hiding"),dex)
  check(p,{{"Will","Hiding",nil,2},{"Manual Dexterity","Hiding",2}})
end)

test("stat log discards malformed, duplicate, oversized and unfinished tables",function()
  for _,bad in ipairs({"Hiding 1","*Hiding -1 3","Hiding 1 3 extra","Hiding 0 1000000000",
      "Hiding 1000000000 3","Unknown Skill 0 1","Piercing Weapons 0 9",string.rep("X",513)}) do
    local p = Log.new("alpha")
    feed(p,welcome)
    sheet(p,"*Pole Weapons 0 1",bad)
    feed(p,trainer("Piercing Weapons"),will,"skill","",header,"Piercing Weapons 200 2")
    check(p,{{"Will","Piercing Weapons"}})
  end
end)

test("stat log consumes both sides at every trainer including those with no stat",function()
  local p = Log.new("alpha")
  local train = trainer("Spellcasting")
  feed(p,welcome)
  sheet(p,"*Spellcasting 0 1")
  feed(p,train,will,train,"You return to the entry area.",train,dex,train,will)
  sheet(p,"Spellcasting 550 5")
  feed(p,train,train,will)
  check(p,{{"Will","Spellcasting",1},{"Manual Dexterity","Spellcasting"},
    {"Will","Spellcasting",nil,5},{"Will","Spellcasting"}})
end)

test("stat log leaves ambiguous results missing and never fills them from later levels",function()
  local p = Log.new("alpha")
  feed(p,welcome)
  sheet(p,"Hiding 200 2","*Quickdraw 0 2","*First Aid 0 3")
  feed(p,trainer("Hiding"),will,trainer("Quickdraw"),dex,trainer("First Aid"),will,trainer("Biting"),dex)
  sheet(p,"*Hiding 0 2","Quickdraw 400 4","First Aid 100 2","*Biting 0 3")
  sheet(p,"Hiding 300 3","Quickdraw 300 3","First Aid 400 4","Biting 400 4")
  check(p,{{"Will","Hiding",2},{"Manual Dexterity","Quickdraw",2},
    {"Will","First Aid",3},{"Manual Dexterity","Biting"}})
end)

test("stat log shares training levels across distinct stats and suppresses only that recap",function()
  local p = Log.new("alpha")
  feed(p,welcome)
  sheet(p,"*Shield Parry 0 1")
  feed(p,trainer("Shield Use"),"",fatigue,"",dex,"","Your dexterity has increased!",
    "",dex,"Your dexterity has increased!",">",will)
  sheet(p,"Shield Use 200 2")
  feed(p,trainer("Shield Parry"),dex,dex)
  check(p,{{"Manual Dexterity","Shield Use",1,2},{"Dexterity","Shield Use",1,2},
    {"Manual Dexterity","Shield Use",2}})
end)

test("stat log accepts the exact history limit and fails closed on the next distinct raise",function()
  local p = Log.new("alpha")
  local full = Log.new("alpha")
  feed(p,welcome,trainer("First Aid"),dex)
  feed(full,welcome,trainer("First Aid"),dex)
  for i=2,Storage.maxRaises do
    feed(p,trainer("Hiding"),will,will)
    feed(full,trainer("Hiding"),will,will)
  end
  local rows = full:finish()
  eq(#rows,Storage.maxRaises)
  eq(rows[1].stat,"Manual Dexterity")
  eq(rows[#rows].stat,"Will")
  feed(p,dex,other,welcome,trainer("First Aid"),will)
  local result,err = p:finish()
  eq(result,nil)
  eq(err,"limit")
  local fresh = Log.new("alpha")
  feed(fresh,trainer("Hiding"),will)
  check(fresh,{})
end)

test("stat log keeps queued staff biographies and skill lists out of personal raises",function()
  local p=Log.new("alpha")
  feed(p,other,">info Gamma",">info Alpha",info:gsub("Alpha","Gamma"),info,trainer("Hiding"),will)
  feed(p,welcome)
  sheet(p,"*Hiding 0 3")
  feed(p,">skill Gamma",">skill Beta",header,"*Hiding 0 8","",">skill",header,"*Hiding 0 9","")
  feed(p,trainer("Hiding"),will)
  sheet(p,"Hiding 200 4")
  check(p,{{"Will","Hiding",3,4}})
end)

test("stat log keeps a known login through wrapped INFO and accepts a single name",function()
  local p=Log.new("alpha")
  local short=info:gsub("Alpha Tester","Alpha")
  local part=info:match("^(.+ year old)")
  feed(p,part,trainer("Hiding"),will,short,trainer("First Aid"),will)
  feed(p,welcome,part,"Entropic Male young Human.",trainer("Hiding"),dex)
  feed(p,part:gsub("Alpha","Beta"),trainer("Hiding"),will)
  check(p,{{"Will","First Aid"},{"Manual Dexterity","Hiding"}})
end)

test("stat log ignores quoted welcome, trainer and stat notices across chat lines",function()
  local p=Log.new("alpha")
  feed(p,'Someone says, "',welcome,'"',trainer("First Aid"),will)
  feed(p,welcome,'Other says, "',trainer("Hiding"),will,'"',trainer("Biting"),will)
  feed(p,'Other asks, "example',trainer("Hiding"),will,">skill",header,"*Hiding 0 2","",trainer("Hiding"),dex)
  check(p,{{"Will","Biting"},{"Manual Dexterity","Hiding",2}})
end)
