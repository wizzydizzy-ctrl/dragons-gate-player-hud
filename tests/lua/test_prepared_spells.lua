local Spells=require("prepared_spells")

-- Sanitized INFO RUNE and INFO MAG excerpts from the December 24 player log.
local title="You have prepared the following corridors..."
local columns="Corridor   Name                 Name       Al #cast"
local rows={
  "1          Force fist           (fist    )[N] 4",
  "2          Warrior's agility    (or      )[N] 4",
  "3          Warrior's dexterity  (dex     )[N] 5",
  "4          Warrior's strength   (str     )[N] 4",
  "5          Warrior's shield     (shield  )[N] 5",
  "6          Mighty strike        (strike  )[N] 2",
  "7          Mighty dodge         (dodge   )[N] 2",
  "8          Warrior's might      (might   )[N] 2",
  "9          Warrior's armor      (armor   )[N] 2",
  "10         War cry              (war     )[N] 2",
}
local elements="You have the following elemental runes available to you..."
local magic={elements,"","   force       -  62 weaves remain   metal       -  59 weaves remain",
  "   strength    -  60 weaves remain   agility     -  58 weaves remain",
  "   dexterity   -  57 weaves remain   war         -  64 weaves remain","",
  "You may use the following modifier runes upon them...","","None.","",
  "You may use them with the following shapes...",""," armor       aura        burst       chant       fist        shield",
  " strike","","See INFO RUNESPELLS for memorized corridors.",""}
local vitals="[199] 301/301 hp, 173/173 ftg >"

local function tracker()
  local a={clock=100,changes=0}
  function a:epoch() return self.clock end
  setmetatable(a,{__index=function(_,key) error("unexpected adapter use: "..key) end})
  local t
  t=Spells.new(a,function(...)
    eq(select("#",...),0)
    a.changes=a.changes+1
    a.snapshot=t:status()
  end)
  return t,a
end

local function feed(t,lines)
  for _,line in ipairs(lines) do t:onLine(line) end
end

local function seed()
  local t,a=tracker()
  t:onOutgoing("info rune")
  feed(t,{title,"",columns,rows[10],""})
  eq(t:status().items[1].name,"War cry")
  return t,a
end

