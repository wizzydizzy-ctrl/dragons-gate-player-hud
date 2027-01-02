local Parser=require("command_parser")

local inventory={"Items carried:","  A wooden torch [1.0 lb].","  A wooden torch [0.1 lbs].","  A simple spear [0.5 lbs].","Your inventory totals 1.6 lbs.",">"}
local stat={"Body Armor: 4%.","OR:  18  DR: 70  Move Rate: 6/6 UDs  Dam Bonus: Good/None  Stance: Aggressive","You are in the center of the area!","You are still protected by the 80 hour novice protection.","  ::: Equipment Readied :::","  A simple spear.","  A wooden shield.",">"}
local info={"You are Test Tester, a light boned and stocky bodied 28 year old Entropic Male young Monitanian.  You are 6'10\" and weigh 309 lbs.","HP: 201 of 201  Ftg:  69 of  69  Carry: 15.9 of 380.0 lbs."," Str   Int   Wis   Dex   Agi   Con   Cha   Wil   Voi   Per   App","Good  Low   Fair  Fair  Fair  Good  Good  Good  Aver  Fair  Fair",">"}
local religion={"You are a Novitiate follower of Unknown.","You have earned 57000 favors.","You are Balanced within your Entropic alignment.",">"}
local runes={"You have the following elemental runes available to you...","  force       - 100 weaves remain   healing     -  14 weaves remain","  holy        -  99 weaves remain   vigor       - 100 weaves remain","  light       - 100 weaves remain",">"}
local skills={"Skill                     Remain Level","Biting                    105    4","Clawing                   276    2","Pole Weapons               42    4","Identify Armor Quality    100    1",">"}
local time={"Current time is: Wed Sep  2 00:40:30 2026 EST.","It is now 3:22 am on the 4th day of the 8th month in the year 362.","You have been adventuring for 14 secs this session.",">"}
local namedTime={"Server local time is: Mon Sep 14 01:13:51 2026 (pacific).","Today is the 59th day of Majus in the year 362. The time is 4:29.","You have been adventuring for 4 hrs, 50 mins, 30 secs this session.","[9006] 301/301 hp, 173/173 ftg >"}

