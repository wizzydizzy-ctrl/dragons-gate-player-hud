local Reports = require("refresh_reports")
local elements = "You have the following elemental runes available to you..."
local modifiers = "You may use the following modifier runes upon them..."
local shapes = "You may use them with the following shapes..."
local footer = "See INFO RUNESPELLS for memorized corridors."
local current = "Standing in this rank is:"
local ready = "You may act at any time!"

local function check(reader, line, expected)
  local key, done = reader:line(line)
  assert(key == expected, string.format("%q: expected %s, got %s", tostring(line), tostring(expected), tostring(key)))
  eq(done, expected == "info magick" and line == footer)
end

local function feed(reader, key, lines)
  for _,line in ipairs(lines) do check(reader, line, key) end
end

-- Synthetic data only. Each section can be the first one received.
local sections = {
  {"skill", {"Skill    Remain Level", " Climbing   12  2", "*First Aid 0 7", ""}},
  {"tac", {"Standing in front of you at 1 UD, are:", "A guard, A guard", current, "Lira"}},
  {"stat", {"Body Armor: 7%.", "", "OR: 12 DR: 85 Move Rate: 5/7 UDs Dam Bonus: Fair/Low Stance: Normal",
    "You are towards the front of the area at 1 UD from center!", "You are still protected by the 40 hour novice protection.",
    "  ::: Equipment Readied :::", "", "  An oak staff.", "  Some wool boots."}},
  {"inventory", {"Items equipped:", "  An oak staff [3.0 lbs] (left hand)", "  Some wool boots [1.0 lb] (feet (boots))",
    "Items carried:", "", "  A red apple [0.5 lbs]", "You have 1 silver piece and 1 gold piece.",
    "You are carrying a total net worth of 101 silver.", "Your inventory totals 4.5 lbs."}},
  {"delay", {"You have 9 second(s) remaining!", ""}},
  {"info", {[[You are Lira Vale, a light boned and wiry-tough bodied 32 year old Orderly Female young Leuian. You are 5'9" and weigh 134 lbs. You are hungry. You]],
    "are thirsty.", "", "HP: 81 of 93 Ftg: 33 of 47 Carry: 4.5 of 205.0 lbs.",
    " Str Int Wis Dex Agi Con Cha Wil Pre Per Luk", "Low Good Good Aver Great Super Excel Fair Good Low Fair",
    "Use: INFO <subject> for more info.", "(Valid subjects: RELIGION, MAGICK, RUNESPELLS, PSIONICS)", "", ""}},
  {"info religion", {"You are an Honored follower of Dawn.", "You have earned 1 favor.",
    "You are Balanced within your Orderly alignment."}},
  {"info runespells", {"You have prepared the following corridors...", "", "Corridor   Name Name Al #cast",
    "2   Winter's light   (glow2  )[N] 31", "5   Mist veil (mist)[C] 0", ""}},
  {"info languages", {"Current language: Common.", "", "Known languages:", "", "  Common      Eldari      Paean"}},
  {"time", {"Today is the 47th day of Rina in the year 362. The time is 20:07.", "You have been adventuring for 1 sec this session."}},
  {"info magick", {elements, "", "   cold - 1 weave remain   cure-all - 24 weaves remain", modifiers,
    " small       average", shapes, " hand   mist   sight", " spirit", "", footer}},
}

test("grouped reports classify each row with blanks, without blanks and with interleaved output", function()
  for _,mode in ipairs({"plain","compact","interleaved"}) do
    local r = Reports.new()
    feed(r, nil, {"", ">SKILLS", "TAC", "STATUS", "INVENTORY", "DELAY", "INFO", "INFO RELIGION", "INFO RUNESPELLS", "INFO LANGUAGES", "TIME", "INFO MAGICK", ""})
    for _,section in ipairs(sections) do
      for _,line in ipairs(section[2]) do
        if mode == "interleaved" then
          feed(r, nil, {">", "[7] 32/40 hp, 5/31 ftg >", 'Friend says, "Hello!"', "You hit the practice target!",
            "** Someone just arrived in the world.", "I don't see what you are referring to.", "look", "INFO MAGICK"})
        end
        if mode ~= "compact" or line ~= "" then check(r, line, section[1]) end
      end
    end
    feed(r, nil, {"", footer, "Skill Remain Level", "Someone"})
  end
end)

test("any two sections can be adjacent with missing reports and no prompts", function()
  for i,first in ipairs(sections) do
    for j=i+1,#sections do
      local r = Reports.new()
      for _,section in ipairs({first,sections[j]}) do
        for _,s in ipairs(section[2]) do if s ~= "" then check(r, s, section[1]) end end
      end
    end
  end
end)

test("ignored lines preserve the single current TAC roster slot until a name is accepted", function()
  local r = Reports.new()
  check(r, "Kira")
  check(r, current, "tac")
  feed(r, nil, {'Friend says, "Hello!"', "You hit the practice target!"})
  check(r, "Kira", "tac")
  feed(r, nil, {"Someone", "Another Name", "Kira, Someone", "tac", "The target stands up."})
  check(r, "Body Armor: 2%.", "stat")
  check(r, "Kira")
end)

test("TAC accepts wrapped rosters and rear ranks without treating loose names as continuations", function()
  local r = Reports.new()
  check(r, "Standing in front of you at 4 UDs, is:", "tac")
  check(r, "Someone")
  feed(r, "tac", {"practice target, practice target, practice", "target, practice target,", "practice target",
    current, "You", "Standing behind you at 1 UD, are:", "A guard, An ork"})
  check(r, "Random")
  check(r, "OR: 19 DR: 77 Move Rate: 5/5 UDs Dam Bonus: Good/None Stance: Defensive", "stat")
end)

test("quiet STATUS takes a Berserk row but never an unrelated exclamation",function()
  local r=Reports.new()
  local row="OR: 13 DR: 74 Move Rate: 9/9 UDs Dam Bonus: Good/None Stance:"
  check(r,row.." BERSERK!", "stat")
  check(r,"Stance: BERSERK!", "stat")
  check(r,'Friend says, "Stance: BERSERK!"')
  check(r,row.." BERSERK!!")
  check(r,row,"stat");check(r,"BERSERK!","stat");check(r,"BERSERK!")
  check(r,row,"stat");check(r,"Charge!");check(r,"BERSERK!")
end)

test("quiet TAC accepts known creature rosters only in an open rank", function()
  local r = Reports.new()
  local cave = "Tester, grumpy troll, grumpy troll"
  local cemetery = "Tester, lesser spirit, skeleton, zombie"
  feed(r, nil, {cave, cemetery, "grumpy troll", "skeleton"})
  check(r, "Standing in front of you at 3 UDs, is:", "tac")
  feed(r, nil, {"attack guard", "tell guard", "The grumpy troll snaps at you!", "go north"})
  check(r, "grumpy troll", "tac")
  check(r, "grumpy troll")
  check(r, current, "tac")
  feed(r, nil, {'Friend says, "grumpy troll"', "The attack misses.", "Tester, send help"})
  check(r, cave, "tac")
  check(r, cemetery)
  feed(r, "tac", {"Standing behind you at 2 UDs, is:", "skeleton"})
  local nextReport = Reports.new()
  feed(nextReport, "tac", {current, cemetery})
  check(nextReport, "Body Armor: 4%.", "stat")
  check(nextReport, cave)
end)

test("quiet TAC recognizes syraat warriors only as roster entries", function()
  local r = Reports.new()
  local row = "Tester*, syraat warrior, syraat warrior"
  check(r, row)
  check(r, current, "tac")
  feed(r, nil, {"The swing misses.", "kill syraat warrior", 'Friend says, "syraat warrior"',
    "Tester*, syraat warrior, send help", "Tester**, unknown warrior"})
  check(r, row, "tac")
  check(r, row)
  feed(r, "tac", {"Standing behind you at 1 UD, is:", "syraat warrior"})
  check(r, "Body Armor: 4%.", "stat")
  check(r, "syraat warrior")
  feed(Reports.new(), "tac", {current, "Tester*, syraat warrior,", "syraat warrior"})
end)

test("quiet TAC recognizes the blight raven in current, distant and wrapped ranks only", function()
  local r = Reports.new()
  local raven = "iridescent blight raven"
  local row = "Tester, "..raven
  feed(r, nil, {row, raven})
  check(r, current, "tac")
  feed(r, nil, {"The iridescent blight raven attacks you!", 'Friend says, "iridescent blight raven"',
    "attack iridescent blight raven", "Tester, send help", "Tester, watch the raven", row..", send help"})
  check(r, row, "tac")
  check(r, row)
  feed(r, "tac", {"Standing behind you at 2 UDs, is:", raven})
  check(r, "Body Armor: 4%.", "stat")
  check(r, row)
  feed(Reports.new(), "tac", {current, "Tester,", raven})
end)

test("quiet TAC accepts starred creatures only inside a qualifying rank", function()
  local r = Reports.new("Tester Example")
  local row = "Tester*, shadow spawn*, shadow spawn*, shadow spawn*"
  local front = "Standing in front of you at 3 UDs, is:"
  local rear = "Standing behind you at 1 UD, is:"
  feed(r, nil, {row, "shadow spawn*"})
  check(r, front, "tac")
  feed(r, nil, {"attack spawn*", "shadow spawn**", "shadow* spawn", "shadow spawn *",
    "The shadow spawn bites at you!", 'Guest says, "shadow spawn*"'})
  feed(r, "tac", {"shadow spawn*", current})
  feed(r, nil, {"Guest*, shadow spawn*", "Tester*, say hello*", "Tester*, shadow spawn**"})
  feed(r, "tac", {row, rear, "inkscale drifter*, wight*"})
  feed(r, nil, {"shadow spawn*", row})
  feed(r, "tac", {current, "Tester*, shadow spawn*,", "shadow spawn*"})
  for _,boundary in ipairs({">", "", "[The Hidden Valley]", "[9] 100/120 hp, 8/80 ftg >"}) do
    check(r, front, "tac")
    r:line(boundary)
    check(r, "shadow spawn*")
    check(r, "wight*")
  end
end)

test("new TAC labels need an open roster and no creature dictionary", function()
  local r = Reports.new()
  local row = "Tester*, unknown warrior, luma, copper-winged veil moth"
  local front = "Standing in front of you at 3 UDs, are:"
  local rear = "Standing behind you at 1 UD, is:"
  feed(r, nil, {row, "inkscale drifter", "dusk quill, dusk quill"})
  check(r, front, "tac")
  feed(r, nil, {"Someone", "sense presence", "attack dusk quill", "go north", 'Friend says, "dusk quill"'})
  feed(r, "tac", {"dusk quill, dusk quill, dusk", "quill", current})
  feed(r, nil, {"Tester, send help", "Tester, watch the raven", "Tester, come here",
    "Tester, look at this", "Tester, are you there", "Tester, hello", "Tester**, dusk quill",
    "Tester, dusk quill!", "Tester, dusk quill, say hello", "Tester, "..string.rep("a",65)})
  check(r, row, "tac")
  feed(r, nil, {row, "dusk quill"})
  feed(r, "tac", {rear, "inkscale drifter"})
  check(r, "Body Armor: 2%.", "stat")
  check(r, row)
  feed(Reports.new(), "tac", {current, "Tester, mist crawler,", "copper-winged veil moth"})
  feed(Reports.new(), "tac", {current, "Tester, luma"})
end)

test("TAC checks the active character and keeps wrapped speech out of the roster", function()
  local r = Reports.new("Tester Example", {{name="Guest"}})
  check(r, "Standing in front of you at 4 UDs, is:", "tac")
  feed(r, nil, {"Someone", "l", "q c", "yes", 'Guest says, "I will meet you', "by the west gate", 'at noon."'})
  check(r, "Guest*", "tac")
  check(r, current, "tac")
  feed(r, nil, {"Sorry, wrong person", "Thanks, much appreciated", "Guest, wrong person",
    "[GM] Guest: hello", "Tester, send help"})
  check(r, "Guest, Tester*, unlisted hunter", "tac")
  feed(r, "tac", {"Standing behind you at 2 UDs, is:", "fen drifter"})
  feed(Reports.new("Tester"), "tac", {current, "You, unlisted hunter"})
  feed(Reports.new("Will Example"), "tac", {current, "Will, unlisted hunter"})
  feed(Reports.new("Jo-Anne Example"), "tac", {current, "Jo-Anne*, unlisted hunter"})
  feed(Reports.new("O'Rin Example"), "tac", {current, "O'Rin, unlisted hunter"})
end)

test("quiet TAC accepts a lone rear player after our rank without a complete room list", function()
  local rear = "Standing behind you at 1 UDs, is:"
  for _,name in ipairs({"Lira", "Jo-Anne*", "O'Rin", "MaRin"}) do
    local r = Reports.new("Tester Example", {{name="Other"}})
    check(r, name)
    feed(r, "tac", {current, "Tester, skeleton, skeleton", rear, name})
    check(r, name)
    check(r, "Body Armor: 2%.", "stat")
    check(r, name)
  end
  local r = Reports.new("Tester Example")
  feed(r, "tac", {current, "Tester*", rear, "Lira", "Standing behind you at 2 UDs, is:", "Kira"})
  check(r, "Lira")
end)

test("a lone rear player needs an uninterrupted TAC rank and a matching character", function()
  local rear = "Standing behind you at 1 UDs, is:"
  for _,boundary in ipairs({">", "[9] 100/120 hp, 8/80 ftg >", "", ">look", "[The Hidden Valley]"}) do
    local r = Reports.new("Tester")
    feed(r, "tac", {current, "Tester, skeleton", rear})
    r:line(boundary)
    check(r, "Lira")
  end
  local r = Reports.new("Tester")
  check(r, rear, "tac")
  check(r, "Lira")
  feed(r, "tac", {current, "Other, skeleton", rear})
  check(r, "Lira")
  for _,line in ipairs({"Someone", "Unknown", "Look", "Thanks", "TAC", 'Lira says, "Hello!"', "The skeleton advances towards Lira."}) do
    feed(r, "tac", {current, "Tester", rear})
    check(r, line)
  end
end)

test("an unfinished TAC rank cannot claim unfamiliar text past a boundary", function()
  for _,boundary in ipairs({">", "[9] 100/120 hp, 8/80 ftg >", "", ">look", "[The Hidden Valley]"}) do
    local r = Reports.new()
    check(r, current, "tac")
    r:line(boundary)
    check(r, "Tester, ink moth")
    feed(r, "tac", {current, "Tester, ink moth, ink"})
    r:line(boundary)
    check(r, "moth")
    feed(r, "tac", {current, "Tester, ink moth"})
  end
end)

test("quiet TAC recognizes separate and wrapped undead ranks without claiming chat or commands", function()
  local r = Reports.new()
  local mixed, rear = "Tester, wight", "vengeful presence"
  feed(r, nil, {mixed, rear})
  check(r, current, "tac")
  feed(r, nil, {"kill wight", "sense presence", "kill guard", "Tester, send help", "Tester, wight, send help"})
  check(r, mixed, "tac")
  check(r, rear)
  check(r, "Standing behind you at 1 UD, is:", "tac")
  feed(r, nil, {"The wight attacks you!", 'Friend says, "vengeful presence"', "please help guard"})
  check(r, rear, "tac")
  check(r, rear)
  feed(r, "stat", {"Body Armor: 2%."})
  feed(r, nil, {mixed, rear})
  feed(Reports.new(), "tac", {current, "Tester, wight,", rear})
end)

test("quiet STATUS recognizes enchanted items and preserves unrelated indented text", function()
  local r = Reports.new()
  local boots = "  A pair of gilded crimson leather boots of wandering."
  check(r, boots)
  check(r, "Body Armor: 4%.", "stat")
  check(r, boots)
  check(r, "  ::: Equipment Readied :::", "stat")
  feed(r, "stat", {boots, boots:sub(3), "  Some boots of speed.", "  A grey sash of Unknown.", "  A pair of leather boots.",
    "  A quiver of elm arrows.", "  An iron pike.", "  A gold talisman.", "  A cloth apron.", "  A wool coat.",
    "  A wooden broadsword.", "  A wooden mop.", "  A jagged rock.", "  A steel bucket."})
  feed(r, nil, {"A pair of leather boots.", "A pair of voices speaks of wandering.", "  A guard draws a sword of wandering.",
    "  A guard drops its boots of wandering.", "  A voice speaks of wandering.", "  A pair of boots of wandering glows.",
    '  Someone says, "A pair of boots of wandering."'})
  check(r, "Items equipped:", "inventory")
  check(r, boots)
end)

test("STATUS recognizes equipment by layout including previously unseen item names", function()
  local r = Reports.new()
  local item = "  A short iron rapier."
  check(r, item)
  check(r, "Body Armor: 3%.", "stat")
  check(r, item)
  feed(r, "stat", {"  ::: Equipment Readied :::", "", item, "  An obsidian flamberge.",
    "  A silver-dusted starry velvet cloak of returning.", "  Some copper-threaded greaves.",
    "  A star of psycia emblazoned iron hammer.", "  A hand-carved totem of the First Dawn."})
  feed(r, nil, {"A short iron rapier.", "  A steel gate is here.", "  A rat bites you.",
    "  An ork turns and runs southwest.", "  A guard draws his rapier.", "  A torch goes out.",
    "  A troll picks up a hammer.", "  A small creature scurries away.", "  An orc falls to the ground.",
    "You find its long bronze dagger.", "  A long bronze dagger and a shield are here.",
    "[Shadowy Paths of Taath]", item})
end)

test("feeding ages belong only to an open STATUS report and use complete descending durations",function()
  local function fed(t) return "You last fed "..t.." ago." end
  local r=Reports.new()
  check(r,fed("1 hr, 26 mins"))
  check(r,"OR: 3 DR: 93","stat")
  for _,t in ipairs({"14 secs","50 secs","6 mins","6 mins, 22 secs","1 hr, 26 mins",
      "1 day, 2 hrs, 3 mins, 4 secs","3 days, 1 min","1 hour, 12 seconds"}) do check(r,fed(t),"stat") end
  feed(r,nil,{fed(""),fed("3 mins, 2 hrs"),fed("1 hr, 1 hr"),fed("1 meal"),
    fed("4 secs").." Look!",'Lira says, "'..fed("1 hr")..'"'})
  check(r,"You have no equipment readied.","stat")
  check(r,fed("5 mins"))
  check(r,"Items equipped:","inventory")
  check(r,fed("4 secs"))
end)

test("STATUS accepts drug intervals with skipped or omitted units only inside a report", function()
  local r = Reports.new()
  local function dose(time) return "It has been "..time.." since your last dose of the drug." end
  check(r, dose("11 days, 7 hrs, 45 mins"))
  check(r, "Body Armor: 3%.", "stat")
  for _,time in ipairs({"11 days, 7 hrs, 32 mins", "11 days, 7 hrs, 45 mins", "1 day, 1 hr, 1 min, 1 sec",
      "9 days, 1 min, 3 secs", "1 hr", "1 day", "12 mins", "4 secs", "7 hours, 1 minute"}) do
    check(r, dose(time), "stat")
  end
  feed(r, nil, {dose(""), dose("3 bears"), dose("3 secs, 1 day"), dose("3 hrs, 4 hrs"),
    dose("1 day, "), dose("1 day").." Hello", 'Someone says, "'..dose("1 min")..'"'})
  check(r, "Items equipped:", "inventory")
  check(r, dose("1 day"))
end)

test("INFO recognizes a death condition only in the character description", function()
  local r = Reports.new()
  check(r, "You are dead.")
  check(r, [[You are Tester Vale, a delicate boned and skinny bodied 29 year old Orderly Male young Leuian.  You are 7'8" and weigh 262 lbs.  You are dead.]], "info")
  check(r, "You are dead.")
  check(r, "Unfortunately, you have died and departed from the world.")
end)

test("alternate status and inventory sections handle empty, numbered and legacy rows", function()
  local r = Reports.new()
  feed(r, "stat", {"OR: 20 DR: 99", "You are in the center of the area!", "You are seated.",
    "Your martial art belt ranking is: yellow.", "Martial disciplines studied:", "  brawling.",
    "It has been 2 hrs, 10 mins, 1 sec since your last dose of the drug.", "You have no equipment readied."})
  check(r, "  A spear.")
  feed(r, "inventory", {"Items equipped:", "None.", "Items carried:", '[ 4] "A clay pot" (0d0+0, +AR 0%(+0)) [0.5 lbs]',
    "  A cup [0.2 lbs].", "This gives you a total net worth of 5 silver.", "Your inventory totals 0.7 lbs."})
  check(r, "  A cup [0.2 lbs].")
  feed(Reports.new(), "inventory", {"Items carried:", "None.", "Your inventory totals 0 lbs."})
end)

test("delay accepts only exact ready and remaining replies including color and bell prefixes", function()
  for _,s in ipairs({ready, "\7You have 8 second(s) remaining!", "You have 0 seconds remaining!",
      "\27[33mYou have 1 second remaining!\27[0m\r"}) do check(Reports.new(), s, "delay") end
  feed(Reports.new(), nil, {">"..ready, ready.." extra", "You may act at any time.", "You have -1 second(s) remaining!",
    "You have 1.5 seconds remaining!", "You have 86401 seconds remaining!", "[3 sec. delay]", "delay"})
end)

test("INFO supports split race, conditions, staff ranks, optional resources and undedicated religion", function()
  local r = Reports.new()
  feed(r, "info", {"You are Arin, a slender bodied 41 year old Chaotic Male 2nd stage",
    [[Dragon. You are 6'3" and weigh 162 lbs. You are]], "satiated. Your thirst", "is quenched.",
    "HP: 34 of 50 Ftg: 30 of 30 Psi: 4 of 7 Carry: 0.0 of 130.0 lbs.",
    "STR INT WIS DEX AGI CON", "CHA WIL VOI PER APP MP", "Poor Low Fair Good Great Excel",
    "Superb Super Aver Good Good Fair", "5 6 7 8 9 10 11 12 13 14 15 16",
    "Use: INFO <subject> for more info.", "(Valid subjects: RELIGION, MAGICK, DISGUISE,", "PSIONICS)"})
  check(r, "17")
  feed(r, "info religion", {"You have not yet dedicated to a deity.", "You are Balanced within your Chaotic alignment."})
  local plain = Reports.new()
  feed(plain, "info", {"Str Int Wis Dex Agi Con Cha Wil Pre Per Luk", "Low Good Good Aver Great Super Excel Fair Good Low Fair"})
  check(plain, "4")
  check(Reports.new(), "HP: 24 of 24 Ftg: 6 of 6 Web: 11 of 22 Carry: 4 of 70 lbs.", "info")
end)

test("empty prepared corridors and rune subsections stay separate through the final footer", function()
  local r = Reports.new()
  check(r, footer)
  feed(r, "info runespells", {"You have prepared the following corridors.", "", "None."})
  check(r, footer)
  feed(r, "info magick", {elements, "None.", modifiers, "None.", shapes, "None.", footer})
end)

test("unknown, malformed and out of context rows remain visible", function()
  local r = Reports.new()
  feed(r, nil, {"Climbing 10 2", "  A sword.", "  An apple [2 lbs]", "None.", "thirsty.", "You are hungry.",
    "You are talking, not fighting.", "Good Good Good", "  fire - 1 weave remain", " aura", "You have earned 3 favors.",
    "Welcome to Dragon's Gate, Example!", "Dragon's Gate Menu", "Skill Remain Level\nlook", ">", "> Skill Remain Level"})
  check(r, "Skill Remain Level", "skill")
  feed(r, nil, {"train raise 1 3", "Something else 1 2", "Climbing 1 3 extra", "  ** Command Queue Cleared."})
  feed(r, "stat", {"Body Armor: 3%.", "::: Equipment Readied :::"})
  feed(r, nil, {"  A goblin draws a sword.", "  A guard attacks you.", "  Someone waves.", "A sword."})
  check(r, "Items carried:", "inventory")
  feed(r, nil, {"  A coin [1 lb] extra", "  A coat [1 lb] (body (coat)", 'Someone says, "A coat [1 lb]"'})
  feed(r, "info runespells", {"You have prepared the following corridors...", "Corridor Name Name Al #cast"})
  feed(r, nil, {"1 Test (bad name)[N] 9", "1 Test (ok)[N] 2 extra", "  cold - 2 weaves remain"})
  check(r, elements, "info magick")
  feed(r, nil, {"  cold - 2 weaves remain extra", "2 Test (ok)[N] 3", "  strike", 'Someone says, "'..footer..'"'})
  check(r, shapes, "info magick")
  feed(r, nil, {"  some unknown words", "look", "Someone", "strike", "  cold - 8 weaves remain", footer.."!"})
  check(r, footer, "info magick")
end)

test("expanded magick lists are recognized only within the matching report section",function()
  local r=Reports.new()
  local m=" small       average     large       mighty      heroic      fast"
  local shape=" web         whip        word        dove        drake       eagle"
  feed(r,nil,{m," slow",shape,"Tester*","Tester, demonic possessed gopher, demonic possessed gopher"})
  check(r,current,"tac")
  feed(r,nil,{"Look*","Tester**","Tester* says hi."})
  check(r,"Tester*","tac")
  check(r,"Other*")
  feed(r,"info magick",{elements,"   force - 98 weaves remain",modifiers,m," slow"})
  check(r,shape)
  feed(r,"info magick",{shapes,
    " armor       arrow       aura        ball        being       blast",
    " bolt        burst       call        carpet      chant       chi",
    " cloud       cone        curse       dart        disease     explosion",
    " feet        fist        melody      food        fury        gate",
    " globe       ground      hand        image       mace        pathway",
    " pillar      ring        shield      sight       skin        song",
    " sphere      spike       spray       storm       strike      swarm",
    " sword       touch       trap        wall        mist        weapon",shape,
    " jackal      tiger       vulture     bear        net         protection",
    " rabbit      body        spirit      paint"})
  feed(r,nil,{m," slow"," strike suddenly","gate","You are invisible."})
  check(r,footer,"info magick")
  feed(r,nil,{shape,m," slow"})
end)

-- Exercise the scheduler with real report parsers and a synthetic clock.
local commands=require("settings").refreshCommands
local function clocked(...)
  local enabled={}
  for _,cmd in ipairs(commands) do enabled[cmd]=false end
  for _,cmd in ipairs({...}) do enabled[cmd]=true end
  local h={started=true,character_entry_started=true,clock=100,sent={},
    settings={display={auto_refresh_seconds=60,auto_refresh_sections=enabled}}}
  h.adapter=h
  function h:epoch() return self.clock end
  function h:isCharacterActive() return not self.offline end
  function h:characterName() return "Lira Vale" end
  function h:refresh() return true end
  function h:onRoundtime() return true end
  h.spells=require("prepared_spells").new(h)
  h.tactical=require("tactical").new(h)
  h.tactical.room=42
  local q=require("quiet_refresh").new(h)
  h.tactical.onActivity=function(reason,firstRoom) q:activity(reason,firstRoom) end
  h.collector=require("command_collector").new(h,require("command_parser"),function(_,key,data)
    q:recordManual(key,data)
  end)
  h.collector.selfProvider=h.characterName
  function h:sendRefreshCommand(cmd)
    assert(q:onOutgoing(cmd))
    self.sent[#self.sent+1]=cmd
    return cmd~=self.fail
  end
  function h:advance(seconds)
    self.clock=self.clock+seconds
    q:tick()
    local sent=table.concat(self.sent,",")
    self.sent={}
    return sent
  end
  function h:reply(rows,visible)
    for _,row in ipairs(rows) do
      assert(q:onLine(row)==not visible,"unexpected visibility of "..row)
      q:hide(row)
    end
  end
  q:settingsChanged()
  return h,q
end

test("one-click reports read each complete section and keep automatic refresh off",function()
  for tab,i in pairs({skills=1,tactical=2,inventory=4,spells=8,runes=11}) do
    local h,q=clocked()
    h.settings.display.auto_refresh_seconds=0
    q:settingsChanged()
    assert(q:single(tab))
    eq(#h.sent,1);eq(h.sent[1],commands[i])
    eq(q:indicators()[tab].state,"Checking")
    h:reply(sections[i][2])
    if q.active then h:reply({">"}) end
    eq(q.active,nil)
    eq(q:indicators()[tab].state,"Fresh")
    eq(q.due,nil)
  end
end)

test("crowded TAC ranks refresh once with exact counts before or after wrapping",function()
  local front="Standing in front of you at 1 UDs, is:"
  for _,same in ipairs({true,false}) do
    local size=same and 47 or 48
    local roster=(same and "Lira, Kieran, Talia" or "Kieran, Talia")..string.rep(", practice target",size)
    for _,wrapped in ipairs({false,true}) do
      local h,q=clocked("tac")
      eq(h:advance(60),"tac")
      h:reply({same and current or front})
      if wrapped then
        local pos=assert(roster:find(" target,",145,true))
        h:reply({roster:sub(1,pos-1),roster:sub(pos+1)})
      else
        h:reply({roster})
      end
      if not same then h:reply({current,"Lira"}) end
      h:reply({">"})
      eq(q:sectionAges().tac,"0s")
      local rank=h.tactical.ranks[1]
      eq(rank.offset,same and 0 or 1)
      local targets=rank.groups[#rank.groups]
      eq(targets.name,"practice target");eq(targets.count,size)
      if not same then eq(h.tactical.ranks[2].groups[1].name,"Lira") end
      eq(h:advance(3),"")
    end
  end
end)

test("long rosters need an active TAC heading and must not hide player output",function()
  local roster="Lira"..string.rep(", practice target",48)
  local r=Reports.new("Lira")
  check(r,roster,nil)
  check(r,current,"tac")
  check(r,roster..", You hit the guard!",nil)
  check(r,'Lira says, "'..roster..'"',nil)
  check(r,"Lira"..string.rep(", guard",128),nil)
  check(r,"Lira"..string.rep(", practice target",121),nil)
  check(r,">",nil)
  check(r,roster,nil)
  local h,q=clocked("tac")
  eq(h:advance(60),"tac")
  q:onOutgoing("tac")
  h:reply({current,roster,">"},true)
end)

test("quiet retries each omitted section alone and dates only confirmed replies",function()
  local samples={}
  for i,section in ipairs(sections) do samples[i]=section[2] end
  for missing,cmd in ipairs(commands) do
    local h,q=clocked((table.unpack or unpack)(commands))
    eq(h:advance(60),table.concat(commands,","))
    for i,rows in ipairs(samples) do if i~=missing then h:reply(rows) end end
    if cmd=="info magick" then eq(h:advance(10),"") end
    eq(q:sectionAges()[cmd],"—")
    eq(h:advance(1),"");eq(h:advance(1),cmd)
    eq(q:sectionAges()[cmd],"—")
    h:reply(samples[missing])
    if q.active then h:reply({">"}) end
    eq(q.active,nil);eq(q:sectionAges()[cmd],"0s")
    eq(q.due,220);eq(h:advance(3),"")
    eq(q:sectionAges()[cmd],"3s")
    for _,other in ipairs(commands) do assert(q:sectionAges()[other]~="—",other) end
  end
end)

test("late automatic group stays quiet without updating skills or roundtime",function()
  for _,timer in ipairs({true,false}) do
    local h,q=clocked("skills","tac","delay")
    function h:onRoundtime() error("late delay changed roundtime") end
    eq(h:advance(60),"skills,tac,delay")
    if timer then eq(h:advance(11),"") else h.clock=h.clock+11 end
    h:reply({"The ork scratches at you!"},true)
    h:reply(sections[1][2])
    h:reply({current,"Lira",ready})
    if q.active then h:reply({">"}) end
    eq(q.active,nil);eq(q.lastAuto.result,"Timeout")
    eq(q:takeTrainingSkills(),nil);eq(q:sectionAges().skills,"—")
    eq(h:advance(3),"");eq(h:advance(46),"skills,tac,delay")
  end
end)

test("late recognition ends on manual commands, expiry or a character change",function()
  for _,mode in ipairs({"manual","expired","switched","reset"}) do
    local h,q=clocked("skills","tac","delay")
    h:advance(60);h:advance(11)
    if mode=="manual" then q:onOutgoing("skills")
    elseif mode=="expired" then h:advance(9)
    elseif mode=="switched" then function h:characterName() return "Someone Else" end
    else q:reset() end
    h:reply(sections[1][2],true)
  end
end)

test("hidden periodic TAC can return just a prompt between skills and the next report",function()
  for _,timing in ipairs({"between","grouped","solo","rank"}) do
    local h,q=clocked("skills","tac","delay")
    if timing=="solo" then h,q=clocked("tac") end
    h.visibility=require("visibility_tracker").new(h)
    assert(h.visibility:onLine("You slip into the shadows!"))
    h.settings.display.auto_refresh_seconds=15
    q:settingsChanged()
    for i=1,3 do
      eq(h:advance(15),timing=="solo" and "tac" or "skills,tac,delay")
      if timing=="solo" then
        h:reply({"",">"})
      else
        h:reply(sections[1][2])
        if timing~="grouped" then h:reply({">"}) end
        if timing=="rank" then h:reply(sections[2][2]) end
        if timing~="grouped" then h:reply({"",">"}) end
        h:reply({ready,">"})
        if timing=="grouped" then h:reply({">",">"}) end
      end
      eq(q.active,nil);eq(q.pending.tac,nil)
      h:reply({">"," ** Current hit points: 134 out of 186"},true)
      if timing=="rank" then
        eq(q:history()[1].missing,"");assert(h.tactical.ranks)
      else
        eq(q:history()[1].missing,"TAC");eq(q:history()[1].retrying,false)
        eq(h.tactical.ranks,nil);eq(q:sectionAges().tac,"—")
      end
    end
  end
end)

test("an empty hidden TAC cannot claim manual, stale, interrupted, late or vitals prompts",function()
  for _,mode in ipairs({"manual","other","stale","moved","public","late","vitals","command","target","visible","unrequested"}) do
    local h,q=clocked("tac","delay")
    if mode=="unrequested" then h,q=clocked("delay") end
    h.visibility=require("visibility_tracker").new(h)
    h.visibility:apply(mode=="visible" and "visible" or "hidden")
    if mode=="stale" then h.visibility:setStaleAfter(10) end
    h:advance(60)
    if mode=="manual" then q:onOutgoing("tac");h:reply(sections[2][2],true)
    elseif mode=="other" then q:onOutgoing("look")
    elseif mode=="moved" then h.tactical:onRoom(43)
    elseif mode=="public" then h:reply({"Someone says, \"Hi!\""},true)
    elseif mode=="late" then h:advance(1)
    elseif mode=="command" then h:reply({">look"},true)
    elseif mode=="target" then h:reply({"An orc attacks you!"},true) end
    h:reply({mode=="vitals" and "[42] 130/186 hp, 10/90 ftg >" or ">"},true)
  end
end)

test("quiet timeout keeps closed reports, retries only missing ones once after idle",function()
  local h,q=clocked("tac","inventory","info magick")
  h:advance(60);h:reply(sections[4][2]);h:reply({elements," cold - 5 weaves remain"})
  eq(h:advance(10),"");eq(q:sectionAges().inventory,"10s")
  eq(h.collector.snapshot.runes,nil)
  q:activity("Combat");eq(h:advance(9),"")
  h.collector.active={};eq(h:advance(1),"")
  h.collector.active=nil;h.roundtime_display=2;eq(h:advance(1),"")
  h.roundtime_display=0;eq(h:advance(1),"tac,info magick")
  h:reply({elements,footer})
  eq(h:advance(15),"");eq(q:sectionAges()["info magick"],"—")
  eq(h:advance(23),"tac,inventory,info magick")
end)

test("quiet movement cancels queued or in-flight TAC even after returning to the room",function()
  for _,stage in ipairs({"initial","waiting","retry"}) do
    local h,q=clocked("tac","delay")
    h:advance(60)
    if stage~="initial" then h:reply({ready}) end
    if stage=="retry" then eq(h:advance(2),"tac") end
    if q.active then h:reply({current,"Lira"}) end
    h.tactical:onRoom(43);h.tactical:onRoom(42)
    if q.active then h:reply({stage=="retry" and ">" or ready}) end
    eq(h:advance(5),"");eq(h.tactical.ranks,nil);eq(q:sectionAges().tac,"—")
  end
end)

test("quiet manual ownership cancels a pending or overlapping retry and keeps prompts public",function()
  local h,q=clocked("tac","delay","info magick")
  h:advance(60);h:reply({ready,elements,footer})
  q:onOutgoing("tactical")
  eq(h:advance(2),"info magick")
  q:onOutgoing("info mag")
  h:reply({elements," cold - 4 weaves remain",footer,">"},true)
  eq(q:sectionAges()["info magick"],"—");eq(h:advance(12),"")
  q:recordManual("stat",{stance="Normal"});eq(q:sectionAges().status,"—")
  local data={items={}}
  q:recordManual("runes",data);eq(q:sectionAges()["info magick"],"—")
  h.collector.snapshot.runes=data;q:recordManual("runes",data)
  h.clock=h.clock+61;eq(q:sectionAges()["info magick"],"1m")
  q:reset();eq(q:sectionAges()["info magick"],"—")
end)

test("only an ordered inventory inside a periodic group can precede a queued self check",function()
  for _,mode in ipairs({"alone","first","omitted","target","rejected","repeated","late","mid","after"}) do
    local h,q
    if mode=="alone" then h,q=clocked("inventory")
    elseif mode=="omitted" then h,q=clocked("status","delay")
    else h,q=clocked("status","inventory","delay") end
    h:advance(60)
    local rows=sections[4][2]
    if mode~="alone" and mode~="first" then h:reply(sections[3][2]);h:reply({">"}) end
    if mode=="mid" then h:reply({rows[1]})
    elseif mode=="after" then h:reply(rows);h:reply({">"}) end
    q:onOutgoing(mode=="target" and "inventory other" or "inventory")
    if mode=="rejected" then h:reply({"* Type-ahead queue full.  Command not processed."},true)
    elseif mode=="repeated" then h:reply(rows);h:reply({">"})
    elseif mode=="late" then h:advance(11)
    elseif mode=="mid" then h:reply({unpack(rows,2)});h:reply({">",ready})
    elseif mode=="after" then h:reply({ready}) end
    h:reply(rows,true);h:reply({">"},true)
  end
end)

test("quiet event bursts coalesce on idle, preserve the clock and ignore chat and combat",function()
  local h,q=clocked("skills","inventory","info magick")
  h:reply({'You pick up Lira\'s mental link, "ok"','Friend says, "You drop a pouch."',
    "You drop your bandages and have to start again.","You attack an ork!"},true)
  q:onEvent("cast");eq(h:advance(3),"")
  h:reply({"You pick up a closed patched pouch.","You drop an iron ring."},true)
  h:advance(1);h:reply({"There you are given advanced instruction in the Climbing skill until your return."},true)
  eq(h:advance(1),"");eq(h:advance(1),"skills,inventory")
  h:reply(sections[1][2]);h:reply(sections[4][2])
  for i=1,20 do q:onEvent("buy") end
  eq(h:advance(9),"");eq(h:advance(1),"inventory")
  h:reply(sections[4][2])
  h:advance(40);q:onEvent("sell");eq(h:advance(2),"")
  eq(h:advance(2),"skills,inventory,info magick")
end)

test("quiet pending work cancels on settings, exit, inactivity, failed send or a newer refresh",function()
  for _,mode in ipairs({"off","reset","offline","failed","manual"}) do
    local h,q=clocked("inventory","tac","delay")
    h:advance(60);h:reply(sections[4][2]);h:reply({ready})
    q:onEvent("training");q:onEvent("inventory")
    if mode=="off" then h.settings.display.auto_refresh_seconds=0;q:settingsChanged();q:onEvent("inventory")
    elseif mode=="reset" then q:reset()
    elseif mode=="offline" then h.offline=true;h:advance(2);h.offline=false
    elseif mode=="failed" then h.fail="tac";eq(h:advance(2),"tac")
    else
      assert(q:request(false,true));eq(#h.sent,#commands);h.sent={}
      h:reply({current,"Lira"});h:reply(sections[4][2]);h:reply({ready,elements,"None.",footer})
    end
    eq(h:advance(15),"");eq(q.active,nil)
  end
end)

test("quiet completion needs a success, leaves receipts with learning and yields to Staff lookups",function()
  local h,q=clocked("skills","info magick")
  h.rune_learning={pending={},take=function() end}
  q:onEvent("renew");h.rune_learning.pending=nil
  q:onEvent("quick","trainall stopped. 1 sent, 1 successful, 0 refused, 0 unanswered.")
  q:onEvent("quick","trainall finished. 1 sent, 0 successful, 1 refused, 0 unanswered.")
  eq(h:advance(3),"")
  h.quick_actions={busy=function() return true end}
  q:onEvent("quick","trainall finished. 2 sent, 1 successful, 1 refused, 0 unanswered.")
  q:onEvent("renew");eq(h:advance(3),"")
  h.quick_actions=nil;eq(h:advance(1),"skills,info magick")
  h:reply(sections[1][2]);q:onOutgoing("info other magick")
  h:reply({elements," cold - 4 weaves remain",footer,">"},true)
  eq(h.collector.snapshot.runes,nil);eq(h:advance(12),"")
end)

test("personal renewal hook merges 25 requests and one verification into two quiet reads",function()
  local h,q=clocked("info runespells","info magick")
  local taken=0
  h.rune_learning={take=function() taken=taken+1;return {} end}
  h.quick_actions={busy=function() return true end}
  for i=1,25 do q:afterRenewal();eq(h:advance(1),"") end
  h.quick_actions=nil
  eq(h:advance(1),"info runespells,info magick");eq(taken,1)
  eq(next(q.pending),nil);eq(h:advance(1),"")
  q:reset();q:afterRenewal();q:onOutgoing("info magick")
  eq(h:advance(2),"info runespells")
  q:reset();h.settings.display.auto_refresh_seconds=0;q:afterRenewal()
  eq(h:advance(3),"")
end)

test("initial login Room.Info can precede TAC but never retargets an old roster",function()
  for _,mode in ipairs({"first","afterTac","sentMove","roomChange"}) do
    local h,q=clocked("tac")
    h.tactical.room=nil
    h.last_state={room={num=12}}
    function h:sendCommand(command) eq(command,"who all") end
    function h:reportRefreshResult(ok,message) self.success=ok; self.message=message end
    assert(q:request(true))
    if mode=="sentMove" then h.tactical:onOutgoing("north") end
    if mode~="afterTac" then h.tactical:onRoom(42) end
    h:reply(sections[1][2]); h:reply(sections[2][2])
    if mode=="afterTac" then h.tactical:onRoom(42) end
    if mode=="roomChange" then h.tactical:onRoom(43) end
    for i=3,#sections do h:reply(sections[i][2]) end
    eq(q.active,nil)
    if mode=="first" then
      assert(h.success,h.message);eq(q:sectionAges().tac,"0s");eq(h.tactical.room,42)
    else
      eq(h.success,false);eq(h.tactical.ranks,nil);eq(q:sectionAges().tac,"—")
    end
  end
end)

test("refresh history is bounded and keeps timeout, missing commands and retry outcome",function()
  local h,q=clocked("inventory")
  h:advance(60);h:advance(10)
  local first=q:history()[1]
  eq(first.missing,"INVENTORY");eq(first.result,"Timeout");eq(first.seconds,10);eq(first.retrying,true)
  eq(h:advance(2),"inventory");h:reply(sections[4][2]);if q.active then h:reply({">"}) end
  eq(q:history()[1].kind,"Retry");eq(q:history()[1].retried,"INVENTORY")
  for i=1,25 do
    h:advance(60);h:reply(sections[4][2]);if q.active then h:reply({">"}) end
  end
  eq(#q:history(),20);eq(q:history()[1].result,"1/1");q:reset();eq(#q:history(),0)
end)

test("smart refresh reuses confirmed readings, preserves full manual groups and honors disabled sections",function()
  local h,q=clocked("skills","time","info religion","info runespells")
  h.settings.display.smart_refresh=true
  q.updated={skill=90,["info religion"]=100,["info runespells"]=100,time=100}
  h.clock=149;q:recordManual("skills",{items={}})
  eq(h:advance(11),"time")
  h:reply({"Today is the 47th day of Rina in the year 362. The time is 20:07.",
    "You have been adventuring for 1 sec this session."})
  eq(h:advance(60),"skills,time")
  q:reset(); q:settingsChanged()
  q.updated={["info religion"]=h.clock-120,["info runespells"]=h.clock-120}
  eq(h:advance(60),"skills,info religion,info runespells,time")
  q:reset();q:settingsChanged()
  assert(q:request(false,true));eq(table.concat(h.sent,","),table.concat(commands,","))
end)

test("target changes queue one idle TAC only while visible and never send after a room change",function()
  local h,q=clocked("tac")
  h.settings.display.smart_refresh=true
  h.view={skills_runes_active="tactical"}
  eq(h:advance(60),"tac")
  h:reply({current,"Lira, practice target",">"})
  eq(h.tactical:status().summary.total,1)
  for _=1,5 do h.tactical:onLine("The practice target is knocked back!") end
  eq(h:advance(29),"");h.roundtime_display=2;eq(h:advance(2),"")
  h.roundtime_display=0;eq(h:advance(1),"tac")
  h:reply({current,"Lira, practice target, practice target",">"})
  eq(h.tactical:status().summary.delta,1);eq(h:advance(28),"")
  h.tactical:onLine("The practice target falls into several pieces.")
  h.tactical:onRoom(97);eq(h:advance(3),"")
  q:activity("Roster");h.view.skills_runes_active="skills";eq(h:advance(3),"")
  h.view.skills_runes_active="tactical";eq(h:advance(3),"")
end)

test("skill progress checks are opt in, debounced, and leave training notices visible",function()
  local h,q=clocked("skills")
  local notice="You now feel prepared to train further in Sharp Weapons."
  h:reply({notice},true);eq(h:advance(4),"")
  h.settings.display.smart_refresh=true
  h:reply({notice,notice},true)
  eq(h:advance(1),"");eq(h:advance(1),"skills")
  h:reply(sections[1][2]);if q.active then h:reply({">"}) end
  h.settings.display.auto_refresh_sections.skills=false
  q:settingsChanged();h:reply({notice},true);eq(h:advance(60),"")
end)

test("early skill and TAC checks respect the shared interval between extra reads",function()
  local h,q=clocked("skills","tac")
  h.settings.display.smart_refresh=true
  h.view={skills_runes_active="tactical"}
  h:reply({"You now feel more skilled in Disarming."},true)
  eq(h:advance(2),"skills")
  h:reply(sections[1][2]);if q.active then h:reply({">"}) end
  q:activity("Roster")
  eq(h:advance(2),"");eq(h:advance(7),"")
  eq(h:advance(1),"tac")
end)

local function trainingRefresh()
  local h,q=clocked("skills")
  h.insight_identity="Lira"
  h.collector.quiet=q
  h.name="Lira"
  function h:getGMCP() return {Char={Status={name=self.name}}} end
  function h:schedule(_,fn) self.task=fn; return 77 end
  function h:cancelTimer() self.task=nil end
  function h:sendCommand(cmd) self.sent[#self.sent+1]=cmd;return true end
  local actions=require("quick_actions").new(h,h.collector,{enabled=function()return true end})
  return h,q,actions
end
local practiceRows={"Skill Remain Level","*Dodging 0 1","*Shield Use 0 4","*First Aid 0 2",
  "Quickdraw 9 1","*Brawling 0 1",""}
local function freshSkills(h,q)
  assert(q:single("skills"))
  h:reply(practiceRows)
  if q.active then h:reply({">"}) end
  eq(q.active,nil);eq(h:advance(0),"skills")
end

test("trainall at 59s uses independent refreshed rows and the usual zero-use queue",function()
  local h,q,a=trainingRefresh()
  freshSkills(h,q)
  h.collector.snapshot.skills.items[1].name="Channeling"
  h.clock=h.clock+59
  assert(a:start("trainall"))
  eq(#h.sent,0);eq(table.concat(a.current.queue,","),"train raise 42,train raise 7")
  h.task();eq(h.sent[1],"train raise 42")
  a:cancel("Stopped");eq(q:takeTrainingSkills(),nil)
end)

test("expired, changed and unowned skills require a separate trainall request",function()
  for _,case in ipairs({"boundary","backwards","logout","character","lookup","skill change","training","manual","train raise","failed"}) do
    local h,q,a=trainingRefresh()
    freshSkills(h,q)
    if case=="boundary" then h.clock=h.clock+60
    elseif case=="backwards" then h.clock=h.clock-1
    elseif case=="logout" then q:reset()
    elseif case=="character" then h.name="Someone"
    elseif case=="lookup" then q:onOutgoing("skill someone")
    elseif case=="skill change" then q:onLine("You now feel prepared to train further in Quickdraw.")
    elseif case=="training" then q:onEvent("training")
    elseif case=="manual" then q:recordManual("skills",{items={}})
    elseif case=="train raise" then q:onOutgoing("train raise 42")
    elseif case=="failed" then assert(q:single("skills"));h:advance(12) end
    assert(a:start("trainall"),case)
    eq(h.sent[1],"skill",case);eq(a.current.queue,nil)
  end
end)

test("automatic skills refresh is eligible only when complete and uncontested",function()
  for _,case in ipairs({"good","contested","unknown","new identity"}) do
    local h,q=trainingRefresh()
    eq(h:advance(60),"skills")
    h:reply({"Skill Remain Level","*First Aid 0 7"})
    if case=="contested" then q:onOutgoing("skill other")
    elseif case=="unknown" then h:reply({"Odd Name 0 8"},true)
    elseif case=="new identity" then h.name="Elsewhere" end
    if q.active then q:onLine("");q:onLine(">") end
    if q.active then h:advance(12) end
    eq(q:takeTrainingSkills()~=nil,case=="good",case)
  end
end)

test("INFO reads winged Dragons, wrapped measurements and airborne conditions without taking gameplay",function()
  local prefix="You are Lira Vale, a massive boned and muscular bodied 125 year old Chaotic Female "
  local r=Reports.new("Lira")
  feed(r,"info",{prefix.."2nd stage, winged blue Dragon. You are 12'1\" and",
    "weigh 978 lbs. You are currently 15 feet above the","ground. Your thirst is quenched."})
  check(r,"You are unconscious.")
  check(r,"The ork punches you!")
  check(r,"depart")
  r=Reports.new("Lira")
  feed(r,"info",{prefix.."4th stage, winged Dragon. You are 7'7\" and weigh 239","lbs. You are currently 15 feet","above the ground."})
  local full=prefix..[[young Leuian. You are 7'8" and weigh 262 lbs.]]
  check(Reports.new("Lira"),full.." You are unconscious.","info")
  check(Reports.new("Lira"),full.." You are currently 10 feet above the ground.","info")
  check(Reports.new("Lira"),full.." You are currently fighting.")
  check(Reports.new("Lira"),full.." You are unconscious. The ork strikes!")
  check(Reports.new("Lira"),'Bee says, "'..full..'"')
end)

test("Dragon INFO accepts stage commas on whole and wrapped lines",function()
  local prefix="You are Lira Vale, a massive boned and muscular bodied 125 year old Chaotic Female "
  local tail=[[ Dragon. You are 12'1" and weigh 978 lbs.]]
  for _,stage in ipairs({"2nd stage, winged","2nd Stage, winged","4th stage, winged deep blue"}) do
    local first,rest=stage:match("^(.-,) (.+)$")
    check(Reports.new("Lira"),prefix..stage..tail,"info")
    feed(Reports.new("Lira"),"info",{prefix..first,rest..tail})
    feed(Reports.new("Lira"),"info",{prefix..stage,tail})
    feed(Reports.new("Lira"),"info",{prefix..stage,tail.." You are lying down. You are immobilized."})
  end
  local r=Reports.new("Lira")
  check(r,prefix.."2nd stage,","info")
  check(r,"[Abandoned Hall]")
  check(r,"The guard hits you!")
  check(r,'Friend says, "winged Dragon."')
end)

test("immobilization is private to INFO only when attached to its description",function()
  local prefix="You are Lira Vale, a heavy boned and muscular bodied 125 year old Chaotic Female "
  local bio=prefix..[[3rd stage, winged ruby Dragon. You are 12'1" and weigh]]
  local r=Reports.new("Lira")
  feed(r,"info",{bio,"978 lbs. You are lying down. You are immobilized."})
  check(r,"You are immobilized.")
  check(r,"You are unconscious.")
  check(r,"You are dead.")
  check(Reports.new("Lira"),bio.." 978 lbs. You are immobilized. The guard hits you!")
  feed(Reports.new("Lira"),"info",{bio.." 978 lbs. You are lying down. You are","immobilized."})
end)

test("narrow Dragon INFO can wrap before the age without taking unrelated messages",function()
  local head="You are Lira Vale, a massive boned and muscular"
  local rest=[[ bodied 125 year old Chaotic Female 2nd stage, winged Dragon. You are 12'1" and weigh 978 lbs.]]
  for _,cut in ipairs({""," bodied"," bodied 125"}) do
    local r=Reports.new("Lira")
    check(r,head..cut,"info")
    check(r,"You are immobilized.")
    check(r,"The guard attacks you!")
    check(r,"[Hall of the Dragon]")
    check(r,rest:sub(#cut+2),"info")
  end
  check(Reports.new("Lira"),"You are Lira Vale, a traveler")
  check(Reports.new("Lira"),head.." bodied 125", "info")
  feed(Reports.new("Lira"),"info",{head.." bodied 125","year old Chaotic Female 2nd stage,","winged Dragon. You are 12'1\" and weigh 978 lbs."})
end)

test("long cleric INFO can continue through a wrapped order title",function()
  local r=Reports.new("Lira")
  feed(r,"info",{"You are Lira Vale, a delicate boned and stocky bodied 38 year",
    "old Entropic Female adolescent Human Cleric of the Order of the",
    [[Sword. You are 5'4" and weigh 125 lbs.]]})
  check(r,"The guard attacks you!")
end)

test("narrow INFO wraps at age, alignment, sex and race keep interleaved actions visible",function()
  local head="You are Tester Example, a heavy boned and muscular bodied 25 year"
  local tail=[[ old Orderly Male young Leuian. You are 7'1" and weigh 255 lbs.]]
  for _,cut in ipairs({""," old"," old Orderly"," old Orderly Male"," old Orderly Male young"}) do
    local r=Reports.new("Tester")
    check(r,head..cut,"info")
    check(r,"The ork bites you.")
    check(r,"look")
    check(r,tail:sub(#cut+2),"info")
    check(r,"You are dead.")
  end
end)

test("refresh records the last successful grouped check and explains a missing TAC",function()
  local h,q=clocked("tac","delay")
  h:advance(60);h:reply({current,"Lira",ready})
  local last=assert(q.lastSuccess)
  h:advance(60);h:reply({ready})
  eq(q.lastSuccess,last)
  assert(q:history()[1].reason:find("TAC",1,true))
  eq(h:advance(2),"tac")
  h:reply({current,"Lira",">"})
  eq(q.lastSuccess,last)
  q:reset();eq(q.lastSuccess,nil)
end)

local function answerGroup(q,sent)
  for cmd in sent:gmatch("[^,]+") do
    local n=1
    while commands[n]~=cmd do assert(commands[n],cmd);n=n+1 end
    for _,line in ipairs(sections[n][2]) do q:onLine(line);q:hide(line) end
    q:onLine(">");q:hide(">")
  end
  eq(q.active,nil)
end

test("smart report age and next check follow the actual tick boundary",function()
  for _,period in ipairs({15,30,60,120,240}) do
    local h,q=clocked("info runespells")
    local d=h.settings.display
    d.auto_refresh_seconds=period;d.smart_refresh=true;q:settingsChanged()
    eq(h:advance(period),"info runespells")
    answerGroup(q,"info runespells")
    local wait=math.min(period*3,240)
    eq(q:diagnostics().nextRead["info runespells"],"Next ~"..wait.."s")
    eq(q:diagnostics().nextRead.skills,"Off")
    for i=1,wait/period-1 do eq(h:advance(period),"") end
    eq(h:advance(period-1),"")
    eq(q:indicators().spells.state,"Fresh")
    eq(h:advance(1),"info runespells")
    eq(q:indicators().spells.state,"Checking")
    answerGroup(q,"info runespells")
    h.clock=h.clock+wait+4
    eq(q:indicators().spells.state,"Stale")
  end
end)

test("adaptive profile honors idle intervals, recent actions and enabled sections",function()
  local h,q=clocked("skills","inventory","tac")
  local d=h.settings.display
  d.refresh_profile="Adaptive";d.auto_refresh_seconds=15;q:settingsChanged()
  local function mode() return q.policy:mode(d,h.clock) end
  eq(mode(),"Idle")
  eq(h:advance(15),"skills,tac,inventory");answerGroup(q,"skills,tac,inventory")
  eq(h:advance(15),"")
  q:onOutgoing("buy dagger");eq(mode(),"Shopping")
  eq(h:advance(15),"inventory");answerGroup(q,"inventory")
  q:activity("Movement");eq(mode(),"Exploring")
  q:activity("Combat");q:activity("Movement");eq(mode(),"Combat")
  eq(h:advance(15),"tac");answerGroup(q,"tac")
  q:onOutgoing("train view");eq(mode(),"Training")
  eq(h:advance(15),"skills");answerGroup(q,"skills")
  eq(h:advance(60),"");eq(mode(),"Idle")
  q:reset();eq(q.policy.batches,0);eq(q.policy:count(h.clock),0)
end)

test("smart estimates show a skipped tick after a recent confirmed manual report",function()
  local h,q=clocked("inventory")
  h.settings.display.smart_refresh=true
  eq(h:advance(50),"")
  q:onOutgoing("inv")
  q:recordManual("inventory",{items={}})
  eq(q:diagnostics().nextRead.inventory,"Next ~70s")
  eq(h:advance(10),"")
  eq(q:diagnostics().nextRead.inventory,"Next ~60s")
  eq(h:advance(60),"inventory")
end)

test("diagnostics count a missing section, a successful retry and the response time",function()
  local h,q=clocked("skills")
  eq(h:advance(60),"skills");eq(h:advance(10),"")
  eq(q.policy.failures,1);eq(q.policy.complete,0)
  eq(h:advance(2),"skills")
  h.clock=h.clock+1;answerGroup(q,"skills")
  local summary=q:diagnostics().summary
  eq(q.policy.retries,1);eq(q.policy.complete,1)
  assert(summary[3]:find("50% complete",1,true))
  assert(summary[3]:find("1.00s",1,true))
end)

local queueFull="* Type-ahead queue full.  Command not processed."
test("queue warnings pause automatic checks and stagger the remaining reports",function()
  local h,q=clocked(unpack(commands))
  h.settings.display.auto_refresh_seconds=15;q:settingsChanged()
  eq(h:advance(14),"")
  h:reply({'Lira says, "'..queueFull..'"'},true);eq(q.policy.warnings,0)
  h:reply({"\7"..queueFull},true);assert(q:congested())
  eq(h:advance(1),"")
  eq(q:diagnostics().summary[5],"Queue full · 4s")
  for i,expected in ipairs({"skills,tac,status","inventory,delay,info","info religion,info runespells,info languages","time,info magick"}) do
    eq(h:advance(i==1 and 4 or 1),expected)
    answerGroup(q,expected)
    eq(h:advance(1),"")
  end
  eq(q.policy.complete,4);eq(q.policy.failures,0)
  eq(q.policy:count(h.clock),11);eq(q.policy.warnings,1)
  eq(q.policy:count(h.clock+60),0)
end)

test("paced checks yield to manual commands, resting and a character switch",function()
  local h,q=clocked(unpack(commands))
  eq(h:advance(59),"");h:reply({queueFull},true)
  eq(h:advance(5),"skills,tac,status");answerGroup(q,"skills,tac,status")
  q:onOutgoing("inv");h:reply(sections[4][2],true)
  h.posture={restProtected=function()return true end}
  eq(h:advance(3),"")
  h.posture=nil
  eq(h:advance(1),"delay,info,info religion")
  answerGroup(q,"delay,info,info religion")
  h.offline=true
  eq(h:advance(3),"");eq(next(q.pending),nil);eq(q.policy.warnings,0)
end)

test("Practice with login off resumes one report after repeated non-HUD queue warnings",function()
  local h,q=clocked(unpack(commands))
  local d=h.settings.display
  d.auto_refresh_seconds=15;d.refresh_profile="Practice";d.refresh_on_login=false;d.smart_refresh=true
  q:settingsChanged()
  -- Five rejections in one burst used to turn the initial 5s into 60s.
  h.clock=h.clock+14
  for i=1,5 do h:reply({queueFull},true) end
  eq(q.policy.warnings,5);eq(q.policy:wait(h.clock),5)
  eq(h:advance(4),"")
  h:reply({queueFull},true)
  eq(h:advance(1),"")
  eq(h:advance(1),"skills")
  answerGroup(q,"skills")
  eq(q:indicators().skills.state,"Fresh")
  eq(h:advance(1),"")
  eq(h:advance(1),"tac,status,inventory")
  answerGroup(q,"tac,status,inventory")
  eq(q.policy:count(h.clock),4)
end)

test("continuously rejected commands hold sends without adding another minute on release",function()
  local h,q=clocked("skills")
  h.settings.display.auto_refresh_seconds=15;q:settingsChanged()
  for i=1,90 do
    h:reply({queueFull},true)
    eq(h:advance(1),"")
  end
  eq(q.policy.warnings,90)
  eq(h:advance(1),"skills")
  answerGroup(q,"skills")
  eq(h:advance(14),"");eq(h:advance(1),"skills");answerGroup(q,"skills")
end)

test("five-second warning gaps during combat do not starve later Practice reports",function()
  local h,q=clocked("skills","tac","status","delay")
  local d=h.settings.display
  d.auto_refresh_seconds=15;d.refresh_profile="Practice";d.refresh_on_login=false;d.smart_refresh=true
  q:settingsChanged()
  local sent={}
  for tick=1,65 do
    h.clock=h.clock+1
    q:activity("Combat")
    if tick%5==0 then h:reply({queueFull},true) end
    local group=h:advance(0)
    if group~="" then
      assert(tick%5>=2);assert(not group:find(","))
      sent[#sent+1]=group;answerGroup(q,group)
    end
  end
  eq(table.concat(sent,","),"skills,tac,status,delay")
end)

test("queue recovery respects rest, OFF and the new character boundary",function()
  local h,q=clocked("skills")
  h.clock=h.clock+59;h:reply({queueFull,queueFull},true)
  h.posture={restProtected=function()return true end}
  eq(h:advance(8),"")
  h.settings.display.auto_refresh_seconds=0;q:settingsChanged();h.posture=nil
  eq(h:advance(3),"");eq(h:advance(60),"")
  q:reset();eq(q.policy.warnings,0);eq(q:congested(),false)
end)

test("a successful explicit panel check remains available during queue recovery",function()
  local h,q=clocked("skills")
  for i=1,10 do h:reply({queueFull},true) end
  assert(q:single("skills"));answerGroup(q,"skills")
  eq(q.policy.retries,0);eq(q.policy.complete,1)
  h.clock=h.clock+61
  h:reply({queueFull},true);eq(q.policy:wait(h.clock),5)
end)

test("backpack reuse needs a confirmed unchanged bag, with a bounded fallback",function()
  local p=require("backpack").new()
  local bag={name="An open large leather backpack",weight=2}
  local function read(t) p:inventory({items={bag}},t,true);return p.queued end
  local function confirm(t)
    p:begin(t)
    assert(p:onLine("Inside the open large leather backpack you see a dagger.",t))
  end
  eq(read(1),1);confirm(1)
  eq(read(31),nil);p:onOutgoing("look in 2 backpack",32)
  eq(read(61),nil);eq(read(120),nil);eq(read(121),121);confirm(121)
  p:onOutgoing("put apple in back",122)
  eq(read(124),124);confirm(124)
  bag.weight=3;eq(read(125),125);confirm(125)
  p:inventory({items={bag}},126,false);eq(p.queued,126)
  p:inventory({items={}},127,true);eq(p.queued,nil)
  eq(read(128),128)
end)