test("prepared spells publish all ten corridors once, only after the terminating blank",function()
  local t,a=tracker()
  eq(t:status().known,false); eq(#t:status().items,0)
  t:onOutgoing("info rune")
  feed(t,{"",title,"",columns})
  feed(t,rows)
  eq(a.changes,0); eq(t:status().known,false)
  feed(t,{"  ","",">"})
  eq(a.changes,1); eq(a.snapshot.known,true); eq(#a.snapshot.items,10)
  local first=a.snapshot.items[1]
  eq(first.number,1); eq(first.name,"Force fist"); eq(first.alias,"fist")
  eq(first.alignment,"N"); eq(first.casts,4)
  eq(a.snapshot.items[2].alias,"or"); eq(a.snapshot.items[3].name,"Warrior's dexterity")
  eq(a.snapshot.items[3].casts,5); eq(a.snapshot.items[10].number,10)
  eq(a.snapshot.items[10].name,"War cry"); eq(a.snapshot.items[10].casts,2)
  first.name="changed"; a.snapshot.items[2]=nil
  eq(t:status().items[1].name,"Force fist"); eq(t:status().items[2].alias,"or")
end)

test("queued skill, tac, info rune and info mag keep their separate responses",function()
  local t,a=tracker()
  for i,cmd in ipairs({"info mag","info magic"}) do
    t:onOutgoing("skill"); t:onOutgoing("tac"); t:onOutgoing("info rune"); t:onOutgoing(cmd)
    feed(t,{"","Skill                     Remain Level"," Biting                    749    5",
      "*Sharp Weapons             0      5"," Spellcasting              197    2","",
      "Standing in front of you at 4 UDs, is:","practice target, practice target, practice target",
      "Standing in this rank is:","Player","",title,"",columns})
    feed(t,rows)
    eq(a.changes,i-1)
    feed(t,{"",""}); feed(t,magic)
    eq(a.changes,i); eq(#t:status().items,10); eq(t:status().items[1].casts,4)
  end
end)

test("prepared spells accept exact aliases, ANSI, prompt prefixes and full boundaries",function()
  for i,cmd in ipairs({"  INFO\t RuNe  ","info runes","info runespell","info runespells"}) do
    local t,a=tracker()
    t:onOutgoing(cmd)
    feed(t,{"\27[32m"..vitals.." "..title.."\27[0m","","\27[1m"..columns.."\27[0m",
      "\27[34m"..rows[2].."\27[0m\r",rows[4]})
    eq(a.changes,0)
    t:onLine(({">",vitals,elements,"Skill   Remain Level"})[i])
    eq(a.changes,1); eq(t:status().items[1].number,2); eq(t:status().items[2].number,4)
    feed(t,magic); eq(a.changes,1)
  end
end)

test("historical corridors retain gaps, numbered and duplicate aliases and large cast counts",function()
  local t=tracker()
  t:onOutgoing("info runespells")
  feed(t,{title,"",columns,"2          Vigor touch          (v1      )[N] 1316",
    "3          Touch of illness     (i1      )[N] 449",
    "4          Righteous globe      (unnamed )[N] 1",
    "8          Dragon strike        (unnamed )[N] 1",
    "40         Nature's fury        (fury    )[N] 2",""})
  local items=t:status().items
  eq(#items,5); eq(items[1].number,2); eq(items[1].alias,"v1"); eq(items[1].casts,1316)
  eq(items[3].alias,"unnamed"); eq(items[4].alias,"unnamed"); eq(items[5].number,40)
end)

test("only a complete explicit None under a prepared corridors title clears known spells",function()
  for _,heading in ipairs({title,"You have prepared the following corridors."}) do
    local t,a=seed()
    t:onOutgoing("info rune")
    feed(t,{heading,"","None."})
    eq(a.changes,1); eq(#t:status().items,1)
    t:onLine("")
    eq(a.changes,2); eq(t:status().known,true); eq(#t:status().items,0)
  end
end)

test("unsolicited, echoed, quoted, targeted and unrelated requests cannot claim spells",function()
  for _,cmd in ipairs({"","info","info mag","info magic","info runestone","info rune other",
      "info runespells Other","info other rune","info rune;look","info rune\nlook","say info rune"}) do
    local t,a=tracker()
    t:onOutgoing(cmd)
    feed(t,{">info rune",title,"",columns,rows[1],"",">"})
    eq(a.changes,0); eq(t:status().known,false)
  end
  local t,a=seed()
  t:onOutgoing("info rune")
  feed(t,{'Someone says, "'..title..'"',columns,rows[1],"","None.",">"})
  feed(t,magic)
  eq(a.changes,1); eq(t:status().items[1].number,10)
end)

test("target and self lookups overlapping in either order cannot publish a foreign list",function()
  for _,targetFirst in ipairs({false,true}) do
    local t,a=seed()
    t:onOutgoing(targetFirst and "info rune Other" or "info runes")
    t:onOutgoing(targetFirst and "info runespells" or "INFO RUNESPELLS Other")
    feed(t,{title,"",columns,rows[1],"",title,"","None.","",">"})
    eq(a.changes,1); eq(t:status().items[1].number,10)
    t:onOutgoing("info rune")
    feed(t,{title,columns,rows[1],">"})
    eq(a.changes,2); eq(t:status().items[1].number,1)
  end
end)

test("another self command cannot claim a queued target after the first self reply ends",function()
  local t,a=seed()
  t:onOutgoing("info rune")
  t:onOutgoing("info rune Other")
  feed(t,{title,"",columns,rows[1],"",">"})
  t:onOutgoing("info rune")
  feed(t,{title,"",columns,rows[2],"",">"})
  eq(a.changes,1); eq(t:status().items[1].number,10)
  feed(t,{title,columns,rows[3],""})
  eq(a.changes,1); eq(t:status().items[1].number,10)
  t:onOutgoing("info rune")
  feed(t,{title,columns,rows[4],""})
  eq(a.changes,2); eq(t:status().items[1].number,4)
end)

test("a targeted request during a table discards partial rows without losing the next clean lookup",function()
  local t,a=seed()
  t:onOutgoing("info rune")
  feed(t,{title,columns,rows[1]})
  t:onOutgoing("info runespell Other")
  feed(t,{rows[2],"",">",title,"","None.","",">"})
  eq(a.changes,1); eq(t:status().items[1].number,10)
  t:onOutgoing("info rune")
  feed(t,{title,columns,rows[3],""})
  eq(a.changes,2); eq(t:status().items[1].number,3)
end)

test("two queued self lookups each own exactly one reply",function()
  local t,a=tracker()
  t:onOutgoing("info rune"); t:onOutgoing("info runespells")
  feed(t,{title,columns,rows[1],"",title,columns,rows[2],"",title,columns,rows[3],""})
  eq(a.changes,2); eq(t:status().items[1].number,2)
end)

test("a later targeted request gets its own timeout even at the end of a previous one",function()
  local t,a=seed()
  t:onOutgoing("info rune Other")
  a.clock=109; t:onOutgoing("info rune Another")
  a.clock=111; t:tick(); t:onOutgoing("info rune")
  feed(t,{title,columns,rows[1],""})
  eq(a.changes,1); eq(t:status().items[1].number,10)
  a.clock=120; t:tick(); t:onOutgoing("info rune")
  feed(t,{title,columns,rows[2],""})
  eq(a.changes,2); eq(t:status().items[1].number,2)
end)

test("excessive preamble output drops ownership even before the clock advances",function()
  local t,a=seed()
  t:onOutgoing("info rune")
  for i=1,300 do t:onLine("unrelated output") end
  feed(t,{title,columns,rows[1],""})
  eq(a.changes,1); eq(t:status().items[1].number,10)
end)

test("invalid rows and false boundaries discard the entire replacement",function()
  local t,a=seed()
  for _,bad in ipairs({rows[1],"0 Force fist (fist)[N] 4","2 Force fist (fist)[N]",
      "2 Force fist (fist)[N] -4","2 Force fist (fist)[N] 4 extra","2 Force fist ()[N] 4",
      "2 Force fist (bad alias)[N] 4","2 Force fist (fist)[NN] 4","2 <tag> (fist)[N] 4",
      "2 Force fist (fist)[N] "..string.rep("9",100),string.rep("z",2050),
      "None.",title,columns,">say hello",vitals.."look","[chat] >","unexpected text"}) do
    t:onOutgoing("info rune")
    feed(t,{title,"",columns,rows[1],bad,rows[3],"",">"})
    eq(a.changes,1); eq(t:status().items[1].number,10)
  end
end)

test("missing headings, empty tables and mixed sections never imply known empty",function()
  local t,a=seed()
  for _,lines in ipairs({{columns,rows[1],""},{title,rows[1],""},{title,"",">"},
      {title,columns,""},{title,columns,vitals},{title,"",columns,elements},
      {title,"None.",rows[1],""},{title,"",elements,"","None.",""},magic}) do
    t:onOutgoing("info rune")
    feed(t,lines)
    eq(a.changes,1); eq(t:status().items[1].number,10)
  end
end)

test("clock expiry rejects delayed headings, rows and terminators even without a tick",function()
  local t,a=seed()
  for _,lines in ipairs({{},{title,""},{title,columns,rows[1]},{title,"None."}}) do
    t:onOutgoing("info rune")
    feed(t,lines)
    a.clock=a.clock+1; t:tick()
    eq(a.changes,1)
    a.clock=a.clock+10
    if #lines<3 then t:tick() end
    feed(t,{"",title,columns,rows[1],"",">"})
    eq(a.changes,1); eq(t:status().items[1].number,10)
  end
end)

test("reset forgets the prior character and disarms a partial capture",function()
  local t,a=seed()
  t:onOutgoing("info rune"); feed(t,{title,columns,rows[1]})
  t:reset()
  eq(t:status().known,false); eq(#t:status().items,0)
  local changes=a.changes
  feed(t,{rows[2],"",title,columns,rows[3],">"})
  eq(a.changes,changes); eq(t:status().known,false)
  t:onOutgoing("info runespells")
  feed(t,{title,columns,rows[2],""})
  eq(t:status().items[1].number,2); eq(a.changes,changes+1)
end)