test("INFO keeps a multiword race or Dragon stage separate from profession titles",function()
  for _,case in ipairs({
    {"young Usil Elf","Usil Elf","young"},
    {"adolescent San Elf Psion","San Elf","adolescent"},
    {"mature Go-blin-al Psion","Go-blin-al","mature"},
    {"ancient Human Earth RuneMage","Human","ancient"},
    {"young Secian Cleric of the Order of the Heart","Secian","young"},
    {"2nd stage, winged emerald Dragon","Dragon","2nd stage, winged emerald"}
  }) do
    local r=Parser.parseInfo({(info[1]:gsub("young Monitanian",case[1]))})
    eq(r.character.race,case[2]);eq(r.physical.life_stage,case[3])
  end
end)
test("parses inventory items without merging duplicates",function()
  local r=assert(Parser.parseInventory(inventory)); eq(#r.items,3); eq(r.items[1].name,"A wooden torch"); eq(r.items[2].weight,0.1); eq(r.total_weight,1.6)
end)
test("parses staff inventory and accepts the staff vitals prompt",function()
  local lines={'Items carried:','[ 1] "An open large leather backpack" (0d0+0, +AR 0%(+0)) [66.0 lbs]','[ 2] "A massive breathtaking bluesteel war hammer" (3d12+8, +AR 0%(+0)) [7.7 lbs]','Your inventory totals 335.1 lbs.','[199] 301/301 hp, 173/173 ftg >'}
  local r=assert(Parser.parseInventory(lines)); eq(r.items[1].name,"An open large leather backpack"); eq(r.items[2].weight,7.7); eq(Parser.isComplete("inventory",lines),true)
end)
test("rejects incomplete inventory",function() eq(Parser.parseInventory({"Items carried:","  A torch [1.0 lb]."}),nil) end)
test("inventory parses all eight unnumbered player items from the October 8 log",function()
  local lines={"Items equipped:","",
    "  A simple wooden boomerang [3.3 lbs] (right hand)",
    "  A heavy tin armor [22.0 lbs] (body armor)",
    "  A bone shield [2.2 lbs] (shield arm)",
    "  A grey sash of Unknown [0.2 lbs] (on belt)","",
    "Items carried:","",
    "  An open large leather backpack [15.1 lbs]",
    "  A simple wooden long sword [0.2 lbs]",
    "  A simple wooden cudgel [0.5 lbs]",
    "  A simple wooden spear [0.5 lbs]","",
    "Your inventory totals 120.5 lbs.",">"}
  local expected={
    {"A simple wooden boomerang",3.3,"equipped","right hand"},
    {"A heavy tin armor",22,"equipped","body armor"},
    {"A bone shield",2.2,"equipped","shield arm"},
    {"A grey sash of Unknown",.2,"equipped","on belt"},
    {"An open large leather backpack",15.1,"carried"},
    {"A simple wooden long sword",.2,"carried"},
    {"A simple wooden cudgel",.5,"carried"},
    {"A simple wooden spear",.5,"carried"},
  }
  local r=assert(Parser.parseInventory(lines)); eq(#r.items,8); eq(r.total_weight,120.5)
  for index,item in ipairs(expected) do
    eq(r.items[index].name,item[1]); eq(r.items[index].weight,item[2])
    eq(r.items[index].section,item[3]); eq(r.items[index].location,item[4])
  end
  eq(Parser.isComplete("inventory",lines),true)
end)
test("inventory preserves balanced nested locations in numbered and unnumbered rows",function()
  local locations={"legs (pants)","torso (shirt)","body (armor (lining))"}
  for _,prefix in ipairs({'  A test item','[1] "A test item"'}) do
    for _,location in ipairs(locations) do
      local r=assert(Parser.parseInventory({"Items equipped:",
        prefix.." [0.4 lbs] ("..location..")","Your inventory totals 0.4 lbs."}))
      eq(#r.items,1); eq(r.items[1].name,"A test item"); eq(r.items[1].weight,.4)
      eq(r.items[1].section,"equipped"); eq(r.items[1].location,location)
    end
  end
end)
test("inventory rejects unbalanced nested locations and repeated outer blocks",function()
  local tails={"(legs (pants)","(legs pants))","(legs (pants)))","((legs (pants))",
    "(legs )pants))(","(legs (pants)) (torso (shirt))","(legs (pants))(torso (shirt))"}
  for _,prefix in ipairs({'  A malformed item','[1] "A malformed item"'}) do
    for _,tail in ipairs(tails) do
      local r=assert(Parser.parseInventory({"Items equipped:",prefix.." [0.4 lbs] "..tail,
        "  A valid item [1.0 lb] (right hand)","Your inventory totals 1.0 lbs."}))
      eq(#r.items,1); eq(r.items[1].name,"A valid item"); eq(r.items[1].location,"right hand")
    end
  end
end)
test("inventory parses all ten items from the October 8 15-20-10 log",function()
  local lines={"Items equipped:","",
    "  A silver studded snakeskin gauntlets [1.2 lb] (over hands)",
    "  Some plain leather boots [0.9 lbs] (on feet)",
    "  A pair of plain cotton pants [0.4 lbs] (legs (pants))",
    "  A plain cotton shirt [0.2 lbs] (torso (shirt))",
    "  An open canvas sack [0.0 lbs] (on belt)",
    "  A closed small hardened leather sheath [0.2 lbs] (on belt)","",
    "Items carried:","",
    "  An open large leather backpack [41.6 lbs]",
    "  A small vial of healing [0.1 lbs]",
    "  A heavy tin armor [18.0 lbs]",
    "  A two-handed elm lance [6.3 lbs]","",
    "Your inventory totals 68.9 lbs.",">"}
  local expected={
    {"A silver studded snakeskin gauntlets",1.2,"equipped","over hands"},
    {"Some plain leather boots",.9,"equipped","on feet"},
    {"A pair of plain cotton pants",.4,"equipped","legs (pants)"},
    {"A plain cotton shirt",.2,"equipped","torso (shirt)"},
    {"An open canvas sack",0,"equipped","on belt"},
    {"A closed small hardened leather sheath",.2,"equipped","on belt"},
    {"An open large leather backpack",41.6,"carried"},
    {"A small vial of healing",.1,"carried"},
    {"A heavy tin armor",18,"carried"},
    {"A two-handed elm lance",6.3,"carried"},
  }
  local r=assert(Parser.parseInventory(lines)); eq(#r.items,10); eq(r.total_weight,68.9)
  local equipped,carried=0,0
  for index,item in ipairs(expected) do
    local actual=r.items[index]
    eq(actual.name,item[1]); eq(actual.weight,item[2]); eq(actual.section,item[3]); eq(actual.location,item[4])
    if actual.section=="equipped" then equipped=equipped+1 elseif actual.section=="carried" then carried=carried+1 end
  end
  eq(equipped,6); eq(carried,4); eq(Parser.isComplete("inventory",lines),true)
end)
test("unnumbered inventory preserves duplicate rows across equipped and carried sections",function()
  local r=assert(Parser.parseInventory({"Items equipped:","  A wooden torch [1.0 lb] (right hand)",
    "Items carried:","  A wooden torch [1.0 lb]","  A wooden torch [1.0 lb]",
    "  A wooden torch [0.2 lbs].","Your inventory totals 3.2 lbs."}))
  eq(#r.items,4)
  for _,item in ipairs(r.items) do eq(item.name,"A wooden torch") end
  eq(r.items[1].section,"equipped"); eq(r.items[1].location,"right hand")
  for index=2,4 do eq(r.items[index].section,"carried"); eq(r.items[index].location,nil) end
  eq(r.items[2].weight,1); eq(r.items[3].weight,1); eq(r.items[4].weight,.2)
end)
test("new unnumbered inventory rows require indentation and an inventory section",function()
  local r=assert(Parser.parseInventory({"  A row outside inventory [9.0 lbs]",
    "  A row outside inventory [9.0 lbs] (right hand)","  A legacy torch [0.5 lbs].",
    "Items carried:","A row without indentation [9.0 lbs]",
    "  A valid torch [1.0 lb]","Your inventory totals 1.5 lbs."}))
  eq(#r.items,2); eq(r.items[1].name,"A legacy torch"); eq(r.items[1].section,nil)
  eq(r.items[2].name,"A valid torch"); eq(r.items[2].section,"carried")
end)
test("unnumbered inventory rejects malformed weights locations and trailing text",function()
  local r=assert(Parser.parseInventory({"Items equipped:",
    "  A bad item [1..2 lbs] (right hand)","  A bad item [1.0 lbs] extra",
    "  A bad item [1.0 lbs] (right hand) extra","  A bad item [1.0 lbs] ()",
    "  A bad item [1.0 lbs] (right (hand)","  A bad item [1.0 lbs] (right\t hand)",
    "  A bad item [1.0 lbs] ("..string.rep("x",81)..")",
    "  A bad item [1.0 lbs] (right hand) [99.0 lbs].","  [1.0 lbs]",
    "  A valid item [1.0 lb] (right hand)","Your inventory totals 1.0 lbs."}))
  eq(#r.items,1); eq(r.items[1].name,"A valid item"); eq(r.items[1].location,"right hand")
end)
test("inventory retains equipped hand locations and carried items from the new format",function()
  local lines={"Items equipped:",
    '[ 8] "A practice long-bow" (0d0+0, +AR 0%(+0)) [2.2 lbs] (right hand)',
    '[ 9] "A quiver of practice arrows" (0d0+0, +AR 0%(+0)) [0.8 lbs] (left hand)',
    "Items carried:",'[ 1] "An open leather backpack" (0d0+0, +AR 0%(+0)) [66.0 lbs]',
    "Your inventory totals 69.0 lbs.","[199] 299/299 hp, 188/188 ftg >"}
  local r=assert(Parser.parseInventory(lines)); eq(#r.items,3); eq(r.total_weight,69)
  eq(r.items[1].section,"equipped"); eq(r.items[1].location,"right hand"); eq(r.items[1].weight,2.2)
  eq(r.items[2].section,"equipped"); eq(r.items[2].location,"left hand"); eq(r.items[2].weight,.8)
  eq(r.items[3].section,"carried"); eq(r.items[3].location,nil); eq(r.items[3].weight,66)
  eq(Parser.isComplete("inventory",lines),true)
end)
test("inventory preserves duplicates across equipped and carried sections",function()
  local r=assert(Parser.parseInventory({"Items equipped:",'[1] "A wooden torch" [1.0 lb] (right hand)',
    "Items carried:",'[2] "A wooden torch" [0.1 lbs]',"  A wooden torch [0.2 lbs].","Your inventory totals 1.3 lbs."}))
  eq(#r.items,3); eq(r.items[1].name,r.items[2].name); eq(r.items[1].location,"right hand")
  eq(r.items[2].section,"carried"); eq(r.items[3].section,"carried"); eq(r.items[3].weight,.2)
end)
test("inventory does not accept malformed weights or unrelated trailing text",function()
  local r=assert(Parser.parseInventory({"Items equipped:",
    '[1] "A bad item" [1..2 lbs] (right hand)', '[2] "A bad item" [1.0 lbs] (right hand) extra',
    '[3] "A bad item" [1.0 lbs] ()', '[4] "A bad item" [1.0 lbs] (right (hand)',
    '[5] "A bad item" [1.0 lbs] (right\t hand)', '[6] "A valid item" [1.0 lbs] (right hand)',
    "Your inventory totals 1.0 lbs."}))
  eq(#r.items,1); eq(r.items[1].name,"A valid item")
end)
test("malformed indexed inventory cannot fall through to legacy sentence parsing",function()
  local r=assert(Parser.parseInventory({"Items equipped:",
    '  [1] "A fake item" [1.0 lbs] (right hand) [99.0 lbs].',
    '  [2] "A fake item" [1.0 lbs].',
    '  [3] "A fake item" [1..2 lbs].',
    '  A real torch [0.5 lbs].', "Your inventory totals 0.5 lbs."}))
  eq(#r.items,1); eq(r.items[1].name,"A real torch"); eq(r.items[1].weight,.5)
end)
test("parses stat combat protection and readied equipment",function()
  local r=assert(Parser.parseStat(stat)); eq(r.body_armor,4); eq(r.or_rating,18); eq(r.dr,70); eq(r.move.current,6); eq(r.move.maximum,6); eq(r.damage_bonus,"Good/None"); eq(r.stance,"Aggressive"); eq(r.area_position,"center"); eq(r.novice_protected,true); eq(r.equipment[2],"A wooden shield")
end)
test("STAT combat fields parse before a prompt without equipment or posture deltas",function()
  local r=assert(Parser.parseStatCombat({stat[1],stat[2]}))
  eq(r.body_armor,4); eq(r.or_rating,18); eq(r.dr,70); eq(r.move.current,6); eq(r.move.maximum,6)
  eq(r.damage_bonus,"Good/None"); eq(r.stance,"Aggressive"); eq(r.equipment,nil); eq(r.standing,nil)
  eq(Parser.parseStat({stat[1],stat[2]}),nil); eq(Parser.isComplete("stat",{stat[1],stat[2]}),false)
end)
test("STAT parses ANSI prompt prefixes and wrapped combat fields and values",function()
  local lines={"\27[38;5;32m[199] 301/301 hp, 173/173 ftg > Body Armor: 9%.\27[0m",
    "> OR: 25 DR: 115", "Move Rate: 3/", "6 UDs Dam Bonus: Good/", "None Stance:", "Frenzied"}
  local r=assert(Parser.parseStatCombat(lines)); eq(r.body_armor,9); eq(r.or_rating,25); eq(r.dr,115)
  eq(r.move.current,3); eq(r.move.maximum,6); eq(r.damage_bonus,"Good/None"); eq(r.stance,"Frenzied")
  lines[#lines+1]=">"; eq(Parser.isComplete("stat",lines),true); eq(assert(Parser.parseStat(lines)).equipment,nil)
end)
test("STAT combat parser accepts partial fields and rejects malformed values",function()
  local r=assert(Parser.parseStatCombat({"DR: 81", "Stance: Defensive"})); eq(r.dr,81); eq(r.stance,"Defensive"); eq(r.or_rating,nil)
  eq(Parser.parseStatCombat({"OR: 1..2 DR: nope", "Move Rate: 6/x UDs", "Stance: Frenzied<script>"}),nil)
end)
test("STAT reconstructs split labels and units while retaining damage bonus token formats",function()
  local r=assert(Parser.parseStatCombat({"Body Armor:","9%.","OR: 25 DR: 115 Move", "Rate: 3/6", "UDs Dam", "Bonus: 10/+2 Stance:","Normal"}))
  eq(r.body_armor,9); eq(r.or_rating,25); eq(r.dr,115); eq(r.move.current,3); eq(r.move.maximum,6)
  eq(r.damage_bonus,"10/+2"); eq(r.stance,"Normal")
end)
test("Barbarian Berserk is a single stance across status, wrapped rows and strategy changes",function()
  local prefix="OR: 19 DR: 77 Move Rate: 5/5 UDs Dam Bonus: Good/None Stance:"
  for _,word in ipairs({"BERSERK!","Berserk","berserk!","BERSERK"}) do
    eq(Parser.parseStance("Stance: "..word),"Berserk")
    eq(Parser.parseStance("Attack strategy set to: "..word.." -- Charge!"),"Berserk")
    local r=assert(Parser.parseStatCombat({prefix,"\27[31m"..word.."\27[0m"}))
    eq(r.stance,"Berserk");eq(r.or_rating,19);eq(r.dr,77)
    eq(Parser.parseStatCombat({prefix.." "..word}).stance,"Berserk")
  end
  for _,bad in ipairs({"BERSERK!!","Berserk Attack","Normal!","BERSERK! extra","Berserk<script>"}) do
    eq(Parser.parseStatCombat({"Stance: "..bad}),nil)
    eq(Parser.parseStance("Attack strategy set to: "..bad),nil)
  end
  eq(Parser.parseStance("Someone says: Stance: BERSERK!"),nil)
end)

test("standalone strategy confirmations accept alphabetic stances and prompt prefixes",function()
  for _,stance in ipairs({"Frenzied","Aggressive","Normal","Defensive","Cautious"}) do
    for _,prefix in ipairs({"","> ","[199] 301/301 hp, 173/173 ftg > "}) do
      eq(Parser.parseStance("\27[36m"..prefix.."Attack strategy set to: "..stance.." -- Throw caution to the wind.\27[0m"),stance)
    end
  end
  eq(Parser.parseStance("Attack strategy set to: Normal"),"Normal")
  for _,line in ipairs({"A goblin says: Attack strategy set to: Frenzied -- Attack!",
    "Attack strategy set to: Frenzied<script> -- Attack!", "Attack strategy set to: Frenzied2 -- Attack!",
    "Attack strategy set to: Frenzied nonsense", "A goblin stands up.", "  A goblin draws a spear."}) do
    eq(Parser.parseStance(line),nil); eq(Parser.parseStatCombat({line}),nil)
  end
end)
test("complete partial STAT omits absent equipment and unrelated NPC protection",function()
  local r=assert(Parser.parseStat({"Body Armor: 8%.","A goblin has novice protection.",">"}))
  eq(r.body_armor,8); eq(r.equipment,nil); eq(r.novice_protected,nil); eq(r.standing,nil)
  eq(#assert(Parser.parseStat({"Body Armor: 8%.","::: Equipment Readied :::",">"})).equipment,0)
end)
test("STAT equipment section ignores NPC prose after the response boundary",function()
  local r=assert(Parser.parseStat({stat[1],"::: Equipment Readied :::","  A spear.","","  A shield.",
    "A goblin stands up.","  A goblin draws a sword.",">"}))
  eq(#r.equipment,2); eq(r.equipment[2],"A shield"); eq(r.standing,nil)
end)
test("parses info physical data and all attributes",function()
  local r=assert(Parser.parseInfo(info)); eq(r.physical.age,28); eq(r.physical.sex,"Male"); eq(r.physical.height,"6'10\""); eq(r.physical.weight,309); eq(r.attributes.STR,"Good"); eq(r.attributes.APP,"Fair")
end)
test("info parses from its data rows but collector completion waits for a prompt",function()
  local without_prompt={}; for i=1,#info-1 do without_prompt[i]=info[i] end
  local r=assert(Parser.parseInfo(without_prompt)); eq(r.attributes.STR,"Good"); eq(Parser.isComplete("info",without_prompt),false); eq(Parser.isComplete("info",info),true)
end)
test("info tolerates condition text appended to the physical sentence",function()
  local with_conditions={}; for i,line in ipairs(info) do with_conditions[i]=line end
  with_conditions[1]=with_conditions[1].." You are hungry. You are thirsty."
  local r=assert(Parser.parseInfo(with_conditions)); eq(r.physical.weight,309); eq(r.attributes.APP,"Fair")
end)
test("complete unconditioned INFO has an empty condition delta while partial INFO has none",function()
  local biography=[[You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian. You are 7'0" and weigh 247 lbs.]]
  for _,lines in ipairs({{biography,">"},{"\27[32m"..biography.."\27[0m",">"},
    {"You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.",
      [[You are 7'0" and weigh 247 lbs.]],">"}}) do
    local parsed=assert(Parser.parseInfo(lines)); eq(parsed.condition_text,""); eq(Parser.isComplete("info",lines),true)
  end
  for _,lines in ipairs({
    {"Str Int Wis Dex Agi Con Cha Wil Pre Per Luk","Good Good Good Good Good Good Good Good Good Good Good",">"},
    {"HP: 213 of 213 Ftg: 81 of 81 Carry: 174.4 of 354.0 lbs.",">"},
    {"You are Dace Alterac, a young Monitanian.","HP: 213 of 213",">"},
  }) do eq(assert(Parser.parseInfo(lines)).condition_text,nil) end
  eq(Parser.isComplete("info",{biography}),false)
  eq(Parser.isComplete("info",{"You are Dace Alterac, a young Monitanian.",">"}),false)
end)
test("healthy INFO preserves satiated and quenched conditions across standalone ANSI combined and wrapped lines",function()
  local biography=[[You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.  You are 7'0" and weigh 247 lbs.  You are satiated.]]
  for _,lines in ipairs({
    {biography,"Your thirst is quenched.",">"},
    {"\27[32m"..biography.."\27[0m"," \t\27[36mYour thirst is quenched.\27[0m ",">"},
    {biography.." Your thirst is quenched.",">"},
    {"You are Dace Alterac, a delicate boned and skinny bodied 28 year old Entropic Male young Monitanian.",
      [[You are 7'0" and weigh 247 lbs. You are]],"satiated. Your thirst is","quenched.",">"},
  }) do
    local r=assert(Parser.parseInfo(lines)); eq(Parser.isComplete("info",lines),true)
    eq(r.character.full_name,"Dace Alterac"); eq(r.character.race,"Monitanian")
    eq(r.physical.age,28); eq(r.physical.height,[[7'0"]]); eq(r.physical.weight,247)
    eq(r.condition_text,"You are satiated. Your thirst is quenched.")
    local hunger,thirst=require("needs_tracker").detected(r.condition_text)
    eq(hunger,"satiated"); eq(thirst,"quenched")
  end
end)
test("info parses multiword Dragon stage and all attributes",function()
  local lines={"You are Deklan Marrowen, a average boned and wiry-tough bodied 21 year old Entropic Male 1st stage Dragon.  You are 7'1\" and weigh 312 lbs."," Str Int Wis Dex Agi Con Cha Wil Voi Per App","Good Good Great Good Good Good Good Good Good Great Good",">"}
  local r=assert(Parser.parseInfo(lines)); eq(r.character.race,"Dragon"); eq(r.physical.life_stage,"1st stage"); eq(r.attributes.APP,"Good")
end)
test("info reconstructs wrapped Dragon details conditions vitals and expanded ranks",function()
  local lines={
    "You are Deklan Marrowen, a delicate boned and skinny bodied 21 year old Entropic Male 1st stage Dragon.  You are 7'6\" and weigh 292 lbs.  You are hungry.  You are",
    "thirsty.",
    "HP: 213 of 213  Ftg:  81 of  81  Carry: 174.4 of 354.0 lbs.",
    " Str   Int   Wis   Dex   Agi   Con   Cha   Wil   Voi   Per   App",
    "Godly Super Excel Super Super Super Super Super Super Super Super",
    "Use: INFO <subject> for more info.",
    ">",
  }
  local r=assert(Parser.parseInfo(lines)); eq(r.character.full_name,"Deklan Marrowen"); eq(r.character.race,"Dragon"); eq(r.physical.life_stage,"1st stage"); eq(r.physical.weight,292)
  eq(r.condition_text,"You are hungry. You are thirsty."); eq(r.vitals.hp,213); eq(r.vitals.fatigue_max,81); eq(r.vitals.carry,174.4); eq(r.vitals.carry_max,354)
  eq(r.attributes.STR,"Godly"); eq(r.attributes.INT,"Super"); eq(r.attributes.WIS,"Excel"); eq(r.attributes.APP,"Super")
end)
test("info accepts wrapped attribute headers and value rows",function()
  local lines={"Str Int Wis Dex Agi Con","Cha Wil Voi Per App","Godly Super Excel Super Super","Super Super Super Super Super Super",">"}
  local r=assert(Parser.parseInfo(lines)); eq(r.attributes.STR,"Godly"); eq(r.attributes.WIS,"Excel"); eq(r.attributes.APP,"Super")
end)
test("info accepts one attribute header and rank per physical line",function()
  local lines={"Str","Int","Wis","Dex","Agi","Con","Cha","Wil","Voi","Per","App","Awful","Poor","Low","Aver","Fair","Good","Great","Excel","Super","Godly","Fair",">"}
  local r=assert(Parser.parseInfo(lines)); eq(r.attributes.STR,"Awful"); eq(r.attributes.CON,"Good"); eq(r.attributes.PER,"Godly"); eq(r.attributes.APP,"Fair")
end)
test("info keeps uppercase attribute headings out of condition text",function()
  local lines={"You are Deklan Marrowen, a skinny bodied 21 year old Entropic Male 1st stage Dragon. You are 7'6\" and weigh 292 lbs. You are hungry.","STR INT WIS DEX AGI CON CHA WIL VOI PER APP","Godly Super Excel Super Super Super Super Super Super Super Super",">"}
  local r=assert(Parser.parseInfo(lines)); eq(r.condition_text,"You are hungry."); eq(r.attributes.STR,"Godly")
end)
test("info requires its terminal prompt after parsed data",function()
  local lines={">","You are Deklan Marrowen, a skinny bodied 21 year old Entropic Male 1st stage Dragon. You are 7'6\" and weigh 292 lbs."}
  eq(Parser.isComplete("info",lines),false); lines[#lines+1]="Str Int Wis Dex Agi Con Cha Wil Voi Per App"; lines[#lines+1]="Godly Super Excel Super Super Super Super Super Super Super Super"; eq(Parser.isComplete("info",lines),false)
  lines[#lines+1]=">"; eq(Parser.isComplete("info",lines),true)
end)
test("info rejects malformed numeric-only output",function()
  eq(Parser.parseInfo({"HP: 1..2 of 213 Ftg: 8..1 of 81 Carry: 17..4 of 354.0 lbs.",">"}),nil)
end)
test("info retains the optional staff MP column and numeric values",function()
  local lines={" Str Int Wis Dex Agi Con Cha Wil Voi Per App MP","Great Great Great Great Great Great Great Great Great Great Great Great"," 18 18 18 18 18 18 18 18 18 18 18 18","[199] 301/301 hp, 173/173 ftg >"}
  local r=assert(Parser.parseInfo(lines)); eq(r.attributes.STR,"Great"); eq(r.attributes.APP,"Great"); eq(r.attributes.MP,"Great")
  eq(r.attribute_values.STR,18); eq(r.attribute_values.APP,18); eq(r.attribute_values.MP,18); eq(Parser.isComplete("info",lines),true)
end)
test("updated info parses PRE and LUK with an optional staff MP column",function()
  local lines={"You are Test Tester, a light boned and muscular bodied 43 year old Entropic Male adolescent Psycian. You are 7'7\" and weigh 239 lbs.",
    "HP: 299 of 299  Ftg: 188 of 188  Psi: 40 of 40  Carry: 94.9 of 6553.5 lbs.",
    " Str   Int   Wis   Dex   Agi   Con   Cha   Wil   Pre   Per   Luk   MP",
    "Super Super Super Super Super Super Super Super Great Excel Good Super",
    "18 18 18 18 18 18 18 18 17 16 15 18",
    "[5130] 299/299 hp, 188/188 ftg >"}
  local r=assert(Parser.parseInfo(lines))
  eq(r.attributes.PRE,"Great"); eq(r.attributes.PER,"Excel"); eq(r.attributes.LUK,"Good")
  eq(r.attributes.MP,"Super"); eq(r.attribute_values.PRE,17); eq(r.attribute_values.PER,16); eq(r.attribute_values.LUK,15); eq(r.attribute_values.MP,18)
  eq(r.attributes.VOI,nil); eq(r.attributes.APP,nil); eq(Parser.isComplete("info",lines),true)
end)
test("updated info accepts wrapped PRE LUK headers and eleven values",function()
  local lines={"Str Int Wis Dex Agi Con","Cha Wil Pre Per Luk",
    "Awful Poor Low Aver Fair Good","Great Excel Super Godly Fair",">"}
  local r=assert(Parser.parseInfo(lines))
  eq(r.attributes.STR,"Awful"); eq(r.attributes.CON,"Good")
  eq(r.attributes.PRE,"Super"); eq(r.attributes.LUK,"Fair")
end)
test("updated info accepts Superb without retaining a stale attribute snapshot",function()
  local lines={"Str Int Wis Dex Agi Con Cha Wil Pre Per Luk",
    "Superb Great Great Good Good Fair Fair Fair Great Good Superb",">"}
  local r=assert(Parser.parseInfo(lines))
  eq(r.attributes.STR,"Superb"); eq(r.attributes.PRE,"Great"); eq(r.attributes.LUK,"Superb")
end)
test("info keeps distinct staff ranks and numbers aligned including MP",function()
  local lines={"Str Int Wis Dex Agi Con Cha Wil Voi Per App MP","Awful Poor Low Aver Fair Good Great Excel Super Godly Aver Fair","11 12 13 14 15 16 17 18 19 20 21 22","[199] 301/301 hp, 173/173 ftg >"}
  local r=assert(Parser.parseInfo(lines)); eq(r.attributes.STR,"Awful"); eq(r.attributes.CON,"Good"); eq(r.attributes.WIL,"Excel"); eq(r.attributes.PER,"Godly"); eq(r.attributes.APP,"Aver")
  eq(r.attributes.MP,"Fair"); eq(r.attribute_values.STR,11); eq(r.attribute_values.APP,21); eq(r.attribute_values.MP,22)
end)
test("info accepts a wrapped optional MP header rank and numeric row",function()
  local r=assert(Parser.parseInfo({"Str Int Wis Dex Agi Con","Cha Wil Pre Per Luk","MP",
    "Awful Poor Low Aver Fair Good","Great Excel Super Godly Fair","Superb",
    "1 2 3 4 5 6","7 8 9 10 11","12",">"}))
  eq(r.attributes.STR,"Awful"); eq(r.attributes.LUK,"Fair"); eq(r.attributes.MP,"Superb")
  eq(r.attribute_values.STR,1); eq(r.attribute_values.LUK,11); eq(r.attribute_values.MP,12)
end)
test("info does not invent MP and malformed numeric rows preserve ranks only",function()
  local header="Str Int Wis Dex Agi Con Cha Wil Pre Per Luk"
  local ranks="Awful Poor Low Aver Fair Good Great Excel Super Godly Fair"
  local r=assert(Parser.parseInfo({header,ranks,"1 2 3 4 5 6 7 8 9 10 11",">"}))
  eq(r.attributes.MP,nil); eq(r.attribute_values.MP,nil); eq(r.attribute_values.LUK,11)
  for _,numbers in ipairs({"1 2 3 4 5 6 7 8 9 10", "1 2 3 4 5 6 7 8 9 10 1..2", "1 2 3 4 5 6 7 8 9 10 9999999"}) do
    r=assert(Parser.parseInfo({header,ranks,numbers,">"})); eq(r.attributes.LUK,"Fair"); eq(next(r.attribute_values),nil)
  end
end)
test("missing or partial MP never discards eleven confirmed characteristic ranks",function()
  local header="Str Int Wis Dex Agi Con Cha Wil Pre Per Luk MP"
  local ranks="Awful Poor Low Aver Fair Good Great Excel Super Godly Fair"
  for _,tail in ipairs({"Use: INFO <subject> for more info.","Su",">"}) do
    local r=assert(Parser.parseInfo({header,ranks,tail,">"}))
    eq(r.attributes.STR,"Awful"); eq(r.attributes.LUK,"Fair"); eq(r.attributes.MP,nil)
  end
  local r=assert(Parser.parseInfo({header,ranks.." Su","1 2 3 4 5 6 7 8 9 10 11",">"}))
  eq(r.attributes.LUK,"Fair"); eq(r.attributes.MP,nil); eq(r.attribute_values.LUK,11)
end)
test("optional MP allows eleven numeric values but rejects malformed numeric rows",function()
  local header="Str Int Wis Dex Agi Con Cha Wil Pre Per Luk MP"
  local ranks="Awful Poor Low Aver Fair Good Great Excel Super Godly Fair"
  for _,suffix in ipairs({""," Superb"}) do
    local r=assert(Parser.parseInfo({header,ranks..suffix,"1 2 3 4 5 6 7 8 9 10 11","Use: INFO <subject> for more info.",">"}))
    eq(r.attribute_values.STR,1); eq(r.attribute_values.LUK,11); eq(r.attribute_values.MP,nil)
    r=assert(Parser.parseInfo({header,ranks..suffix,"1 2 3 4 5 6","7 8 9 10 11",">"}))
    eq(r.attribute_values.LUK,11); eq(r.attribute_values.MP,nil)
    r=assert(Parser.parseInfo({header,ranks..suffix,"1 2 3 4 5 6 7 8 9 10 11 bad",">"}))
    eq(next(r.attribute_values),nil); eq(r.attributes.LUK,"Fair")
  end
end)
test("info locates a valid rank row through harmless interleaved lines",function()
  local lines={" Str Int Wis Dex Agi Con Cha Wil Voi Per App","",">","info","great GOOD fair Aver low Poor awful Good Fair Aver Great",">"}
  local r=assert(Parser.parseInfo(lines)); eq(r.attributes.STR,"Great"); eq(r.attributes.APP,"Great"); eq(Parser.isComplete("info",lines),true)
end)
test("info accepts attributes independently of physical details",function()
  local lines={"Str Int Wis Dex Agi Con Cha Wil Voi Per App","Good Good Good Good Good Good Good Good Good Good Good",">"}; local r=assert(Parser.parseInfo(lines)); eq(r.attributes.STR,"Good"); eq(r.physical.age,nil)
end)
test("detects completed command responses",function() eq(Parser.isComplete("inventory",inventory),true); eq(Parser.isComplete("inventory",{"Items carried:","Your inventory totals 0 lbs."}),false); eq(Parser.isComplete("stat",stat),true); eq(Parser.isComplete("info",info),true); eq(Parser.isComplete("info",{"You are Test"}),false) end)
test("parses info religion rank deity balance and alignment",function()
  local r=assert(Parser.parseReligion(religion)); eq(r.rank,"Novitiate"); eq(r.deity,"Unknown"); eq(r.favors,57000); eq(r.balance,"Balanced"); eq(r.alignment,"Entropic"); eq(Parser.isComplete("info religion",religion),true)
end)
test("parses an undedicated staff character religion response",function()
  local lines={"You have not yet dedicated to a deity.","You are Balanced within your Entropic alignment.","[199] 301/301 hp, 173/173 ftg >"}
  local r=assert(Parser.parseReligion(lines)); eq(r.rank,"None"); eq(r.deity,"None"); eq(r.balance,"Balanced"); eq(Parser.isComplete("info religion",lines),true)
end)
test("parses both rune columns and sorts lowest remaining first",function()
  local r=assert(Parser.parseRunes(runes)); eq(#r.items,5); eq(r.items[1].name,"Healing"); eq(r.items[1].remaining,14); eq(r.items[2].name,"Holy"); eq(r.items[5].name,"Vigor"); eq(Parser.isComplete("info magick",runes),true); eq(Parser.isComplete("info mag",runes),true)
  eq(Parser.parseRunes({runes[1],runes[2]}),nil); eq(Parser.parseRunes({runes[2],">"}),nil)
end)
test("parses every skill and ranks by level then lowest remaining uses",function()
  local r=assert(Parser.parseSkills(skills)); eq(#r.items,4)
  eq(r.items[1].name,"Pole Weapons"); eq(r.items[1].level,4); eq(r.items[1].remain,42)
  eq(r.items[2].name,"Biting"); eq(r.items[3].name,"Clawing"); eq(r.items[4].name,"Identify Armor Quality")
end)
test("skill parsing requires a header rows and final prompt",function()
  eq(Parser.parseSkills({"Skill Remain Level","Biting 100 1"}),nil)
  eq(Parser.parseSkills({"Biting 100 1",">"}),nil)
  eq(Parser.isComplete("skill",skills),true)
end)
test("owned blank boundary skill parsing retains strict header and nonempty row requirements",function()
  eq(Parser.parseSkills({"Skill Remain Level",""},true),nil)
  eq(Parser.parseSkills({"Biting 100 1",""},true),nil)
  eq(Parser.parseSkills({"Skill Remain Level","Biting 100 1",""}),nil)
  local parsed=assert(Parser.parseSkills({"Skill Remain Level","Biting 100 1",""},true))
  eq(#parsed.items,1); eq(parsed.items[1].name,"Biting")
end)
test("staff skill output strips readiness markers and completes on vitals prompt",function()
  local lines={"Skill Remain Level","*Psionics 0 50"," First Aid 0 50","[199] 301/301 hp, 173/173 ftg >"}
  local r=assert(Parser.parseSkills(lines)); eq(r.items[1].name,"First Aid"); eq(r.items[2].name,"Psionics"); eq(Parser.isComplete("skill",lines),true)
end)
test("skill parsing ignores a stale prompt before its header",function()
  local contaminated={"You are Balanced within your Entropic alignment.",">","Skill                     Remain Level","Biting                    105    4","Clawing                   276    2"}
  eq(Parser.parseSkills(contaminated),nil); contaminated[#contaminated+1]=">"
  local r=assert(Parser.parseSkills(contaminated)); eq(#r.items,2)
end)
test("parses game time and completes only at the prompt",function()
  local r=assert(Parser.parseTime(time)); eq(r.hour,3); eq(r.minute,22); eq(r.day,4); eq(r.month,8); eq(r.year,362)
  eq(Parser.parseTime({time[1],time[2]}),nil); eq(Parser.isComplete("time",time),true)
  local pm={time[1],"It is now 12:07 pm on the 4th day of the 8th month in the year 362.",time[3],">"}
  eq(assert(Parser.parseTime(pm)).hour,12)
  local midnight={time[1],"It is now 12:07 am on the 4th day of the 8th month in the year 362.",time[3],">"}
  eq(assert(Parser.parseTime(midnight)).hour,0)
end)
test("parses named game months from Dragon's Gate 4.0.9.4",function()
  local r=assert(Parser.parseTime(namedTime)); eq(r.hour,4); eq(r.minute,29); eq(r.day,59); eq(r.month,4); eq(r.month_name,"Majus"); eq(r.year,362); eq(r.days_per_month,60); eq(r.months_per_year,6)
  eq(Parser.parseTime({namedTime[1],namedTime[2],namedTime[3]}),nil); eq(Parser.isComplete("time",namedTime),true)
end)

local actionRuneHeader="You have the following elemental runes available to you..."
local invalidActionRuneRows={
  {name="malformed second column",rows={"  force - 3 weaves remain   healing - ??? weaves remain"}},
  {name="malformed separate row",rows={"  force - 3 weaves remain","  healing - ??? weaves remain"}},
  {name="trailing garbage",rows={"  force - 3 weaves remain trailing garbage"}},
  {name="second column suffix",rows={"  force - 3 weaves remain   healing - 4 weaves remain trailing garbage"}},
  {name="unsafe semicolon name",rows={"  force - 3 weaves remain","  healing;quit - 4 weaves remain"}},
  {name="unsafe digit name",rows={"  force - 3 weaves remain","  healing2 - 4 weaves remain"}},
  {name="unsafe underscore name",rows={"  force - 3 weaves remain","  life_force - 4 weaves remain"}},
  {name="unsafe hyphen name",rows={"  force - 3 weaves remain","  life-force - 4 weaves remain"}},
  {name="unsafe quoted name",rows={"  force - 3 weaves remain",'  "healing" - 4 weaves remain'}},
}
local function actionLines(header,rows,ending)
  local lines={header}
  for _,row in ipairs(rows) do lines[#lines+1]=row end
  lines[#lines+1]=ending or ">"
  return lines
end
for _,case in ipairs(invalidActionRuneRows) do
  test("action response validator rejects rune "..case.name.." rather than accepting a parsed subset",function()
    for _,command in ipairs({"info mag","info magic","info magick"}) do
      local valid,err=Parser.validateActionResponse(command,actionLines(actionRuneHeader,case.rows))
      eq(valid,nil); eq(type(err),"string"); assert(#err>0)
    end
  end)
end
test("action response validator rejects malformed skill rows and unconsumed suffixes",function()
  for _,row in ipairs({"Dodging ??? 2","Dodging 0 ???","Dodging 0 2 trailing garbage","Dodging 0 2;quit"}) do
    for _,ending in ipairs({">",""}) do
      local valid,err=Parser.validateActionResponse("skill",actionLines("Skill Remain Level",{"Brawling 0 4",row},ending))
      eq(valid,nil); eq(type(err),"string"); assert(#err>0)
    end
  end
end)
test("action response validator accepts complete two-column rune tables with ANSI and staff prompts",function()
  for _,command in ipairs({"info mag","info magic","info magick"}) do
    for _,prompt in ipairs({">","[199] 301/301 hp, 173/173 ftg >"}) do
      local lines={"\27[33m"..actionRuneHeader.."\27[0m","",
        "\27[32m  force - 3 weaves remain   healing - 20 weaves remain\27[0m",
        "  life force - 0 weaves remain   light - 1 weave remain","\27[0m"..prompt.."\27[0m"}
      local valid,err=Parser.validateActionResponse(command,lines); eq(valid,true); eq(err,nil)
      local parsed=assert(Parser.parseRunes(lines)); eq(#parsed.items,4); eq(parsed.items[1].name,"Life force")
      eq(parsed.items[1].remaining,0); eq(parsed.items[4].name,"Healing")
    end
  end
end)
test("Cure-all keeps its full name in both columns and explicit None cannot mix with counts",function()
  for _,row in ipairs({" cure-all - 4 weaves remain   restore - 6 weaves remain",
      " comfort - 7 weaves remain   cure-all - 4 weaves remain"}) do
    local lines=actionLines(actionRuneHeader,{row})
    local ok,_,vetted=Parser.validateActionResponse("info magick",lines)
    eq(ok,true)
    for _,data in ipairs({lines,vetted}) do
      local result=assert(Parser.parseRunes(data))
      eq(#result.items,2);eq(result.items[1].name,"Cure-all");eq(result.items[1].remaining,4)
    end
  end
  local empty=actionLines(actionRuneHeader,{"None."})
  assert(Parser.validateActionResponse("info magick",empty))
  eq(#assert(Parser.parseRunes(empty)).items,0)
  for _,rows in ipairs({{"None.","None."},{"None."," cure-all - 0 weaves remain"},
      {" force - 1 weave remain","None."},{" cure-all-extra - 1 weave remain"}}) do
    local lines=actionLines(actionRuneHeader,rows)
    eq(Parser.validateActionResponse("info magick",lines),nil)
    eq(Parser.parseRunes(lines),nil)
  end
end)

test("action response validator accepts confirmed empty rune tables but rejects a missing header",function()
  for _,prompt in ipairs({">","[199] 301/301 hp, 173/173 ftg >"}) do
    local lines={actionRuneHeader,"",prompt}
    local valid,err=Parser.validateActionResponse("info magick",lines); eq(valid,true); eq(err,nil)
    eq(#assert(Parser.parseRunes(lines)).items,0)
  end
  local valid,err=Parser.validateActionResponse("info magick",{"force - 3 weaves remain",">"})
  eq(valid,nil); eq(type(err),"string"); assert(#err>0)
end)

local tailRuneRows={
  actionRuneHeader,
  "  blending    -  99 weaves remain   disruption  -  61 weaves remain",
  "  force       -  97 weaves remain   holy        -  86 weaves remain",
  "  vigor       -  39 weaves remain   dexterity   -  93 weaves remain",
  "  movement    -  92 weaves remain   strength    -  88 weaves remain",
  "  translocation - 91 weaves remain   aegis       -  97 weaves remain",
  "  barrier     -  88 weaves remain",
}
local modifierHeading="You may use the following modifier runes upon them..."
local shapeHeading="You may use them with the following shapes..."
local runeFooter="See INFO RUNESPELLS for memorized corridors."
local runeTail={modifierHeading,""," small average","",shapeHeading,"",
  " aura blast chi mist eagle body"," spirit","",runeFooter,""}
local function tailRuneResponse(tail,prompt)
  local lines={}
  for _,line in ipairs(tailRuneRows) do lines[#lines+1]=line end
  for _,line in ipairs(tail or runeTail) do lines[#lines+1]=line end
  if prompt then lines[#lines+1]=prompt end
  return lines
end
local function assertTailRunes(parsed)
  local expected={{"Vigor",39},{"Disruption",61},{"Holy",86},{"Barrier",88},
    {"Strength",88},{"Translocation",91},{"Movement",92},{"Dexterity",93},
    {"Aegis",97},{"Force",97},{"Blending",99}}
  eq(#parsed.items,11)
  for index,rune in ipairs(expected) do
    eq(parsed.items[index].name,rune[1]); eq(parsed.items[index].remaining,rune[2])
  end
end
test("rune tail headings validate and modifier and shape lists stay out of action data",function()
  for _,command in ipairs({"info mag","info magic","info magick"}) do
    for _,prompt in ipairs({">","[199] 301/301 hp, 173/173 ftg >"}) do
      local lines=tailRuneResponse(nil,prompt)
      local original={}; for index,line in ipairs(lines) do original[index]=line end
      local valid,err,vetted=Parser.validateActionResponse(command,lines)
      eq(valid,true); eq(err,nil); eq(type(vetted),"table")
      assertTailRunes(assert(Parser.parseRunes(lines)))
      assertTailRunes(assert(Parser.parseRunes(vetted)))
      eq(Parser.isComplete(command,lines),true)
      for _,line in ipairs(vetted) do
        local plain=line:match("^%s*(.-)%s*$")
        eq(plain=="small average",false); eq(plain=="aura blast chi mist eagle body",false)
        eq(plain=="spirit",false)
      end
      eq(#lines,#original)
      for index,line in ipairs(original) do eq(lines[index],line) end
    end
  end
end)
test("each recognized rune tail boundary accepts a complete elemental table",function()
  for _,tail in ipairs({{modifierHeading," small average"},{shapeHeading," spirit"},{runeFooter}}) do
    local lines=tailRuneResponse(tail,">")
    lines[1]="\27[33m"..lines[1].."\27[0m"
    lines[#tailRuneRows+1]="\27[32m"..lines[#tailRuneRows+1].."\27[0m"
    local valid,err,vetted=Parser.validateActionResponse("info magick",lines)
    eq(valid,true); eq(err,nil); assertTailRunes(assert(Parser.parseRunes(vetted)))
  end
end)
test("a recognized rune tail never excuses malformed elemental rows before it",function()
  for _,case in ipairs(invalidActionRuneRows) do
    local lines=tailRuneResponse(nil,">")
    for index=#case.rows,1,-1 do table.insert(lines,#tailRuneRows+1,case.rows[index]) end
    local valid,err=Parser.validateActionResponse("info magick",lines)
    eq(valid,nil); eq(type(err),"string"); assert(#err>0)
  end
end)
test("unexpected numeric and weave rows in rune tails cannot become renewal data",function()
  for _,heading in ipairs({modifierHeading,shapeHeading}) do
    for _,row in ipairs({"  1 2 3","  small - 0 weaves remain","  force - 0 weaves remain"}) do
      local lines=tailRuneResponse({heading,row,runeFooter},">")
      -- The sidebar may retain the confirmed elementals; an owned action fails closed.
      assertTailRunes(assert(Parser.parseRunes(lines)))
      local valid,err=Parser.validateActionResponse("info mag",lines)
      eq(valid,nil); eq(type(err),"string"); assert(#err>0)
    end
  end
end)
test("partial modifier and shape lists are irrelevant to runes but still require a terminal prompt",function()
  for _,tail in ipairs({{modifierHeading},{modifierHeading," sm"},
      {modifierHeading," small average",shapeHeading," au"},{runeFooter}}) do
    local lines=tailRuneResponse(tail)
    table.insert(lines,1,">") -- A stale prompt before the rune header is not terminal.
    eq(Parser.parseRunes(lines),nil); eq(Parser.isComplete("info magick",lines),false)
    local valid,err=Parser.validateActionResponse("info magick",lines)
    eq(valid,nil); eq(type(err),"string")
    lines[#lines+1]=">"
    valid,err=Parser.validateActionResponse("info magick",lines)
    eq(valid,true); eq(err,nil); assertTailRunes(assert(Parser.parseRunes(lines)))
  end
end)

test("rune preview parsing and strict validation require a recognized tail boundary",function()
  for _,tail in ipairs({{modifierHeading},{shapeHeading},{runeFooter}}) do
    local lines=tailRuneResponse(tail)
    assertTailRunes(assert(Parser.parseRunes(lines,true)))
    for _,command in ipairs({"info mag","info magic","info magick"}) do
      local valid,err,vetted=Parser.validateActionResponse(command,lines,true)
      eq(valid,true); eq(err,nil); eq(type(vetted),"table")
      assertTailRunes(assert(Parser.parseRunes(vetted,true)))
      valid,err=Parser.validateActionResponse(command,lines)
      eq(valid,nil); eq(type(err),"string")
    end
    eq(Parser.parseRunes(lines),nil); eq(Parser.isComplete("info magick",lines),false)
  end
  for _,lines in ipairs({{actionRuneHeader,tailRuneRows[2]},
      {actionRuneHeader,tailRuneRows[2],""},tailRuneResponse({""}),
      {modifierHeading," small average"},{shapeHeading," spirit"},{runeFooter}}) do
    eq(Parser.parseRunes(lines,true),nil)
    local valid,err=Parser.validateActionResponse("info magick",lines,true)
    eq(valid,nil); eq(type(err),"string")
  end
end)
test("strict rune preview rejects unsafe and numeric tail text before the final prompt",function()
  for _,row in ipairs({"  small;quit","  aura<script>","  small 1","  1 2 3",
      "  small - 0 weaves remain","  force - 0 weaves remain"}) do
    local lines=tailRuneResponse({modifierHeading,row})
    local valid,err=Parser.validateActionResponse("info mag",lines,true)
    eq(valid,nil); eq(type(err),"string"); assert(#err>0)
    assertTailRunes(assert(Parser.parseRunes(lines,true)))
  end
end)

test("rune parsing rejects conflicting duplicate counts in columns rows and normalized names",function()
  local cases={
    {" force - 97 weaves remain   FORCE - 0 weaves remain"},
    {" force - 0 weaves remain"," Force - 97 weaves remain"},
    {" life force - 14 weaves remain"," LIFE   FORCE - 15 weaves remain"},
  }
  for _,rows in ipairs(cases) do
    for _,preview in ipairs({false,true}) do
      local lines=actionLines(actionRuneHeader,rows,preview and modifierHeading or ">")
      local parsed,err=Parser.parseRunes(lines,preview)
      eq(parsed,nil); eq(type(err),"string"); assert(#err>0)
      -- A terminal prompt ends the capture even when parsing must reject its counts.
      eq(Parser.isComplete("info magick",lines),not preview)
    end
  end
end)
test("rune parsing deduplicates identical counts case insensitively and collapses name spaces",function()
  for _,ending in ipairs({">","[199] 301/301 hp, 173/173 ftg >",modifierHeading,shapeHeading,runeFooter}) do
    local preview=not Parser.isPrompt(ending)
    local lines=actionLines(actionRuneHeader,{
      " force - 0 weaves remain   Force - 0 weaves remain",
      "\27[32m FORCE - 0 weaves remain   life   force - 14 weaves remain\27[0m",
      " Life Force - 14 weaves remain",
      " LIFE    FORCE - 14 weaves remain   healing - 20 weaves remain",
    },ending)
    local original={}; for index,line in ipairs(lines) do original[index]=line end
    local parsed=assert(Parser.parseRunes(lines,preview))
    eq(#parsed.items,3)
    eq(parsed.items[1].name,"Force"); eq(parsed.items[1].remaining,0)
    eq(parsed.items[2].name,"Life force"); eq(parsed.items[2].remaining,14)
    eq(parsed.items[3].name,"Healing"); eq(parsed.items[3].remaining,20)
    eq(#lines,#original); for index,line in ipairs(original) do eq(lines[index],line) end
  end
end)
test("recognized conflicting chat rune counts never override raw or vetted rune data",function()
  for _,preview in ipairs({false,true}) do
    local lines={actionRuneHeader," force - 97 weaves remain",
      'Tester (ESP): "force - 0 weaves remain"',modifierHeading," small average"}
    if not preview then lines[#lines+1]=">" end
    local parsed,err=Parser.parseRunes(lines,preview)
    eq(err,nil); eq(type(parsed),"table"); eq(#parsed.items,1)
    eq(parsed.items[1].name,"Force"); eq(parsed.items[1].remaining,97)
    local valid,validationError,vetted=Parser.validateActionResponse("info magick",lines,preview)
    eq(valid,true); eq(validationError,nil)
    parsed=assert(Parser.parseRunes(vetted,preview))
    eq(#parsed.items,1); eq(parsed.items[1].name,"Force"); eq(parsed.items[1].remaining,97)
  end
end)
test("action response validator accepts unknown valid skill names readiness markers and blank boundaries",function()
  for _,ending in ipairs({">","[199] 301/301 hp, 173/173 ftg >",""}) do
    local lines={"\27[33mSkill Remain Level\27[0m","*Psionics 0 50",
      "\27[32mFuture Unknown Skill 0 3\27[0m","Swimming 10 2",ending}
    local valid,err=Parser.validateActionResponse("skill",lines); eq(valid,true); eq(err,nil)
    local parsed=assert(Parser.parseSkills(lines,ending=="")); eq(#parsed.items,3)
    eq(parsed.items[1].name,"Psionics"); eq(parsed.items[2].name,"Future Unknown Skill")
  end
end)
test("action response validator ignores recognized interleaved chat and training announcements",function()
  local notices={'Aerin (ELDER): "healing - 0 weaves remain"','Tester (ESP): "force - 0 weaves remain"',
    "[GM] Aerin: Future Skill 0 999",'Aerin says, "life force - 0 weaves remain"',
    "You now feel more skilled in Brawling."}
  for _,command in ipairs({"info magick","skill"}) do
    local lines={command=="skill" and "Skill Remain Level" or actionRuneHeader,
      command=="skill" and "Brawling 0 4" or "force - 3 weaves remain"}
    for _,notice in ipairs(notices) do lines[#lines+1]=notice end
    lines[#lines+1]=command=="skill" and "Future Unknown Skill 10 2" or "healing - 20 weaves remain"
    lines[#lines+1]=">"
    local original={}; for index,line in ipairs(lines) do original[index]=line end
    local valid,err,vetted=Parser.validateActionResponse(command,lines); eq(valid,true); eq(err,nil)
    eq(type(vetted),"table"); eq(#vetted,4)
    for index,line in ipairs(original) do eq(lines[index],line) end
    eq(#lines,#original)
    for _,line in ipairs(vetted) do for _,notice in ipairs(notices) do eq(line==notice,false) end end
    local parsed=assert(command=="skill" and Parser.parseSkills(vetted) or Parser.parseRunes(vetted))
    eq(#parsed.items,2)
    eq(parsed.items[1].name,command=="skill" and "Brawling" or "Force")
    eq(command=="skill" and parsed.items[1].remain or parsed.items[1].remaining,command=="skill" and 0 or 3)
  end
end)
test("manual rune and skill parsers retain permissive display behavior for malformed rows",function()
  local runeLines=actionLines(actionRuneHeader,{"force - 3 weaves remain","healing - ??? weaves remain"})
  local parsed=assert(Parser.parseRunes(runeLines)); eq(#parsed.items,1); eq(parsed.items[1].name,"Force")
  parsed=assert(Parser.parseSkills(actionLines("Skill Remain Level",{"Brawling 0 4","Dodging ??? 2"})))
  eq(#parsed.items,1); eq(parsed.items[1].name,"Brawling")
end)


test("vetted rune preview and prompt-only data exclude recognized ESP chat between elemental rows",function()
  local notice='Tester (ESP): "healing - 0 weaves remain"'
  eq(assert(require("chat_parser").parse(notice,"Tester")).category,"MENTAL")
  for _,ending in ipairs({modifierHeading,">","[199] 301/301 hp, 173/173 ftg >"}) do
    local preview=not Parser.isPrompt(ending)
    local lines={actionRuneHeader," force - 97 weaves remain",notice," vigor - 39 weaves remain",ending}
    for _,command in ipairs({"info mag","info magic","info magick"}) do
      local valid,err,vetted=Parser.validateActionResponse(command,lines,preview)
      eq(valid,true); eq(err,nil); eq(#vetted,4)
      local parsed=assert(Parser.parseRunes(vetted,preview))
      eq(#parsed.items,2); eq(parsed.items[1].name,"Vigor"); eq(parsed.items[1].remaining,39)
      eq(parsed.items[2].name,"Force"); eq(parsed.items[2].remaining,97)
      eq(#lines,5); eq(lines[3],notice)
      local rawParsed=assert(Parser.parseRunes(lines,preview))
      eq(#rawParsed.items,2); eq(rawParsed.items[1].name,"Vigor"); eq(rawParsed.items[1].remaining,39)
      eq(rawParsed.items[2].name,"Force"); eq(rawParsed.items[2].remaining,97)
    end
  end
end)
test("rune parsing stops at the first terminal prompt before later rows and response headers",function()
  for _,prompt in ipairs({">","[199] 301/301 hp, 173/173 ftg >"}) do
    for _,later in ipairs({{" healing - 0 weaves remain"},{actionRuneHeader," force - 99 weaves remain"}}) do
      local lines={">",actionRuneHeader," force - 3 weaves remain",prompt}
      for _,line in ipairs(later) do lines[#lines+1]=line end
      lines[#lines+1]=prompt
      local valid,err,vetted=Parser.validateActionResponse("info magick",lines)
      eq(valid,true); eq(err,nil); eq(#assert(Parser.parseRunes(vetted)).items,1)
      local parsed=assert(Parser.parseRunes(lines))
      eq(#parsed.items,1); eq(parsed.items[1].name,"Force"); eq(parsed.items[1].remaining,3)
    end
  end
end)
local otherRecognizedRuneChat={
  {name="room shouts",line='Aerin shouts, "healing - 0 weaves remain"'},
  {name="whispers",line='Aerin whispers to you, "healing - 0 weaves remain"'},
  {name="Psycian links",line='You pick up Aerin\'s Psycian link, "healing - 0 weaves remain"'},
  {name="staff sends",line='Aerin sends: healing - 0 weaves remain'},
}
for _,notice in ipairs(otherRecognizedRuneChat) do
  test("owned rune validation ignores recognized "..notice.name.." in elemental and tail output",function()
    assert(require("chat_parser").parse(notice.line,"Tester"))
    for _,inTail in ipairs({false,true}) do
      for _,command in ipairs({"info mag","info magic","info magick"}) do
        for _,prompt in ipairs({">","[199] 301/301 hp, 173/173 ftg >"}) do
          local lines={actionRuneHeader," force - 3 weaves remain"}
          if not inTail then lines[#lines+1]=notice.line end
          lines[#lines+1]=modifierHeading
          if inTail then lines[#lines+1]=notice.line end
          lines[#lines+1]=" small average"; lines[#lines+1]=shapeHeading
          lines[#lines+1]=" spirit"; lines[#lines+1]=runeFooter; lines[#lines+1]=prompt
          local valid,err,vetted=Parser.validateActionResponse(command,lines)
          eq(valid,true); eq(err,nil)
          local parsed=assert(Parser.parseRunes(vetted))
          eq(#parsed.items,1); eq(parsed.items[1].name,"Force"); eq(parsed.items[1].remaining,3)
        end
      end
    end
  end)
end


local extendedRuneChat={
  {name="directed room speech",category="ROOM",frames={
    'Ocinaiya says to Suupidosutaa in Elvish, "%s"',
    'Eilan asks Atrax in Secian, "%s"',
    'Ocinaiya asks in Elvish to Suupidosutaa, "%s"',
  }},
  {name="actor-facing directed asks",category="OWN",frames={
    'You ask Atrax, "%s"',
    'You ask Atrax in Secian, "%s"',
  }},
  {name="actor-facing directed says",category="OWN",frames={
    'You say to Atrax, "%s"',
    'You say to Atrax in Secian, "%s"',
    'You say in Secian to Atrax, "%s"',
  }},
  {name="contact thoughts",category="MENTAL",frames={
    'Aeron Del\'mar thinks to you, "%s"',
    'You pick up Seaux\'s thoughts, "%s" [r-1]',
    'You pick up Faolann\'s thoughts echoing through the area, "%s"',
  }},
  {name="Secian links",category="SECIAN",frames={
    'You pick up Marcelline\'s Secian link, "%s" [r-1]',
    'You pick up Shayla\'s Secian link, "%s" [r-0]',
    'You pick up Nythriss\'a\'s Secian link, "%s"',
  }},
  {name="staff voices",category="STAFF",frames={
    'You hear the voice of Wizzy say, "%s"',
    'You hear the voice of Nythriss\'a ask, "%s"',
    'You hear the voice of Wizzy ask Tamalon, "%s"',
  }},
}
for _,case in ipairs(extendedRuneChat) do
  test("raw and owned rune parsing ignore existing "..case.name.." framing",function()
    for _,frame in ipairs(case.frames) do
      -- Use only framing already supported by chat_parser. The payload tests
      -- both a conflicting count and a rune absent from the real table.
      local notice=string.format(frame,"force - 0 weaves remain   healing - 0 weaves remain")
      eq(assert(require("chat_parser").parse(notice,"Dace Alterac")).category,case.category)
      for _,ansi in ipairs({false,true}) do
        local chat=ansi and "\27[35m"..notice.."\27[0m" or notice
        for _,mode in ipairs({"bare prompt","preview","tail"}) do
          for _,prompt in ipairs({">","[199] 301/301 hp, 173/173 ftg >"}) do
            local preview=mode=="preview"
            local lines={actionRuneHeader," force - 97 weaves remain"}
            if mode~="tail" then lines[#lines+1]=chat end
            lines[#lines+1]=" vigor - 39 weaves remain"
            if preview then lines[#lines+1]=modifierHeading
            elseif mode=="tail" then
              for _,line in ipairs({modifierHeading,chat," small average",
                  shapeHeading,chat," spirit",runeFooter,chat}) do lines[#lines+1]=line end
            end
            if not preview then lines[#lines+1]=prompt end
            local original={}; for index,line in ipairs(lines) do original[index]=line end
            for _,command in ipairs({"info mag","info magic","info magick"}) do
              local valid,err,vetted=Parser.validateActionResponse(command,lines,preview)
              eq(valid,true); eq(err,nil)
              for _,parsed in ipairs({assert(Parser.parseRunes(lines,preview)),
                  assert(Parser.parseRunes(vetted,preview))}) do
                eq(#parsed.items,2)
                eq(parsed.items[1].name,"Vigor"); eq(parsed.items[1].remaining,39)
                eq(parsed.items[2].name,"Force"); eq(parsed.items[2].remaining,97)
              end
              eq(#lines,#original); for index,line in ipairs(original) do eq(lines[index],line) end
            end
          end
        end
      end
    end
  end)
end


test("novice protection clears only on a complete combat report",function()
  local lines={"Body Armor: 4%.","OR: 18 DR: 70 Move Rate: 6/6 UDs Dam Bonus: Good/None Stance: Normal"}
  eq(assert(Parser.parseStatCombat(lines)).novice_protected,nil)
  lines[3]=">"
  eq(assert(Parser.parseStat(lines)).novice_protected,false)
end)
return {inventory=inventory,stat=stat,info=info,religion=religion,skills=skills,time=time}
