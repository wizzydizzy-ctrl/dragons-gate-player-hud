local View=require("view")
local ChatChannels=require("chat_channels")
local ColorPreferences=require("color_preferences")
local RollerAudio=require("autoroller_audio")
local VIEW_CONTRACT=string.rep("a",64)
local SETTINGS_CONTRACT=string.rep("b",64)
test("name panel displays only the current language and supports compact and narrow layouts",function()
  local t={accent="#fff",jade="#abc",muted="#888",text="#eee"}
  local c={full_name="Test Tester",race="Human",class="Fighter",language="Go-blin-al"}
  local layout={body_font=16,heading_font=21,left=270,panel_padding=16}
  local function content() return View.identityContent(c,t,layout):gsub("<[^>]+>","") end
  assert(content():find("Language: Go-blin-al",1,true))
  layout.left=150;assert(content():find("Lang: Go-blin-al",1,true))
  layout.mode="compact";assert(View.headerContent(layout,t,c.full_name,c.language):find("Go-blin-al",1,true))
  c.language=nil;eq(content():find("Lang",1,true),nil)
end)
test("compact HP shows posture while the combat card is hidden",function()
  local v={hp={current=191,maximum=214}}
  local layout={mode="compact",console_width=750}
  eq(View.healthLabel(v,layout,2),"Health  191 / 214")
  v.sitting=true
  eq(View.healthLabel(v,layout,4),"HP 191/214 · Sitting")
  v.unconscious=true
  eq(View.healthLabel(v,layout,4),"HP 191/214 · Unconscious")
  v.unconscious,v.sitting,v.standing=false,false,true
  eq(View.healthLabel(v,layout,2),"HP 191/214 · Standing")
  layout.mode="wide"
  eq(View.healthLabel(v,layout,2),"Health  191 / 214")
  layout.mode="medium";layout.console_width=520
  eq(View.healthLabel(v,layout,4),"HP  191 / 214")
end)
test("rich text receives an explicit responsive font size",function()
  eq(View.withFont("Status",20),"<span style='font-size:20px'>Status</span>")
end)
test("portable list font selection chooses an available fixed-width family",function()
  eq(View.monospaceFont({Menlo=true}),"Menlo")
  eq(View.monospaceFont({Consolas=true,["Courier New"]=true}),"Consolas")
  eq(View.monospaceFont({}),"Courier New")
end)

test("identity and right rail content remain separate",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local character={full_name="Test Tester",race="Monitanian",class="Fighter",alignment="entropy"}
  local identity=View.identityContent(character,theme,layout)
  local equipment=View.equipmentContent({weapon_readied=true,shield_readied=false,gold=3,silver=9},theme,layout)
  eq(identity:find("Test Tester",1,true)~=nil,true); eq(identity:find("Monitanian",1,true)~=nil,true)
  eq(identity:find("Fighter",1,true)~=nil,true); eq(identity:find("Entropic",1,true),nil)
  eq(identity:find("EQUIPMENT",1,true)==nil,true); eq(equipment:find("Test Tester",1,true)==nil,true)
  eq(equipment:find("EQUIPMENT",1,true)~=nil,true); eq(equipment:find("WEALTH",1,true)==nil,true)
end)
test("identity omits current and legacy religious standings without changing rows or character data",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local needs={hunger={status="satiated"},thirst={status="quenched"}}
  for _,role in ipairs({{"Human","Fighter","Fighter"},{"Dragon","None","3rd Stage"}}) do
    for _,alignment in ipairs({"order","entropy","chaos","Orderly","Entropic","Chaotic"}) do
      local character={full_name="Synthetic Tester",race=role[1],class=role[2],
        physical={age=28,sex="Male",height="6'10\"",life_stage="3rd stage"},
        deity="Unknown",religion="Novitiate",favors=57000,religious_balance="Balanced",
        alignment=alignment,religious_alignment=alignment}
      local saved,savedPhysical={},{}
      for key,value in pairs(character) do saved[key]=value end
      for key,value in pairs(character.physical) do savedPhysical[key]=value end
      local identity=View.identityContent(character,theme,layout,needs)
      local visible=identity:gsub("<br>","\n"):gsub("<[^>]+>","")
      eq(visible,"Synthetic Tester\n"..role[1].." · "..role[3]..
        "\n28 · Male · 6'10\"\nUnknown · Novitiate · 57,000\nFood: Satiated · Water: Quenched")
      local _,breaks=identity:gsub("<br>",""); eq(breaks,4)
      eq(identity:find("<br><br>",1,true),nil)
      for key,value in pairs(saved) do eq(character[key],value) end
      for key,value in pairs(character) do eq(value,saved[key]) end
      for key,value in pairs(savedPhysical) do eq(character.physical[key],value) end
      for key,value in pairs(character.physical) do eq(value,savedPhysical[key]) end
    end
  end
end)
test("identity omits partial unknown and missing standings without leaving an empty row",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  for _,standing in ipairs({
    {religious_balance="Balanced"},{alignment="order"},{alignment="entropy"},{alignment="chaos"},
    {alignment="Orderly"},{alignment="Entropic"},{alignment="Chaotic"},{religious_alignment="Orderly"},
    {religious_balance="Unknown",alignment="Unknown"},{religious_balance="Unrecognized",alignment="Unrecognized"},
    {religious_balance="",alignment=""},{},
  }) do
    local character={full_name="Synthetic Tester",race="Human",class="Fighter",
      religious_balance=standing.religious_balance,alignment=standing.alignment,religious_alignment=standing.religious_alignment}
    local identity=View.identityContent(character,theme,layout)
    local visible=identity:gsub("<br>","\n"):gsub("<[^>]+>","")
    eq(visible,"Synthetic Tester\nHuman · Fighter\nFood: — · Water: —")
    local _,breaks=identity:gsub("<br>",""); eq(breaks,2)
    eq(identity:find("<br><br>",1,true),nil)
    eq(character.religious_balance,standing.religious_balance); eq(character.alignment,standing.alignment)
    eq(character.religious_alignment,standing.religious_alignment)
  end
end)
test("identity preserves escaping of retained fields after removing religious standings",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local character={full_name="<Name&Tester>",race="<Race&Human>",class="<Class&Fighter>",
    physical={age="<Age&28>",sex="<Sex&Male>",height="<Height&6'10\">"},
    deity="<Deity&Unknown>",religion="<Devotion&Novitiate>",favors=57000,
    religious_balance="<Balance&Balanced>",alignment="<Alignment&Orderly>"}
  local identity=View.identityContent(character,theme,layout,{hunger={status="ok"},thirst={status="quenched"}})
  local visible=identity:gsub("<br>","\n"):gsub("<[^>]+>","")
  eq(visible,"&lt;Name&amp;Tester&gt;\n&lt;Race&amp;Human&gt; · &lt;Class&amp;Fighter&gt;\n"..
    "&lt;Age&amp;28&gt; · &lt;Sex&amp;Male&gt; · &lt;Height&amp;6'10\"&gt;\n"..
    "&lt;Deity&amp;Unknown&gt; · &lt;Devotion&amp;Novitiate&gt; · 57,000\nFood: Ok · Water: Quenched")
  for _,fields in ipairs({character,character.physical}) do
    for _,value in pairs(fields) do if type(value)=="string" then eq(identity:find(value,1,true),nil) end end
  end
end)
test("identity displays food and water while vital bars remain resource-only",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local identity=View.identityContent({full_name="Test",race="Dragon",class="Fighter"},theme,layout,{hunger={status="ravenous"},thirst={status="parched"}})
  eq(identity:find("Food:",1,true)~=nil,true); eq(identity:find("Ravenous",1,true)~=nil,true)
  eq(identity:find("Water:",1,true)~=nil,true); eq(identity:find("Parched",1,true)~=nil,true)
end)
test("names pane distinguishes startup unknown and per-side jade Ok defaults",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  for _,case in ipairs({
    {"unknown","unknown","—","—",theme.muted,theme.muted},
    {"ok","ok","Ok","Ok",theme.jade,theme.jade},
    {"hungry","ok","Hungry","Ok","#d6a84b",theme.jade},
    {"ok","thirsty","Ok","Thirsty",theme.jade,"#d6a84b"},
    {"satiated","quenched","Satiated","Quenched",theme.jade,theme.jade},
    {"full","quenched","Full","Quenched",theme.jade,theme.jade},
    {"full","sloshing","Full","Sloshing",theme.jade,"#d6a84b"},
    {"ok","sloshing","Ok","Sloshing",theme.jade,"#d6a84b"},
  }) do
    local identity=View.identityContent({full_name="Dace Alterac",race="Monitanian",class="Fighter"},theme,layout,
      {hunger={status=case[1]},thirst={status=case[2]}})
    for index,label in ipairs({"Food","Water"}) do
      eq(identity:find(label..": </span><span style='color:"..case[index+4].."'><b>"..case[index+2].."</b>",1,true)~=nil,true)
    end
  end
end)
test("food and water identity labels follow confirmed eating and drinking transitions",function()
  local Needs=require("needs_tracker")
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local tracker=Needs.new({epoch=function() return 42 end})
  assert(tracker:onLine("You are ravenous. You are parched."))
  for _,case in ipairs({
    {"You're no longer ravenous, only hungry now!","Hungry","Parched","#d6a84b","#d34a42"},
    {"You're no longer parched, only thirsty now!","Hungry","Thirsty","#d6a84b","#d6a84b"},
    {"You're no longer hungry.","Ok","Thirsty",theme.jade,"#d6a84b"},
    {"You're no longer thirsty.","Ok","Quenched",theme.jade,theme.jade},
    {"You're full, time to stop eating for a while.","Full","Quenched",theme.jade,theme.jade},
    {"You're sloshing, you've been drinking so much. Time to stop drinking for a while.","Full","Sloshing",theme.jade,"#d6a84b"},
  }) do
    assert(tracker:onLine("\7\27[32m[199] 147/147 hp, 60/60 ftg > "..case[1].."\27[0m"))
    local html=View.identityContent({full_name="Test",race="Human",class="Fighter"},theme,layout,tracker:status())
    for index,label in ipairs({"Food","Water"}) do
      assert(html:find(label..": </span><span style='color:"..case[index+3].."'><b>"..case[index+1].."</b>",1,true),case[1])
    end
  end
end)
test("names pane shows Food Satiated and Water Quenched in jade",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local identity=View.identityContent({full_name="Dace Alterac",race="Monitanian",class="Fighter"},theme,layout,
    {hunger={status="satiated"},thirst={status="quenched"}})
  local visible=identity:gsub("<[^>]+>","")
  eq(visible:find("Food: Satiated",1,true)~=nil,true); eq(visible:find("Water: Quenched",1,true)~=nil,true)
  for _,label in ipairs({"Satiated","Quenched"}) do
    eq(identity:find("<span style='color:"..theme.jade.."'><b>"..label.."</b></span>",1,true)~=nil,true)
  end
  eq(visible:find("Food: OK",1,true),nil)
end)
test("dragon identity displays its lifecycle stage instead of an empty class",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  for _,stage in ipairs({"1st stage","2nd stage","3rd stage","4th stage","2nd stage, winged","4th Stage, winged ruby"}) do
    local identity=View.identityContent({full_name="Test",race="Dragon",class="None",physical={life_stage=stage}},theme,layout)
    local expected=stage:match("^%S+").." Stage"
    eq(identity:find("Dragon · "..expected,1,true)~=nil,true); eq(identity:find("Dragon · None",1,true),nil)
  end
end)
test("equipment uses its smaller dedicated font",function()
  local html=View.equipmentContent({},{accent="#da5",jade="#7b8"},{body_font=20,equipment_font=15})
  eq(html:find("font%-size:15px")~=nil,true)
  eq(html:find("<br><br>",1,true),nil)
end)

test("visible header removes protocol wording",function()
  local h=View.headerContent({mode="wide",body_font=20,heading_font=25},{accent="#d8ae53",jade="#72bd82",text="#fff",muted="#777"},"Test Tester")
  eq(h:find("GMCP",1,true),nil); eq(h:find("LIVE",1,true),nil); eq(h:find("DRAGONS GATE",1,true)~=nil,true); eq(h:find("Real Time:",1,true),nil)
end)
test("header clock uses the responsive clock-specific font",function()
  local h=View.clockContent({mode="medium",body_font=16,heading_font=21,header_clock_font=10},{accent="#da5",jade="#7b8",text="#fff",muted="#777"},{real_time="12:41:06 AM",game_time="3:24 AM",period="Night"})
  eq(h:find("font%-size:10px")~=nil,true)
  eq(h:find("Real Time:",1,true)~=nil,true); eq(h:find("Game Time:",1,true)~=nil,true); eq(h:find("Night",1,true)~=nil,true)
end)
test("inventory truncates without splitting rows",function()
  local rows=View.inventoryRows({{name="One",weight=1},{name="Two",weight=2},{name="Three",weight=3}},2)
  eq(#rows,2); eq(rows[1].name,"One"); eq(rows[2].label,"+2 more"); eq(rows[2].overflow,2)
end)
test("inventory footer renders currency and carry capacity without redundant total",function()
  local theme={accent="#d8ae53",muted="#91a098",gold="#e0b84f",silver="#c0c0c0"}
  local html=View.inventoryContent({items={},total_weight=0},{gold=12,silver=34,carry={current=25.7,maximum=255,percent=10.1}},theme,{inventory_font=18},4)
  eq(html:find("WEALTH",1,true),nil)
  eq(html:find("Total",1,true),nil); eq(html:find("Carry <b>25.7/255</b>",1,true)~=nil,true); eq(html:find("10.1%",1,true)~=nil,true)
  eq(html:find("12gp",1,true)~=nil,true); eq(html:find("34sp",1,true)~=nil,true)
  eq(html:find("color:#e0b84f",1,true)~=nil,true); eq(html:find("color:#c0c0c0",1,true)~=nil,true)
  eq(html:find("12gp",1,true)<html:find("34sp",1,true),true)
end)
test("narrow inventory footers wrap complete carry data instead of clipping it",function()
  local lines,tooltip=View.inventoryFooterLines({gold=12345,silver=98765,carry={current=174.4,maximum=354,percent=49.3}},{gold="#gold",silver="#silver",muted="#muted"},12)
  local html=table.concat(lines,"<br>")
  eq(html:find("12345gp",1,true)~=nil,true); eq(html:find("98765sp",1,true)~=nil,true)
  eq(html:find("174.4/354",1,true)~=nil,true); eq(html:find("49.3%",1,true)~=nil,true)
  eq(tooltip,"Carry: 174.4 / 354 / 49.3%")
end)
test("inventory content width follows the longest retained item",function()
  eq(View.inventoryRequiredColumns({{name="Torch",weight=.1}}),36)
  eq(View.inventoryRequiredColumns({{name=string.rep("x",80),weight=12.3}})>80,true)
  eq(View.inventoryRequiredColumns({{name=string.rep("x",300),weight=1}}),160)
end)
test("skill rows use stable aligned name level and remaining columns",function()
  local header=View.skillHeader(24); local short=View.skillLine({name="Biting",level=4,remain=105},24); local long=View.skillLine({name="Identify Armor Quality",level=1,remain=7},24)
  eq(header:find("LVL",1,true)~=nil,true); eq(header:find("USES",1,true)~=nil,true)
  eq(short:find("4",1,true),long:find("1",1,true)); eq(short:find("105",1,true)+2,long:find("7",1,true))
end)
test("skill display names abbreviate identify categories without changing source data",function()
  local cases={
    {"Identify Gems/Minerals","ID Gems"},
    {"Identify Weapon Quality","ID Weapon"},
    {"Identify Armor Quality","ID Armor"},
    {"Identify Magick","ID Magick"},
  }
  for _,case in ipairs(cases) do
    local skill={name=case[1],level=3,remain=100}
    local row=View.skillLine(skill,20,2,3,4)
    eq(row:sub(1,20):match("^%s*(.-)%s*$"),case[2])
    eq(skill.name,case[1])
  end
end)
test("sidebar maps renamed skills to current labels without mutating captured names",function()
  local cases={{"Pole Weapons","Piercing Weapons"},{"Throw Weapons","Thrown Weapons"},{"Shield Parry","Shield Use"}}
  for _,case in ipairs(cases) do
    for _,name in ipairs({case[1],case[2]}) do
      local skill={name=name,level=4,remain=100}
      local row=View.skillLine(skill,24,2,3,4)
      eq(row:sub(1,24):match("^%s*(.-)%s*$"),case[2])
      eq(skill.name,name)
      eq(row:sub(26,28):match("^%s*(.-)%s*$"),"4")
      eq(row:sub(30,33):match("^%s*(.-)%s*$"),"100")
    end
  end
end)
test("identity details render while attributes move to the top strip",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local identity=View.identityContent({full_name="Test Tester",race="Monitanian",class="Fighter",alignment="entropy",physical={age=28,sex="Male",height="6'10\""}},theme,layout)
  local details=View.detailsContent({body_armor=4,or_rating=18,dr=70,stance="Aggressive"},{STR="Good",APP="Fair"},theme,layout,{roundtime=8,position=1})
  local equipment,tip=View.equipmentContent({right="A spear",left="A shield"},theme,layout)
  local strip=View.attributeStripContent({STR="Good",APP="Fair"},theme,{attribute_strip_font=12})
  eq(identity:find("28",1,true)~=nil,true); eq(details:find("Aggressive",1,true)~=nil,true); eq(details:find("STR",1,true),nil)
  eq(details:find("COMBAT",1,true)~=nil,true); eq(details:find("CHARACTER",1,true),nil)
  eq(details:find("Roundtime",1,true)~=nil,true); eq(details:find("Position",1,true)~=nil,true)
  eq(strip:find("STR",1,true)~=nil,true); eq(strip:find("Good",1,true)~=nil,true); eq(strip:find("APP",1,true)~=nil,true); eq(strip:find("Fair",1,true)~=nil,true)
  assert(equipment:find("A spear",1,true) and equipment:find("A shield",1,true))
  for _,label in ipairs({"RH","LH","BA","None"}) do assert(equipment:find(label,1,true)) end
  for _,label in ipairs({"Right Hand","Left Hand","Body Armor"}) do assert(tip:find(label,1,true) and not equipment:find(label,1,true)) end
  eq(equipment:find("READY",1,true),nil)
end)
test("attribute strip includes MP only when INFO confirmed its rank",function()
  local theme={muted="#91a098"}; local layout={attribute_strip_font=12}
  local plain=View.attributeStripContent({STR="Good",LUK="Fair"},theme,layout)
  eq(plain:find(">MP<",1,true),nil)
  local staff=View.attributeStripContent({STR="Good",PRE="Great",LUK="Fair",MP="Super"},theme,layout)
  assert(staff:find(">MP<",1,true)); assert(staff:find("<b>Super</b>",1,true)); assert(staff:find(">PRE<",1,true))
  local old=View.attributeStripContent({VOI="Good",APP="Fair",MP="Great"},theme,layout)
  assert(old:find(">MP<",1,true)); assert(old:find(">VOI<",1,true)); eq(old:find(">PRE<",1,true),nil)
end)
test("inventory hand-location labels are escaped and included in required width",function()
  local theme={muted="#91a098"}
  local item={name="A practice bow",weight=2.2,section="equipped",location="right hand"}
  local content=View.inventoryItemContent(item,theme)
  assert(content:find("A practice bow",1,true)); assert(content:find("right hand",1,true))
  local normal=View.inventoryRequiredColumns({{name=string.rep("x",45),weight=2.2}})
  local located=View.inventoryRequiredColumns({{name=string.rep("x",45),weight=2.2,location="right hand"}})
  assert(located>normal)
  item.location="<hand&test>"; content=View.inventoryItemContent(item,theme)
  assert(content:find("&lt;hand&amp;test&gt;",1,true)); eq(content:find("<hand&test>",1,true),nil)
  item.location=nil; assert(View.inventoryItemContent(item,theme):find("equipped",1,true))
end)
test("identity includes compact religion information",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  local identity=View.identityContent({full_name="Test Tester",race="Monitanian",class="Fighter",alignment="entropy",religion="Novitiate",deity="Unknown",favors=57000,religious_balance="Balanced"},theme,layout)
  eq(identity:find("Unknown · Novitiate · 57,000",1,true)~=nil,true); eq(identity:find("Novitiate · Unknown",1,true),nil)
  eq(identity:lower():find("favors",1,true),nil); eq(identity:find("Balanced",1,true),nil); eq(identity:find("Entropic",1,true),nil)
end)
test("identity keeps grouped favors including zero inline after deity and devotion",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  for _,case in ipairs({{0,"0"},{12,"12"},{1000,"1,000"},{57000,"57,000"},{1234567,"1,234,567"}}) do
    local identity=View.identityContent({full_name="Synthetic Tester",race="Human",class="Fighter",
      deity="Unknown",religion="Novitiate",favors=case[1],religious_balance="Balanced",alignment="order"},theme,layout)
    local visible=identity:gsub("<br>","\n"):gsub("<[^>]+>","")
    eq(visible:find("\nUnknown · Novitiate · "..case[2].."\n",1,true)~=nil,true)
    eq(visible:lower():find("favors",1,true),nil)
    local _,breaks=identity:gsub("<br>",""); eq(breaks,3)
    local _,counts=visible:gsub(case[2],""); eq(counts,1)
  end
end)
test("identity safely renders captured favors before faith and never invents a missing count",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25}
  for _,faith in ipairs({{},{deity="",religion=""},{deity="Unknown"},{religion="Novitiate"}}) do
    local character={full_name="Synthetic Tester",race="Human",class="Fighter",
      deity=faith.deity,religion=faith.religion,favors=57000}
    local identity=View.identityContent(character,theme,layout)
    local visible=identity:gsub("<br>","\n"):gsub("<[^>]+>","")
    eq(visible:find("57,000",1,true)~=nil,true); eq(visible:lower():find("favors",1,true),nil)
    eq(visible:find("nil",1,true),nil); eq(visible:find(" ·  · ",1,true),nil)
    if faith.deity and faith.deity~="" then eq(visible:find("\nUnknown · 57,000\n",1,true)~=nil,true) end
    if faith.religion and faith.religion~="" then eq(visible:find("\nNovitiate · 57,000\n",1,true)~=nil,true) end
    character.favors=nil
    visible=View.identityContent(character,theme,layout):gsub("<br>","\n"):gsub("<[^>]+>","")
    eq(visible:find("57,000",1,true),nil); eq(visible:find("0",1,true),nil); eq(visible:find("nil",1,true),nil)
    eq(visible:lower():find("favors",1,true),nil)
  end
  local identity=View.identityContent({full_name="Synthetic Tester",race="Human",class="Fighter",
    deity="Unknown",religion="Novitiate"},theme,layout)
  local visible=identity:gsub("<br>","\n"):gsub("<[^>]+>","")
  eq(visible:find("\nUnknown · Novitiate\n",1,true)~=nil,true); eq(visible:find("0",1,true),nil)
end)
test("left rail details keep combat information without attributes",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}; local layout={body_font=20,heading_font=25,details_columns=2}
  local details=View.detailsContent({body_armor=4,or_rating=18,dr=70,stance="Aggressive"},{STR="Good",INT="Low",WIS="Fair"},theme,layout)
  eq(details:find("Stance <span style='color:#FFAA56'><b>Aggressive</b></span>",1,true)~=nil,true)
  eq(details:find("STR",1,true),nil); eq(details:find("INT",1,true),nil); eq(details:find("WIS",1,true),nil)
end)
test("attribute strip shows updated PRE and LUK while retaining old labels for archived info",function()
  local theme={muted="#91a098"}
  local updated=View.attributeStripContent({PRE="Great",LUK="Fair"},theme,{attribute_strip_font=12})
  assert(updated:find("PRE",1,true)); assert(updated:find("LUK",1,true))
  eq(updated:find("VOI",1,true),nil); eq(updated:find("APP",1,true),nil)
  local archived=View.attributeStripContent({VOI="Good",APP="Low"},theme,{attribute_strip_font=12})
  assert(archived:find("VOI",1,true)); assert(archived:find("APP",1,true))
end)
test("right rail cards can be raised above their shared background",function()
  local raised=0; local card={raise=function() raised=raised+1 end}
  View.raiseCards({card,card,card}); eq(raised,3)
end)
test("combat card renders ready roundtime and position without a status heading",function()
  local html=View.detailsContent({},nil,{accent="#d8ae53"},{inventory_font=18},{roundtime=0,position=1})
  eq(html:find("COMBAT",1,true)~=nil,true); eq(html:find("STATUS",1,true),nil)
  eq(html:find("Roundtime",1,true)~=nil,true); eq(html:find("READY",1,true)~=nil,true); eq(html:find("Position",1,true)~=nil,true)
end)
test("combat pairs stance with OR and roundtime with DR on right",function()
  local html=View.detailsContent({or_rating=25,dr=115,stance="Normal"},nil,{accent="#d8ae53"},{inventory_font=18},{roundtime=0,position=0})
  eq(html:find("Stance <span style='color:#C8B5FF'><b>Normal</b></span></td><td align='right'>OR <b>25</b>",1,true)~=nil,true)
  eq(html:find("Roundtime <b>READY</b></td><td align='right'>DR <b>115</b>",1,true)~=nil,true)
  eq(html:find("font-size:16px",1,true)~=nil,true)
end)
test("combat uses one compact grid and aligns posture beneath DR",function()
  local html=View.detailsContent({body_armor=4,or_rating=25,dr=115,stance="Normal"},nil,{accent="#d8ae53"},{inventory_font=18},{roundtime=0,position=-1,standing=true})
  eq(html:find("Armor <b>4%</b></td><td align='right'>&nbsp;</td></tr><tr><td>Stance",1,true)~=nil,true)
  eq(html:find("Roundtime <b>READY</b></td><td align='right'>DR <b>115</b>",1,true)~=nil,true)
  eq(html:find("Position <b>-1</b></td><td align='right'><span style='color:#62DF98'><b>Standing</b></span>",1,true)~=nil,true)
  eq(html:find("<br><br>",1,true),nil)
end)
test("combat position displays posture with sitting taking defensive precedence",function()
  local theme={accent="#d8ae53"}; local layout={inventory_font=18}
  local standing=View.detailsContent({},nil,theme,layout,{roundtime=0,position=0,standing=true,sitting=false})
  local sitting=View.detailsContent({},nil,theme,layout,{roundtime=0,position=-1,standing=true,sitting=true})
  eq(standing:find("Position",1,true)~=nil,true); eq(standing:find("Standing",1,true)~=nil,true)
  eq(sitting:find("Sitting",1,true)~=nil,true); eq(sitting:find("Standing",1,true),nil)
end)
test("narrow Combat stacks every field with readable explicit sizing and escaped values",function()
  local layout=require("layout").compute(960,1000)
  local html=View.detailsContent({body_armor=100,stance="Aggressive",or_rating=125,dr=315},nil,{accent="#d8ae53"},layout,{roundtime=12,position=-1,standing=true})
  eq(html:find("<table",1,true),nil); assert(html:find("font-size:13px",1,true))
  for _,text in ipairs({"COMBAT","Armor <b>100%</b>","Stance<br><span style='color:#FFAA56'><b>Aggressive</b></span>","OR <b>125</b>","Roundtime<br><b>12</b>","DR <b>315</b>","Position <b>-1</b>","Standing"}) do assert(html:find(text,1,true),text) end
  local _,breaks=html:gsub("<br>",""); eq(breaks+2<=require("layout").detailsCardRows(1),true)
  local escaped=View.detailsContent({stance="<bad&stance>"},nil,{accent="#d8ae53"},layout,{})
  assert(escaped:find("&lt;bad&amp;stance&gt;",1,true)); eq(escaped:find("<bad",1,true),nil)
  assert(escaped:find("OR <b>—</b>",1,true)); assert(escaped:find("DR <b>—</b>",1,true)); assert(escaped:find("READY",1,true))
end)

local function fakeGeyser(glyphWidth,scrollbarWidth,measureFails)
  glyphWidth=tonumber(glyphWidth) or 6
  local function widget(cons,parent,kind)
    local item={name=cons.name,parent=parent,container=parent,kind=kind,visible=true,echoes={},currentScroll=0,lastLine=0}
    function item:setStyleSheet(value) self.style=value end
    function item:move(x,y) self.x=x; self.y=y end
    function item:resize(width,height) self.width=width; self.height=height end
    function item:get_width() return self.width end
    function item:show() self.visible=true; self.showCalls=(self.showCalls or 0)+1 end
    function item:hide() self.visible=false end
    function item:raise() self.raised=true end
    function item:delete() self.deleted=true end
    function item:setClickCallback(callback) self.click=callback end
    function item:setReleaseCallback(callback) self.release=callback end
    function item:setMoveCallback(callback) self.mouseMove=callback end
    function item:setAction(callback) self.action=callback end
    function item:setToolTip(value) self.tooltip=value end
    function item:print(value) self.text=tostring(value) end
    function item:getText() return self.text or "" end
    function item:echo(value,color)
      self.echo_color=color
      if self.kind=="console" then
        self.echoes[#self.echoes+1]=value
        self.echoFormats=self.echoFormats or {}
        self.echoFormats[#self.echoFormats+1]={foreground=self.currentFg,background=self.currentBg,bold=self.currentBold,underline=self.currentUnderline}
        local first=self.lastLine+1
        local columns=math.max(1,tonumber(self.wrap) or 80)
        local rows=math.max(1,math.ceil(#tostring(value)/columns))
        self.lastLine=self.lastLine+rows
        self.renderedEntries=self.renderedEntries or {}
        self.renderedEntries[#self.renderedEntries+1]={first=first,last=self.lastLine}
      else self.message=value end
    end
    function item:hecho(value)
      self.hechoes=self.hechoes or {}
      self.hechoes[#self.hechoes+1]=value
    end
    function item:setFgColor(r,g,b) self.currentFg=type(r)=="string" and r:upper() or string.format("#%02X%02X%02X",r,g,b) end
    function item:setBgColor(r,g,b) self.currentBg=type(r)=="string" and r:upper() or string.format("#%02X%02X%02X",r,g,b) end
    function item:setBold(value) self.currentBold=value end
    function item:setUnderline(value) self.currentUnderline=value end
    function item:resetFormat() self.currentFg=nil; self.currentBg=nil; self.currentBold=nil; self.currentUnderline=nil; self.formatResets=(self.formatResets or 0)+1 end
    function item:clear() self.clearCalls=(self.clearCalls or 0)+1; self.echoes={}; self.echoFormats={}; self.hechoes={}; self.lastLine=0; self.renderedEntries={} end
    function item:setWrap(value) self.wrap=value; return true end
    function item:setFontSize(value) self.fontSize=value end
    function item:setFont(value) self.font=value end
    function item:getSizeHint()
      if measureFails then error("size hint unavailable") end
      local message=tostring(self.message or "")
      local _,rows=message:gsub("<br>","")
      local longest=0
      for line in (message.."<br>"):gmatch("(.-)<br>") do
        local rendered=line:gsub("<[^>]+>","")
        rendered=rendered:gsub("&nbsp;"," "):gsub("&lt;","<"):gsub("&gt;",">"):gsub("&amp;","&")
        rendered=rendered:gsub("[\128-\191]","")
        longest=math.max(longest,#rendered)
      end
      return math.ceil(longest*glyphWidth),math.ceil((self.fontSize or 8)*1.6)*(rows+1)
    end
    function item:enableScrollBar() self.scrollBar=true end
    function item:disableHorizontalScrollBar() self.horizontalScrollBar=false end
    function item:getScroll() return self.currentScroll end
    function item:getLastLineNumber() return self.lastLine end
    function item:scrollTo(line) self.scrollCalls=self.scrollCalls or {}; self.scrollCalls[#self.scrollCalls+1]=line==nil and "bottom" or line; self.currentScroll=line or self.lastLine end
    function item:setValue(current,maximum,text) self.value={current,maximum,text} end
    return item
  end
  local geyser={}
  geyser.Container={new=function(_,cons,parent) return widget(cons,parent,"container") end}
  geyser.ScrollBox={new=function(_,cons,parent) return widget(cons,parent,"scrollbox") end}
  geyser.Label={new=function(_,cons,parent) return widget(cons,parent,"label") end}
  geyser.MiniConsole={new=function(_,cons,parent) return widget(cons,parent,"console") end}
  geyser.CommandLine={new=function(_,cons,parent) return widget(cons,parent,"commandline") end}
  geyser.Mapper={new=function(_,cons,parent) return widget(cons,parent,"mapper") end}
  geyser.Gauge={new=function(_,cons,parent)
    local item=widget(cons,parent,"gauge"); item.front=widget({},item,"label"); item.back=widget({},item,"label"); item.text=widget({},item,"label"); return item
  end}
  return geyser
end

local function chatView(glyphWidth,scrollbarWidth,measureFails,chatVisible,chatSounds,display,keepDisplayDefaults,chatOverrides)
  -- Legacy fixtures keep testing the separate-list layout. Combined fixtures
  -- opt into the real defaults without changing older geometry assertions.
  if not keepDisplayDefaults then
    local separate={combine_skills_runes=false}
    for key,value in pairs(display or {}) do separate[key]=value end
    display=separate
  end
  local original=Geyser; Geyser=fakeGeyser(glyphWidth,scrollbarWidth,measureFails)
  local chat={timestamps=true,visible=chatVisible,sounds=chatSounds}
  for key,value in pairs(chatOverrides or {}) do chat[key]=value end
  local view=View.new({version="0.3.30",view_contract=VIEW_CONTRACT,view_settings_contract=SETTINGS_CONTRACT,theme={background="#080b0a",panel="#0d1210",border="#423825",text="#d7d0bf",muted="#75857c",accent="#e0b56c",jade="#79b386",hp="#ba5147",fatigue="#8bad4e"},chat=chat,display=display})
  Geyser=original
  return view
end

local function chatWidgets(view)
  local widgets={view.chat_container,view.chat_bg,view.chat_tabs,view.chat_output,view.chat_resize_handle}
  for _,button in ipairs(view.chat_buttons or {}) do widgets[#widgets+1]=button end
  return widgets
end

local function chatHeightView(overrides,width,height)
  local view=chatView(nil,nil,nil,nil,nil,nil,nil,overrides)
  view:applyLayout(require("layout").compute(width or 1200,height or 800,view.settings.chat))
  return view
end
local function saveChatHeightInView(view,calls)
  view:setOptionsActionCallback(function(action,key,wanted)
    eq(action,"chat_height"); eq(key,nil)
    local candidate=assert(require("chat_size").change(view.settings.chat,wanted))
    calls[#calls+1]={wanted=wanted,prior_mode=view.settings.chat.size_mode,prior_height=view.settings.chat.height_pixels}
    -- Mirror main: persist first, update the view, then relayout.
    assert(view:setChatSize(candidate.size_mode,candidate.height_pixels))
    view:applyLayout(require("layout").compute(view.layout.window_width,view.layout.window_height,view.settings.chat))
    return true
  end)
end
test("chat height presets and Reset Size save immediately and preserve other preferences",function()
  local overrides={size_mode="custom",height_pixels=240,capture_outgoing=false,timestamps=false,
    all_sources={ROOM=true,COMBAT=false},tab_order={"STAFF","ALL"},combined_tab_order={"ROOM","ALL"}}
  local view=chatHeightView(overrides); view:showChatSettings(); local calls={}
  local saved={}; for key,value in pairs(view.settings.chat) do saved[key]=value end
  view:renderChat({{category="ROOM",line="Keep this message"}},{"ROOM"},"ROOM")
  local entries,output=view.chat_entries,view.chat_output; local clearCalls,echoes=output.clearCalls,#output.echoes
  local filter=view.chat_active_filter; saveChatHeightInView(view,calls)
  for index,choice in ipairs({"compact","normal","large","reset"}) do
    local before=view.settings.chat.size_mode
    eq(view["chat_settings_height_"..choice].click(),true)
    eq(#calls,index); eq(calls[index].wanted,choice); eq(calls[index].prior_mode,before)
    eq(view.settings.chat.size_mode,choice=="reset" and "normal" or choice); eq(view.settings.chat.height_pixels,nil)
    eq(view.layout.chat_size_mode,view.settings.chat.size_mode)
    for key,value in pairs(saved) do if key~="size_mode" and key~="height_pixels" then eq(view.settings.chat[key],value) end end
    eq(view.chat_entries,entries); eq(view.chat_output,output); eq(output.clearCalls,clearCalls); eq(#output.echoes,echoes); eq(view.chat_active_filter,filter)
  end
  assert(view.chat_settings_height_normal.style:find(view.settings.theme.jade,1,true))
end)
test("chat height buttons step twenty pixels from requested height and clamp bounds",function()
  local view=chatHeightView({size_mode="custom",height_pixels=240}); local calls={}; saveChatHeightInView(view,calls); view:showChatSettings()
  eq(view.chat_settings_height_smaller.click(),true); eq(calls[1].wanted,220); eq(calls[1].prior_height,240)
  eq(view.chat_settings_height_larger.click(),true); eq(calls[2].wanted,240)
  for _,case in ipairs({{80,"smaller",80},{85,"smaller",80},{590,"larger",600},{600,"larger",600}}) do
    view:setChatSize("custom",case[1]); view:applyLayout(require("layout").compute(320,260,view.settings.chat))
    eq(view["chat_settings_height_"..case[2]].click(),true); eq(calls[#calls].wanted,case[3]); eq(view.settings.chat.height_pixels,case[3])
  end
  view:setChatSize("custom",600); view:applyLayout(require("layout").compute(320,260,view.settings.chat))
  eq(view.layout.chat_height<600,true); assert(view.chat_settings_height_caption.message:find("Requested: 600px",1,true))
  assert(view.chat_settings_height_caption.message:find(tostring(view.layout.chat_height).."px",1,true))
  eq(view.chat_settings_height_smaller.click(),true); eq(calls[#calls].wanted,580)
end)
test("chat height save failures keep the prior choice geometry and escaped status",function()
  local view=chatHeightView({size_mode="custom",height_pixels=260}); view:showChatSettings()
  local layout=view.layout; local prior=view.chat_settings_height_normal.style; local calls=0
  view:setOptionsActionCallback(function() calls=calls+1; return nil,"disk <full>" end)
  for _,key in ipairs({"smaller","larger","compact","normal","large","reset"}) do
    local ok,err=view["chat_settings_height_"..key].click(); eq(ok,nil); eq(err,"disk <full>")
    eq(view.settings.chat.size_mode,"custom"); eq(view.settings.chat.height_pixels,260); eq(view.layout,layout)
    eq(view.chat_settings_height_normal.style,prior); assert(view.chat_settings_status.message:find("disk &lt;full&gt;",1,true))
  end
  eq(calls,6)
  view:setOptionsActionCallback(function() error("height save failed") end)
  local ok,err=view.chat_settings_height_large.click(); eq(ok,nil); assert(err:find("height save failed",1,true))
  view:setOptionsActionCallback(function() return false end); eq(view.chat_settings_height_large.click(),nil)
  view:setOptionsActionCallback(nil); eq(view.chat_settings_height_large.click(),nil)
  eq(view.settings.chat.height_pixels,260); eq(view.layout,layout)
end)
test("chat resize handle uses the existing bottom gutter and saves once per release",function()
  local view=chatHeightView({size_mode="custom",height_pixels=240}); local handle=view.chat_resize_handle; local calls={}
  eq(handle.container,view.chat_container); eq(handle.y,232); eq(handle.height,8); eq(handle.width,"100%")
  eq(view.chat_output.y,36); eq(view.chat_output.height,"100%-44")
  assert(handle.tooltip:find("bottom edge",1,true)); assert(handle.tooltip:find("saves on release",1,true))
  view:renderChat({{category="ROOM",line="Keep history intact"}},{"ROOM"},"ROOM")
  local output,entries=view.chat_output,view.chat_entries; local clears,echoes=output.clearCalls,#output.echoes
  output.currentScroll=0; local oldSend,oldSendAll,oldExpand=send,sendAll,expandAlias; local sends=0
  send=function() sends=sends+1 end; sendAll=send; expandAlias=send
  local ok,err=pcall(function()
    saveChatHeightInView(view,calls)
    eq(handle.click({button="LeftButton",globalY=100,y=10}),true); eq(#calls,0); eq(view.settings.chat.height_pixels,240)
    eq(handle.release({button="LeftButton",globalY=140,y=-99}),true); eq(#calls,1); eq(calls[1].wanted,280)
    eq(handle.release({button="LeftButton",globalY=160}),nil); eq(#calls,1)
    eq(handle.y,272); eq(view.chat_output,output); eq(view.chat_entries,entries); eq(output.clearCalls,clears); eq(#output.echoes,echoes)
    eq(output.currentScroll,0); eq(view.chat_active_filter,"ROOM"); eq(sends,0)
  end)
  send=oldSend; sendAll=oldSendAll; expandAlias=oldExpand; assert(ok,err)
end)
test("chat bottom drag rounds clamps and accepts local coordinates when global is absent",function()
  local view=chatHeightView({size_mode="custom",height_pixels=240}); local handle=view.chat_resize_handle; local calls={}; saveChatHeightInView(view,calls)
  for _,case in ipairs({{100,10000,600},{100,-10000,80},{10,30.6,101}}) do
    eq(handle.click({button="LeftButton",y=case[1]}),true)
    eq(handle.release({button="LeftButton",y=case[2]}),true); eq(calls[#calls].wanted,case[3])
  end
  local short=chatHeightView({size_mode="custom",height_pixels=600},320,260); local shortCalls={}; saveChatHeightInView(short,shortCalls)
  local actual=short.layout.chat_height; eq(actual<600,true)
  eq(short.chat_resize_handle.click({globalY=100}),true); eq(short.chat_resize_handle.release({globalY=120}),true)
  eq(shortCalls[1].wanted,require("chat_size").clamp(actual+20))
end)
test("chat bottom drag failure preserves requested and actual height",function()
  local view=chatHeightView({size_mode="custom",height_pixels=240}); view:showChatSettings(); local layout=view.layout; local calls=0
  view:setOptionsActionCallback(function() calls=calls+1; return nil,"cannot <save>" end)
  eq(view.chat_resize_handle.click({globalY=100}),true)
  local ok,err=view.chat_resize_handle.release({globalY=130}); eq(ok,nil); eq(err,"cannot <save>"); eq(calls,1)
  eq(view.chat_resize_drag,nil); eq(view.settings.chat.height_pixels,240); eq(view.layout,layout); eq(view.chat_resize_handle.y,232)
  assert(view.chat_settings_status.message:find("cannot &lt;save&gt;",1,true))
end)
test("chat bottom drag rejects invalid buttons coordinates and stale layouts",function()
  local view=chatHeightView({size_mode="custom",height_pixels=240}); local handle=view.chat_resize_handle; local calls={}; saveChatHeightInView(view,calls)
  local invalid={false,{}, {button="RightButton",globalY=100},{globalY="bad",y=100},{globalY=math.huge},{globalY=-math.huge},{globalY=0/0},{globalY={}}}
  for _,event in ipairs(invalid) do
    eq(handle.click(event),nil); eq(handle.release({globalY=200}),nil)
    eq(handle.click({globalY=100}),true); eq(handle.release(event),nil); eq(view.chat_resize_drag,nil)
  end
  eq(handle.click(nil),nil); eq(handle.release(nil),nil)
  eq(handle.click({globalY=100}),true); eq(handle.release({y=120}),nil)
  eq(handle.click({globalY=100}),true); eq(handle.release({globalY=100}),nil)
  eq(handle.click({globalY=100}),true); view:applyLayout(require("layout").compute(1200,700,view.settings.chat)); eq(handle.release({globalY=140}),nil)
  eq(#calls,0); eq(view.settings.chat.height_pixels,240)
end)
test("chat height callbacks reject hidden and disposed views and clear pending drags",function()
  for _,target in ipairs({"root","chat_container","chat_resize_handle","chat"}) do
    local view=chatHeightView({size_mode="custom",height_pixels=240}); local handle=view.chat_resize_handle; local calls={}; saveChatHeightInView(view,calls)
    eq(handle.click({globalY=100}),true)
    if target=="chat" then view:setChatVisible(false) else view[target]:hide() end
    eq(view.chat_resize_drag,nil); eq(handle.release({globalY=140}),nil); eq(handle.click({globalY=100}),nil); eq(#calls,0)
  end
  local view=chatHeightView(); view:showChatSettings(); local calls={}; saveChatHeightInView(view,calls)
  local control=view.chat_settings_height_large.click; view:hideChatSettings(); eq(control(),nil)
  view:showChatSettings(); view.root:hide(); eq(control(),nil); view.root:show()
  local handle=view.chat_resize_handle; eq(handle.click({globalY=100}),true); view:delete()
  eq(view.chat_resize_drag,nil); eq(handle.release({globalY=140}),nil); eq(handle.click({globalY=100}),nil); eq(control(),nil); eq(#calls,0)
end)
test("chat height widgets survive handoff with fresh callbacks and reject missing handles",function()
  local view=chatHeightView({size_mode="custom",height_pixels=240}); view:showChatSettings(); local handle=view.chat_resize_handle
  local oldPress,oldRelease,oldControl=handle.click,handle.release,view.chat_settings_height_large.click
  eq(oldPress({globalY=100}),true); assert(View.validateReusable(view,view.settings)); assert(view:prepareForReuse(view.settings))
  eq(view.chat_resize_drag,nil); eq(view.chat_settings_height_large.visible,false)
  view:showChatSettings(); local calls={}; saveChatHeightInView(view,calls)
  eq(oldPress({globalY=100}),nil); eq(oldRelease({globalY=140}),nil); eq(oldControl(),nil); eq(#calls,0)
  eq(handle.click({globalY=100}),true); eq(handle.release({globalY=120}),true); eq(#calls,1)
  local names={"chat_resize_handle","chat_settings_height_caption"}
  for _,key in ipairs({"smaller","larger","compact","normal","large","reset"}) do names[#names+1]="chat_settings_height_"..key end
  for _,name in ipairs(names) do
    local saved=view[name]; view[name]=nil; eq(View.validateReusable(view,view.settings),nil); view[name]=saved
    local parent=saved.container; saved.container=view.chat_output; eq(View.validateReusable(view,view.settings),nil); saved.container=parent
  end
  local release=handle.setReleaseCallback; handle.setReleaseCallback=nil; eq(View.validateReusable(view,view.settings),nil); handle.setReleaseCallback=release
  assert(View.validateReusable(view,view.settings))
end)
local function withLegacyChatRelease(globalRelease,releaseMethod,fn)
  local settings=chatView().settings
  local originalGeyser,originalGlobal=Geyser,setLabelReleaseCallback
  local geyser=fakeGeyser(); local newLabel=geyser.Label.new
  geyser.Label.new=function(class,cons,parent)
    local widget=newLabel(class,cons,parent)
    if cons.name=="DGHUD.Chat.ResizeHandle" then widget.setReleaseCallback=releaseMethod end
    return widget
  end
  Geyser=geyser; setLabelReleaseCallback=globalRelease
  local ok,err=pcall(function()
    local view=View.new(settings)
    view:applyLayout(require("layout").compute(1200,800,view.settings.chat))
    fn(view)
  end)
  Geyser=originalGeyser; setLabelReleaseCallback=originalGlobal
  assert(ok,err)
end
test("chat resize uses global release registration when the label method is missing or invalid",function()
  for variant=1,2 do
    local registrations={}; local method
    if variant==2 then method=false end
    withLegacyChatRelease(function(name,callback) registrations[#registrations+1]={name=name,callback=callback} end,method,function(view)
      local handle=view.chat_resize_handle; local calls={}; saveChatHeightInView(view,calls)
      eq(view.chat_resize_release_mode,"global"); eq(#registrations,1); eq(registrations[1].name,handle.name)
      local oldPress,oldRelease=handle.click,registrations[1].callback
      local height=view.layout.chat_height
      eq(oldPress({globalY=100}),true); eq(#calls,0); eq(oldRelease({globalY=120}),true)
      eq(#calls,1); eq(calls[1].wanted,height+20); eq(oldRelease({globalY=140}),nil)
      assert(View.validateReusable(view,view.settings)); assert(view:prepareForReuse(view.settings)); eq(#registrations,2)
      eq(view.chat_resize_release_mode,"global"); saveChatHeightInView(view,calls)
      eq(oldPress({globalY=100}),nil); eq(oldRelease({globalY=140}),nil)
      eq(handle.click({globalY=100}),true); eq(registrations[2].callback({globalY=120}),true); eq(#calls,2)
      view:showChatSettings(); eq(view.chat_settings_height_compact.click(),true); eq(calls[3].wanted,"compact")
      -- A later runtime can lose the global API and safely adopt an inert grip.
      setLabelReleaseCallback=nil
      assert(view:prepareForReuse(view.settings)); eq(view.chat_resize_release_mode,"inert")
      assert(View.validateReusable(view,view.settings)); eq(handle.click({globalY=100}),nil)
      eq(registrations[2].callback({globalY=140}),nil); eq(#calls,3)
    end)
  end
end)
test("chat resize without either release API leaves an inert reusable grip and working size buttons",function()
  for variant=1,2 do
    local method,globalRelease
    if variant==2 then method=false; globalRelease="unavailable" end
    withLegacyChatRelease(globalRelease,method,function(view)
      local handle=view.chat_resize_handle; local calls={}; saveChatHeightInView(view,calls)
      eq(view.chat_resize_release_mode,"inert"); eq(handle.release,nil)
      eq(handle.click({globalY=100}),nil); eq(view.chat_resize_drag,nil); eq(#calls,0)
      assert(handle.tooltip:find("Chat Settings > Height",1,true)); assert(View.validateReusable(view,view.settings))
      view:showChatSettings(); eq(view.chat_settings_height_large.click(),true); eq(calls[1].wanted,"large")
      assert(view:prepareForReuse(view.settings)); eq(view.chat_resize_release_mode,"inert"); assert(View.validateReusable(view,view.settings))
      saveChatHeightInView(view,calls); view:showChatSettings()
      eq(view.chat_settings_height_reset.click(),true); eq(calls[2].wanted,"reset")
      eq(handle.click({globalY=100}),nil); eq(view.chat_resize_drag,nil)
      view:delete(); eq(handle.click({globalY=100}),nil); eq(#calls,2)
    end)
  end
end)
test("failed chat resize release registration cannot prevent startup or size selection",function()
  local function unavailable() error("native callback API unavailable") end
  withLegacyChatRelease(unavailable,unavailable,function(view)
    eq(view.chat_resize_release_mode,"inert"); assert(View.validateReusable(view,view.settings))
    eq(view.chat_resize_handle.click({globalY=100}),nil)
    local calls={}; saveChatHeightInView(view,calls); view:showChatSettings()
    eq(view.chat_settings_height_compact.click(),true); eq(calls[1].wanted,"compact")
  end)
end)
test("chat height controls remain scrollable within short settings panels",function()
  local view=chatHeightView({size_mode="custom",height_pixels=600}); view:showChatSettings()
  for _,size in ipairs({{280,240},{320,260},{400,300},{760,700},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2],view.settings.chat))
    local content=view.chat_settings_content; local panel=view.chat_settings_panel
    eq(content.y+content.height<=view.chat_settings_close.y,true); eq(view.chat_settings_close.y+view.chat_settings_close.height<=panel.height,true)
    local previous=view.chat_settings_height_caption
    for _,row in ipairs({{"smaller","larger"},{"compact","normal","large"},{"reset"}}) do
      local right=0
      for _,key in ipairs(row) do
        local widget=view["chat_settings_height_"..key]; eq(widget.visible,true); eq(widget.parent,content)
        eq(widget.x>=right and widget.x+widget.width<=content.width,true); eq(widget.y>=previous.y+previous.height,true)
        eq(widget.y+widget.height<=content.content_height,true); eq(widget.height<=content.height,true); right=widget.x+widget.width
      end
      previous=view["chat_settings_height_"..row[#row]]
    end
    eq(view.chat_settings_text.y>=previous.y+previous.height,true)
    local handle=view.chat_resize_handle; eq(handle.y+handle.height,view.layout.chat_height); eq(handle.height<=8,true)
    view:hideChatSettings(); eq(view.chat_settings_height_caption.visible,false); eq(view.chat_settings_height_reset.visible,false); view:showChatSettings()
  end
end)
test("setting chat size changes only size fields and leaves legacy overrides until a choice",function()
  local view=chatHeightView({target_height=280,min_height=180,max_height=360,height_percent=.25}); local chat=view.settings.chat
  eq(chat.size_mode,nil); local previous=view.layout.chat_requested_height; assert(view:prepareForReuse(view.settings)); eq(chat.size_mode,nil)
  eq(require("layout").compute(1200,800,chat).chat_requested_height,previous)
  local before={}; for key,value in pairs(chat) do before[key]=value end
  assert(view:setChatSize("custom",287.6)); eq(chat.height_pixels,288); eq(chat.size_mode,"custom")
  assert(view:setChatSize("normal")); eq(chat.height_pixels,nil); eq(chat.size_mode,"normal")
  for key,value in pairs(before) do eq(chat[key],value) end
  eq(view:setChatSize("invalid"),nil); eq(view:setChatSize("custom",0/0),nil); eq(chat.size_mode,"normal")
end)

test("standard LINK has no mode switch even with saved separate settings or custom names",function()
  for _,saved in ipairs({false,true}) do
    local view=chatView(nil,nil,nil,nil,nil,nil,nil,{combine_links=saved,capture_outgoing=false})
    view:applyLayout(require("layout").compute(1920,1080))
    view:renderChat({},{"MENTAL","DRAGON","PSYCIAN","SECIAN","LINK","LINK VIEW"},ChatChannels.linkFilter)
    eq(view.chat_settings_links,nil); eq(view.chat_combine_links,true)
    local count,custom,personal=0,false,false
    for _,button in ipairs(view.chat_buttons) do
      if button.category==ChatChannels.linkFilter then count=count+1; assert(button.message:find("LINK",1,true)) end
      if button.category=="LINK" then custom=true; assert(button.message:find("custom",1,true)) end
      if button.category=="LINK VIEW" then personal=true end
      assert(not tostring(button.message):find("@LINK",1,true))
    end
    eq(count,1); eq(custom,true); eq(personal,true)
    view:showChatSettings()
    eq(view.chat_settings_outgoing.visible,true)
    eq(view.chat_capture_outgoing,false)
    view:prepareForReuse(view.settings)
    eq(view.chat_combine_links,true); eq(view.chat_settings_links,nil); eq(view.chat_capture_outgoing,false)
    view:delete()
  end
end)

test("combined LINK layout remains usable at small widths and keeps separate order",function()
  for _,width in ipairs({280,420,1000}) do
    local view=chatView()
    view.layout={chat_width=width,chat_font=13}
    view.settings.chat.tab_order={"STAFF","PSYCIAN","ALL","MENTAL","DRAGON","ROOM"}
    view:setChatPresentation(false,true)
    view:renderChat({},{ "MENTAL","DRAGON","PSYCIAN","SECIAN","LINK","QUEST" },ChatChannels.linkFilter)
    eq(view.chat_presentation_combined,true)
    local count=0
    for _,category in ipairs(view.chat_filter_order) do if category==ChatChannels.linkFilter then count=count+1 end end
    eq(count,1)
    local active=false
    for _,button in ipairs(view.chat_buttons) do
      if button.category==ChatChannels.linkFilter then active=true; assert(button.message:find("LINK",1,true)) end
    end
    eq(active,true)
    view:setChatOrderCallback(function() return true end)
    assert(view:reorderChatTab(ChatChannels.linkFilter,1))
    eq(view.settings.chat.combined_tab_order[1],ChatChannels.linkFilter)
    eq(view.settings.chat.tab_order[1],"STAFF"); eq(view.settings.chat.tab_order[2],"PSYCIAN")
    view:setChatPresentation(false,false)
    eq(view.chat_filter_order[2],"PSYCIAN"); eq(view.chat_capture_outgoing,false)
  end
end)

test("visibility row is explicit unknown hidden visible and stale without changing old content",function()
  local theme={accent="#d8ae53",jade="#72bd82",muted="#91a098"}
  local character={full_name="Synthetic Tester",race="Human",class="Fighter"}
  local layout={body_font=20,heading_font=25}
  for _,row in ipairs({{"unknown","Unknown"},{"hidden","Hidden"},{"visible","Visible"}}) do
    local html=View.identityContent(character,theme,layout,nil,{status=row[1],stale=false})
    assert(html:find("Visibility:",1,true)); assert(html:find(row[2],1,true))
  end
  local stale=View.identityContent(character,theme,layout,nil,{status="hidden",stale=true})
  assert(stale:find("last confirmed",1,true))
  eq(View.identityContent(character,theme,layout):find("Visibility:",1,true),nil)
end)
local function checkChatVisible(view,wanted)
  for _,widget in ipairs(chatWidgets(view)) do eq(widget.visible,wanted) end
end

test("chat visibility defaults on and applies saved off before initial layout",function()
  local view=chatView(); eq(view.chat_visible,true); checkChatVisible(view,true)
  view=chatView(nil,nil,nil,false); eq(view.chat_visible,false); checkChatVisible(view,false)
  eq(view.chat_container.height,0); eq(view.chat_output.height,0)
  view:renderChat({{category="ROOM",line="Captured while hidden"}},{"ROOM"},"ROOM")
  checkChatVisible(view,false); eq(#view.chat_entries,1); eq(#view.chat_output.echoes,1)
  eq(view:setChatVisible(true),true); checkChatVisible(view,true); eq(#view.chat_buttons>0,true)
  eq(view.chat_active_filter,"ROOM"); eq(#view.chat_entries,1)
end)

test("chat visibility toggle accepts saved false and stays reachable through Options",function()
  local view=chatView(); local calls={}
  view:setOptionsActionCallback(function(action,key,wanted)
    calls[#calls+1]={action=action,key=key,wanted=wanted}; return wanted
  end)
  view:applyLayout(require("layout").compute(320,260)); view:renderChat({},{"QUEST"},"ALL")
  view.color_toggle.click(); view.option_action_buttons.chat_settings.click()
  local button=view.chat_settings_visibility
  eq(button.parent,view.chat_settings_content); eq(button.visible,true)
  assert(button.message:find("SHOW CHATBOX: ON",1,true))
  assert(view.chat_settings_text.message:find("Capture and history continue",1,true))
  assert(view.chat_settings_text.message:find("main console",1,true))
  eq(button.click(),false); eq(#calls,1); eq(calls[1].action,"chat_visibility"); eq(calls[1].key,nil); eq(calls[1].wanted,false)
  checkChatVisible(view,false); eq(view.chat_settings_panel.visible,true)
  assert(button.message:find("SHOW CHATBOX: OFF",1,true))
  view.chat_settings_close.click(); eq(button.visible,false); eq(view.color_toggle.visible,true)
  view.color_toggle.click(); eq(view.option_action_buttons.chat_settings.visible,true)
  view.option_action_buttons.chat_settings.click(); eq(button.visible,true); checkChatVisible(view,false)
  eq(button.click(),true); eq(#calls,2); eq(calls[2].wanted,true)
  checkChatVisible(view,true); assert(button.message:find("SHOW CHATBOX: ON",1,true))
  eq(view.chat_settings_panel.visible,true)
end)

test("failed chat visibility saves keep the prior state and show the error",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:renderChat({},{},"ALL")
  view:setOptionsActionCallback(function(action,key,wanted)
    eq(action,"chat_visibility"); eq(key,nil); eq(wanted,view.chat_visible==false)
    return nil,"disk <full>"
  end)
  for _,visible in ipairs({true,false}) do
    view:setChatVisible(visible); view:showChatSettings()
    local ok,err=view.chat_settings_visibility.click()
    eq(ok,nil); eq(err,"disk <full>"); eq(view.chat_visible,visible); checkChatVisible(view,visible)
    eq(view.chat_settings_panel.visible,true); eq(view.chat_settings_visibility.visible,true)
    assert(view.chat_settings_visibility.message:find("SHOW CHATBOX: "..(visible and "ON" or "OFF"),1,true))
    assert(view.chat_settings_status.message:find("disk &lt;full&gt;",1,true))
  end
  view:setOptionsActionCallback(nil)
  local ok,err=view.chat_settings_visibility.click()
  eq(ok,nil); assert(err:find("unavailable",1,true)); checkChatVisible(view,false)
  assert(view.chat_settings_status.message:find("unavailable",1,true))
end)

test("hidden chat never shows widgets during resize tab rendering or full HUD updates",function()
  local Layout=require("layout"); local view=chatView()
  view:applyLayout(Layout.compute(320,260)); view:renderChat({},{"QUEST","EVENTS"},"ALL")
  assert(view.chat_overflow_button); eq(view:setChatVisible(false),false)
  local widgets=chatWidgets(view); for _,widget in ipairs(widgets) do widget.showCalls=0 end
  local entries={{category="ESP",line="First hidden message"},{category="SECIAN",line="Second hidden message"}}
  for _,size in ipairs({{1920,1080},{320,260},{1000,700},{760,700},{1920,1080}}) do
    -- The view must also resist a stale visible layout while setting sync runs.
    view:applyLayout(Layout.compute(size[1],size[2]))
    view:renderChat(entries,{"ESP","SECIAN","QUEST"},"SECIAN")
    view:renderChatTabs(view.chat_categories,view.chat_active_filter)
    view:update(require("state").normalize({}))
    checkChatVisible(view,false); eq(view.chat_container.height,0); eq(view.chat_output.height,0)
    eq(view.color_toggle.visible,true); eq(#view.chat_entries,2); eq(#view.chat_output.echoes,2)
    for _,widget in ipairs(widgets) do eq(widget.showCalls,0); eq(widget.deleted,nil) end
  end
  eq(view:setChatVisible(true),true); checkChatVisible(view,true)
  eq(view.chat_container.height,view.layout.chat_height); eq(view.chat_active_filter,"SECIAN")
  eq(view.chat_filter_order[#view.chat_filter_order],"QUEST"); eq(#view.chat_entries,2)
  local found=false; for _,button in ipairs(view.chat_buttons) do if button.category==ChatChannels.linkFilter then found=true end end
  eq(found,true)
end)

test("explicit hidden layout overrides visibility sync and survives rendering",function()
  local Layout=require("layout"); local view=chatView(); local layout=Layout.compute(1200,800)
  layout.chat_visible=false; layout.chat_height=0; layout.chat_output_height=0; layout.console_top=layout.header_height
  view:applyLayout(layout); checkChatVisible(view,false)
  view:setChatVisible(true); view:renderChat({{category="ROOM",line="Still captured"}},{},"ALL")
  checkChatVisible(view,false); eq(layout.chat_height,0); eq(layout.chat_output_height,0); eq(layout.console_top,layout.header_height)
  view:renderChatTabs({"EVENTS","CUSTOM"},"CUSTOM"); checkChatVisible(view,false)
  eq(View.validateReusable(view,view.settings),true)
  view:applyLayout(Layout.compute(1200,800)); checkChatVisible(view,true)
  eq(#view.chat_entries,1); eq(#view.chat_buttons>0,true)
  eq(view.chat_active_filter,"CUSTOM"); eq(view.chat_filter_order[#view.chat_filter_order],"CUSTOM")
  local found=false; for _,button in ipairs(view.chat_buttons) do if button.category=="CUSTOM" then found=true end end
  eq(found,true)
end)

test("preserved view adoption reapplies saved chat visibility after showing the root",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:renderChat({{category="ROOM",line="Kept"}},{},"ALL")
  view:showChatSettings(); local output=view.chat_output
  function view.root:show() self.visible=true; for _,widget in ipairs(chatWidgets(view)) do widget:show() end end
  local settings={view_contract=VIEW_CONTRACT,view_settings_contract=SETTINGS_CONTRACT,theme=view.settings.theme,chat={visible=false}}
  eq(view:prepareForReuse(settings),true); checkChatVisible(view,false)
  eq(View.validateReusable(view,settings),true)
  eq(view.chat_settings_visibility.visible,false); eq(view.chat_output,output); eq(#view.chat_entries,1)
  view:applyLayout(require("layout").compute(1200,800)); checkChatVisible(view,false)
  settings.chat.visible=true; eq(view:prepareForReuse(settings),true); checkChatVisible(view,true)
end)

test("view has no standalone wealth widget",function()
  local view=chatView(); eq(view.wealth,nil)
end)
test("preserved view reuse closes transient panels and drops controller callbacks",function()
  local view=chatView(); view.options_action_callback=function() end; view.map_settings_action_callback=function() end; view.feedback_sending=true
  view.color_menu_visible=true; view.color_menu:show(); view.support_visible=true; view.support_panel:show()
  local settings={view_contract=VIEW_CONTRACT,view_settings_contract=SETTINGS_CONTRACT,theme=view.settings.theme,chat=view.settings.chat}; eq(view:prepareForReuse(settings),true)
  eq(view.settings,settings); eq(view.color_menu_visible,false); eq(view.color_menu.visible,false); eq(view.support_visible,false); eq(view.support_panel.visible,false)
  eq(view.options_action_callback,nil); eq(view.map_settings_action_callback,nil); eq(view.feedback_sending,false)
end)

test("fatigue gauge uses its configured fill color without changing health",function()
  local view=chatView()
  eq(view.fatigue.front.style:find("background:#8bad4e",1,true)~=nil,true)
  eq(view.hp.front.style:find("background:#ba5147",1,true)~=nil,true)
end)

test("header owns a responsive top-left options button above the brand",function()
  local view=chatView()
  for _,size in ipairs({{760,700},{800,700},{1200,800},{1920,1080}}) do
    local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout)
    eq(view.color_toggle.visible,true); eq(view.color_toggle.x>=0,true)
    eq(view.color_toggle.x+view.color_toggle.width<=size[1],true)
    eq(view.color_toggle.y+view.color_toggle.height<=layout.header_height,true)
    eq(view.color_toggle.x,0)
    eq(view.color_toggle.y,4)
    eq(view.color_toggle.y+view.color_toggle.height<layout.header_height,true)
    eq(view.version_label.visible,true); eq(view.version_label.message:find("v0.3.30",1,true)~=nil,true)
    eq(view.version_label.x>=view.color_toggle.x+view.color_toggle.width,true)
    eq(view.version_label.x+view.version_label.width<=size[1],true)
    eq(view.version_label.y+view.version_label.height<=layout.header_height,true)
  end
  eq(view.color_toggle.tooltip,"Open DGHUD options")
  eq(view.version_label.tooltip,"Installed DGHUD version")
end)

test("preserved pre-version view creates and repaints the installed version label",function()
  local view=chatView(); view.version_label=nil
  local settings={version="0.3.31",view_contract=VIEW_CONTRACT,view_settings_contract=SETTINGS_CONTRACT,theme=view.settings.theme,chat=view.settings.chat}
  assert(view:prepareForReuse(settings)); view:applyLayout(require("layout").compute(760,700))
  eq(view.version_label.message:find("v0.3.31",1,true)~=nil,true)
  local versionText=view.version_label.message; view:setColorEnabled(false); eq(view.version_label.message,versionText)
end)
test("damaged preserved version label is recreated before layout",function()
  local view=chatView(); local damaged=view.version_label; damaged.setStyleSheet=nil
  local replacement=view:ensureVersionLabel()
  eq(replacement~=damaged,true); eq(damaged.deleted,true); eq(type(replacement.setStyleSheet),"function"); eq(type(replacement.raise),"function")
end)

test("color options button renders overall enabled and disabled states",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1000,700))
  view:setColorEnabled(true); eq(view.color_enabled,true); eq(view.color_toggle.message:find("OPTIONS",1,true)~=nil,true); eq(view.color_toggle.style:find("#79b386",1,true)~=nil,true)
  view:setColorEnabled(false); eq(view.color_enabled,false); eq(view.color_toggle.message:find("OPTIONS",1,true)~=nil,true); eq(view.color_toggle.style:find("#75857c",1,true)~=nil,true)
end)

local ColorStyles=require("color_styles")
local function colorEditor(config,id,width,height)
  local view=chatView(); view:setColorStyles(config or {})
  view:applyLayout(require("layout").compute(width or 1200,height or 800)); view:showColorSettings()
  view.color_settings_styles_tab.click(); assert(view.color_style_rows[id or "room"].click())
  return view
end
test("Combat colors all six stances and confirmed posture in wide and narrow layouts",function()
  local values={Defensive="#75AEFF",Careful="#61DDE8",Normal="#C8B5FF",Aggressive="#FFAA56",Frenzied="#FF7474",Berserk="#FF73C8"}
  for _,columns in ipairs({1,2}) do
    local function show(name,posture,config)
      return View.detailsContent({stance=name},nil,{accent="#fff",hp="#EF806F"},{details_columns=columns},posture,config)
    end
    for name,hex in pairs(values) do
      local html=show(name,{standing=true})
      assert(html:find("color:"..hex.."'><b>"..name.."</b></span>",1,true))
      assert(html:find("color:#62DF98'><b>Standing</b>",1,true))
    end
    local sit=show("cArEfUl",{sitting=true,standing=true})
    assert(sit:find("color:#61DDE8'><b>cArEfUl</b>",1,true))
    assert(sit:find("color:#FFDA60'><b>Sitting</b>",1,true))
    eq(sit:find("Standing",1,true),nil)
    local down=show(nil,{unconscious=true,sitting=true})
    assert(down:find("color:#EF806F'><b>Unconscious</b>",1,true))
    eq(down:find("Sitting",1,true),nil)
    local unknown=show("Unknown",{})
    assert(unknown:find("<b>Unknown</b>",1,true))
    eq(unknown:find("Standing",1,true),nil); eq(unknown:find("Sitting",1,true),nil)
    local off=show("Careful",{standing=true},{enabled=false})
    eq(off:find("#61DDE8",1,true),nil); eq(off:find("#62DF98",1,true),nil)
    assert(off:find("<b>Careful</b>",1,true)); assert(off:find("<b>Standing</b>",1,true))
  end
end)

test("Combat style edits repaint only after save and survive color settings reload",function()
  local view=colorEditor({},"stance_frenzied")
  view.last_state={combat={stance="Frenzied"},vitals={sitting=true}}
  view:renderCombatDetails()
  local before=view.details.message
  view.color_style_fields.foreground.input.action("#abcdef")
  view.color_style_toggles.background_enabled.click()
  view.color_style_fields.background.input:print("#223344")
  view.color_style_toggles.bold.click(); view.color_style_toggles.underline.click()
  view:setColorStyleCallback(function() return nil,"offline" end)
  eq(view.color_style_save.click(),nil); eq(view.details.message,before)
  local saved
  view:setColorStyleCallback(function(id,style)
    eq(id,"stance_frenzied")
    local prefs=require("color_preferences")
    saved=assert(prefs.decode(assert(prefs.encode({styles={[id]=style,posture_sitting={enabled=false}}}))))
    view:setColorStyles(saved)
    return true
  end)
  assert(view.color_style_save.click())
  assert(view.details.message:find("color:#ABCDEF;background-color:#223344'><u>Frenzied</u>",1,true))
  assert(view.details.message:find("<b>Sitting</b>",1,true))
  eq(view.details.message:find("#FFDA60",1,true),nil)
  local after=view.details.message
  view:setColorStyles({}); eq(view.details.message,before)
  view:setColorStyles(saved); eq(view.details.message,after)
end)

local function customEditor(config,width,height)
  local view=chatView(); view:setColorStyles(config or {})
  view:applyLayout(require("layout").compute(width or 1200,height or 800)); view:showColorSettings()
  assert(view.color_settings_custom_tab.click())
  return view
end
local function customRules(count)
  local rules={}
  for index=1,count do
    rules[index]={phrase="Phrase "..index,foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}
  end
  return rules
end
test("custom phrases have a separate saved catalog and escaped labels",function()
  local config={custom_rules={{phrase="a <gate> & sign",foreground="#12AB34",background=false,bold=false,underline=false,enabled=true},{phrase="Hidden door",foreground="#AABBCC",background="#112233",bold=true,underline=true,enabled=false}}}
  local view=customEditor(config,420,360)
  eq(view.color_settings_page,"custom"); eq(view.custom_highlight_list.kind,"scrollbox")
  eq(#view.custom_highlight_rules,2); eq(#view.custom_highlight_rows,2)
  eq(view.custom_highlight_rows[1].parent,view.custom_highlight_list)
  assert(view.custom_highlight_rows[1].message:find("a &lt;gate&gt; &amp; sign",1,true))
  eq(view.custom_highlight_rows[1].message:find("<gate>",1,true),nil)
  assert(view.custom_highlight_rows[2].message:find("(off)",1,true))
  config.custom_rules[1].phrase="changed"; eq(view.custom_highlight_rules[1].phrase,"a <gate> & sign")
  assert(view.custom_highlight_rows[2].click()); eq(view.custom_highlight_selected,"Hidden door")
  eq(view.custom_highlight_phrase.text,"Hidden door"); eq(view.custom_highlight_fields.background.input.text,"#112233")
  eq(view.custom_highlight_toggles.bold.visible,true); eq(view.custom_highlight_delete.visible,true)
  view.color_settings_styles_tab.click(); eq(view.color_settings_page,"styles")
  eq(view.custom_highlight_draft,nil); eq(view.color_style_rows.room.visible,true)
end)
test("custom phrase editor stays bounded and scrollable from small to wide windows",function()
  local view=customEditor({},320,260); assert(view.custom_highlight_add.click())
  local phraseField=view.custom_highlight_phrase
  for _,size in ipairs({{320,260},{420,280},{560,360},{760,700},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local panel=view.color_settings_panel
    eq(panel.x>=0 and panel.y>=0,true); eq(panel.x+panel.width<=size[1] and panel.y+panel.height<=size[2],true)
    eq(view.custom_highlight_phrase,phraseField); eq(view.custom_highlight_content.kind,"scrollbox")
    eq(view.custom_highlight_content.y+view.custom_highlight_content.height<=view.custom_highlight_save.y,true)
    eq(view.custom_highlight_status.y+view.custom_highlight_status.height<=view.custom_highlight_content.y,true)
    for _,widget in ipairs(view.color_style_widgets) do
      if widget.visible and (widget.parent==panel or widget.parent==view.custom_highlight_content) then
        eq(widget.x>=0 and widget.y>=0,true)
        eq(widget.x+widget.width<=widget.parent.width,true)
        if widget.parent==panel then eq(widget.y+widget.height<=panel.height,true) end
      end
    end
    if size[2]<400 then eq(view.custom_highlight_content.content_height>view.custom_highlight_content.height,true) end
  end
  view.custom_highlight_cancel.click(); eq(view.color_settings_page,"custom")
  view:applyLayout(require("layout").compute(320,260))
  eq(view.custom_highlight_list.content_height>view.custom_highlight_list.height,true)
  eq(view.color_settings_custom_tab.message:find("CUSTOM",1,true)~=nil,true)
end)
test("custom add and edit save complete detached rules only after success",function()
  local view=customEditor(); local calls={}
  view:setCustomHighlightCallbacks(function(oldPhrase,rule)
    calls[#calls+1]={old=oldPhrase,rule=rule}
    rule.foreground="#000000"; return true
  end,function() return true end)
  view.custom_highlight_add.click(); view.custom_highlight_phrase:print("  hidden gate  ")
  view.custom_highlight_fields.foreground.input.action(" #55ccaa ")
  view.custom_highlight_palette_targets.background.click(); view.custom_highlight_swatches[4].click()
  view.custom_highlight_toggles.bold.click(); view.custom_highlight_toggles.underline.click()
  eq(#calls,0); eq(view.custom_highlight_fields.background.input.text,"#000000")
  assert(view.custom_highlight_save.click()); eq(#calls,1); eq(calls[1].old,nil)
  eq(calls[1].rule.phrase,"hidden gate"); eq(calls[1].rule.foreground,"#000000")
  eq(view.custom_highlight_rules[1].foreground,"#55CCAA"); eq(view.custom_highlight_rules[1].background,"#000000")
  eq(view.custom_highlight_rules[1].bold,true); eq(view.custom_highlight_rules[1].underline,true)
  assert(view.custom_highlight_status.message:find("Saved.",1,true))
  view.custom_highlight_phrase:print("secret gate"); view.custom_highlight_fields.foreground.input:print("#ABCDEF")
  assert(view.custom_highlight_save.click()); eq(calls[2].old,"hidden gate")
  eq(#view.custom_highlight_rules,1); eq(view.custom_highlight_rules[1].phrase,"secret gate")
  eq(view.custom_highlight_rules[1].foreground,"#ABCDEF")
end)
test("custom phrase bounds uniqueness and unsafe colors reject before callbacks",function()
  local view=customEditor({custom_rules={{phrase="Known",foreground="#123456",background=false,bold=false,underline=false,enabled=true}}})
  local calls=0; view:setCustomHighlightCallbacks(function() calls=calls+1; return true end,function() return true end)
  view.custom_highlight_add.click()
  for _,phrase in ipairs({"",string.rep("x",121),"bad\nphrase","known"}) do
    view.custom_highlight_phrase:print(phrase); local ok=view.custom_highlight_save.click(); eq(ok,nil); eq(calls,0)
  end
  view.custom_highlight_phrase:print("<b>safe & literal</b>")
  view:previewCustomHighlight()
  assert(view.custom_highlight_preview.message:find("&lt;b&gt;safe &amp; literal&lt;/b&gt;",1,true))
  view.custom_highlight_fields.foreground.input:print("#123456;background:red")
  eq(view.custom_highlight_save.click(),nil); eq(calls,0)
  eq(view.custom_highlight_preview.style:find("background:red",1,true),nil)
  view.custom_highlight_fields.foreground.input:print("#ABCDEF")
  view.custom_highlight_toggles.background_enabled.click(); view.custom_highlight_fields.background.input:print("url(evil)")
  eq(view.custom_highlight_save.click(),nil); eq(calls,0)
  view.custom_highlight_toggles.background_enabled.click(); assert(view.custom_highlight_save.click()); eq(calls,1)
end)
test("custom catalog keeps all 1000 rows accessible and reuses widgets across layouts",function()
  eq(ColorPreferences.MAX_CUSTOM_RULES,1000)
  local rules=customRules(1000)
  local view=customEditor({custom_rules=rules},320,260)
  local rows={}; local widgetCount=#view.color_style_widgets
  eq(#view.custom_highlight_rules,1000); eq(#view.custom_highlight_rows,1000)
  assert(view.custom_highlight_help.message:find("Up to 1000 saved rules.",1,true))
  assert(view.custom_highlight_count.message:find("1000 / 1000 saved",1,true))
  for index,row in ipairs(view.custom_highlight_rows) do rows[index]=row end
  for _,size in ipairs({{320,260},{420,280},{560,360},{760,700},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local panel,list=view.color_settings_panel,view.custom_highlight_list
    eq(panel.x>=0 and panel.y>=0,true)
    eq(panel.x+panel.width<=size[1] and panel.y+panel.height<=size[2],true)
    eq(list.kind,"scrollbox"); eq(list.y+list.height<=panel.height,true)
    eq(list.content_height,112+1000*38); eq(list.content_height>list.height,true)
    for index,row in ipairs(view.custom_highlight_rows) do
      eq(row,rows[index]); eq(row.container,list); eq(row.visible,true)
      eq(row.y,112+(index-1)*38); eq(row.y+row.height<=list.content_height,true)
      eq(row.x>=0 and row.x+row.width<=list.width,true)
      assert(row.message:find(rules[index].phrase.." &nbsp;",1,true))
    end
    eq(#view.color_style_widgets,widgetCount)
  end
  for index,row in ipairs(rows) do
    assert(row.click()); eq(view.custom_highlight_selected,rules[index].phrase)
    eq(view.custom_highlight_phrase.text,rules[index].phrase)
    assert(view.custom_highlight_cancel.click())
  end
  view:setColorStyles({custom_rules=rules})
  eq(#view.color_style_widgets,widgetCount)
  for index,row in ipairs(rows) do eq(view.custom_highlight_rows[index],row) end
end)
test("custom snapshots retain 1000 valid unique rules and truncate the 1001st",function()
  local rules=customRules(1001)
  table.insert(rules,1,{phrase="invalid",foreground="url(evil)",background=false})
  table.insert(rules,3,{phrase="pHrAsE 1",foreground="#123456",background=false})
  local view=customEditor({custom_rules=rules})
  eq(#view.custom_highlight_rules,1000); eq(#view.custom_highlight_rows,1000)
  eq(view.custom_highlight_rules[1].phrase,"Phrase 1")
  eq(view.custom_highlight_rules[1].foreground,"#FFFFFF")
  eq(view.custom_highlight_rules[1000].phrase,"Phrase 1000")
  assert(view.custom_highlight_rows[1000].click())
  eq(view.custom_highlight_phrase.text,"Phrase 1000")
  eq(view:selectCustomHighlight("Phrase 1001"),nil)
end)
test("custom add saves the 1000th rule and rejects 1001st adds and stale saves",function()
  local view=customEditor({custom_rules=customRules(999)}); local calls=0
  view:setCustomHighlightCallbacks(function(oldPhrase,rule)
    eq(oldPhrase,nil); eq(rule.phrase,"Phrase 1000"); calls=calls+1; return true
  end,function() return true end)
  assert(view.custom_highlight_count.message:find("999 / 1000 saved",1,true))
  assert(view.custom_highlight_add.click()); view.custom_highlight_phrase:print("Phrase 1000")
  assert(view.custom_highlight_save.click()); eq(calls,1)
  eq(#view.custom_highlight_rules,1000); eq(#view.custom_highlight_rows,1000)
  eq(view.custom_highlight_rules[1000].phrase,"Phrase 1000")
  view.custom_highlight_cancel.click()
  assert(view.custom_highlight_count.message:find("1000 / 1000 saved",1,true))
  local ok,err=view.custom_highlight_add.click()
  eq(ok,nil); assert(err:find("1000-rule limit",1,true)); eq(calls,1)
  eq(view.custom_highlight_draft,nil); eq(#view.custom_highlight_rules,1000)
  -- Another snapshot can fill the last slot while an add draft is open.
  view:setColorStyles({custom_rules=customRules(999)})
  assert(view.custom_highlight_add.click()); view.custom_highlight_phrase:print("Phrase 1001")
  view:setColorStyles({custom_rules=customRules(1000)})
  ok,err=view.custom_highlight_save.click()
  eq(ok,nil); assert(err:find("1000-rule limit",1,true)); eq(calls,1)
  eq(#view.custom_highlight_rules,1000); eq(view.custom_highlight_phrase.text,"Phrase 1001")
  assert(view.custom_highlight_draft)
end)
test("custom edits and confirmed deletes work at 1000 and reuse the freed row",function()
  local view=customEditor({custom_rules=customRules(1000)}); local saves,deletes=0,0
  local lastRow=view.custom_highlight_rows[1000]; local widgetCount=#view.color_style_widgets
  view:setCustomHighlightCallbacks(function(oldPhrase,rule)
    saves=saves+1
    if saves==1 then eq(oldPhrase,"Phrase 1000"); eq(rule.phrase,"Renamed last phrase")
    else eq(oldPhrase,nil); eq(rule.phrase,"Replacement phrase") end
    return true
  end,function(phrase)
    eq(phrase,"Renamed last phrase"); deletes=deletes+1; return true
  end)
  assert(lastRow.click()); view.custom_highlight_phrase:print("Renamed last phrase")
  view.custom_highlight_fields.foreground.input:print("#ABCDEF")
  assert(view.custom_highlight_save.click()); eq(saves,1); eq(#view.custom_highlight_rules,1000)
  eq(view.custom_highlight_rules[1000].phrase,"Renamed last phrase")
  eq(view.custom_highlight_rules[1000].foreground,"#ABCDEF")
  assert(view.custom_highlight_delete.click()); eq(deletes,0); eq(#view.custom_highlight_rules,1000)
  assert(view.custom_highlight_delete.click()); eq(deletes,1); eq(#view.custom_highlight_rules,999)
  eq(lastRow.visible,false); eq(view.custom_highlight_rules[999].phrase,"Phrase 999")
  assert(view.custom_highlight_count.message:find("999 / 1000 saved",1,true))
  assert(view.custom_highlight_add.click()); view.custom_highlight_phrase:print("Replacement phrase")
  assert(view.custom_highlight_save.click()); eq(saves,2); eq(#view.custom_highlight_rules,1000)
  view.custom_highlight_cancel.click()
  eq(view.custom_highlight_rows[1000],lastRow); eq(lastRow.visible,true)
  eq(#view.color_style_widgets,widgetCount)
  assert(lastRow.click()); eq(view.custom_highlight_phrase.text,"Replacement phrase")
end)
test("preserved 1000-rule views validate actual containers and retain rows through reuse",function()
  local view=customEditor({custom_rules=customRules(1000)},420,280)
  local superclass={name="WindowClass"}; local rows={}
  for index,row in ipairs(view.custom_highlight_rows) do
    rows[index]=row; row.parent=nil; setmetatable(row,{__index={parent=superclass}})
    row.clickCallback=row.click; row.click=nil
    eq(row.parent,superclass); eq(row.container,view.custom_highlight_list)
  end
  assert(View.validateReusable(view,view.settings))
  local last=rows[1000]
  for _,container in ipairs({false,view.root}) do
    last.container=container or nil
    local ok,err=View.validateReusable(view,view.settings)
    eq(ok,nil); assert(err:find("custom highlight row",1,true))
  end
  last.container=view.custom_highlight_list
  view.custom_highlight_rules[1001]=customRules(1001)[1001]
  local ok,err=View.validateReusable(view,view.settings)
  eq(ok,nil); assert(err:find("custom highlights are incomplete",1,true))
  view.custom_highlight_rules[1001]=nil
  assert(last.clickCallback()); view.custom_highlight_phrase:print("Unsaved rename")
  view:setCustomHighlightCallbacks(function() error("retired save") end,function() error("retired delete") end)
  assert(view:prepareForReuse(view.settings))
  eq(view.custom_highlight_save_callback,nil); eq(view.custom_highlight_delete_callback,nil)
  eq(view.custom_highlight_draft,nil); eq(#view.custom_highlight_rules,1000)
  assert(View.validateReusable(view,view.settings))
  view:showColorSettings(); view.color_settings_custom_tab.click()
  for index,row in ipairs(rows) do
    eq(view.custom_highlight_rows[index],row); eq(row.visible,true)
    eq(row.container,view.custom_highlight_list)
  end
  assert(last.clickCallback()); eq(view.custom_highlight_phrase.text,"Phrase 1000")
  view:delete()
end)
test("custom callback failures retain saved state and draft even with an in-flight snapshot",function()
  local view=customEditor(); view.custom_highlight_add.click(); view.custom_highlight_phrase:print("secret <door>")
  view.custom_highlight_fields.foreground.input:print("#ABCDEF")
  view:setCustomHighlightCallbacks(function(_,rule)
    view:setColorStyles({custom_rules={rule}}); return nil,"disk <full>"
  end,function() return true end)
  local ok,err=view.custom_highlight_save.click(); eq(ok,nil); assert(err:find("disk <full>",1,true))
  eq(#view.custom_highlight_rules,0); eq(view.color_styles_config.custom_rules,nil)
  eq(view.custom_highlight_phrase.text,"secret <door>"); eq(view.custom_highlight_fields.foreground.input.text,"#ABCDEF")
  assert(view.custom_highlight_status.message:find("disk &lt;full&gt;",1,true))
  view:setCustomHighlightCallbacks(function() error("save broke") end,function() return true end)
  eq(view.custom_highlight_save.click(),nil); eq(#view.custom_highlight_rules,0)
  view:setCustomHighlightCallbacks(nil,nil); eq(view.custom_highlight_save.click(),nil)
  view:setCustomHighlightCallbacks(function(_,rule) view:setColorStyles({custom_rules={rule}}); return true end,nil)
  assert(view.custom_highlight_save.click()); eq(#view.custom_highlight_rules,1)
  eq(view.custom_highlight_rules[1].phrase,"secret <door>")
end)
test("custom deletion requires confirmation and failed deletion preserves the rule",function()
  local rule={phrase="secret gate",foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}
  local view=customEditor({custom_rules={rule}}); local calls=0
  view:setCustomHighlightCallbacks(function() return true end,function(phrase)
    eq(phrase,"secret gate"); calls=calls+1; view:setColorStyles({custom_rules={}}); return nil,"disk <full>"
  end)
  view.custom_highlight_rows[1].click()
  assert(view.custom_highlight_delete.click()); eq(calls,0)
  assert(view.custom_highlight_delete.message:find("CONFIRM DELETE",1,true))
  eq(view.custom_highlight_delete.click(),nil); eq(calls,1); eq(#view.custom_highlight_rules,1)
  assert(view.custom_highlight_status.message:find("disk &lt;full&gt;",1,true))
  view.custom_highlight_cancel.click(); view.custom_highlight_rows[1].click()
  view:setCustomHighlightCallbacks(function() return true end,function(phrase)
    calls=calls+1; view:setColorStyles({custom_rules={}}); return true
  end)
  view.custom_highlight_delete.click(); assert(view.custom_highlight_delete.click())
  eq(calls,2); eq(#view.custom_highlight_rules,0); eq(view.color_settings_page,"custom")
  assert(view.custom_highlight_status.message:find("Deleted",1,true)); eq(view.custom_highlight_rows[1].visible,false)
end)
test("custom controls never send a game command and hide with Color Settings",function()
  local view=customEditor(); local previous=rawget(_G,"send"); local sends=0
  _G.send=function() sends=sends+1 end
  local ok,err=pcall(function()
    view.custom_highlight_add.click(); view.custom_highlight_phrase.action("word")
    view.custom_highlight_fields.foreground.input.action("#AABBCC")
    view.custom_highlight_fields.background.input.action("#112233")
    view.custom_highlight_save.click(); view.color_settings_close.click()
    eq(view.color_settings_visible,false); eq(view.custom_highlight_draft,nil)
    for _,widget in ipairs(view:colorSettingsWidgets()) do eq(widget.visible,false) end
    eq(sends,0)
  end)
  _G.send=previous; if not ok then error(err,0) end
end)
test("custom highlight handoff keeps saved rows but retires callbacks and drafts",function()
  local view=customEditor({custom_rules={{phrase="a gate",foreground="#123456",background=false,bold=false,underline=false,enabled=true}}},420,280)
  view.custom_highlight_rows[1].click(); view.custom_highlight_phrase:print("unsaved rename")
  view:setCustomHighlightCallbacks(function() error("retired save") end,function() error("retired delete") end)
  assert(View.validateReusable(view,view.settings))
  assert(view:prepareForReuse(view.settings)); eq(view.custom_highlight_save_callback,nil); eq(view.custom_highlight_delete_callback,nil)
  eq(view.custom_highlight_draft,nil); eq(view.custom_highlight_rules[1].phrase,"a gate")
  view:showColorSettings(); view.color_settings_custom_tab.click(); view.custom_highlight_rows[1].click()
  eq(view.custom_highlight_phrase.text,"a gate")
  view:delete()
end)
test("color style catalog includes every registry entry and selectable race and class groups",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,360)); view:showColorSettings()
  view.color_settings_styles_tab.click(); eq(view.color_style_catalog.kind,"scrollbox")
  eq(view.color_style_catalog.content_height>view.color_style_catalog.height,true)
  for _,entry in ipairs(ColorStyles.entries()) do
    local row=view.color_style_rows[entry.id]; assert(row,entry.id); eq(row.parent,view.color_style_catalog); eq(row.visible,true)
    assert(row.click()); eq(view.color_style_selected,entry.id); eq(view.color_style_fields.foreground.input.text,ColorStyles.defaults(entry.id).foreground)
    view.color_style_cancel.click()
  end
  for _,group in ipairs({"Races","Classes","Combat"}) do
    view.color_style_group_buttons[group].click()
    for _,entry in ipairs(ColorStyles.entries()) do eq(view.color_style_rows[entry.id].visible,entry.group==group) end
  end
  view.color_style_group_buttons.all.click(); eq(view.color_style_rows.darkness.visible,true)
  view.color_settings_groups_tab.click(); for _,key in ipairs(view.color_option_order) do eq(view.color_option_buttons[key].visible,true) end
  eq(view:selectColorStyle("not-a-style"),nil); eq(view:selectColorStyleGroup("not-a-group"),nil)
end)
test("color editor and catalog stay bounded at compact and wide sizes with scroll access",function()
  local view=colorEditor({},"notice"); local field=view.color_style_fields.foreground.input
  for _,size in ipairs({{320,260},{420,280},{560,360},{760,700},{1200,800},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local panel=view.color_settings_panel
    eq(panel.x>=0 and panel.y>=0,true); eq(panel.x+panel.width<=size[1] and panel.y+panel.height<=size[2],true)
    eq(view.color_style_fields.foreground.input,field)
    eq(view.color_style_content.kind,"scrollbox"); eq(view.color_style_content.height>=60,true)
    for _,widget in ipairs(view.color_style_widgets) do
      if widget.visible then
        eq(widget.x>=0 and widget.y>=0,true)
        eq(widget.x+widget.width<=widget.parent.width,true)
        if widget.parent==panel then eq(widget.y+widget.height<=panel.height,true) end
      end
    end
    eq(view.color_style_content.y+view.color_style_content.height<=view.color_style_save.y,true)
    eq(view.color_style_status.y+view.color_style_status.height<=view.color_style_content.y,true)
    eq(view.color_style_reset.x+view.color_style_reset.width<view.color_style_cancel.x,true)
    eq(view.color_style_cancel.x+view.color_style_cancel.width<view.color_style_save.x,true)
    if size[2]<400 then eq(view.color_style_content.content_height>view.color_style_content.height,true) end
    view.color_style_cancel.click()
    for _,entry in ipairs(ColorStyles.entries()) do local row=view.color_style_rows[entry.id]; eq(row.x+row.width<=view.color_style_catalog.width-18,true); eq(row.height>=28,true) end
    view.color_style_rows.notice.click()
  end
end)
test("color snapshots are detached and retain raw editor drafts through refresh and resize",function()
  local config={enabled=true,room_color={12,34,56},styles={gold={foreground="#123456"}}}
  local view=colorEditor(config); eq(view.color_style_fields.foreground.input.text,"#0C2238")
  config.styles.gold.foreground="#ABCDEF"; eq(view.color_style_saved.gold.foreground,"#123456")
  view.color_style_fields.foreground.input:print("unfinished hex")
  view.color_style_fields.background.input:print("#112233"); view.color_style_toggles.background_enabled.click(); view.color_style_toggles.bold.click()
  view:setColorStyles({enabled=true,room_enabled=false,styles={room={foreground="#654321"}}})
  for _,size in ipairs({{320,260},{1920,1080},{420,360}}) do
    view:applyLayout(require("layout").compute(size[1],size[2])); eq(view.color_style_fields.foreground.input.text,"unfinished hex")
    eq(view.color_style_fields.background.input.text,"#112233"); eq(view.color_style_draft.bold,true); eq(view.color_style_draft.background_enabled,true)
  end
  eq(view.color_style_saved.room.foreground,"#654321"); view.color_style_cancel.click(); view.color_style_rows.room.click()
  eq(view.color_style_fields.foreground.input.text,"#654321"); assert(view.color_style_status.message:find("category is currently off",1,true))
end)
test("color hex validation rejects malformed text without saving or injecting preview styles",function()
  local view=colorEditor(); local calls=0; view:setColorStyleCallback(function() calls=calls+1; return true end)
  local original=view.color_style_saved.room.foreground; local preview=view.color_style_preview.style
  for _,value in ipairs({"", "red", "#123", "#1234567", "#GGGGGG", "#123456;background:red", "<b>red</b>", "#123456\n#654321"}) do
    view.color_style_fields.foreground.input:print(value); local ok,err=view.color_style_save.click()
    eq(ok,nil); assert(err:find("Text color",1,true)); eq(calls,0); eq(view.color_style_saved.room.foreground,original)
    eq(view.color_style_preview.style,preview); eq(view.color_style_status.visible,true)
  end
  view.color_style_fields.foreground.input.action("  #a1b2c3  "); eq(calls,0); assert(view.color_style_preview.style:find("#A1B2C3",1,true))
  view.color_style_toggles.background_enabled.click(); view.color_style_fields.background.input:print("no")
  local ok,err=view.color_style_save.click(); eq(ok,nil); assert(err:find("Highlight color",1,true)); eq(calls,0)
  view.color_style_toggles.background_enabled.click(); assert(view.color_style_save.click()); eq(calls,1)
  eq(view.color_style_saved.room.foreground,"#A1B2C3"); eq(view.color_style_saved.room.background,false)
end)
test("color palette previews foreground highlight emphasis and enabled state without applying",function()
  local view=colorEditor(); local calls=0; view:setColorStyleCallback(function() calls=calls+1; return true end)
  view.color_style_swatches[1].click(); eq(view.color_style_fields.foreground.input.text,"#FFFFFF")
  view.color_style_palette_targets.background.click(); view.color_style_swatches[4].click()
  eq(view.color_style_draft.background_enabled,true); eq(view.color_style_fields.background.input.text,"#000000"); eq(view.color_style_fields.background.input.visible,true)
  view.color_style_toggles.bold.click(); view.color_style_toggles.underline.click()
  assert(view.color_style_preview.style:find("background:#000000",1,true)); assert(view.color_style_preview.style:find("font-weight:bold",1,true)); assert(view.color_style_preview.style:find("text-decoration:underline",1,true))
  view.color_style_toggles.enabled.click(); assert(view.color_style_status.message:find("This style is off",1,true))
  assert(view.color_style_preview.style:find("font-weight:normal",1,true)); eq(calls,0)
  eq(view.color_style_saved.room.foreground,ColorStyles.defaults("room").foreground)
  view.color_style_cancel.click(); view.color_style_rows.room.click(); eq(view.color_style_draft.bold,false); eq(view.color_style_draft.enabled,true)
end)
test("color style save passes only a detached complete style and commits only after true",function()
  local view=colorEditor({enabled=false,currency_enabled=false,styles={silver={foreground="#123456"}}},"gold")
  local calls=0; view:setColorStyleCallback(function(id,style)
    calls=calls+1; eq(id,"gold"); eq(style.foreground,"#ABCDEF"); eq(style.background,false); eq(style.bold,true); eq(style.underline,false); eq(style.enabled,true)
    local count=0; for _ in pairs(style) do count=count+1 end; eq(count,5)
    style.foreground="#000000"; return true
  end)
  view.color_style_fields.foreground.input:print("#abcdef"); view.color_style_toggles.bold.click(); assert(view.color_style_save.click())
  eq(calls,1); eq(view.color_style_saved.gold.foreground,"#ABCDEF"); eq(view.color_styles_config.styles.gold.foreground,"#ABCDEF")
  eq(view.color_style_saved.silver.foreground,"#123456"); eq(view.color_options.enabled,false); eq(view.color_options.currency,false)
  assert(view.color_style_status.message:find("Saved.",1,true)); assert(view.color_style_status.message:find("All highlights",1,true))
end)
test("color failed callbacks preserve saved catalog snapshot and draft and escape errors",function()
  local view=colorEditor(); local original=view.color_style_saved.room.foreground
  view.color_style_fields.foreground.input:print("#ABCDEF")
  view:setColorStyleCallback(function(id,style)
    view:setColorStyles({styles={[id]=style}}); return nil,"disk <full>"
  end)
  local ok,err=view.color_style_save.click(); eq(ok,nil); assert(err:find("disk <full>",1,true))
  eq(view.color_style_saved.room.foreground,original); eq(view.color_styles_config.styles,nil)
  eq(view.color_style_fields.foreground.input.text,"#ABCDEF"); eq(view.color_settings_page,"editor")
  assert(view.color_style_status.message:find("disk &lt;full&gt;",1,true)); eq(view.color_style_status.parent,view.color_settings_panel)
  view:setColorStyleCallback(function() error("save failed") end); eq(view.color_style_save.click(),nil); eq(view.color_style_saved.room.foreground,original)
  view:setColorStyleCallback(function() return "yes" end); eq(view.color_style_save.click(),nil)
  view:setColorStyleCallback(nil); eq(view.color_style_save.click(),nil); eq(view.color_style_saved.room.foreground,original)
  view:setColorStyleCallback(function(id,style) view:setColorStyles({styles={[id]=style}}); return true end)
  assert(view.color_style_save.click()); eq(view.color_style_saved.room.foreground,"#ABCDEF"); eq(view.color_style_error,nil)
end)
test("reset selected default is a draft until saved and preserves other styles and categories",function()
  local config={enabled=true,notice_enabled=false,styles={notice={foreground="#010203",background=false,bold=false,underline=false,enabled=false},gold={foreground="#112233"}}}
  local view=colorEditor(config,"notice"); local calls=0; view:setColorStyleCallback(function() calls=calls+1; return true end)
  assert(view.color_style_reset.click()); local default=ColorStyles.defaults("notice")
  for _,key in ipairs({"foreground","background","bold","underline","enabled"}) do eq(view.color_style_draft[key],default[key]) end
  eq(calls,0); eq(view.color_style_saved.notice.foreground,"#010203"); eq(view.color_style_saved.gold.foreground,"#112233")
  view.color_style_cancel.click(); view.color_style_rows.notice.click(); eq(view.color_style_draft.foreground,"#010203")
  view.color_style_reset.click(); assert(view.color_style_save.click()); eq(calls,1); eq(view.color_style_saved.notice.foreground,default.foreground)
  eq(view.color_style_saved.gold.foreground,"#112233"); eq(view.color_options.notice,false)
end)
test("color editor hides every input swatch and action across modal transitions",function()
  local transitions={
    function(v) v:showHelp() end, function(v) v:showChatSettings() end,
    function(v) v:showKeybindingSettings({}) end, function(v) v:showMapSettings({}) end,
    function(v) v:showMapLibrary() end, function(v) v:showRollerSettings({}) end,
    function(v) v:showFeedback() end, function(v) v:showSupport() end,
    function(v) v:showLatentPsionAlert() end, function(v) v:setColorMenuVisible(true) end,
    function(v) v.color_settings_close.click() end, function(v) v.color_settings_overlay.click() end,
  }
  for _,transition in ipairs(transitions) do
    local view=colorEditor(); local calls=0; view:setColorStyleCallback(function() calls=calls+1; return true end)
    view.color_style_fields.foreground.input:print("#123456"); transition(view)
    eq(view.color_settings_visible,false); eq(view.color_style_draft,nil); eq(calls,0)
    for _,widget in ipairs(view:colorSettingsWidgets()) do eq(widget.visible,false) end
  end
  local view=chatView(); for _,widget in ipairs(view.color_style_widgets) do eq(widget.visible,false) end
  view:showKeybindingSettings({}); view:showColorSettings(); eq(view.keybindings_visible,false)
end)
test("color editor cleanup and reuse release drafts and save callbacks",function()
  local view=colorEditor(); view:setColorStyleCallback(function() return true end)
  assert(view:prepareForReuse(view.settings)); eq(view.color_style_callback,nil); eq(view.color_style_draft,nil)
  for _,widget in ipairs(view:colorSettingsWidgets()) do eq(widget.visible,false) end
  view:showColorSettings(); view:selectColorStyle("room"); view:delete(); eq(view.root,nil); eq(view.color_style_callback,nil)
  for _,widget in ipairs(view:colorSettingsWidgets()) do eq(widget.visible,false) end
end)
test("reusable color editor rejects incomplete inputs catalog and palette",function()
  local view=chatView(); view.color_style_fields.background.input.getText=nil; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.color_style_rows.darkness=nil; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.color_style_swatches[1].deleted=true; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.color_style_group_order=nil; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.color_style_toggle_order[1]=nil; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.color_style_widgets[1]={}; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.custom_highlight_phrase.getText=nil; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view.custom_highlight_swatches[1].deleted=true; eq(View.validateReusable(view,view.settings),nil)
  view=chatView(); view:setColorStyles({custom_rules={{phrase="gate",foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}}}); view.custom_highlight_rows[1]=nil; eq(View.validateReusable(view,view.settings),nil)
end)
local function withColorViewAdapter(run)
  local original=Geyser; Geyser=fakeGeyser()
  local ok,err=xpcall(function()
    local settings=require("settings").merge(require("defaults"),{view_contract=VIEW_CONTRACT,view_settings_contract=SETTINGS_CONTRACT})
    run(require("mudlet_adapter").new(),settings)
  end,debug.traceback)
  Geyser=original; if not ok then error(err,0) end
end
test("adapter cold view construction accepts saved color settings before the first layout",function()
  withColorViewAdapter(function(adapter,settings)
    local view=adapter:createView(settings)
    eq(view.layout,nil); eq(type(view.map_center_callback),"function")
    for _,widget in ipairs(view:colorSettingsWidgets()) do eq(widget.visible,false) end
    assert(view:setColorStyles({enabled=true,races_enabled=false,styles={["race:human"]={foreground="#010203",background="#112233",bold=true,underline=true,enabled=true}}}))
    assert(View.validateReusable(view,settings)); view:applyLayout(require("layout").compute(320,260)); view:update(require("state").normalize({}))
    assert(view:showColorSettings()); assert(view:selectColorStyle("race:human"))
    eq(view.color_style_fields.foreground.input.text,"#010203"); eq(view.color_style_fields.background.input.text,"#112233")
    assert(view.color_style_status.message:find("category is currently off",1,true))
    view:delete(); eq(view.root,nil)
  end)
end)
test("adapter rejects an old view before rebinding methods and can construct its replacement",function()
  withColorViewAdapter(function(adapter,settings)
    local old=adapter:createView(settings); local root=old.root
    for key in pairs(old) do if key:match("^color_style") then old[key]=nil end end
    old.color_settings_groups_tab=nil; old.color_settings_styles_tab=nil; old.color_settings_status=nil
    local oldMethods={delete=function(self) self.root:delete(); self.root=nil end}
    local oldMetatable={__index=oldMethods}; setmetatable(old,oldMetatable)
    local called,adopted,err=pcall(adapter.adoptView,adapter,old,settings)
    eq(called,true); eq(adopted,nil); assert(err:find("missing color_settings",1,true)); eq(getmetatable(old),oldMetatable)
    old:delete(); eq(root.deleted,true)
    local replacement=adapter:createView(settings); assert(replacement~=old)
    replacement:setColorStyles(settings.colorization); replacement:applyLayout(require("layout").compute(1200,800)); replacement:update(require("state").normalize({}))
    assert(View.validateReusable(replacement,settings)); replacement:showColorSettings(); replacement:selectColorStyle("notice")
    eq(replacement.color_style_fields.foreground.input.visible,true); replacement:delete()
  end)
end)
test("rejected damaged view cleanup removes its root even when editor cleanup is incomplete",function()
  withColorViewAdapter(function(adapter,settings)
    local damaged=adapter:createView(settings); local root=damaged.root
    damaged.color_option_buttons=nil
    local called,adopted=pcall(adapter.adoptView,adapter,damaged,settings); eq(called,true); eq(adopted,nil)
    assert(pcall(damaged.delete,damaged)); eq(root.deleted,true); eq(damaged.root,nil)
    local replacement=adapter:createView(settings); assert(View.validateReusable(replacement,settings)); replacement:delete()
  end)
end)
test("compatible view adoption keeps saved colors while discarding unsaved color edits",function()
  withColorViewAdapter(function(adapter,settings)
    local view=adapter:createView(settings); local root=view.root
    view:setColorStyles({styles={room={foreground="#123456"}}}); view:applyLayout(require("layout").compute(420,280))
    view:showColorSettings(); view:selectColorStyle("room"); view.color_style_fields.foreground.input:print("#ABCDEF")
    view:setColorStyleCallback(function() error("retired callback") end)
    local adopted=assert(adapter:adoptView(view,settings)); eq(adopted,view); eq(view.root,root); eq(root.deleted,nil)
    eq(view.color_style_callback,nil); eq(view.color_style_draft,nil)
    for _,widget in ipairs(view:colorSettingsWidgets()) do eq(widget.visible,false) end
    view:showColorSettings(); view:selectColorStyle("room"); eq(view.color_style_fields.foreground.input.text,"#123456")
    view:delete()
  end)
end)
test("adapter adoption preserves custom phrase widgets and saved rules",function()
  withColorViewAdapter(function(adapter,settings)
    local view=adapter:createView(settings); local root=view.root
    view:setColorStyles({custom_rules={{phrase="old gate",foreground="#79D98B",background=false,bold=false,underline=false,enabled=true}}})
    view:applyLayout(require("layout").compute(420,280)); view:showColorSettings(); view.color_settings_custom_tab.click()
    local row=view.custom_highlight_rows[1]; row.click(); view.custom_highlight_phrase:print("unsaved")
    view:setCustomHighlightCallbacks(function() error("retired") end,function() error("retired") end)
    assert(adapter:adoptView(view,settings)); eq(view.root,root); eq(root.deleted,nil)
    eq(view.custom_highlight_save_callback,nil); eq(view.custom_highlight_delete_callback,nil)
    eq(view.custom_highlight_draft,nil); eq(view.custom_highlight_rules[1].phrase,"old gate")
    view:showColorSettings(); view.color_settings_custom_tab.click(); eq(view.custom_highlight_rows[1],row)
    row.click(); eq(view.custom_highlight_phrase.text,"old gate")
    view:delete()
  end)
end)
test("color preview explicitly renders chosen text color and emphasis under Geyser label wrapping",function()
  local view=colorEditor({styles={room={foreground="#010203",background="#112233",bold=true,underline=true,enabled=true}}})
  eq(view.color_style_preview.echo_color,"nocolor")
  assert(view.color_style_preview.message:find("color:#010203",1,true))
  assert(view.color_style_preview.message:find("<u><b>The town square</b></u>",1,true))
  view.color_style_toggles.enabled.click()
  assert(view.color_style_preview.message:find("color:"..view.settings.theme.text,1,true))
  eq(view.color_style_preview.message:find("<b>",1,true),nil); eq(view.color_style_preview.message:find("<u>",1,true),nil)
end)
test("category persistence failures leave displayed switch state unchanged and show an error",function()
  local view=chatView(); view:applyLayout(require("layout").compute(320,260)); view:showColorSettings()
  local before=view.color_option_buttons.damage.style
  view:setColorOptionsCallback(function(key,wanted) eq(key,"damage"); eq(wanted,false); return nil,"disk <full>" end)
  local ok,err=view.color_option_buttons.damage.click(); eq(ok,nil); eq(err,"disk <full>")
  eq(view.color_options.damage,true); eq(view.color_option_buttons.damage.style,before); eq(view.color_settings_visible,true)
  eq(view.color_settings_status.visible,true); eq(view.color_settings_status.parent,view.color_settings_panel)
  assert(view.color_settings_status.message:find("disk &lt;full&gt;",1,true))
  view:setColorToggleCallback(function() return nil,"not saved" end); eq(view.color_option_buttons.enabled.click(),nil); eq(view.color_enabled,true)
  view:setColorOptionsCallback(function() error("not saved") end); eq(view.color_option_buttons.damage.click(),nil); eq(view.color_options.damage,true)
  view:setColorOptionsCallback(function(_,wanted) return wanted end); eq(view.color_option_buttons.damage.click(),false)
  eq(view.color_options.damage,false); eq(view.color_settings_error,nil)
  local called; view:setColorOptionsCallback(function(key,wanted) called=key; return wanted end)
  eq(view.color_option_buttons.mapper.click(),false); eq(called,"mapper"); eq(view.color_styles_config.mapper,nil)
end)
test("color snapshot respects group switches and legacy highlights without changing mapper",function()
  local view=chatView(); view:setColorOptions({mapper=false})
  view:setColorStyles({enabled=false,room_enabled=false,exits_enabled=false,highlights_enabled=false,illumination_enabled=true})
  eq(view.color_options.mapper,false); eq(view.color_options.enabled,false); eq(view.color_options.room,false); eq(view.color_options.exits,false)
  eq(view.color_options.attack,false); eq(view.color_options.notice,false); eq(view.color_options.illumination,true); eq(view.color_options.currency,true)
end)

test("WORLD UI and chat honor legacy highlights fallback unless explicitly overridden",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showColorSettings()
  local entries={{category="WORLD",message="just arrived in the world.",line=" ** Test just arrived in the world."},{category="WORLD",message="has left the world unexpectedly.",line=" ** Test has left the world unexpectedly."}}
  for _,case in ipairs({
    {{highlights_enabled=false},false},
    {{highlights_enabled=true},true},
    {{highlights_enabled=false,world_enabled=true},true},
    {{highlights_enabled=true,world_enabled=false},false},
  }) do
    local config,wanted=case[1],case[2]; assert(view:setColorStyles(config))
    eq(view.color_options.world,wanted); assert(view.color_option_buttons.world.message:find(wanted and "ON" or "OFF",1,true))
    view:renderChat(entries,{"WORLD"},"WORLD"); eq(#view.chat_entries,2); eq(view.chat_active_filter,"WORLD")
    for index,entry in ipairs(entries) do
      local style=require("color_styles").resolve({},index==1 and "world_arrival" or "world_departure")
      eq(view.chat_output.echoFormats[index].foreground,wanted and style.foreground or nil)
      eq(view.chat_output.hechoes[index],wanted and style.foreground.."WORLD#r" or "#9eafc6WORLD#r")
      eq(view.chat_output.echoes[index]," "..entry.line.."\n")
    end
  end
end)

test("color options menu exposes current and future feature toggles",function()
  local view=chatView(); local calls={}
  view:setColorToggleCallback(function() calls[#calls+1]={key="enabled"}; return false end)
  view:setColorOptionsCallback(function(key,value) calls[#calls+1]={key=key,value=value}; return value end)
  view:setColorOptions({enabled=true,notice=true,room=true,exits=false,currency=true,races=true,classes=true,portal=true,attack=true,damage=true,danger=true,recovery=true,upkeep=true,spell=true,discovery=true,illumination=true})
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click()
  eq(view.color_menu_visible,true); eq(view.color_menu.visible,true); eq(view.color_menu_scrim.visible,true)
  eq(#view.option_action_order,17); view:setAutoUpdateEnabled(false); eq(view.option_action_buttons.auto_update.option_text,"AUTOMATIC UPDATES: OFF"); view:setAutoUpdateEnabled(true); eq(view.option_action_buttons.auto_update.option_text,"AUTOMATIC UPDATES: ON"); eq(view:setDisplayTextSize("small"),"small"); eq(view.option_action_buttons.text_size.option_text,"HUD TEXT: SMALL"); eq(view:setMainConsoleAutoWrap(false),false); eq(view.option_action_buttons.auto_main_wrap.option_text,"AUTO MAIN WRAP: OFF"); eq(view:setMainConsoleAutoWrap(true),true); eq(view.option_action_buttons.auto_main_wrap.option_text,"AUTO MAIN WRAP: ON"); view.option_action_buttons.color_settings.click(); eq(view.color_settings_visible,true)
  for _,key in ipairs(view.color_option_order) do eq(view.color_option_buttons[key].visible,true) end
  eq(view.color_option_buttons.room.message:find("ROOM TITLES",1,true)~=nil,true)
  eq(view.color_option_buttons.exits.message:find("OFF",1,true)~=nil,true)
  eq(view.color_option_buttons.damage.message:find("DAMAGE TO YOU",1,true)~=nil,true)
  eq(view.color_option_buttons.races.message:find("RACES",1,true)~=nil,true); eq(view.color_option_buttons.classes.message:find("CLASSES",1,true)~=nil,true)
  eq(view.color_option_buttons.illumination.message:find("ILLUMINATED AREAS",1,true)~=nil,true)
  eq(view.color_option_buttons.notice.message:find("IMPORTANT GAME NOTICES",1,true)~=nil,true)
  view.color_option_buttons.exits.click(); eq(calls[#calls].key,"exits"); eq(calls[#calls].value,true); eq(view.color_settings_visible,true)
  view.color_option_buttons.damage.click(); eq(calls[#calls].key,"damage"); eq(calls[#calls].value,false)
  view.color_option_buttons.enabled.click(); eq(calls[#calls].key,"enabled"); eq(view.color_enabled,false)
end)

test("movement buttons are opt-in and the menu reflects the saved choice",function()
  local view=chatView()
  local button=view.option_action_buttons.movement_buttons
  eq(button.option_text,"MOVEMENT BUTTONS: OFF")
  local calls=0
  view:setOptionsActionCallback(function(action)
    eq(action,"movement_buttons"); calls=calls+1
    view:setMovementButtons(calls==1)
    return true
  end)
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); assert(view.option_action_buttons.travel_settings.click())
  eq(button.visible,true); button.click()
  eq(calls,1); eq(button.option_text,"MOVEMENT BUTTONS: ON")
  button.click()
  eq(calls,2); eq(button.option_text,"MOVEMENT BUTTONS: OFF")
end)

test("pinned lists use the displayed character and refresh saved rows on all tabs",function()
  local view=chatView()
  local data={owner="profile:a",character="A <B>",skills={{name="Dodging",disabled=true},{name="Aim"},
    {name="Blade",pinned=true},{name="Armor",pinned=true}},runes={{name="Fire & Ice"}},spells={{name="Portal"}}}
  local calls={}
  view:setOptionsActionCallback(function(action,kind,payload)
    calls[#calls+1]={action,kind,payload}
    if action=="list_pins" then return data end
    for _,row in ipairs(data[kind]) do
      if row.name==payload.name then row.pinned=not row.pinned; return true end
    end
  end)
  view:applyLayout(require("layout").compute(800,600))
  view.color_toggle.click(); eq(#calls,0)
  local open=view.option_action_buttons.list_pins
  eq(open.option_text,"LIST ORDER & PINS…"); open.click()
  local b=view.pin_buttons
  eq(#calls,1); eq(calls[1][1],"list_pins"); eq(calls[1][2],nil)
  eq(open.visible,false); eq(view.refresh_panel,nil)
  for _,group in ipairs(view.option_groups) do eq(group.heading.visible,false) end
  assert(b.title.message:find("A &lt;B&gt;",1,true))
  assert(b[1].message:find("Pinned · Blade",1,true)); assert(b[2].message:find("Pinned · Armor",1,true))
  assert(b[3].message:find("Pin · Aim",1,true)); assert(b[4].message:find("Unavailable · Dodging",1,true))
  eq(data.skills[1].name,"Dodging"); b[4].click(); eq(#calls,1)
  local stale=b[3].click
  assert(b[3].click()); eq(calls[2][1],"toggle_pin"); eq(calls[2][2],"skills")
  eq(calls[2][3].owner,"profile:a"); eq(calls[2][3].name,"Aim"); eq(calls[3][1],"list_pins")
  assert(b[1].message:find("Pinned · Aim",1,true)); assert(b.hint.message:find("Saved",1,true))
  stale(); eq(#calls,3)
  assert(b[1].click()); assert(b[3].message:find("Pin · Aim",1,true))
  b.runes.click(); eq(b[2].visible,false); assert(b[1].message:find("Fire &amp; Ice",1,true))
  assert(b[1].click()); eq(calls[#calls-1][2],"runes"); eq(calls[#calls-1][3].name,"Fire & Ice")
  b.spells.click(); assert(b[1].click()); eq(calls[#calls-1][2],"spells"); eq(calls[#calls-1][3].name,"Portal")
  local count=#calls
  b.back.click(); eq(b.title.visible,false); eq(open.visible,true); eq(view.option_groups[1].heading.visible,true)
  b[1].click(); eq(#calls,count)
  open.click(); eq(view.pin_page.kind,"skills"); b.close.click(); eq(view.color_menu_visible,false)
  eq(view.pin_page,nil); eq(b[1].visible,false)
end)

test("pinned lists explain missing data and keep failed saves retryable",function()
  local view=chatView()
  local data,writes=nil,0
  view:setOptionsActionCallback(function(action)
    if action=="list_pins" then return data,not data and "Cannot load <pins>" or nil end
    writes=writes+1
    if writes==1 then return nil,"Save failed & retry" end
    error("storage unavailable")
  end)
  view:applyLayout(require("layout").compute(800,600))
  view.color_toggle.click(); view.option_action_buttons.list_pins.click()
  local b=view.pin_buttons
  assert(b.hint.message:find("Cannot load &lt;pins&gt;",1,true)); eq(b[1].visible,false)
  data={skills={{name="Focus"}}}
  b.skills.click(); assert(b.hint.message:find("Enter the world",1,true))
  b[1].click(); eq(writes,0)
  data={owner="active"}
  for tab,command in pairs({skills="skill",runes="info magick",spells="info runespells"}) do
    b[tab].click(); eq(b[1].visible,false); assert(b.hint.message:find("Run "..command,1,true))
  end
  data.skills={{name="Focus"}}
  b.skills.click(); eq(b[1].click(),nil); assert(b.hint.message:find("Save failed &amp; retry",1,true))
  assert(b[1].message:find("Pin · Focus",1,true))
  b[1].click(); eq(writes,2); assert(b.hint.message:find("Could not save",1,true))
  view.color_menu_scrim.click(); b[1].click(); eq(writes,2); eq(view.pin_page,nil)
end)

test("pinned lists paginate and wrap in the centered pin window without reads on resize",function()
  local view=chatView()
  local data={owner="a",skills={{name=string.rep("Long",22)}}}
  for i=2,10 do data.skills[i]={name="Skill "..i} end
  local calls=0
  view:setOptionsActionCallback(function() calls=calls+1; return data end)
  view:applyLayout(require("layout").compute(320,240))
  view.color_toggle.click(); view.option_action_buttons.list_pins.click()
  local b=view.pin_buttons
  for _,size in ipairs({{1600,900},{320,240},{220,120}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    for key,button in pairs(b) do
      if key=="back" or key=="close" then eq(button.parent,view.preferences.box);eq(button.visible,true) else
      eq(button.parent,view.preferences.body); eq(button.visible,true)
      assert(button.x>=0 and button.x+button.width<=view.preferences.body.width)
      assert(button.y>=0 and button.y+button.height<=view.preferences.body.content_height)
      end
    end
    assert(b[1].message:find("<br>",1,true)); assert(b[2].y>=b[1].y+b[1].height)
  end
  assert(view.preferences.body.content_height>view.preferences.body.height)
  local stale=b[1].click
  b.next.click(); stale(); eq(b[3].visible,false); assert(b[1].message:find("Skill 9",1,true))
  b.previous.click(); eq(b[8].visible,true); eq(calls,1)
  local row=b[1]; b[1]=nil; eq(View.validateReusable(view,view.settings),nil); b[1]=row
  assert(view:prepareForReuse(view.settings)); eq(view.pin_page,nil); eq(b.back.visible,false)
end)

test("refresh window keeps its timer, stop switch and close in reach on all screen sizes",function()
  local view=chatView()
  local config={auto_refresh_seconds=60,smart_refresh=true,auto_refresh_sections=require("settings").refreshSections()}
  local failed,calls=false,0
  view:setOptionsActionCallback(function(action,key)
    eq(action,"auto_refresh");calls=calls+1
    if failed then return nil end
    if type(key)=="number" then config.auto_refresh_seconds=key
    elseif key=="stop_all" then config.auto_refresh_seconds=0;config.smart_refresh=false;config.refresh_on_login=false
    elseif key=="login" then config.refresh_on_login=not config.refresh_on_login
    elseif key=="smart" then config.smart_refresh=not config.smart_refresh
    else config.auto_refresh_sections[key]=not config.auto_refresh_sections[key] end
    return config
  end)
  view:applyLayout(require("layout").compute(320,240))
  view.color_toggle.click()
  view.option_action_buttons.refresh_settings.click()
  local p=assert(view.refresh_panel)
  local b=view.refresh_buttons
  assert(view.refresh_page and not view.color_menu_visible and not view.options_scroll.visible)
  eq(p.box.parent,view.root);eq(p.shade.raised,true);eq(b.close.raised,true)
  eq(b.stop_all.parent,p.box)
  assert(b.trouble.message:find("Wizzy") and b.trouble.message:find("privately") and b.trouble.message:find("passwords"))
  local choices={15,30,60,120,240,0}
  local function selection(expected)
    for _,n in ipairs(choices) do
      eq(b[n].style:find("background:#193729",1,true)~=nil,n==expected)
    end
  end
  selection(60)
  for _,group in ipairs(view.option_groups) do eq(group.heading.visible,false) end
  eq(view.option_action_buttons.refresh_data.visible,false)
  for _,size in ipairs({{320,240},{480,340},{780,530},{1600,900}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    assert(p.box.x>=0 and p.box.x+p.box.width<=size[1] and p.box.y>=0 and p.box.y+p.box.height<=size[2])
    for _,tab in ipairs({"activity","reports","schedule"}) do
      b[tab].click();eq(p.page,tab)
      local list=p.lists[tab];eq(list.visible,true)
      assert(list.y+list.height<=p.box.height)
      for _,btn in pairs(b) do
        eq(btn.visible,not btn.refresh_tab or btn.refresh_tab==tab)
        if btn.visible then
          local parent=btn.refresh_tab and list or p.box
          eq(btn.parent,parent)
          assert(btn.x>=0 and btn.x+btn.width<=parent.width,btn.name)
          assert(btn.y>=0 and btn.y+btn.height<=(parent.content_height or parent.height),btn.name)
        end
      end
    end
    local edge=0
    for _,n in ipairs(choices) do
      assert(b[n].message:find(n==0 and "OFF" or n.."s",1,true))
      assert(b[n].x>=edge and b[n].width>=40);edge=b[n].x+b[n].width
    end
  end
  view:updateClock({auto_refresh="11/11 · 3s ago · Next 27s"})
  assert(b.hint.message:find("Next 27s",1,true))
  for _,seconds in ipairs(choices) do
    b[seconds].click();eq(config.auto_refresh_seconds,seconds);selection(seconds)
  end
  assert(b.hint.message:find("paused"))
  b.reports.click()
  view:updateClock({section_ages={skills="33s",tac="4m"}})
  assert(b.skills.message:find("33s") and b.tac.message:find("4m") and b.time.message:find("Game Time"))
  b.tac.click();eq(config.auto_refresh_sections.tac,false)
  assert(b.tac.message:find("OFF"))
  failed=true;b.stop_all.click()
  assert(b.hint.message:find("Could not save"))
  failed=false;b.stop_all.click();selection(0)
  assert(b.hint.message:find("Manual only"))
  b.schedule.click();assert(b.smart.message:find("OFF") and b.login.message:find("OFF"))
  b.login.click();b.smart.click();assert(b.smart.message:find("ON") and b.login.message:find("ON"))
  b.back.click();eq(b.close.visible,false);eq(view.option_action_buttons.refresh_data.visible,true)
  local before=calls;b.tac.click();eq(calls,before)
  view.option_action_buttons.refresh_settings.click();eq(view.refresh_panel,p)
  b.reports.click();assert(b.tac.message:find("OFF"))
  b.close.click();assert(not view.refresh_page and not p.shade.visible and not p.box.visible)
  view.color_toggle.click();view.option_action_buttons.refresh_settings.click()
  p.shade.click();eq(b.close.visible,false)
  assert(View.validateReusable(view,view.settings))
  view:showRefreshSettings();assert(view:prepareForReuse(view.settings))
  assert(not p.shade.visible and not view.refresh_page)
end)

test("main input alignment defaults off immediately after automatic main wrap",function()
  local view=chatView(); local button=view.option_action_buttons.align_main_input
  eq(view.main_input_aligned,false); eq(button.option_text,"ALIGN INPUT: OFF")
  eq(button.tooltip,"Align input with main display (left edge only). Input ends before Mudlet's native Search/status controls, which stay visible on the right. Your normal input, draft, history, and aliases remain available. OFF restores the previous input style and compact-input preference."); eq(button.parent,view.preferences.body)
  eq(table.concat(view.option_action_order,","),"character_insights,account_info,refresh_data,refresh_settings,roller_settings,skill_settings,list_display,list_pins,display_settings,color_settings,chat_settings,keybindings_settings,travel_settings,map_settings,command_help,update_settings,support")
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click())
  eq(button.visible,true); assert(button.message:find("ALIGN INPUT: OFF",1,true))
  local wrap=view.option_action_buttons.auto_main_wrap
  assert(button.y>=wrap.y+wrap.height)
end)
test("Mudlet starter UI option is reversible and refreshes its actual status",function()
  local view=chatView(); local button=view.option_action_buttons.base_ui_toggle
  eq(button.option_text,"MUDLET UI: UNAVAILABLE")
  assert(button.tooltip:find("starter panel",1,true))
  local visible=true; local checked=0
  view:setBaseUIStatusCallback(function() checked=checked+1; view:setBaseUIVisible(visible,true) end)
  view:setOptionsActionCallback(function(action)
    eq(action,"base_ui_toggle"); visible=not visible; return view:setBaseUIVisible(visible,true)
  end)
  view:applyLayout(require("layout").compute(420,360)); view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click())
  eq(checked,1); eq(button.option_text,"MUDLET UI: ON"); eq(button.visible,true)
  eq(button.click(),false); eq(button.option_text,"MUDLET UI: OFF"); eq(view.color_menu_visible,false)
  view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click()); eq(checked,2); eq(button.option_text,"MUDLET UI: OFF")
end)

test("main input alignment setter refreshes hidden and open menus independently of wrap",function()
  local view=chatView(); local button=view.option_action_buttons.align_main_input
  view:setMainConsoleAutoWrap(false)
  eq(view:setMainInputAligned(true),true); eq(view.main_input_aligned,true)
  eq(button.option_text,"ALIGN INPUT: ON"); eq(view.color_menu_visible,false)
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click())
  assert(button.message:find("ALIGN INPUT: ON",1,true))
  eq(view:setMainInputAligned(false),false); eq(view.main_input_aligned,false)
  assert(button.message:find("ALIGN INPUT: OFF",1,true)); eq(view.preference_page,"display_settings")
  eq(view.main_console_auto_wrap,false); eq(view.option_action_buttons.auto_main_wrap.option_text,"AUTO MAIN WRAP: OFF")
  local tooltip=button.tooltip
  view:setMainInputAligned(true); view:applyLayout(require("layout").compute(320,260))
  assert(button.message:find("ALIGN INPUT: ON",1,true)); eq(button.tooltip,tooltip)
end)

test("main input alignment optional reason shows paused safely and restores the legacy tooltip",function()
  local view=chatView(); local button=view.option_action_buttons.align_main_input; local originalTip=button.tooltip
  view:applyLayout(require("layout").compute(420,280)); view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click())
  eq(view:setMainInputAligned(true,"  <native&input>\nnot ready  "),true)
  eq(view.main_input_aligned,true); eq(button.option_text,"ALIGN INPUT: ON (PAUSED)")
  assert(button.message:find("ON (PAUSED)",1,true)); assert(button.tooltip:find("&lt;native&amp;input&gt; not ready",1,true))
  eq(button.tooltip:find("<native",1,true),nil); eq(button.tooltip:find("\n",1,true),nil)
  eq(view.main_input_alignment_reason,"<native&input> not ready")
  view:applyLayout(require("layout").compute(320,260)); assert(button.message:find("ON (PAUSED)",1,true))
  eq(view:setMainInputAligned(true),true); eq(button.option_text,"ALIGN INPUT: ON"); eq(button.tooltip,originalTip)
  eq(view.main_input_alignment_reason,nil)
  view:setMainInputAligned(true," \n "); eq(button.option_text,"ALIGN INPUT: ON"); eq(button.tooltip,originalTip)
  view:setMainInputAligned(true,"paused"); eq(view:setMainInputAligned(false,"paused"),false)
  eq(button.option_text,"ALIGN INPUT: OFF"); eq(button.tooltip,originalTip); eq(view.main_input_alignment_reason,nil)
  button.setToolTip=function() error("unavailable") end
  eq(view:setMainInputAligned(true,"unavailable"),true); eq(button.option_text,"ALIGN INPUT: ON (PAUSED)")
end)

test("main input alignment clicks delegate toggling to the options callback",function()
  local view=chatView(); local calls={}; local aligned=false
  view:setOptionsActionCallback(function(action,...)
    calls[#calls+1]=action; eq(select("#",...),0); eq(view.color_menu_visible,false)
    aligned=not aligned; return view:setMainInputAligned(aligned)
  end)
  view:applyLayout(require("layout").compute(1200,800))
  for _,wanted in ipairs({true,false}) do
    view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click()); eq(view.option_action_buttons.align_main_input.click(),wanted)
    eq(calls[#calls],"align_main_input"); eq(view.main_input_aligned,wanted)
    view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click()); assert(view.option_action_buttons.align_main_input.message:find(wanted and "ALIGN INPUT: ON" or "ALIGN INPUT: OFF",1,true))
    view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click())
  end
  eq(#calls,2)
end)

test("main input alignment keeps its state when the options action is unavailable or fails",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click())
  local ok,err=view.option_action_buttons.align_main_input.click()
  eq(ok,nil); eq(err,"options action is unavailable"); eq(view.main_input_aligned,false)
  view:setMainInputAligned(true)
  view:setOptionsActionCallback(function(action) eq(action,"align_main_input"); return nil,"Could not save alignment" end)
  view.color_toggle.click(); assert(view.option_action_buttons.display_settings.click()); ok,err=view.option_action_buttons.align_main_input.click()
  eq(ok,nil); eq(err,"Could not save alignment"); eq(view.main_input_aligned,true)
  eq(view.option_action_buttons.align_main_input.option_text,"ALIGN INPUT: ON")
end)

test("chat settings separates visible clearing from confirmed saved-history deletion",function()
  local view=chatView(); local actions={}; local sourceCall; view:setOptionsActionCallback(function(action,key,wanted) actions[#actions+1]=action; if action=="chat_all_source" then sourceCall={key=key,wanted=wanted}; return wanted elseif action=="chat_clear_visible" then return true,12 elseif action=="chat_clear_saved" then return true,3 end; return true end)
  view:setChatAllSources({ROOM=true,COMBAT=false})
  view:applyLayout(require("layout").compute(1024,600)); view.color_toggle.click(); view.option_action_buttons.chat_settings.click()
  eq(view.chat_settings_visible,true); eq(view.chat_settings_panel.visible,true)
  assert(view.chat_all_source_buttons.COMBAT.message:find("OFF",1,true)); assert(view.chat_all_source_buttons.ROOM.message:find("ON",1,true))
  eq(view.chat_all_source_buttons.COMBAT.click(),true); eq(sourceCall.key,"COMBAT"); eq(sourceCall.wanted,true); assert(view.chat_all_source_buttons.COMBAT.message:find("ON",1,true))
  eq(view.chat_all_source_buttons.ROOM.click(),false); eq(sourceCall.key,"ROOM"); eq(sourceCall.wanted,false); assert(view.chat_all_source_buttons.ROOM.message:find("OFF",1,true))
  assert(view.chat_settings_clear_visible.click()); eq(actions[#actions],"chat_clear_visible"); eq(view.chat_settings_status.message:find("12 visible",1,true)~=nil,true)
  assert(view.chat_settings_clear_saved.click()); eq(actions[#actions],"chat_clear_visible"); eq(view.chat_settings_clear_pending,true)
  assert(view.chat_settings_clear_saved.click()); eq(actions[#actions],"chat_clear_saved"); eq(view.chat_settings_clear_pending,false); eq(view.chat_settings_status.message:find("3 saved",1,true)~=nil,true)
  view.chat_settings_close.click(); eq(view.chat_settings_visible,false)
end)
test("chat sound defaults expose all canonical channel controls through Options",function()
  local Sounds=require("chat_sounds"); local view=chatView(); local used={}
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); view.option_action_buttons.chat_settings.click()
  eq(view.chat_settings_visible,true); eq(#view.chat_sound_order,10); eq(view.chat_sounds.volume,60)
  for index,key in ipairs(Sounds.tabOrder) do
    eq(view.chat_sound_order[index],key)
    local setting=view.chat_sounds.tabs[key]; local row=view.chat_sound_rows[key]
    eq(setting.enabled,key=="STAFF"); eq(setting.sound,key:lower()); eq(used[setting.sound],nil); used[setting.sound]=true
    assert(row.enabled.message:find(setting.enabled and "ON" or "OFF",1,true))
    assert(row.choice.message:find(Sounds.get(setting.sound).label,1,true)); eq(row.preview.visible,true)
  end
  assert(view.chat_sound_explanation.message:find("Staff ON; other tabs OFF. Choose a sound, Preview, changes save automatically.",1,true))
  eq(view.chat_sound_explanation.message:find("fallback",1,true),nil); eq(view.chat_sound_explanation.message:find("bursts",1,true),nil)
  assert(view.chat_sound_explanation.tooltip:find("Preview works even when OFF. Mudlet/media mute still applies.",1,true))
  assert(view.chat_sound_caption.tooltip:find("ALL is a fallback",1,true))
  assert(view.chat_sound_caption.tooltip:find("one ding per second per tab",1,true))
end)
test("chat sound toggles send each tab and accept saved false only after persistence",function()
  local view=chatView(); local calls={}
  view:setOptionsActionCallback(function(action,tab,value)
    eq(action,"chat_sound_enabled"); eq(type(value),"boolean"); eq(view:chatSoundSetting(tab).enabled,not value)
    calls[#calls+1]={action,tab,value}; return value
  end)
  for _,key in ipairs(view.chat_sound_order) do
    local row=view.chat_sound_rows[key]; local original=view:chatSoundSetting(key).enabled
    eq(row.enabled.click(),not original); eq(view:chatSoundSetting(key).enabled,not original)
    eq(calls[#calls][2],key); eq(calls[#calls][3],not original)
    eq(row.enabled.click(),original); eq(view:chatSoundSetting(key).enabled,original)
    eq(view.settings.chat.sounds.tabs[key].enabled,original)
  end
  eq(#calls,20)
end)
test("chat sound selectors cycle the catalog in both directions with exact payloads",function()
  local Sounds=require("chat_sounds"); local view=chatView(); local calls={}
  view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
  view:setOptionsActionCallback(function(action,tab,value)
    eq(action,"chat_sound_choice"); assert(Sounds.get(value)); calls[#calls+1]={tab,value}; return value
  end)
  for index,key in ipairs(Sounds.tabOrder) do
    local row=view.chat_sound_rows[key]; local catalogIndex
    for i,sound in ipairs(Sounds.catalog) do if sound.id==key:lower() then catalogIndex=i; break end end
    local nextId=Sounds.catalog[catalogIndex%#Sounds.catalog+1].id
    eq(row.next.click(),nextId); eq(calls[#calls][1],key); eq(calls[#calls][2],nextId)
    eq(view:chatSoundSetting(key).sound,nextId); assert(row.choice.message:find(Sounds.get(nextId).label,1,true))
    eq(row.previous.click(),key:lower()); eq(view:chatSoundSetting(key).sound,key:lower())
  end
  eq(view.chat_sound_rows.ALL.previous.click(),"world"); eq(view.chat_sound_rows.ALL.next.click(),"all")
  eq(#calls,22)
end)
test("chat sound previews work while OFF and never save or toggle settings",function()
  local view=chatView(); local calls={}; local saved=view.settings.chat.sounds
  view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
  view:setOptionsActionCallback(function(action,tab,value)
    calls[#calls+1]={action,tab,value}; return true
  end)
  for _,key in ipairs(view.chat_sound_order) do
    local before=view:chatSoundSetting(key).enabled
    eq(view.chat_sound_rows[key].preview.click(),true)
    eq(calls[#calls][1],"chat_sound_preview"); eq(calls[#calls][2],key); eq(calls[#calls][3],key:lower())
    eq(view:chatSoundSetting(key).enabled,before); eq(view.settings.chat.sounds,saved)
  end
  eq(#calls,#view.chat_sound_order)
  view:setOptionsActionCallback(function() return nil,"Media is muted" end)
  local ok,err=view.chat_sound_rows.ROOM.preview.click(); eq(ok,nil); eq(err,"Media is muted")
  eq(view:chatSoundSetting("ROOM").enabled,false); assert(view.chat_sound_status.message:find("Media is muted",1,true))
end)
test("chat sound save failures preserve toggles choices volume and saved settings",function()
  local Sounds=require("chat_sounds"); local config=Sounds.defaults(); local view=chatView(nil,nil,nil,nil,config)
  view:applyLayout(require("layout").compute(320,260)); view:showChatSettings()
  view:setOptionsActionCallback(function() return nil,"disk <full>" end)
  for _,button in ipairs({view.chat_sound_rows.STAFF.enabled,view.chat_sound_rows.ROOM.enabled,view.chat_sound_rows.STAFF.next,view.chat_sound_volume_up}) do
    local ok,err=button.click(); eq(ok,nil); eq(err,"disk <full>")
    eq(view.chat_sounds.tabs.STAFF.enabled,true); eq(view.chat_sounds.tabs.ROOM.enabled,false)
    eq(view.chat_sounds.tabs.STAFF.sound,"staff"); eq(view.chat_sounds.volume,60); eq(view.settings.chat.sounds,config)
    assert(view.chat_sound_status.message:find("disk &lt;full&gt;",1,true))
  end
  assert(view.chat_sound_rows.STAFF.enabled.message:find("ON",1,true)); assert(view.chat_sound_rows.ROOM.enabled.message:find("OFF",1,true))
  assert(view.chat_sound_rows.STAFF.choice.message:find("Staff Three-Tone",1,true)); assert(view.chat_sound_volume.message:find("60%",1,true))
  view:setOptionsActionCallback(function() error("save failed") end)
  local ok,err=view.chat_sound_rows.STAFF.enabled.click(); eq(ok,nil); assert(err:find("save failed",1,true)); eq(view.chat_sounds.tabs.STAFF.enabled,true)
  view:setOptionsActionCallback(nil); ok,err=view.chat_sound_rows.ROOM.next.click(); eq(ok,nil); assert(err:find("unavailable",1,true)); eq(view.chat_sounds.tabs.ROOM.sound,"room")
end)
test("chat sound volume uses shared ten point steps and clamps at one and one hundred",function()
  local view=chatView(); local calls={}
  view:setOptionsActionCallback(function(action,tab,value)
    eq(action,"chat_sound_volume"); eq(tab,nil); calls[#calls+1]=value; return value
  end)
  eq(view.chat_sound_volume_down.click(),50); eq(view.chat_sound_volume_up.click(),60)
  for _=1,6 do view.chat_sound_volume_up.click() end
  eq(view.chat_sounds.volume,100); eq(calls[#calls],100)
  for _=1,12 do view.chat_sound_volume_down.click() end
  eq(view.chat_sounds.volume,1); eq(calls[#calls],1); eq(view.settings.chat.sounds.volume,1)
  view:setOptionsActionCallback(function() return 35 end)
  eq(view.chat_sound_volume_up.click(),35); eq(view.chat_sounds.volume,35)
end)
test("chat sound config initializes updates and captures settings without aliasing callers",function()
  local config={volume=40,tabs={STAFF={enabled=false,sound="room"}}}; local view=chatView(nil,nil,nil,nil,config)
  eq(view.chat_sounds.volume,40); eq(view.chat_sounds.tabs.STAFF.enabled,false); eq(view.chat_sounds.tabs.STAFF.sound,"room")
  config.volume=70; config.tabs.STAFF.sound="esp"; eq(view.chat_sounds.volume,40); eq(view.chat_sounds.tabs.STAFF.sound,"room")
  view:showChatSettings(); eq(view.chat_sounds.volume,70); eq(view.chat_sounds.tabs.STAFF.sound,"esp")
  view:applyLayout(require("layout").compute(900,700))
  local update={volume=25,tabs={ROOM={enabled=true,sound="contact"}}}; assert(view:setChatSounds(update))
  update.tabs.ROOM.sound="combat"; eq(view.chat_sounds.tabs.ROOM.sound,"contact")
  assert(view.chat_sound_rows.ROOM.choice.message:find("Mind Echo",1,true)); assert(view.chat_sound_volume.message:find("25%",1,true))
  local before=view.chat_sounds
  local ok=view:setChatSounds({volume=101}); eq(ok,nil); eq(view.chat_sounds,before)
  ok=view:setChatSounds({tabs={ROOM={sound="https://example.invalid/tone.wav"}}}); eq(ok,nil); eq(view.chat_sounds,before)
end)
test("chat sound controls reject unknown sounds tabs and malformed callback results",function()
  local view=chatView(); local calls=0
  view:setOptionsActionCallback(function() calls=calls+1; return true end)
  eq(view:changeChatSound("chat_sound_choice","ROOM","../tone.wav"),nil)
  eq(view:changeChatSound("chat_sound_enabled","UNKNOWN",true),nil)
  eq(view:changeChatSound("chat_sound_enabled","ROOM","false"),nil)
  eq(view:changeChatSound("chat_sound_volume",nil,0/0),nil); eq(calls,0)
  for _,case in ipairs({{"chat_sound_enabled","STAFF",false,"false"},{"chat_sound_choice","ROOM","esp",true},{"chat_sound_volume",nil,70,101}}) do
    view:setOptionsActionCallback(function() return case[4] end)
    eq(view:changeChatSound(case[1],case[2],case[3]),nil)
    eq(view.chat_sounds.tabs.STAFF.enabled,true); eq(view.chat_sounds.tabs.ROOM.sound,"room"); eq(view.chat_sounds.volume,60)
  end
end)
test("chat sound custom rows canonicalize actual tabs and default OFF with Soft Bell",function()
  local view=chatView(); view.settings.chat.tab_order={"QUEST LOG","OWN","WHISPER","<BAD>"}
  view:applyLayout(require("layout").compute(1200,800))
  view:renderChat({},{"QUEST LOG","EVENTS-2","OWN","WHISPER","<BAD>",string.rep("A",33)},"ALL")
  view:showChatSettings(); eq(#view.chat_sound_order,12)
  eq(view.chat_sound_rows.OWN,nil); eq(view.chat_sound_rows.WHISPER,nil); eq(view.chat_sound_rows["<BAD>"],nil)
  for _,key in ipairs({"QUEST LOG","EVENTS-2"}) do
    local row=view.chat_sound_rows[key]; assert(row); eq(view:chatSoundSetting(key).enabled,false); eq(view:chatSoundSetting(key).sound,"all")
    assert(row.choice.message:find("Soft Bell",1,true))
  end
  local calls={}; view:setOptionsActionCallback(function(action,tab,value) calls[#calls+1]={action,tab,value}; return value end)
  eq(view.chat_sound_rows["QUEST LOG"].enabled.click(),true); eq(calls[1][1],"chat_sound_enabled"); eq(calls[1][2],"QUEST LOG"); eq(calls[1][3],true)
  eq(view.chat_sound_rows["QUEST LOG"].next.click(),"room"); eq(view.settings.chat.sounds.tabs["QUEST LOG"].sound,"room")
  view:hideChatSettings(); view:showChatSettings(); eq(view:chatSoundSetting("QUEST LOG").enabled,true)
  local old=view.chat_sound_rows["EVENTS-2"].preview; view:renderChat({},{"QUEST LOG"},"ALL"); eq(old.deleted,true); eq(view.chat_sound_rows["EVENTS-2"],nil)
  local categories={}; for i=1,80 do categories[i]="CUSTOM "..i end
  view:renderChat({},categories,"ALL"); eq(#view.chat_sound_order,require("chat_sounds").MAX_TABS)
end)
test("all chat sound controls scroll without overlap and Close stays fixed at small and large sizes",function()
  local view=chatView(); view:renderChat({},{string.rep("A",32)},"ALL"); view:showChatSettings()
  for _,size in ipairs({{280,240},{320,260},{400,300},{420,500},{760,700},{1920,1080}}) do
    for _,bodyFont in ipairs({14,24}) do
      local layout=require("layout").compute(size[1],size[2]); layout.body_font=bodyFont; view:applyLayout(layout)
      local content,panel,close=view.chat_settings_content,view.chat_settings_panel,view.chat_settings_close
      eq(content.kind,"scrollbox"); eq(close.parent,panel); eq(content.y+content.height<=close.y,true); eq(close.y+close.height<=panel.height,true)
      eq(panel.x>=0 and panel.x+panel.width<=size[1],true); eq(panel.y>=0 and panel.y+panel.height<=size[2],true)
      eq(view.chat_sound_caption.y>=view.chat_settings_visibility.y+view.chat_settings_visibility.height,true)
      eq(view.chat_settings_text.y>view.chat_main_buttons.GAINS.y,true)
      eq(view.chat_sound_caption.y>view.chat_all_source_buttons.WORLD.y,true)
      local children={}
      for _,widget in ipairs(view:chatSettingsWidgets()) do
        if widget.parent==content then
          children[#children+1]=widget; eq(widget.visible,true); eq(widget.width>0 and widget.height>0,true)
          eq(widget.x>=0 and widget.x+widget.width<=content.width-18,true)
          eq(widget.y>=0 and widget.y+widget.height<=content.content_height,true)
          if widget.click then
            eq(widget.height<=content.height,true)
            local scroll=math.min(widget.y,content.content_height-content.height)
            eq(widget.y-scroll>=0 and widget.y+widget.height-scroll<=content.height,true)
          end
        end
      end
      for i=1,#children do for j=i+1,#children do
        local a,b=children[i],children[j]
        local overlap=a.x<b.x+b.width and b.x<a.x+a.width and a.y<b.y+b.height and b.y<a.y+a.height
        if overlap then error("overlapping chat settings controls: "..a.name.." / "..b.name) end
      end end
      for _,key in ipairs(view.chat_sound_order) do
        local row=view.chat_sound_rows[key]
        for _,name in ipairs({"caption","enabled","previous","choice","next","preview"}) do eq(row[name].parent,content); eq(row[name].visible,true) end
        eq(row.preview.y+row.preview.height<=view.chat_settings_clear_visible.y,true)
      end
      eq(content.content_height>content.height,true)
    end
  end
end)
test("chat height stays near the top before scrollable sound rows on regular desktop screens",function()
  local view=chatView(); view:showChatSettings()
  for _,size in ipairs({{1024,768},{1200,800},{1366,768},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local content=view.chat_settings_content
    eq(view.chat_settings_panel.height<=740,true)
    eq(view.chat_settings_height_caption.y,view.chat_settings_outgoing.y+view.chat_settings_outgoing.height+6)
    eq(view.chat_settings_height_reset.y+view.chat_settings_height_reset.height<=content.height,true)
    eq(view.chat_sound_caption.y>view.chat_settings_height_reset.y+view.chat_settings_height_reset.height,true)
    for _,key in ipairs(view.chat_sound_order) do
      for _,name in ipairs({"caption","enabled","previous","choice","next","preview"}) do
        local widget=view.chat_sound_rows[key][name]
        eq(widget.y+widget.height<=content.content_height,true)
        local scroll=math.min(widget.y,content.content_height-content.height)
        eq(widget.y-scroll>=0 and widget.y+widget.height-scroll<=content.height,true)
      end
    end
    eq(view.chat_settings_close.y>=content.y+content.height,true)
  end
end)
test("chat sound startup and resize accept Geyser px constraints through pixel getters",function()
  local original=Geyser; local geyser=fakeGeyser(); local newLabel=geyser.Label.new
  function geyser.Label:new(cons,parent)
    local item=newLabel(self,cons,parent)
    if cons.name:match("^DGHUD%.ChatSettings%.Sounds%.Row%.") then
      -- Geyser.calc_constraints converts numbers to px strings on creation
      -- and every resize; get_width supplies the resolved numeric pixels.
      function item:resize(width,height)
        self.pixel_width=math.floor(width); self.width=string.format("%dpx",self.pixel_width)
        self.height=string.format("%dpx",math.floor(height))
      end
      function item:get_width() self.width_reads=(self.width_reads or 0)+1; return self.pixel_width end
      item:resize(cons.width,cons.height)
    end
    return item
  end
  Geyser=geyser
  local ok,err=xpcall(function()
    local settings=require("settings").resolve(require("defaults"),{})
    local view=View.new(settings); local calls=0
    view:setOptionsActionCallback(function() calls=calls+1; return true end)
    for _,key in ipairs(view.chat_sound_order) do
      local caption=view.chat_sound_rows[key].caption
      eq(caption.width,"10px"); eq(caption.width_reads,nil); eq(caption:get_width(),10); eq(caption.message,nil)
    end
    for _,size in ipairs({{1920,1080},{320,260},{1200,800}}) do
      view:applyLayout(require("layout").compute(size[1],size[2])); view:showChatSettings()
      for _,key in ipairs(view.chat_sound_order) do
        local caption=view.chat_sound_rows[key].caption; local before=caption.width_reads
        assert(caption.width:match("^%d+px$")); eq(caption:get_width()>10,true)
        view:renderChatSounds(); eq(caption.width_reads>before+1,true)
        assert(caption.message:find(key,1,true))
      end
      view:hideChatSettings(); assert(view:setChatSounds(settings.chat.sounds))
    end
    eq(calls,0)
  end,debug.traceback)
  Geyser=original; assert(ok,err)
end)
test("chat sound caption width safely falls back when pixel getters are unavailable",function()
  local view=chatView(); local caption=view.chat_sound_rows.STAFF.caption
  view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
  caption.width="100%" -- Raw constraints must never be used for arithmetic.
  caption.get_width=function() return 14 end
  view:renderChatSounds(); eq(caption.message:find("STAFF",1,true),nil)
  for _,getter in ipairs({false,function() error("not ready") end,function() return nil end,function() return "10px" end,function() return 0 end,function() return -1 end,function() return 0/0 end,function() return math.huge end}) do
    caption.get_width=getter
    view:renderChatSounds(); assert(caption.message:find("STAFF",1,true))
  end
end)
test("hidden sound settings cache updates without painting until the dialog is shown",function()
  local original=Geyser; local geyser=fakeGeyser(); local newLabel=geyser.Label.new; local nativeCalls,echoes=0,0
  function geyser.Label:new(cons,parent)
    local item=newLabel(self,cons,parent)
    if cons.name:match("^DGHUD%.ChatSettings%.Sounds%.") then
      for _,name in ipairs({"echo","setStyleSheet","setToolTip","move","resize","show","hide","delete","get_width"}) do
        local method=item[name]
        item[name]=function(self,...)
          nativeCalls=nativeCalls+1; if name=="echo" then echoes=echoes+1 end
          return method(self,...)
        end
      end
    end
    return item
  end
  Geyser=geyser
  local ok,err=xpcall(function()
    local settings=require("settings").resolve(require("defaults"),{})
    local view=View.new(settings); eq(echoes,0)
    local before=nativeCalls
    assert(view:setChatSounds(settings.chat.sounds)); assert(view:renderChatSounds()); assert(view:renderChatSettings())
    eq(nativeCalls,before); eq(echoes,0)
    view:applyLayout(require("layout").compute(1200,800)); eq(echoes,0)
    local redrawEchoes=6+#view.chat_sound_order*6
    assert(view:showChatSettings()); eq(echoes,redrawEchoes)
    view:hideChatSettings(); before=nativeCalls
    local config=require("chat_sounds").defaults(); config.tabs.STAFF.enabled=false; config.tabs.STAFF.sound="room"; config.volume=30
    settings.chat.sounds=config -- Main updates its saved settings before notifying View.
    assert(view:setChatSounds(config)); assert(view:renderChatSounds()); assert(view:renderChatSettings())
    eq(nativeCalls,before); eq(echoes,redrawEchoes); eq(view.chat_sounds.tabs.STAFF.enabled,false)
    assert(view:showChatSettings()); eq(echoes,redrawEchoes*2)
    assert(view.chat_sound_rows.STAFF.enabled.message:find("OFF",1,true)); assert(view.chat_sound_rows.STAFF.choice.message:find("Room Chime",1,true))
    assert(view.chat_sound_volume.message:find("30%",1,true))
    view.root.hidden=true; before=nativeCalls
    assert(view:setChatSounds(config)); assert(view:renderChatSounds()); assert(view:renderChatSettings()); eq(nativeCalls,before)
    view.root.hidden=nil; view.root.auto_hidden=true
    assert(view:setChatSounds(config)); assert(view:renderChatSounds()); assert(view:renderChatSettings()); eq(nativeCalls,before)
    view.root.auto_hidden=nil
    view.root.hidden=nil; view:renderChatSounds(); eq(echoes,redrawEchoes*3)
  end,debug.traceback)
  Geyser=original; assert(ok,err)
end)
test("disposed and rootless sound views reject setters rendering layout and retired callbacks",function()
  for _,dispose in ipairs({true,false}) do
    local view=chatView(); local calls=0; local layout=require("layout").compute(1200,800)
    view:applyLayout(layout); view:showChatSettings()
    view:setOptionsActionCallback(function() calls=calls+1; return true end)
    local callbacks={view.chat_sound_rows.STAFF.enabled.click,view.chat_sound_rows.STAFF.previous.click,view.chat_sound_rows.STAFF.next.click,view.chat_sound_rows.STAFF.preview.click,view.chat_sound_volume_down.click,view.chat_sound_volume_up.click,view.option_action_buttons.chat_settings.click,view.chat_settings_close.click,view.chat_settings_visibility.click,view.chat_settings_clear_visible.click,view.chat_settings_clear_saved.click}
    local root=view.root; local rootDelete=root.delete
    function root:delete()
      eq(view.disposed,true); eq(view.root,nil); eq(view.options_action_callback,nil)
      for _,callback in ipairs(callbacks) do eq(callback(),nil) end
      return rootDelete(self)
    end
    if dispose then assert(view:delete()); assert(view:delete()) else view.root=nil end
    local config=view.chat_sounds; local nativeCalls=0
    for _,widget in ipairs(view:chatSettingsWidgets()) do
      for _,name in ipairs({"echo","setStyleSheet","setToolTip","move","resize","show","hide","delete","get_width"}) do
        widget[name]=function() nativeCalls=nativeCalls+1; error("retired native widget touched") end
      end
    end
    for _,invoke in ipairs({
      function() return view:setChatSounds({volume=20}) end,
      function() return view:renderChatSounds() end,
      function() return view:syncChatSoundRows() end,
      function() return view:createChatSoundControls() end,
      function() return view:showChatSettings() end,
      function() return view:hideChatSettings() end,
      function() return view:layoutChatSettings(layout) end,
      function() return view:layoutChatSounds(600,0,12) end,
      function() return view:renderChatSettings() end,
      function() return view:cycleChatSound("STAFF",1) end,
      function() return view:changeChatSound("chat_sound_preview","STAFF","staff") end,
    }) do local accepted,why=invoke(); eq(accepted,nil); assert(why:find("unavailable",1,true)) end
    for _,callback in ipairs(callbacks) do eq(callback(),nil) end
    eq(view.chat_sounds,config); eq(nativeCalls,0); eq(calls,0)
    eq(View.validateReusable(view,view.settings),nil)
  end
end)
test("showing the HUD repaints chat settings changed while its root was hidden",function()
  local original=Geyser; local geyser=fakeGeyser(); local newContainer=geyser.Container.new
  function geyser.Container:new(cons,parent)
    local item=newContainer(self,cons,parent)
    if cons.name=="DGHUD.Root" then
      function item:show(automatic)
        if automatic then self.auto_hidden=false else self.hidden=false end
        self.visible=not (self.hidden or self.auto_hidden)
      end
    end
    return item
  end
  Geyser=geyser
  local ok,err=xpcall(function()
    for _,automatic in ipairs({false,true}) do
      local settings=require("settings").resolve(require("defaults"),{})
      local view=View.new(settings); view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
      assert(view.chat_sound_rows.STAFF.enabled.message:find("ON",1,true))
      if automatic then view.root.auto_hidden=true else view.root.hidden=true end
      local config=require("chat_sounds").defaults(); config.tabs.STAFF.enabled=false
      settings.chat.sounds=config; assert(view:setChatSounds(config)); eq(view.chat_settings_dirty,true)
      assert(view.chat_sound_rows.STAFF.enabled.message:find("ON",1,true))
      view.root:show(automatic)
      assert(view.chat_sound_rows.STAFF.enabled.message:find("OFF",1,true)); eq(view.chat_settings_dirty,false)
      local root=view.root; view:delete(); eq(root:show(),nil)
    end
  end,debug.traceback)
  Geyser=original; assert(ok,err)
end)
test("failed native view deletion keeps a cleanup handle without reviving callbacks",function()
  local view=chatView(); local root=view.root; local nativeDelete=root.delete; local calls=0
  local callback=view.chat_sound_rows.STAFF.enabled.click
  function root:delete()
    calls=calls+1; eq(view.disposed,true); eq(view.root,nil); eq(callback(),nil)
    local again,why=view:delete(); eq(again,nil); assert(why:find("already running",1,true))
    if calls==1 then error("native cleanup interrupted") end
    return nativeDelete(self)
  end
  local ok,why=pcall(view.delete,view); eq(ok,false); assert(why:find("native cleanup interrupted",1,true))
  eq(view._pending_delete_root,root); eq(View.validateReusable(view,view.settings),nil)
  assert(view:delete()); eq(calls,2); eq(view._pending_delete_root,nil)
  assert(view:delete()); eq(calls,2)
end)
test("a save callback that disposes the view cannot resume painting retired controls",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
  local before=view.chat_sounds; local calls=0
  view:setOptionsActionCallback(function()
    calls=calls+1; view:delete()
    for _,widget in ipairs(view:chatSettingsWidgets()) do
      widget.echo=function() error("post-save echo after disposal") end
      widget.setStyleSheet=function() error("post-save style after disposal") end
    end
    return false
  end)
  local saved,err=view.chat_sound_rows.STAFF.enabled.click()
  eq(saved,nil); assert(err:find("unavailable",1,true)); eq(calls,1); eq(view.chat_sounds,before)
end)
test("removed custom sound rows retire callbacks before native deletion and recreation",function()
  local view=chatView(); view:renderChat({},{"QUEST"},"ALL")
  local old=view.chat_sound_rows.QUEST; local calls=0
  view:setOptionsActionCallback(function() calls=calls+1; return true end)
  local remove=old.caption.delete
  function old.caption:delete()
    eq(view.chat_sound_rows.QUEST,nil)
    eq(old.enabled.click(),nil); eq(old.previous.click(),nil); eq(old.next.click(),nil); eq(old.preview.click(),nil)
    return remove(self)
  end
  view:renderChat({},{},"ALL"); view:renderChat({},{"QUEST"},"ALL")
  eq(view.chat_sound_rows.QUEST==old,false)
  eq(old.enabled.click(),nil); eq(old.preview.click(),nil); eq(calls,0)
  eq(view.chat_sound_rows.QUEST.enabled.click(),true); eq(calls,1)
end)
test("chat sound show hide resize redraw and reuse never trigger playback",function()
  local Sounds=require("chat_sounds"); local config=Sounds.defaults(); config.tabs.ROOM.enabled=true
  local view=chatView(nil,nil,nil,nil,config); local calls=0; local oldPlay=rawget(_G,"playSoundFile")
  _G.playSoundFile=function() error("view must not play audio directly") end
  local ok,err=pcall(function()
    local function callback() calls=calls+1; return true end
    view:setOptionsActionCallback(callback)
    for _,size in ipairs({{320,260},{1920,1080}}) do
      view:applyLayout(require("layout").compute(size[1],size[2])); view:showChatSettings(); view:renderChatSettings(); view:hideChatSettings()
      for _,widget in ipairs(view:chatSettingsWidgets()) do eq(widget.visible,false) end
      view:renderChat({{category="STAFF",line="History replay"}},{"STAFF"},"ALL"); view:setChatSounds(config)
    end
    eq(calls,0); view:showChatSettings(); eq(view.chat_sound_rows.ROOM.preview.click(),true); eq(calls,1)
    assert(view:prepareForReuse(view.settings)); eq(view.chat_settings_visible,false); eq(calls,1)
    view:setOptionsActionCallback(callback); view:showChatSettings(); view:renderChat({{category="ROOM",line="Same saved entry"}},{"ROOM"},"ROOM")
    eq(calls,1); eq(view.chat_sounds.tabs.ROOM.enabled,true)
    local cold=chatView(nil,nil,nil,nil,config); cold:setOptionsActionCallback(callback); cold:showChatSettings(); cold:hideChatSettings(); eq(calls,1)
  end)
  _G.playSoundFile=oldPlay; assert(ok,err)
end)
test("reusable view validation requires intact sound controls",function()
  local view=chatView(); eq(View.validateReusable(view,view.settings),true)
  view.chat_sound_rows.STAFF.preview=nil
  local ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("sound control",1,true))
  view=chatView(); view.chat_sound_caption=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("chat_sound_caption",1,true))
end)
test("keybinding settings are editable responsive and save the full keypad",function()
  local view=chatView(); local saved; view:setOptionsActionCallback(function(action) if action=="keybindings_settings" then return {enabled=false,commands={["8"]="north",Plus="up"}} end end); view:setKeybindingSettingsCallback(function(values) saved=values; return true,nil,values,{active=0,conflicts={}} end); view:applyLayout(require("layout").compute(420,360)); view.color_toggle.click(); assert(view.option_action_buttons.keybindings_settings.click()); eq(view.keybindings_visible,true); eq(view.keybinding_fields["8"].input.text,"north"); view.keybindings_enable.click(); view.keybinding_fields["0"].input:print("look"); assert(view.keybindings_save.click()); eq(saved.enabled,true); eq(saved.commands["0"],"look"); eq(view.keybindings_visible,false)
end)

test("color options menu closes by button outside click and resize remains bounded",function()
  local view=chatView()
  for _,size in ipairs({{220,120},{420,500},{760,700},{800,650},{1200,800},{1920,1080}}) do
    local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout); view.color_toggle.click(); view.option_action_buttons.color_settings.click()
    eq(view.color_menu.x>=0,true); eq(view.color_menu.x+view.color_menu.width<=size[1],true)
    eq(view.color_menu.x,0)
    eq(view.color_menu.y,view.options_anchor.y+view.options_anchor.height+4)
    eq(view.color_menu.y+view.color_menu.height<=size[2],true)
    eq(view.color_settings_panel.x>=0,true); eq(view.color_settings_panel.x+view.color_settings_panel.width<=size[1],true)
    for _,key in ipairs(view.color_option_order) do local button=view.color_option_buttons[key]; eq(button.parent,view.color_settings_content); eq(button.x>=0,true); eq(button.x+button.width<=view.color_settings_content.width,true); eq(button.y>=0,true); eq(button.height>=25,true) end
    view.color_settings_overlay.click(); eq(view.color_settings_visible,false); eq(view.color_settings_panel.visible,false)
    view.color_toggle.click(); view.color_toggle.click(); eq(view.color_menu_visible,false)
  end
end)

test("open options menu remains flush left through responsive resizing",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click()
  for _,size in ipairs({{1920,1080},{800,650},{420,500},{220,120},{760,700}}) do
    local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout)
    eq(view.color_menu_visible,true); eq(view.color_menu.x,0)
    eq(view.color_menu.x>=0,true); eq(view.color_menu.y+view.color_menu.height<=size[2],true)
    local bottom=0
    local headings={"CHARACTER","SKILLS &amp; LISTS","DISPLAY &amp; CHAT","MAPS &amp; CONTROLS","HELP &amp; UPDATES"}
    eq(#view.option_groups,#headings)
    for i,group in ipairs(view.option_groups) do
      local heading=group.heading
      eq(heading.parent,view.options_scroll); eq(heading.visible,true)
      assert(heading.message:find(headings[i],1,true))
      eq(heading.y,bottom); bottom=bottom+heading.height
      for _,key in ipairs(group) do
        local button=view.option_action_buttons[key]
        eq(button.parent,view.options_scroll); eq(button.visible,true)
        eq(button.x>=0,true); eq(button.x+button.width<=view.options_scroll.width,true)
        eq(button.y,bottom); eq(button.height>=30,true); bottom=button.y+button.height
      end
    end
    eq(view.options_scroll.content_height,bottom)
    if size[2]<=120 then eq(view.options_scroll.content_height>view.options_scroll.height,true) end
  end
end)

test("options menu exposes every autoroller command and settings action",function()
  local view=chatView(); local calls={}; view:setOptionsActionCallback(function(action) calls[#calls+1]=action; if action=="roller_settings" then return {target_total=53,hard_stop=62,reroll_delay=.1,reroll_command="n",min_stats={STR=5}} end; return true end)
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click()
  for _,key in ipairs(view.option_action_order) do eq(view.option_action_buttons[key].visible,true) end
  view.option_action_buttons.roller_settings.click(); eq(view.roller_settings_visible,true); eq(view.roller_fields.target_total.input.text,"53")
  for _,key in ipairs(view.roller_action_order) do eq(view.roller_action_buttons[key].visible,true) end
  view.roller_action_buttons.roller_start.click(); eq(calls[#calls],"roller_start")
  view.roller_action_buttons.roller_status.click(); eq(calls[#calls],"roller_status")
  view.roller_action_buttons.roller_show.click(); eq(calls[#calls],"roller_show")
end)

test("feedback option opens an in-game anonymous submission form",function()
  local view=chatView(); local sent,finish
  view:setFeedbackCallback(function(payload,done) sent=payload; finish=done; return true end)
  view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); view.option_action_buttons.support.click(); eq(view.support_visible,true); view.support_feedback.click()
  eq(view.feedback_visible,true); eq(view.feedback_panel.visible,true); eq(view.feedback_explanation.message:find("no GitHub account",1,true)~=nil,true)
  view.feedback_kind.click(); eq(view.feedback_draft.kind,"request")
  view.feedback_summary:print("Add a better clock"); view.feedback_details:print("Please show the next sunrise and sunset beside game time.")
  assert(view.feedback_send.click()); eq(sent.kind,"request"); eq(sent.summary,"Add a better clock"); eq(sent.details,"Please show the next sunrise and sunset beside game time."); eq(view.feedback_sending,true)
  finish({report_id="DG-1234"}); eq(view.feedback_sending,false); eq(view.feedback_status.message:find("DG%-1234")~=nil,true)
end)

test("feedback form contains callback failures and remains editable",function()
  local view=chatView(); view:setFeedbackCallback(function() error("network exploded") end); view:applyLayout(require("layout").compute(760,700)); view:showFeedback(); view.feedback_summary:print("Mapper suggestion"); view.feedback_details:print("Please make the room labels easier to move.")
  local ok,err=view:sendFeedback(); eq(ok,nil); eq(err:find("network exploded",1,true)~=nil,true); eq(view.feedback_sending,false); eq(view.feedback_visible,true)
end)
test("options command center opens the complete help guide",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view.color_toggle.click(); assert(view.option_action_buttons.command_help.click()); eq(view.help_visible,true); eq(view.color_menu_visible,false)
end)
test("map settings opens a responsive map library presentation",function()
  local view=chatView(); view:setMapSettingsActionCallback(function(action) if action=="map_library" then return view:showMapLibrary() end end); view:applyLayout(require("layout").compute(1200,800)); view:showMapSettings({transition_submaps={}})
  eq(view.option_action_buttons.map_library,nil); eq(view.map_settings_library.visible,true); assert(view.map_settings_library.click()); eq(view.map_library_visible,true); eq(view.map_settings_visible,false)
  for _,size in ipairs({{320,260},{760,700},{1200,800},{1920,1080}}) do
    local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout)
    eq(view.map_library_panel.x>=0,true); eq(view.map_library_panel.y>=0,true); eq(view.map_library_panel.x+view.map_library_panel.width<=size[1],true); eq(view.map_library_panel.y+view.map_library_panel.height<=size[2],true)
    for _,key in ipairs(view.map_collection_action_order) do local button=view.map_collection_actions[key]; eq(button.visible,true); eq(button.x>=0,true); eq(button.x+button.width<=view.map_library_panel.width,true); eq(button.y+button.height<=view.map_library_panel.height,true) end
    for _,key in ipairs({"keep","replace","skip","confirm","cancel"}) do eq(view.map_library_actions[key].visible,false) end
  end
  view.map_library_close.click(); eq(view.map_library_visible,false); eq(view.map_library_panel.visible,false)
end)
test("map library presents local collections with nontechnical editable actions",function()
  local view=chatView(); local calls={}; view:setMapCollectionActionCallback(function(action,item) calls[#calls+1]={action,item.id}; return true end)
  view:applyLayout(require("layout").compute(760,700)); view:showMapLibrary(); view:setMapCollections({
    {id="mine",name="Treehaven — My Copy",creator="Gia",area_count=8,room_count=412,active=true,editable=true},
    {id="spur",name="Spurian Academy",creator="Retro",areas={"Town","Temple"},room_count=90,update_available=true},
  })
  eq(view.map_library_mode,"collections"); eq(#view.map_collection_rows,2); assert(view.map_collection_rows[1].click()); eq(view:selectedMapCollection().id,"mine")
  for _,key in ipairs({"use_collection","share_collection","rename_collection","duplicate_edit","backup_collection","delete_collection"}) do assert(view.map_collection_actions[key].click()); eq(calls[#calls][1],key); eq(calls[#calls][2],"mine") end
  eq(view.map_collection_actions.share_collection.option_text,"SHARE SELECTED MAP")
  eq(view.map_collection_rows[1].message:find("ACTIVE",1,true)~=nil,true); eq(view.map_collection_rows[2].message:find("UPDATE AVAILABLE",1,true)~=nil,true)
end)
test("map collection replacement requires a large second-click warning",function()
  local view=chatView(); local replaced=0; view:setMapCollectionActionCallback(function(action) if action=="replace_collection" then replaced=replaced+1 end; return true end)
  view:applyLayout(require("layout").compute(760,700)); view:showMapLibrary(); view:setMapCollections({{id="mine",name="My Map",room_count=10}}); assert(view.map_collection_rows[1].click())
  local ok,err=view.map_collection_actions.replace_collection.click(); eq(ok,nil); eq(err,"replace confirmation required"); eq(replaced,0); eq(view.map_collection_replace_pending,true); eq(view.map_collection_actions.replace_collection.message:find("WARNING: CLICK AGAIN",1,true)~=nil,true)
  assert(view.map_collection_actions.replace_collection.click()); eq(replaced,1); eq(view.map_collection_replace_pending,false)
end)
test("shared library exposes download update and upload-my-version actions",function()
  local view=chatView(); local calls={}; view:setMapLibraryActionCallback(function(action,entry) calls[#calls+1]={action,entry and entry.slug}; return true end); view:applyLayout(require("layout").compute(760,700)); view:showMapLibrary(); assert(view:setMapLibraryMode("library")); view:setMapLibraryCatalog({{name="Spur",author="Gia",publisher="gia",slug="spur",room_count=42,version="1.0.0",areas={"Spur"}}}); assert(view.map_library_rows[1].click())
  for _,key in ipairs(view.map_library_download_action_order) do eq(view.map_library_download_actions[key].visible,true); if key=="replace_current" then eq(view.map_library_download_actions[key].click(),nil); assert(view.map_library_download_actions[key].click()) else assert(view.map_library_download_actions[key].click()) end; eq(calls[#calls][1],key); eq(calls[#calls][2],"spur") end
  eq(view.map_collection_list.visible,false); eq(view.map_library_list.visible,true); eq(view:setMapLibraryMode("unknown"),nil)
  eq(view.map_library_download_actions.merge_current.option_text,"ADD TO CURRENT MAP")
end)
test("collection and shared-library controls stay bounded on compact windows",function()
  local view=chatView(); view:showMapLibrary(); view:setMapCollections({{id="one",name="One",room_count=1}})
  for _,size in ipairs({{320,260},{420,500},{760,700},{1920,1080}}) do local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout); for _,button in pairs(view.map_library_modes) do eq(button.x>=0,true); eq(button.x+button.width<=view.map_library_panel.width,true) end; for _,button in pairs(view.map_collection_actions) do eq(button.x>=0,true); eq(button.x+button.width<=view.map_library_panel.width,true); eq(button.y+button.height<=view.map_library_panel.height,true) end end
end)
test("Reset to World Map is available with mapping off and hides outside the Map tab",function()
  local settings=chatView().settings
  settings.world_map=true
  local previous=Geyser
  Geyser=fakeGeyser()
  local ok,err=pcall(function()
    local view=View.new(settings)
    local action
    view:setMapSettingsActionCallback(function(key) action=key end)
    for _,width in ipairs({320,1360}) do
      view:applyLayout(require("layout").compute(width,640))
      assert(view:showMapSettings({enabled=false},"Map"))
      local reset=view.map_settings_reset
      assert(reset.visible and reset.message:find("RESET TO WORLD MAP",1,true))
      reset.click();eq(action,"world_reset")
      view.map_ui.tabs.Tools.click();eq(reset.visible,false)
      view:hideMapSettings();eq(reset.visible,false)
    end
  end)
  Geyser=previous
  assert(ok,err)
end)

test("options keeps map settings reachable when mapper controls are hidden",function()
  local view=chatView(); view:setOptionsActionCallback(function(action) if action=="map_settings" then return {enabled=false,transition_submaps={}} end end); view:applyLayout(require("layout").compute(320,260)); view.color_toggle.click(); assert(view.option_action_buttons.map_settings.click()); eq(view.map_settings_visible,true)
end)
test("map settings contains callback exceptions and keeps the dialog open",function()
  local view=chatView(); view:setMapSettingsCallback(function() error("disk failed") end); view:applyLayout(require("layout").compute(800,650)); view:showMapSettings({transition_submaps={}}); local ok,err=view:saveMapSettings(); eq(ok,nil); eq(err:find("disk failed",1,true)~=nil,true); eq(view.map_settings_visible,true)
end)
test("map library actions are explicit presentation callbacks",function()
  local view=chatView(); local selected; view:setMapLibraryActionCallback(function(action) selected=action; return true end); view:applyLayout(require("layout").compute(1000,700)); view:showMapLibrary()
  for _,key in ipairs(view.map_library_action_order) do selected=nil; assert(view.map_library_actions[key].click()); eq(selected,key) end
end)
test("map library displays and selects downloaded catalog entries internally",function()
  local view=chatView(); view:applyLayout(require("layout").compute(760,700)); view:showMapLibrary(); view:setMapLibraryCatalog({{name="Spur",author="Gia",publisher="gia",slug="spur",room_count=42,version="1.0.0",areas={"Spur"}}}); eq(#view.map_library_rows,1); assert(view.map_library_rows[1].click()); eq(view:selectedMapLibraryEntry().slug,"spur"); eq(view.map_library_status:find("42 rooms",1,true)~=nil,true)
end)
test("map library searches friendly metadata and filters map scopes",function()
  local view=chatView(); view:applyLayout(require("layout").compute(900,700)); view:showMapLibrary()
  view:setMapLibraryCatalog({
    {name="Complete Spur",author="Gia",publisher="gia",slug="spur",scope="full_map",room_count=42,version="1.0.0",areas={"Spur"}},
    {name="Temple District",author="Retro",publisher="retro",slug="temple",scope="area",room_count=12,version="1.0.0",areas={"Spur"}},
    {name="Hidden Cellar",author="Gia",publisher="gia",slug="cellar",scope="subarea",room_count=4,version="1.0.0",areas={"Spur"},subareas={"Cellar"}},
    {name="Legacy Map",author="Old Mapper",publisher="old",slug="legacy",room_count=8,version="1.0.0",areas={"Treehaven"}},
  })
  eq(#view.map_library_rows,4); assert(view:setMapLibraryFilter("area")); eq(#view.map_library_rows,1); eq(view.map_library_visible_catalog[1].slug,"temple")
  assert(view:setMapLibraryFilter("all")); assert(view:setMapLibrarySearch("gia")); eq(#view.map_library_rows,2)
  assert(view:setMapLibrarySearch("cellar")); eq(#view.map_library_rows,1); eq(view.map_library_visible_catalog[1].slug,"cellar")
  assert(view:setMapLibrarySearch("")); assert(view:setMapLibraryFilter("full_map")); eq(#view.map_library_rows,2); eq(view.map_library_visible_catalog[2].slug,"legacy")
  eq(view:setMapLibraryFilter("unknown"),nil)
end)
test("map library search field applies on enter and remains inside the panel",function()
  local view=chatView(); local layout=require("layout").compute(760,700); view:applyLayout(layout); view:showMapLibrary(); view:setMapLibraryMode("library"); view:setMapLibraryCatalog({{name="Spur",author="Gia",publisher="gia",slug="spur",room_count=42,version="1.0.0",areas={"Spur"}}})
  assert(view.map_library_search.action("Gia")); eq(view.map_library_query,"Gia"); eq(#view.map_library_rows,1)
  eq(view.map_library_search.visible,true); eq(view.map_library_search.x>=0,true); eq(view.map_library_search.x+view.map_library_search.width<=view.map_library_panel.width,true)
  for _,key in ipairs(view.map_library_filter_order) do eq(view.map_library_filters[key].visible,true) end
end)
test("map library shows conflict choices only during installation review",function()
  local view=chatView(); view:applyLayout(require("layout").compute(760,700)); view:showMapLibrary(); view:setMapLibraryImportPending(true)
  for _,key in ipairs({"keep","replace","skip","confirm","cancel","report"}) do eq(view.map_library_actions[key].visible,true) end
  for _,key in ipairs({"browse","install","publish_all","publish_area","publish_subarea","export_all","export_area","export_subarea"}) do eq(view.map_library_actions[key].visible,false) end
  view:setMapLibraryImportPending(false); view:setMapLibraryMode("library"); eq(view.map_library_actions.browse.visible,true); eq(view.map_library_actions.keep.visible,false)
end)
test("combined-map review names current and downloaded map collision priority",function()
  local view=chatView(); view:applyLayout(require("layout").compute(760,700)); view:showMapLibrary(); view:setMapLibraryImportPending(true,true)
  eq(view.map_library_actions.keep.message:find("CURRENT MAP WINS",1,true)~=nil,true)
  eq(view.map_library_actions.replace.message:find("DOWNLOADED MAP WINS",1,true)~=nil,true)
  eq(view.map_library_actions.skip.message:find("SKIP COLLISIONS",1,true)~=nil,true)
  eq(view.map_library_actions.confirm.message:find("CREATE COMBINED MAP",1,true)~=nil,true)
end)
test("help and map library expose copyable plain-text instructions",function()
  local view=chatView(); local copied={}; view:setCopyTextCallback(function(value) copied[#copied+1]=value; return true end); view:applyLayout(require("layout").compute(1000,700))
  view:showHelp(); assert(view.help_copy.click()); eq(copied[#copied]:find("dghud update",1,true)~=nil,true); eq(copied[#copied]:find("<span",1,true),nil)
  view:showMapLibrary(); assert(view.map_library_copy_button.click()); eq(copied[#copied]:find("No GitHub account is needed",1,true)~=nil,true)
end)
test("map import conflict review defaults safely and accepts only known choices",function()
  local rows=View.mapImportConflictModel({{area="Spur",local_rooms=12,imported_rooms=15},{area="Temple",local_rooms=4,imported_rooms=7}}, {[1]="keep_mine",[2]="use_imported"})
  eq(rows[1].choice,"keep_mine"); eq(rows[2].choice,"use_imported"); eq(rows[1].area,"Spur")
  local safe=View.mapImportConflictModel({{area="Unknown",local_rooms="bad"}}, {[1]="delete_everything"}); eq(safe[1].choice,"skip_area"); eq(safe[1].local_rooms,0)
end)
test("zoom-aware POI tags truncate suppress overlap and retain full tooltips",function()
  local points={{x=1,y=1,text="Ancient Temple",priority=1},{x=1.1,y=1.1,text="Shop",priority=9},{x=9,y=3,text="North Gate",priority=2}}
  local tags=View.poiTags(points,.5,10); eq(#tags,2); eq(tags[1].text,"Shop"); eq(tags[1].tooltip,"Shop"); eq(tags[2].text,"Nort…"); eq(tags[2].tooltip,"North Gate")
  local zoomed=View.poiTags({{x=2,y=2,text="Ancient Temple"}},2,10); eq(zoomed[1].text,"Ancient T…"); eq(zoomed[1].tooltip,"Ancient Temple")
end)

local function rollerSessionFixture()
  local summary={active=true,rolls=12,stat_rolls=12,pool_rolls=0,best_total=66,average=60,maximum=99,phase="Waiting for next roll",stats={},pool={},unmet={}}
  for _,name in ipairs({"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}) do
    summary.stats[#summary.stats+1]={name=name,value=6,label="Good",roll=12,target=7,target_label="Great"}
  end
  return summary
end
local function rollerSessionHtml(view) return view.roller_session_best.message or "" end

test("autoroller session snapshots are defensive and never open the modal",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280))
  local summary=rollerSessionFixture(); summary.pool={{slot=1,value=7,label="Great",roll=5}}; summary.unmet={summary.stats[1]}
  assert(view:setRollerSession(summary))
  summary.rolls=999; summary.stats[1].label="changed"; summary.pool[1].label="changed"; summary.unmet[1].target=1
  eq(view.roller_session.rolls,12); eq(view.roller_session.stats[1].label,"Good"); eq(view.roller_session.pool[1].label,"Great"); eq(view.roller_session.unmet[1].target,7)
  eq(view.roller_settings_visible,false); eq(view.roller_overlay.visible,false); eq(view.roller_session_best.visible,false)
  view:showRollerSettings({use_min_stats=true,min_stats={STR=7}})
  assert(rollerSessionHtml(view):find("Confirmed rolls: 12",1,true)); assert(rollerSessionHtml(view):find("Best total: 66/99",1,true))
  eq(view.roller_session_best.parent,view.roller_content); eq(view.roller_action_buttons.roller_start.y,0)
  eq(view.roller_session_best.y>view.roller_action_buttons.roller_start.height,true)
end)

test("autoroller session defaults to eleven empty current stat rows",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showRollerSettings({})
  local html=rollerSessionHtml(view)
  assert(html:find("Best total: —/99",1,true)); assert(html:find("Observed highs are not confirmed race/class limits; targets never auto lowered.",1,true))
  for _,name in ipairs({"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}) do
    assert(html:find("<td>"..name.."</td><td>—</td><td>—</td><td>—</td>",1,true))
  end
  local _,rows=html:gsub("<tr>",""); eq(rows,12)
  assert(view:setRollerSession({stats={}})); eq(rollerSessionHtml(view),html)
  view:setRollerSession(rollerSessionFixture()); assert(view:setRollerSession(nil)); eq(rollerSessionHtml(view),html)
  eq(view.roller_draft.min_stats.STR,nil)
end)

test("autoroller shows supplied ranks and orange unmet targets without claiming a cap",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showRollerSettings({})
  local summary=rollerSessionFixture(); summary.stats[2].target=6; summary.stats[2].target_label="Good"; summary.stats[3].target=nil
  summary.stats[4].value=nil; summary.stats[4].label=nil; summary.stats[4].roll=nil
  view:setRollerSession(summary); local html=rollerSessionHtml(view)
  assert(html:find("<td>STR</td><td><span style='color:#ffb347'><b>Great (7)</b></span></td><td>Good (6)</td><td>12</td>",1,true))
  assert(html:find("<td>INT</td><td>Good (6)</td><td>Good (6)</td>",1,true))
  assert(html:find("<td>WIS</td><td>—</td><td>Good (6)</td>",1,true))
  assert(html:find("<td>DEX</td><td><span style='color:#ffb347'><b>Great (7)</b></span></td><td>—</td><td>—</td>",1,true))
  eq(html:find("capped",1,true),nil); eq(summary.stats[1].target,7)
  for _,row in ipairs(summary.stats) do row.target=nil end
  view:setRollerSession(summary); eq(rollerSessionHtml(view):find("color:#ffb347",1,true),nil)
end)

test("autoroller uses captured legacy names instead of assigning current names",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showRollerSettings({})
  local summary=rollerSessionFixture(); summary.stats[9].name="VOI"; summary.stats[11].name="APP"
  summary.stats[12]={name="MP",value=7,label="Great",roll=4}
  view:setRollerSession(summary); local html=rollerSessionHtml(view)
  for _,name in ipairs({"VOI","APP","MP"}) do assert(html:find("<td>"..name.."</td>",1,true)) end
  eq(html:find("<td>PRE</td>",1,true),nil); eq(html:find("<td>LUK</td>",1,true),nil)
end)

test("autoroller pool highs stay explicitly unassigned until named stats are captured",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showRollerSettings({})
  local summary=rollerSessionFixture(); summary.stat_rolls=0; summary.pool_rolls=5; summary.rolls=5
  for _,row in ipairs(summary.stats) do row.value=nil; row.label=nil; row.roll=nil end
  summary.pool={{slot=1,value=7,label="Great",roll=5},{slot=2,value=6,label="Good",roll=2}}
  view:setRollerSession(summary); local html=rollerSessionHtml(view)
  assert(html:find("Pool values are unassigned; per-stat limits cannot be inferred.",1,true))
  assert(html:find("<td>1</td><td>Great (7)</td><td>5</td>",1,true))
  assert(html:find("<td>2</td><td>Good (6)</td><td>2</td>",1,true))
  eq(html:find("<td>STR</td>",1,true),nil); eq(html:find("<b>Target</b>",1,true),nil)
  summary.stat_rolls=1; summary.stats[1].value=5; summary.stats[1].label="Fair"; summary.stats[1].roll=6
  view:setRollerSession(summary); html=rollerSessionHtml(view)
  assert(html:find("<td>STR</td>",1,true)); assert(html:find("RANKED POOL-SLOT HIGHS",1,true))
end)

test("autoroller escapes every supplied label name phase and late warning",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showRollerSettings({})
  local summary=rollerSessionFixture(); summary.stat_rolls=100; summary.phase="<phase&>"; summary.stats[1].name="<STR&>"
  summary.stats[1].label="<Good&>"; summary.stats[1].target_label="<Great&>"; summary.pool={{slot=1,value=7,label="<Pool&>",roll=5}}
  summary.warning="After 100 complete stat rolls, <minimum&> unseen. Observed highs are not confirmed limits."
  view:setRollerSession(summary); local html=rollerSessionHtml(view)
  for _,label in ipairs({"phase","STR","Good","Great","Pool","minimum"}) do
    assert(html:find("&lt;"..label.."&amp;&gt;",1,true)); eq(html:find("<"..label,1,true),nil)
  end
end)

test("autoroller conditional warning appears after 100 stat rolls without shifting controls",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); view:showRollerSettings({})
  local summary=rollerSessionFixture(); summary.stat_rolls=99; summary.rolls=199; summary.pool_rolls=100
  summary.warning="After 100 complete stat rolls, some configured minimums have not been seen. Observed highs are not confirmed limits."
  view:setRollerSession(summary); eq(rollerSessionHtml(view):find("After 100",1,true),nil)
  local y,height=view.roller_fields.STR.input.y,view.roller_content.content_height
  summary.stat_rolls=100; view:setRollerSession(summary)
  assert(rollerSessionHtml(view):find("After 100",1,true)); eq(view.roller_fields.STR.input.y,y); eq(view.roller_content.content_height,height)
  summary.warning=nil; view:setRollerSession(summary); eq(rollerSessionHtml(view):find("After 100",1,true),nil)
end)

test("autoroller live refresh stop and reset preserve all inputs draft error and scroll",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280))
  view:showRollerSettings({use_min_stats=true,arrange_mode="minimums",min_stats={STR=7}})
  local draft=view.roller_draft; view.roller_error="unsaved validation error"; local inputs={}
  for key,field in pairs(view.roller_fields) do
    local text="unsaved "..key; field.input:print(text); inputs[key]={widget=field.input,text=text,x=field.input.x,y=field.input.y}
    field.input.print=function() error("live session update repopulated a settings field") end
    field.input.move=function() error("routine session update moved a settings field") end
  end
  view.roller_content.currentScroll=800
  view.roller_content.move=function() error("session refresh moved the scrollbox") end
  view.roller_content.resize=function() error("session refresh resized the scrollbox") end
  view.roller_content.scrollTo=function() error("session refresh reset the scroll") end
  for _,summary in ipairs({rollerSessionFixture(),{active=false,rolls=12,stat_rolls=12,stats=rollerSessionFixture().stats},{rolls=0,stats={}},{}}) do
    assert(view:setRollerSession(summary)); eq(view.roller_draft,draft); eq(view.roller_error,"unsaved validation error")
    eq(view.roller_settings_visible,true); eq(view.roller_content.currentScroll,800); eq(draft.min_stats.STR,7); eq(draft.arrange_mode,"minimums")
    for key,input in pairs(inputs) do eq(view.roller_fields[key].input,input.widget); eq(input.widget.text,input.text); eq(input.widget.x,input.x); eq(input.widget.y,input.y) end
  end
end)

test("autoroller section growth preserves scroll and never shrinks the open scroll extent",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); view:showRollerSettings({min_stats={STR=7}})
  local draft=view.roller_draft; local y,height=view.roller_fields.STR.input.y,view.roller_content.content_height
  view.roller_content.currentScroll=500; view.roller_fields.STR.input:print("unsaved 7")
  local summary=rollerSessionFixture()
  for slot=1,11 do summary.pool[slot]={slot=slot,value=6,label="Good",roll=slot} end
  view:setRollerSession(summary)
  eq(view.roller_content.currentScroll,500); eq(view.roller_draft,draft); eq(view.roller_fields.STR.input.text,"unsaved 7")
  local delta=view.roller_content.content_height-height
  eq(delta>0,true); eq(view.roller_fields.STR.input.y,y+delta)
  height=view.roller_content.content_height; y=view.roller_fields.STR.input.y
  view:setRollerSession(nil); eq(view.roller_content.content_height,height); eq(view.roller_fields.STR.input.y,y); eq(view.roller_content.currentScroll,500)
end)

test("autoroller session layout fits narrow modals and keeps the section before settings",function()
  local view=chatView(); local summary=rollerSessionFixture()
  for slot=1,11 do summary.pool[slot]={slot=slot,value=7,label="Great",roll=slot} end
  view:setRollerSession(summary); view:showRollerSettings({})
  for _,size in ipairs({{420,280},{420,500},{760,700},{1200,800},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local section=view.roller_session_best; eq(section.visible,true); eq(section.parent,view.roller_content)
    for _,key in ipairs({"roller_start","roller_stop","roller_stats"}) do
      local action=view.roller_action_buttons[key]; eq(action.y,0); eq(action.visible,true)
      eq(action.y+action.height<section.y,true); eq(action.x+action.width<=view.roller_content.width,true)
    end
    eq(section.x+section.width<=view.roller_content.width,true)
    eq(view.roller_arrange_caption.y>section.y+section.height,true)
    eq(view.roller_fields.target_total.caption.y>section.height,true)
    eq(view.roller_content.content_height>section.height,true); eq(view.roller_content.height>0,true)
    if size[1]==420 then eq(rollerSessionHtml(view):find("Seen on roll",1,true),nil) else assert(rollerSessionHtml(view):find("Seen on roll",1,true)) end
    eq(view.roller_save.y+view.roller_save.height<=view.roller_panel.height,true)
  end
end)

test("autoroller SESSION BEST button keeps the existing stats action and draft",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); view:showRollerSettings({})
  local draft=view.roller_draft; view.roller_fields.STR.input:print("7")
  view:setOptionsActionCallback(function(action) eq(action,"roller_stats"); view:setRollerSession(rollerSessionFixture()); return true end)
  local button=view.roller_action_buttons.roller_stats
  eq(button.option_text,"SESSION BEST"); assert(button.message:find("SESSION BEST",1,true)); assert(button.click())
  eq(view.roller_settings_visible,true); eq(view.roller_draft,draft); eq(view.roller_fields.STR.input.text,"7")
end)

test("autoroller session widget participates in reuse visibility and retirement",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); view:showRollerSettings({})
  view:setRollerSession(rollerSessionFixture()); local label=view.roller_session_best
  view:hideRollerSettings(); eq(label.visible,false); view:setRollerSession({rolls=4}); eq(label.visible,false)
  view:showRollerSettings({}); assert(rollerSessionHtml(view):find("Confirmed rolls: 4",1,true))
  assert(View.validateReusable(view,view.settings)); assert(view:prepareForReuse(view.settings))
  eq(view.roller_session,nil); eq(label.visible,false); eq(view.roller_session_best,label)
  view:showRollerSettings({}); assert(rollerSessionHtml(view):find("Confirmed rolls: 0",1,true))
  view:delete(); local message=label.message; local ok=view:setRollerSession(rollerSessionFixture())
  eq(ok,nil); eq(view.roller_session,nil); eq(label.message,message); eq(view:renderRollerSession(),false)
  view=chatView(); view.roller_session_best=nil
  local valid,err=View.validateReusable(view,view.settings); eq(valid,nil); assert(err:find("roller_session_best",1,true))
end)

test("autoroller high callbacks retain unsaved values through phases and confirmed roll counts",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280))
  view:showRollerSettings({use_min_stats=true,min_stats={STR=7}})
  local draft=view.roller_draft; view.roller_fields.STR.input:print("pending Great"); view.roller_fields.target_total.input:print("pending 70")
  local summary=rollerSessionFixture(); local y=view.roller_fields.STR.input.y
  for _,phase in ipairs({"Capturing roll","Waiting for prompt","Reroll delay","Waiting for next roll","Result held","Idle"}) do
    summary.phase=phase; summary.rolls=1000; summary.stat_rolls=100
    summary.warning="After 100 complete stat rolls, some configured minimums have not been seen. Observed highs are not confirmed limits."
    view:setRollerSession(summary)
    eq(view.roller_draft,draft); eq(view.roller_fields.STR.input.text,"pending Great"); eq(view.roller_fields.target_total.input.text,"pending 70")
    eq(view.roller_fields.STR.input.y,y); eq(view.roller_settings_visible,true)
    assert(rollerSessionHtml(view):find("Confirmed rolls: 1,000",1,true)); assert(rollerSessionHtml(view):find(phase,1,true))
  end
end)

test("autoroller mixed twelve then eleven pool slots refresh locally in a narrow modal",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); view:showRollerSettings({min_stats={STR=7}})
  local summary=rollerSessionFixture(); summary.pool_rolls=1
  for slot=1,12 do summary.pool[slot]={slot=slot,value=6,label="Good",roll=slot} end
  view:setRollerSession(summary); local label=view.roller_session_best; local draft=view.roller_draft
  view.roller_content.currentScroll=700; view.roller_fields.STR.input:print("unsaved 7")
  local y,height=view.roller_fields.STR.input.y,view.roller_content.content_height
  assert(rollerSessionHtml(view):find("<td>12</td><td>Good (6)</td>",1,true))
  summary.pool[12]=nil; summary.pool_rolls=2; summary.rolls=14; view:setRollerSession(summary)
  eq(view.roller_session_best,label); eq(view.roller_draft,draft); eq(view.roller_fields.STR.input.text,"unsaved 7")
  eq(view.roller_content.currentScroll,700); eq(view.roller_fields.STR.input.y,y); eq(view.roller_content.content_height,height)
  eq(rollerSessionHtml(view):find("<td>12</td><td>Good (6)</td>",1,true),nil)
  assert(rollerSessionHtml(view):find("<td>11</td><td>Good (6)</td>",1,true)); assert(rollerSessionHtml(view):find("<td>STR</td>",1,true))
  eq(rollerSessionHtml(view):find("Seen on roll",1,true),nil)
  for _,key in ipairs({"roller_start","roller_stop","roller_stats"}) do eq(view.roller_action_buttons[key].y,0) end
end)

test("autoroller closed-modal callbacks store snapshots without rendering HTML",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); view:showRollerSettings({}); view:hideRollerSettings()
  local label=view.roller_session_best; local echo=label.echo
  label.echo=function() error("closed-modal callback rendered session HTML") end
  eq(view:renderRollerSession(),false); assert(view:renderRollerSettings(false))
  for _,phase in ipairs({"Observing","Capturing roll","Waiting for next roll","Idle"}) do
    local summary=rollerSessionFixture(); summary.phase=phase; assert(view:setRollerSession(summary)); eq(view.roller_session.phase,phase)
    eq(view.roller_settings_visible,false); eq(label.visible,false); eq(view.roller_overlay.visible,false)
  end
  label.echo=echo; view:showRollerSettings({}); assert(rollerSessionHtml(view):find("Idle",1,true))
end)

test("autoroller reserves wrapped metrics and warning space at narrow widths and larger fonts",function()
  local view=chatView(); local summary=rollerSessionFixture()
  summary.phase="Waiting for the game to confirm a complete assignment board and an empty pool."
  local wide,wideHeight=View.rollerSessionContent(summary,view.settings.theme,14,760)
  local narrow,narrowHeight=View.rollerSessionContent(summary,view.settings.theme,14,376)
  eq(narrowHeight>wideHeight,true); assert(narrow:find("font-size:14px",1,true)); assert(wide:find("Seen on roll",1,true))
  summary.stat_rolls=100; summary.warning="Some minimums have not been seen after 100 complete stat rolls. Observed highs are not confirmed race/class limits; targets are unchanged."
  local warned,warnedHeight=View.rollerSessionContent(summary,view.settings.theme,14,376)
  eq(warnedHeight,narrowHeight); assert(warned:find(summary.warning,1,true))
  for _,font in ipairs({14,20,30}) do
    local layout=require("layout").compute(420,280); layout.body_font=font
    view:applyLayout(layout); view:setRollerSession(summary); view:showRollerSettings({})
    if font>=20 then eq(view.roller_session_best.height>=warnedHeight,true) end
    eq(view.roller_session_best.height>=12*24,true)
    eq(view.roller_arrange_caption.y>view.roller_session_best.y+view.roller_session_best.height,true)
    eq(view.roller_content.height>0,true); eq(view.roller_save.y+view.roller_save.height<=view.roller_panel.height,true)
    for _,key in ipairs({"roller_start","roller_stop","roller_stats"}) do eq(view.roller_action_buttons[key].y,0) end
  end
end)

test("autoroller rejects a preserved summary label in the wrong scroll container",function()
  local view=chatView(); view.roller_session_best.container=view.root
  local valid,err=View.validateReusable(view,view.settings); eq(valid,nil); assert(err:find("autoroller session parent",1,true))
end)

test("reusable view uses Geyser containers rather than superclass parents",function()
  withColorViewAdapter(function(adapter,settings)
    local view=adapter:createView(settings); local root=view.root
    view:setColorStyles({custom_rules={{phrase="gate",foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}}})
    -- Real Geyser stores the owner in .container and inherits .parent from
    -- its widget class. setClickCallback stores .clickCallback, not .click.
    local superclass={name="WindowClass"}
    for _,widget in ipairs({view.roller_session_best,view.custom_highlight_rows[1]}) do
      local owner=widget.container
      widget.parent=nil
      setmetatable(widget,{__index={parent=superclass}})
      widget.clickCallback=widget.click; widget.click=nil
      eq(widget.parent,superclass); eq(widget.container,owner)
    end
    assert(View.validateReusable(view,settings))
    eq(assert(adapter:adoptView(view,settings)),view); eq(view.root,root); eq(root.deleted,nil)
    assert(View.validateReusable(view,settings))
  end)
end)

test("reusable view rejects missing and mismatched actual containers",function()
  for _,missing in ipairs({false,true}) do
    local view=chatView()
    view.roller_session_best.parent=view.roller_content
    if missing then view.roller_session_best.container=nil else view.roller_session_best.container=view.root end
    local valid,err=View.validateReusable(view,view.settings)
    eq(valid,nil); assert(err:find("autoroller session parent",1,true))
    view=chatView()
    view:setColorStyles({custom_rules={{phrase="gate",foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}}})
    view.custom_highlight_rows[1].parent=view.custom_highlight_list
    if missing then view.custom_highlight_rows[1].container=nil else view.custom_highlight_rows[1].container=view.root end
    valid,err=View.validateReusable(view,view.settings)
    eq(valid,nil); assert(err:find("custom highlight row",1,true))
  end
end)

test("autoroller settings modal validates through one save callback and remains bounded",function()
  local view=chatView(); local received; view:setRollerSettingsCallback(function(values) received=values; if values.target_total=="bad" then return nil,"bad target" end; return true end)
  view:showRollerSettings({target_total=53,hard_stop=62,max_rolls=nil,reroll_delay=.1,reroll_command="reroll",arrange_mode="manual",minimum_greats=2,minimum_good_plus=5,auto_start_on_name=true,use_min_stats=true,require_min_stats_to_stop=true,logging_enabled=true,log_folder="rolls",master_file="master.txt",min_stats={STR=5,INT=5,WIS=5,DEX=5,AGI=5,CON=5,CHA=5,WIL=5,PRE=5,PER=5,LUK=5}})
  eq(view.roller_fields.reroll_command,nil)
  for _,size in ipairs({{420,280},{420,500},{760,700},{1200,800},{1920,1080}}) do local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout); eq(view.roller_panel.x>=0,true); eq(view.roller_panel.y>=0,true); eq(view.roller_panel.x+view.roller_panel.width<=size[1],true); eq(view.roller_panel.y+view.roller_panel.height<=size[2],true); eq(view.roller_content.parent,view.roller_panel); eq(view.roller_fields.STR.input.parent,view.roller_content); eq(view.roller_fields.INT.caption.y>=view.roller_fields.STR.input.y+view.roller_fields.STR.input.height,true); if layout.mode=="compact" then eq(view.roller_fields.STR.caption.x,view.roller_fields.target_total.caption.x); eq(view.roller_fields.STR.caption.y>view.roller_toggles.logging_enabled.y,true); eq(view.roller_arrange_buttons.manual.width>120,true); eq(view.roller_arrange_buttons.game_auto.x>view.roller_arrange_buttons.manual.x+view.roller_arrange_buttons.manual.width,true); eq(view.roller_arrange_buttons.minimums.y>view.roller_arrange_buttons.manual.y+view.roller_arrange_buttons.manual.height,true); eq(view.roller_arrange_buttons.minimums.width,view.roller_content.width) end end
  eq(view.roller_draft.arrange_mode,"manual"); eq(view.roller_arrange_buttons.manual.width>0,true); view.roller_arrange_buttons.game_auto.click(); eq(view.roller_draft.arrange_mode,"game_auto"); view.roller_arrange_buttons.minimums.click(); eq(view.roller_draft.arrange_mode,"minimums"); eq(view.roller_arrange_buttons.minimums.x+view.roller_arrange_buttons.minimums.width<=view.roller_content.width,true)
  view.roller_fields.target_total.input.text="bad"; local ok,err=view:saveRollerSettings(); eq(ok,nil); eq(err,"bad target"); eq(view.roller_settings_visible,true)
  view.roller_fields.target_total.input.text="60"; assert(view:saveRollerSettings()); eq(received.target_total,"60"); eq(received.arrange_mode,"minimums"); eq(received.minimum_greats,"2"); eq(received.minimum_good_plus,"5"); eq(received.min_stats.LUK,"5"); eq(view.roller_settings_visible,false)
end)

do
  local Roller=require("autoroller")
  local Adapter=require("mudlet_adapter")
  local Settings=require("settings")
  local defaults=require("defaults")
  for _,pair in ipairs({{"PRE","VOI"},{"LUK","APP"}}) do
    for _,edit in ipairs({{text="OFF"},{text="1",target=1}}) do
      test("autoroller settings Save keeps "..pair[1].."/"..pair[2].." "..edit.text.." after reopening and reload",function()
        local current,legacy=pair[1],pair[2]
        local config=Settings.merge(defaults.roller,{min_stats={STR=1,PRE=7,VOI=7,LUK=7,APP=7,MP=6}})
        local originalMinimums={}
        for key,value in pairs(config.min_stats) do originalMinimums[key]=value end
        local view=chatView(); view:applyLayout(require("layout").compute(1200,800))
        local function newRoller(settings)
          return Roller.new({},settings,nil,nil,function(summary) view:setRollerSession(summary) end)
        end
        local realRoller=newRoller(config); local saves,received=0,nil
        view:setOptionsActionCallback(function(action)
          eq(action,"roller_settings"); return realRoller.cfg
        end)
        view:setRollerSettingsCallback(function(values)
          saves=saves+1; received=values
          local ok,err=realRoller:configure(values)
          if not ok then return nil,err end
          return true,nil,realRoller.cfg
        end)
        local function openSettings()
          view.color_toggle.click(); assert(view.option_action_buttons.roller_settings.click())
          eq(view.roller_settings_visible,true)
        end
        local function assertMinimums(roller)
          eq(roller.cfg.use_min_stats,true)
          for key,value in pairs(originalMinimums) do
            if key==current or key==legacy then value=edit.target end
            eq(roller.cfg.min_stats[key],value)
          end
          local summary=roller:sessionSummary(); eq(#summary.stats,#Roller.order)
          local targets={}
          for _,row in ipairs(summary.stats) do targets[row.name]=row end
          for _,key in ipairs(Roller.order) do
            local value=originalMinimums[key]
            if key==current then value=edit.target end
            eq(assert(targets[key]).target,value)
          end
          eq(assert(view.roller_session.stats[#Roller.order]).name,"LUK")
          for _,row in ipairs(view.roller_session.stats) do eq(row.target,assert(targets[row.name]).target) end
        end
        openSettings(); eq(view.roller_fields[current].input:getText(),"7")
        view.roller_fields[current].input:print(edit.text)
        eq(realRoller.cfg.min_stats[current],7); eq(realRoller.cfg.min_stats[legacy],7); eq(saves,0)
        local ok,saved=view.roller_save.click(); assert(ok); eq(saved,realRoller.cfg); eq(saves,1)
        eq(received.min_stats[current],edit.text); eq(received.min_stats[legacy],nil)
        eq(view.roller_settings_visible,false); assertMinimums(realRoller)
        openSettings(); eq(view.roller_fields[current].input:getText(),edit.target and "1" or "off")
        eq(view.roller_fields.STR.input:getText(),"1"); view.roller_cancel.click(); eq(saves,1)
        local snapshot=assert(Adapter.rollerSettingsSnapshot(realRoller.cfg))
        eq(snapshot.min_stats[current],edit.target or false); eq(snapshot.min_stats[legacy],edit.target or false)
        for key,value in pairs(originalMinimums) do
          if key~=current and key~=legacy then eq(snapshot.min_stats[key],value) end
        end
        local merged=Settings.merge(defaults.roller,snapshot)
        eq(merged.min_stats[current],edit.target or false); eq(merged.min_stats[legacy],edit.target or false)
        realRoller=newRoller(merged); assertMinimums(realRoller)
        openSettings(); eq(view.roller_fields[current].input:getText(),edit.target and "1" or "off")
        eq(view.roller_fields.STR.input:getText(),"1"); eq(saves,1)
        view:delete()
      end)
    end
  end
end

do
  local Roller=require("autoroller")
  local Adapter=require("mudlet_adapter")
  local Settings=require("settings")
  local defaults=require("defaults")
  local function minimumsPresetView()
    local config=Settings.merge(defaults.roller,{target_total=70,hard_stop=62,minimum_greats=9,minimum_good_plus=10,
      use_min_stats=false,require_min_stats_to_stop=false,arrange_mode="game_auto",auto_start_on_name=false,
      max_rolls=900,reroll_delay=.4,log_folder="kept_rolls",master_file="kept.txt",
      alerts={enabled=false,sound="alarm",volume=31,repeat_enabled=true},min_stats={STR=7,INT=6}})
    local view=chatView(); view:applyLayout(require("layout").compute(1200,800))
    local saves,sent,timers=0,0,0
    local r=Roller.new({sendCommand=function() sent=sent+1 end,schedule=function() timers=timers+1 end},config,function() saves=saves+1; return true end)
    view:setRollerSettingsCallback(function(values)
      local ok,err=r:configure(values); return ok,err,r.cfg
    end)
    assert(view:showRollerSettings(r.cfg))
    return view,r,config,function() return saves,sent,timers end
  end
  test("autoroller options save and reload a single minimum above Great with 99-point totals",function()
    for _,value in ipairs({8,9}) do
      local view,r=minimumsPresetView()
      assert(view.roller_minimums_only.click())
      local fields=view.roller_fields
      for name,field in pairs(fields) do if name:match("^[A-Z]+$") then field.input:print("off") end end
      fields.DEX.input:print(tostring(value)); fields.target_total.input:print("98"); fields.hard_stop.input:print("99")
      assert(view.roller_save.click())
      local snapshot=assert((loadstring or load)(assert(Adapter.rollerSettingsSource(r.cfg))))()
      local config=Settings.merge(defaults.roller,snapshot)
      eq(config.min_stats.DEX,value); eq(config.target_total,98); eq(config.hard_stop,99)
      config.auto_start_on_name=true
      assert(view:showRollerSettings(config)); eq(fields.DEX.input:getText(),tostring(value))
      assert(fields.DEX.label:find("1-9",1,true)); assert(fields.target_total.label:find("1-99",1,true))
      assert(view.roller_status.message:find("8 Excel",1,true)); assert(view.roller_status.message:find("9 Superb",1,true))
      view:delete()
    end
  end)
  test("minimums only preset changes only its draft fields until SAVE and survives reload",function()
    local view,r,config,counts=minimumsPresetView(); local fields=view.roller_fields; local previous=r.cfg
    fields.STR.input:print("6"); fields.INT.input:print("off"); fields.PRE.input:print("7")
    fields.max_rolls.input:print("400"); fields.reroll_delay.input:print("0.25")
    fields.log_folder.input:print("draft_rolls"); fields.master_file.input:print("draft.txt")
    view.roller_alert_controls.volume:print("41"); view.roller_alert_controls.enabled.click()
    local before=assert(view:rollerSettingsValues())
    assert(view.roller_minimums_only.click()); eq(r.cfg,previous); eq(config.target_total,70); eq(config.hard_stop,62)
    local saves,sent,timers=counts(); eq(saves,0); eq(sent,0); eq(timers,0); eq(r.state.active,false)
    eq(view.roller_draft.target_total,1); eq(view.roller_draft.hard_stop,nil)
    eq(view.roller_draft.use_min_stats,true); eq(view.roller_draft.require_min_stats_to_stop,true)
    eq(view.roller_draft.minimum_greats,nil); eq(view.roller_draft.minimum_good_plus,nil); eq(view.roller_draft.arrange_mode,"minimums")
    local after=assert(view:rollerSettingsValues()); local changed=Roller.minimumsOnlyPreset()
    for key,value in pairs(before) do
      if key=="min_stats" or key=="alerts" then for name,item in pairs(value) do eq(after[key][name],item) end
      elseif changed[key]==nil then eq(after[key],value) end
    end
    eq(after.target_total,"1"); eq(after.hard_stop,"off"); eq(after.minimum_greats,"off"); eq(after.minimum_good_plus,"off")
    assert(view.roller_status.message:find("SAVE to apply",1,true))
    assert(view.roller_save.click()); eq(view.roller_settings_visible,false)
    saves,sent,timers=counts(); eq(saves,1); eq(sent,0); eq(timers,0); eq(r.state.active,false)
    eq(r.cfg.target_total,1); eq(r.cfg.hard_stop,nil); eq(r.cfg.use_min_stats,true); eq(r.cfg.require_min_stats_to_stop,true)
    eq(r.cfg.min_stats.STR,6); eq(r.cfg.min_stats.INT,nil); eq(r.cfg.min_stats.PRE,7)
    eq(r.cfg.max_rolls,400); eq(r.cfg.reroll_delay,.25); eq(r.cfg.log_folder,"draft_rolls"); eq(r.cfg.master_file,"draft.txt")
    eq(r.cfg.alerts.volume,41); eq(r.cfg.alerts.enabled,true); eq(r.cfg.alerts.sound,"alarm"); eq(r.cfg.alerts.repeat_enabled,true)
    local source=assert(Adapter.rollerSettingsSource(r.cfg)); local snapshot=assert((loadstring or load)(source))()
    eq(snapshot.hard_stop,false); eq(snapshot.minimum_greats,false); eq(snapshot.minimum_good_plus,false)
    local reloaded=Roller.new({},Settings.merge(defaults.roller,snapshot))
    eq(reloaded.cfg.target_total,1); eq(reloaded.cfg.hard_stop,nil); eq(reloaded.cfg.minimum_greats,nil); eq(reloaded.cfg.minimum_good_plus,nil)
    assert(view:showRollerSettings(reloaded.cfg)); eq(fields.target_total.input:getText(),"1"); eq(fields.hard_stop.input:getText(),"off")
    eq(fields.STR.input:getText(),"6"); eq(fields.max_rolls.input:getText(),"400"); eq(view.roller_draft.arrange_mode,"minimums")
  end)
  test("minimums only preset cancel and retired callbacks cannot save or change live settings",function()
    local view,r,config,counts=minimumsPresetView(); local previous=r.cfg
    assert(view.roller_minimums_only.click()); assert(view.roller_cancel.click())
    eq(r.cfg,previous); eq(r.cfg.target_total,70); eq(r.cfg.hard_stop,62)
    eq(r.cfg.use_min_stats,false); eq(r.cfg.require_min_stats_to_stop,false); eq(r.cfg.arrange_mode,"game_auto")
    assert(view:showRollerSettings(r.cfg)); eq(view.roller_fields.target_total.input:getText(),"70")
    eq(view.roller_fields.hard_stop.input:getText(),"62"); eq(view.roller_minimums_only.visible,true)
    local click=view.roller_minimums_only.click; view:delete(); eq(click(),nil)
    local saves,sent,timers=counts(); eq(saves,0); eq(sent,0); eq(timers,0); eq(config.target_total,70)
  end)
  test("minimums only preset SAVE explains missing current minimums without applying anything",function()
    local view,r,_,counts=minimumsPresetView(); local previous=r.cfg
    assert(view.roller_minimums_only.click())
    for name,field in pairs(view.roller_fields) do if name:match("^[A-Z]+$") then field.input:print("off") end end
    -- A retired stat target cannot make an empty current eleven-stat form valid.
    r.cfg.min_stats.MP=7
    local ok,err=view.roller_save.click(); eq(ok,nil); assert(err:find("at least one stat minimum",1,true))
    eq(view.roller_settings_visible,true); eq(view.roller_draft.target_total,1); eq(r.cfg,previous); eq(r.cfg.target_total,70)
    local saves,sent,timers=counts(); eq(saves,0); eq(sent,0); eq(timers,0)
    view.roller_fields.STR.input:print("6"); assert(view.roller_save.click()); eq(r.cfg.min_stats.STR,6)
    saves,sent,timers=counts(); eq(saves,1); eq(sent,0); eq(timers,0)
  end)
  test("minimums only preset stays visible near the top and its tooltips explain OFF and GAME AUTO",function()
    local view=minimumsPresetView(); local preset=view.roller_minimums_only
    for _,size in ipairs({{320,260},{420,280},{760,700},{1200,800}}) do
      view:applyLayout(require("layout").compute(size[1],size[2]))
      eq(preset.container,view.roller_content); eq(preset.visible,true); eq(preset.x>=0,true)
      eq(preset.y>=view.roller_action_buttons.roller_start.y+view.roller_action_buttons.roller_start.height,true)
      eq(preset.y+preset.height<=view.roller_content.height,true)
      eq(preset.x+preset.width<=view.roller_content.width,true)
      eq(preset.y+preset.height<view.roller_alert_controls.heading.y,true)
    end
    assert(preset.message:find("MINIMUMS ONLY",1,true)); assert(preset.tooltip:find("Draft only until SAVE",1,true))
    assert(view.roller_fields.target_total.input.tooltip:find("OFF disables normal qualification",1,true))
    assert(view.roller_fields.hard_stop.input.tooltip:find("OFF disables the unconditional",1,true))
    assert(view.roller_arrange_buttons.game_auto.tooltip:find("does not enforce individual stat minimums",1,true))
    assert(View.validateReusable(view,view.settings)); local parent=preset.container; preset.container=view.root
    eq(View.validateReusable(view,view.settings),nil); preset.container=parent
    assert(View.validateReusable(view,view.settings)); view:hideRollerSettings(); eq(preset.visible,false)
  end)
end

test("help and autoroller settings overlays are mutually exclusive",function()
  local view=chatView(); view:applyLayout(require("layout").compute(800,650)); view:showHelp(); eq(view.help_panel.visible,true)
  view:showRollerSettings({target_total=53,reroll_command="n",min_stats={}}); eq(view.help_visible,false); eq(view.help_panel.visible,false); eq(view.roller_panel.visible,true)
  view:showHelp(); eq(view.roller_settings_visible,false); eq(view.roller_panel.visible,false); eq(view.help_panel.visible,true)
end)

local function rollerAlertView(config,width,height)
  local view=chatView()
  view:applyLayout(require("layout").compute(width or 1200,height or 800))
  assert(view:showRollerSettings(config or {}))
  return view
end
local function rollerAlertText(view)
  local parts={}
  for _,widget in ipairs(view:rollerAlertSettingsWidgets()) do parts[#parts+1]=widget.message or "" end
  return table.concat(parts,"\n")
end
test("autoroller alerts default from Audio and edits remain a draft until the existing SAVE",function()
  local config={target_total=53,alerts=RollerAudio.defaults()}
  local view=rollerAlertView(config); local c=view.roller_alert_controls; local saved,calls
  calls=0; view:setRollerSettingsCallback(function(values) calls=calls+1; saved=values; return true end)
  eq(view.roller_draft.alerts.enabled,true); eq(view.roller_draft.alerts.sound,"three_tone")
  eq(view.roller_draft.alerts.volume,75); eq(view.roller_draft.alerts.repeat_enabled,false)
  assert(c.heading.message:find("ALERTS",1,true)); eq(c.heading.y<view.roller_session_best.y,true)
  eq(c.heading.y<view.roller_content.height,true)
  c.enabled.click(); c.repeat_enabled.click(); c.volume:print("37"); view.roller_alert_sounds.chime.click()
  view.roller_fields.STR.input:print("6"); view.roller_fields.target_total.input:print("63")
  eq(calls,0); eq(config.alerts.enabled,true); eq(config.alerts.sound,"three_tone"); eq(config.alerts.volume,75)
  view:applyLayout(require("layout").compute(420,280))
  eq(c.volume:getText(),"37"); eq(view.roller_fields.STR.input:getText(),"6")
  view.roller_save.click(); eq(calls,1); eq(saved.alerts.enabled,false); eq(saved.alerts.repeat_enabled,true)
  eq(saved.alerts.volume,37); eq(saved.alerts.sound,"chime"); eq(saved.min_stats.STR,"6"); eq(saved.target_total,"63")
  eq(view.roller_settings_visible,false); eq(view.roller_draft,nil)
  view:showRollerSettings(config); eq(c.volume:getText(),"75"); eq(view.roller_draft.alerts.sound,"three_tone")
end)
test("autoroller WAV choice merges only its validated record and preview works with alerts OFF",function()
  local config={alerts=RollerAudio.defaults()}; local view=rollerAlertView(config); local c=view.roller_alert_controls
  local actions={}; local hash=string.rep("a",64)..".wav"; local saves=0
  view:setRollerSettingsCallback(function() saves=saves+1; return true end)
  view:setRollerAlertActionCallback(function(action,alerts)
    actions[#actions+1]={action=action,enabled=alerts.enabled,volume=alerts.volume,sound=alerts.sound,custom_file=alerts.custom_file}
    alerts.enabled=true; alerts.sound="horn"
    if action=="choose" then return {custom_file=hash,custom_name="my alert.wav",ignored="not a preference"} end
    return true
  end)
  c.enabled.click(); c.volume:print("42"); view.roller_fields.STR.input:print("unsaved 7")
  assert(c.preview.click()); eq(actions[1].action,"preview"); eq(actions[1].enabled,false); eq(actions[1].volume,42)
  eq(view.roller_draft.alerts.enabled,false); eq(view.roller_draft.alerts.sound,"three_tone")
  assert(c.choose.click()); eq(actions[2].action,"choose"); eq(actions[2].volume,42)
  eq(view.roller_draft.alerts.sound,"custom"); eq(view.roller_draft.alerts.custom_file,hash)
  eq(view.roller_draft.alerts.custom_name,"my alert.wav"); eq(view.roller_draft.alerts.volume,42)
  eq(view.roller_draft.alerts.ignored,nil); eq(view.roller_draft.alerts.enabled,false)
  eq(view.roller_fields.STR.input:getText(),"unsaved 7"); eq(saves,0); eq(config.alerts.custom_file,nil)
  assert(c.stop_preview.click()); eq(actions[3].action,"stop_preview"); eq(actions[3].custom_file,hash)
  eq(view.roller_alert_preview_active,false)
  view.roller_cancel.click(); eq(actions[#actions].action,"stop_preview"); eq(saves,0)
  eq(config.alerts.sound,"three_tone"); eq(config.alerts.enabled,true)
end)
test("autoroller cancelled failed and invalid file choices leave the complete draft untouched",function()
  local view=rollerAlertView(); local c=view.roller_alert_controls; local draft=view.roller_draft; local alerts=draft.alerts
  c.repeat_enabled.click(); c.volume:print("61"); view.roller_fields.target_total.input:print("69")
  local failures={
    function() return nil,"cancelled" end,
    function() return nil,"<bad&file>" end,
    function() error("<chooser&failed>") end,
    function() return {} end,
    function() return {custom_file="../../escape.wav",custom_name="file.wav"} end,
  }
  for index,callback in ipairs(failures) do
    view:setRollerAlertActionCallback(callback); eq(c.choose.click(),nil)
    if index==1 then assert(c.status.message:find("File selection cancelled. Draft unchanged.",1,true)) end
    eq(view.roller_draft,draft); eq(draft.alerts,alerts); eq(alerts.sound,"three_tone")
    eq(alerts.custom_file,nil); eq(alerts.volume,75); eq(alerts.repeat_enabled,true)
    eq(c.volume:getText(),"61"); eq(view.roller_fields.target_total.input:getText(),"69")
    eq(c.status.message:find("<bad",1,true),nil); eq(c.status.message:find("<chooser",1,true),nil)
  end
  view:setRollerAlertActionCallback(function() return nil,"<preview&failed>" end)
  eq(c.preview.click(),nil); assert(c.status.message:find("&lt;preview&amp;failed&gt;",1,true))
  eq(view.roller_alert_preview_active,false)
end)
test("autoroller sound catalog choices custom reuse and reset change only the form draft",function()
  local config={target_total=64,alerts={enabled=false,sound="custom",volume=21,repeat_enabled=true,custom_file=string.rep("c",64)..".wav",custom_name="custom.wav"}}
  local view=rollerAlertView(config); local c=view.roller_alert_controls; local stops=0; local saved
  view:setRollerAlertActionCallback(function(action) eq(action,"stop_preview"); stops=stops+1; return true end)
  view:setRollerSettingsCallback(function(values) saved=values; return true end)
  for _,entry in ipairs(RollerAudio.catalog) do
    local button=view.roller_alert_sounds[entry.id]; assert(button.message:find(entry.label,1,true)); assert(button.click())
    eq(view.roller_draft.alerts.sound,entry.id)
  end
  assert(c.custom.click()); eq(view.roller_draft.alerts.sound,"custom")
  assert(view:saveRollerSettings()); eq(saved.alerts.sound,"custom"); eq(saved.alerts.custom_file,config.alerts.custom_file)
  eq(saved.alerts.custom_name,"custom.wav"); eq(saved.alerts.volume,21)
  view:showRollerSettings(config); view.roller_fields.target_total.input:print("70")
  assert(c.reset.click()); eq(stops>=1,true); eq(c.volume:getText(),"75")
  for key,value in pairs(RollerAudio.defaults()) do eq(view.roller_draft.alerts[key],value) end
  eq(view.roller_draft.alerts.custom_file,nil); eq(view.roller_draft.alerts.custom_name,nil)
  eq(view.roller_fields.target_total.input:getText(),"70"); eq(config.alerts.sound,"custom"); eq(config.alerts.volume,21)
  eq(c.custom.click(),nil); eq(view.roller_draft.alerts.sound,"three_tone")
end)
test("autoroller volume rejects invalid drafts before preview or SAVE and accepts both limits",function()
  local view=rollerAlertView(); local c=view.roller_alert_controls; local saves,previews=0,0
  view:setRollerAlertActionCallback(function(action,alerts) if action=="preview" then previews=previews+1; eq(alerts.volume>=1 and alerts.volume<=100,true) end; return true end)
  view:setRollerSettingsCallback(function() saves=saves+1; return true end)
  for _,value in ipairs({"0","101","-1","1.5","nan","inf","","invalid"}) do
    c.volume:print(value); eq(c.preview.click(),nil); eq(view.roller_save.click(),nil)
    eq(view.roller_settings_visible,true); eq(c.volume:getText(),value)
  end
  eq(saves,0); eq(previews,0)
  c.volume:print("1"); assert(c.volume_down.click()); eq(c.volume:getText(),"1"); assert(c.preview.click())
  c.volume:print("100"); assert(c.volume_up.click()); eq(c.volume:getText(),"100"); assert(c.preview.click())
  assert(view:saveRollerSettings()); eq(saves,1); eq(previews,2)
end)
test("autoroller failed SAVE keeps alert edits and custom WAV available for retry",function()
  local view=rollerAlertView(); local c=view.roller_alert_controls; local saved
  view:setRollerAlertActionCallback(function(action) if action=="choose" then return {custom_file=string.rep("b",64)..".wav",custom_name="chosen.wav"} end; return true end)
  assert(c.choose.click()); c.volume:print("34"); c.repeat_enabled.click()
  view:setRollerSettingsCallback(function(values) saved=values; return nil,"<save&failed>" end)
  eq(view:saveRollerSettings(),nil); eq(view.roller_settings_visible,true); eq(saved.alerts.volume,34)
  eq(view.roller_draft.alerts.custom_name,"chosen.wav"); eq(view.roller_draft.alerts.repeat_enabled,true)
  assert(view.roller_status.message:find("&lt;save&amp;failed&gt;",1,true)); eq(c.volume:getText(),"34")
  view:setRollerSettingsCallback(function() error("save failed") end); eq(view:saveRollerSettings(),nil); eq(c.volume:getText(),"34")
  view:setRollerSettingsCallback(function(values) saved=values; return true end); assert(view:saveRollerSettings())
  eq(saved.alerts.custom_name,"chosen.wav"); eq(saved.alerts.volume,34); eq(saved.alerts.repeat_enabled,true)
end)
test("autoroller alerts remain scroll accessible and separate from the footer in compact and normal views",function()
  local view=rollerAlertView(); local c=view.roller_alert_controls
  for _,size in ipairs({{160,100},{240,180},{320,260},{420,280},{420,500},{760,700},{1200,800},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local content,panel=view.roller_content,view.roller_panel
    eq(panel.x>=0 and panel.y>=0,true); eq(panel.x+panel.width<=size[1],true); eq(panel.y+panel.height<=size[2],true)
    eq(content.width>0 and content.height>0,true); eq(content.y+content.height<=view.roller_save.y,true)
    eq(view.roller_save.y+view.roller_save.height<=panel.height,true)
    if size[2]>=260 then eq(c.heading.y<content.height,true) end
    eq(c.status.y+c.status.height<view.roller_session_best.y,true)
    local controls=view:rollerAlertSettingsWidgets()
    for _,widget in ipairs(controls) do
      eq(widget.container,content); eq(widget.visible,true)
      eq(widget.x>=0 and widget.y>=0 and widget.width>0 and widget.height>0,true)
      eq(widget.x+widget.width<=content.width-16,true)
      eq(widget.y+widget.height<=content.content_height,true)
    end
    for i=1,#controls do for j=i+1,#controls do
      local a,b=controls[i],controls[j]
      eq(a.x<b.x+b.width and b.x<a.x+a.width and a.y<b.y+b.height and b.y<a.y+a.height,false)
    end end
    if size[2]<500 then eq(content.content_height>content.height,true) end
  end
  local text=rollerAlertText(view)
  for _,phrase in ipairs({"10 seconds","5 minutes","mute","No anti-idle","OFF","SAVE"}) do assert(text:find(phrase,1,true),phrase) end
end)
test("autoroller live summary growth moves form controls below it and leaves ALERTS above it",function()
  local view=rollerAlertView({},420,280); local c=view.roller_alert_controls
  local headingY,statusY,sessionY=c.heading.y,c.status.y,view.roller_session_best.y
  local fieldY,oldHeight=view.roller_fields.STR.input.y,view.roller_content.content_height
  local summary=rollerSessionFixture(); summary.stat_rolls=100; summary.warning=string.rep("Long warning ",80)
  c.volume:print("45"); view.roller_fields.STR.input:print("pending 7"); view.roller_content.currentScroll=600
  view:setRollerSession(summary)
  local delta=view.roller_content.content_height-oldHeight; eq(delta>0,true)
  eq(view.roller_fields.STR.input.y,fieldY+delta); eq(c.heading.y,headingY); eq(c.status.y,statusY)
  eq(view.roller_session_best.y,sessionY); eq(c.volume:getText(),"45")
  eq(view.roller_fields.STR.input:getText(),"pending 7"); eq(view.roller_content.currentScroll,600)
end)
test("autoroller result popup shows escaped reason score count and manual acceptance until acknowledged",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280)); local actions={}; local sent=0
  local oldSend=send; send=function() sent=sent+1 end
  view:setRollerAlertActionCallback(function(action) actions[#actions+1]=action; eq(view.roller_result_alert_visible,true); return true end)
  local event={kind="target_hit",reason="<Great&target>",roll={total=68,maximum=99,roll=123},rolls=123,protocol="creator",placement="manual"}
  assert(view:showRollerResultAlert(event)); eq(view.roller_result_alert_visible,true)
  assert(view.roller_result_title.message:find("AUTOROLLER TARGET HIT",1,true))
  local text=view.roller_result_text.message
  for _,phrase in ipairs({"&lt;Great&amp;target&gt;","68 / 99","Confirmed rolls: 123","held","manually type done","never accepts"}) do assert(text:find(phrase,1,true),phrase) end
  eq(text:find("<Great",1,true),nil); eq(#actions,0)
  event.reason="changed externally"; view:applyLayout(require("layout").compute(320,260))
  assert(view.roller_result_text.message:find("&lt;Great&amp;target&gt;",1,true)); eq(view.roller_result_alert_visible,true)
  assert(view.roller_result_dismiss.click()); eq(actions[1],"silence"); eq(view.roller_result_alert_visible,false)
  for _,widget in ipairs(view:rollerResultAlertWidgets()) do eq(widget.visible,false) end
  assert(view:showRollerResultAlert({reason="Legacy target",score=70,roll_count=9,protocol="legacy"}))
  assert(view.roller_result_text.message:find("manually type y",1,true)); eq(sent,0)
  assert(view:hideRollerResultAlert()); eq(#actions,1); send=oldSend
end)
test("autoroller full popup headline wraps and result content scrolls above acknowledgement at small sizes",function()
  local view=chatView(); view:showRollerResultAlert({reason=string.rep("long reason ",100),score=77,rolls=1000,protocol="arrange"})
  for _,size in ipairs({{160,100},{240,180},{320,260},{420,280},{760,700},{1200,800}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local panel,scroll,button=view.roller_result_panel,view.roller_result_scroll,view.roller_result_dismiss
    eq(panel.x>=0 and panel.y>=0,true); eq(panel.x+panel.width<=size[1],true); eq(panel.y+panel.height<=size[2],true)
    eq(scroll.width>0 and scroll.height>0,true); eq(scroll.y+scroll.height<=button.y,true)
    eq(button.x>=0 and button.y>=0,true); eq(button.x+button.width<=panel.width,true); eq(button.y+button.height<=panel.height,true)
    eq(view.roller_result_title.container,scroll); eq(view.roller_result_text.container,scroll)
    eq(view.roller_result_title.width<=scroll.width-16,true)
    eq(view.roller_result_text.y>view.roller_result_title.y+view.roller_result_title.height,true)
    eq(scroll.content_height>=view.roller_result_text.y+view.roller_result_text.height,true)
    eq(scroll.content_height>scroll.height,true); eq(view.roller_result_alert_visible,true)
    if size[1]<=240 then eq(view.roller_result_title.height>=2*20,true) end
  end
end)
test("autoroller held manual pool asks for placement before manual done",function()
  local view=chatView(); view:applyLayout(require("layout").compute(420,280))
  view:showRollerResultAlert({protocol="arrange",placement="manual",reason="Qualifying pool",roll={total=72,maximum=84},rolls=7})
  local text=view.roller_result_text.message
  assert(text:find("Review the pool.",1,true))
  assert(text:find("Place the pool values yourself first, then manually type done",1,true))
  assert(text:find("72 / 84",1,true)); assert(text:find("Confirmed rolls: 7",1,true))
  for _,placement in ipairs({"game_auto","minimums"}) do
    view:showRollerResultAlert({protocol="arrange",placement=placement})
    eq(view.roller_result_text.message:find("Place the pool values yourself first",1,true),nil)
    assert(view.roller_result_text.message:find("manually type done",1,true))
  end
end)
test("autoroller alert callbacks fail safely and escape labels and metadata",function()
  local view=rollerAlertView(); local c=view.roller_alert_controls
  eq(c.preview.click(),nil); assert(c.status.message:find("unavailable",1,true))
  local entry=RollerAudio.catalog[1]; local original=entry.label; entry.label="<tone&label>"
  view.roller_draft.alerts.custom_file=string.rep("a",64)..".wav"; view.roller_draft.alerts.custom_name="<wav&name>"
  view:renderRollerAlertSettings(false); local message=view.roller_alert_sounds[entry.id].message; entry.label=original
  assert(message:find("&lt;tone&amp;label&gt;",1,true)); assert(c.warning.message:find("&lt;wav&amp;name&gt;",1,true))
  view:showRollerResultAlert({reason="<reason&>",score="<score&>",rolls="<count&>",acceptance_command="<accept&>"})
  local text=view.roller_result_text.message
  for _,name in ipairs({"reason","score","count","accept"}) do assert(text:find("&lt;"..name.."&amp;&gt;",1,true)); eq(text:find("<"..name,1,true),nil) end
  view:setRollerAlertActionCallback(function() error("silence failed") end)
  eq(view.roller_result_dismiss.click(),nil); eq(view.roller_result_alert_visible,false)
end)
test("autoroller cancel hide reuse and disposal stop previews and retire result callbacks",function()
  for _,operation in ipairs({"cancel","hide","reuse","delete"}) do
    local view=rollerAlertView(); local c=view.roller_alert_controls; local actions={}
    view:setRollerAlertActionCallback(function(action) actions[#actions+1]=action; return true end)
    assert(c.preview.click()); eq(actions[1],"preview")
    if operation=="cancel" then view.roller_cancel.click()
    elseif operation=="hide" then view:hideRollerSettings()
    else
      view:showRollerResultAlert({reason="target",protocol="creator"}); assert(c.preview.click())
      if operation=="reuse" then assert(view:prepareForReuse(view.settings)) else assert(view:delete()) end
    end
    eq(actions[#actions],"stop_preview"); eq(view.roller_alert_preview_active,false); eq(view.roller_settings_visible,false)
    eq(view.roller_draft,nil); eq(c.preview.click(),nil); eq(c.choose.click(),nil)
    for _,action in ipairs(actions) do eq(action=="preview" or action=="stop_preview",true) end
    if operation=="reuse" or operation=="delete" then
      eq(view.roller_result_alert_visible,false); eq(view.roller_alert_action_callback,nil)
      for _,widget in ipairs(view:rollerResultAlertWidgets()) do eq(widget.visible,false) end
      local before=#actions; view.roller_result_dismiss.click(); eq(#actions,before)
    end
    if operation=="delete" then
      eq(view:showRollerResultAlert({}),nil); eq(view:showRollerSettings({}),nil); assert(view:delete())
    end
  end
end)
test("autoroller reusable views validate alert and acknowledgement controls and containment",function()
  local view=chatView(); eq(View.validateReusable(view,view.settings),true)
  local c=view.roller_alert_controls; local volume=c.volume; c.volume=nil
  local ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("autoroller alert control",1,true)); c.volume=volume
  local parent=c.choose.container; c.choose.container=view.root
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("autoroller alert control",1,true)); c.choose.container=parent
  local choice=view.roller_alert_sounds.chime; view.roller_alert_sounds.chime=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("autoroller sound choice",1,true)); view.roller_alert_sounds.chime=choice
  parent=view.roller_result_title.container; view.roller_result_title.container=view.roller_panel
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("autoroller result control",1,true)); view.roller_result_title.container=parent
  eq(View.validateReusable(view,view.settings),true)
end)
test("autoroller alert drafts previews and acknowledgements stay local to each view",function()
  local first=rollerAlertView({},420,280); local second=rollerAlertView({},1200,800)
  local firstActions,secondActions={},{}
  first:setRollerAlertActionCallback(function(action,alerts)
    firstActions[#firstActions+1]=action
    if action=="preview" then eq(alerts.volume,27); return true,"<client&muted>" end
    return true
  end)
  second:setRollerAlertActionCallback(function(action) secondActions[#secondActions+1]=action; return true end)
  first.roller_alert_controls.volume:print("27"); first.roller_alert_controls.enabled.click()
  assert(first.roller_alert_controls.preview.click())
  assert(first.roller_alert_controls.status.message:find("&lt;client&amp;muted&gt;",1,true))
  eq(second.roller_alert_controls.volume:getText(),"75"); eq(second.roller_draft.alerts.enabled,true); eq(#secondActions,0)
  first:showRollerResultAlert({reason="first target",protocol="creator"})
  second:showRollerResultAlert({reason="second target",protocol="arrange"})
  assert(first.roller_result_dismiss.click()); eq(first.roller_result_alert_visible,false); eq(second.roller_result_alert_visible,true)
  eq(firstActions[#firstActions],"silence"); eq(secondActions[#secondActions],"stop_preview")
  second.roller_alert_controls.volume:print("bad input"); second:hideRollerSettings()
  eq(secondActions[#secondActions],"stop_preview"); eq(second.roller_alert_preview_active,false)
  eq(second.roller_result_alert_visible,true)
end)

test("help overlay distinguishes commands descriptions and warnings",function()
  local view=chatView(); local layout=require("layout").compute(1200,800); view:applyLayout(layout)
  view:showHelp()
  eq(view.help_visible,true); eq(view.help_overlay.visible,true); eq(view.help_panel.visible,true); eq(view.help_output.visible,true)
  eq(view.help_content.message:find("dghud update",1,true)~=nil,true)
  eq(view.help_content.message:find("both 11-characteristic rolling methods",1,true)~=nil,true)
  eq(view.help_content.message:find("arranged-pool counts",1,true)~=nil,true)
  eq(view.help_content.message:find(view.settings.theme.jade,1,true)~=nil,true)
  eq(view.help_content.message:find(view.settings.theme.text,1,true)~=nil,true)
  eq(view.help_content.message:find(view.settings.theme.hp,1,true)~=nil,true)
end)

test("weapons skill group appears in the visible and copyable help guide",function()
  local view=chatView(); local copied
  view:setCopyTextCallback(function(value) copied=value; return true end)
  view:applyLayout(require("layout").compute(1000,700)); view:showHelp()
  assert(view.help_copy.click()); assert(type(copied)=="string")
  for _,fragment in ipairs({"skill weapons","Sharp, Blunt, Pole, Throw, and Missile Weapons",
      "Biting, Clawing, Breath Weapon, Webbing, and Stinging"}) do
    assert(view.help_content.message:find(fragment,1,true),"missing visible weapons help: "..fragment)
    assert(copied:find(fragment,1,true),"missing copyable weapons help: "..fragment)
  end
end)

test("color grouped skill commands appear in visible and copyable help",function()
  local view=chatView(); local copied
  view:setCopyTextCallback(function(value) copied=value; return true end)
  view:applyLayout(require("layout").compute(1000,700)); view:showHelp()
  assert(view.help_copy.click()); assert(type(copied)=="string")
  for _,command in ipairs({"skill combat","skill utility","skill train"}) do
    assert(view.help_content.message:find(command,1,true),"missing visible help: "..command)
    assert(copied:find(command,1,true),"missing copyable help: "..command)
  end
  for _,kind in ipairs({"combat","utility"}) do
    local text="Show all "..kind.." skills, including ready-to-train skills. Zero-use rows stay green."
    assert(view.help_content.message:find(text,1,true),"missing inclusive help: "..kind)
    assert(copied:find(text,1,true),"missing copyable inclusive help: "..kind)
  end
end)

test("Skills and Runes option and help expose renew train and cancellation commands",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800))
  local button=view.option_action_buttons.skill_settings
  eq(button.option_text,"SKILLS & RUNES…"); eq(button.parent,view.options_scroll)
  view.color_toggle.click(); assert(button.message:find("SKILLS &amp; RUNES…",1,true))
  local entries={}; for _,entry in ipairs(View.defaultHelpEntries()) do entries[entry.command]=entry.description end
  assert(entries.shoprenew:find("fewer than 20",1,true)); assert(entries.shoprenew:find("including 0",1,true))
  assert(entries.shoprenewall:find("all possessed runes",1,true))
  assert(entries.shoprenewmissing:find("below a known maximum",1,true))
  assert(entries.trainall:find("except Brawling and Dodging",1,true))
  assert(entries.trainall:find("lowest level first",1,true))
  assert(entries.trainall:find("0 uses",1,true)); assert(entries.trainall:find("train raise <authoritative skill ID>",1,true))
  assert(entries.shoprenewstop:find("Cancel",1,true)); assert(entries.shoprenewstop:find("shoprenewall",1,true))
  assert(entries.trainallstop:find("Cancel",1,true)); assert(entries.trainallstop:find("trainall",1,true))
  local copied; view:setCopyTextCallback(function(text) copied=text; return true end)
  view:showHelp(); assert(view.help_copy.click())
  for _,command in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall","shoprenewstop","trainallstop"}) do
    assert(view.help_content.message:find("<b>"..command.."</b>",1,true))
    assert(copied:find(command.." — "..entries[command],1,true))
  end
  assert(view.help_content.message:find("train raise &lt;authoritative skill ID&gt;",1,true))
  assert(copied:find("SKILLS & RUNES…",1,true)); eq(copied:find("SKILL SETTINGS…",1,true),nil)
end)
test("help overlay remains bounded and readable at every layout mode",function()
  local view=chatView(); view:showHelp()
  for _,size in ipairs({{420,500},{760,700},{800,650},{1200,800},{1920,1080}}) do
    local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout)
    eq(view.help_panel.visible,true); eq(view.help_panel.x>=0,true); eq(view.help_panel.y>=0,true)
    eq(view.help_panel.x+view.help_panel.width<=size[1],true); eq(view.help_panel.y+view.help_panel.height<=size[2],true)
    eq(view.help_font>=11,true); eq(view.help_close.x+view.help_close.width<=view.help_panel.width,true)
  end
end)

test("help close control dismisses panel and invokes integration callback",function()
  local view=chatView(); local calls=0; view:setHelpCloseCallback(function() calls=calls+1 end)
  view:applyLayout(require("layout").compute(1000,700)); view:showHelp(); view.help_close.click()
  eq(calls,1); eq(view.help_visible,false); eq(view.help_overlay.visible,false); eq(view.help_panel.visible,false)
  view:setHelpVisible(true); eq(view.help_visible,true); view:hideHelp(); eq(view.help_visible,false)
end)

test("help overlay preserves open state and content across resize",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080))
  view:showHelp({{command="custom command",description="Custom description."}})
  view:applyLayout(require("layout").compute(760,700))
  eq(view.help_visible,true); eq(view.help_content.message:find("custom command",1,true)~=nil,true)
  eq(view.help_content.message:find("Custom description.",1,true)~=nil,true)
end)

test("inventory runes and skills evenly fill the available right rail",function()
  local view=chatView(); local layout=require("layout").compute(1920,1080); view:applyLayout(layout)
  for _,pair in ipairs({{view.inventory_output,view.inventory_content,view.inventory_title},{view.runes_output,view.runes_content,view.runes_title},{view.skills_output,view.skills_content,view.skills_title}}) do
    eq(pair[1].kind,"scrollbox"); eq(pair[2].parent,pair[1]); eq(pair[1].height>=layout.list_row_height*5,true)
    eq(pair[2].fontSize,layout.list_font); eq(pair[2].font,view.list_font_family); eq(pair[3].fontSize,layout.list_title_font)
  end
  eq(view.inventory_footer.fontSize,layout.list_font+2)
  eq(view.runes_title.font,view.runes_content.font); eq(view.skills_title.font,view.skills_content.font)
  eq(math.abs(view.inventory.height-view.runes.height)<=1,true); eq(math.abs(view.runes.height-view.skills.height)<=1,true)
end)

local function listContentLines(content)
  local text=content.message:gsub("<br>","\n"):gsub("<[^>]+>","")
  text=text:gsub("&nbsp;"," "):gsub("&lt;","<"):gsub("&gt;",">"):gsub("&amp;","&")
  local lines={}; for line in (text.."\n"):gmatch("(.-)\n") do lines[#lines+1]=line end
  return lines
end
local function runeContentLines(view) return listContentLines(view.runes_content) end
test("runes retain supplied order and scroll beyond five visible rows",function()
  local view=chatView(); local layout=require("layout").compute(1920,1080); view:applyLayout(layout)
  local runes={}; for i=1,30 do runes[i]={name="Rune "..i,remaining=200-i} end
  local state={character={full_name="Test",physical={}},attributes={},combat={},equipment={items={}},inventory={items={}},runes={items=runes},skills={items={}},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=1,maximum=1},psi={visible=false},web={visible=false},gold=0,silver=0,roundtime=0,position=0},room={name="R",players={},flags={},exits={}}}
  view:update(state)
  local lines=runeContentLines(view)
  eq(lines[2]:sub(1,6),"Rune 1"); eq(lines[13]:sub(1,7),"Rune 12")
  eq(lines[2]:sub(-3),"199"); eq(#lines,31)
  eq(view.runes_content.height,view.list_row_height*31); eq(view.runes_content.height>view.runes_output.height,true)
end)
local function runeWidthState(items)
  return {character={full_name="SyntheticTester",physical={}},attributes={},combat={},equipment={items={}},
    inventory={items={}},runes={items=items},skills={items={}},
    vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=1,maximum=1},
      psi={visible=false},web={visible=false},gold=0,silver=0,roundtime=0,position=0},
    room={name="Synthetic Room",players={},flags={},exits={}}}
end

test("rune widths include both headers and independent longest names and counts without a cap",function()
  eq(View.runesRequiredColumns(nil),20); eq(View.runesRequiredColumns({}),20)
  eq(View.runesRequiredColumns({{name="Force",remaining=0}}),20)
  for _,rune in ipairs({{name="Translocation",remaining=100},{rune="Translocation",weaves=100},
    {label="Translocation",count=100},{name="Translocation",remain=100},{name="Translocation"}}) do
    eq(View.runesRequiredColumns({rune}),28)
  end
  eq(View.runesRequiredColumns({{name=string.rep("x",300),remaining=100}}),315)
  eq(View.runesRequiredColumns({{name="X",remaining=string.rep("9",22)}}),29)
  eq(View.runesRequiredColumns({{name=string.rep("x",300),remaining=0},
    {name="X",remaining=string.rep("9",22)}}),324)
end)

test("rune headers names and zero through large counts share one right aligned numeric column",function()
  local view=chatView(8); view:applyLayout(require("layout").compute(1920,1080))
  local huge=string.rep("9",22)
  local items={{name="A",remaining=0},{rune="Ice  Prison",weaves=7},
    {label="Minor Restoration",count=1200},{name="Force",remain=huge},{name="Unknown"}}
  view:renderRunes({runes={items=items}})
  local lines=runeContentLines(view); eq(#lines,6)
  eq(lines[1],"Runes"..string.rep(" ",23).."Weaves Remain")
  local names={"A","Ice  Prison","Minor Restoration","Force","Unknown"}
  local amounts={"0","7","1200",huge,""}
  local warnings={"Empty","Low","","",""}
  for index,name in ipairs(names) do
    local line=lines[index+1]; eq(#line,41)
    eq(line,string.format("%-19s",name)..warnings[index]..string.rep(" ",22-#warnings[index]-#amounts[index])..amounts[index])
  end
  eq(view.runes_title.message,""); eq(view.runes_content.message:find("weaves remain",1,true),nil)
  eq(items[1].remaining,0); eq(items[2].rune,"Ice  Prison"); eq(items[4].remain,huge)
end)

test("Rune fallback and accented names occupy glyph columns rather than UTF-8 bytes",function()
  local view=chatView(8); view:applyLayout(require("layout").compute(240,500))
  local items={{remaining=0},{name="Éclair",remaining=8}}
  view:renderRunes({runes={items=items}})
  eq(View.runesRequiredColumns(items),21)
  local lines=runeContentLines(view)
  eq(lines[1],"Runes   Weaves Remain")
  eq(lines[2],"—"..string.rep(" ",7).."Empty"..string.rep(" ",7).."0")
  eq(lines[3],"Éclair  Low"..string.rep(" ",9).."8")
  local measured=view.runes_content:getSizeHint(); eq(measured,21*view.list_character_width)
  eq(view.runes_content.width>=measured,true)
end)
test("rune counts and read age stay aligned in full, tabbed and compact lists",function()
  local items={{name="Fire",remaining=0},{name="Earth",remaining=1},{name="Ice",remaining="19"},
    {name="Air",remaining=20},{name="Wind",remaining=200},{name="Other",remaining="?"}}
  local state=runeWidthState(items); state.runes_read_at=os.time()-125
  for _,size in ipairs({{1920,1080,true},{1920,1080,false},{900,700,false},{240,500,true},{240,500,false}}) do
    local view=chatView(8,nil,nil,nil,nil,{combine_skills_runes=size[3],skills_runes_tab="runes"})
    local layout=require("layout").compute(size[1],size[2])
    view:applyLayout(layout); view:update(state)
    if view.right_list_tabs.runes.visible then view.right_list_tabs.runes.click() end
    view:applyLayout(layout)
    eq(view.runes_content.visible,true)
    local lines=runeContentLines(view); eq(#lines,8); eq(lines[1],"Read 2m ago")
    eq(lines[2],"Runes  Weaves Remain")
    eq(lines[3],"Fire   Empty       0")
    eq(lines[4],"Earth  Low         1")
    eq(lines[5],"Ice    Low        19")
    eq(lines[6],"Air               20")
    eq(lines[7],"Wind             200")
    eq(lines[8],"Other              ?")
    eq(view.runes_content.width,math.max(view.list_viewport_width,20*view.list_character_width))
    eq(view.runes_content.height>=#lines*layout.list_row_height,true)
  end
end)

test("rune warnings follow saved styles and switches even when counts stay the same",function()
  local view=chatView(8); view:applyLayout(require("layout").compute(1920,1080))
  local state=runeWidthState({{name="A",remaining=0},{name="B",remaining=19},{name="C",remaining=20}})
  view:update(state)
  local plain=table.concat(runeContentLines(view),"\n")
  local config={styles={damage={foreground="#123456",background="#102030",bold=true,underline=true}},danger_color={76,91,106}}
  view:setColorStyles(config)
  local html=view.runes_content.message
  assert(html:find("color:#123456;background-color:#102030;font-weight:bold;text-decoration:underline;'>Empty",1,true))
  assert(html:find("color:#4C5B6A;'>Low",1,true))
  assert(html:find("color:#4C5B6A;'>19",1,true))
  eq(html:find("'>20</span>",1,true),nil)
  local echo,repaints=view.runes_content.echo,0
  function view.runes_content:echo(value) repaints=repaints+1; return echo(self,value) end
  view:setColorStyles(config); view:update(state); eq(repaints,0)
  view:setColorOptionsCallback(function(_,enabled) return enabled end)
  eq(view:selectColorOption("danger"),false)
  eq(view.runes_content.message:find("#4C5B6A",1,true),nil)
  assert(view.runes_content.message:find("#123456",1,true))
  eq(view:selectColorOption("danger"),true); eq(view.runes_content.message,html)
  view:setColorEnabled(false)
  eq(view.runes_content.message:find("#123456",1,true),nil)
  eq(view.runes_content.message:find("#4C5B6A",1,true),nil)
  eq(table.concat(runeContentLines(view),"\n"),plain)
  view:setColorEnabled(true); eq(view.runes_content.message,html)
  config.styles.damage.enabled=false; config.danger_enabled=false
  view:setColorStyles(config)
  eq(view.runes_content.message:find("#123456",1,true),nil)
  eq(view.runes_content.message:find("#4C5B6A",1,true),nil)
  eq(table.concat(runeContentLines(view),"\n"),plain)
end)

test("rune age advances on the existing clock, resets on equal confirmed counts and clears with the snapshot",function()
  local view=chatView(8,nil,nil,nil,nil,{combine_skills_runes=true,skills_runes_tab="runes"})
  view:applyLayout(require("layout").compute(1920,1080))
  local state=runeWidthState({{name="Force",remaining=1}})
  local original,now=os.time,1700000000
  local ok,err=pcall(function()
    os.time=function() return now end
    view:update(state); eq(runeContentLines(view)[1],"Runes  Weaves Remain")
    state.runes_read_at=now; view:update(state)
    eq(runeContentLines(view)[1],"Read <1m ago")
    local echo,repaints=view.runes_content.echo,0
    function view.runes_content:echo(value) repaints=repaints+1; return echo(self,value) end
    now=now+59; view:updateClock({}); eq(repaints,0)
    now=now+1; view:updateClock({}); eq(repaints,1); eq(runeContentLines(view)[1],"Read 1m ago")
    now=now+3600; view:updateClock({}); eq(runeContentLines(view)[1],"Read 1h 1m ago")
    view:setSkillsRunesTab("skills")
    now=now+86400; view:updateClock({}); eq(view.runes_content.visible,false)
    view:setSkillsRunesTab("runes"); eq(runeContentLines(view)[1],"Read 1d 1h ago")
    eq(state.runes_read_at,1700000000); eq(state.runes.items[1].remaining,1)
    state.runes_read_at=now; view:update(state); eq(runeContentLines(view)[1],"Read <1m ago")
    state.runes_read_at=now+1; view:update(state); eq(runeContentLines(view)[1],"Read time unknown")
    state.runes_read_at=nil; view:update(state); eq(runeContentLines(view)[1],"Runes  Weaves Remain")
    state.runes_read_at=now; state.runes.items={}; view:update(state); eq(#runeContentLines(view),1)
  end)
  os.time=original
  assert(ok,err)
end)

test("empty runes retain one complete aligned header row",function()
  local view=chatView(8); local layout=require("layout").compute(240,500)
  view:applyLayout(layout); view.right_list_tabs.runes.click()
  view:renderRunes({runes={items={}}})
  local lines=runeContentLines(view); eq(#lines,1); eq(lines[1],"Runes  Weaves Remain")
  eq(view.runes_content.width,math.max(view.list_viewport_width,20*view.list_character_width))
  eq(view.runes_content.height>=layout.list_row_height,true)
  eq(view.runes_content.parent,view.runes_output); eq(view.runes_content.fontSize,layout.list_font)
end)

test("long Rune rows overflow horizontally in narrow normal and compact layouts without shrinking fonts",function()
  local Layout=require("layout"); local name=string.rep("Long Rune ",30); local huge=string.rep("9",22)
  for _,size in ipairs({{900,700,"medium","tabbed"},{1400,1000,"wide","stacked"},{240,500,"compact","compact-tabs"}}) do
    local view=chatView(8); local layout=Layout.compute(size[1],size[2])
    local state=runeWidthState({{name=name,remaining=0},{name="Force",remaining=huge}})
    view.last_state=state; view:applyLayout(layout); view:update(state); view.right_list_tabs.runes.click()
    eq(layout.mode,size[3]); eq(layout.right_lists_mode,size[4])
    eq(view.runes.visible,true); eq(view.runes_output.visible,true); eq(view.runes_content.visible,true)
    eq(view.runes_output.kind,"scrollbox"); eq(view.runes_content.parent,view.runes_output)
    eq(view.runes_content.fontSize,layout.list_font); eq(view.runes_content.font,view.list_font_family)
    eq(view.runes_content.width,324*view.list_character_width)
    eq(view.runes_content.width>view.runes_output.width,true); eq(view.runes_horizontal_overflow,true)
    eq(view.runes_content.x,0); eq(view.runes_content.y,0)
    local lines=runeContentLines(view); eq(#lines,3)
    eq(lines[2]:sub(1,#name),name); eq(lines[2]:sub(-1),"0"); eq(lines[3]:sub(-22),huge)
    for _,line in ipairs(lines) do eq(#line,324) end
    assert(view.runes_content.message:find("white-space:nowrap",1,true))
    assert(view.runes_content.message:find("&nbsp;",1,true))
    local measuredWidth=view.runes_content:getSizeHint()
    eq(view.runes_content.width>=measuredWidth,true)
    eq(view.runes_output.height>=layout.list_row_height+layout.list_horizontal_scrollbar_height,true)
  end
end)

test("renderRunes expands and contracts aligned short long and empty rows without a layout refresh",function()
  local Layout=require("layout")
  for _,size in ipairs({{900,700},{1400,1000},{240,500}}) do
    local view=chatView(8); local layout=Layout.compute(size[1],size[2]); view:applyLayout(layout)
    view.right_list_tabs.runes.click()
    local state={runes={items={{name="Force",remaining=100}}}}
    view:renderRunes(state)
    local shortWidth=math.max(view.list_viewport_width,20*view.list_character_width)
    eq(view.runes_content.width,shortWidth)
    state.runes.items={{name="Translocation",remaining=100}}; view:renderRunes(state)
    eq(view.runes_content.width,28*view.list_character_width); eq(view.runes_content.width>shortWidth,true)
    eq(runeContentLines(view)[2],"Translocation"..string.rep(" ",12).."100")
    state.runes.items={{name="Force",remaining=100}}; view:renderRunes(state)
    eq(view.runes_content.width,shortWidth); eq(view.runes_content.message:find("Translocation",1,true),nil)
    state.runes.items={}; view:renderRunes(state)
    eq(view.runes_content.width,shortWidth); eq(view.runes_content.fontSize,layout.list_font)
    eq(runeContentLines(view)[1],"Runes  Weaves Remain")
  end
end)

test("count growth beyond the header expands every Rune row and shrinks after a count change",function()
  local view=chatView(8); view:applyLayout(require("layout").compute(240,500))
  view.right_list_tabs.runes.click()
  local items={{name="Force",remaining=0},{name="Ice",remaining=9}}
  view:renderRunes({runes={items=items}}); local shortWidth=view.runes_content.width
  items[2].remaining=string.rep("9",22); view:renderRunes({runes={items=items}})
  eq(view.runes_content.width,29*view.list_character_width); eq(view.runes_content.width>shortWidth,true)
  for _,line in ipairs(runeContentLines(view)) do eq(#line,29) end
  items[2].remaining=9; view:renderRunes({runes={items=items}})
  eq(view.runes_content.width,shortWidth); eq(#runeContentLines(view)[2],20)
end)

test("short to long Rune updates retain full width and normal font through narrow and compact resize",function()
  local Layout=require("layout"); local view=chatView(8)
  local state=runeWidthState({{name="Force",remaining=100}})
  view:applyLayout(Layout.compute(1920,1080)); view:update(state)
  state.runes.items={{name="Translocation",remaining=100}}; view:update(state)
  for _,size in ipairs({{900,700},{240,500},{1400,1000},{1920,1080},{900,1000}}) do
    local layout=Layout.compute(size[1],size[2]); view:applyLayout(layout); view.right_list_tabs.runes.click()
    eq(view.last_state,state); eq(state.runes.items[1].name,"Translocation"); eq(state.runes.items[1].remaining,100)
    eq(view.runes_content.width,math.max(view.list_viewport_width,28*view.list_character_width))
    eq(view.runes_horizontal_overflow,28*view.list_character_width>view.list_viewport_width)
    eq(view.runes_content.fontSize,layout.list_font); eq(view.runes_content.font,view.list_font_family)
    eq(runeContentLines(view)[2],"Translocation"..string.rep(" ",12).."100")
  end
  state.runes.items={{name="Force",remaining=100}}; view:update(state)
  eq(view.runes_content.width,math.max(view.list_viewport_width,20*view.list_character_width))
  eq(view.runes_content.message:find("Translocation",1,true),nil)
end)

test("Rune width uses visible text while names counts and control characters remain safe",function()
  local view=chatView(8); local layout=require("layout").compute(900,700); view:applyLayout(layout)
  local rune={name="Translocation<&>",remaining="100<&>"}; view:renderRunes({runes={items={rune}}})
  eq(View.runesRequiredColumns({rune}),31)
  eq(view.runes_content.width,math.max(view.list_viewport_width,31*view.list_character_width))
  assert(view.runes_content.message:find("Translocation&lt;&amp;&gt;",1,true))
  assert(view.runes_content.message:find("100&lt;&amp;&gt;",1,true))
  eq(view.runes_content.message:find("Translocation<&>",1,true),nil)
  eq(view.runes_content.message:find("100<&>",1,true),nil)
  eq(rune.name,"Translocation<&>"); eq(rune.remaining,"100<&>"); eq(view.runes_content.fontSize,layout.list_font)
  eq(#runeContentLines(view)[2],31)
  local controls={name="Ice\n\tPrison",remaining="0\r\n"}
  view:renderRunes({runes={items={controls}}})
  local lines=runeContentLines(view); eq(#lines,2); assert(lines[2]:find("Ice  Prison",1,true))
  eq(view.runes_content.message:find("\n",1,true),nil); eq(view.runes_content.message:find("\r",1,true),nil)
  eq(controls.name,"Ice\n\tPrison"); eq(controls.remaining,"0\r\n")
end)

test("Rune display preserves the parser's lowest first count and name sorting",function()
  local runes=assert(require("command_parser").parseRunes({
    "You have the following elemental runes available to you...",
    "Force - 100 weaves remain","Healing - 0 weaves remain",
    "Translocation - 7 weaves remain","Ice Prison - 7 weaves remain",">"}))
  local view=chatView(8); view:applyLayout(require("layout").compute(1920,1080))
  view:renderRunes({runes=runes})
  local lines=runeContentLines(view)
  for index,expected in ipairs({{"Healing",0},{"Ice Prison",7},{"Translocation",7},{"Force",100}}) do
    eq(runes.items[index].name,expected[1]); eq(runes.items[index].remaining,expected[2])
    eq(lines[index+1]:sub(1,#expected[1]),expected[1])
    local count=tostring(expected[2]); eq(lines[index+1]:sub(-#count),count)
  end
end)

test("scrollable list content uses resolved numeric widths",function()
  local view=chatView(); local layout=require("layout").compute(1920,1080); view:applyLayout(layout)
  local state={character={physical={}},attributes={},combat={},equipment={items={}},inventory={items={{name="One",weight=1}},total_weight=1},skills={items={{name="Biting",level=4,remain=10}}},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=1,maximum=1},psi={visible=false},web={visible=false},gold=0,silver=0,roundtime=0,position=0},room={players={},flags={},exits={}}}
  view:update(state)
  eq(type(view.inventory_content.width),"number"); eq(type(view.skills_content.width),"number")
  eq(view.inventory_content.width<view.inventory_output.width,true); eq(view.skills_content.width<view.skills_output.width,true)
  eq(view.inventory_content.raised,true); eq(view.skills_content.raised,true)
end)
test("narrow list panes preserve readable fonts and overflow horizontally",function()
  local view=chatView(7); local layout=require("layout").compute(1000,900); view:applyLayout(layout)
  eq(view.inventory_content.fontSize,layout.list_font); eq(view.skills_content.fontSize,layout.list_font)
  eq(view.inventory_content.width>view.inventory_output.width,true)
  eq(view.skill_name_width,20); eq(view.skill_level_width>=3,true); eq(view.skill_use_width>=4,true)
  eq(view.inventory_output.height>=layout.list_viewport_height+layout.list_horizontal_scrollbar_height,true)
  eq(view.inventory_content.height,view.inventory_output.height)
  view.right_list_tabs.skills.click(); eq(view.skills.visible,true); eq(view.inventory.visible,false)
  eq(view.skills_content.width>view.skills_output.width,true)
  eq(view.skills_output.height>=layout.list_viewport_height+layout.list_horizontal_scrollbar_height,true)
  eq(view.skills_content.height,view.skills_output.height)
end)
test("multiview panes retain all Combat fields and top-aligned readable scrollable lists",function()
  local Layout=require("layout")
  local state={character={full_name="Test",physical={}},attributes={},combat={body_armor=100,stance="Aggressive",or_rating=125,dr=315},equipment={items={}},inventory={items={{name="Torch",weight=.1}}},runes={items={{name="Force",remaining=10}}},skills={items={{name="Biting",level=4,remain=105}}},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=25.7,maximum=255,percent=10.1},psi={visible=false},web={visible=false},gold=12345,silver=98765,roundtime=12,position=-1,standing=true},room={name="Room",players={},flags={},exits={}}}
  for _,width in ipairs({800,900,960,1000,1075,1100}) do
    for _,height in ipairs({600,1000}) do
      local view=chatView(8); local layout=Layout.compute(width,height)
      view.last_state=state; view:applyLayout(layout); view:update(state)
      eq(layout.details_columns,1); eq(view.details.visible,true)
      eq(view.details.message:find("<table",1,true),nil)
      for _,value in ipairs({"100%","Aggressive","125","315","12","-1","Standing"}) do assert(view.details.message:find(value,1,true),value) end
      eq(view.right_list_tabs.inventory.y,layout.header_height+layout.panel_padding)
      eq(view.details.y,view.identity.y+view.identity.height+10)
      eq(view.details.x,layout.details_inset); eq(view.details.width+layout.details_inset*2,layout.left)
      assert(view.details.style:find("qproperty-alignment: 'AlignTop | AlignLeft'",1,true))
      for _,key in ipairs({"inventory","runes","skills"}) do
        view.right_list_tabs[key].click()
        local card,output,content=view[key],view[key.."_output"],view[key.."_content"]
        eq(card.visible,true); eq(output.visible,true); eq(content.visible,true)
        eq(content.fontSize,13); eq(view.list_measure.fontSize,content.fontSize)
        assert(content.style:find("qproperty-alignment: 'AlignTop | AlignLeft'",1,true))
        eq(content.x,0); eq(content.y,0); eq(content.width>output.width,true)
        eq(output.height>=layout.list_row_height+layout.list_horizontal_scrollbar_height,true)
        eq(output.y+output.height<=card.y+card.height,true)
        eq(card.y+card.height<=height-12,true)
        if key=="inventory" then
          eq(output.y+output.height<=view.inventory_footer.y,true)
          for _,value in ipairs({"12345gp","98765sp","25.7","255","10.1%"}) do assert(view.inventory_footer.message:find(value,1,true),value) end
        end
      end
      -- Resize alone must repaint the Combat structure without waiting for GMCP.
      view:applyLayout(Layout.compute(1920,1080)); eq(view.layout.details_columns,2)
      assert(view.details.message:find("<table",1,true))
      view:applyLayout(Layout.compute(width,height)); eq(view.layout.details_columns,1)
      eq(view.details.message:find("<table",1,true),nil)
      assert(view.inventory_content.style:find("AlignTop | AlignLeft",1,true))
    end
  end
end)
test("map settings toolbar label remains bounded at the medium breakpoint",function()
  local layout=require("layout").compute(1000,700); local view=chatView(7)
  view:applyLayout(layout)
  eq(view.map_clear_all.visible,true)
  eq(view.map_clear_all.message:find("MAP SETTINGS",1,true)~=nil,true)
  view:setMapClearPending(true)
  eq(view.map_clear_all.message:find("MAP SETTINGS",1,true)~=nil,true)
  eq(view.map_zoom_in.x+view.map_zoom_in.width<=view.map_clear_all.x,true)
end)
test("map settings popup is responsive and submits transition choices",function()
  local view=chatView(); local received; view:setMapSettingsCallback(function(values) received=values; return true,nil,values end)
  assert(view:showMapSettings({enabled=true,minimum_height=90,height_percent=.4,maximum_height=380,zoom_step=2.5,zoom_min=3,zoom_max=60,walk_timeout=12,special_timeout=12,transition_submaps={gate=true,portal=false,door=true,arch=true,path=true,other=true}}))
  view:applyLayout(require("layout").compute(1000,700)); eq(view.map_settings_panel.visible,true); eq(view.map_settings_panel.x>=0,true); eq(view.map_settings_panel.x+view.map_settings_panel.width<=1000,true)
  eq(view.map_settings_draft.portal,false); view.map_settings_fields.minimum_height.input.text="120"; assert(view:saveMapSettings()); eq(received.minimum_height,"120"); eq(received.transition_submaps.portal,false); eq(view.map_settings_visible,false)
end)
test("map settings treat every missing submap choice as off",function()
  local view=chatView(); view:showMapSettings({transition_submaps={}})
  assert(view.map_settings_status.message:find("Solid: directions. Dotted: special exits.",1,true))
  local values=view:mapSettingsValues()
  for _,key in ipairs({"gate","portal","door","arch","path","other"}) do eq(view.map_settings_draft[key],false); eq(values.transition_submaps[key],false) end
end)
test("map naming buttons apply names and show the native mapper label",function()
  local view=chatView(); local calls={}
  view:setMapSettingsActionCallback(function(action,value)
    calls[#calls+1]=action..":"..value
    if action=="rename_area" then return value,"Spur" end
    return value,"Spur - Town Square Center Area"
  end)
  assert(view:showMapSettings({current_area_name="",current_subarea_name="",transition_submaps={}}))
  view.map_settings_area_name.text="Spur"; assert(view.map_settings_rename_area.click())
  eq(calls[1],"rename_area:Spur"); eq(view.map_settings_draft.current_area_name,"Spur")
  eq(view.map_settings_status.message:find("Saved map name: Spur",1,true)~=nil,true)
  view.map_settings_subarea_name.text="Town Square Center Area"; assert(view.map_settings_rename_subarea.click())
  eq(calls[2],"rename_subarea:Town Square Center Area")
  eq(view.map_settings_status.message:find("Spur - Town Square Center Area",1,true)~=nil,true)
end)
test("saving map settings applies changed area and subarea names first",function()
  local view=chatView(); local calls={}
  view:setMapSettingsActionCallback(function(action,value)
    calls[#calls+1]=action
    return value,action=="rename_area" and "Spur" or "Spur - Town Square Center Area"
  end)
  view:setMapSettingsCallback(function(values) calls[#calls+1]="save"; return true,nil,values end)
  assert(view:showMapSettings({current_area_name="Old",current_subarea_name="Old Center",transition_submaps={}}))
  view.map_settings_area_name.text="Spur"; view.map_settings_subarea_name.text="Town Square Center Area"
  assert(view:saveMapSettings())
  eq(table.concat(calls,","),"rename_area,rename_subarea,save")
  eq(view.map_settings_visible,false)
end)
test("skill viewport uses live geometry with a conservative scrollbar reservation",function()
  local view=chatView(7); local layout=require("layout").compute(1920,1080); view:applyLayout(layout)
  eq(view.list_resolved_scrollbar_width>=18,true)
  eq(view.list_content_width,math.max(view.skills_output:get_width()-view.list_resolved_scrollbar_width,29*view.list_character_width))
  local header=View.skillHeader(view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width)
  local row=View.skillLine({name="Identify Armor Quality",level=30,remain=7},view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width)
  eq(#header*view.list_character_width<=view.list_content_width,true)
  eq(#row*view.list_character_width<=view.list_content_width,true)
end)
test("failed glyph measurement uses a conservative skill width",function()
  local view=chatView(7,32,true); local layout=require("layout").compute(1920,1080); view:applyLayout(layout)
  eq(view.list_character_width>=layout.list_font,true)
  local header=View.skillHeader(view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width)
  local row=View.skillLine({name="Identify Armor Quality",level=30,remain=7},view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width)
  eq(#header*view.list_character_width<=view.list_content_width,true)
  eq(#row*view.list_character_width<=view.list_content_width,true)
end)
test("measured fixed-width skill columns fit before scaled scrollbars",function()
  local cases={
    {1000,900,6,24},
    {1000,900,7,24},
    {1000,900,8},
    {1000,900,10},
    {1000,900,12},
    {1024,768,6,24},
    {1200,800,7,24},
    {1366,768,8,24},
    {1920,1080,10,24},
    {1920,1080,12,40},
  }
  for _,case in ipairs(cases) do
    local width,height,glyph,scrollbar=case[1],case[2],case[3],case[4]
    local view=chatView(glyph); view.list_scrollbar_width=scrollbar
    local layout=require("layout").compute(width,height); view:applyLayout(layout)
    if layout.right_lists_mode=="tabbed" then view.right_list_tabs.skills.click() end
    local header=View.skillHeader(view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width)
    local row=View.skillLine({name=string.rep("Wide Skill ",5),level=30,remain=7},view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width)
    eq(view.list_character_width,glyph)
    eq(view.list_content_width,math.max(view.skills_output.width-view.list_resolved_scrollbar_width,29*glyph))
    eq(#header*glyph<=view.list_content_width,true)
    eq(#row*glyph<=view.list_content_width,true)
    local levelColumn=row:find("30",1,true)-1
    local usesColumn=row:find("7",levelColumn+3,true)-1
    eq(header:sub(levelColumn+1,levelColumn+3):match("%S")~=nil,true)
    eq(header:sub(usesColumn+1,usesColumn+4):match("%S")~=nil,true)
    eq(header:sub(1,view.skill_name_width):match("%S")~=nil,true)
  end
end)

test("scrollable cards render every inventory item and every ranked skill",function()
  local view=chatView(); local layout=require("layout").compute(1920,800); view:applyLayout(layout)
  local items,skills={},{}; for i=1,12 do items[i]={name="Item "..i,weight=i}; skills[i]={name="Skill "..i,level=20-i,remain=i} end
  view:update({character={full_name="Test",race="Monitanian",class="Fighter",alignment="entropy",physical={}},attributes={},combat={},equipment={items={}},inventory={items=items,total_weight=78},skills={items=skills},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=1,maximum=1},psi={visible=false},web={visible=false},gold=2,silver=3,roundtime=0,position=0,weapon_readied=false,shield_readied=false},room={name="Room",num=1,area=1,environment="Plain",players={},flags={},exits={}}})
  eq(view.inventory_content.message:find("Item 12",1,true)~=nil,true); eq(view.skills_content.message:find("Skill&nbsp;12",1,true)~=nil,true)
  eq(view.inventory_content.height>=view.list_row_height*12,true); eq(view.skills_content.height>=view.list_row_height*12,true); eq(view.inventory_content.height>view.inventory_output.height,true); eq(view.skills_content.height>view.skills_output.height,true); eq(view.inventory_footer.message:find("2gp",1,true)~=nil,true)
  eq(view.skills_content.message:find("white-space:pre",1,true),nil); eq(view.skills_content.message:find("&nbsp;",1,true)~=nil,true)
  local resized=require("layout").compute(1200,800); view:applyLayout(resized)
  eq(view.inventory_content.height>=view.list_row_height*12,true); if resized.right_lists_mode=="tabbed" then view.right_list_tabs.skills.click() end; eq(view.skills_content.height>=view.list_row_height*12,true)
end)

test("unchanged HUD refreshes preserve inventory and skill scroll positions",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080))
  local state={character={full_name="Test",race="M",class="F",alignment="e",physical={}},attributes={},combat={},equipment={items={}},inventory={items={{name="One",weight=1}},total_weight=1},skills={items={{name="Biting",level=4,remain=10}}},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=1,maximum=1},psi={visible=false},web={visible=false},gold=0,silver=0,roundtime=0,position=0},room={name="R",players={},flags={},exits={}}}
  view:update(state); local inventoryMessage=view.inventory_content.message; local skillMessage=view.skills_content.message
  view:update(state); eq(view.inventory_content.message,inventoryMessage); eq(view.skills_content.message,skillMessage)
  state.skills.items={{name="Clawing",level=5,remain=2}}; view:update(state); eq(view.skills_content.message:find("Clawing",1,true)~=nil,true)
end)

test("inventory refresh redraws when only equipment location changes",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080))
  view:selectInventorySection("equipped")
  local item={name="One",weight=1,section="equipped"}
  local state={inventory={items={item}},vitals={gold=0,silver=0,carry={current=1,maximum=10,percent=10}}}
  view:renderInventory(state); local initial=view.inventory_signature
  eq(view.inventory_content.message:find("right hand",1,true),nil)
  item.location="right hand"; view:renderInventory(state)
  assert(view.inventory_signature~=initial); assert(view.inventory_content.message:find("right hand",1,true))
  item.location="left hand"; view:renderInventory(state)
  assert(view.inventory_content.message:find("left hand",1,true)); eq(view.inventory_content.message:find("right hand",1,true),nil)
end)
test("right rail starts with inventory and keeps runes and skills separate from left Combat",function()
  for _,size in ipairs({{1920,1080},{1200,800},{1200,650}}) do
    local layout=require("layout").compute(size[1],size[2]); local view=chatView(); view.last_state={vitals={psi={visible=false},web={visible=false}},equipment={items={}}}; view:applyLayout(layout)
    if view.inventory.visible and view.skills.visible then
      eq(view.runes.visible,true); eq(view.runes_output.visible,true)
      eq(view.details.visible,true); eq(view.inventory.y,layout.header_height+layout.panel_padding)
      eq(view.inventory.y+view.inventory.height<=view.runes.y,true)
      local inventory_runes_gap=view.runes.y-(view.inventory.y+view.inventory.height); eq(inventory_runes_gap>=0,true); eq(inventory_runes_gap<=12,true)
      eq(view.runes.y+view.runes.height<=view.skills.y,true)
      eq(view.skills.y+view.skills.height<=layout.window_height-12,true)
    else
      eq(view.skills.visible,false)
      if view.inventory.visible then eq(view.inventory.y+view.inventory.height<=layout.window_height-12,true) end
    end
  end
end)

test("movement buttons render only when enabled and restore current exits on layout changes",function()
  local Layout=require("layout"); local view=chatView()
  local function visible(expected)
    eq(view.compass_area.visible,expected); eq(view.compass_center.visible,expected); eq(view.utility_area.visible,expected)
    for _,entry in ipairs(view.direction_buttons) do eq(entry.label.visible,expected) end
    for _,entry in ipairs(view.utility_buttons) do eq(entry.label.visible,expected) end
  end
  visible(false)
  view.last_state={vitals={psi={},web={}},room={exits={"north","e"}}}
  view:applyLayout(Layout.compute(1366,768)); visible(false)
  eq(view.direction_buttons[1].label.message,nil); eq(view.utility_buttons[1].label.message,nil)
  eq(view.compass_center.message,nil)
  local enabled={movement_buttons=true}
  view:applyLayout(Layout.compute(1366,768,nil,nil,nil,enabled)); visible(true)
  eq(view.exit_available.north,true); eq(view.exit_available.east,true); eq(view.exit_available.south,false)
  assert(view.compass_center.message:find("◆",1,true))
  for i,label in ipairs({"NW","N","NE","W","E","SW","S","SE"}) do
    assert(view.direction_buttons[i].label.message:find(">"..label.."<",1,true))
  end
  for i,label in ipairs({"GO PORTAL","GO DOOR","GO GATE","GO ARCH"}) do
    assert(view.utility_buttons[i].label.message:find(label,1,true))
  end
  view:applyLayout(Layout.compute(1366,768,nil,nil,nil,{movement_buttons=false})); visible(false)
  view.last_state.room.exits={"s"}
  view:applyLayout(Layout.compute(760,700,nil,nil,nil,enabled)); visible(false)
  eq(view.details.visible,false); eq(view.room.visible,false)
  view:applyLayout(Layout.compute(1280,720,nil,nil,nil,enabled)); visible(true)
  eq(view.exit_available.north,false); eq(view.exit_available.south,true)
  view:applyLayout(Layout.compute(960,150,nil,nil,nil,enabled)); visible(false)
  eq(view.right.visible,false); eq(view.right_bg.visible,false); eq(view.room.visible,false)
  view:applyLayout(Layout.compute(1920,1080)); visible(false)
  eq(view.right_bg.visible,true); eq(view.room.visible,true)
end)

test("native mapper is embedded immediately above the enabled compass",function()
  local layout=require("layout").compute(1920,1080,nil,nil,nil,{movement_buttons=true}); local view=chatView(); view:applyLayout(layout)
  eq(view.mapper_frame~=nil,true); eq(view.mapper~=nil,true)
  eq(view.mapper.parent,view.mapper_frame); eq(view.mapper_frame.visible,true)
  eq(view.mapper_frame.y+view.mapper_frame.height+layout.lower_mapper_gap,view.compass_area.y)
  eq(view.mapper.raised,true); eq(view.compass_area.raised,true)
end)

test("vitals span the center bottom and carry is not a gauge",function()
  local layout=require("layout").compute(1920,1080); local view=chatView()
  view.last_state={vitals={psi={visible=true},web={visible=false}},equipment={items={}}}
  view:applyLayout(layout)
  eq(view.vitals_right~=nil,true)
  eq(view.hp.parent,view.vitals_right); eq(view.fatigue.parent,view.vitals_right); eq(view.psi.parent,view.vitals_right)
  eq(view.vitals_right.x,layout.console_left); eq(view.vitals_right.width,layout.console_width)
  eq(view.vitals_right.y,"100%-"..layout.bottom); eq(view.vitals_right.height,layout.vitals_strip_height); eq(view.carry.visible,false)
  eq(view.hp.y+view.hp.height,layout.vitals_strip_height)
  eq(view.mapper_frame.height>=300,true)
  eq(view.room.y,layout.lower_panel_padding)
end)

test("standard Mudlet dev map collapses the floor buttons and keeps the area picker and zoom",function()
  local settings=chatView().settings
  settings.developer_build=12; settings.world_map=true
  local previous,style,native=Geyser,setProfileStyleSheet,setMapFloorControlsVisible
  local applied
  Geyser=fakeGeyser()
  setMapFloorControlsVisible=nil
  setProfileStyleSheet=function(css) applied=css end
  local ok,err=pcall(function()
    local view=View.new(settings)
    view:applyLayout(require("layout").compute(1920,1080))
    assert(applied:find("#widget_panControls",1,true))
    assert(applied:find("#toolButton_shiftZup",1,true) and applied:find("#toolButton_shiftZdown",1,true))
    assert(not applied:find("showArea",1,true))
    assert(view.map_zoom_in.visible and view.map_zoom_out.visible)
    for _,size in ipairs({{800,800},{960,760},{1280,720},{1366,768},{1920,1080}}) do
      local layout=require("layout").compute(size[1],size[2],nil,nil,nil,{side_text_scale=1.2})
      view:applyLayout(layout)
      local edge=0
      for _,button in ipairs({view.map_zoom_out,view.map_center,view.map_zoom_in,view.map_change,
          view.map_large,view.map_large_zoom_out,view.map_large_zoom_in,view.map_clear_all}) do
        assert(button.visible and button.x>=edge and button.width>0)
        edge=button.x+button.width
        assert(button.y+button.height<=view.mapper.y)
      end
      assert(edge<=layout.left-2*layout.lower_panel_padding)
      if size[1]>=1280 then assert(view.world_size and view.world_size.height>=56) end
    end
    view:delete()
    eq(applied,"")
  end)
  Geyser,setProfileStyleSheet,setMapFloorControlsVisible=previous,style,native
  assert(ok,err)
end)

test("mapper owns visible minus center and plus controls without covering compass",function()
  local view=chatView(); local layout=require("layout").compute(1920,1080); view:applyLayout(layout)
  eq(view.map_zoom_out.visible,true); eq(view.map_center.visible,true); eq(view.map_zoom_in.visible,true)
  eq(view.map_zoom_in.parent,view.mapper_frame)
  eq(view.map_zoom_in.y+view.map_zoom_in.height<=view.mapper_frame.height,true)
  eq(view.mapper.y>=layout.lower_mapper_toolbar_height,true)
  eq(view.map_zoom_out.tooltip~=nil,true); eq(view.map_center.tooltip~=nil,true); eq(view.map_zoom_in.tooltip~=nil,true)
end)

test("zoom buttons invoke visual actions",function()
  local view=chatView(); local calls={}; view:setMapZoomCallback(function(action) calls[#calls+1]=action end)
  view.map_zoom_in.click(); view.map_zoom_out.click(); view.map_center.click()
  eq(table.concat(calls,","),"larger,smaller,center")
end)
test("mapper owns a top-right map settings button",function()
  local layout=require("layout").compute(1920,1080); local view=chatView(); local calls=0
  view:setMapClearAllCallback(function() calls=calls+1 end); view:applyLayout(layout)
  eq(view.map_clear_all.visible,true); eq(view.map_clear_all.x+view.map_clear_all.width<=layout.left-2*layout.lower_panel_padding,true)
  eq(view.map_clear_all.tooltip,"Open Map Settings")
  view.map_clear_all.click(); eq(calls,1)
  view:setMapClearPending(true); eq(view.map_clear_all.message:find("MAP SETTINGS",1,true)~=nil,true)
end)

test("repeated mapper resize reuses controls and callbacks while hidden layouts hide them",function()
  local Layout=require("layout"); local view=chatView(); local calls=0
  view:setMapZoomCallback(function() calls=calls+1 end)
  local zoomOut,center,zoomIn=view.map_zoom_out,view.map_center,view.map_zoom_in
  for _,size in ipairs({{1920,1080},{1200,800},{1200,650},{1000,650},{1920,1080}}) do view:applyLayout(Layout.compute(size[1],size[2])) end
  eq(view.map_zoom_out,zoomOut); eq(view.map_center,center); eq(view.map_zoom_in,zoomIn)
  view.map_zoom_in.click(); eq(calls,1)
  view:applyLayout(Layout.compute(760,700))
  eq(view.map_zoom_out.visible,false); eq(view.map_center.visible,false); eq(view.map_zoom_in.visible,false)
end)

test("responsive mapper survives short layouts and hides cleanly in compact mode",function()
  local Layout=require("layout"); local view=chatView()
  for _,size in ipairs({{1200,800},{1200,650},{1000,650},{1399,550},{1400,550}}) do
    local layout=Layout.compute(size[1],size[2]); view:applyLayout(layout)
    eq(view.mapper_frame.visible,true); eq(view.mapper_frame.height>=90,true)
    eq(view.utility_area.visible,false); eq(view.compass_area.visible,false)
    eq(view.mapper_frame.y+view.mapper_frame.height+layout.lower_roundtime_gap,view.roundtime_bar.y)
  end
  view:applyLayout(Layout.compute(760,700))
  eq(view.mapper_frame.visible,false); eq(view.mapper.visible,false)
  eq(view.map_zoom_out.visible,false); eq(view.map_center.visible,false); eq(view.map_zoom_in.visible,false)
end)

test("roundtime progress bar remains visible and empty when ready",function()
  local Layout=require("layout"); local layout=Layout.compute(1920,1080,nil,nil,nil,{movement_buttons=true}); local view=chatView(); view:applyLayout(layout)
  eq(view.roundtime_bar.visible,true); eq(view.roundtime_bar.value[1],0); eq(view.roundtime_bar.value[3],"Roundtime  READY")
  eq(view:updateRoundtime(8,8),true); eq(view.roundtime_bar.visible,true); eq(view.roundtime_bar.value[1],8); eq(view.roundtime_bar.value[2],8)
  eq(view.roundtime_bar.value[3],"Roundtime  8s"); eq(view.utility_area.y+view.utility_area.height+layout.lower_roundtime_gap,view.roundtime_bar.y)
  local consoleWidth=layout.console_width; local bottom=layout.bottom
  view:updateRoundtime(4,8); eq(view.roundtime_bar.value[1],4); eq(view.roundtime_bar.value[2],8)
  eq(layout.console_width,consoleWidth); eq(layout.bottom,bottom)
  eq(view:updateRoundtime(0,8),false); eq(view.roundtime_bar.visible,true); eq(view.roundtime_bar.value[1],0); eq(view.roundtime_bar.value[2],1); eq(view.roundtime_bar.value[3],"Roundtime  READY")
  eq(view.utility_area.y+view.utility_area.height+layout.lower_roundtime_gap,view.roundtime_bar.y)
end)

test("roundtime bar stays hidden in compact mode",function()
  local Layout=require("layout"); local view=chatView(); view:updateRoundtime(5,5); view:applyLayout(Layout.compute(760,700)); eq(view.roundtime_bar.visible,false)
end)

test("short layouts keep center vitals separate from the mapper",function()
  local layout=require("layout").compute(1200,650); local view=chatView()
  view.last_state={vitals={psi={visible=true},web={visible=true}},equipment={items={}}}
  view:applyLayout(layout)
  eq(view.hp.parent,view.vitals_right); eq(view.vitals_right.x,layout.console_left); eq(view.vitals_right.width,layout.console_width)
  if view.room.visible then eq(view.room.y+view.room.height<=view.mapper_frame.y,true) end
end)

test("compact PSI and Web use two readable rows while ordinary vitals use one",function()
  local Layout=require("layout")
  local ordinary=Layout.compute(600,700,nil,nil,{psi={visible=false},web={visible=false}})
  local both=Layout.compute(600,700,nil,nil,{psi={visible=true},web={visible=true}})
  eq(ordinary.vitals_strip_rows,1); eq(both.vitals_strip_rows,2); eq(both.bottom>ordinary.bottom,true)
  local view=chatView(); view.last_state={vitals={psi={visible=true},web={visible=true}},equipment={items={}}}; view:applyLayout(both)
  eq(view.hp.y,view.fatigue.y); eq(view.psi.y,view.web.y); eq(view.psi.y>view.hp.y,true)
  eq(view.web.x+view.web.width<=view.vitals_right.width,true)
end)

test("short rails preserve left Combat and right scrollable lists",function()
  local layout=require("layout").compute(1200,600); local view=chatView()
  view.last_state={vitals={psi={visible=false},web={visible=false}},equipment={items={}}}
  view:applyLayout(layout)
  eq(view.inventory.visible,true)
  eq(view.details.visible,true); eq(view.details.x+view.details.width<=layout.left,true)
  eq(view.right_list_tabs.inventory.y,layout.header_height+layout.panel_padding)
  eq(view.right_list_tabs.skills.visible,true); view.right_list_tabs.skills.click(); eq(view.skills.visible,true); eq(view.skills_output.visible,true); eq(view.inventory.visible,false)
  eq(view.inventory.y+view.inventory.height<=layout.window_height-12,true)
end)
test("short desktop windows retain every list behind readable tabs",function()
  for _,size in ipairs({{800,600},{1000,600},{1200,600},{1400,600}}) do
    local layout=require("layout").compute(size[1],size[2]); local view=chatView(7)
    view.last_state={vitals={psi={visible=false},web={visible=false}},equipment={items={}},inventory={items={}},runes={items={}},skills={items={}}}
    view:applyLayout(layout)
    eq(layout.right_lists_mode,"tabbed"); eq(view.inventory.visible,true); eq(view.inventory_output.visible,true)
    if size[1]==800 then eq(view.right_list_tabs.inventory.message:find("INV",1,true)~=nil,true); eq(view.right_list_tabs.runes.message:find("RUN",1,true)~=nil,true); eq(view.right_list_tabs.skills.message:find("SKL",1,true)~=nil,true) end
    for _,key in ipairs({"runes","skills","inventory"}) do view.right_list_tabs[key].click(); eq(view[key].visible,true); eq(view[key.."_output"].visible,true); eq(view[key].y+view[key].height<=layout.window_height-12,true) end
  end
end)
test("compact windows retain scrollable inventory runes and skills above the chatbox",function()
  for _,size in ipairs({{799,600},{760,700},{400,300},{320,260}}) do
    local layout=require("layout").compute(size[1],size[2]); local view=chatView(7)
    view.last_state={character={full_name="Test",race="Human",class="Fighter",physical={}},clock={},attributes={},combat={},needs={},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},gold=3,silver=9,carry={current=12,maximum=100,percent=12},roundtime=0,position=0,psi={visible=false},web={visible=false}},equipment={items={}},inventory={items={{name="Torch",weight=.1}}},runes={items={{name="Force",remaining=10}}},skills={items={{name="Biting",level=4,remain=105}}},room={name="Room",num=1,area=1,environment="Test",players={},flags={},exits={"north"}}}
    view:applyLayout(layout); view:update(view.last_state)
    eq(layout.right_lists_mode,"compact-tabs"); eq(view.right_list_tabs.inventory.visible,true); eq(view.inventory.visible,true); eq(view.inventory_output.visible,true); eq(view.inventory.y+view.inventory.height<=layout.header_height,true)
    for _,key in ipairs({"runes","skills","inventory"}) do view.right_list_tabs[key].click(); eq(view[key].visible,true); eq(view[key.."_output"].visible,true); eq(view[key].y+view[key].height<=layout.header_height,true) end
  end
end)
test("tiny compact layouts never overlap inventory and wealth when extra vitals are visible",function()
  local state={character={full_name="Test",race="Arachnian",class="Psion",physical={}},clock={},attributes={},combat={},needs={},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},gold=3,silver=9,carry={current=12,maximum=100,percent=12},roundtime=0,position=0,psi={visible=true,current=1,maximum=1},web={visible=true,current=1,maximum=1}},equipment={items={}},inventory={items={{name="Torch",weight=.1}}},runes={items={}},skills={items={}},room={name="Room",num=1,area=1,environment="Test",players={},flags={},exits={}}}
  for _,size in ipairs({{400,300},{320,260}}) do
    local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals); local view=chatView(7); view.last_state=state; view:applyLayout(layout); view:update(state)
    eq(layout.console_remainder>=60,true)
    eq(view.right_list_tabs.inventory.visible,true); eq(view.inventory.visible,true); eq(view.inventory_output.visible,true)
    eq(view.inventory_output.y+view.inventory_output.height<=view.inventory.y+view.inventory.height,true)
    if view.inventory_footer.visible then eq(view.inventory_output.y+view.inventory_output.height<=view.inventory_footer.y,true) end
    for _,key in ipairs({"runes","skills","inventory"}) do view.right_list_tabs[key].click(); eq(view[key].visible,true); eq(view[key.."_output"].visible,true); eq(view[key.."_output"].height>=layout.list_row_height,true); eq(view[key.."_output"].y+view[key.."_output"].height<=view[key].y+view[key].height,true) end
    if layout.compact_minimal_header then eq(view.clock_header.visible,false); eq(view.attribute_strip.visible,false); eq(view.color_toggle.visible,true) end
  end
end)
test("large HUD text keeps the inventory viewport above its wrapped footer and redraws on resize",function()
  local View=require("view"); local Layout=require("layout"); local view=chatView(7)
  local state={character={full_name="Test",physical={}},attributes={},combat={},equipment={items={}},inventory={items={{name="A very long carried item name",weight=12.3}}},runes={items={}},skills={items={}},vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=174.4,maximum=354,percent=49.3},psi={visible=false},web={visible=false},gold=12345,silver=98765,roundtime=0,position=0},room={name="R",players={},flags={},exits={}}}
  view:applyLayout(Layout.compute(1920,1080,nil,nil,state.vitals,{side_text_scale=1.1})); view:update(state); local wide=view.inventory_footer.message
  view:applyLayout(Layout.compute(1000,600,nil,nil,state.vitals,{side_text_scale=1.1})); eq(view.inventory.visible,true)
  eq(view.inventory_output.y+view.inventory_output.height<=view.inventory_footer.y,true)
  local lines=View.inventoryFooterLines(state.vitals,view.settings.theme,view.inventory_footer_capacity)
  eq(view.inventory_footer_rows,#lines); eq(view.inventory_footer.message,table.concat(lines,"<br>")); eq(view.inventory_footer.message~=wide,true)
end)

local function shortPaneInventoryState(count)
  local items={}; for index=1,count do items[index]={name="A long carried item name "..index,weight=12.3} end
  return {character={full_name="Test",physical={}},attributes={},combat={},equipment={items={}},inventory={items=items},runes={items={}},skills={items={}},
    vitals={hp={current=1,maximum=1},fatigue={current=1,maximum=1},carry={current=174.4,maximum=354,percent=49.3},psi={visible=false},web={visible=false},gold=12345,silver=98765,roundtime=0,position=0},
    room={name="R",players={},flags={},exits={}}}
end
local function assertInventoryRowFits(view,layout)
  local output=view.inventory_output
  local scrollbar=view.inventory_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
  eq(output.visible,true); eq(output.height>=layout.list_row_height+scrollbar,true)
  eq(output.y>=view.inventory.y,true); eq(output.y+output.height<=view.inventory.y+view.inventory.height,true)
  eq(view.inventory_content.width>=view.list_viewport_width,true)
  eq(view.inventory_content.fontSize,layout.list_font)
  if view.inventory_footer_scrolling then
    local footer=view.inventory_scroll_footer
    eq(view.inventory_footer.visible,false); eq(footer.visible,true); eq(footer.parent,output)
    eq(footer.fontSize,layout.list_font+2)
    eq(footer.y>=view.inventory_content.y+view.inventory_content.height,true)
    eq(footer.x+footer.width<=output.width-view.list_resolved_scrollbar_width,true)
    -- Each footer line must fit above the horizontal scrollbar even when the
    -- footer as a whole needs vertical scrolling.
    eq(footer.height/view.inventory_footer_rows<=output.height-scrollbar,true)
    assert(footer.message:find("12345gp",1,true)); assert(footer.message:find("98765sp",1,true)); assert(footer.message:find("49.3%",1,true))
  else
    eq(view.inventory_scroll_footer.visible,false)
    eq(output.y+output.height<=view.inventory_footer.y,true)
  end
end
test("short MultiView panes keep a full inventory row and scrollbars at normal and large font sizes",function()
  local Layout=require("layout")
  for _,width in ipairs({800,960,1075}) do
    for _,scale in ipairs({1,1.1}) do
      for _,count in ipairs({0,1,40}) do
        local view=chatView(7,24); local state=shortPaneInventoryState(count)
        local layout=Layout.compute(width,500,nil,nil,state.vitals,{side_text_scale=scale})
        view:applyLayout(layout); view:update(state)
        eq(layout.list_font,scale==1 and 13 or 14)
        assertInventoryRowFits(view,layout)
        view:applyLayout(layout); view:renderInventory(state)
        assertInventoryRowFits(view,layout)
      end
    end
  end
end)
test("short Large inventory reduces only local vertical padding to fit item and footer rows",function()
  local Layout=require("layout"); local view=chatView(7,24); local state=shortPaneInventoryState(1)
  -- A 169px pane leaves a 48px inventory card after the header and tabs.
  for _,height in ipairs({169,261,169}) do
    local layout=Layout.compute(800,height,nil,nil,state.vitals,{side_text_scale=1.1})
    view:applyLayout(layout); view:update(state)
    local output,card=view.inventory_output,view.inventory
    eq(layout.list_padding,7); eq(layout.list_font,14); eq(view.inventory_content.fontSize,14)
    eq(view.inventory_scroll_footer.fontSize,16); eq(view.inventory_footer_scrolling,true)
    eq(output.height>=layout.list_row_height+layout.list_horizontal_scrollbar_height,true)
    eq(output.y+output.height<=card.y+card.height,true)
    assertInventoryRowFits(view,layout)
    if height==169 then
      eq(view.inventory_title.visible,false); eq(output.height,46)
      eq(output.y-card.y,1); eq(card.y+card.height-output.y-output.height,1)
    else
      eq(view.inventory_title.visible,true); eq(output.y-card.y,layout.list_padding+layout.list_row_height+4)
    end
    local outputHeight=output.height
    view.right_list_tabs.runes.click()
    local title_height=view.runes_title.visible and layout.list_row_height+4 or 0
    local runes_padding=layout.list_padding
    if not view.runes_title.visible then
      runes_padding=math.max(0,math.min(runes_padding,math.floor((view.runes.height-layout.list_row_height-layout.list_horizontal_scrollbar_height)/2)))
    end
    eq(view.runes_output.y-view.runes.y,runes_padding+title_height)
    eq(view.runes_output.height>=layout.list_row_height+layout.list_horizontal_scrollbar_height,true)
    eq(view.runes_output.y+view.runes_output.height<=view.runes.y+view.runes.height,true)
    view.right_list_tabs.inventory.click(); eq(view.inventory_output.height,outputHeight)
  end
end)
test("inventory footer changes between fixed and scrolling on height font and tab transitions",function()
  local Layout=require("layout"); local view=chatView(7,24); local state=shortPaneInventoryState(1)
  for _,size in ipairs({{800,261,1},{800,500,1},{800,261,1.1},{960,261,1},{1075,261,1.1},{1920,1080,1},{799,600,1},{800,261,1.1}}) do
    local layout=Layout.compute(size[1],size[2],nil,nil,state.vitals,{side_text_scale=size[3]})
    view:applyLayout(layout); view:update(state)
    if layout.mode=="compact" then
      eq(view.inventory_scroll_footer.visible,false); eq(view.inventory_footer_scrolling,false)
    else
      assertInventoryRowFits(view,layout)
      eq(view.inventory_footer_scrolling,size[2]==261)
      if layout.right_lists_mode=="tabbed" then
        for _,tab in ipairs({"runes","skills","inventory"}) do
          view.right_list_tabs[tab].click()
          if tab=="inventory" then assertInventoryRowFits(view,layout)
          else
            eq(view.inventory_scroll_footer.visible,false); eq(view.inventory_footer.visible,false)
            eq(view.inventory_scroll_footer.y,0); eq(view.inventory_scroll_footer.height,1)
          end
        end
      end
    end
  end
end)
test("scrolling inventory footer follows changing item counts and safely renders updated values",function()
  local Layout=require("layout"); local view=chatView(7,24)
  for _,count in ipairs({40,1,0,12}) do
    local state=shortPaneInventoryState(count)
    local layout=Layout.compute(800,261,nil,nil,state.vitals,{side_text_scale=1.1})
    view:applyLayout(layout); view:update(state); assertInventoryRowFits(view,layout)
    eq(view.inventory_content.height,math.max(1,count)*layout.list_row_height)
    if count==0 then assert(view.inventory_content.message:find("No carried items.",1,true)) end
    state.vitals.gold="<gold>"; state.vitals.carry.percent="<percent>"
    view:renderInventory(state)
    assert(view.inventory_scroll_footer.message:find("&lt;gold&gt;",1,true))
    assert(view.inventory_scroll_footer.message:find("&lt;percent&gt;",1,true))
    eq(view.inventory_scroll_footer.y,view.inventory_content.y+view.inventory_content.height+4)
  end
end)
test("refreshing a scrolling inventory never temporarily removes its footer scroll extent",function()
  local view=chatView(7,24); local state=shortPaneInventoryState(40)
  local layout=require("layout").compute(800,261,nil,nil,state.vitals,{side_text_scale=1.1})
  view:applyLayout(layout); view:update(state); eq(view.inventory_footer_scrolling,true)
  local footer=view.inventory_scroll_footer; local bottom=footer.y+footer.height
  local move,resize,hide=footer.move,footer.resize,footer.hide
  function footer:move(x,y) eq(y+self.height>=bottom,true); return move(self,x,y) end
  function footer:resize(width,height) eq(self.y+height>=bottom,true); return resize(self,width,height) end
  function footer:hide() error("visible footer removed during inventory refresh") end
  view:applyLayout(layout); view:update(state); assertInventoryRowFits(view,layout)
  footer.move=move; footer.resize=resize; footer.hide=hide
end)

local function inventoryTabsState(equippedCount,carriedCount)
  local state=shortPaneInventoryState(0)
  for index=1,equippedCount do
    state.inventory.items[#state.inventory.items+1]={name="Equipped item "..index,weight=index,section="equipped",location="right hand"}
  end
  for index=1,carriedCount do
    state.inventory.items[#state.inventory.items+1]={name="Carried item "..index,weight=index,section="carried"}
  end
  state.inventory.total_weight=120.5
  state.runes.items={{name="Force",remaining=62}}
  state.skills.items={{name="Biting",level=4,remain=105}}
  return state
end
local function assertInventorySectionControls(view)
  local inHeader=view.inventory_title.visible==true
  local buttons=inHeader and view.inventory_tabs or view.inventory_scroll_tabs
  local hidden=inHeader and view.inventory_scroll_tabs or view.inventory_tabs
  local parent=inHeader and view.inventory_title or view.inventory_output
  for _,key in ipairs({"equipped","carried","backpack","damaged","repair"}) do
    local button=buttons[key]
    eq(button.visible,true); eq(hidden[key].visible,false); eq(button.parent,parent)
    eq(button.x>=0,true); eq(button.width>0,true); eq(button.height>0,true)
    eq(button.x+button.width<=view.list_viewport_width,true)
    if inHeader then eq(button.y+button.height<=view.inventory_title.height,true)
    else eq(button.y+button.height<=view.inventory_content.y,true) end
  end
  eq(buttons.equipped.x+buttons.equipped.width<=buttons.carried.x,true)
  eq(buttons.carried.x+buttons.carried.width<=buttons.backpack.x,true)
  eq(buttons.backpack.x+buttons.backpack.width<=buttons.damaged.x,true)
  eq(buttons.damaged.x+buttons.damaged.width<=buttons.repair.x,true)
  return buttons
end

test("inventory damaged groups share the latest equipped and carried snapshot",function()
  local view=chatView();local state=inventoryTabsState(0,0)
  state.inventory.items={
    {name="A damaged leather mail",section="equipped"},
    {name="A broken simple wooden boomerang",section="carried"},
    {name="A damaged simple wooden boomerang",section="carried"},
    {name="A plain cotton shirt",section="equipped"},
  }
  view:applyLayout(require("layout").compute(1920,1080));view:update(state)
  eq(assertInventorySectionControls(view).damaged.click(),"damaged")
  local msg=view.inventory_content.message:gsub("<br>"," ")
  assert(msg:find("Damaged:",1,true)<msg:find("Damaged Leather Mail",1,true))
  assert(msg:find("Damaged Simple Wooden Boomerang",1,true)<msg:find("Broken:",1,true))
  assert(msg:find("Broken Simple Wooden Boomerang",1,true));assert(not msg:find("shirt"))
  state.inventory.items={state.inventory.items[2]};view:update(state)
  assert(not view.inventory_content.message:find("Damaged Simple"))
  assert(view.inventory_content.message:find("Broken Simple"))
  state.inventory.items={};view:update(state)
  eq(select(2,view.inventory_content.message:gsub("None","")),2)
end)
test("backpack and condition tabs show every copy, refresh independently and keep contents out of carried",function()
  local view=chatView(7,24);local state=inventoryTabsState(1,1)
  state.inventory.items={{name="An open large leather backpack",section="carried"},{name="A damaged belt",section="equipped"}}
  for _,size in ipairs({{1920,1080},{800,261},{1280,720}}) do
    local function content() return view.inventory_content.message:gsub("<br>"," "):gsub("<.->","") end
    state.inventory.backpack=nil
    view:applyLayout(require("layout").compute(size[1],size[2],nil,nil,state.vitals));view:update(state)
    local tabs=assertInventorySectionControls(view)
    eq(tabs.backpack.click(),"backpack");assert(content():find("Waiting"))
    state.inventory.backpack={items={{name="a damaged bone shield"},{name="a broken leather mail"},
      {name="a broken leather mail"},{name="a bright torch"}}}
    view:update(state)
    eq(select(2,content():gsub("broken leather mail","")),2);assert(content():find("bright torch"))
    eq(tabs.carried.click(),"carried");assert(not content():find("torch"))
    eq(tabs.damaged.click(),"damaged")
    local text=content()
    assert(text:find("Damaged Belt") and text:find("Damaged Bone Shield") and not text:find("torch"),text)
    eq(select(2,text:gsub("%[Backpack%]","")),3)
    state.inventory.backpack={items={}};view:update(state)
    assert(content():find("Damaged Belt") and not content():find("Backpack"))
    tabs.backpack.click();assert(content():find("Backpack is empty"))
  end
end)
test("inventory repair displays the local pickup, room and ready controls on wide and short panels",function()
  local view=chatView(7,24); local state=inventoryTabsState(2,3)
  local selected
  view:setOptionsActionCallback(function(action,item) eq(action,"repair_collected");selected=item end)
  local ticket={name="leather mail",shop="The Hammer and Anvil",room=1633,due=1798336598,ready=false}
  state.inventory.repairs={ticket,{name="iron shield",room=0,shop="",pending=true,due=12}}
  for _,size in ipairs({{1920,1080},{800,261},{1280,720}}) do
    view:applyLayout(require("layout").compute(size[1],size[2],nil,nil,state.vitals)); view:update(state)
    eq(assertInventorySectionControls(view).repair.click(),"repair")
    local a,b=view.repair_cards[1],view.repair_cards[2]
    eq(a.body.visible,true);eq(a.button.visible,false);eq(b.button.visible,false)
    local text=a.body.message:gsub("<br>"," "):gsub("<.->","")
    assert(text:find("Leather Mail: Pickup after "..os.date("%a %b %d %Y %H:%M:%S %Z",1798336598)..".",1,true),text)
    assert(text:find("- Location: The Hammer and Anvil - 1633",1,true),text)
    assert(b.body.message:gsub("<br>"," "):gsub("<.->",""):find("Waiting for TIME",1,true))
    assert(a.body.width<=view.list_viewport_width);assert(a.body.y+a.body.height<=b.body.y)
    assert(view.inventory_content.height>=b.body.y+b.body.height)
    a.button.click();eq(selected,nil)
  end
  local card=view.repair_cards[1]
  ticket.ready=true;view:update(state);eq(card.button.visible,true)
  assert(card.button.y>=card.body.y+card.body.height)
  assert(card.button.y+card.button.height<=view.repair_cards[2].body.y)
  card.button.click();eq(selected,ticket);selected=nil
  assertInventorySectionControls(view).carried.click();eq(card.body.visible,false);eq(card.button.visible,false)
  card.button.click();eq(selected,nil)
  assertInventorySectionControls(view).repair.click()
  state.inventory.repairs={};view:update(state)
  assert(view.inventory_content.message:find("No repairs recorded.",1,true))
  assert(view.inventory_content.message:gsub("<br>"," "):gsub("<.->",""):find("shop claim",1,true))
  eq(card.body.visible,false);eq(card.order,nil);eq(view.repair_cards[2].body.visible,false)
end)

test("repair deadlines use the local date and zone for each saved instant without shifting the timers",function()
  local view=chatView(7,24)
  local state=inventoryTabsState(1,1)
  local server=require("server_time")
  local dates={"Thu Dec 31 23:10:00 2026 PST","Sun Nov 1 01:25:00 2026 PDT","Sun Nov 1 01:25:00 2026 PST"}
  state.inventory.repairs={}
  for i,date in ipairs(dates) do
    state.inventory.repairs[i]={name="leather mail",room=123,shop="Smithy",due=server.parseTimestamp(date),minutes=i}
  end
  view:applyLayout(require("layout").compute(1280,720,nil,nil,state.vitals))
  view:update(state)
  assertInventorySectionControls(view).repair.click()
  for i,date in ipairs(dates) do
    local due=server.parseTimestamp(date)
    local order=state.inventory.repairs[i]
    local text=view.repair_cards[i].body.message:gsub("<br>"," "):gsub("<.->","")
    assert(text:find(os.date("%a %b %d %Y %H:%M:%S %Z",due),1,true),text)
    eq(order.due,due);eq(order.minutes,i)
    eq(server.format(due),date)
  end
end)

test("inventory repair refreshes pickup time and shop details while the tab stays open",function()
  local view=chatView(7,24)
  local state=inventoryTabsState(1,1)
  local item={name="leather mail",room=1633,shop="",due=1798336598,ready=true}
  state.inventory.repairs={item}
  view:applyLayout(require("layout").compute(1366,768,nil,nil,state.vitals))
  view:update(state)
  assertInventorySectionControls(view).repair.click()
  local card=view.repair_cards[1]
  local function text() return card.body.message:gsub("<br>"," "):gsub("<.->","") end
  assert(text():find("Unknown shop",1,true))
  item.shop="The Hammer and Anvil";view:update(state)
  assert(text():find("The Hammer and Anvil - 1633",1,true))
  item.due=item.due+7078;item.ready=false;view:update(state)
  assert(text():find(os.date("%a %b %d %Y %H:%M:%S %Z",1798336598+7078),1,true))
  eq(card.button.visible,false);eq(card.body.visible,true)
end)

test("inventory repair stays above its background through cached room updates, resizes and tab switches",function()
  local view=chatView(7,24)
  local state=inventoryTabsState(1,1)
  state.inventory.repairs={
    {name="copper armor",room=1633,shop="The Hammer and Anvil",due=1798400195,ready=false},
    {name="wooden shield",room=10539,shop="Academy Pawn",due=1798400180,ready=true},
  }
  view:applyLayout(require("layout").compute(1920,1080,nil,nil,state.vitals))
  view:update(state)
  assertInventorySectionControls(view).repair.click()
  -- Mudlet raises an individual label in the native scrollbox. Geyser
  -- containment positions children but does not raise them with the label.
  local z=0
  local function raise(widget) z=z+1;widget.layer=z end
  local background=view.inventory_content
  local a,b=view.repair_cards[1],view.repair_cards[2]
  for _,widget in ipairs({background,a.body,a.button,b.body,b.button}) do
    widget.raise=raise;widget:raise()
  end
  local function check()
    assert(a.body.visible and a.body.layer>background.layer,"background covers pending repair")
    assert(b.body.visible and b.body.layer>background.layer,"background covers ready repair")
    assert(b.button.visible and b.button.layer>background.layer,"background covers pickup button")
    eq(a.button.visible,false)
  end
  local signature=view.inventory_signature
  view:update(state);eq(view.inventory_signature,signature);check()
  for _,size in ipairs({{800,261},{320,500},{1920,1080}}) do
    view:applyLayout(require("layout").compute(size[1],size[2],nil,nil,state.vitals));check()
    state.room.num=1234;view:update(state);check()
    assertInventorySectionControls(view).carried.click()
    view:update(state)
    eq(a.body.visible,false);eq(b.body.visible,false);eq(b.button.visible,false)
    assertInventorySectionControls(view).repair.click();check()
  end
  table.remove(state.inventory.repairs,2);view:update(state)
  assert(a.body.layer>background.layer);eq(b.body.visible,false);eq(b.button.visible,false)
end)

test("inventory sections retain source rows order duplicates locations and legacy carried items",function()
  local view=chatView(); local state=inventoryTabsState(0,0)
  local items={
    {name="Duplicate torch",weight=1,section="equipped",location="right hand"},
    {name="Carried bag",weight=2,section="carried"},
    {name="Equipped blade",weight=3,section="equipped",location="on belt"},
    {name="Duplicate torch",weight=.1,section="carried"},
    {name="Legacy carried item",weight=.2},
  }
  state.inventory.items=items
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  eq(view.inventory_active,"carried"); eq(view.last_state,state)
  eq(#view.inventory_sections.equipped,2); eq(#view.inventory_sections.carried,3)
  eq(view.inventory_sections.equipped[1],items[1]); eq(view.inventory_sections.equipped[2],items[3])
  eq(view.inventory_sections.carried[1],items[2]); eq(view.inventory_sections.carried[2],items[4]); eq(view.inventory_sections.carried[3],items[5])
  assert(view.inventory_content.message:find("Carried bag",1,true))
  assert(view.inventory_content.message:find("Legacy carried item",1,true))
  eq(view.inventory_content.message:find("Equipped blade",1,true),nil)
  for _,key in ipairs({"equipped","carried","equipped","carried"}) do eq(view.inventory_tabs[key].click(),key) end
  eq(state.inventory.items,items); eq(#items,5); eq(state.inventory.total_weight,120.5)
  eq(items[1].name,"Duplicate torch"); eq(items[1].weight,1); eq(items[1].location,"right hand")
  eq(items[3].section,"equipped"); eq(items[3].location,"on belt"); eq(items[4].weight,.1); eq(items[5].section,nil)
  eq(view.inventory_sections.equipped[1],items[1]); eq(view.inventory_sections.carried[3],items[5])
end)
test("inventory section clicks repaint unchanged snapshots while cache hits preserve content position",function()
  local view=chatView(); local state=inventoryTabsState(1,1)
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  local echo=view.inventory_content.echo; local echoes=0
  function view.inventory_content:echo(message) echoes=echoes+1; return echo(self,message) end
  local carriedMessage=view.inventory_content.message; local carriedSignature=view.inventory_signature
  eq(view.inventory_tabs.equipped.click(),"equipped")
  assert(view.inventory_signature~=carriedSignature); assert(view.inventory_content.message:find("Equipped item 1",1,true))
  eq(view.inventory_content.message:find("Carried item 1",1,true),nil)
  eq(view.inventory_tabs.carried.click(),"carried"); eq(view.inventory_content.message,carriedMessage)
  eq(echoes,2)
  view.inventory_content:move(0,-37); view:renderInventory(state)
  eq(echoes,2); eq(view.inventory_content.y,-37)
  local signature=view.inventory_signature
  eq(view:selectInventorySection("unknown"),nil); eq(view.inventory_active,"carried")
  eq(view.inventory_signature,signature); eq(echoes,2); eq(view.inventory_content.message,carriedMessage)
end)
test("inventory refresh retains changes to the hidden section and moves rows between sections",function()
  local view=chatView(); local state=inventoryTabsState(1,1); local equipped=state.inventory.items[1]
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  equipped.name="Updated equipped blade"; equipped.location="left hand"
  view:update(state); eq(view.inventory_active,"carried")
  eq(view.inventory_content.message:find("Updated equipped blade",1,true),nil)
  eq(view.inventory_sections.equipped[1],equipped)
  view.inventory_tabs.equipped.click()
  assert(view.inventory_content.message:find("Updated equipped blade",1,true)); assert(view.inventory_content.message:find("left hand",1,true))
  equipped.section="carried"; equipped.location=nil; view:update(state)
  eq(view.inventory_active,"equipped"); assert(view.inventory_content.message:find("No equipped items.",1,true))
  eq(#view.inventory_sections.equipped,0); eq(#view.inventory_sections.carried,2)
  view.inventory_tabs.carried.click(); assert(view.inventory_content.message:find("Updated equipped blade",1,true))
  eq(#state.inventory.items,2)
end)
test("empty inventory sections clear prior rows and render their own cached empty messages",function()
  local view=chatView(); local state=inventoryTabsState(0,1)
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  view.inventory_tabs.equipped.click()
  assert(view.inventory_content.message:find("No equipped items.",1,true))
  eq(view.inventory_content.message:find("Carried item 1",1,true),nil)
  view.inventory_tabs.carried.click(); assert(view.inventory_content.message:find("Carried item 1",1,true))
  state.inventory.items={}; view:update(state)
  assert(view.inventory_content.message:find("No carried items.",1,true))
  local carriedSignature=view.inventory_signature
  view.inventory_tabs.equipped.click(); assert(view.inventory_signature~=carriedSignature)
  assert(view.inventory_content.message:find("No equipped items.",1,true))
  eq(view.inventory_content.message:find("No carried items.",1,true),nil)
  eq(#view.inventory_sections.equipped,0); eq(#view.inventory_sections.carried,0)
  view.inventory_tabs.carried.click(); assert(view.inventory_content.message:find("No carried items.",1,true))
  eq(view.inventory_content.message:find("Carried item 1",1,true),nil)
end)
test("inventory tabs escape names locations and footer values without altering saved data",function()
  local view=chatView(); local state=inventoryTabsState(1,1)
  local equipped,carried=state.inventory.items[1],state.inventory.items[2]
  equipped.name="<b>Blade & shield</b>"; equipped.location="<img src=x>"
  carried.name="Pack & <script>"
  state.vitals.gold="<gold>"; state.vitals.silver="&silver"; state.vitals.carry.percent="<percent>"
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  assert(view.inventory_content.message:find("Pack &amp; &lt;script&gt;",1,true))
  eq(view.inventory_content.message:find("<script>",1,true),nil)
  view.inventory_tabs.equipped.click()
  assert(view.inventory_content.message:find("&lt;b&gt;Blade &amp; shield&lt;/b&gt;",1,true))
  assert(view.inventory_content.message:find("&lt;img src=x&gt;",1,true))
  eq(view.inventory_content.message:find("<img src=x>",1,true),nil)
  assert(view.inventory_footer.message:find("&lt;gold&gt;",1,true))
  assert(view.inventory_footer.message:find("&amp;silver",1,true))
  assert(view.inventory_footer.message:find("&lt;percent&gt;",1,true))
  eq(equipped.name,"<b>Blade & shield</b>"); eq(equipped.location,"<img src=x>"); eq(carried.name,"Pack & <script>")
end)
test("inventory section footers keep character totals and follow filtered rows including empty sections",function()
  local view=chatView(7,24); local state=inventoryTabsState(40,1)
  local layout=require("layout").compute(800,261,nil,nil,state.vitals,{side_text_scale=1.1})
  view:applyLayout(layout); view:update(state); assertInventoryRowFits(view,layout)
  eq(view.inventory_footer_scrolling,true)
  local footer=view.inventory_scroll_footer; local totals=footer.message
  for _,key in ipairs({"equipped","carried"}) do
    view.inventory_tabs[key].click(); assertInventoryRowFits(view,layout)
    local rows=key=="equipped" and 40 or 1
    eq(view.inventory_content.height,rows*layout.list_row_height)
    eq(footer.y,view.inventory_content.y+view.inventory_content.height+4)
    eq(footer.message,totals); eq(state.inventory.total_weight,120.5)
  end
  state.inventory.items={state.inventory.items[1]}; view:update(state)
  assert(view.inventory_content.message:find("No carried items.",1,true))
  eq(view.inventory_content.height,layout.list_row_height)
  eq(footer.y,view.inventory_content.y+view.inventory_content.height+4); eq(footer.message,totals)
  view.inventory_tabs.equipped.click(); eq(#view.inventory_sections.equipped,1)
  eq(footer.message,totals); assertInventoryRowFits(view,layout)
end)
test("inventory section tabs occupy the existing title header in stacked and ordinary tabbed layouts",function()
  local Layout=require("layout")
  for _,size in ipairs({{1920,1080},{1200,800},{800,500}}) do
    local view=chatView(7,24); local state=inventoryTabsState(1,1)
    local layout=Layout.compute(size[1],size[2],nil,nil,state.vitals)
    view:applyLayout(layout); view:update(state)
    eq(view.inventory_title.visible,true); local buttons=assertInventorySectionControls(view)
    eq(buttons,view.inventory_tabs); eq(view.inventory_content.y,0)
    eq(view.inventory_output.y,view.inventory_title.y+view.inventory_title.height)
    eq(buttons.equipped.click(),"equipped"); eq(view.inventory_active,"equipped")
    assert(view.inventory_content.message:find("Equipped item 1",1,true))
  end
end)
test("inventory section controls retain a full row and scrollbars in short MultiView panes",function()
  local Layout=require("layout"); local failures={}
  for _,width in ipairs({800,960,1075}) do
    for _,height in ipairs({169,261,408,500}) do
      for _,scale in ipairs({1,1.1}) do
        for _,count in ipairs({0,1,40}) do
          local ok,err=pcall(function()
          local view=chatView(7,24); local state=inventoryTabsState(count,count==40 and 1 or count)
          local layout=Layout.compute(width,height,nil,nil,state.vitals,{side_text_scale=scale})
          view:applyLayout(layout); view:update(state)
          local viewportHeight=view.inventory_output.height
          for _,key in ipairs({"equipped","carried"}) do
            local buttons=assertInventorySectionControls(view); eq(buttons[key].click(),key)
            eq(view.inventory_active,key); eq(view.inventory_output.height,viewportHeight)
            assertInventorySectionControls(view); assertInventoryRowFits(view,layout)
            eq(view.inventory_footer_scrolling,height<=261)
            if view.inventory_footer_scrolling then
              eq(view.inventory_scroll_footer.y,view.inventory_content.y+view.inventory_content.height+4)
            else
              eq(view.inventory_footer.visible,true)
            end
            if count==0 then assert(view.inventory_content.message:find("No "..key.." items.",1,true)) end
          end
          end)
          if not ok then failures[#failures+1]=width.."x"..height.." scale="..scale.." count="..count..": "..tostring(err) end
        end
      end
    end
  end
  assert(#failures==0,table.concat(failures,"\n"))
end)
test("tiny compact inventory section controls scroll above rows without consuming the viewport",function()
  local Layout=require("layout")
  for _,size in ipairs({{799,600,1.1},{400,300,1.1},{320,260,1}}) do
    local view=chatView(7,24); local state=inventoryTabsState(40,1)
    state.vitals.psi={visible=true,current=1,maximum=1}; state.vitals.web={visible=true,current=1,maximum=1}
    local layout=Layout.compute(size[1],size[2],nil,nil,state.vitals,{side_text_scale=size[3]})
    view:applyLayout(layout); view:update(state)
    local viewportHeight=view.inventory_output.height
    eq(view.inventory_title.visible,false); eq(layout.console_remainder>=60,true)
    for _,key in ipairs({"equipped","carried"}) do
      local buttons=assertInventorySectionControls(view); eq(buttons,view.inventory_scroll_tabs)
      eq(buttons[key].click(),key); eq(view.inventory_output.height,viewportHeight)
      eq(view.inventory_output.height>=layout.list_row_height,true)
      eq(view.inventory_output.y+view.inventory_output.height<=view.inventory.y+view.inventory.height,true)
      assertInventorySectionControls(view); eq(view.inventory_content.parent,view.inventory_output)
      assert(view.inventory_content.message:find(key=="equipped" and "Equipped item 1" or "Carried item 1",1,true))
    end
  end
end)
test("inventory selection and control ownership survive responsive resize and outer list switches",function()
  local view=chatView(7,24); local state=inventoryTabsState(2,1); local Layout=require("layout")
  view:applyLayout(Layout.compute(1920,1080)); view:update(state); view.inventory_tabs.equipped.click()
  local headerTabs,scrollTabs=view.inventory_tabs,view.inventory_scroll_tabs
  for _,size in ipairs({{1920,1080},{1400,800},{1399,800},{800,500},{800,408},{799,600},{400,300},{320,260,1},{800,500},{1920,1080}}) do
    local layout=Layout.compute(size[1],size[2],nil,nil,state.vitals,{side_text_scale=size[3] or 1.1})
    view:applyLayout(layout)
    eq(view.inventory_active,"equipped"); assert(view.inventory_content.message:find("Equipped item 2",1,true))
    eq(view.inventory_tabs,headerTabs); eq(view.inventory_scroll_tabs,scrollTabs)
    assertInventorySectionControls(view)
    if layout.right_lists_mode~="stacked" then
      for _,key in ipairs({"runes","skills"}) do
        view.right_list_tabs[key].click(); eq(view[key.."_output"].visible,true)
        for _,section in ipairs({"equipped","carried"}) do
          eq(headerTabs[section].visible,false); eq(scrollTabs[section].visible,false)
        end
      end
      view.right_list_tabs.inventory.click(); eq(view.inventory_active,"equipped")
      assert(view.inventory_content.message:find("Equipped item 2",1,true)); assertInventorySectionControls(view)
    end
    eq(headerTabs.equipped.parent,view.inventory_title); eq(scrollTabs.equipped.parent,view.inventory_output)
  end
end)
test("reused inventory views keep selection rebind both tab sets and repaint unchanged snapshots",function()
  local view=chatView(7,24); local state=inventoryTabsState(1,1); local Layout=require("layout")
  view:applyLayout(Layout.compute(1920,1080)); view:update(state); view.inventory_tabs.equipped.click()
  local root,headerTabs,scrollTabs=view.root,view.inventory_tabs,view.inventory_scroll_tabs
  for _,buttons in ipairs({headerTabs,scrollTabs}) do
    for _,key in ipairs({"equipped","carried"}) do buttons[key]:setClickCallback(function() error("retired inventory callback") end) end
  end
  view.inventory_content.message="stale inventory content"
  eq(view:prepareForReuse(view.settings),true); eq(view.inventory_signature,nil)
  eq(view.inventory_active,"equipped"); eq(view.root,root); eq(root.deleted,nil)
  view:update(state); assert(view.inventory_content.message:find("Equipped item 1",1,true))
  eq(view.inventory_tabs,headerTabs); eq(view.inventory_scroll_tabs,scrollTabs)
  eq(headerTabs.carried.click(),"carried"); assert(view.inventory_content.message:find("Carried item 1",1,true))
  view:applyLayout(Layout.compute(800,169,nil,nil,state.vitals,{side_text_scale=1.1}))
  eq(view.inventory_title.visible,false); eq(scrollTabs.equipped.click(),"equipped")
  assert(view.inventory_content.message:find("Equipped item 1",1,true)); assertInventorySectionControls(view)
end)
test("inventory view reuse rejects missing damaged or incorrectly parented section controls",function()
  for _,group in ipairs({"inventory_tabs","inventory_scroll_tabs"}) do
    for _,damage in ipairs({"group","button","echo","parent"}) do
      local view=chatView()
      if damage=="group" then view[group]=nil
      elseif damage=="button" then view[group].equipped=nil
      elseif damage=="echo" then view[group].carried.echo=nil
      else view[group].equipped.parent=view.root; view[group].equipped.container=view.root end
      local ok,err=View.validateReusable(view,view.settings)
      eq(ok,nil); assert(err:find("inventory tabs",1,true))
    end
  end
end)
test("independent inventory views retain separate section selections snapshots callbacks and footers",function()
  local first,second=chatView(7,24),chatView(7,24); local Layout=require("layout")
  local firstState,secondState=inventoryTabsState(1,1),inventoryTabsState(1,1)
  secondState.inventory.items[1].name="Second equipped blade"; secondState.inventory.items[2].name="Second carried bag"
  firstState.vitals.gold=11; secondState.vitals.gold=22
  first:applyLayout(Layout.compute(1920,1080)); first:update(firstState)
  second:applyLayout(Layout.compute(800,169,nil,nil,secondState.vitals,{side_text_scale=1.1})); second:update(secondState)
  assert(first.inventory_tabs~=second.inventory_tabs); assert(first.inventory_scroll_tabs~=second.inventory_scroll_tabs)
  eq(first.inventory_tabs.equipped.click(),"equipped"); eq(second.inventory_active,"carried")
  assert(first.inventory_content.message:find("Equipped item 1",1,true))
  assert(second.inventory_content.message:find("Second carried bag",1,true))
  eq(second.inventory_scroll_tabs.equipped.click(),"equipped"); eq(first.inventory_active,"equipped")
  first.inventory_tabs.carried.click(); eq(second.inventory_active,"equipped")
  first:update(firstState); second:update(secondState)
  eq(first.last_state,firstState); eq(second.last_state,secondState)
  eq(first.inventory_sections.carried[1],firstState.inventory.items[2]); eq(second.inventory_sections.equipped[1],secondState.inventory.items[1])
  assert(first.inventory_footer.message:find("11gp",1,true)); assert(second.inventory_scroll_footer.message:find("22gp",1,true))
  eq(first.inventory_content.message:find("Second",1,true),nil); eq(second.inventory_content.message:find("Carried item 1",1,true),nil)
end)
test("inventory section switching recalculates horizontal extent from only the selected rows",function()
  local view=chatView(7,24); local state=inventoryTabsState(1,1)
  state.inventory.items[1].name=string.rep("Equipped long name ",7)
  view:applyLayout(require("layout").compute(800,500)); view:update(state)
  local carriedWidth=view.inventory_content.width
  view.inventory_tabs.equipped.click(); local equippedWidth=view.inventory_content.width
  eq(equippedWidth>carriedWidth,true); eq(view.inventory_horizontal_overflow,true)
  view.inventory_tabs.carried.click(); eq(view.inventory_content.width,carriedWidth)
  eq(#state.inventory.items,2); eq(#view.inventory_sections.equipped,1); eq(#view.inventory_sections.carried,1)
end)

local function nativeInventoryVisibility(widget)
  widget.hidden=widget.visible~=true; widget.auto_hidden=false; widget.visible=nil
  function widget:hide(auto)
    if auto then self.auto_hidden=true else self.hidden=true end
  end
  function widget:show(auto)
    if self.container and (self.container.hidden or self.container.auto_hidden) then
      if not auto then self.hidden=false end
      return false
    end
    if auto then self.auto_hidden=false else self.hidden=false end
  end
end
local function useNativeInventoryVisibility(view)
  nativeInventoryVisibility(view.inventory_output); nativeInventoryVisibility(view.inventory_title)
  for _,buttons in ipairs({view.inventory_tabs,view.inventory_scroll_tabs}) do
    for _,key in ipairs({"equipped","carried"}) do nativeInventoryVisibility(buttons[key]) end
  end
end
local function nativeInventoryVisible(widget)
  eq(widget.visible,nil)
  return not widget.hidden and not widget.auto_hidden
end

test("native Geyser hidden flags show inventory header tabs without visible fields",function()
  local view=chatView(); local state=inventoryTabsState(1,1)
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  useNativeInventoryVisibility(view)
  eq(nativeInventoryVisible(view.inventory_output),true); eq(nativeInventoryVisible(view.inventory_title),true)
  view:positionInventoryTabs()
  for _,key in ipairs({"equipped","carried"}) do
    eq(nativeInventoryVisible(view.inventory_tabs[key]),true)
    eq(nativeInventoryVisible(view.inventory_scroll_tabs[key]),false)
    eq(view.inventory_tabs[key].parent,view.inventory_title)
  end
  eq(view.inventory_scroll_header_height,0)
end)
test("native hidden and auto_hidden title flags select scrolling inventory section controls",function()
  for _,flag in ipairs({"hidden","auto_hidden"}) do
    local view=chatView(); local state=inventoryTabsState(1,1)
    view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
    useNativeInventoryVisibility(view); view.inventory_title[flag]=true
    view:positionInventoryTabs(); view:resizeInventoryContent(1,123)
    eq(nativeInventoryVisible(view.inventory_output),true); eq(nativeInventoryVisible(view.inventory_title),false)
    for _,key in ipairs({"equipped","carried"}) do
      eq(nativeInventoryVisible(view.inventory_tabs[key]),false)
      eq(nativeInventoryVisible(view.inventory_scroll_tabs[key]),true)
      eq(view.inventory_scroll_tabs[key].parent,view.inventory_output)
      eq(view.inventory_scroll_tabs[key].y+view.inventory_scroll_tabs[key].height<=view.inventory_content.y,true)
    end
    eq(view.inventory_content.y>0,true)
  end
end)
test("native hidden and auto_hidden inventory output flags hide both sets of section controls",function()
  for _,flag in ipairs({"hidden","auto_hidden"}) do
    local view=chatView(); local state=inventoryTabsState(1,1)
    view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
    useNativeInventoryVisibility(view); view.inventory_output[flag]=true
    view:positionInventoryTabs()
    eq(nativeInventoryVisible(view.inventory_output),false)
    for _,key in ipairs({"equipped","carried"}) do
      eq(nativeInventoryVisible(view.inventory_tabs[key]),false)
      eq(nativeInventoryVisible(view.inventory_scroll_tabs[key]),false)
    end
    eq(view.inventory_scroll_header_height,0)
  end
end)
test("inventory render honors native get_height before a pixel string viewport height",function()
  local view=chatView(); local state=inventoryTabsState(1,1)
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  view.inventory_output.height="91px"
  local reads=0
  function view.inventory_output:get_height() reads=reads+1; return 321 end
  view.inventory_signature=nil; view:renderInventory(state)
  eq(reads>0,true); eq(view.inventory_content.height,321); eq(view.inventory_content.y,0)
  eq(view.inventory_output.height,"91px")
end)
test("inventory render resolves pixel string viewport heights when the native getter is unavailable",function()
  for _,getter in ipairs({"missing","nil","error"}) do
    local view=chatView(); local state=inventoryTabsState(1,1)
    view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
    view.inventory_output.height="321px"; view.inventory_output.get_height=nil
    if getter=="nil" then function view.inventory_output:get_height() return nil end
    elseif getter=="error" then function view.inventory_output:get_height() error("native height unavailable") end end
    view.inventory_signature=nil; view:renderInventory(state)
    eq(view.inventory_content.height,321); eq(view.inventory_content.y,0)
    eq(view.inventory_output.height,"321px")
  end
end)
test("native short inventory rendering keeps scrolling controls rows and footer in distinct vertical ranges",function()
  local view=chatView(7,24); local state=inventoryTabsState(0,0)
  local layout=require("layout").compute(800,169,nil,nil,state.vitals,{side_text_scale=1.1})
  view:applyLayout(layout); view:update(state)
  eq(view.inventory_title.visible,false); eq(view.inventory_footer_scrolling,true)
  useNativeInventoryVisibility(view)
  view.inventory_output.height="40px"
  function view.inventory_output:get_height() return 40 end
  view.inventory_signature=nil; view:renderInventory(state)
  for _,key in ipairs({"equipped","carried"}) do
    eq(nativeInventoryVisible(view.inventory_tabs[key]),false)
    eq(nativeInventoryVisible(view.inventory_scroll_tabs[key]),true)
    eq(view.inventory_scroll_tabs[key].y+view.inventory_scroll_tabs[key].height<=view.inventory_content.y,true)
  end
  eq(view.inventory_content.height,layout.list_row_height)
  eq(view.inventory_scroll_footer.y,view.inventory_content.y+view.inventory_content.height+4)
  eq(view.inventory_output.height,"40px")
  assert(view.inventory_content.message:find("No carried items.",1,true))
end)

local inventoryOverlaySizes={{1920,1080,header=true},{800,169,header=false}}
local function inventoryOverlayView(size)
  local view=chatView(7,24); local state=inventoryTabsState(1,1)
  view:applyLayout(require("layout").compute(size[1],size[2],nil,nil,state.vitals,{side_text_scale=1.1})); view:update(state)
  eq(view.inventory_title.visible,size.header); assertInventorySectionControls(view)
  return view,state
end
local function trackInventoryTabRaises(view,events)
  local counts={}
  for _,buttons in ipairs({view.inventory_tabs,view.inventory_scroll_tabs}) do
    for _,key in ipairs({"equipped","carried"}) do
      local button=buttons[key]; local raise=button.raise; counts[button]=0
      function button:raise()
        counts[self]=counts[self]+1; events[#events+1]="tab"
        return raise(self)
      end
    end
  end
  return counts
end
local function assertInventoryTabRaiseCounts(view,counts,suppressed)
  for _,buttons in ipairs({view.inventory_tabs,view.inventory_scroll_tabs}) do
    for _,key in ipairs({"equipped","carried"}) do
      local button=buttons[key]
      if suppressed or not button.visible then eq(counts[button],0)
      else eq(counts[button]>0,true) end
    end
  end
end
for _,case in ipairs({
  {name="Options",flag="color_menu_visible",overlay="color_menu_scrim",
    open=function(view) return view.color_toggle.click() end,
    close=function(view) return view:setColorMenuVisible(false) end},
  {name="Map Settings",flag="map_settings_visible",overlay="map_settings_overlay",
    open=function(view) return view:showMapSettings({}) end,
    close=function(view) return view:hideMapSettings() end},
}) do
  test("full updates repaint inventory after "..case.name.." without raising section tabs above the overlay",function()
    for _,size in ipairs(inventoryOverlaySizes) do
      local view,state=inventoryOverlayView(size)
      case.open(view); eq(view[case.flag],true)
      local overlay=view[case.overlay]; eq(overlay.visible,true)
      local events={}; local counts=trackInventoryTabRaises(view,events)
      local raise=overlay.raise
      function overlay:raise() events[#events+1]="overlay"; return raise(self) end
      local echo=view.inventory_content.echo
      function view.inventory_content:echo(message) events[#events+1]="inventory"; return echo(self,message) end
      local signature=view.inventory_signature
      state.vitals.gold=state.vitals.gold+1
      state.inventory.items[2].name="Updated carried item"
      view:update(state)
      eq(view[case.flag],true); eq(overlay.visible,true)
      local overlayIndex,inventoryIndex
      for index,event in ipairs(events) do
        if event=="overlay" then overlayIndex=index elseif event=="inventory" then inventoryIndex=index end
      end
      assert(overlayIndex and inventoryIndex and overlayIndex<inventoryIndex)
      eq(view.inventory_signature~=signature,true)
      assert(view.inventory_content.message:find("Updated carried item",1,true))
      assertInventorySectionControls(view); assertInventoryTabRaiseCounts(view,counts,true)
      case.close(view); eq(view[case.flag],false); eq(overlay.visible,false)
      state.vitals.gold=state.vitals.gold+1; view:update(state)
      assertInventoryTabRaiseCounts(view,counts,false)
    end
  end)
end
for _,flag in ipairs({
  "color_menu_visible","color_settings_visible","chat_settings_visible","keybindings_visible",
  "skill_settings_visible","help_visible","feedback_visible","support_visible",
  "roller_settings_visible","latent_alert_visible","map_settings_visible","map_library_visible",
}) do
  test("inventory section tabs suppress raises for isolated "..flag.." and resume when cleared",function()
    for _,size in ipairs(inventoryOverlaySizes) do
      local view=inventoryOverlayView(size); local counts=trackInventoryTabRaises(view,{})
      view[flag]=true; view:positionInventoryTabs()
      assertInventorySectionControls(view); assertInventoryTabRaiseCounts(view,counts,true)
      view[flag]=false; view:positionInventoryTabs()
      assertInventorySectionControls(view); assertInventoryTabRaiseCounts(view,counts,false)
    end
  end)
end

test("crossing responsive breakpoints repeatedly restores every desktop card",function()
  local Layout=require("layout"); local view=chatView(7)
  view.last_state={vitals={psi={visible=false},web={visible=false}},equipment={items={}},inventory={items={}},skills={items={}}}
  for _,size in ipairs({{1400,800},{1399,800},{1000,800},{999,800},{760,800},{999,800},{1400,800}}) do
    local layout=Layout.compute(size[1],size[2]); view:applyLayout(layout)
    if layout.mode=="compact" then eq(view.compact.visible,true); for _,key in ipairs({"inventory","runes","skills"}) do view.right_list_tabs[key].click(); eq(view[key].visible,true) end else
      for _,widget in ipairs({view.identity,view.details,view.right}) do eq(widget.visible,true) end
      if layout.right_lists_mode=="tabbed" then for _,key in ipairs({"inventory","runes","skills"}) do view.right_list_tabs[key].click(); eq(view[key].visible,true); eq(view[key.."_output"].visible,true) end else for _,widget in ipairs({view.inventory,view.inventory_title,view.inventory_output,view.inventory_content,view.runes,view.runes_title,view.runes_output,view.runes_content,view.skills,view.skills_title,view.skills_output,view.skills_content}) do eq(widget.visible,true) end end
    end
  end
end)
test("rail footer rows scale measured point-font height in tabbed and stacked layouts",function()
  for _,case in ipairs({{960,1000,6},{1920,1080,13}}) do
    for _,measuredRow in ipairs({20,26}) do
      local layout=require("layout").compute(case[1],case[2]); local view=chatView(case[3])
      view.list_measure.getSizeHint=function() return case[3]*10,measuredRow*5 end
      view.last_state={vitals={psi={visible=false},web={visible=false},gold=3,silver=9,carry={current=174.4,maximum=354,percent=49.3}},equipment={items={}},inventory={items={{name="Torch",weight=.1}}}}
      view:applyLayout(layout)
      eq(layout.list_font,13); eq(layout.list_row_height,measuredRow); eq(view.inventory_footer.fontSize,15)
      eq(view.inventory_footer_rows,3); eq(view.inventory_footer.visible,true)
      local expected=math.ceil(measuredRow*15/13)
      eq(view.inventory_footer.height,expected*3+6)
      eq(view.inventory_output.y+view.inventory_output.height<=view.inventory_footer.y,true)
      eq(view.inventory_footer.y+view.inventory_footer.height<=view.inventory.y+view.inventory.height,true)
      assert(view.inventory_footer.message:find("49.3%",1,true))
    end
  end
end)
test("compact footer scales measured line height before deciding whether it fits",function()
  for _,measuredRow in ipairs({15,17}) do
    local layout=require("layout").compute(320,700); local view=chatView(13)
    view.list_measure.getSizeHint=function() return 130,measuredRow*5 end
    local vitals={psi={visible=false},web={visible=false},gold=3,silver=9,carry={current=174.4,maximum=354,percent=49.3}}
    view.last_state={vitals=vitals,equipment={items={}},inventory={items={{name="Torch",weight=.1}}}}
    view:applyLayout(layout)
    eq(layout.list_font,10); eq(layout.list_row_height,measuredRow); eq(view.inventory_footer.fontSize,12)
    local lines=View.inventoryFooterLines(vitals,view.settings.theme,view.inventory_footer_capacity); eq(#lines,3)
    local scrollbar=view.inventory_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
    local footer_height=math.ceil(measuredRow*12/10)*3+3
    local inner_height=view.inventory.height-2*(view.inventory_output.y-view.inventory.y)
    if inner_height>=footer_height+measuredRow+scrollbar then
      eq(view.inventory_footer.visible,true)
      eq(view.inventory_footer_scrolling,false); eq(view.inventory_footer.height,footer_height)
      eq(view.inventory_output.y+view.inventory_output.height<=view.inventory_footer.y,true)
      assert(view.inventory_footer.message:find("49.3%",1,true))
    else
      eq(view.inventory_footer.visible,false)
      eq(view.inventory_footer_scrolling,true)
      local footer=view.inventory_scroll_footer
      eq(footer.visible,true); eq(footer.parent,view.inventory_output)
      eq(footer.y,view.inventory_content.y+view.inventory_content.height+4)
      eq(footer.height,math.ceil(measuredRow*12/10)*#lines+6)
      eq(footer.x+footer.width<=view.inventory_output.width-view.list_resolved_scrollbar_width,true)
      eq(footer.height/#lines<=view.inventory_output.height-scrollbar,true)
      eq(footer.y+footer.height>view.inventory_output.height-scrollbar,true)
      eq(footer.message,table.concat(lines,"<br>"))
    end
    eq(view.inventory_output.height>=measuredRow+scrollbar,true)
    eq(view.inventory_output.y+view.inventory_output.height<=view.inventory.y+view.inventory.height,true)
  end
end)
test("chat settings controls never overlap or leave the panel on short compact windows",function()
  local view=chatView(); view:showChatSettings()
  for _,size in ipairs({{400,300},{320,260},{800,600},{1024,600}}) do
    local layout=require("layout").compute(size[1],size[2]); view:applyLayout(layout); local panel=view.chat_settings_panel
    eq(panel.x>=0,true); eq(panel.y>=0,true); eq(panel.x+panel.width<=size[1],true); eq(panel.y+panel.height<=size[2],true)
    eq(view.chat_settings_title.y+view.chat_settings_title.height<=view.chat_settings_content.y,true)
    eq(view.chat_settings_content.y+view.chat_settings_content.height<=view.chat_settings_close.y,true)
    eq(view.chat_settings_close.y+view.chat_settings_close.height<=panel.height,true)
    eq(view.chat_settings_visibility.y,0); eq(view.chat_settings_visibility.visible,true)
    eq(view.chat_settings_visibility.width<=view.chat_settings_content.width,true)
    eq(view.chat_settings_visibility.height>=36,true)
    eq(view.chat_settings_text.y>=view.chat_settings_visibility.y+view.chat_settings_visibility.height,true)
    eq(view.chat_settings_sources_caption.y>=view.chat_settings_text.y+view.chat_settings_text.height,true)
    local buttons={}; for _,key in ipairs(view.chat_all_source_order) do local button=view.chat_all_source_buttons[key]; buttons[#buttons+1]=button; eq(button.x>=0,true); eq(button.y>=0,true); eq(button.x+button.width<=view.chat_settings_content.width,true); eq(button.width>0,true); eq(button.height>0,true) end
    for first=1,#buttons do for second=first+1,#buttons do local a,b=buttons[first],buttons[second]; local overlap=a.x<b.x+b.width and b.x<a.x+a.width and a.y<b.y+b.height and b.y<a.y+a.height; eq(overlap,false) end end
    eq(view.chat_settings_clear_visible.y>=view.chat_all_source_buttons.COMBAT.y+view.chat_all_source_buttons.COMBAT.height,true)
    eq(view.chat_settings_clear_saved.y>=view.chat_settings_clear_visible.y+view.chat_settings_clear_visible.height,true)
    eq(view.chat_settings_status.y>=view.chat_settings_clear_saved.y+view.chat_settings_clear_saved.height,true)
    eq(view.chat_settings_content.content_height>=view.chat_settings_status.y+view.chat_settings_status.height,true)
    if size[2]<=300 then eq(view.chat_settings_content.content_height>view.chat_settings_content.height,true) end
  end
end)
test("reusable view validation rejects missing responsive list tab structures",function()
  local View=require("view"); local view=chatView(); local settings=view.settings
  eq(View.validateReusable(view,settings),true)
  local tabs=view.right_list_tabs; local skillsTab=tabs.skills; view.right_list_tabs=nil
  local ok,err=View.validateReusable(view,settings); eq(ok,nil); assert(err:find("list tabs",1,true))
  view.right_list_tabs=tabs; view.right_list_tabs.skills=nil
  ok,err=View.validateReusable(view,settings); eq(ok,nil); assert(err:find("list tabs",1,true))
  view.right_list_tabs.skills=skillsTab; view.right_list_active="missing"
  ok,err=View.validateReusable(view,settings); eq(ok,nil); assert(err:find("active list tab",1,true))
end)
test("reusable view validation rejects damaged structural widgets and controls",function()
  local View=require("view")
  for _,name in ipairs({"clock_header","attribute_strip","mapper","chat_settings_clear_saved","chat_settings_visibility","inventory_scroll_footer"}) do
    local view=chatView(); view[name]=nil
    local ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find(name,1,true))
  end
  local view=chatView(); view.option_action_buttons.chat_settings=nil
  local ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("controls",1,true))
  view=chatView(); view.hp.text=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("gauge",1,true))
  view=chatView(); view.roundtime_bar.back=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("gauge",1,true))
  view=chatView(); view.hp.text.setStyleSheet=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("gauge",1,true))
  view=chatView(); view.right_list_tabs.inventory.move=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("list tabs",1,true))
  view=chatView(); view.right_list_tabs.inventory.echo=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("list tabs",1,true))
  view=chatView(); view.option_action_buttons.chat_settings.setStyleSheet=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("controls",1,true))
  view=chatView(); view.map_library_rows={view.version_label}; view.map_library_rows[1].hide=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("map library rows",1,true))
  view=chatView(); view.map_collection_rows={view.version_label}; view.map_collection_rows[1].echo=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("map collection rows",1,true))
  view=chatView(); view.map_settings_fields.minimum_height.input.setStyleSheet=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("mapper settings",1,true))
  view=chatView(); view.header.echo=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("header",1,true))
  view=chatView(); view.chat_output.clear=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("chat_output",1,true))
  view=chatView(); view.attribute_strip.raise=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("attribute_strip",1,true))
  view=chatView(); view.root.delete=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("view is unavailable",1,true))
  view=chatView(); view.color_options=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("color state",1,true))
end)

test("equipment is optional below Combat on short rails",function()
  for _,size in ipairs({{1920,420},{2560,420}}) do
    local layout=require("layout").compute(size[1],size[2]); local view=chatView()
    view.last_state={vitals={psi={visible=true},web={visible=true}},equipment={items={}}}
    view:applyLayout(layout)
    if view.equipment.visible then
      eq(view.equipment.x,layout.panel_padding); eq(view.equipment.y>=view.details.y+view.details.height,true)
      eq(view.equipment.y+view.equipment.height<=layout.window_height-view.right.height,true)
    end
    eq(view.details.visible,true)
    eq(view.hp.visible,true); eq(view.fatigue.visible,true); eq(view.carry.visible,false); eq(view.psi.visible,true); eq(view.web.visible,true)
  end
end)

test("left cards, room, map and enabled movement controls stay separate across resolutions",function()
  local Layout=require("layout")
  local sizes={{1920,1080},{2560,1400},{1440,900},{1366,768},{1280,720},{1200,800},{1200,650},{1000,650}}
  local states={{false,false},{true,false},{false,true},{true,true}}
  for _,size in ipairs(sizes) do for _,flags in ipairs(states) do for _,enabled in ipairs({false,true}) do
    local layout=Layout.compute(size[1],size[2],nil,nil,nil,{movement_buttons=enabled}); local view=chatView()
    view.last_state={vitals={psi={visible=flags[1]},web={visible=flags[2]}},equipment={items={}}}
    view:applyLayout(layout)
    local panel=view.right.height
    eq(view.right.x,0); eq(view.right.width,layout.left); eq(view.right.y,"100%-"..panel)
    eq(view.details.visible,true); eq(view.details.y,view.identity.y+view.identity.height+10)
    assert(view.details.x>=0 and view.details.x+view.details.width<=layout.left)
    local bottom=view.details.y+view.details.height
    if not enabled and size[1]>=1280 then eq(view.equipment.visible,true) end
    if view.equipment.visible then
      eq(view.equipment.y,bottom+10); bottom=view.equipment.y+view.equipment.height
    end
    assert(bottom<=size[2]-panel)
    eq(view.room.visible,true); eq(view.room.y,layout.lower_panel_padding)
    assert(view.room.height>=layout.lower_room_min_height)
    local edge=view.room.y+view.room.height
    if not enabled or size[2]>=720 then eq(view.mapper_frame.visible,true) end
    if view.mapper_frame.visible then
      assert(view.mapper_frame.height>=layout.lower_mapper_min_height+layout.lower_mapper_toolbar_height)
      eq(view.mapper_frame.y,edge+layout.lower_mapper_gap)
      edge=view.mapper_frame.y+view.mapper_frame.height
    end
    eq(view.compass_area.visible,enabled); eq(view.utility_area.visible,enabled)
    if enabled then
      eq(view.compass_area.y,edge+layout.lower_row_gap)
      eq(view.utility_area.y,view.compass_area.y+view.compass_area.height+6)
      edge=view.utility_area.y+view.utility_area.height
    end
    eq(view.roundtime_bar.y,edge+layout.lower_roundtime_gap)
    eq(view.roundtime_bar.y+view.roundtime_bar.height,panel-layout.lower_panel_padding)
    for _,widget in ipairs({view.hp,view.fatigue,view.psi,view.web}) do if widget.visible then eq(widget.y>=0 and widget.y+widget.height<=layout.bottom,true) end end
  end end end
end)

test("view centers the native map through its adapter boundary",function()
  local view=chatView(); local calls={}
  view:setMapCenterCallback(function(roomID) calls[#calls+1]=roomID; return true end)
  eq(view:centerMap(175),true); eq(calls[1],175)
end)

test("chat output colors its trusted prefix without printing HTML markup literally",function()
  local view=chatView()
  view:renderChat({{category="ROOM",timestamp="2026-08-31T20:12:00-04:00",line='Gia says, "hey"'}},{"ROOM"},"ALL")
  eq(#(view.chat_output.hechoes or {}),1)
  eq(view.chat_output.hechoes[1]:find("<span",1,true),nil)
  eq(view.chat_output.hechoes[1]:find("<",1,true),nil)
  eq(view.chat_output.hechoes[1],"#75857c[20:12]#r #d7d0bfROOM#r")
  eq(#view.chat_output.echoes,1)
  eq(view.chat_output.echoes[1]:find('Gia says, "hey"',1,true)~=nil,true)
end)

test("Secian chat entries receive their own readable category color",function()
  local view=chatView()
  view:renderChat({{category="SECIAN",timestamp="2026-08-31T20:12:00-04:00",line='You pick up Shayla\'s Secian link, "hello!" [r-1]'}},{"SECIAN"},"ALL")
  eq(view.chat_output.hechoes[1],"#75857c[20:12]#r #8fcbd4SECIAN#r")
  local found=false; for _,key in ipairs(view.chat_filter_order) do if key==ChatChannels.linkFilter then found=true end end
  eq(found,true)
end)

test("view owns a scrollable chat panel above the main console",function()
  local view=chatView()
  eq(view.chat_container~=nil,true); eq(view.chat_tabs~=nil,true); eq(view.chat_output~=nil,true)
  eq(view.chat_output.parent,view.chat_container); eq(view.chat_output.scrollBar,true); eq(view.chat_output.horizontalScrollBar,false)
end)

test("attribute strip spans the center header above the chatbox",function()
  local layout=require("layout").compute(1920,1080); local view=chatView(); view:applyLayout(layout)
  eq(view.attribute_strip.x,layout.console_left); eq(view.attribute_strip.y,0)
  eq(view.attribute_strip.width<=layout.console_width+layout.console_gutter,true); eq(view.attribute_strip.x+view.attribute_strip.width<=1920-layout.right,true); eq(view.attribute_strip.height,layout.header_height)
  eq(layout.attribute_strip_font>=10,true); eq(layout.attribute_strip_font<=14,true)
end)

test("chat panel occupies the center while side cards stay at the header",function()
  local layout=require("layout").compute(1920,1080); local view=chatView(); view:applyLayout(layout)
  eq(view.header.height,layout.header_height)
  eq(view.chat_container.x,layout.chat_x); eq(view.chat_container.y,layout.header_height)
  eq(view.chat_container.width,layout.chat_width); eq(view.chat_container.height,layout.chat_height)
  eq(view.identity.y,layout.header_height); eq(view.left.y,layout.header_height)
  eq(view.details.y,view.identity.y+view.identity.height+10)
  if view.equipment.visible then eq(view.equipment.y,view.details.y+view.details.height+10) end
end)
test("clock occupies the top-right header rail across responsive modes",function()
  local wide=require("layout").compute(1920,1080); local view=chatView(); view:applyLayout(wide)
  eq(view.clock_header.x,"100%-"..wide.right); eq(view.clock_header.y,0); eq(view.clock_header.width,wide.right); eq(view.clock_header.height,wide.header_height)
  local compact=require("layout").compute(760,700); view:applyLayout(compact)
  eq(view.clock_header.x,"50%"); eq(view.clock_header.y,0); eq(view.clock_header.width,"50%"); eq(view.clock_header.height,compact.header_height)
end)

test("chat rendering keeps only the newest thousand and isolates untrusted text from color markup",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080)); local entries={}
  for index=1,1001 do entries[index]={category="ROOM",timestamp="2026-08-31T13:00:00-04:00",line="line-"..index} end
  entries[1001].line="<b>owned &\n\27[31m"
  view:renderChat(entries,{"ROOM","QUEST<script>","EVENTS\n"},"ALL")
  eq(#view.chat_output.echoes,1000); eq(view.chat_output.echoes[1]:find("line-2",1,true)~=nil,true)
  local last=view.chat_output.echoes[#view.chat_output.echoes]
  eq(last:find("<b>owned &",1,true)~=nil,true); eq(last:find("\n\27",1,true),nil)
  eq(view.chat_output.hechoes[#view.chat_output.hechoes]:find("#75857c",1,true)~=nil,true)
end)

local function copiedChatEntries(entries)
  local copied={}
  for index,entry in ipairs(entries) do copied[index]={}; for key,value in pairs(entry) do copied[index][key]=value end end
  return copied
end
local function finiteChatBuffer(output,limit,batch,supportsSizing)
  output.bufferLimit=limit; output.bufferBatch=batch; output.evictedLines=0
  local echo=output.echo
  function output:echo(value,color)
    echo(self,value,color)
    while self.lastLine>self.bufferLimit do
      self.lastLine=self.lastLine-self.bufferBatch; self.evictedLines=self.evictedLines+self.bufferBatch
      local retained={}
      for _,range in ipairs(self.renderedEntries) do
        if range.last>self.bufferBatch then retained[#retained+1]={first=math.max(1,range.first-self.bufferBatch),last=range.last-self.bufferBatch} end
      end
      self.renderedEntries=retained
    end
  end
  if supportsSizing then
    function output:setBufferSize(lines,deletion)
      self.bufferLimit=lines; self.bufferBatch=deletion; self.bufferSizeCalls=(self.bufferSizeCalls or 0)+1
    end
  end
end

test("chat display matching preserves a healthy adopted display and reading position",function()
  local view=chatView(); local entries={}
  for index=1,12 do entries[index]={schema=1,timestamp="2026-10-04T12:00:00Z",character="Synthetic",category="ROOM",speaker="Test",target="",language="Common",message="message-"..index,line=string.rep("wrapped-"..index.." ",40),source="test"} end
  view:renderChat(entries,{"ROOM","QUEST"},"room"); local output=view.chat_output
  output.currentScroll=view.chat_line_ranges[5].first+1
  local line,clears,scrolls,ranges=output.currentScroll,output.clearCalls,#output.scrollCalls,view.chat_line_ranges
  assert(view:prepareForReuse(view.settings)); local buttons=view.chat_buttons
  eq(view:chatDisplayMatches(copiedChatEntries(entries),{"ROOM","QUEST"},"ROOM"),true)
  eq(output.clearCalls,clears); eq(#output.scrollCalls,scrolls); eq(output.currentScroll,line)
  eq(view.chat_line_ranges,ranges); eq(view.chat_buttons,buttons)
  -- A healthy view rendered by the previous runtime may have only its ranges.
  view.chat_last_line=nil
  eq(view:chatDisplayMatches(copiedChatEntries(entries),{"ROOM","QUEST"},"ROOM"),true)
end)

test("chat display matching compares every scalar record field and filter categories",function()
  local view=chatView(); local entries={{schema=1,timestamp="2026-10-04T12:00:00Z",character="Synthetic",category="ROOM",speaker="Test",target="Target",language="Common",message="message",line="line",source="test"}}
  view:renderChat(entries,{"ROOM","QUEST"},"ALL")
  for _,field in ipairs({"schema","timestamp","character","category","speaker","target","language","message","line","source"}) do
    local copied=copiedChatEntries(entries); copied[1][field]=field=="schema" and 2 or "changed"
    eq(view:chatDisplayMatches(copied,{"ROOM","QUEST"},"ALL"),false)
  end
  eq(view:chatDisplayMatches(entries,{"ROOM","QUEST"},"ROOM"),false)
  eq(view:chatDisplayMatches(entries,{"QUEST","ROOM"},"ALL"),false)
  eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false)
  eq(view:chatDisplayMatches({}, {"ROOM","QUEST"},"ALL"),false)
  local copied=copiedChatEntries(entries); copied[1].schema="1"
  eq(view:chatDisplayMatches(copied,{"ROOM","QUEST"},"ALL"),false)
  copied=copiedChatEntries(entries); copied[1].source={}
  eq(view:chatDisplayMatches(copied,{"ROOM","QUEST"},"ALL"),false)
end)

test("chat display matching compares only the requested latest thousand entries",function()
  local view=chatView(); local entries={}
  for index=1,1200 do entries[index]={category="ROOM",line="line-"..index} end
  view:renderChat(entries,{"ROOM"},"ALL"); local copied=copiedChatEntries(entries)
  copied[1].line="outside the display"
  eq(#view.chat_entries,1000); eq(view:chatDisplayMatches(copied,{"ROOM"},"ALL"),true)
  copied[201].line="changed visible record"
  eq(view:chatDisplayMatches(copied,{"ROOM"},"ALL"),false)
end)

test("chat display matching rejects empty truncated extended and unverifiable native buffers",function()
  local view=chatView(); local entries={{category="ROOM",line=string.rep("wrapped ",40)},{category="ROOM",line="last"}}
  view:renderChat(entries,{"ROOM"},"ALL"); local output=view.chat_output; local last=output.lastLine
  for _,nativeLast in ipairs({0,last-1,last+1}) do output.lastLine=nativeLast; eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false) end
  output.lastLine=last; eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),true)
  local getLast=output.getLastLineNumber
  function output:getLastLineNumber() error("synthetic unavailable buffer") end
  eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false)
  function output:getLastLineNumber() return nil end
  eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false)
  output.getLastLineNumber=getLast
  view.chat_line_ranges[2].first=view.chat_line_ranges[2].first+1
  eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false)
  view:renderChat(entries,{"ROOM"},"ALL"); view.chat_line_ranges[2]=nil
  eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false)
end)

test("chat display matching accepts a rendered empty filter and rejects an unrendered view",function()
  local view=chatView(); eq(view:chatDisplayMatches({}, {},"ALL"),false)
  view:renderChat({}, {"ROOM"},"PRIVATE")
  eq(view:chatDisplayMatches({}, {"ROOM"},"private"),true)
  view.chat_output.lastLine=1; eq(view:chatDisplayMatches({}, {"ROOM"},"PRIVATE"),false)
end)

test("copied chat anchors retain the same wrapped record and offset after bounded append",function()
  local view=chatView(); local entries={}
  for index=1,1000 do entries[index]={schema=1,timestamp="2026-10-04T12:00:00Z",character="Synthetic",category="ROOM",speaker="Test",target="",language="Common",message="message-"..index,line=string.rep("wrapped-"..index.." ",40),source="test"} end
  view:renderChat(entries,{"ROOM"},"ROOM"); local output=view.chat_output
  output.currentScroll=view.chat_line_ranges[100].first+2
  local copied=copiedChatEntries(entries); copied[1001]={category="ROOM",line="new message"}
  view:renderChat(copied,{"ROOM"},"ROOM")
  eq(#view.chat_entries,1000); eq(view.chat_entries[99].message,"message-100")
  eq(output.currentScroll,view.chat_line_ranges[99].first+2)
  output.currentScroll=output.lastLine; copied[1002]={category="ROOM",line="next message"}
  view:renderChat(copiedChatEntries(copied),{"ROOM"},"ROOM")
  eq(output.scrollCalls[#output.scrollCalls],"bottom")
end)

test("synthetic finite buffers demonstrate wrapped eviction without a sizing API",function()
  local view=chatView(); local output=view.chat_output; finiteChatBuffer(output,10000,1000,false)
  local entries={}; for index=1,1000 do entries[index]={category="ROOM",line=string.rep("wrapped message ",100)} end
  view:renderChat(entries,{"ROOM"},"ALL")
  assert(output.evictedLines>0); assert(#output.renderedEntries<1000)
  eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),false)
end)

test("bounded native sizing prevents synthetic wrapped eviction and stays finite",function()
  local view=chatView(); local output=view.chat_output; finiteChatBuffer(output,10000,1000,true)
  local entries={}; for index=1,1000 do entries[index]={category="ROOM",line=string.rep("wrapped message ",100)} end
  view:renderChat(entries,{"ROOM"},"ALL")
  eq(output.evictedLines,0); eq(#output.renderedEntries,1000); eq(#view.chat_entries,1000)
  assert(output.bufferLimit>10000 and output.bufferLimit<=100000)
  assert(output.bufferBatch>0 and output.bufferBatch<output.bufferLimit)
  eq(view:chatDisplayMatches(copiedChatEntries(entries),{"ROOM"},"ALL"),true)
  local calls=output.bufferSizeCalls; view:renderChat(entries,{"ROOM"},"ALL"); eq(output.bufferSizeCalls,calls)
  entries[1].line=string.rep("large ",20000); output.wrap=1
  view:renderChat(entries,{"ROOM"},"ALL"); assert(output.bufferLimit<=100000); assert(output.evictedLines>0)
end)

test("chat rendering tolerates native buffer sizing failures",function()
  for _,failure in ipairs({"throw","reject","error"}) do
    local view=chatView()
    function view.chat_output:setBufferSize()
      if failure=="throw" then error("synthetic sizing failure") elseif failure=="reject" then return false else return nil,"synthetic sizing failure" end
    end
    local entries={{category="ROOM",line="synthetic message"}}
    eq(view:renderChat(entries,{"ROOM"},"ALL"),true)
    eq(view:chatDisplayMatches(entries,{"ROOM"},"ALL"),true)
  end
end)

test("WORLD is a reserved default tab and preserves all existing custom tab order",function()
  eq(table.concat(View.chatFilterOrder({},nil),","),"ALL,ROOM,PRIVATE,MENTAL,DRAGON,PSYCIAN,STAFF,COMBAT,WORLD")
  local preferred={"QUEST","STAFF","SECIAN","ALL","COMBAT","ROOM","PRIVATE","CONTACT","ESP","DRAGON","EVENTS"}
  local categories={"EVENTS","QUEST","SECIAN","WORLD","world"}
  local order=View.chatFilterOrder(categories,preferred)
  eq(table.concat(order,","),"QUEST,STAFF,SECIAN,ALL,COMBAT,ROOM,PRIVATE,MENTAL,DRAGON,EVENTS,PSYCIAN,WORLD")
  local worldFirst=View.chatFilterOrder(categories,{"world","QUEST","STAFF","WORLD"})
  eq(worldFirst[1],"WORLD"); eq(worldFirst[2],"QUEST"); eq(worldFirst[3],"STAFF")
  local count=0; for _,key in ipairs(worldFirst) do if key=="WORLD" then count=count+1 end end; eq(count,1)
end)

test("LINK replaces every mental and racial source tab across viewport sizes",function()
  local view=chatView(); local calls={}
  view.settings.chat.tab_order={"STAFF","CONTACT","DRAGON","ESP","WORLD"}
  view:setChatFilterCallback(function(category) calls[#calls+1]=category; return true end)
  for _,width in ipairs({280,420,1000,1920}) do
    view:applyLayout(require("layout").compute(width,800))
    view:renderChat({},{"ESP","CONTACT","PSYCIAN","SECIAN"},"ESP")
    eq(view.chat_active_filter,"MENTAL")
    local count=0; local psycian=false
    for _,key in ipairs(view.chat_filter_order) do
      if key==ChatChannels.linkFilter then count=count+1 end
      if key=="PSYCIAN" then psycian=true end
      assert(key~="ESP" and key~="CONTACT")
    end
    eq(count,1); eq(psycian,false); eq(view.chat_filter_order[1],"STAFF"); eq(view.chat_filter_order[2],ChatChannels.linkFilter)
    view:renderChat({},{},"PSYCIAN")
    local active=false
    for _,button in ipairs(view.chat_buttons) do
      assert(button.x+button.width<=view.layout.chat_width)
      if button.category==ChatChannels.linkFilter then active=true; button.click(); eq(calls[#calls],ChatChannels.linkFilter) end
    end
    eq(active,true)
  end
  view:delete()
end)
test("MENTAL and PSYCIAN show-in-ALL controls remain separate and preserve legacy OFF choices",function()
  local view=chatView(); local calls={}
  view:setChatAllSources({ESP=false,CONTACT=false,STAFF=true})
  eq(view.chat_all_sources.MENTAL,false); eq(view.chat_all_sources.PSYCIAN,false)
  eq(view.chat_all_source_buttons.ESP,nil); eq(view.chat_all_source_buttons.CONTACT,nil)
  view:setOptionsActionCallback(function(action,key,value)
    eq(action,"chat_all_source"); calls[#calls+1]={key,value}; return value
  end)
  eq(view.chat_all_source_buttons.MENTAL.click(),true); eq(calls[#calls][1],"MENTAL")
  eq(view.chat_all_sources.MENTAL,true); eq(view.chat_all_sources.PSYCIAN,false)
  eq(view.chat_all_source_buttons.PSYCIAN.click(),true); eq(calls[#calls][1],"PSYCIAN")
  eq(view.chat_all_sources.PSYCIAN,true)
  view:delete()
end)
test("chat text relabels historical Psycian and generic links without changing their originals",function()
  local theme={accent="#ddbb77",text="#ffffff",jade="#99cc99",muted="#888888"}
  local oldPsycian={category="ESP",line='You pick up Fiora\'s Psycian link, "hello" [r-1]'}
  local oldMental={category="DRAGON",line='You pick up Tester\'s mental link, "hello"'}
  assert(View.chatLine(oldPsycian,theme,false):find("PSYCIAN",1,true)); eq(oldPsycian.category,"ESP")
  assert(View.chatLine(oldMental,theme,false):find("MENTAL",1,true)); eq(oldMental.category,"DRAGON")
end)
test("WORLD arrivals use the editable green style and preserve the full statement",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800))
  local line=" ** Obatalla Ogoun just arrived in the world."
  view:renderChat({{category="WORLD",speaker="Obatalla Ogoun",message="just arrived in the world.",line=line}},{"WORLD"},"WORLD")
  local style=assert(require("color_styles").resolve({},"world_arrival")); local rgb=assert(require("color_styles").toRGB(style.foreground))
  assert(rgb[2]>rgb[1] and rgb[2]>rgb[3],"arrival default must be green")
  eq(view.chat_output.hechoes[1],style.foreground.."WORLD#r")
  eq(view.chat_output.echoFormats[1].foreground,style.foreground)
  eq(view.chat_output.echoes[1]," "..line.."\n")
  eq(view.chat_active_filter,"WORLD"); eq(view.chat_filter_order[#view.chat_filter_order],"WORLD")
end)

test("WORLD departures including unexpected departures use the editable red style",function()
  local Styles=require("color_styles"); local style=assert(Styles.resolve({},"world_departure")); local rgb=assert(Styles.toRGB(style.foreground))
  assert(rgb[1]>rgb[2] and rgb[1]>rgb[3],"departure default must be red")
  local view=chatView(); local entries={}
  for _,message in ipairs({"has left the world.","has left the world unexpectedly."}) do
    entries[#entries+1]={category="WORLD",speaker="Obatalla Ogoun",message=message,line=" ** Obatalla Ogoun "..message}
  end
  entries[#entries+1]={category="ROOM",message="normal text",line="normal text"}
  view:renderChat(entries,{"WORLD","ROOM"},"ALL")
  for index=1,2 do eq(view.chat_output.hechoes[index],style.foreground.."WORLD#r"); eq(view.chat_output.echoFormats[index].foreground,style.foreground) end
  eq(view.chat_output.echoFormats[3].foreground,nil); eq(view.chat_output.echoFormats[3].background,nil)
  eq(view.chat_output.echoFormats[3].bold,nil); eq(view.chat_output.echoFormats[3].underline,nil)
  eq(view.chat_output.formatResets,2)
end)

test("WORLD chat rendering honors saved foreground highlight bold and underline without interpreting game text",function()
  local view=chatView(); local styles={world_arrival={foreground="#1289AB",background="#233445",bold=true,underline=true},world_departure={foreground="#E84B98",background=false,bold=false,underline=false}}
  assert(view:setColorStyles({styles=styles}))
  local line=" ** #123456<player>& just arrived in the world."
  view:renderChat({{category="WORLD",speaker="#123456<player>&",message="just arrived in the world.",line=line},{category="WORLD",message="has left the world unexpectedly.",line=" ** Test has left the world unexpectedly."}},{"WORLD"},"WORLD")
  eq(view.chat_output.hechoes[1],"#1289ABWORLD#r"); eq(view.chat_output.hechoes[2],"#E84B98WORLD#r")
  eq(view.chat_output.echoes[1]," "..line.."\n")
  local rendered=view.chat_output.echoFormats[1]
  eq(rendered.foreground,"#1289AB"); eq(rendered.background,"#233445"); eq(rendered.bold,true); eq(rendered.underline,true)
  eq(view.chat_output.echoFormats[2].background,nil); eq(view.chat_output.echoFormats[2].bold,false); eq(view.chat_output.echoFormats[2].underline,false)
  eq(view.chat_output.currentFg,nil); eq(view.chat_output.currentBg,nil)
end)

test("WORLD highlighting controls never disable WORLD capture or dedicated display",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showColorSettings()
  eq(view.color_option_buttons.world.option_text,"WORLD ARRIVALS / DEPARTURES"); eq(view.color_options.world,true)
  assert(view.color_style_by_id.world_arrival); assert(view.color_style_by_id.world_departure)
  view:setColorOptionsCallback(function(key,wanted)
    eq(key,"world"); view:setColorStyles({world_enabled=wanted}); return wanted
  end)
  eq(view.color_option_buttons.world.click(),false); eq(view.color_options.world,false)
  local entry={category="WORLD",message="just arrived in the world.",line=" ** Test just arrived in the world."}
  for _,config in ipairs({{world_enabled=false},{enabled=false},{styles={world_arrival={enabled=false}}}}) do
    assert(view:setColorStyles(config)); view:renderChat({entry},{"WORLD"},"WORLD")
    eq(#view.chat_entries,1); eq(view.chat_active_filter,"WORLD")
    eq(view.chat_output.hechoes[1],"#9eafc6WORLD#r"); eq(view.chat_output.echoFormats[1].foreground,nil)
    eq(view.chat_output.echoes[1]," "..entry.line.."\n")
  end
  view:setColorStyles({}); eq(view.color_options.world,true)
  for _,options in ipairs({{world=false},{enabled=false,world=true}}) do
    view:setColorOptions(options); view:renderChat({entry},{"WORLD"},"WORLD")
    eq(#view.chat_entries,1); eq(view.chat_output.echoFormats[1].foreground,nil)
  end
  view:setColorOptions({enabled=true,world=true})
  local message="just arrived in the world. and said something unrelated"
  view:renderChat({{category="WORLD",message=message,line=message}},{"WORLD"},"WORLD")
  eq(view.chat_output.hechoes[1],"#9eafc6WORLD#r"); eq(view.chat_output.echoFormats[1].foreground,nil)
end)

test("WORLD arrival and departure styles have editable previews in Color Settings",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1200,800)); view:showColorSettings()
  view.color_settings_styles_tab.click()
  for _,case in ipairs({{"world_arrival","#5AA569","just arrived in the world."},{"world_departure","#CD3E3E","has left the world."}}) do
    local id,color,sample=case[1],case[2],case[3]
    assert(view.color_style_rows[id]); assert(view:selectColorStyle(id))
    eq(view.color_style_fields.foreground.input.text,color); assert(view.color_style_preview.message:find(sample,1,true))
    view.color_style_fields.foreground.input:print("#12AB34"); view:previewColorStyle()
    assert(view.color_style_preview.message:find("#12AB34",1,true)); assert(view.color_style_preview.message:find(sample,1,true))
    view:cancelColorStyle()
  end
end)

test("WORLD remains selectable through narrow overflow and its active tab stays bounded",function()
  local layout=require("layout").compute(280,700); local view=chatView(); view:applyLayout(layout)
  local entries={{category="WORLD",line=" ** Xlade Vespar just arrived in the world."}}; local selected
  view:setChatFilterCallback(function(category) selected=category; view:renderChat(category=="WORLD" and entries or {},{"WORLD"},category); return true end)
  view:renderChat({}, {"WORLD"}, "ALL")
  local found=false; for _,key in ipairs(view.chat_overflow_categories) do if key=="WORLD" then found=true end end; eq(found,true)
  for _=1,#view.chat_filter_order do if selected=="WORLD" then break end; view.chat_overflow_button.click() end
  eq(selected,"WORLD"); eq(view.chat_active_filter,"WORLD"); eq(#view.chat_entries,1)
  local visible=false
  for _,button in ipairs(view.chat_buttons) do
    if button.category=="WORLD" then visible=true end
    eq(button.x>=0 and button.x+button.width<=layout.chat_width,true)
  end
  eq(visible,true)
end)

test("WORLD can be moved first and its saved position survives wide and narrow layouts",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080)); local saved
  view:setChatOrderCallback(function(order) saved=table.concat(order,","); return true end)
  view:renderChat({}, {"WORLD"}, "WORLD"); assert(view:reorderChatTab("WORLD",1))
  eq(saved,"WORLD,ALL,ROOM,PRIVATE,"..ChatChannels.linkFilter..",STAFF,COMBAT")
  for _,width in ipairs({280,1200,1920}) do
    view:applyLayout(require("layout").compute(width,800))
    eq(view.chat_filter_order[1],"WORLD"); eq(table.concat(view.settings.chat.combined_tab_order,","),saved)
    eq(view.chat_active_filter,"WORLD")
  end
end)

test("WORLD Show in ALL defaults ON and turning it OFF leaves dedicated capture and history intact",function()
  local history=require("chat_history").new(); local view=chatView(); local sources={ROOM=true,COMBAT=false}
  assert(history:append({category="WORLD",speaker="Obatalla Ogoun",message="just arrived in the world.",line=" ** Obatalla Ogoun just arrived in the world."},100))
  assert(history:append({category="WORLD",speaker="Obatalla Ogoun",message="has left the world.",line=" ** Obatalla Ogoun has left the world."},101))
  view:setChatAllSources(sources); view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
  eq(view.chat_all_source_order[#view.chat_all_source_order],"WORLD"); eq(view.chat_all_sources.WORLD,true)
  eq(view.chat_all_source_buttons.WORLD.option_text,"WORLD"); assert(view.chat_all_source_buttons.WORLD.message:find("WORLD: ON",1,true))
  view:setOptionsActionCallback(function(action,key,wanted) eq(action,"chat_all_source"); eq(key,"WORLD"); sources[key]=wanted; return wanted end)
  view:renderChat(history:entries("WORLD",sources),history:categories(),"WORLD")
  eq(view.chat_all_source_buttons.WORLD.click(),false); eq(#view.chat_entries,2); eq(#history:entries("WORLD",sources),2)
  assert(view.chat_all_source_buttons.WORLD.message:find("WORLD: OFF",1,true)); eq(sources.COMBAT,false); eq(sources.ROOM,true)
  view:renderChat(history:entries("ALL",sources),history:categories(),"ALL"); eq(#view.chat_entries,0)
  assert(history:append({category="WORLD",speaker="Xlade Vespar",message="just arrived in the world.",line=" ** Xlade Vespar just arrived in the world."},102))
  view:renderChat(history:entries("ALL",sources),history:categories(),"ALL"); eq(#view.chat_entries,0)
  view:renderChat(history:entries("WORLD",sources),history:categories(),"WORLD"); eq(#view.chat_entries,3)
  eq(view.chat_all_source_buttons.WORLD.click(),true)
  view:renderChat(history:entries("ALL",sources),history:categories(),"ALL"); eq(#view.chat_entries,3); eq(#history.items,3)
end)

test("WORLD sound controls keep all 55 legacy custom tabs accessible without dropping preferences",function()
  local Sounds=require("chat_sounds"); local config=Sounds.defaults(); config.tabs.WORLD=nil
  local preferred={}
  for _,key in ipairs(Sounds.tabOrder) do if key~="WORLD" then preferred[#preferred+1]=key end end
  for index=1,55 do
    local key="CUSTOM "..index; preferred[#preferred+1]=key
    config.tabs[key]={enabled=index%2==0,sound="contact"}
  end
  eq(#preferred,64)
  local view=chatView(nil,nil,nil,nil,config); view.settings.chat.tab_order=preferred
  view:applyLayout(require("layout").compute(320,700)); view:renderChat({},preferred,"WORLD"); view:showChatSettings()
  eq(#view.chat_sound_order,Sounds.MAX_TABS); eq(view.chat_filter_order[#view.chat_filter_order],"WORLD")
  local combined=ChatChannels.combinedOrder(preferred,preferred)
  for index,key in ipairs(combined) do eq(view.chat_filter_order[index],key) end
  for index=1,55 do
    local key="CUSTOM "..index; local row=view.chat_sound_rows[key]; assert(row)
    eq(view:chatSoundSetting(key).enabled,index%2==0); eq(view:chatSoundSetting(key).sound,"contact")
    eq(row.preview.visible,true); eq(row.preview.y+row.preview.height<=view.chat_settings_content.content_height,true)
  end
  eq(view:chatSoundSetting("WORLD").enabled,false); eq(view:chatSoundSetting("WORLD").sound,"world")
  assert(View.validateReusable(view,view.settings))
end)

test("WORLD sound settings are accessible while OFF and saved preferences survive view reuse",function()
  local config={volume=35,tabs={STAFF={enabled=false,sound="private"},QUEST={enabled=true,sound="dragon"}}}
  local view=chatView(nil,nil,nil,nil,config); view.settings.chat.tab_order={"QUEST","STAFF","ALL"}
  view:applyLayout(require("layout").compute(1200,800)); view:showChatSettings()
  local row=view.chat_sound_rows.WORLD; eq(view:chatSoundSetting("WORLD").enabled,false); eq(view:chatSoundSetting("WORLD").sound,"world")
  eq(row.preview.visible,true); assert(row.choice.message:find("World Notice",1,true)); assert(row.enabled.message:find("OFF",1,true))
  local calls={}; view:setOptionsActionCallback(function(action,tab,value) calls[#calls+1]={action,tab,value}; return action=="chat_sound_preview" and true or value end)
  eq(row.preview.click(),true); eq(calls[1][1],"chat_sound_preview"); eq(calls[1][2],"WORLD"); eq(calls[1][3],"world")
  eq(view:chatSoundSetting("WORLD").enabled,false); eq(row.enabled.click(),true); eq(row.next.click(),"all")
  assert(view:prepareForReuse(view.settings)); view:showChatSettings()
  eq(view:chatSoundSetting("WORLD").enabled,true); eq(view:chatSoundSetting("WORLD").sound,"all"); eq(view.chat_sound_rows.WORLD,row)
  eq(view:chatSoundSetting("STAFF").enabled,false); eq(view:chatSoundSetting("STAFF").sound,"private")
  eq(view:chatSoundSetting("QUEST").enabled,true); eq(view:chatSoundSetting("QUEST").sound,"dragon"); eq(view.chat_sounds.volume,35)
  eq(table.concat(view.settings.chat.tab_order,","),"QUEST,STAFF,ALL")
end)

test("reusable sound views require the reserved WORLD row",function()
  local view=chatView(); assert(View.validateReusable(view,view.settings))
  view.chat_sound_rows.WORLD.preview=nil
  local ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("sound control",1,true))
  view=chatView(); table.remove(view.chat_sound_order,#view.chat_sound_order)
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("sound tabs",1,true))
end)

-- Exercise the registered UI callbacks through Main, Controller and the native
-- console double. All records and storage are synthetic; no profile is opened.
local function partitionedChatView(order)
  local rows={
    {category="CONTACT",line='Sable thinks to you, "Synthetic direct."'},
    {category="WHISPER",line='Sable whispers to you, "Synthetic whisper."'},
    {category="MENTAL",source="outgoing",target="Sable",line="Synthetic named contact."},
    {category="ESP",line='Sable (ESP): "Synthetic global."'},
    {category="PRIVATE",line='You pick up Sable\'s Dragon link, "Synthetic legacy shared." [r-1]'},
    {category="WHISPER",line='You pick up Sable\'s mental link, "Synthetic mislabeled shared." [r-1]'},
    {category="PRIVATE",line='Sable thinks to you, "Synthetic legacy direct."'},
    {category="MENTAL",source="outgoing",target="all",line="Synthetic outgoing global."},
    {category="SECIAN",line='You pick up Sable\'s Secian link, "Synthetic racial." [r-1]'},
    {category="LINK",source="custom",line="Synthetic personal LINK."},
    {category="LINK VIEW",source="custom",line="Synthetic personal LINK VIEW."},
  }
  for index,entry in ipairs(rows) do
    entry.message="synthetic-ui-"..index; entry.source=entry.source or "test"
    entry.timestamp="2026-10-24T12:00:00Z"
  end
  local adapter={next=0,appends=0}
  function adapter:epoch() return 100 end
  function adapter:addLineTrigger() self.next=self.next+1; return self.next end
  function adapter:killTrigger() end
  function adapter:addEvent() self.next=self.next+1; return self.next end
  function adapter:killEvent() end
  function adapter:createChatStorage()
    return {loadRecent=function() return rows end,
      append=function() adapter.appends=adapter.appends+1; return true end,
      close=function() return true end}
  end
  local view=chatView(nil,nil,nil,nil,nil,nil,nil,{combined_tab_order=order})
  view:applyLayout(require("layout").compute(1920,1080))
  local hud=require("main").new(adapter,view.settings); hud.view=view
  assert(hud:startChat())
  return view,hud,adapter,rows
end

local partitionedChatExpected={
  PRIVATE={1,2,3,7}, [ChatChannels.linkFilter]={4,5,6,8,9},
  LINK={10}, ["LINK VIEW"]={11},
}
local function assertPartitionedChat(view,hud,rows,filter)
  eq(hud.chat.filter,filter); eq(view.chat_active_filter,filter)
  local expected=partitionedChatExpected[filter]
  eq(#view.chat_entries,#expected); eq(#view.chat_output.echoes,#expected)
  for index,source in ipairs(expected) do
    eq(view.chat_entries[index].message,rows[source].message)
    local _,text=View.chatLine(view.chat_entries[index],view.settings.theme,view.settings.chat.timestamps,
      view.color_styles_config or {},view.color_options)
    eq(view.chat_output.echoes[index],text)
  end
  local active=0
  for _,button in ipairs(view.chat_buttons) do
    if tostring(button.style):find("background:#26382d;",1,true) then
      active=active+1; eq(button.category,filter)
    end
  end
  eq(active,1)
  -- Projection must not relabel persisted/handoff records.
  eq(rows[5].category,"PRIVATE"); eq(rows[6].category,"WHISPER"); eq(rows[7].category,"PRIVATE")
  eq(view:chatDisplayMatches(hud.chat:entries(),hud.chat.history:categories(),filter),true)
end
local function partitionedChatButton(view,filter)
  for _,button in ipairs(view.chat_buttons) do if button.category==filter then return button end end
  error("synthetic tab is not visible: "..filter)
end
local function clickPartitionedChat(view,hud,rows,filter,release)
  local button=partitionedChatButton(view,filter); local clears=view.chat_output.clearCalls
  if release then
    local before=hud.chat.filter
    button.click({button="LeftButton",globalX=100})
    eq(hud.chat.filter,before); eq(view.chat_output.clearCalls,clears)
    button.release({button="LeftButton",globalX=101})
  else assert(button.click()) end
  eq(view.chat_output.clearCalls,clears+1)
  assertPartitionedChat(view,hud,rows,filter)
end

test("PRIVATE and reserved LINK click and release callbacks repaint distinct synthetic histories",function()
  local view,hud,adapter,rows=partitionedChatView()
  for _,release in ipairs({false,true}) do
    for _,filter in ipairs({"PRIVATE",ChatChannels.linkFilter,"PRIVATE",ChatChannels.linkFilter,"LINK","LINK VIEW"}) do
      clickPartitionedChat(view,hud,rows,filter,release)
    end
  end
  eq(adapter.appends,0); assert(hud.chat:shutdown())
end)

test("sorted and dragged PRIVATE LINK tabs keep their category callbacks and output",function()
  local view,hud,adapter,rows=partitionedChatView(
    {"ALL","COMBAT","LINK","LINK VIEW","PRIVATE","ROOM","STAFF","WORLD",ChatChannels.linkFilter})
  for _,filter in ipairs({"PRIVATE",ChatChannels.linkFilter,"LINK","PRIVATE"}) do
    clickPartitionedChat(view,hud,rows,filter,true)
  end
  for _,filter in ipairs({ChatChannels.linkFilter,"PRIVATE"}) do
    local button=partitionedChatButton(view,filter); local before=hud.chat.filter
    local clears=view.chat_output.clearCalls
    button.click({button="LeftButton",globalX=1000})
    button.release({button="LeftButton",globalX=0})
    eq(view.chat_filter_order[1],filter); eq(view.settings.chat.combined_tab_order[1],filter)
    eq(hud.chat.filter,before); eq(view.chat_output.clearCalls,clears)
    for _,nextFilter in ipairs({ChatChannels.linkFilter,"PRIVATE","LINK","LINK VIEW"}) do
      clickPartitionedChat(view,hud,rows,nextFilter,true)
    end
  end
  eq(adapter.appends,0); assert(hud.chat:shutdown())
end)

test("overflow selection promotes PRIVATE and reserved LINK without stale displayed output",function()
  local view,hud,adapter,rows=partitionedChatView(
    {"ALL","ROOM","STAFF","COMBAT","WORLD","PRIVATE",ChatChannels.linkFilter,"LINK","LINK VIEW"})
  view:applyLayout(require("layout").compute(280,700))
  local seen={}
  for index=1,40 do
    local hidden=view.chat_overflow_categories; assert(#hidden>0)
    local expected=hidden[((view.chat_overflow_cursor or 0)%#hidden)+1]
    view.chat_overflow_button.click({button="LeftButton"})
    eq(hud.chat.filter,expected); eq(view.chat_active_filter,expected)
    if partitionedChatExpected[expected] then
      assertPartitionedChat(view,hud,rows,expected); seen[expected]=(seen[expected] or 0)+1
      -- The promoted active tab must still work through its release callback.
      clickPartitionedChat(view,hud,rows,expected,true)
    end
  end
  assert((seen.PRIVATE or 0)>1); assert((seen[ChatChannels.linkFilter] or 0)>1)
  eq(adapter.appends,0); assert(hud.chat:shutdown())
end)

test("chat refresh between PRIVATE press and release keeps the pending selection",function()
  local view,hud,adapter,rows=partitionedChatView()
  clickPartitionedChat(view,hud,rows,ChatChannels.linkFilter,true)
  local button=partitionedChatButton(view,"PRIVATE")
  button.click({button="LeftButton",globalX=100})
  hud.chat:notify()
  eq(view.chat_tabs_refresh_pending,true); eq(hud.chat.filter,ChatChannels.linkFilter)
  button.release({button="LeftButton",globalX=100})
  assertPartitionedChat(view,hud,rows,"PRIVATE"); eq(view.chat_tabs_refresh_pending,nil)
  eq(adapter.appends,0); assert(hud.chat:shutdown())
end)

test("adopted PRIVATE LINK displays rebind callbacks and repair the opposite or cleared console",function()
  for _,filter in ipairs({"PRIVATE",ChatChannels.linkFilter}) do
    for _,mode in ipairs({"matching","opposite","cleared"}) do
      local view,old,adapter,rows=partitionedChatView()
      clickPartitionedChat(view,old,rows,filter,true)
      local handoff=old.chat:handoff(); assert(old.chat:shutdown())
      if mode=="opposite" then
        local opposite=filter=="PRIVATE" and ChatChannels.linkFilter or "PRIVATE"
        view:renderChat(old.chat.history:entries(opposite,nil,true),old.chat.history:categories(),opposite)
      elseif mode=="cleared" then view.chat_output:clear() end
      assert(view:prepareForReuse(view.settings))
      local clears=view.chat_output.clearCalls
      local hud=require("main").new(adapter,view.settings); hud.view=view
      hud.chat_handoff=handoff; hud.view_adopted=true
      assert(hud:startChat())
      eq(view.chat_output.clearCalls,clears+(mode=="matching" and 0 or 1))
      assertPartitionedChat(view,hud,rows,filter)
      for _,nextFilter in ipairs({ChatChannels.linkFilter,"PRIVATE",ChatChannels.linkFilter}) do
        clickPartitionedChat(view,hud,rows,nextFilter,true)
      end
      eq(old.chat.filter,filter); eq(old.chat.started,false)
      eq(adapter.appends,0); assert(hud.chat:shutdown())
    end
  end
end)

test("chat tabs stay inside narrow panels and expose deterministic overflow",function()
  local layout=require("layout").compute(280,700); local view=chatView(); view:applyLayout(layout); local selected
  view:setChatFilterCallback(function(category) selected=category end)
  view:renderChat({}, {"QUEST","EVENTS","QUEST<script>","LINE\nBREAK"}, "ALL")
  eq(table.concat(view.chat_filter_order,","),"ALL,ROOM,PRIVATE,"..ChatChannels.linkFilter..",STAFF,COMBAT,WORLD,QUEST,EVENTS")
  eq(#view.chat_overflow_categories>0,true)
  for _,button in ipairs(view.chat_buttons) do
    eq(button.x+button.width<=layout.chat_width,true); eq(tostring(button.message):find("<script>",1,true),nil)
  end
  local first=view.chat_overflow_categories[1]; view.chat_overflow_button.click(); eq(selected,first)
end)

test("chat tab order sanitizes saved preferences and appends missing categories",function()
  local order=View.chatFilterOrder({"QUEST","EVENTS"},{" events ","ROOM","OWN","<BAD>","EVENTS","ALL"})
  eq(table.concat(order,","),"EVENTS,ROOM,ALL,PRIVATE,MENTAL,DRAGON,PSYCIAN,STAFF,COMBAT,WORLD,QUEST")
end)

test("chat tabs drag left and right, persist once, and keep click filtering",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080)); local selected,saved,calls
  view:setChatFilterCallback(function(category) selected=category; return true end)
  view:setChatOrderCallback(function(order) saved=table.concat(order,","); calls=(calls or 0)+1; return true end)
  view:renderChat({}, {}, "ALL")
  local room=view.chat_buttons[2]; room.click({button="LeftButton",globalX=100}); room.release({button="LeftButton",globalX=20})
  eq(saved,"ROOM,ALL,PRIVATE,"..ChatChannels.linkFilter..",STAFF,COMBAT,WORLD"); eq(calls,1); eq(view.chat_active_filter,"ALL")
  local all=view.chat_buttons[2]; all.click({button="LeftButton",globalX=100}); all.release({button="LeftButton",globalX=101})
  eq(selected,"ALL"); eq(calls,1)
end)

test("failed chat tab persistence leaves the visible order unchanged",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1920,1080)); view:setChatOrderCallback(function() return nil,"disk full" end); view:renderChat({}, {}, "ALL")
  local before=table.concat(view.chat_filter_order,","); local ok,err=view:reorderChatTab("ROOM",1)
  eq(ok,nil); eq(err,"disk full"); eq(table.concat(view.chat_filter_order,","),before)
end)

test("chat wrap reflows on resize while preserving scroll intent and filter",function()
  local Layout=require("layout"); local wide=Layout.compute(1920,1080); local narrow=Layout.compute(1000,700); local view=chatView()
  view:applyLayout(wide); view:renderChat({
    {category="ESP",timestamp="2026-08-31T13:00:00-04:00",line=string.rep("long message ",30)},
    {category="ESP",timestamp="2026-08-31T13:01:00-04:00",line="newest"},
  },{"ESP"},"ESP")
  view.chat_output.currentScroll=0; view:applyLayout(narrow)
  eq(view.chat_output.wrap,narrow.chat_wrap_columns); eq(view.chat_output.scrollCalls[#view.chat_output.scrollCalls],0)
  eq(view.chat_active_filter,"MENTAL"); eq(#view.chat_output.echoes,2)
  view.chat_output.currentScroll=view.chat_output.lastLine; view:applyLayout(wide)
  eq(view.chat_output.wrap,wide.chat_wrap_columns); eq(view.chat_output.scrollCalls[#view.chat_output.scrollCalls],"bottom")
  eq(view.chat_active_filter,"MENTAL")
end)

test("live chat appends visible messages without replaying scrollback and repairs native clears",function()
  local view=chatView(); view:applyLayout(require("layout").compute(1360,900))
  local output=view.chat_output
  local History=require("chat_history")
  local Controller=require("chat_controller")
  local h=History.new(3,0)
  local saved,alerts=0,0
  local storage={append=function() saved=saved+1;return true end}
  local c=Controller.new({},nil,h,storage,function(...) view:renderChat(...) end,nil,
    {COMBAT=false},function() alerts=alerts+1 end)
  c.onAppend=function(...) return view:appendChat(...) end
  c.started=true
  local function receive(category,text)
    assert(c:accept({line=text,message=text,category=category,timestamp="2026-08-31T13:00:00-04:00"}))
    assert(view:chatDisplayMatches(c:entries(),h:categories(),c.filter))
  end
  receive("ROOM",string.rep("first ",60));receive("COMBAT","hidden")
  local clears=output.clearCalls
  local tabs=view.chat_buttons
  output.currentScroll=1
  receive("ROOM","second")
  for i=1,5 do receive("COMBAT","swing "..i) end
  eq(output.clearCalls,clears);eq(view.chat_buttons,tabs);eq(output.currentScroll,1)
  eq(#view.chat_entries,2);eq(saved,8);eq(alerts,8)
  output:clear()
  receive("ROOM","third")
  eq(#view.chat_entries,3)
  receive("ROOM","fourth")
  eq(view.chat_entries[1].line,"second")
  c:setFilter("COMBAT")
  eq(#view.chat_entries,3);eq(view.chat_entries[3].line,"swing 5")
end)

test("full chat rolls off exactly the wrapped head in its own console or requests a replay",function()
  local view=chatView()
  view:applyLayout(require("layout").compute(1300,850))
  local output=view.chat_output
  local a,b,c={category="ROOM",line=string.rep("hello ",60)},{category="ROOM",line="next"},{category="ROOM",line="new"}
  view:renderChat({a,b},{"ROOM"},"ALL")
  local n=view.chat_line_ranges[1].last
  assert(n>1)
  local count,unsafe=0,false
  local move,get,del,finish=moveCursor,getLineNumber,deleteLine,moveCursorEnd
  local function check(name) if name~="DGHUD.Chat.Output" then unsafe=true end end
  local ok,err=pcall(function()
    output.name="DGHUD.Chat.Output"
    _G.moveCursor=function(name,x,y) check(name);return x==0 and y==0 end
    _G.getLineNumber=function(name) check(name);return 0 end
    _G.deleteLine=function(name) check(name);count=count+1;output.lastLine=output.lastLine-1;return true end
    _G.moveCursorEnd=check
    assert(not view:appendChat(c,{"ROOM"},"ALL",2,b))
    eq(count,0)
    assert(view:appendChat(c,{"ROOM"},"ALL",2,a))
    eq(count,n);assert(view:chatDisplayMatches({b,c},{"ROOM"},"ALL"))
    output.name="main"
    assert(not view:appendChat(a,{"ROOM"},"ALL",2,b))
    eq(count,n);eq(unsafe,false)
    output.name="DGHUD.Chat.Output"
    _G.deleteLine=function() return false end
    assert(not view:appendChat(a,{"ROOM"},"ALL",2,b))
  end)
  _G.moveCursor,_G.getLineNumber,_G.deleteLine,_G.moveCursorEnd=move,get,del,finish
  assert(ok,err)
end)

test("chat reflow keeps the same wrapped entry visible while narrowing and widening",function()
  local Layout=require("layout"); local wide=Layout.compute(1920,1080); local narrow=Layout.compute(1000,700); local view=chatView(); local entries={}
  for index=1,20 do entries[index]={category="ESP",timestamp="2026-08-31T13:00:00-04:00",line=string.rep("entry-"..index.." ",40)} end
  view:applyLayout(wide); view:renderChat(entries,{"ESP"},"ESP")
  view.chat_output.currentScroll=view.chat_output.renderedEntries[10].first+1
  view:applyLayout(narrow)
  local narrowed=view.chat_output.renderedEntries[10]
  eq(view.chat_output.currentScroll>=narrowed.first and view.chat_output.currentScroll<=narrowed.last,true)
  view:applyLayout(wide)
  local widened=view.chat_output.renderedEntries[10]
  eq(view.chat_output.currentScroll>=widened.first and view.chat_output.currentScroll<=widened.last,true)
end)

test("chat wrap uses live MiniConsole metrics after resize and font application",function()
  local layout=require("layout").compute(1000,700); local view=chatView(); local output=view.chat_output
  output.metricWidth=12
  function output:calcFontSize() self.metricFontSeen=self.fontSize; return self.metricWidth,18 end
  function output:get_width() return layout.chat_width-(2*layout.chat_padding) end
  view:applyLayout(layout)
  eq(layout.chat_wrap_columns==52,false)
  eq(output.metricFontSeen,layout.chat_font)
  eq(output.wrap,math.max(1,math.floor((layout.chat_width-(2*layout.chat_padding)-layout.chat_scrollbar_allowance)/output.metricWidth)))

  local entries={}
  for index=1,20 do entries[index]={category="ESP",timestamp="2026-08-31T13:00:00-04:00",line=string.rep("entry-"..index.." ",40)} end
  view:renderChat(entries,{"ESP"},"ESP"); output.currentScroll=output.renderedEntries[10].first+1
  output.metricWidth=16; view:applyLayout(layout)
  local anchored=output.renderedEntries[10]
  eq(output.wrap,math.max(1,math.floor((layout.chat_width-(2*layout.chat_padding)-layout.chat_scrollbar_allowance)/output.metricWidth))); eq(output.currentScroll>=anchored.first and output.currentScroll<=anchored.last,true)
  output.currentScroll=output.lastLine; output.metricWidth=10; view:applyLayout(layout)
  eq(output.wrap,math.max(1,math.floor((layout.chat_width-(2*layout.chat_padding)-layout.chat_scrollbar_allowance)/output.metricWidth))); eq(output.scrollCalls[#output.scrollCalls],"bottom")
end)

test("chat wrap accepts legacy Geyser setters that return no value",function()
  local layout=require("layout").compute(1920,1080); local view=chatView()
  function view.chat_output:setWrap(value) self.wrap=value end
  local applied,err=view:applyChatWrap(layout)
  eq(applied,true); eq(err,nil); eq(view.chat_output.wrap,layout.chat_wrap_columns)
  eq(view.chat_wrap_columns,layout.chat_wrap_columns); eq(view.chat_font,layout.chat_font)
end)

test("chat wrap reports explicit Geyser setter failures",function()
  local layout=require("layout").compute(1920,1080); local view=chatView()
  function view.chat_output:setWrap() return nil,"manual wrap rejected" end
  local applied,err=view:applyChatWrap(layout)
  eq(applied,nil); eq(err,"manual wrap rejected")
end)

test("latent psion warning remains visible and bounded through responsive layouts",function()
  local Layout=require("layout"); local view=chatView()
  view:applyLayout(Layout.compute(1920,1080)); assert(view:showLatentPsionAlert("Automatic rolling has stopped. Do not reroll."))
  eq(view.latent_alert_visible,true); eq(view.latent_alert_panel.visible,true); eq(view.latent_alert_overlay.visible,true)
  assert(view.latent_alert_title.message:find("LATENT PSIONIC GIFT",1,true)); assert(view.latent_alert_text.message:find("Do not reroll",1,true))
  view:applyLayout(Layout.compute(640,480))
  eq(view.latent_alert_panel.visible,true); eq(view.latent_alert_panel.x>=0,true); eq(view.latent_alert_panel.y>=0,true)
  eq(view.latent_alert_panel.x+view.latent_alert_panel.width<=640,true); eq(view.latent_alert_panel.y+view.latent_alert_panel.height<=480,true)
  view.latent_alert_close.click(); eq(view.latent_alert_visible,false); eq(view.latent_alert_panel.visible,false); eq(view.latent_alert_overlay.visible,false)
end)

test("main skills display option starts on toggles independently and preserves sidebar formatting",function()
  local view=chatView(); local button=view.option_action_buttons.main_skills
  eq(view.main_skills_enabled,true); eq(button.option_text,"MAIN SKILLS: ON")
  eq(button.parent,view.preferences.body); eq(view:setMainSkillsEnabled(false),false); eq(button.option_text,"MAIN SKILLS: OFF")
  local action; view:setOptionsActionCallback(function(value) action=value; return false end)
  view:applyLayout(require("layout").compute(1200,800));view.color_toggle.click();assert(view.option_action_buttons.list_display.click())
  button.click(); eq(action,"main_skills")
  eq(View.skillDisplayName("Sharp Weapons"),"Sharp Weapons")
  eq(view:setMainSkillsEnabled(true),true); eq(button.option_text,"MAIN SKILLS: ON")
end)

local function skillSettingsFixture(mainEnabled,filterEnabled)
  local SkillSort=require("skill_sort")
  return {main_skills=mainEnabled~=false,skill_filter=filterEnabled~=false,shoprenew=true,shoprenewall=true,shoprenewmissing=true,trainall=true,
    main_skill_sort=SkillSort.normalize(),sidebar_skill_sort=SkillSort.normalize()}
end
local function skillSettingsView(display)
  local view=chatView(nil,nil,nil,nil,nil,display)
  view:applyLayout(require("layout").compute(1200,800))
  return view
end
test("Skills Settings defaults missing filters to ON and preserves saved OFF snapshots",function()
  eq(skillSettingsView().settings.display.skill_filter,true)
  local legacy=skillSettingsFixture(); legacy.skill_filter=nil
  for _,snapshot in ipairs({legacy,skillSettingsFixture(false,true),skillSettingsFixture(true,false)}) do
    local view=skillSettingsView(snapshot); local expected=snapshot.skill_filter~=false
    eq(view.settings.display.skill_filter,expected)
    assert(view:showSkillSettings(snapshot))
    eq(view.skill_settings_draft.skill_filter,expected); eq(view.skill_settings_dirty,false)
    eq(view.skill_settings_filter.parent,view.skill_settings_content); eq(view.skill_settings_filter.visible,true)
    assert(view.skill_settings_filter.message:find("SKILL FILTERS: "..(expected and "ON" or "OFF"),1,true))
    local values=assert(view:skillSettingsValues()); eq(values.skill_filter,expected)
    values.skill_filter=not expected; values.main_skill_sort.primary="name"
    eq(view.skill_settings_draft.skill_filter,expected); eq(view.skill_settings_draft.main_skill_sort.primary,"level")
    view:hideSkillSettings(); eq(view.skill_settings_filter.visible,false)
  end
end)
test("Skills Settings filter clicks edit a shared draft independently of main formatting",function()
  local active=skillSettingsFixture(); local view=skillSettingsView(active); local saves=0
  view:setOptionsActionCallback(function(action)
    if action=="skill_settings" then return active end
    saves=saves+1; return active
  end)
  assert(view:showSkillSettings())
  assert(view.skill_settings_filter.click()); eq(view.skill_settings_draft.skill_filter,false)
  eq(view.skill_settings_draft.main_skills,true); eq(view.settings.display.skill_filter,true); eq(active.skill_filter,true)
  eq(view.skill_settings_dirty,true); eq(saves,0)
  assert(view.skill_settings_filter.message:find("SKILL FILTERS: OFF",1,true))
  view.skill_settings_tabs.main.click(); eq(view.skill_settings_draft.skill_filter,false)
  view.skill_settings_format.click(); eq(view.skill_settings_draft.main_skills,false); eq(view.skill_settings_draft.skill_filter,false)
  assert(view.skill_settings_filter.click()); eq(view.skill_settings_draft.skill_filter,true)
  assert(view.skill_settings_filter.message:find("SKILL FILTERS: ON",1,true))
  view.skill_settings_tabs.sidebar.click(); eq(view.skill_settings_draft.skill_filter,true)
  eq(view.settings.display.main_skills,true); eq(saves,0)
end)
test("Skills Settings routes through Options and retains the main skills action",function()
  local view=skillSettingsView(); local calls={}
  view:setOptionsActionCallback(function(action)
    calls[#calls+1]=action
    if action=="skill_settings" then return skillSettingsFixture(false) end
    if action=="main_skills" then return true end
  end)
  view.color_toggle.click()
  local button=view.option_action_buttons.skill_settings
  eq(button.option_text,"SKILLS & RUNES…"); eq(button.visible,true); eq(button.parent,view.options_scroll)
  assert(button.click()); eq(calls[1],"skill_settings"); eq(view.color_menu_visible,false)
  eq(view.skill_settings_visible,true); eq(view.skill_settings_draft.main_skills,false)
  eq(view.skill_settings_draft.skill_filter,true); eq(view.skill_settings_filter.visible,true)
  view:hideSkillSettings(); view.color_toggle.click(); assert(view.option_action_buttons.list_display.click()); assert(view.option_action_buttons.main_skills.click()); eq(calls[2],"main_skills")
end)
test("Skills Settings edits both independent tabs as a draft and applies the saved snapshot",function()
  local view=skillSettingsView(); local snapshot=skillSettingsFixture(false); local payload; local saves=0
  view:setOptionsActionCallback(function(action,draft)
    if action=="skill_settings" then return snapshot end
    eq(action,"skill_settings_save"); saves=saves+1; payload=draft
    draft.sidebar_skill_sort.secondary_direction="desc"; return draft
  end)
  assert(view:showSkillSettings())
  assert(view.skill_settings_filter.click()); eq(view.skill_settings_draft.skill_filter,false)
  view.skill_settings_primary_buttons.name.click(); view.skill_settings_direction_buttons.asc.click()
  view.skill_settings_secondary_buttons.number.click(); view.skill_settings_secondary_direction_buttons.desc.click()
  view.skill_settings_tabs.main.click(); view.skill_settings_primary_buttons.uses.click()
  view.skill_settings_direction_buttons.asc.click(); view.skill_settings_secondary_buttons.none.click()
  eq(view.settings.display.sidebar_skill_sort.primary,"level"); eq(snapshot.sidebar_skill_sort.primary,"level")
  eq(view.skill_settings_draft.main_skills,false); eq(view.settings.display.skill_filter,true); eq(snapshot.skill_filter,true); eq(saves,0)
  local saved=assert(view.skill_settings_save.click())
  eq(saves,1); eq(saved,payload); eq(payload.main_skills,false); eq(payload.skill_filter,false)
  eq(view.settings.display.skill_filter,false); eq(snapshot.skill_filter,true); eq(view.skill_settings_filter.visible,false)
  eq(view.settings.display.sidebar_skill_sort.primary,"name")
  eq(view.settings.display.sidebar_skill_sort.direction,"asc"); eq(view.settings.display.sidebar_skill_sort.secondary,"number")
  eq(view.settings.display.main_skill_sort.primary,"uses"); eq(view.settings.display.main_skill_sort.secondary,"none")
  eq(view.main_skills_enabled,false); eq(view.skill_settings_visible,false); eq(view.skill_settings_draft,nil)
end)
test("failed Skills Settings saves keep the edited draft visible and active settings unchanged",function()
  local view=skillSettingsView(); local active=skillSettingsFixture(false); view:setSkillSortPreferences(active)
  view:setOptionsActionCallback(function(action,draft)
    if action=="skill_settings" then return active end
    -- A reentrant runtime refresh or callback mutation must not apply a failed save.
    view:setSkillSortPreferences(skillSettingsFixture(true,false))
    draft.sidebar_skill_sort.primary="number"
    draft.skill_filter=true
    return nil,"disk <full>"
  end)
  view:showSkillSettings(); view.skill_settings_primary_buttons.name.click(); view.skill_settings_format.click()
  view.skill_settings_filter.click()
  local draft=view.skill_settings_draft
  local ok,err=view.skill_settings_save.click(); eq(ok,nil); eq(err,"disk <full>")
  eq(view.skill_settings_draft,draft); eq(draft.sidebar_skill_sort.primary,"name"); eq(draft.main_skills,true)
  eq(draft.skill_filter,false); eq(view.settings.display.skill_filter,true)
  assert(view.skill_settings_filter.message:find("SKILL FILTERS: OFF",1,true))
  eq(view.settings.display.main_skills,false); eq(view.settings.display.sidebar_skill_sort.primary,"level")
  eq(view.skill_settings_visible,true); eq(view.skill_settings_panel.visible,true)
  assert(view.skill_settings_status.message:find("disk &lt;full&gt;",1,true))
  view:setOptionsActionCallback(function() error("save <crashed>") end)
  ok,err=view.skill_settings_save.click(); eq(ok,nil); assert(err:find("save <crashed>",1,true))
  eq(view.skill_settings_draft,draft); eq(view.skill_settings_visible,true)
  eq(draft.skill_filter,false); eq(view.settings.display.skill_filter,true)
end)
test("Skills Settings rejects missing or nonboolean saved filters without applying queued preferences",function()
  for _,invalid in ipairs({{}, {skill_filter="false"}, {skill_filter=0}}) do
    local active=skillSettingsFixture(); local view=skillSettingsView(active)
    view:setOptionsActionCallback(function(action,payload)
      if action=="skill_settings" then return active end
      eq(action,"skill_settings_save"); eq(payload.skill_filter,false)
      view:setSkillSortPreferences(skillSettingsFixture(false,false))
      payload.skill_filter=invalid.skill_filter; return payload
    end)
    assert(view:showSkillSettings()); assert(view.skill_settings_filter.click())
    local draft=view.skill_settings_draft
    local ok,err=view.skill_settings_save.click(); eq(ok,nil); eq(type(err),"string"); assert(#err>0)
    eq(view.settings.display.skill_filter,true); eq(view.settings.display.main_skills,true)
    eq(view.skill_settings_visible,true); eq(view.skill_settings_draft,draft); eq(draft.skill_filter,false)
    eq(view.skill_settings_saving,false); eq(view.skill_settings_pending_snapshot,nil)
  end
end)
test("Skills Settings applies the returned filter snapshot after a successful save",function()
  local view=skillSettingsView(); local saves=0
  view:setOptionsActionCallback(function(action,payload)
    if action=="skill_settings" then return skillSettingsFixture() end
    eq(action,"skill_settings_save"); eq(payload.skill_filter,false); saves=saves+1
    return skillSettingsFixture(false,true)
  end)
  assert(view:showSkillSettings()); view.skill_settings_filter.click()
  local saved=assert(view.skill_settings_save.click()); eq(saved.skill_filter,true); eq(saves,1)
  eq(view.settings.display.skill_filter,true); eq(view.settings.display.main_skills,false)
  eq(view.skill_settings_visible,false); eq(view.skill_settings_draft,nil)
end)
test("Skills Settings cancel and reset make no writes and reopening discards unsaved edits",function()
  local view=skillSettingsView(); local active=skillSettingsFixture(false,false); active.sidebar_skill_sort.primary="name"
  view:setSkillSortPreferences(active); local saves=0
  view:setOptionsActionCallback(function(action) if action=="skill_settings" then return active end; saves=saves+1; return nil end)
  view:showSkillSettings(); view.skill_settings_reset.click()
  eq(view.skill_settings_draft.skill_filter,true); eq(view.settings.display.skill_filter,false)
  assert(view.skill_settings_filter.message:find("SKILL FILTERS: ON",1,true))
  eq(view.skill_settings_draft.main_skills,true); eq(view.skill_settings_draft.sidebar_skill_sort.primary,"level")
  eq(view.skill_settings_draft.main_skill_sort.direction,"desc"); eq(view.skill_settings_draft.sidebar_skill_sort.secondary_direction,"asc")
  eq(view.settings.display.main_skills,false); eq(view.settings.display.sidebar_skill_sort.primary,"name")
  view.skill_settings_cancel.click(); eq(saves,0); eq(view.skill_settings_draft,nil)
  for _,widget in ipairs(view:skillSettingsWidgets()) do eq(widget.visible,false) end
  view:showSkillSettings(); eq(view.skill_settings_draft.sidebar_skill_sort.primary,"name"); eq(view.skill_settings_draft.main_skills,false)
  eq(view.skill_settings_draft.skill_filter,false)
  view.skill_settings_filter.click(); eq(view.skill_settings_draft.skill_filter,true)
  view.skill_settings_overlay.click(); eq(saves,0); eq(view.skill_settings_visible,false)
  eq(view.settings.display.skill_filter,false)
  view:showSkillSettings(); eq(view.skill_settings_draft.skill_filter,false)
  view.skill_settings_filter.click(); view.skill_settings_cancel.click(); eq(saves,0)
  eq(view.settings.display.skill_filter,false); eq(view.skill_settings_draft,nil)
  view:showSkillSettings(); eq(view.skill_settings_draft.skill_filter,false)
end)
test("Skills Settings Reset restores filters only after Save",function()
  local active=skillSettingsFixture(false,false); local view=skillSettingsView(); local saves=0
  view:setSkillSortPreferences(active)
  view:setOptionsActionCallback(function(action,payload)
    if action=="skill_settings" then return active end
    eq(action,"skill_settings_save"); eq(payload.skill_filter,true); saves=saves+1; return payload
  end)
  assert(view:showSkillSettings()); view.skill_settings_reset.click()
  eq(view.skill_settings_draft.skill_filter,true); eq(view.settings.display.skill_filter,false); eq(saves,0)
  assert(view.skill_settings_save.click()); eq(saves,1); eq(view.settings.display.skill_filter,true)
  eq(active.skill_filter,false); eq(view.skill_settings_visible,false)
end)
test("preference and main format refreshes preserve dirty Skills Settings drafts",function()
  local view=skillSettingsView(); view:showSkillSettings(skillSettingsFixture())
  view.skill_settings_primary_buttons.number.click()
  view.skill_settings_filter.click()
  local draft=view.skill_settings_draft
  local active=skillSettingsFixture(false); active.main_skill_sort.primary="name"
  view:setSkillSortPreferences(active); view:setMainSkillsEnabled(true); view:setDisplayTextSize("large")
  eq(view.skill_settings_draft,draft); eq(draft.sidebar_skill_sort.primary,"number")
  eq(draft.main_skills,true); eq(draft.main_skill_sort.primary,"level")
  eq(draft.skill_filter,false); eq(view.settings.display.skill_filter,true)
  eq(view.settings.display.main_skill_sort.primary,"name")
  view:hideSkillSettings(); view:showSkillSettings(active)
  active.main_skill_sort.primary="uses"; active.skill_filter=false; view:setSkillSortPreferences(active)
  eq(view.skill_settings_draft.main_skill_sort.primary,"uses"); eq(view.skill_settings_dirty,false)
  eq(view.skill_settings_draft.skill_filter,false); eq(view.settings.display.skill_filter,false)
  view:setMainSkillsEnabled(true); view:setDisplayTextSize("small")
  eq(view.settings.display.skill_filter,false); eq(view.skill_settings_draft.skill_filter,false)
  assert(view.skill_settings_filter.message:find("SKILL FILTERS: OFF",1,true))
end)
test("Skills Settings keys directions and level then uses preset are independently selectable",function()
  local view=skillSettingsView(); view:showSkillSettings(skillSettingsFixture(false))
  for _,target in ipairs({"main","sidebar"}) do
    view.skill_settings_tabs[target].click()
    for _,key in ipairs({"level","uses","name","number","ready","category"}) do
      assert(view.skill_settings_primary_buttons[key].click()); eq(view.skill_settings_draft[target.."_skill_sort"].primary,key)
      for _,direction in ipairs({"asc","desc"}) do
        assert(view.skill_settings_direction_buttons[direction].click())
        local config=view.skill_settings_draft[target.."_skill_sort"]; eq(config.direction,direction)
        for _,secondary in ipairs({"level","uses","name","number","ready","category","none"}) do
          view.skill_settings_secondary_buttons[secondary].click(); eq(config.secondary,secondary)
          for _,secondDirection in ipairs({"asc","desc"}) do
            view.skill_settings_secondary_direction_buttons[secondDirection].click()
            eq(config.secondary_direction,secondDirection); eq(config.direction,direction)
          end
        end
      end
    end
    assert(view.skill_settings_preset.click())
    local config=view.skill_settings_draft[target.."_skill_sort"]
    eq(config.primary,"level"); eq(config.direction,"desc"); eq(config.secondary,"uses"); eq(config.secondary_direction,"asc")
    eq(view.skill_settings_draft.main_skills,false)
  end
  local ok,err=view:changeSkillSort("primary","none"); eq(ok,nil); eq(err,"Invalid skill sort choice.")
  ok=view:changeSkillSort("bogus","name"); eq(ok,nil)
end)
local function skillRows(view)
  return (view.skills_content.message:gsub("&nbsp;"," "):gsub("<br>","\n"):gsub("<[^>]+>",""))
end
test("saved sidebar sorting immediately rerenders every source skill without mutating State",function()
  local view=skillSettingsView()
  local items={{name="Biting",level=2,remain=0},{name="Brawling",level=7,remain=10},{name="Hiding",level=7,remain=1},{name="Unknown Skill",level=1,remain=5}}
  local state={skills={items=items}}; view.last_state=state; view:renderSkills(state)
  local rows=skillRows(view); assert(rows:find("Hiding",1,true)<rows:find("Brawling",1,true))
  local snapshot=skillSettingsFixture(); snapshot.sidebar_skill_sort={primary="name",direction="asc",secondary="none",secondary_direction="desc"}
  view.settings.display.auto_main_wrap=false; view.settings.display.text_size="large"
  local width,height=view.skills_content.width,view.skills_content.height; view.skills_output.currentScroll=9
  assert(view:setSkillSortPreferences(snapshot)); rows=skillRows(view)
  assert(rows:find("Biting",1,true)<rows:find("Brawling",1,true)); assert(rows:find("Brawling",1,true)<rows:find("Hiding",1,true))
  eq(view.last_state,state); eq(state.skills.items,items); eq(items[1].name,"Biting"); eq(items[2].name,"Brawling"); eq(items[3].name,"Hiding")
  eq(items[1].level,2); eq(items[1].remain,0); assert(rows:find("Unknown Skill",1,true))
  eq(view.skills_content.width,width); eq(view.skills_content.height,height); eq(view.skills_output.currentScroll,9)
  eq(view.settings.display.auto_main_wrap,false); eq(view.settings.display.text_size,"large")
  snapshot.sidebar_skill_sort.primary="uses"; eq(view.settings.display.sidebar_skill_sort.primary,"name")
end)
test("sidebar sort supports ready category number and independent secondary directions",function()
  local view=skillSettingsView()
  local state={skills={items={{name="Hiding",level=7,remain=1},{name="Brawling",level=7,remain=10},{name="Biting",level=2,remain=0}}}}
  view.last_state=state
  for _,case in ipairs({
    {"ready","asc","none","desc","Biting"},{"ready","desc","none","asc","Brawling"},
    {"category","asc","name","desc","Brawling"},{"category","desc","name","asc","Hiding"},
    {"number","asc","none","asc","Brawling"},{"number","desc","none","asc","Biting"},
    {"level","desc","uses","asc","Hiding"},{"level","desc","uses","desc","Brawling"},
  }) do
    local snapshot=skillSettingsFixture(); snapshot.sidebar_skill_sort={primary=case[1],direction=case[2],secondary=case[3],secondary_direction=case[4]}
    view:setSkillSortPreferences(snapshot)
    eq(skillRows(view):match("^%s*(.-)%s+%d"),case[5])
  end
end)
test("shoprenewmissing fits Geyser pixel constraints and keeps its own state across resizes",function()
  local view=chatView(9)
  view:applyLayout(require("layout").compute(1200,800))
  local legacy=skillSettingsFixture(); legacy.shoprenewmissing=nil; legacy.shoprenewall=false
  assert(view:showSkillSettings(legacy))
  local toggle=view.skill_settings_shoprenewmissing
  local help=view.skill_settings_quick_help
  for _,item in ipairs({toggle,help}) do
    function item:resize(w,h)
      self.pixels,self.rows=w,h
      self.width,self.height=w.."px",h.."px"
    end
    function item:get_width() return self.pixels end
  end
  eq(view:skillSettingsValues().shoprenewmissing,true)
  for _,width in ipairs({240,320,1200}) do
    assert(view:layoutSkillSettings({window_width=width,window_height=260,body_font=15}))
    local y=view.skill_settings_trainall.y
    for _,state in ipairs({"OFF","ON"}) do
      assert(toggle.click())
      eq(view:skillSettingsValues().shoprenewall,false)
      eq(view.skill_settings_trainall.y,y)
      local caption=toggle.message:gsub("<br>"," "):gsub("<[^>]+>","")
      eq(caption,"SHOPRENEWMISSING: "..state)
      for _,item in ipairs({toggle,help}) do
        local w,h=item:getSizeHint()
        assert(w<=item:get_width() and h<=item.rows,item.name.." clips at "..width)
      end
    end
  end
  view:delete()
end)
test("Skills Settings remains bounded readable and scrollable on narrow and short windows",function()
  local view=skillSettingsView(); view:showSkillSettings(skillSettingsFixture())
  local panel=view.skill_settings_panel; local content=view.skill_settings_content
  for _,size in ipairs({{1200,900},{640,480},{400,300},{320,260},{240,120},{160,100},{40,40}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    eq(view.skill_settings_panel,panel); eq(view.skill_settings_content,content)
    eq(view.skill_settings_filter.visible,true); eq(view.skill_settings_filter.container,content)
    eq(panel.x,math.floor((size[1]-panel.width)/2)); eq(panel.y,math.floor((size[2]-panel.height)/2))
    eq(panel.x>=0,true); eq(panel.y>=0,true); eq(panel.x+panel.width<=size[1],true); eq(panel.y+panel.height<=size[2],true)
    eq(content.width>0,true); eq(content.height>0,true)
    eq(content.x+content.width<=panel.width,true); eq(content.y+content.height<=panel.height,true)
    eq(view.skill_settings_font>=13,true); assert(content.y+content.height<=view.skill_settings_save.y); assert(view.skill_settings_save.y+view.skill_settings_save.height<=panel.height)
    eq(view.skill_settings_filter.y+view.skill_settings_filter.height<=content.content_height,true)
    eq(view.skill_settings_cancel.y,view.skill_settings_save.y);eq(view.skill_settings_save.container,panel)
    local buttons={}
    for _,widget in ipairs(view:skillSettingsWidgets()) do
      if widget.container==content then
        eq(widget.x>=0,true); eq(widget.y>=0,true); eq(widget.width>0,true); eq(widget.height>0,true)
        eq(widget.x+widget.width<=content.content_width,true)
        if widget.click then buttons[#buttons+1]=widget end
      end
    end
    for i=1,#buttons do for j=i+1,#buttons do
      local a,b=buttons[i],buttons[j]
      eq(a.x<b.x+b.width and b.x<a.x+a.width and a.y<b.y+b.height and b.y<a.y+a.height,false)
    end end
    if size[2]<=480 then eq(content.content_height>content.height,true) end
  end
end)
test("opening other settings hides Skills Settings and opening it hides other popups",function()
  local view=skillSettingsView()
  for _,open in ipairs({
    function() view:showChatSettings() end,function() view:showKeybindingSettings({}) end,
    function() view:showColorSettings() end,function() view:showMapSettings({}) end,
    function() view:showRollerSettings({}) end,function() view:showMapLibrary() end,
    function() view:showHelp() end,function() view:showSupport() end,function() view:showFeedback() end,
  }) do
    view:showSkillSettings(skillSettingsFixture()); open()
    eq(view.skill_settings_visible,false); eq(view.skill_settings_draft,nil)
    for _,widget in ipairs(view:skillSettingsWidgets()) do eq(widget.visible,false) end
    view:showSkillSettings(skillSettingsFixture())
    for _,key in ipairs({"chat_settings","keybindings","color_settings","map_settings","roller_settings","map_library","help","support","feedback"}) do
      eq(view[key.."_visible"],false)
      local panel=key=="roller_settings" and view.roller_panel or view[key.."_panel"]
      eq(panel.visible,false)
    end
  end
end)
test("Skills Settings explains all grouped filters without covering tabs at small sizes",function()
  local view=skillSettingsView(); view:showSkillSettings(skillSettingsFixture())
  for _,size in ipairs({{1200,900},{420,500},{320,260},{160,100}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local hint=view.skill_settings_text
    for _,command in ipairs({"skill combat","skill utility","skill train"}) do
      assert(hint.message:find(command,1,true),"missing settings hint: "..command)
    end
    assert(hint.message:find("all combat skills, including 0 uses",1,true))
    assert(hint.message:find("all utility skills, including 0 uses",1,true))
    assert(hint.message:find("Zero-use rows stay green in every group",1,true))
    assert(hint.message:find("skill Rath",1,true),"missing native staff command example")
    assert(hint.message:find("OFF",1,true),"missing filter OFF explanation")
    assert(view.skill_settings_filter.message:find("SKILL FILTERS: ON",1,true))
    local all,missing=view.skill_settings_shoprenewall,view.skill_settings_shoprenewmissing
    eq(missing.y,all.y+all.height+6); eq(missing.width,all.width)
    eq(view.skill_settings_trainall.y,missing.y+missing.height+6)
    eq(view.skill_settings_filter.y,view.skill_settings_trainall.y+view.skill_settings_trainall.height+6)
    eq(view.skill_settings_filter.width,view.skill_settings_content.content_width)
    assert(hint.y>=view.skill_settings_filter.y+view.skill_settings_filter.height,"filter toggle overlaps skill hint")
    assert(view.skill_settings_tabs.main.y>=hint.y+hint.height,"skill hint overlaps tabs")
    assert(view.skill_settings_content.y+view.skill_settings_content.height<=view.skill_settings_save.y)
  end
end)

test("Skills Settings reuse validates new controls hides drafts and drops retired callbacks",function()
  local view=skillSettingsView()
  eq(View.validateReusable(view,view.settings),true)
  local primary=view.skill_settings_primary_buttons.ready; view.skill_settings_primary_buttons.ready=nil
  local ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("skill settings control",1,true))
  view.skill_settings_primary_buttons.ready=primary
  local save=view.skill_settings_save; view.skill_settings_save=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("skill_settings_save",1,true))
  view.skill_settings_save=save
  local filter=view.skill_settings_filter; view.skill_settings_filter=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("skill_settings_filter",1,true))
  view.skill_settings_filter=filter
  local parent=filter.container; filter.container=view.root
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("skill settings parent",1,true))
  filter.container=parent
  local bind=filter.setClickCallback; filter.setClickCallback=nil
  ok,err=View.validateReusable(view,view.settings); eq(ok,nil); assert(err:find("skill settings button",1,true))
  filter.setClickCallback=bind; eq(View.validateReusable(view,view.settings),true)
  view:setOptionsActionCallback(function() error("retired callback") end)
  view:showSkillSettings(skillSettingsFixture()); view.skill_settings_format.click()
  view.skill_settings_filter.click()
  local oldClick=view.skill_settings_save.click; local root=view.root
  local snapshot=skillSettingsFixture(false,false)
  local settings={view_contract=VIEW_CONTRACT,view_settings_contract=SETTINGS_CONTRACT,theme=view.settings.theme,chat=view.settings.chat,display=snapshot}
  assert(view:prepareForReuse(settings)); eq(view.root,root); eq(view.options_action_callback,nil)
  eq(view.skill_settings_visible,false); eq(view.skill_settings_draft,nil); eq(view.main_skills_enabled,false)
  eq(view.settings.display.skill_filter,false); eq(view.skill_settings_filter,filter); eq(filter.visible,false)
  eq(oldClick(),nil)
  eq(filter.click(),nil)
  for _,widget in ipairs(view:skillSettingsWidgets()) do eq(widget.visible,false) end
  eq(View.validateReusable(view,settings),true)
  assert(view:showSkillSettings(snapshot)); eq(view.skill_settings_draft.skill_filter,false)
  assert(filter.message:find("SKILL FILTERS: OFF",1,true)); assert(filter.click())
  eq(view.skill_settings_draft.skill_filter,true); eq(view.settings.display.skill_filter,false)
  view.skill_settings_cancel.click(); eq(view.settings.display.skill_filter,false)
  view:delete(); eq(view.root,nil); eq(view.skill_settings_draft,nil)
  eq(oldClick(),nil); eq(view.skill_settings_format.click(),nil); eq(view:showSkillSettings(snapshot),nil)
  eq(filter.click(),nil)
end)

-- Combined rail fixtures deliberately leave display unset when testing cold
-- defaults, unlike chatView's explicit legacy separate-list fixtures.
local function combinedSkillsRunesView(display,glyphWidth)
  return chatView(glyphWidth or 8,nil,false,true,nil,display,true)
end
local function combinedSkillsRunesState(count)
  local s=inventoryTabsState(1,1)
  s.skills={items={}}; s.runes={items={}}
  for index=1,(count or 40) do
    s.skills.items[index]={name=index==1 and "Identify Armor Quality" or "Skill "..index,
      level=60-index,remain=index*17}
    s.runes.items[index]={name=index==1 and "Translocation" or "Rune "..index,remaining=index==1 and 100 or index}
  end
  return s
end
local function combinedWidgetVisible(widget)
  local seen={}
  while type(widget)=="table" and not seen[widget] do
    if widget.visible==false or widget.hidden or widget.auto_hidden then return false end
    seen[widget]=true; widget=widget.container or widget.parent
  end
  return true
end
local function assertCombinedSkillsRunesGeometry(view,layout,selected)
  eq(view.right_lists_presentation,"combined"); eq(view.skills_runes_active,selected or "skills")
  eq(view.inventory.visible,true); eq(view.inventory_output.visible,true)
  eq(view.inventory_content.visible,true); eq(view.inventory_footer.visible,true)
  local active=view.skills_runes_active; local inactive=active=="skills" and "runes" or "skills"
  for _,key in ipairs({"skills","runes"}) do
    eq(view[key].visible,key==active); eq(view[key.."_output"].visible,key==active)
    eq(combinedWidgetVisible(view[key.."_content"]),key==active)
  end
  for _,key in ipairs({"inventory","runes","skills"}) do eq(view.right_list_tabs[key].visible,false) end
  local card,output=view[active],view[active.."_output"]
  eq(view.inventory.x,card.x); eq(view.inventory.width,card.width); eq(view.inventory.height,card.height)
  eq(view.inventory.y,layout.header_height+layout.panel_padding)
  eq(view.inventory.x,"100%-"..(layout.right-layout.panel_padding))
  eq(card.y,view.inventory.y+view.inventory.height+8)
  local rail_bottom=layout.window_height-(layout.command_line_clearance or 0)-12
  local unused=rail_bottom-card.y-card.height
  eq(unused>=0 and unused<=1,true)
  eq(view.inventory.height,math.floor(view.inventory.height)); eq(view.inventory.height>0,true)
  eq(view.inventory.width>0,true); eq(view.inventory.y>=0,true)
  local scrollbar=layout.list_horizontal_scrollbar_height
  eq(output.height-(view[active.."_horizontal_overflow"] and scrollbar or 0)>=layout.list_row_height,true)
  eq(view.inventory_output.height-(view.inventory_horizontal_overflow and scrollbar or 0)>=layout.list_row_height,true)
  eq(view[active.."_title"].visible,true); eq(view.inventory_title.visible,true)
  eq(view[active.."_title"].y+view[active.."_title"].height<=output.y,true)
  eq(view.inventory_title.y>=view.inventory.y,true)
  eq(view.inventory_title.y+view.inventory_title.height<=view.inventory_output.y,true)
  eq(output.y+output.height<=card.y+card.height,true)
  eq(view.inventory_output.y+view.inventory_output.height<=view.inventory_footer.y,true)
  eq(view.inventory_footer.y+view.inventory_footer.height<=view.inventory.y+view.inventory.height,true)
  eq(view.inventory_footer_scrolling,false)
  local footer_line_height=math.max(math.ceil(layout.list_row_height*(layout.list_font+2)/layout.list_font),math.ceil((layout.list_font+2)*1.3))
  eq(view.inventory_footer.height>=footer_line_height*view.inventory_footer_rows+6,true)
  for _,widget in ipairs({output,view.inventory_output,view.inventory_footer,view[active.."_title"],view.inventory_title}) do
    eq(widget.width>0,true); eq(widget.height>0,true); eq(widget.y>=0,true)
    eq(widget.width<=card.width,true)
  end
  local first,second=view.skills_runes_tabs.skills,view.skills_runes_tabs.runes
  local card_left=layout.window_width-layout.right+layout.panel_padding
  for _,button in ipairs({first,second}) do
    eq(button.visible,true); eq(button.parent,view.root); eq(button.width>0,true)
    eq(button.x>=card_left,true); eq(button.x+button.width<=card_left+card.width,true)
    eq(button.y>=card.y,true); eq(button.y+button.height<=view[active.."_title"].y,true)
    eq(button.height>=layout.list_font,true)
  end
  eq(first.x+first.width<=second.x,true); eq(second.x+second.width<=layout.window_width-layout.panel_padding,true)
  eq(view[inactive.."_output"].visible,false)
end

test("cold views default to combined Skills and Runes with Skills selected",function()
  local defaults=require("defaults")
  eq(defaults.display.combine_skills_runes,true); eq(defaults.display.skills_runes_tab,"skills")
  for _,display in ipairs({{}, {side_text_scale=1}, {combine_skills_runes=true,skills_runes_tab="invalid"}}) do
    local view=combinedSkillsRunesView(display)
    eq(view.skills_runes_active,"skills")
    eq(view.option_action_buttons.combine_skills_runes.option_text,"COMBINED SKILLS / RUNES: ON")
    view:applyLayout(require("layout").compute(1920,1080)); view:update(combinedSkillsRunesState())
    assertCombinedSkillsRunesGeometry(view,view.layout,"skills")
  end
  local view=combinedSkillsRunesView()
  eq(view.skills_runes_active,"skills")
  view:applyLayout(require("layout").compute(1920,1080))
  assertCombinedSkillsRunesGeometry(view,view.layout,"skills")
end)
test("all four shared tabs match Inventory and use the full right rail with movement on or off",function()
  local Layout=require("layout")
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState(1)
  for _,size in ipairs({{1024,600},{1280,720},{1366,768},{1440,901},{1920,1080}}) do
    for _,enabled in ipairs({false,true}) do
      local layout=Layout.compute(size[1],size[2],nil,nil,state.vitals,{movement_buttons=enabled})
      view:applyLayout(layout); view:update(state)
      local top=layout.header_height+layout.panel_padding
      local half=math.floor((size[2]-layout.command_line_clearance-12-top-8)/2)
      for _,key in ipairs({"skills","runes","spells","tactical"}) do
        local tab=view.skills_runes_tabs[key] or view.right_list_tabs[key]
        eq(tab.visible,true); tab.click()
        eq(view.right_lists_presentation,"combined")
        eq(view.inventory.y,top); eq(view.inventory.height,half)
        local card=view[key]; eq(card.visible,true)
        eq(card.x,view.inventory.x); eq(card.width,view.inventory.width)
        eq(card.y,top+half+8); eq(card.height,half)
      end
    end
  end
end)
test("combined rail keeps inventory separate on tall narrow and moderate-height windows",function()
  for _,size in ipairs({{1920,1080},{1366,768},{1920,700},{960,1000},{800,1000},{3840,2160}}) do
    local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState()
    local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals)
    view:applyLayout(layout); view:update(state)
    assertCombinedSkillsRunesGeometry(view,layout,"skills")
    eq(view.skills_runes_tabs.runes.click(),"runes")
    assertCombinedSkillsRunesGeometry(view,view.layout,"runes")
    if size[1]<1100 then eq(layout.right_lists_mode,"tabbed") end
  end
end)
test("combined inventory and shared list have exactly equal heights and widths",function()
  local combined,separate=combinedSkillsRunesView(),chatView()
  local state=combinedSkillsRunesState()
  combined:applyLayout(require("layout").compute(1920,1080)); combined:update(state)
  separate:applyLayout(require("layout").compute(1920,1080)); separate:update(state)
  assertCombinedSkillsRunesGeometry(combined,combined.layout)
  eq(combined.inventory.height,combined.skills.height); eq(combined.inventory.width,combined.skills.width)
  eq(combined.inventory.height>separate.inventory.height,true)
  eq(combined.skills_output.height>separate.skills_output.height,true)
  eq(combined.inventory_output.fontSize,separate.inventory_output.fontSize)
  eq(combined.skills_content.fontSize,separate.skills_content.fontSize)
  eq(combined.runes_content.fontSize,separate.runes_content.fontSize)
end)
test("equal combined cards fit measured fonts counts and inventory sections across desktop and MultiView sizes",function()
  local Layout=require("layout")
  local cases={
    {1920,1080,1,24,8,"Menlo"}, {1366,769,1,21,7,"Consolas"},
    {1920,701,.8,20,7,"Courier New"}, {960,1001,1.1,26,9,"Menlo"},
    {800,1081,1.2,32,12,"Consolas"}, {1075,801,.8,20.2,6,"Courier New"},
    {960,701,.8,20,7,"Menlo"}, {3840,2161,1.2,36,12,"Consolas"},
  }
  for _,case in ipairs(cases) do
    for _,count in ipairs({0,1,40}) do
      local view=combinedSkillsRunesView({combine_skills_runes=true,side_text_scale=case[3]})
      local state=combinedSkillsRunesState(count); state.inventory=inventoryTabsState(count,count).inventory
      view.list_font_family=case[6]
      view.list_measure.getSizeHint=function() return case[5]*10,case[4]*5 end
      local layout=Layout.compute(case[1],case[2],nil,nil,state.vitals,view.settings.display)
      view:applyLayout(layout); view:update(state)
      assert(view.right_lists_presentation=="combined",string.format("%dx%d scale %s row %s count %d: %s",case[1],case[2],case[3],case[4],count,view.right_lists_presentation))
      eq(layout.list_row_height,case[4]); assertCombinedSkillsRunesGeometry(view,layout)
      local height,y,width=view.inventory.height,view.inventory.y,view.inventory.width
      for _,section in ipairs({"equipped","carried"}) do
        local buttons=assertInventorySectionControls(view); eq(buttons[section].click(),section)
        eq(view.inventory_active,section)
        if count==0 then assert(view.inventory_content.message:find("No "..section.." items.",1,true)) end
        eq(view.inventory_content.height>=math.max(1,count)*layout.list_row_height,true)
        for _,tab in ipairs({"runes","skills"}) do
          eq(view.skills_runes_tabs[tab].click(),tab)
          assertCombinedSkillsRunesGeometry(view,layout,tab); assertInventorySectionControls(view)
          eq(view.inventory.height,height); eq(view.inventory.y,y); eq(view.inventory.width,width)
          eq(view.inventory_active,section)
          for _,key in ipairs({"inventory","skills","runes"}) do
            eq(view[key.."_content"].font,case[6]); eq(view[key.."_content"].fontSize,layout.list_font)
            eq(view[key.."_content"].height>=count*layout.list_row_height,true)
          end
          local footer_text=view.inventory_footer.message:gsub("<[^>]+>","")
          for _,value in ipairs({"12345gp","98765sp","174.4/354","49.3%"}) do
            assert(footer_text:find(value,1,true),value)
          end
        end
      end
      eq(#state.inventory.items,count*2); eq(#state.skills.items,count); eq(#state.runes.items,count)
    end
  end
end)
test("odd combined rail heights use all available space except one rounding pixel",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState(1)
  local initial_y,initial_height
  for offset=0,3 do
    local layout=require("layout").compute(1920,1080+offset,nil,nil,state.vitals)
    view:applyLayout(layout); view:update(state); assertCombinedSkillsRunesGeometry(view,layout)
    if offset==0 then initial_y=view.inventory.y; initial_height=view.inventory.height end
    eq(view.inventory.y,initial_y)
    local unused=layout.window_height-12-view.skills.y-view.skills.height
    eq(unused,(layout.window_height-12-initial_y-8)%2)
    eq(view.inventory.height,initial_height+math.floor((offset+(1080-12-initial_y-8)%2)/2))
    view.skills_runes_tabs.runes.click(); assertCombinedSkillsRunesGeometry(view,layout,"runes")
    view.skills_runes_tabs.skills.click()
  end
end)
local function assertCombinedFallbackSlot(view,layout)
  local presentation=view.right_lists_presentation; local slot; local row_failures,checked={},{}
  eq(presentation,layout.mode=="compact" and "compact-tabs" or "tabbed")
  for _,button in pairs(view.skills_runes_tabs) do eq(button.visible,false) end
  for _,key in ipairs({"inventory","runes","skills","inventory"}) do
    eq(view.right_list_tabs[key].click(),key); eq(view.right_lists_presentation,presentation)
    local card,output=view[key],view[key.."_output"]
    if not slot then slot={card.x,card.y,card.width,card.height} end
    eq(card.x,slot[1]); eq(card.y,slot[2]); eq(card.width,slot[3]); eq(card.height,slot[4])
    eq(card.visible,true); eq(output.visible,true); eq(card.y>=0,true)
    eq(card.width>0,true); eq(card.height>0,true); eq(output.width>0,true)
    local scrollbar=view[key.."_horizontal_overflow"] and layout.list_horizontal_scrollbar_height or 0
    if output.height<layout.list_row_height+scrollbar and not checked[key] then
      row_failures[#row_failures+1]=string.format("%dx%d %s %s viewport %s < row %s + scrollbar %s",layout.window_width,layout.window_height,presentation,key,output.height,layout.list_row_height,scrollbar)
    end
    checked[key]=true
    eq(output.y>=card.y,true); eq(output.y+output.height<=card.y+card.height,true)
    for _,other in ipairs({"inventory","runes","skills"}) do
      eq(view[other].visible,other==key); eq(view[other.."_output"].visible,other==key)
      local button=view.right_list_tabs[other]
      eq(button.visible,true); eq(button.width>0,true); eq(button.height>0,true)
      eq(button.y>=0,true); eq(button.y+button.height<=card.y,true)
    end
    if key=="inventory" then
      assertInventorySectionControls(view)
      if presentation=="tabbed" then assertInventoryRowFits(view,layout) end
      if view.inventory_footer.visible then
        eq(output.y+output.height<=view.inventory_footer.y,true)
        eq(view.inventory_footer.y+view.inventory_footer.height<=card.y+card.height,true)
      end
    end
  end
  local bottom=layout.mode=="compact" and layout.header_height or layout.window_height-(layout.command_line_clearance or 0)-12
  eq(slot[2]+slot[4],bottom)
  assert(#row_failures==0,table.concat(row_failures,"; "))
end
test("combined fit boundary requires each equal half to fit inventory and shared measured minima",function()
  for _,case in ipairs({{800,1.2,32,12,"inventory"},{1920,.8,20.2,6,"shared"}}) do
    local view=combinedSkillsRunesView({combine_skills_runes=true,side_text_scale=case[2]})
    local state=combinedSkillsRunesState(40)
    if case[5]=="shared" then state.runes.items[1].name=string.rep("Long rune ",20) end
    view.list_measure.getSizeHint=function() return case[4]*10,case[3]*5 end
    local function resize(height)
      local layout=require("layout").compute(case[1],height,nil,nil,state.vitals,view.settings.display)
      -- A wider native scrollbar isolates the shared minimum from the footer.
      if case[5]=="shared" then layout.list_horizontal_scrollbar_height=48 end
      view:applyLayout(layout); view:update(state); return layout
    end
    local layout=resize(1081); assertCombinedSkillsRunesGeometry(view,layout)
    local row,bar=layout.list_row_height,layout.list_horizontal_scrollbar_height
    local inventory_min=view.inventory.height-view.inventory_output.height+row+(view.inventory_horizontal_overflow and bar or 0)
    local shared_min=view.skills.height-view.skills_output.height+row+(view.skills_horizontal_overflow and bar or 0)
    view.skills_runes_tabs.runes.click(); assertCombinedSkillsRunesGeometry(view,layout,"runes")
    shared_min=math.max(shared_min,view.runes.height-view.runes_output.height+row+(view.runes_horizontal_overflow and bar or 0))
    eq(case[5]=="inventory" and inventory_min>shared_min or case[5]=="shared" and shared_min>inventory_min,true)
    local threshold=view.inventory.y+8+2*math.ceil(math.max(inventory_min,shared_min))+12+(layout.command_line_clearance or 0)
    for _,offset in ipairs({-1,0,1,2,-1,0}) do
      layout=resize(threshold+offset)
      if offset<0 then
        assertCombinedFallbackSlot(view,layout)
        eq(view.settings.display.combine_skills_runes,true)
      else
        assertCombinedSkillsRunesGeometry(view,layout,view.skills_runes_active)
        eq(view.inventory.height>=inventory_min,true); eq(view[view.skills_runes_active].height>=shared_min,true)
        for _,tab in ipairs({"skills","runes"}) do
          view.skills_runes_tabs[tab].click(); assertCombinedSkillsRunesGeometry(view,layout,tab)
        end
      end
    end
  end
end)
test("combined resize growth shrink and compact fallback reuse slots without game sends",function()
  local oldSend,oldSendAll,oldExpand=send,sendAll,expandAlias; local calls=0
  local function forbidden() calls=calls+1; error("sidebar regression must not send a command") end
  send=forbidden; sendAll=forbidden; expandAlias=forbidden
  local ok,err=pcall(function()
    local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes",side_text_scale=1.1})
    local state=combinedSkillsRunesState(40); state.inventory=inventoryTabsState(40,1).inventory
    local root,tabs=view.root,view.skills_runes_tabs
    local fallback_errors,seen_errors={},{}
    local steps={{1920,1081,"combined"},{960,1001,"combined"},{800,501,"tabbed"},{800,261,"tabbed"},
      {760,700,"compact-tabs"},{320,500,"compact-tabs"},{800,169,"tabbed"},{800,408,"tabbed"},
      {1366,769,"combined"},{1920,1080,"combined"},{1920,1081,"combined"}}
    local first_height
    for cycle=1,2 do
      for index,size in ipairs(steps) do
        local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals,view.settings.display)
        view:applyLayout(layout); view:update(state)
        eq(view.root,root); eq(view.skills_runes_tabs,tabs); eq(view.right_lists_presentation,size[3])
        if size[3]=="combined" then
          assertCombinedSkillsRunesGeometry(view,layout,"runes")
          if not first_height then first_height=view.inventory.height end
          if index==1 or index==#steps then eq(view.inventory.height,first_height) end
          for _,section in ipairs({"equipped","carried"}) do
            eq(view.inventory_tabs[section].click(),section)
            for _,tab in ipairs({"skills","runes"}) do
              view.skills_runes_tabs[tab].click(); assertCombinedSkillsRunesGeometry(view,layout,tab)
              eq(view.inventory_active,section)
            end
          end
        else
          -- Exercise later growth and all tabs even when a short fallback clips
          -- a row, then report every distinct release regression together.
          local fits,fit_error=pcall(assertCombinedFallbackSlot,view,layout)
          if not fits and not seen_errors[fit_error] then
            seen_errors[fit_error]=true; fallback_errors[#fallback_errors+1]=fit_error
          end
          eq(view:setSkillsRunesTab("runes"),"runes")
          eq(view.runes.visible,true)
        end
        eq(view.settings.display.combine_skills_runes,true); eq(view.settings.display.skills_runes_tab,"runes")
      end
    end
    eq(calls,0)
    assert(#fallback_errors==0,table.concat(fallback_errors,"\n  "))
  end)
  send=oldSend; sendAll=oldSendAll; expandAlias=oldExpand
  assert(ok,err); eq(calls,0)
end)
test("combined pair buttons preserve the numerical Skill heading and scrolling data columns",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  eq(view.skills_title.visible,true)
  local header=view.skills_title.message:gsub("&nbsp;"," "):gsub("<[^>]+>","")
  eq(header,View.skillHeader(view.skill_name_width,view.skill_column_gaps,view.skill_level_width,view.skill_use_width))
  assert(header:find("LVL",1,true)); assert(header:find("USES",1,true))
  eq(view.skills_title.y>=view.skills_runes_tabs.skills.y+view.skills_runes_tabs.skills.height,true)
  eq(view.skills_title.y+view.skills_title.height<=view.skills_output.y,true)
  eq(view.skills_content.parent,view.skills_output); eq(view.runes_content.parent,view.runes_output)
  eq(view.skills_output.kind,"scrollbox"); eq(view.runes_output.kind,"scrollbox")
  eq(view.skills_content.font,view.list_font_family); eq(view.runes_content.font,view.list_font_family)
  eq(view.skills_content.fontSize,view.layout.list_font); eq(view.runes_content.fontSize,view.layout.list_font)
  eq(view.skills_content.height>view.skills_output.height,true)
  eq(view.skills_content.width>=#header*view.list_character_width,true)
  assert(view.skills_content.message:find("Skill&nbsp;40",1,true))
  eq(view.skills_content.y,0); eq(view.skills_content.x,0)
  view.skills_runes_tabs.runes.click()
  eq(view.runes_content.width>=28*view.list_character_width,true)
  eq(view.runes_content.height>view.runes_output.height,true)
  assert(runeContentLines(view)[41]:find("Rune 40",1,true))
end)
test("aligned Rune headers and full scroll extents survive combined outer tabs and compact resizing",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState()
  state.runes.items[1]={name="Empty",remaining=0}
  state.runes.items[2]={name=string.rep("Long Rune ",30),remaining=1}
  state.runes.items[40]={name="Last",remaining=string.rep("9",22)}
  local original=view.runes_content; local calls=0
  local oldSend,oldSendAll,oldExpand=send,sendAll,expandAlias
  local function forbidden() calls=calls+1; error("Rune display must not send game commands") end
  send=forbidden; sendAll=forbidden; expandAlias=forbidden
  local ok,err=pcall(function()
    for _,size in ipairs({{1920,1080},{960,500},{240,500},{900,1000},{1920,1080}}) do
      local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals,view.settings.display)
      view:applyLayout(layout); view:update(state)
      for _,key in ipairs({"runes","skills","runes"}) do
        if view.right_lists_presentation=="combined" then view.skills_runes_tabs[key].click()
        else view.right_list_tabs[key].click() end
        eq(view.runes_content,original); eq(view.runes_content.parent,view.runes_output)
        eq(view.runes_content.fontSize,layout.list_font); eq(view.runes_content.font,view.list_font_family)
        local lines=runeContentLines(view); eq(#lines,41)
        eq(lines[2]:sub(-1),"0"); eq(lines[41]:sub(-22),string.rep("9",22))
        for _,line in ipairs(lines) do eq(#line,324) end
        eq(view.runes_content.width,math.max(view.list_viewport_width,324*view.list_character_width))
        eq(view.runes_content.height>=41*layout.list_row_height,true)
        eq(combinedWidgetVisible(view.runes_content),key=="runes")
      end
    end
  end)
  send=oldSend; sendAll=oldSendAll; expandAlias=oldExpand
  assert(ok,err); eq(calls,0)
  eq(state.runes.items[1].remaining,0); eq(state.runes.items[40].name,"Last")
end)
test("combined tabs update hidden Runes and Skills without surfacing either inactive list",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState(2)
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  local skillSnapshot=view.skills_content.message
  state.runes.items={{name="Healing",remaining=2},{name="Force",remaining=90}}
  view:update(state)
  assert(view.runes_content.message:find("Healing",1,true)); eq(runeContentLines(view)[2]:sub(-1),"2")
  eq(view.skills_content.message,skillSnapshot); eq(combinedWidgetVisible(view.runes_content),false)
  eq(view.skills_runes_tabs.runes.click(),"runes")
  eq(combinedWidgetVisible(view.runes_content),true); eq(combinedWidgetVisible(view.skills_content),false)
  state.skills.items={{name="Clawing",level=31,remain=0},{name="Biting",level=4,remain=105}}
  view:update(state)
  assert(view.skills_content.message:find("Clawing",1,true)); eq(combinedWidgetVisible(view.skills_content),false)
  eq(view.runes_content.visible,true)
  view.skills_runes_tabs.skills.click()
  assert(view.skills_content.message:find("Clawing",1,true)); eq(combinedWidgetVisible(view.runes_content),false)
  eq(state.skills.items[1].name,"Clawing"); eq(state.runes.items[1].name,"Healing")
end)
test("direct list rendering obeys combined visibility including empty hidden snapshots",function()
  local view=combinedSkillsRunesView()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(combinedSkillsRunesState(1))
  view:renderRunes({runes={items={}}})
  eq(combinedWidgetVisible(view.runes_content),false); eq(view.runes_content.message:find("Translocation",1,true),nil)
  view.skills_runes_tabs.runes.click()
  view:renderSkills({skills={items={}}})
  eq(combinedWidgetVisible(view.skills_content),false); eq(view.skills_content.message:find("Identify",1,true),nil)
  eq(view.runes_output.visible,true)
end)
test("saved combined tab is shown before first refresh and selection is independent of inventory sections",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  eq(view.skills_runes_active,"runes")
  view:applyLayout(require("layout").compute(1920,1080)); view:update(combinedSkillsRunesState())
  assertCombinedSkillsRunesGeometry(view,view.layout,"runes")
  view.inventory_tabs.equipped.click(); eq(view.inventory_active,"equipped")
  view.skills_runes_tabs.skills.click(); eq(view.inventory_active,"equipped")
  view.inventory_tabs.carried.click(); eq(view.skills_runes_active,"skills")
  assert(view.inventory_content.message:find("Carried item 1",1,true))
end)
test("combined tabs delegate selection to the controller exactly once",function()
  local view=combinedSkillsRunesView(); view:applyLayout(require("layout").compute(1920,1080))
  local calls={}
  view:setOptionsActionCallback(function(action,key)
    calls[#calls+1]={action,key}; eq(action,"skills_runes_tab")
    return view:setSkillsRunesTab(key)
  end)
  eq(view.skills_runes_tabs.runes.click(),"runes"); eq(#calls,1); eq(calls[1][2],"runes")
  eq(view.skills_runes_active,"runes")
  view:setSkillsRunesTab("skills"); view:setCombinedSkillsRunes(false)
  view:setCombinedSkillsRunes(true); eq(#calls,1); eq(view.skills_runes_active,"skills")
end)
test("failed controller tab selection never replaces a saved or synchronized selection",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  view:applyLayout(require("layout").compute(1920,1080))
  local count=0
  view:setOptionsActionCallback(function(action,key)
    count=count+1; eq(action,"skills_runes_tab"); eq(key,"skills")
    return nil,"Could not save tab"
  end)
  eq(view.skills_runes_tabs.skills.click(),nil); eq(count,1); eq(view.skills_runes_active,"runes")
  assertCombinedSkillsRunesGeometry(view,view.layout,"runes")
  view:setOptionsActionCallback(function()
    view:setSkillsRunesTab("runes"); return nil,"Could not save tab"
  end)
  eq(view.skills_runes_tabs.skills.click(),nil); eq(view.skills_runes_active,"runes")
end)
test("combine Options control follows controller state including a successfully saved false",function()
  local view=combinedSkillsRunesView(); view:applyLayout(require("layout").compute(1920,1080))
  local button=view.option_action_buttons.combine_skills_runes; local calls=0
  eq(view.preferences.keys.main_skills,"list_display")
  eq(view.preferences.keys.combine_skills_runes,"list_display")
  view:setOptionsActionCallback(function(action)
    calls=calls+1; eq(action,"combine_skills_runes")
    return view:setCombinedSkillsRunes(false)
  end)
  view.color_toggle.click(); assert(view.option_action_buttons.list_display.click()); eq(button.visible,true);assert(button.y>view.option_action_buttons.main_skills.y)
  eq(button.click(),false); eq(calls,1)
  eq(button.option_text,"COMBINED SKILLS / RUNES: OFF"); eq(view.right_lists_presentation,"stacked")
  view:setCombinedSkillsRunes(true); eq(calls,1)
  eq(button.option_text,"COMBINED SKILLS / RUNES: ON"); eq(view.right_lists_presentation,"combined")
  view:setOptionsActionCallback(function() return nil,"Could not save preference" end)
  eq(button.click(),nil); eq(button.option_text,"COMBINED SKILLS / RUNES: ON")
  eq(view.right_lists_presentation,"combined")
  view:setOptionsActionCallback(function()
    view:setCombinedSkillsRunes(false); return nil,"Could not save preference"
  end)
  eq(button.click(),nil); eq(button.option_text,"COMBINED SKILLS / RUNES: OFF")
  eq(view.right_lists_presentation,"stacked")
end)
test("combined tab local switching and sync setters never send game commands",function()
  local oldSend,oldSendAll,oldExpand=send,sendAll,expandAlias; local calls=0
  local function forbidden() calls=calls+1; error("tab controls must not send a command") end
  send=forbidden; sendAll=forbidden; expandAlias=forbidden
  local ok,err=pcall(function()
    local view=combinedSkillsRunesView(); view:applyLayout(require("layout").compute(1920,1080))
    view:update(combinedSkillsRunesState())
    for _,key in ipairs({"runes","spells","skills","runes"}) do eq(view.skills_runes_tabs[key].click(),key) end
    eq(view:setCombinedSkillsRunes(false),false); eq(view.right_list_tabs.spells.click(),"spells")
    eq(view:setCombinedSkillsRunes(true),true)
    eq(view:setSkillsRunesTab("skills"),"skills")
    eq(calls,0)
  end)
  send=oldSend; sendAll=oldSendAll; expandAlias=oldExpand
  assert(ok,err); eq(calls,0)
end)
test("short and compact fallback retains combined preference and restores the saved pair tab on growth",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  local state=combinedSkillsRunesState()
  for _,size in ipairs({{1920,1080},{800,261},{760,700},{320,260},{960,1000},{1920,1080}}) do
    local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals)
    view:applyLayout(layout); view:update(state)
    eq(view.skills_runes_active,"runes")
    if size[1]>=800 and size[2]>=1000 then
      assertCombinedSkillsRunesGeometry(view,layout,"runes")
    else
      eq(view.right_lists_presentation,size[1]<800 and "compact-tabs" or "tabbed")
      for _,button in pairs(view.skills_runes_tabs) do eq(button.visible,false) end
      for _,key in ipairs({"skills","runes","inventory"}) do
        view.right_list_tabs[key].click()
        eq(view[key].visible,true); eq(view[key.."_output"].visible,true)
        eq(view[key.."_output"].height>=layout.list_row_height,true)
        eq(view.skills_runes_active,key=="inventory" and "runes" or key)
      end
    end
  end
  eq(view.settings.display.combine_skills_runes,true); eq(view.settings.display.skills_runes_tab,"runes")
end)
test("impossibly short rails hide both tab sets and report actual hidden presentation",function()
  local view=combinedSkillsRunesView()
  view:applyLayout(require("layout").compute(960,150)); view:update(combinedSkillsRunesState())
  eq(view.right_lists_presentation,"hidden")
  for _,key in ipairs({"inventory","skills","runes"}) do
    eq(view[key].visible,false); eq(view[key.."_output"].visible,false); eq(combinedWidgetVisible(view[key.."_content"]),false)
    eq(view.right_list_tabs[key].visible,false)
  end
  for _,button in pairs(view.skills_runes_tabs) do eq(button.visible,false) end
  view:applyLayout(require("layout").compute(1920,1080))
  assertCombinedSkillsRunesGeometry(view,view.layout,"skills")
end)
test("switching combined mode restores all separate cards and the selected tab without changing state",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  view.skills_runes_tabs.runes.click(); local tabs=view.skills_runes_tabs
  for cycle=1,5 do
    eq(view:setCombinedSkillsRunes(false),false); eq(view.right_lists_presentation,"stacked")
    for _,key in ipairs({"inventory","skills","runes"}) do
      eq(view[key].visible,true); eq(view[key.."_output"].visible,true); eq(view[key.."_content"].visible,true)
    end
    eq(view.skills_runes_tabs.skills.visible,false); eq(view.skills_runes_tabs.runes.visible,false)
    eq(view:setCombinedSkillsRunes(true),true); eq(view.skills_runes_tabs,tabs)
    assertCombinedSkillsRunesGeometry(view,view.layout,"runes")
    eq(view.last_state,state)
  end
end)
test("combined native visibility never relies on a synthetic visible field",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  for _,key in ipairs({"inventory","skills","runes"}) do
    for _,suffix in ipairs({"","_title","_output","_content"}) do nativeInventoryVisibility(view[key..suffix]) end
  end
  nativeInventoryVisibility(view.inventory_footer)
  for _,button in pairs(view.skills_runes_tabs) do nativeInventoryVisibility(button) end
  for _,button in pairs(view.right_list_tabs) do nativeInventoryVisibility(button) end
  for _,selected in ipairs({"runes","skills","runes"}) do
    view.skills_runes_tabs[selected].click(); view:update(state)
    eq(view.skills_runes_active,selected); eq(view.right_lists_presentation,"combined")
    for _,key in ipairs({"skills","runes"}) do
      eq(nativeInventoryVisible(view[key]),key==selected)
      eq(nativeInventoryVisible(view[key.."_output"]),key==selected)
      eq(view[key.."_content"].visible,nil); eq(combinedWidgetVisible(view[key.."_content"]),key==selected)
    end
    eq(nativeInventoryVisible(view.inventory_output),true)
    for _,button in pairs(view.skills_runes_tabs) do eq(nativeInventoryVisible(button),true); eq(button.raised,true) end
    for _,button in pairs(view.skills_runes_tabs) do button.raised=nil end
    view:applyLayout(require("layout").compute(800,261))
    eq(view.right_lists_presentation,"tabbed")
    for _,button in pairs(view.skills_runes_tabs) do eq(nativeInventoryVisible(button),false); eq(button.raised,nil) end
    view:applyLayout(require("layout").compute(1920,1080))
    for _,button in pairs(view.skills_runes_tabs) do eq(nativeInventoryVisible(button),true); eq(button.raised,true) end
  end
end)
test("repeated combined resizes preserve widget ownership fonts sorting and full scroll extents",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="skills",
    sidebar_skill_sort={primary="uses",direction="desc",secondary="level",secondary_direction="asc"}})
  local state=combinedSkillsRunesState(); local tabs=view.skills_runes_tabs
  for cycle=1,3 do
    for _,size in ipairs({{1920,1080},{960,1000},{1366,768},{800,408},{760,700},{1920,1080}}) do
      local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals)
      view:applyLayout(layout); view:update(state); eq(view.skills_runes_tabs,tabs)
      eq(view.skills_content.fontSize,layout.list_font); eq(view.runes_content.fontSize,layout.list_font)
      eq(view.skills_content.parent,view.skills_output); eq(view.runes_content.parent,view.runes_output)
      eq(view.settings.display.sidebar_skill_sort.primary,"uses")
      assert(view.skills_content.message:find("Skill&nbsp;40",1,true)<view.skills_content.message:find("Skill&nbsp;2",1,true))
      eq(view.skills_content.height>=40*layout.list_row_height,true)
      eq(view.runes_content.height>=40*layout.list_row_height,true)
      if view.right_lists_presentation=="combined" then assertCombinedSkillsRunesGeometry(view,layout,"skills") end
    end
  end
  eq(state.skills.items[1].name,"Identify Armor Quality"); eq(#state.skills.items,40)
end)
test("combined horizontal overflow stays scrollable without reducing fonts in narrow rails",function()
  for _,glyph in ipairs({8,12}) do
    for _,size in ipairs({{800,1000},{960,1000},{1920,1080}}) do
      local view=combinedSkillsRunesView(nil,glyph); local state=combinedSkillsRunesState()
      view.list_scrollbar_width=32
      local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals)
      view:applyLayout(layout); view:update(state)
      for _,key in ipairs({"skills","runes"}) do
        view.skills_runes_tabs[key].click()
        eq(view[key.."_content"].fontSize,layout.list_font)
        eq(view[key.."_content"].width>=view.list_viewport_width,true)
        eq(view[key.."_content"].height>view[key.."_output"].height,true)
        eq(view[key.."_output"].height>=layout.list_row_height+layout.list_horizontal_scrollbar_height,true)
        if size[1]<1000 then
          eq(view[key.."_content"].width>view[key.."_output"].width,true)
          eq(view[key.."_horizontal_overflow"],true)
        end
      end
    end
  end
end)
test("independent combined profiles keep selections data and controller callbacks isolated",function()
  local first,second=combinedSkillsRunesView(),combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  local firstState,secondState=combinedSkillsRunesState(2),combinedSkillsRunesState(2)
  firstState.skills.items[1].name="First Clawing"; secondState.runes.items[1].name="Second Healing"
  first:applyLayout(require("layout").compute(1920,1080)); first:update(firstState)
  second:applyLayout(require("layout").compute(960,1000)); second:update(secondState)
  local calls=0; first:setOptionsActionCallback(function(action,key) calls=calls+1; return first:setSkillsRunesTab(key) end)
  first.skills_runes_tabs.runes.click(); eq(calls,1); eq(second.skills_runes_active,"runes")
  second.skills_runes_tabs.skills.click(); eq(first.skills_runes_active,"runes"); eq(calls,1)
  assert(first.skills_runes_tabs~=second.skills_runes_tabs)
  assert(first.skills_content.message:find("First&nbsp;Clawing",1,true))
  eq(second.skills_content.message:find("First",1,true),nil)
  assert(runeContentLines(second)[2]:find("Second Healing",1,true))
  eq(first.runes_content.message:find("Second",1,true),nil)
  eq(first.last_state,firstState); eq(second.last_state,secondState)
end)
test("Spells uses only the latest prepared corridors, with aligned counts and no elemental text",function()
  local view=combinedSkillsRunesView({skills_runes_tab="runes"})
  local state=combinedSkillsRunesState(1); state.runes.items={{name="Metal",remaining=59}}
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  local tabs,content=view.skills_runes_tabs,view.spells_content
  local runes=view.runes_content.message
  eq(tabs.spells.click(),"spells"); eq(listContentLines(content)[1],"Type info runespells")
  eq(view.runes_output.visible,false); eq(view.skills_output.visible,false)
  state.spells={known=true,items={
    {number=1,name="Force fist",alias="fist",alignment="N",casts=4},
    {number=10,name="War cry",alias="war",alignment="N",casts=12},
  }}
  view:update(state)
  local rows=listContentLines(content)
  eq(#rows,3); assert(rows[1]:match("^%s*# Spell%s+Alias Al Casts$"))
  assert(rows[2]:match("^ 1 Force fist%s+fist%s+N%s+4$")); assert(rows[3]:match("^10 War cry%s+war%s+N%s+12$"))
  eq(rows[2]:find("fist",14,true),rows[1]:find("Alias",1,true)); eq(#rows[1],#rows[2]); eq(#rows[2],#rows[3])
  eq(view.runes_content.message,runes); eq(content.message:find("Metal",1,true),nil)
  state.spells.items[1].casts=0; view:update(state); eq(listContentLines(content)[2]:sub(-1),"0")
  eq(tabs.runes.click(),"runes"); eq(view.runes_content.message,runes); eq(combinedWidgetVisible(content),false)
  state.spells.items={{number=3,name="Warrior's dexterity",alias="dex",alignment="N",casts=5}}
  view:update(state); eq(combinedWidgetVisible(content),false)
  eq(tabs.spells.click(),"spells"); rows=listContentLines(content)
  eq(#rows,2); assert(rows[2]:match("^3 Warrior's dexterity%s+dex%s+5$"))
  state.spells.items[1].name="Café <&>"; state.spells.items[1].alias="a&b"; view:update(state)
  assert(content.message:find("Café&nbsp;&lt;&amp;&gt;",1,true)); assert(content.message:find("a&amp;b",1,true))
  state.spells={known=false,items={}}; view:update(state)
  eq(content.message:find("Café",1,true),nil); eq(listContentLines(content)[1],"Type info runespells")
  state.spells.known=true; view:update(state)
  eq(table.concat(listContentLines(content),"\n"),"No prepared spells\nType info runespells")
end)

test("Spells stays beside Runes and scrolls inside its own slot through layout changes",function()
  local view=combinedSkillsRunesView({skills_runes_tab="spells"})
  local state=combinedSkillsRunesState(1); state.spells={known=true,items={}}
  for i=1,40 do state.spells.items[i]={number=i,name="Warrior's dexterity",alias="dex",alignment="N",casts=i} end
  local card,output,content=view.spells,view.spells_output,view.spells_content
  eq(output.kind,"scrollbox"); eq(content.container,output)
  for _,widget in ipairs({card,output,content}) do nativeInventoryVisibility(widget) end
  for _,size in ipairs({{1920,1080,true,"combined"},{1920,1080,false,"stacked"},
      {800,501,false,"tabbed"},{320,500,true,"compact-tabs"},{760,700,true,"compact-tabs"},
      {960,1000,true,"combined"},{1366,768,true,"combined"},{1920,1080,true,"combined"}}) do
    view:setCombinedSkillsRunes(size[3])
    local layout=require("layout").compute(size[1],size[2],nil,nil,state.vitals,view.settings.display)
    view:applyLayout(layout); view:update(state)
    eq(view.right_lists_presentation,size[4]); eq(view.skills_runes_active,"spells")
    local combined,stacked=size[4]=="combined",size[4]=="stacked"
    local tabs=combined and view.skills_runes_tabs or view.right_list_tabs
    eq(view.skills_runes_tabs.spells.visible,combined); eq(view.right_list_tabs.spells.visible,not combined)
    local previous
    for _,key in ipairs(combined and {"skills","runes","spells","tactical"} or stacked and {"runes","spells","tactical"} or view.right_list_tab_order) do
      local button=tabs[key] or view.right_list_tabs[key]
      eq(button.visible,true); eq(button.raised,true); assert(button.width>0 and button.x>=0)
      if previous then assert(previous.x+previous.width<=button.x); eq(button.y,previous.y) end
      assert(button.x+button.width<=size[1] and button.y+button.height<=output.y); previous=button
    end
    if size[1]>=1366 then assert(tabs.spells.message:find("SPELLS",1,true)) end
    eq(view.spells_content,content); eq(combinedWidgetVisible(content),true)
    eq(view.runes_output.visible,false); eq(view.tactical_output.visible,false); eq(view.skills_output.visible,stacked)
    if combined or stacked then assert(view.inventory.y+view.inventory.height<=card.y) end
    if stacked then assert(card.y+card.height<=view.skills.y) end
    assert(output.y>=card.y and output.y+output.height<=card.y+card.height)
    assert(card.y+card.height<=(layout.mode=="compact" and layout.header_height or size[2]-12))
    local width,height=content:getSizeHint()
    assert(content.width>=width and content.height>=height and content.height>output.height)
    eq(content.font,view.list_font_family); eq(content.fontSize,layout.list_font)
    local rows=listContentLines(content); eq(#rows,41); assert(rows[41]:match("^40 Warrior's dexterity%s+dex%s+.*40$"))
    if size[1]==800 then eq(view.spells_horizontal_overflow,true); eq(rows[1]:find(" Al ",1,true),nil) end
    if size[1]==760 then eq(view.spells_horizontal_overflow,false); assert(rows[1]:find(" Al ",1,true)) end
    eq(tabs.runes.click(),"runes"); eq(combinedWidgetVisible(content),false); eq(view.runes_output.visible,true)
    eq(view.right_list_tabs.tactical.click(),"tactical"); eq(view.tactical_refresh.visible,true)
    eq(tabs.spells.click(),"spells"); eq(view.tactical_refresh.visible,false); eq(combinedWidgetVisible(content),true)
  end
end)

test("Spells moves the alias and casts to a second line when a scrollbar would cover the only row",function()
  local view=combinedSkillsRunesView({skills_runes_tab="spells"},9)
  local state=combinedSkillsRunesState(1)
  state.spells={known=true,items={{number=10,name="Warrior's dexterity",alias="dex",alignment="N",casts=5}}}
  local layout=require("layout").compute(320,260)
  view:applyLayout(layout); view:update(state)
  local rows=listContentLines(view.spells_content)
  eq(#rows,4); assert(rows[3]:match("^10 Warrior's dexterity")); assert(rows[4]:match("^%s+dex%s+5$"))
  eq(view.spells_horizontal_overflow,false); assert(view.spells_output.height>=layout.list_row_height)
  assert(view.spells_content:getSizeHint()<=view.list_viewport_width)
  view:applyLayout(require("layout").compute(760,700))
  rows=listContentLines(view.spells_content)
  eq(#rows,2); assert(rows[2]:match("^10 Warrior's dexterity%s+dex%s+N%s+5$"))
end)

test("Spells saves through the tab callback and reuse clears old reports without mutating input",function()
  local view=combinedSkillsRunesView(); local state=combinedSkillsRunesState(1)
  state.spells={known=true,items={{number=1,name="Force fist",alias="fist",alignment="N",casts=4}}}
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  local calls=0
  view:setOptionsActionCallback(function(action,key)
    calls=calls+1; eq(action,"skills_runes_tab"); eq(key,"spells")
    if calls==1 then return nil,"save failed" end
    return view:setSkillsRunesTab(key)
  end)
  local button=view.skills_runes_tabs.spells
  eq(button.click(),nil); eq(view.skills_runes_active,"skills"); eq(view.skills_output.visible,true)
  eq(button.click(),"spells"); eq(calls,2); eq(view.settings.display.skills_runes_tab,"spells")
  view:setCombinedSkillsRunes(false); eq(view.right_lists_presentation,"stacked")
  view:setOptionsActionCallback(function() return nil,"save failed" end)
  eq(view.right_list_tabs.runes.click(),nil); eq(view.spells_output.visible,true)
  button:setClickCallback(function() error("retired callback") end)
  assert(view:prepareForReuse(view.settings)); eq(view.skills_runes_active,"spells")
  eq(listContentLines(view.spells_content)[1],"Type info runespells"); eq(state.spells.items[1].casts,4)
  eq(view.right_list_tabs.runes.click(),"runes"); view:setCombinedSkillsRunes(true)
  eq(button.click(),"spells"); view:update(state); assert(listContentLines(view.spells_content)[2]:find("Force fist",1,true))
  view.spells_content.container=view.runes_output; eq(View.validateReusable(view,view.settings),nil)
end)

test("view reuse retains combined selection rebinds pair callbacks and invalidates list caches",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  local state=combinedSkillsRunesState(); view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  local root,tabs=view.root,view.skills_runes_tabs
  view:setOptionsActionCallback(function() error("retired controller callback") end)
  for _,button in pairs(tabs) do button:setClickCallback(function() error("retired pair callback") end) end
  eq(View.validateReusable(view,view.settings),true)
  eq(view:prepareForReuse(view.settings),true)
  eq(view.root,root); eq(root.deleted,nil); eq(view.skills_runes_tabs,tabs)
  eq(view.options_action_callback,nil); eq(view.skills_runes_active,"runes")
  eq(view.runes_signature,nil); eq(view.skills_signature,nil)
  view:update(state); eq(tabs.skills.click(),"skills"); eq(tabs.runes.click(),"runes")
  assertCombinedSkillsRunesGeometry(view,view.layout,"runes")
end)
test("view reuse rejects missing malformed or foreign-parent combined controls",function()
  for _,damage in ipairs({"table","button","echo","callback","parent","active"}) do
    local view=combinedSkillsRunesView()
    if damage=="table" then view.skills_runes_tabs=nil
    elseif damage=="button" then view.skills_runes_tabs.skills=nil
    elseif damage=="echo" then view.skills_runes_tabs.runes.echo=nil
    elseif damage=="callback" then view.skills_runes_tabs.skills.setClickCallback=nil
    elseif damage=="parent" then view.skills_runes_tabs.runes.container=view.inventory_output; view.skills_runes_tabs.runes.parent=view.inventory_output
    else view.skills_runes_active="inventory" end
    local ok,err=View.validateReusable(view,view.settings)
    eq(ok,nil); assert(type(err)=="string" and #err>0)
  end
end)

test("native combined tab labels are raised after their root-sibling card and content",function()
  local view=combinedSkillsRunesView(); local events={}
  view:applyLayout(require("layout").compute(1920,1080)); view:update(combinedSkillsRunesState())
  for _,key in ipairs({"skills","runes","spells"}) do
    local button=view.skills_runes_tabs[key]; nativeInventoryVisibility(button)
    local raise=button.raise
    function button:raise() events[#events+1]="tab:"..key; return raise(self) end
    local parts=key=="spells" and {"","_output","_content"} or {"","_title","_output","_content"}
    for _,suffix in ipairs(parts) do
      local widget=view[key..suffix]; local originalRaise=widget.raise
      function widget:raise() events[#events+1]="card:"..key; return originalRaise(self) end
    end
  end
  for _,selected in ipairs({"skills","runes","spells"}) do
    events={}; view.skills_runes_tabs[selected].click()
    local lastCard=0; local firstTab=#events+1
    for index,event in ipairs(events) do
      if event:match("^card:") then lastCard=index end
      if event:match("^tab:") then firstTab=math.min(firstTab,index) end
    end
    eq(lastCard>0,true); eq(firstTab>lastCard,true)
    for _,button in pairs(view.skills_runes_tabs) do
      eq(button.visible,nil); eq(button.hidden,false); eq(button.raised,true)
    end
  end
end)
test("combined cards reserve a complete row and scrollbar through larger measured fonts",function()
  for _,width in ipairs({960,1920}) do
    for _,height in ipairs({600,768,1080}) do
      for _,scale in ipairs({.8,1.2}) do
        for _,rowHeight in ipairs({20,32}) do
          local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="skills",side_text_scale=scale})
          local state=combinedSkillsRunesState()
          view.list_measure.getSizeHint=function() return 80,rowHeight*5 end
          local layout=require("layout").compute(width,height,nil,nil,state.vitals,view.settings.display)
          view:applyLayout(layout); view:update(state)
          eq(layout.list_row_height,rowHeight)
          if view.right_lists_presentation=="combined" then
            assertCombinedSkillsRunesGeometry(view,layout,"skills")
            view.skills_runes_tabs.runes.click(); assertCombinedSkillsRunesGeometry(view,layout,"runes")
          else
            eq(view.right_lists_presentation,"tabbed")
            for _,button in pairs(view.skills_runes_tabs) do eq(button.visible,false) end
          end
          eq(view.skills_content.fontSize,layout.list_font); eq(view.runes_content.fontSize,layout.list_font)
        end
      end
    end
  end
end)
test("invalid shared tab keys leave selection saved settings and presentation unchanged",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  view:applyLayout(require("layout").compute(1920,1080)); local calls=0
  view:setOptionsActionCallback(function() calls=calls+1; error("must reject before delegating") end)
  for _,key in ipairs({"inventory","missing","RUNES",false,{}}) do
    eq(view:setSkillsRunesTab(key),nil); eq(view:selectSkillsRunesTab(key),nil)
    eq(view.skills_runes_active,"runes"); eq(view.settings.display.skills_runes_tab,"runes")
    eq(view.right_lists_presentation,"combined"); eq(calls,0)
  end
  eq(view:setSkillsRunesTab(nil),nil); eq(view:selectSkillsRunesTab(nil),nil)
end)
test("retired shared and fallback clicks cannot save or repaint after disposal",function()
  local view=combinedSkillsRunesView(); view:applyLayout(require("layout").compute(1920,1080))
  local pair=view.skills_runes_tabs.runes.click; local outer=view.right_list_tabs.skills.click
  local calls=0; view:setOptionsActionCallback(function() calls=calls+1; error("retired save callback") end)
  assert(view:delete()); eq(view.root,nil); eq(view.disposed,true)
  eq(pair(),nil); eq(outer(),nil); eq(calls,0)
end)
test("view reuse rejects a removed or damaged combined-list Options control",function()
  for _,damage in ipairs({"missing","echo"}) do
    local view=combinedSkillsRunesView()
    if damage=="missing" then view.option_action_buttons.combine_skills_runes=nil
    else view.option_action_buttons.combine_skills_runes.echo=nil end
    local ok,err=View.validateReusable(view,view.settings)
    eq(ok,nil); assert(type(err)=="string" and #err>0)
  end
end)

local function nativeRuneListVisibility(view)
  for _,key in ipairs({"inventory","skills","runes"}) do
    for _,suffix in ipairs({"","_title","_output","_content"}) do nativeInventoryVisibility(view[key..suffix]) end
  end
  nativeInventoryVisibility(view.inventory_footer)
  for _,button in pairs(view.skills_runes_tabs) do nativeInventoryVisibility(button) end
  for _,button in pairs(view.right_list_tabs) do nativeInventoryVisibility(button) end
end
local function retryRuneState()
  local state=combinedSkillsRunesState(1)
  state.runes.items={{name="Force",remaining=100}}
  return state
end
test("native cached rune content follows tab changes and cleared or restored captures",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  local state=retryRuneState()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  nativeRuneListVisibility(view)
  local echo=view.runes_content.echo; local repaints=0
  function view.runes_content:echo(value) repaints=repaints+1; return echo(self,value) end
  local signature=view.runes_signature
  eq(view:setSkillsRunesTab("skills"),"skills"); view:update(state)
  eq(view.runes_signature,signature); eq(repaints,0); eq(combinedWidgetVisible(view.runes_content),false)
  state.runes.items={}; view:update(state)
  eq(repaints,1); eq(view.runes_signature,""); eq(combinedWidgetVisible(view.runes_content),false)
  eq(view.runes_content.message:find("Force",1,true),nil); eq(#runeContentLines(view),1)
  eq(view:setSkillsRunesTab("runes"),"runes"); view:update(state)
  eq(repaints,1); eq(nativeInventoryVisible(view.runes_output),true); eq(combinedWidgetVisible(view.runes_content),true)
  eq(view:setSkillsRunesTab("skills"),"skills")
  view.runes_output:hide(true); eq(view.runes_output.auto_hidden,true)
  state.runes.items={{name="Force",remaining=100}}; view:renderRunes(state)
  eq(repaints,2); eq(combinedWidgetVisible(view.runes_content),false); eq(view.runes_signature,signature)
  view.runes_output:show(true); eq(view.runes_output.auto_hidden,false)
  eq(view:setSkillsRunesTab("runes"),"runes"); view:update(state)
  eq(repaints,2); eq(nativeInventoryVisible(view.runes_output),true); eq(combinedWidgetVisible(view.runes_content),true)
  assert(runeContentLines(view)[2]:match("Force%s+100")); eq(view.runes_content.visible,nil)
end)
test("empty rune captures retry title and content echo failures before committing the cache",function()
  for _,key in ipairs({"runes_title","runes_content"}) do
    local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
    local state=retryRuneState()
    view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
    nativeRuneListVisibility(view)
    local signature=view.runes_signature; local widget=view[key]; local echo=widget.echo; local attempts=0
    widget.echo=function() attempts=attempts+1; error("synthetic empty rune "..key.." failure") end
    state.runes.items={}
    local ok,err=pcall(view.renderRunes,view,state)
    widget.echo=echo
    eq(ok,false); assert(tostring(err):find("synthetic empty rune "..key.." failure",1,true))
    eq(attempts,1); eq(view.runes_signature,signature)
    view:renderRunes(state)
    eq(view.runes_signature,""); eq(#runeContentLines(view),1)
    eq(view.runes_content.message:find("Force",1,true),nil); eq(combinedWidgetVisible(view.runes_content),true)
    local contentEcho=view.runes_content.echo; local repaints=0
    function view.runes_content:echo(value) repaints=repaints+1; return contentEcho(self,value) end
    view:renderRunes(state); eq(repaints,0)
  end
end)
test("rune rendering honors native Geyser hidden and auto_hidden output flags",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="runes"})
  local state=retryRuneState()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  nativeRuneListVisibility(view)
  for index,case in ipairs({{true,false,false},{false,true,false},{true,true,false},{false,false,true}}) do
    view.runes_output.hidden=case[1]; view.runes_output.auto_hidden=case[2]
    state.runes.items[1].remaining=100-index
    view:renderRunes(state)
    eq(view.runes_output.visible,nil); eq(view.runes_content.visible,nil)
    eq(view.runes_content.hidden,not case[3]); eq(combinedWidgetVisible(view.runes_content),case[3])
  end
end)
test("combined Skills to stacked layout shows unchanged runes with native visibility",function()
  local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab="skills"})
  local state=retryRuneState()
  view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
  nativeRuneListVisibility(view)
  eq(view.right_lists_presentation,"combined"); eq(combinedWidgetVisible(view.runes_content),false)
  local signature,html=view.runes_signature,view.runes_content.message
  local echo=view.runes_content.echo; local repaints=0
  function view.runes_content:echo(value) repaints=repaints+1; return echo(self,value) end
  eq(view:setCombinedSkillsRunes(false),false)
  for _=1,3 do
    view:update(state)
    eq(view.right_lists_presentation,"stacked")
    eq(view.runes_output.visible,nil); eq(view.runes_content.visible,nil)
    eq(nativeInventoryVisible(view.runes_output),true); eq(combinedWidgetVisible(view.runes_content),true)
    eq(view.runes_signature,signature); eq(view.runes_content.message,html)
    eq(repaints,0)
  end
end)
for _,operation in ipairs({"echo","move","resize","show","hide"}) do
  test("unchanged rune render retries after a failed "..operation,function()
    local view=combinedSkillsRunesView({combine_skills_runes=true,skills_runes_tab=operation=="hide" and "skills" or "runes"})
    local state=retryRuneState()
    view:applyLayout(require("layout").compute(1920,1080)); view:update(state)
    nativeRuneListVisibility(view)
    local signature=view.runes_signature
    local original=view.runes_content[operation]; local attempts=0
    view.runes_content[operation]=function()
      attempts=attempts+1; error("synthetic rune "..operation.." failure")
    end
    state.runes.items[1].remaining=99
    local ok,err=pcall(view.renderRunes,view,state)
    view.runes_content[operation]=original
    eq(ok,false); assert(tostring(err):find("synthetic rune "..operation.." failure",1,true))
    eq(attempts,1); eq(view.runes_signature,signature)
    view:renderRunes(state)
    assert(view.runes_signature~=signature)
    local text=view.runes_content.message:gsub("<[^>]+>",""):gsub("&nbsp;"," ")
    assert(text:match("Force%s+99"),text)
    eq(combinedWidgetVisible(view.runes_content),operation~="hide")
    local echo=view.runes_content.echo; local repaints=0
    function view.runes_content:echo(value) repaints=repaints+1; return echo(self,value) end
    view:renderRunes(state); eq(repaints,0)
  end)
end

test("roll insights can be reopened, resized and previewed without replacing live settings or an unsaved draft",function()
  for _,size in ipairs({{420,280},{800,600},{1600,900}}) do
    local view=chatView(); view:applyLayout(require("layout").compute(size[1],size[2]))
    local r=require("autoroller").new({}, {use_min_stats=true,min_stats={INT=4,CON=6,WIL=4},target_total=99,logging_enabled=false})
    r:start()
    local targets={STR=4,INT=3,WIS=4,DEX=7,AGI=6,CON=6,CHA=6,WIL=4,PRE=6,PER=3,LUK=4}
    assert(r:record(targets,"creator",require("autoroller").order)); assert(r:confirmSessionRoll("creator"))
    view:setOptionsActionCallback(function(action,q) eq(action,"roller_insights"); return r:insightReport(q) end)
    view:showRollerSettings(r.cfg)
    view.roller_fields.target_total.input:print("68")
    assert(view.roller_insight_tab.click())
    local items=view.roller_insight_items
    eq(items.back.visible,true); eq(view.roller_content.visible,false); eq(items.detail11.visible,true)
    assert(items.down2.click()); eq(view.roller_insight_result.matches,1); eq(r.cfg.min_stats.INT,4)
    view:setRollerSession(r:sessionSummary()); eq(view.roller_insight_result.matches,1)
    view:applyLayout(require("layout").compute(600,400)); eq(view.roller_insight_result.matches,1)
    assert(items.back.click()); eq(items.detail1.visible,false); eq(view.roller_fields.target_total.input:getText(),"68")
    assert(view.roller_insight_tab.click()); eq(items.detail1.visible,true); eq(view.roller_insight_result.matches,0)
    assert(items.pool.click()); eq(items.copy.visible,false); eq(view.roller_insight_result.kind,"pool")
    assert(items.stats.click()); assert(items.down2.click()); assert(items.copy.click())
    eq(view.roller_fields.INT.input:getText(),"3"); eq(view.roller_fields.target_total.input:getText(),"68")
    eq(r.cfg.min_stats.INT,4); eq(view.roller_insight_request,nil)
    assert(view.roller_insight_tab.click()); view:hideRollerSettings()
    eq(items.back.visible,false); eq(view.roller_insight_scroll.visible,false); eq(view.roller_insight_tab.visible,false)
  end
end)

test("Character Insights compares sessions, lists zero-use skills and closes cleanly on a narrow screen",function()
  local v=chatView()
  local s=require("character_storage").empty()
  s.skill_gains=3; s.skills.Biting=3
  local data={active=true,name="Dace",enabled=true,session=s,lifetime=s,skills_known=true,ready_now={{name="Clawing",level=3,id=47}}}
  v:setOptionsActionCallback(function(action,enabled)
    if action=="character_history" then data.enabled=enabled; return true end
    if action=="character_insights" then return data end
  end)
  v:applyLayout(require("layout").compute(1200,800))
  v.option_action_buttons.character_insights.click()
  local p=v.character_panel
  assert(p.title.message:find("Dace",1,true)); assert(p.cells[1][3].message:find("Lifetime"))
  p.gains.click(); assert(p.cells[2][1].message:find("Biting"))
  v:applyLayout(require("layout").compute(360,300))
  eq(p.width<360,true); eq(p.height<300,true)
  p.ready.click(); assert(p.cells[2][1].message:find("Clawing")); assert(p.cells[2][3].message:find("47"))
  p.history.click(); eq(data.enabled,false)
  p.close.click(); eq(v.character_insights_visible,false); eq(p.box.visible,false)
  v:setAssignNotice("Assign · 3/16 marks"); assert(v.assign_notice.visible)
  v:setAssignNotice(nil); eq(v.assign_notice.visible,false)
  v:delete()
end)

local function gainsView(session,lifetime)
  local v=chatView()
  local data={active=true,name="Dace",enabled=true,session=session,lifetime=lifetime}
  v:setOptionsActionCallback(function(action,enabled)
    if action=="character_history" then data.enabled=enabled; return true end
    eq(action,"character_insights")
    return data
  end)
  v:applyLayout(require("layout").compute(1200,800))
  assert(v:showCharacterInsights("gains"))
  return v,v.character_panel,data
end

local function gainRow(p,index)
  local values={}
  for _,cell in ipairs(p.cells[index]) do
    if cell.insights_active then
      values[#values+1]=cell.message:gsub("<.->",""):gsub("&nbsp;","")
    end
  end
  return table.concat(values," | ")
end

test("Character Gains keeps the tallies and groups three raises newest first under their stat",function()
  local storage=require("character_storage")
  local s,l=storage.empty(),storage.empty()
  local function day(d) return os.time{year=2026,month=12,day=d,hour=12} end
  l.attributes={Intelligence=3,Wisdom=1}
  l.raises={
    {stat="Intelligence",skill="Alchemy",from=0,to=1,time=day(22)},
    {stat="Intelligence",skill="Spellcasting",from=1,to=2,time=day(23)},
    {stat="Wisdom",skill="First Aid",from=4,to=5,time=day(23)},
    {stat="Intelligence",skill="Channeling",from=2,to=3,time=day(24)},
  }
  s.attributes.Intelligence=1
  s.raises={l.raises[4]}
  local v,p=gainsView(s,l)
  eq(gainRow(p,3),"Stat gains | Session | Lifetime")
  eq(gainRow(p,4),"Intelligence | 1 | 3")
  eq(gainRow(p,5),"Channeling | 2 → 3 | 12/24/26")
  eq(gainRow(p,6),"Spellcasting | 1 → 2 | 12/23/26")
  eq(gainRow(p,7),"Alchemy | 0 → 1 | 12/22/26")
  eq(gainRow(p,8),"Wisdom | 0 | 1")
  eq(gainRow(p,9),"First Aid | 4 → 5 | 12/23/26")
  eq(gainRow(p,10),"Ready notices | Session | Lifetime")
  assert(p.cells[5][1].message:find("&nbsp;&nbsp;",1,true))
  eq(p.cells[4][1].message:find("&nbsp;&nbsp;",1,true),nil)
  assert(p.note.message:find("Skill • Level • Date",1,true))
  assert(p.note.tooltip:find("newest first",1,true))
  eq(l.raises[1].skill,"Alchemy")
  v:delete()
end)

test("Character Gains leaves unknown skills, levels and dates unspecified",function()
  local storage=require("character_storage")
  local s,l=storage.empty(),storage.empty()
  l.attributes.Intelligence=3
  l.raises={{stat="Intelligence"},{stat="Intelligence",skill="Alchemy",to=3},
    {stat="Intelligence",skill="Channeling",from=2}}
  local v,p=gainsView(s,l)
  eq(gainRow(p,5),"Channeling | From 2 | —")
  eq(gainRow(p,6),"Alchemy | Lv 3 | —")
  eq(gainRow(p,7),"Unknown skill | — | —")
  v:delete()
end)

test("Character Gains fits a long skill and compact date in the existing narrow scroll area",function()
  local storage=require("character_storage")
  local s,l=storage.empty(),storage.empty()
  l.attributes.Intelligence=2
  l.raises={
    {stat="Intelligence",skill=string.rep("A",24),from=123456788,to=123456789},
    {stat="Intelligence",skill="Identify Weapon Quality",from=12,to=13,
      time=os.time{year=2026,month=12,day=24,hour=12}},
  }
  local v,p,data=gainsView(s,l)
  local list=p.list
  data.skill_changes={{name="Channeling",used=4,left=3}}
  v:applyLayout(require("layout").compute(320,240))
  assert(p.note.message:find("Skill • Level • Date",1,true))
  assert(p.note.tooltip:find("Progress compares",1,true))
  local noteWidth,noteHeight=p.note:getSizeHint()
  assert(noteWidth<=p.note.width and noteHeight<=p.note.height)
  eq(gainRow(p,7),"Identify Weapon Quality | 12 → 13 | 12/24")
  eq(gainRow(p,8),string.rep("A",24).." | 123456788 → 123456789 | —")
  for i=7,8 do
    for _,cell in ipairs(p.cells[i]) do
      local width,height=cell:getSizeHint()
      eq(cell.parent,list)
      assert(width<=cell.width and height<=cell.height and cell.x+cell.width<=list.width)
      assert(p.cells[i+1][1].y>=cell.y+cell.height)
    end
  end
  v:applyLayout(require("layout").compute(1200,800))
  eq(gainRow(p,7),"Identify Weapon Quality | 12 → 13 | 12/24/26")
  v:delete()
end)

test("Character Gains interleaves history-off raises once and hides saved history on opt-out or error",function()
  local storage=require("character_storage")
  local s,l=storage.empty(),storage.empty()
  l.attributes.Intelligence=3
  l.raises={{stat="Intelligence",skill="Alchemy"},{stat="Intelligence",skill="Channeling"},
    {stat="Intelligence",skill="Spellcasting"}}
  s.attributes.Intelligence=3
  s.raises={l.raises[2],{stat="Intelligence",skill="Conjuration",sessionOnly=true},l.raises[3]}
  local v,p,data=gainsView(s,l)
  local function check(saved)
    eq(gainRow(p,4),"Intelligence | 3 | "..(saved and "3" or "—"))
    eq(gainRow(p,5),"Spellcasting | — | —")
    eq(gainRow(p,6),"Conjuration | — | —")
    eq(gainRow(p,7),"Channeling | — | —")
    if saved then eq(gainRow(p,8),"Alchemy | — | —") end
    eq(gainRow(p,saved and 9 or 8),"Ready notices | Session | Lifetime")
  end
  check(true)
  p.history.click(); check(false)
  p.history.click(); check(true)
  data.error="History unavailable"; v:renderCharacterInsights(); check(false)
  assert(p.note.message:find(data.error,1,true))
  assert(p.note.tooltip:find("Skill • Level • Date",1,true))
  v:delete()
end)

test("Character Gains preserves old totals and flags missing detail even with a recent raise",function()
  local storage=require("character_storage")
  local s,l=storage.empty(),storage.empty()
  s.attributes.Strength=2; s.raises=nil
  l.attributes.Strength=8; l.raises=nil
  local v,p=gainsView(s,l)
  eq(gainRow(p,4),"Strength | 2 | 8")
  eq(gainRow(p,5),"Earlier raise details unavailable")
  eq(gainRow(p,6),"Ready notices | Session | Lifetime")
  l.raises={{stat="Strength",skill="Brawling",from=3,to=4}}
  v:renderCharacterInsights()
  eq(gainRow(p,4),"Strength | 2 | 8")
  eq(gainRow(p,5),"Brawling | 3 → 4 | —")
  eq(gainRow(p,6),"Earlier raise details unavailable")
  assert(p.note.message:find("Skill • Level • Date",1,true))
  p.history.click()
  eq(p.note.message:find("Skill • Level • Date",1,true),nil)
  eq(p.note.tooltip:find("Skill • Level • Date",1,true),nil)
  eq(gainRow(p,4),"Strength | 2 | —")
  eq(gainRow(p,5),"Earlier raise details unavailable")
  eq(gainRow(p,6),"Ready notices | Session | Lifetime")
  v:delete()
end)

test("shopping report is passive at narrow sizes and requires a second click to forget",function()
  local v=chatView()
  local storage=require("character_storage")
  local s=storage.emptyShopping()
  local visit={time=100,room=2,shop="Town Market",area="Village",rows={{kind="buy",name="cap",gold=0,silver=2,quantity=1}}}
  local data={active=true,name="Alpha",enabled=true,session=storage.empty(),lifetime=storage.empty(),
    shopping={visits={visit},totals=s.totals,history=false,wanted={}}}
  local calls={}
  v:setOptionsActionCallback(function(action,command,value)
    if action=="character_insights" then return data end
    if action=="shopping" then
      calls[#calls+1]=command
      if command=="forget" then eq(value,visit) end
      return true
    end
  end)
  v:applyLayout(require("layout").compute(360,300))
  assert(v:showCharacterInsights("shopping"))
  local p=v.character_panel
  assert(p.cells[2][1].message:find("Town Market"))
  v:renderCharacterInsights(); v:renderCharacterInsights()
  eq(#calls,0); p.forget.click(); eq(#calls,0); p.forget.click(); eq(calls[1],"forget")
  p.bags.click(); eq(calls[2],"bags")
  p.weaves.click(); eq(calls[3],"weaves")
  p.summary.click(); eq(p.bags.visible,false)
  p.bags.click(); eq(#calls,3)
  p.shopping.click(); eq(p.bags.visible,true)
  p.close.click(); eq(p.receipt,nil)
  v:delete()
end)

test("Character summary shows session spending and separates reported readiness from zero uses",function()
  local v=chatView()
  local storage=require("character_storage")
  local totals=storage.emptyShopping().totals
  totals.buy={gold=0,silver=24,count=25,unknown=1}
  totals.sell={gold=1,silver=0,count=1,unknown=0}
  totals.renew={gold=0,silver=0,count=2,unknown=2}
  local data={active=true,name="Alpha",enabled=false,session=storage.empty(),lifetime=storage.empty(),
    shopping={totals=totals},skills_known=true,ready_now={{name="Sharps",id=2,level=4}},
    ready_alerts={"Sharp Weapons","First Aid"},skill_changes={{name="Biting",used=18,left=9},{name="Clawing",from=3,to=4}}}
  v:setOptionsActionCallback(function(action) eq(action,"character_insights"); return data end)
  v:applyLayout(require("layout").compute(360,300))
  assert(v:showCharacterInsights())
  local p=v.character_panel
  local function find(text)
    for _,row in ipairs(p.cells) do
      if row[1].insights_active and row[1].message:find(text,1,true) then
        return (row[2].message:gsub("<.->","")),(row[3].message:gsub("<.->",""))
      end
    end
  end
  local count,amount=find("Purchases");eq(count,"25");eq(amount,"24sp")
  local _,unknown=find("Renewals");eq(unknown,"Unknown")
  local zero,pending=find("Skills");eq(zero,"1");eq(pending,"1")
  p.ready.click();eq(find("Sharps"),"4");eq(find("First Aid"),"skill");eq(find("Sharp Weapons"),nil)
  p.gains.click();local used,left=find("Biting");eq(used,"18");eq(left,"9")
  local a,b=find("Clawing");eq(a,"3");eq(b,"4")
  data.skill_changes={};data.ready_alerts={};v:renderCharacterInsights()
  eq(find("Biting"),nil);p.ready.click();eq(find("First Aid"),nil)
  v:delete()
end)

test("Character Gains By skill keeps report order, ties, unknown sources and count-based confidence",function()
  local storage=require("character_storage")
  local v,p,data=gainsView(storage.empty(),storage.empty())
  eq(gainRow(p,1),"Skill gains | Session | Lifetime")
  p.bySkill.click()
  eq(gainRow(p,2),"No stat raises to show.")
  data.stat_progress={scope="Lifetime",groups={
    {stat="Wisdom",total=9,unknown=2,skills={
      {name="Channeling",count=3,confidence="Moderate",recommended=true},
      {name="Alchemy",count=3,confidence="Moderate",recommended=true},
      {name="First Aid",count=1,confidence="Limited",recommended=false}}},
    {stat="Intelligence",total=6,unknown=0,skills={
      {name="Spellcasting",count=6,confidence="Strong",recommended=true}}}}}
  v:renderCharacterInsights()
  eq(gainRow(p,1),"Lifetime · Skill | Raises | Confidence")
  eq(gainRow(p,2),"Wisdom · 9 raises · 2 tied")
  eq(gainRow(p,3),"Channeling (recommended) | 3 | Moderate")
  eq(gainRow(p,4),"Alchemy (recommended) | 3 | Moderate")
  eq(gainRow(p,5),"First Aid | 1 | Limited")
  eq(gainRow(p,6),"Unknown source | 2 | —")
  eq(gainRow(p,7),"Intelligence · 6 raises")
  eq(gainRow(p,8),"Spellcasting (recommended) | 6 | Strong")
  assert(p.note.message:find("including ties",1,true))
  assert(p.note.message:find("sample size only",1,true))
  assert(p.note.message:find("Limited 1–2 raises · Moderate 3–5 · Strong 6+",1,true))
  data.enabled=false
  data.stat_progress={scope="Session",groups={{stat="Strength",total=1,unknown=1}}}
  v:renderCharacterInsights()
  eq(gainRow(p,1),"Session · Skill | Raises | Confidence")
  eq(gainRow(p,3),"Unknown source | 1 | —")
  eq(p.cells[5][1].visible,false)
  p.gainTotals.click()
  eq(gainRow(p,1),"Skill gains | Session | Lifetime")
  v:delete()
end)

test("Character Gains imports only on explicit clicks and distinguishes fills, duplicates and skipped files",function()
  local storage=require("character_storage")
  local v,p,data=gainsView(storage.empty(),storage.empty())
  local calls={}
  data.stat_import={state="idle"}
  v:setOptionsActionCallback(function(action,command)
    if action=="character_insights" then return data end
    eq(action,"stat_import")
    calls[#calls+1]=command
    if command=="scan" then data.stat_import={state="scanning",scanned=3,files=7}
    elseif command=="cancel" then data.stat_import={state="idle"}
    elseif command=="apply" then data.stat_import.state="done"; data.stat_import.message=nil end
    return true
  end)
  p.importLogs.click(); v:renderCharacterInsights()
  eq(p.importScan.visible,true); eq(p.importApply.visible,false); eq(p.importCancel.visible,false)
  p.importApply.click(); p.importCancel.click(); eq(#calls,0)
  p.importScan.click()
  eq(gainRow(p,1),"Scanning logs · 3 / 7 files processed")
  eq(p.importScan.visible,false); eq(p.importCancel.visible,true)
  p.importScan.click(); p.importApply.click(); eq(#calls,1)
  p.importCancel.click(); p.importScan.click()
  local preview={state="preview",scanned=7,files=7,added=1,matched=2,skipped=4,
    message="Skipped 1 file <old&bad>",rows={
      {action="Add",stat="Wisdom",skill="First Aid",from=0,to=1,time=os.time{year=2026,month=12,day=24,hour=12,min=15}},
      {action="Fill",stat="Intelligence",skill="Channeling",to=3},
      {action="Fill",stat="Intelligence",skill="Alchemy",from=1}}}
  data.stat_import=preview
  v:renderCharacterInsights(); v:renderCharacterInsights()
  eq(gainRow(p,1),"Preview · 7 / 7 files processed")
  eq(gainRow(p,2),"Add 1 · Fill 2 · Already recorded 4")
  eq(gainRow(p,3),"Skipped 1 file &lt;old&amp;bad&gt;")
  assert(gainRow(p,4):find("raises already counted",1,true))
  eq(gainRow(p,6),"Add · Wisdom · First Aid | 0 → 1 | 12/24/26 12:15")
  eq(gainRow(p,7),"Fill · Intelligence · Channeling | Lv 3 | —")
  eq(gainRow(p,8),"Fill · Intelligence · Alchemy | From 1 | —")
  eq(p.importApply.visible,true); eq(p.importCancel.visible,true)
  p.bySkill.click(); p.importApply.click(); p.importCancel.click()
  p.importLogs.click(); eq(table.concat(calls,","),"scan,cancel,scan")
  p.importCancel.click(); p.importScan.click()
  data.stat_import=preview; v:renderCharacterInsights()
  p.importApply.click(); p.importApply.click()
  eq(table.concat(calls,","),"scan,cancel,scan,cancel,scan,apply")
  eq(gainRow(p,2),"Added 1 · Filled 2 · Already recorded 4")
  eq(p.cells[6][1].visible,false); eq(p.importApply.visible,false); eq(p.importScan.visible,true)
  v:delete()
end)

test("Character Gains gates imports on the current character, History and a nonempty preview",function()
  local storage=require("character_storage")
  local v,p,data=gainsView(storage.empty(),storage.empty())
  local calls={}
  v:setOptionsActionCallback(function(action,command)
    if action=="character_insights" then return data end
    eq(action,"stat_import")
    calls[#calls+1]=command
    return false,"Could not save <history>"
  end)
  p.importLogs.click()
  eq(gainRow(p,1),"Log import unavailable.")
  p.importScan.click()
  data.stat_import={state="idle"}; data.active=false
  v:renderCharacterInsights(); p.importScan.click()
  eq(p.importScan.visible,false)
  data.active=true; data.enabled=false
  v:renderCharacterInsights(); p.importScan.click()
  assert(gainRow(p,1):find("Turn History on",1,true))
  data.enabled=true; data.stat_import={state="preview",rows={}}
  v:renderCharacterInsights(); p.importApply.click()
  eq(p.importCancel.visible,true); eq(p.importApply.visible,false)
  data.stat_import.rows={{action="Add"}}
  v:renderCharacterInsights()
  data.name="Other"; p.importApply.click()
  data.enabled=false; p.importApply.click(); p.importCancel.click()
  eq(p.importApply.visible,false)
  data.enabled=true; v:renderCharacterInsights()
  data.active=false; p.importApply.click()
  data.active=true; v:renderCharacterInsights()
  data.stat_import={state="error",message="Scan failed <file>"}
  p.importApply.click(); eq(#calls,0)
  eq(gainRow(p,2),"Scan failed &lt;file&gt;")
  eq(p.importScan.visible,true); p.importScan.click()
  assert(p.note.message:find("Could not save &lt;history&gt;",1,true))
  p.summary.click(); eq(p.importLogs.visible,false)
  p.importLogs.click(); p.importScan.click(); p.gains.click()
  eq(gainRow(p,1),"Skill gains | Session | Lifetime")
  p.importLogs.click(); p.close.click(); p.importScan.click()
  eq(table.concat(calls,","),"scan")
  v:delete()
end)

test("Character Gains wraps evidence and scrolling preview rows at 320 by 240",function()
  local storage=require("character_storage")
  local v,p,data=gainsView(storage.empty(),storage.empty())
  local name="Identify Weapon Quality"
  local file=string.rep("é",25)..string.rep("A",48)..".txt"
  data.stat_progress={scope="Lifetime",groups={{stat="Intelligence",total=4,skills={
    {name=name,count=4,confidence="Moderate",recommended=true}}}}}
  data.stat_import={state="preview",scanned=20,files=20,added=20,
    message="Skipped file "..file,rows={}}
  for i=1,20 do
    data.stat_import.rows[i]={action="Add",stat="Intelligence",skill=i==1 and string.rep("A",30) or name,
      from=123456788,to=123456789,time=1700000000+i}
  end
  local function fits(item)
    local w,h=item:getSizeHint()
    assert(w<=item.width and h<=item.height,item.name.." clips "..item.message)
  end
  local function check()
    assert(p.list.height>=56)
    for _,key in ipairs({"gainTotals","bySkill","importLogs","importApply","importCancel","note"}) do
      local item=p[key]
      if item.visible then
        fits(item)
        assert(item.y+item.height<=p.list.y or item.y>=p.list.y+p.list.height)
      end
    end
    local bottom=0
    for _,row in ipairs(p.cells) do
      for _,cell in ipairs(row) do
        if cell.insights_active then
          eq(cell.parent,p.list); fits(cell)
          assert(cell.y>=bottom and cell.x+cell.width<=p.list.width-24)
        end
      end
      if row[1].insights_active then bottom=row[1].y+row[1].height end
    end
    return bottom
  end
  v:applyLayout(require("layout").compute(320,240))
  p.bySkill.click(); check()
  eq(gainRow(p,3),name.." (top) | 4 | Moderate")
  p.importLogs.click(); assert(check()>p.list.height)
  eq(p.list.kind,"scrollbox")
  eq(gainRow(p,3),"Skipped file "..file)
  eq(p.cells[3][1].message:find("\195<br>",1,true),nil)
  assert(gainRow(p,25):find(name,1,true))
  v:setOptionsActionCallback(function(action,command)
    if action=="character_insights" then return data end
    eq(action,"stat_import"); eq(command,"apply")
    return nil,"Could not save "..file
  end)
  p.importApply.click(); check()
  eq(gainRow(p,1),"Could not save "..file)
  p.importLogs.click()
  v:applyLayout(require("layout").compute(1200,800)); check()
  p.gainTotals.click(); eq(p.cells[25][1].visible,false)
  v:delete()
end)

test("Gains shows ties before scrolling and fits the sample key at 320x240 with wider glyphs",function()
  local v=chatView(7)
  local data={active=true,enabled=true,name="Example",stat_progress={scope="Lifetime",groups={
    {stat="Dexterity",total=6,unknown=2,skills={
      {name="Hiding",count=2,confidence="Limited",recommended=true},
      {name="Stealth",count=2,confidence="Limited",recommended=true}}}}}}
  v:setOptionsActionCallback(function() return data end)
  v:applyLayout(require("layout").compute(320,240))
  assert(v:showCharacterInsights("gains"))
  local p=v.character_panel
  p.bySkill.click()
  eq(gainRow(p,2),"Dexterity · 6 raises · 2 tied")
  assert(p.cells[2][1].y+p.cells[2][1].height<=p.list.height)
  assert(p.note.message:find("including ties",1,true))
  local function fits(item)
    local w,h=item:getSizeHint()
    assert(w<=item.width and h<=item.height,item.name.." clips "..item.message)
  end
  fits(p.note)
  for _,row in ipairs(p.cells) do
    for _,cell in ipairs(row) do if cell.insights_active then fits(cell) end end
  end
  v:delete()
end)

test("sidebar applies skill pins and leaves even a formerly pinned high-level Dodging last",function()
  local view=skillSettingsView()
  local state={skills={items={{name="Dodging",level=9,remain=0},{name="Biting",level=5,remain=40},{name="Hiding",level=1,remain=4}}}}
  view.last_state=state;view:renderSkills(state)
  local function before(a,b)
    local rows=skillRows(view)
    assert(rows:find(a,1,true)<rows:find(b,1,true))
  end
  before("Biting","Hiding");before("Hiding","Dodging")
  state.skill_pins={hiding=true,dodging=true};view:renderSkills(state)
  before("Hiding","Biting");before("Biting","Dodging")
  eq(state.skills.items[1].name,"Dodging")
end)

test("automatic history is scrollable, escaped and hidden when leaving refresh settings",function()
  local view=chatView()
  view:applyLayout(require("layout").compute(320,240))
  view.color_toggle.click();view.option_action_buttons.refresh_settings.click()
  local list={}
  for i=1,20 do
    list[i]={at=100+i,seconds=3,result="Timeout",kind="Auto",missing="TAC, INFO MAGICK",retrying=true,retried=""}
  end
  view:updateClock({refresh_history=list})
  view.refresh_buttons.activity.click()
  local label=view.refresh_buttons.history
  local text=label.message:gsub("<br>"," ")
  assert(text:find("retry queued") and text:find("TAC"),text:sub(1,280))
  eq(label.y+label.height,view.refresh_panel.lists.activity.content_height)
  view.refresh_buttons.back.click();eq(label.visible,false)
end)

test("Account Info keeps identity and training in two fixed lines with independent colors",function()
  local v=chatView()
  local r={key="ash",name="Ash Rivers",details="Monitanian · Fighter",skill="First Aid",targetLevel=13,
    totalSeconds=14400,minutes=204,seconds=12240,localTime="Sat Jan 02 2027 17:09:16 EST"}
  local rows={r}
  v:setOptionsActionCallback(function(action)
    if action=="account_info" then return rows,false end
    return {parts={}}, {}, false
  end)
  v:applyLayout(require("layout").compute(1280,800))
  v.color_toggle.click();v.option_action_buttons.account_info.click()
  local b=v.account_buttons
  local function raw(w)
    assert(w.message:find("white-space:nowrap",1,true))
    return (w.message:gsub("<br>","\n"):gsub("<[^>]+>",""):gsub("&gt;",">"))
  end
  local function check(c)
    eq(raw(c.left),"Ash Rivers\nMonitanian - Fighter")
    eq(raw(c.right),"Training - First Aid - Level 12 > 13 - 4 hours\n3h 24m left - Sat Jan 2 2027 17:09:16 EST")
    local race=c.left.message:match("color:(#%x+)'%>Monitanian")
    local class=c.left.message:match("color:(#%x+)'%>Fighter")
    assert(race and class and race~=class)
    local left=c.right.message:match("color:(#%x+)'%>3h 24m left")
    local date=c.right.message:match("color:(#%x+)'%>Sat Jan")
    assert(left and date and left~=date)
    assert(c.left.y+c.left.height<=c.right.y or c.left.x+c.left.width<=c.right.x)
  end
  local c=b.cells[2]
  check(c);eq(c.left.y,c.right.y);eq(c.left.height,c.right.height)
  v:applyLayout(require("layout").compute(640,480));check(c)
  v:applyLayout(require("layout").compute(320,240));check(c)
  assert(c.right.y>=c.left.y+c.left.height)
  c.right.click();check(b.cells[1])
  b.back.click();b.Timers.click();check(b.cells[2])
  r.name="Ash <b> & River";r.details=nil;r.skill="Biting";r.targetLevel=nil;r.totalSeconds=nil
  v:updateAccountInfo(true)
  assert(c.left.message:find("Ash &lt;b&gt; &amp; River",1,true))
  assert(raw(c.left):find("Unknown race",1,true))
  assert(not raw(c.right):find("Level") and not raw(c.right):find("hours"))
  b.close.click()
end)

test("Account Info gives long items spare column space and handles missing measurements",function()
  for _,missing in ipairs({false,true}) do
    local v=chatView(7,nil,missing)
    local name="A pair of gilded crimson leather boots of wandering"
    v:setOptionsActionCallback(function(action)
      if action=="account_info" then return {{key="ash",name="Ash"}},false end
      return {parts={gear={at=os.time(),rows={{name,"Feet · 4 lb"}}}}},{},false
    end)
    v:applyLayout(require("layout").compute(640,480));v.color_toggle.click();v.option_action_buttons.account_info.click()
    local b=v.account_buttons;b.cells[2].left.click();b.Inventory.click()
    local found=false
    for _,c in ipairs(b.cells) do
      if c.left.visible and c.left.message:find(name,1,true) then
        found=true
        assert(c.left.message:find("white-space:nowrap",1,true) and not c.left.message:find("<br>",1,true))
        assert(c.right.x>=c.left.width and c.right.x+c.right.width<=b.list.width)
        if not missing then assert(c.left.width>=#name*7) end
      end
    end
    assert(found);b.close.click()
  end
end)

test("account popup keeps timers, changes character on the same tab and lays out in a narrow profile",function()
  local view=chatView()
  local rows={}
  local ash={parts={skills={at=os.time(),rows={{"Shield Use","Lv 4  ·  0 left"}}}}}
  local bee={parts={}}
  view:setOptionsActionCallback(function(action,key)
    if action=="account_info" then return rows,false end
    eq(action,"account_sheet")
    return key=="ash" and ash or bee,{},false,nil,key=="ash" and
      {seconds=3720,skill_gains=2,attribute_gains=1,kills=16,deaths=0,unique_rooms=44} or nil
  end)
  view:applyLayout(require("layout").compute(800,600))
  view.color_toggle.click();view.option_action_buttons.account_info.click()
  local b=view.account_buttons
  local function text()
    local body=""
    for _,c in ipairs(b.cells) do
      for _,v in ipairs({c.left,c.right}) do if v.visible then body=body.." "..v.message end end
    end
    return body
  end
  assert(text():find("Select a character"));eq(view.color_menu_visible,false);assert(view:overlayOpen())
  rows={{key="ash",name="Ash",skill="First Aid",targetLevel=9,totalSeconds=7200,minutes=62,localTime="Mon Dec 28 2026 00:27:10 GMT"}}
  view:updateClock({})
  assert(text():find("Ash") and text():find("First Aid") and text():find("1h 02m left"))
  assert(text():find("00:27:10"))
  local function checkLesson()
    local body=text():gsub("<.->"," "):gsub("%s+"," ")
    assert(body:find("Level 8 &gt; 9",1,true) and body:find("2 hours",1,true),body)
  end
  checkLesson()
  b.cells[2].left.click();checkLesson();b.back.click()
  view:applyLayout(require("layout").compute(240,180))
  assert(b.box.width<=240 and b.list.y+b.list.height<=b.box.height)
  rows={{key="ash",name="Ash",skill="First Aid",minutes=0,localTime="Mon Dec 28 2026 00:27:10 GMT"}}
  view:updateClock({})
  assert(text():find("READY TO PLAY"))
  assert(b.title.message:find("1 READY") and b.cells[2].left.style:find("#8affb1",1,true))
  view:applyLayout(require("layout").compute(800,600))
  assert(b.cells[2].right.style:find("#8affb1",1,true))
  b.cells[2].left.click()
  assert(text():find("READY TO PLAY") and b.title.message:find("READY"))
  b.back.click()
  rows={{key="ash",name="Ash",kind="timeout",minutes=87,localTime="Thu Dec 31 2026 16:16:40 EST"}}
  view:updateClock({})
  assert(text():find("Out until") and text():find("16:16:40 EST"))
  assert(not text():find("First Aid") and not text():find("READY"))
  assert(not b.title.message:find("READY") and not b.cells[2].right.style:find("#8affb1",1,true))
  rows={{key="ash",name="Ash",kind="death",minutes=3,localTime="Mon Dec 28 2026 00:27:10 GMT"}}
  view:updateClock({})
  assert(text():find("Death timeout") and not text():find("First Aid"))
  b.Ready.click();assert(text():find("No matching timers"))
  b.Timers.click();assert(text():find("Death timeout"))
  view:applyLayout(require("layout").compute(800,600))
  rows={{key="ash",name="Ash Rose",details="Human · Cleric",active=true},{key="bee",name="Bee"}}
  b.All.click()
  assert(text():find("In game") and text():find("No recorded timer") and text():find("Human"))
  assert(not text():find("Death timeout"))
  b.cells[2].left.click();eq(view.account_page.key,"ash")
  assert(text():find("1h 02m") and text():find("16 / 0"))
  b.Skills.click();assert(text():find("Shield Use"));b.next.click();eq(view.account_page.key,"bee")
  assert(text():find("Waiting for SKILLS") and not text():find("Shield Use"))
  b.prev.click();assert(text():find("Shield Use"))
  b.Magic.click();assert(text():find("INFO RUNESPELLS"))
  b.Inventory.click();assert(text():find("Waiting for INVENTORY"))
  b.Repairs.click();assert(text():find("No outstanding repairs"))
  local function branch(room,label,item,coins)
    ash.parts["box"..room]={at=os.time(),rows={{label,"1 item"},{item,""}}}
    ash.parts["balance"..room]={at=os.time(),rows={{label,coins.." silver"}}}
  end
  branch("1453","Bank  #1453","Spur shield",10)
  branch("2807","Treehaven Bank  #2807","Silver ring",22)
  branch("5649","Bank, Rathan  #5649","Amber stone",23)
  branch("141","Bank  #141","Blue stone",71)
  b.Banks.click();assert(text():find("LOOK IN BOX") and text():find("Spur") and text():find("#141"))
  local function bank(id)
    for _,c in ipairs(b.cells) do if c.key==id then c.left.click();return end end
    error("missing bank")
  end
  bank("5649");assert(text():find("Amber stone") and not text():find("Spur") and not text():find("Silver ring"))
  b.back.click();bank("1453");assert(text():find("Spur shield") and text():find("Possible shared box") and not text():find("Amber stone"))
  b.back.click();bank("2807");assert(text():find("Silver ring") and not text():find("Spur shield"))
  b.next.click();assert(text():find("No readings yet") and not text():find("Silver ring"))
  b.prev.click();eq(view.account_page.bank,nil)
  b.back.click();eq(view.account_page.key,nil)
  b.back.click();eq(view.account_page,nil);eq(b.box.visible,false)
  eq(view.option_action_buttons.account_info.visible,true)
  view.option_action_buttons.account_info.click();b.close.click()
  eq(view.color_menu_visible,false);eq(view.account_page,nil)
  b.cells[2].left.click();eq(view.account_page,nil)
end)

test("practice panel reuses pins, pages, filters stale rows, moves, resizes and closes",function()
  local v=chatView()
  local d={rows={},seconds=61}
  local data={active=true,enabled=true,name="Hero",session=require("character_storage").empty(),ready_now={},training=d}
  v:setOptionsActionCallback(function(a)
    if a=="character_insights" then return data end
    eq(a,"practice_panel")
    return d
  end)
  v:applyLayout(require("layout").compute(1100,760))
  assert(v:showCharacterInsights("skills"))
  v.character_panel.practicePanel.click()
  local q=v.practice_panel
  assert(v.practice_visible and not v.character_insights_visible)
  assert(q.body.message:find("Waiting") and q.title.message:find("01m 01s"))
  d.rows={{name="Other",level=1,remain=0},
    {name="First Aid",level=2,remain=15,pinned=true,rate=60,minutes=15},
    {name="Clawing",level=2,remain=0,pinned=true,stale=true},
    {name="Biting",level=3,remain=0,pinned=true},
    {name="Throwing",level=1,remain=2,pinned=true},
    {name="Disarming",level=1,remain=3,pinned=true}}
  v:updateClock({})
  assert(q.body.message:find("First Aid") and q.body.message:find("~15m") and not q.body.message:find("Other"))
  q.next.click();eq(q.pageNumber,2);assert(q.body.message:find("Disarming"))
  q.filter.click();eq(q.pageNumber,1)
  assert(q.body.message:find("Biting") and not q.body.message:find("Clawing") and not q.body.message:find("First Aid"))
  q.title.click({x=1,y=2,globalX=20,globalY=100})
  q.title.mouseMove({x=10,y=20,globalX=-5000,globalY=6000,buttons={"LeftButton"}})
  q.title.release();eq(q.x,0);eq(q.y,q.maxY)
  q.filter.click()
  v:applyLayout(require("layout").compute(320,240))
  assert(q.x+q.width<=320 and q.y+q.height<=240 and q.pages>=2)
  v:setColorMenuVisible(true);v:updateClock({});eq(q.box.visible,false)
  v:setColorMenuVisible(false);v:updateClock({});eq(q.box.visible,true)
  q.edit.click();assert(not v.practice_visible and v.character_insights_visible and v.character_panel.subview=="training")
  v.character_panel.practicePanel.click();q.close.click();eq(v.practice_visible,false)
end)

test("Practice stays above rebuilt chat tabs and closes through redraws without resetting pins",function()
  local v=chatView()
  local d={rows={{name="First Aid",level=3,remain=5,pinned=true}},seconds=85}
  v:setOptionsActionCallback(function(a) eq(a,"practice_panel"); return d end)
  v:applyLayout(require("layout").compute(750,498))
  v.practice_visible=true; v:renderPracticePanel()
  local q=v.practice_panel
  local top
  for _,item in ipairs(q.controls) do
    function item:raise() top=self end
  end
  v:renderChatTabs({"ROOM","MENTAL","COMBAT"},"ROOM")
  eq(top,q.close); assert(q.close.width>=32 and q.title.width<q.close.x)
  top=nil; v:applyChatVisibility(); eq(top,q.close)
  top=nil; v:setColorMenuVisible(true)
  v:renderChatTabs({"ROOM","MENTAL"},"ROOM"); eq(top,nil)
  v:updateClock({}); assert(not q.painted)
  v:setColorMenuVisible(false); v:updateClock({}); eq(top,q.close)
  q.title.click({x=1,y=1,button="LeftButton"}); assert(q.drag)
  q.close.release(); eq(q.drag,nil); eq(q.painted,nil); eq(v.practice_visible,false)
  top=nil; v:renderChatTabs({"ROOM"},"ROOM"); v:updateClock({})
  v:applyLayout(require("layout").compute(1280,720))
  eq(top,nil);eq(q.box.visible,false)
  v.practice_visible=true;v:renderPracticePanel();eq(q.box.visible,true)
  assert(q.body.message:find("First Aid") and d.rows[1].pinned and d.seconds==85)
  q.close.click();q.close.release();v:updateClock({});eq(q.box.visible,false)
end)

test("account tools keep query entry local, preserve selected character and handle small viewports",function()
  local v=chatView()
  local files={}
  local store={}
  function store:readData(file) return files[file] or false end
  function store:writeData(file,prev,bytes) if prev~=self:readData(file) then return end;files[file]=bytes;return true end
  function store:loadShopping() return {visits={}} end
  local sheets=require("character_sheet").new(store)
  sheets:start("Ash")
  sheets:room({name="Bank",num=1453})
  sheets:capture("inventory",{items={{name="Brass shield",section="equipped",weight=4}},total_weight=4})
  sheets:finish(true)
  sheets:start("Bee")
  sheets:capture("inventory",{items={{name="Wooden shield",weight=3}},total_weight=3})
  local roster={{key="ash",name="Ash"},{key="bee",name="Bee",active=true}}
  local h={sheets=sheets,insights={enabled=true,store=store,history={load=function() return {entries={}} end}},
    training_returns={now=function() return os.time() end},repairs={orders={}}}
  local tools=require("account_tools").new(h)
  v:setOptionsActionCallback(function(action,key)
    if action=="account_info" then return roster,false,true,tools end
    eq(action,"account_sheet")
    return sheets:read(key),{},false
  end)
  v:applyLayout(require("layout").compute(800,600))
  v.color_toggle.click();v.option_action_buttons.account_info.click()
  local b,q=v.account_buttons,v.account_page
  b.Find.click();assert(b.input.visible)
  b.input.action("brass")
  eq(q.query,"brass");eq(b.cells[3].key.jump,"ash")
  b.cells[3].left.click();eq(q.tab,"Inventory");eq(q.key,"ash")
  b.titleIndex.click();eq(q.tab,"Goals")
  b.input:print("silver 1000");b.submit.click();eq(tools:plan("ash").silver,1000)
  b.next.click();eq(q.key,"bee");eq(tools:plan("bee").silver,nil)
  b.Gear.click();b.input.action("shield");eq(q.gearQuery,"shield")
  b.prev.click();eq(q.gearQuery,nil)
  for _,size in ipairs({{240,180},{320,240},{800,600},{1440,900}}) do
    v:applyLayout(require("layout").compute(size[1],size[2]))
    for _,tab in ipairs({"Gear","Goals","Shops","Hunts"}) do
      b[tab].click()
      assert(b.list.height>0 and b.list.y+b.list.height<=b.box.height)
      assert(b[tab].x+b[tab].width<=b.box.width)
    end
  end
  b.back.click();eq(q.key,nil);eq(q.filter,"Find")
  b.clear.click();eq(q.query,"")
  b.Timers.click();b.cells[1].left.click();eq(tools.mode,"visual")
  b.Wealth.click();b.Compare.click();b.cells[1].left.click();assert(q.first~=q.second)
  b.close.click();assert(not v.account_page);b.input.action("silver 400");eq(tools:plan("ash").silver,1000)
end)

test("list editor moves across pages, sorts three keys, shares pins and respects small screens",function()
  local view=chatView()
  local Order=require("list_order")
  local Pins=require("list_pins")
  local Skills=require("skill_sort")
  local items={}
  for i=1,12 do items[i]={name=Skills.nameById(i),level=14-i,remain=i} end
  local owner="tester"
  local book=Order.defaults()
  local prefs={main_skill_sort=Skills.normalize(),sidebar_skill_sort=Skills.normalize()}
  local chosen={}
  local h={settings={display=prefs},character_entry_started=true,insight_identity=owner,
    insights={run={key=owner},smart={pins=function() return chosen end,
      pin=function(_,character,key) eq(character,owner);chosen[key]=not chosen[key] or nil;return true end}},
    collector={snapshot={skills={items=items},runes={items={{name="War",remaining=51},{name="Force",remaining=73}}}}},
    spells={items={{name="Portal",alias="port",number=1,casts=1}}}}
  function h:skillSettings() return {main_skill_sort=prefs.main_skill_sort,sidebar_skill_sort=prefs.sidebar_skill_sort} end
  function h:setSkillSettings(new) prefs=new;h.settings.display=prefs;return new end
  local pins=Pins.new(h,{load=function() return {runes={},spells={}} end},{
    load=function() return book end,
    save=function(_,key,kind,data) eq(key,owner);book[kind]=data;return book end})
  view:setOptionsActionCallback(function(action,key,arg)
    if action=="list_pins" then return pins:report(key) end
    if action=="toggle_pin" then return pins:toggle(key,arg) end
    if action=="list_order" then return pins:change(key,arg) end
    error(action)
  end)
  view:applyLayout(require("layout").compute(1024,800))
  view.color_toggle.click();view.option_action_buttons.list_pins.click()
  local b=view.pin_buttons
  eq(view.pin_page.rows[1].name,"Brawling")
  assert(b.auto1.click());eq(book.skills.slots.brawling,1)
  assert(b.auto1.click());eq(book.skills.slots.brawling,nil)
  b.row1.click();b.next.click();assert(b.row2.click())
  eq(view.pin_page.number,2);eq(view.pin_page.rows[10].name,"Brawling")
  assert(b.up2.click());eq(book.skills.slots.brawling,9)
  assert(b.up1.click());eq(view.pin_page.number,1)
  assert(b[8].click());eq(chosen.Brawling,true)
  assert(b[2].click());eq(chosen["Sharp Weapons"],true)
  assert(b.down1.click());eq(view.pin_page.rows[1].name,"Sharp Weapons")
  eq(book.skills.top.brawling,2)
  b.edit.click();b.tertiary.click();assert(b.choose_name.click());assert(b.tertiary_direction.click())
  eq(prefs.sidebar_skill_sort.tertiary,"name");eq(prefs.sidebar_skill_sort.tertiary_direction,"desc")
  eq(prefs.main_skill_sort.tertiary,"none")
  assert(b.copy.click());eq(prefs.main_skill_sort.tertiary,"name")
  b.main.click();eq(view.pin_page.target,"main");assert(b.direction.click())
  eq(prefs.main_skill_sort.direction,"asc");eq(prefs.sidebar_skill_sort.direction,"desc")
  b.runes.click();b.edit.click();b.primary.click();assert(b.choose_remaining.click())
  assert(b.direction.click());eq(view.pin_page.rows[1].name,"Force")
  b.freeze.click();assert(b.confirm.click());eq(book.runes.slots.force,1)
  b.reset.click();assert(b.confirm.click());eq(next(book.runes.slots),nil)
  b.spells.click();b.edit.click();b.primary.click();assert(b.choose_casts.click())
  eq(book.spells.sort.primary,"casts")
  b.skills.click();b.edit.click();b.primary.click()
  for _,size in ipairs({{1600,900},{800,600},{320,240},{220,120}}) do
    view:applyLayout(require("layout").compute(size[1],size[2]))
    local visible={}
    for key,widget in pairs(b) do
      if widget.visible and widget.parent==view.preferences.body then
        assert(widget.x>=0 and widget.x+widget.width<=view.preferences.body.width,key)
        assert(widget.y>=0 and widget.y+widget.height<=view.preferences.body.content_height,key)
        for _,other in ipairs(visible) do
          assert(other.x+other.width<=widget.x or widget.x+widget.width<=other.x or
            other.y+other.height<=widget.y or widget.y+widget.height<=other.y,key)
        end
        visible[#visible+1]=widget
      end
    end
  end
  local stale=b.up2.click;b.close.click();eq(stale(),nil);eq(view.pin_page,nil)
  eq(items[1].name,"Brawling")
end)

test("the original skill settings can set a third sort key for each display independently",function()
  local view=skillSettingsView()
  local saved=skillSettingsFixture()
  view:setOptionsActionCallback(function(action,value)
    if action=="skill_settings" then return saved end
    if action=="skill_settings_save" then saved=value;return saved end
  end)
  view:applyLayout(require("layout").compute(800,600))
  view:showSkillSettings()
  assert(view.skill_settings_tertiary_buttons.name.click())
  assert(view.skill_settings_tertiary_direction_buttons.desc.click())
  view.skill_settings_tabs.main.click()
  assert(view.skill_settings_tertiary_buttons.number.click())
  assert(view.skill_settings_save.click())
  eq(saved.sidebar_skill_sort.tertiary,"name");eq(saved.sidebar_skill_sort.tertiary_direction,"desc")
  eq(saved.main_skill_sort.tertiary,"number");eq(saved.main_skill_sort.tertiary_direction,"asc")
end)

test("Map Settings separates map controls and cleanup, keeps native zoom conditional and preserves draft inputs",function()
  local v=chatView()
  v:applyLayout(require("layout").compute(1280,720))
  local config={enabled=true,zoom_step=3,zoom_min=4,zoom_max=63,transition_submaps={}}
  assert(v:showMapSettings(config))
  eq(v.map_settings_clear_all.visible,false)
  eq(v.map_settings_fields.zoom_step.input.visible,false)
  v.map_settings_fields.minimum_height.input.text="156"
  v.map_ui.tabs.Tools.click()
  assert(v.map_settings_clear_all.visible and v.map_settings_toggles.portal.visible)
  v.map_settings_toggles.portal.click()
  v.map_ui.tabs.Map.click()
  eq(v.map_settings_fields.minimum_height.input.text,"156")
  eq(v:mapSettingsValues().zoom_step,"3")
  eq(v:mapSettingsValues().transition_submaps.portal,true)
  v:hideMapSettings()
  config.native_zoom=true
  v:showMapSettings(config)
  eq(v.map_settings_fields.zoom_step.input.visible,true)
  v.map_ui.close.click()
  eq(v.map_settings_visible,false)
end)

test("Find shore previews a separate one-time action and shows only measured pace",function()
  local v=chatView()
  v:applyLayout(require("layout").compute(800,600))
  local offer,confirmed=nil,0
  v:setOptionsActionCallback(function(action) eq(action,"map_settings");return {enabled=true} end)
  v:setMapSettingsActionCallback(function(action,key,n,from)
    if action=="travelSummary" then
      return {key="trip",mode="dry",steps=4,swims=2,dangerCount=0,current=1089,
        recent={},auto=true,shore=offer,pace={walkCount=0,swimCount=2,swim=3500}}
    end
    eq(action,"travel");eq(n,"trip")
    if key=="shore" then offer=1047;return "Shore #1047" end
    eq(key,"escape");eq(from.shore,1047)
    confirmed=confirmed+1;offer=nil;return "Heading to shore"
  end)
  assert(v:selectOptionsAction("map_settings"))
  local ui=v.map_ui
  ui.tabs.Travel.click()
  local buttons=ui.travelButtons
  assert(buttons.shore.visible and not buttons.escape)
  assert(buttons._stats.message:find("Swim 3.5s",1,true) and not buttons._stats.message:find("Walk "))
  buttons.shore.click();eq(confirmed,0)
  assert(buttons.escape.visible and buttons.escape.message:find("#1047"))
  buttons.escape.click();eq(confirmed,1)
  eq(buttons.escape.visible,false);eq(ui.travel.mode,"dry")
end)

test("Map Insights ranks visits, resolves only visible rows, and pins and locates by room across sizes",function()
  local v=chatView()
  v:applyLayout(require("layout").compute(320,260))
  local lookups,pinned,chosen=0
  v:setOptionsActionCallback(function(action) eq(action,"map_settings");return {enabled=true} end)
  v:setMapSettingsActionCallback(function(action,key,n,from)
    if action=="summary" then
      local list={}
      for i=1,120 do list[i]={id=i,count=121-i,pin=pinned==i} end
      return {key="home",rows=list,visits=7260,unique=120,current=1,count=pinned and 1 or 0,areas={[42]="Spur"}}
    end
    eq(key,"home")
    if action=="place" then
      lookups=lookups+1;eq(from,1);return {name="Bank <north>",steps=n-1,area=42}
    elseif action=="pin" then pinned=n;return "Pinned" elseif action=="locate" then chosen=n;return true end
  end)
  assert(v:selectOptionsAction("map_insights"))
  local ui=v.map_ui
  eq(ui.tab,"Insights");eq(lookups,ui.capacity);assert(lookups<120)
  assert(ui.rows[1].room.message:find("Bank &lt;north&gt;  ·  Spur",1,true))
  assert(ui.rows[1].steps.message:find("Here",1,true))
  ui.scroll:scroll(100)
  ui.rows[1].star.click();eq(pinned,101);eq(chosen,nil)
  ui.favorites.click();eq(ui.rows[1].item.id,101)
  v:applyLayout(require("layout").compute(1600,960));eq(ui.rows[1].item.id,101)
  ui.rows[1].room.click();eq(chosen,101);eq(v.map_settings_visible,false)
  eq(ui.rows[1].room.visible,false)
end)

test("live reports repaint data and reuse geometry until lists, gauges or layout change",function()
  for _,size in ipairs({{1920,1080},{1060,730},{720,600}}) do
    local view=chatView(nil,nil,nil,true,nil,{combine_skills_runes=true},true)
    local data={Char={Status={name="Tester"},Vitals={hp=90,hp_max=100,gold=1}},
      Room={Info={num=1,name="Start",exits={"north"}}}}
    local function state() return require("state").normalize(data) end
    local function resize(w,h)
      view:applyLayout(require("layout").compute(w,h,view.settings.chat,nil,state().vitals,view.settings.display))
    end
    resize(size[1],size[2])
    view:update(state(),true)
    local n,layout=0,view.applyLayout
    function view:applyLayout(...) n=n+1;return layout(self,...) end
    data.Room.Info.name="New room"
    data.Room.Info.exits={"south"}
    data.Char.Vitals.hp=80;data.Char.Vitals.gold=2
    view:update(state(),true)
    eq(n,0);eq(view.hp.value[1],80);assert(view.room.message:find("New room"))
    assert(view.compact.message:find("south"))
    local s=state()
    s.inventory.items={{name=string.rep("long ",22),weight=8,section=view.inventory_active}}
    view:update(s,true);eq(n,1)
    view:update(s,true);eq(n,1)
    s.vitals.psi.visible=true
    view:update(s,true);eq(n,2)
    s.skills.items={{name="First Aid",level=2,remain=30}}
    view:update(s,true);eq(n,3)
    resize(1180,820)
    view:update(s,true);eq(n,5)
    view:update(s,true);eq(n,5)
  end
end)

test("health-only redraw skips full layout and escalates money or new gauges",function()
  local view=chatView(nil,nil,nil,true,nil,{combine_skills_runes=true},true)
  local data={Char={Status={name="Tester",class="Fighter"},Vitals={hp=190,hp_max=200,fatigue=40,fatigue_max=80}}}
  local state=require("state").normalize(data)
  view:applyLayout(require("layout").compute(1280,900,view.settings.chat,nil,state.vitals,view.settings.display))
  view:update(state)
  view.applyLayout=function() error("unexpected layout") end
  data.Char.Vitals.hp=189
  assert(view:updateVitals(require("state").normalize(data)))
  eq(view.hp.value[1],189)
  view.layout.mode="compact"
  local sitting=require("state").normalize(data)
  sitting.vitals.sitting=true;sitting.vitals.standing=false
  assert(view:updateVitals(sitting));assert(view.hp.value[3]:find("Sitting"))
  data.Char.Vitals.gold=42
  eq(view:updateVitals(require("state").normalize(data)),false)
  data.Char.Vitals.gold=nil;data.Char.Vitals.psi_max=50
  eq(view:updateVitals(require("state").normalize(data)),false)
end)

test("under load hidden lists paint the newest state when reopened",function()
  local view=chatView(nil,nil,nil,true,nil,{combine_skills_runes=true},true)
  local state=require("state").normalize({})
  view:applyLayout(require("layout").compute(1280,900,view.settings.chat,nil,state.vitals,view.settings.display))
  view:setSkillsRunesTab("skills")
  view:update(state)
  view.reduced_load=true
  local shown
  view.renderRunes=function(_,s) shown=s.runes.items[1].name end
  for _,name in ipairs({"Earth","Flame"}) do
    state.runes.items={{name=name,remaining=20}}
    view:update(state,true)
    eq(shown,nil)
  end
  view:setSkillsRunesTab("runes");eq(shown,"Flame")
end)

test("new options windows keep their navigation visible and reuse one frame",function()
  local v=chatView()
  local p=v.preferences
  local clicks=0
  v:setOptionsActionCallback(function(action,key)
    clicks=clicks+1
    if action=="auto_refresh" and key=="avoid_falls" then return {avoid_falls=true} end
    return nil,"Could not save <setting>"
  end)
  v:applyLayout(require("layout").compute(1200,800));v.color_toggle.click()
  for _,name in ipairs({"list_display","update_settings","travel_settings","display_settings"}) do
    assert(v.option_action_buttons[name].click())
    assert(v:overlayOpen());eq(v.preference_page,name);assert(not v.color_menu.visible)
    for _,size in ipairs({{1600,900},{1024,600},{420,310},{320,240},{220,120}}) do
      v:applyLayout(require("layout").compute(size[1],size[2]))
      eq(v.preferences,p);eq(p.back.visible,true);eq(p.close.visible,true)
      eq(p.box.x,math.floor((size[1]-p.box.width)/2));eq(p.box.y,math.floor((size[2]-p.box.height)/2))
      assert(p.body.y>=p.close.y+p.close.height and p.body.y+p.body.height<=p.box.height)
      for key,id in pairs(p.keys) do
        local b=v.option_action_buttons[key]
        eq(b.visible,id==name)
        if b.visible then assert(b.x+b.width<=p.body.width and b.y+b.height<=p.body.content_height) end
      end
    end
    p.back.click();assert(v.color_menu_visible);eq(v.preference_page,nil)
    assert(not p.box.visible and not p.shade.visible)
  end
  eq(clicks,0)
  v:applyLayout(require("layout").compute(800,600))
  v.option_action_buttons.travel_settings.click()
  v.option_action_buttons.avoid_falls.click()
  assert(v.settings.display.avoid_falls);eq(v.preference_page,"travel_settings")
  v.option_action_buttons.movement_buttons.click()
  assert(p.status.message:find("&lt;setting&gt;",1,true))
  p.close.click(); v.option_action_buttons.movement_buttons.click();eq(clicks,2)
  eq(p.shade.visible,false);assert(not v:overlayOpen())
end)
test("new editor close buttons dismiss the right window without saving",function()
  local v=chatView();v:applyLayout(require("layout").compute(420,320))
  v:showChatSettings();assert(v.chat_settings_x.visible);v.chat_settings_x.click();assert(not v.chat_settings_visible)
  v:showKeybindingSettings({enabled=false,commands={}});assert(v.keybindings_x.visible)
  v.keybindings_x.click();assert(not v.keybindings_visible)
  v:showRollerSettings({min_stats={}});assert(v.roller_x.visible)
  v.roller_x.click();assert(not v.roller_settings_visible);assert(not v.roller_x.visible)
end)

test("chat main-window buttons are independent, preserve unsaved state on failure and explain hidden chat",function()
  local v=chatView()
  local fail=false
  v:setOptionsActionCallback(function(action,key,wanted)
    eq(action,"chat_main_filter");eq(key,"WORLD")
    if fail then return nil,"disk full" end
    return wanted
  end)
  v:setChatAllSources({WORLD=false})
  v:applyLayout(require("layout").compute(960,600));v:showChatSettings()
  assert(v.chat_settings_main_caption.message:find("HIDE FROM MAIN WINDOW",1,true))
  for _,k in ipairs(require("chat_channels").mainOrder) do
    assert(v.chat_main_buttons[k].message:find("OFF",1,true));eq(v.chat_main_buttons[k].visible,true)
  end
  local w=v.chat_main_buttons.WORLD
  eq(w.click(),true);eq(v.chat_all_sources.WORLD,false);assert(w.message:find("ON",1,true))
  fail=true;eq(w.click(),nil);assert(w.message:find("ON",1,true));assert(v.chat_settings_main_help.message:find("disk full",1,true))
  fail=false;eq(w.click(),false);assert(w.message:find("OFF",1,true))
  v:setChatVisible(false); assert(v.chat_settings_main_help.message:find("paused",1,true))
  v:hideChatSettings();eq(w.visible,false)
end)
