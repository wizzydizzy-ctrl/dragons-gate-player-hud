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
  {"info magick", {elements, "", "   cold - 1 weave remain   cure-all - 24 weaves remain", modifiers,
    " small       average", shapes, " hand   mist   sight", " spirit", "", footer}},
}

test("grouped reports classify each row with blanks, without blanks and with interleaved output", function()
  for _,mode in ipairs({"plain","compact","interleaved"}) do
    local r = Reports.new()
    feed(r, nil, {"", ">SKILLS", "TAC", "STATUS", "INVENTORY", "DELAY", "INFO", "INFO RELIGION", "INFO RUNESPELLS", "INFO MAGICK", ""})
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
