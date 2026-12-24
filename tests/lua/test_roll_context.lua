local Context = require("roll_context")

local function check(ctx, race, class, primes)
  eq(ctx.race, race)
  eq(ctx.class, class)
  eq(ctx.primes, primes or "")
end

local function selected()
  local ctx = Context.new()
  ctx:observe("Frontacian: A race of runemasters")
  ctx:observe("RuneMage favors Intelligence, Constitution, Will.")
  check(ctx, "Frontacian", "RuneMage", "INT CON WIL")
  return ctx
end

test("roll context starts unknown and disconnect reset affects only its own instance", function()
  local first, second = selected(), Context.new()
  check(second)
  second:observe("Fit for a Fighter: Awful    primes: STR DEX")
  first:reset()
  first:reset()
  check(first)
  check(second, nil, "Fighter", "STR DEX")
end)

test("manual build accepts the command labels and keeps primes only for the same class", function()
  local ctx = Context.new()
  eq(ctx:setBuild("Usil Elf", "RuneMage"), true)
  check(ctx, "Usil Elf", "RuneMage")
  ctx:observe("Fit for a RuneMage: Awful    primes: INT CON WIL")
  check(ctx, "Usil Elf", "RuneMage", "INT CON WIL")
  eq(ctx:setBuild("  FIR  elf ", "rune mage"), true)
  check(ctx, "Fir Elf", "RuneMage", "INT CON WIL")
  eq(ctx:setBuild("Go-blin-Al", "SwordCleric"), true)
  check(ctx, "Go-blin-al", "SwordCleric")
  ctx:observe("Sword Cleric favors Strength, Wisdom.")
  check(ctx, "Go-blin-al", "SwordCleric", "STR WIS")
  ctx:reset()
  check(ctx)
end)

test("manual build supports every HUD race and both spellings of each class", function()
  local ctx = Context.new()
  for _, entry in ipairs(require("color_styles").entries()) do
    if entry.kind == "races" then
      eq(ctx:setBuild(entry.label, "Fighter"), true)
      eq(ctx.race:lower(), entry.name)
    elseif entry.kind == "classes" then
      local joined = entry.name:gsub(" ", "")
      eq(ctx:setBuild("Human", entry.label), true)
      eq(ctx.class:lower(), joined)
      eq(ctx:setBuild("Human", joined), true)
      eq(ctx.class:lower(), joined)
    end
  end
end)

test("invalid manual input returns a safe error without partially changing the build", function()
  local ctx = selected()
  for _, args in ipairs({
    {nil, "Fighter"}, {"Human", nil}, {{}, "Bard"}, {"Human", 42}, {"", ""},
    {"Fighter", "Human"}, {"Human", "Private Message"}, {"Private Message", "Fighter"},
    {"Human\n", "Bard"}, {"Human", "Bard\t"}, {"Human\0", "Fighter"},
    {"Usil Elf / RuneMage", "Bard"}, {"Human", "Rune Mage / Fighter"},
    {string.rep(" ", 40) .. "Human", "Bard"},
  }) do
    local ok, err = ctx:setBuild(args[1], args[2])
    eq(ok, nil)
    assert(type(err) == "string" and #err > 0 and not err:find("Private", 1, true))
    check(ctx, "Frontacian", "RuneMage", "INT CON WIL")
  end
end)

test("creator confirms selections before the roller starts without relying on menu numbers", function()
  local ctx = Context.new()
  ctx:observe("│                      Dragon's Gate Character Creator                       │")
  ctx:observe("┌─ Step 1 of 10 · Race ──────────────────────────┐")
  ctx:observe("   8. Frontacian          A race of runemasters")
  ctx:observe("Race (1-19) ? 8")
  check(ctx)
  ctx:observe("  \27[32mFrontacian:\27[0m A race of runemasters  \r")
  ctx:observe("┌─ Step 2 of 10 · Alignment ─────┐")
  ctx:observe("Step 3 of 10 - Sex")
  ctx:observe("┌─ Step 4 of 10 · Profession ─────┐")
  ctx:observe("  7. RuneMage            Master of magick")
  ctx:observe("  8. Psion               (needs a psionic gift)")
  ctx:observe("Profession (1-9) ? 7")
  ctx:observe("Specialization (1-5) [Earth] ? 4")
  check(ctx, "Frontacian")
  ctx:observe("RuneMage favors Intelligence, Constitution, Will.")
  ctx:observe("Step 5 of 10 - Player versus player")
  ctx:observe("Step 6 of 10 - Body")
  ctx:observe("┌─ Step 7 of 10 · Characteristics ───────────┐")
  ctx:observe("Step 7 of 10 - Characteristics")
  ctx:observe("Method (1-3) [1] ? 3")
  check(ctx, "Frontacian", "RuneMage", "INT CON WIL")
end)

test("a new confirmed race invalidates any previous profession and primes", function()
  for race, text in pairs({
    Anthian="A race of flying humanoids",
    Monitanian="A race of humanoid-reptiles",
    Penthanian="A crystalline race",
    Psycian="A race with innate mental powers",
    Thugian="Large, brutish & strong, but not very bright",
    ["Go-blin-al"]="A small, evil little race of tricksters",
    ["Fir Elf"]="Elves that live in the forest",
  }) do
    local ctx = selected()
    ctx:observe(race .. ": " .. text)
    check(ctx, race)
  end
end)

test("a race choice echoed on a separate line still requires the named confirmation", function()
  local ctx = selected()
  ctx:observe("Race (1-24) ? ")
  ctx:observe("")
  ctx:observe("19")
  check(ctx)
  ctx:observe("Penthanian: A crystalline race")
  check(ctx, "Penthanian")
end)

test("profession confirmation maps full stat names in display order", function()
  local ctx = Context.new()
  ctx:observe("Fighter favors Strength, Manual Dexterity.")
  check(ctx, nil, "Fighter", "STR DEX")
  ctx:observe("Barbarian favors Strength, Manual Dexterity, Agility.")
  check(ctx, nil, "Barbarian", "STR DEX AGI")
  ctx:observe("Psion favors Intelligence, Wisdom, Will.")
  check(ctx, nil, "Psion", "INT WIS WIL")
  ctx:observe("RuneMage favors Intelligence, Will, Magick Power.")
  check(ctx, nil, "RuneMage", "INT WIL")
end)

test("standalone fit works mid-roll and replaces the previous primes without inventing a race", function()
  local ctx = Context.new()
  ctx:observe("Fit for a RuneMage: Awful    primes: INT CON WIL")
  check(ctx, nil, "RuneMage", "INT CON WIL")
  ctx:observe("  \27[33mFit for a RuneMage: Great\27[0m\tprimes: INT  WIL MP  ")
  check(ctx, nil, "RuneMage", "INT WIL")
  ctx:observe("Fit for a Fighter: Aver    primes: STR DEX")
  ctx:observe("reroll  done  ? help")
  ctx:observe("> reroll")
  check(ctx, nil, "Fighter", "STR DEX")
end)

test("point-buy potential bar and plain fit both update the same selection", function()
  local ctx = selected()
  ctx:observe("Potential [########........]    Fit for a Psion: Fair    primes: INT WIS WIL")
  check(ctx, "Frontacian", "Psion", "INT WIS WIL")
  ctx:observe("Fit for a RuneMage: Awful    primes: INT CON WIL")
  check(ctx, "Frontacian", "RuneMage", "INT CON WIL")
end)

test("legacy stat aliases yield only modern codes and preserve order", function()
  local ctx = Context.new()
  ctx:observe("Fit for a Bard: Excel    primes: VOI CHA APP")
  check(ctx, nil, "Bard", "PRE CHA LUK")
  ctx:observe("Fit for an AirMage: Superb    primes: DEX AGI PER")
  check(ctx, nil, "AirMage", "DEX AGI PER")
end)

test("only the legacy two-column header yields a race and retains no name or raw text", function()
  local ctx = selected()
  ctx:observe("Name : Example Placeholder  Race : Monitanian")
  ctx:observe("Someone says, 'Private message'")
  check(ctx, "Monitanian")
  for key, value in pairs(ctx) do
    assert(key == "race" or key == "primes")
    assert(value == "Monitanian" or value == "")
  end
  ctx:observe("Name : Example Placeholder Race : Unknown")
  check(ctx)
end)

test("returning before profession selection keeps race only", function()
  for _, line in ipairs({
    "Step 2 of 10 - Alignment", "Step 3 of 10 - Sex",
    "\27[35m┌─ Step 4 of 10 · Profession ─────┐\27[0m", "Profession (1-8) ?",
  }) do
    local ctx = selected()
    ctx:observe(line)
    check(ctx, "Frontacian")
  end
end)

test("entering creation, picking race again or leaving rolling clears stale context", function()
  for _, line in ipairs({
    "│    Dragon's Gate Character Creator    │", "Dragon's Gate Character Creator",
    "How would you like to begin (1-2) [1] ? 2", "Step 1 of 3 - Quick start",
    "Step 2 of 3 - Sex", "Step 3 of 3 - Review",
    "┌─ Step 1 of 10 · Race ──────────────────┐", "Race (1-24) ? 9",
    "Step 8 of 10 - Appearance", "Step 9 of 10 - Deity", "Step 10 of 10 - Review",
  }) do
    local ctx = selected()
    ctx:observe(line)
    check(ctx)
  end
end)

test("chat, sheets, generic prose and malformed lists cannot change a selection", function()
  local ctx = selected()
  ctx:observe(nil)
  ctx:observe({})
  for _, line in ipairs({
    "", "Race: Human", "Class: Fighter", "Profession: Bard", "primes: INT WIL",
    "Name: Example Placeholder  Race: Human  Class: Fighter (1) Bonus: +0",
    "You are a Human Fighter.", "  1. Fighter             Master of arms",
    "Human: Hello there", "Human: A race of runemasters", "Step 1 of 10 - Tutorial",
    "Fighter favors Strength.",
    "Someone says, 'Step 1 of 10 - Race'", "[Chat] Fighter favors Strength, Manual Dexterity.",
    "Someone tells you: Fit for a Fighter: Great    primes: STR DEX",
    "Someone says,\nFit for a Fighter: Great    primes: STR DEX",
    "Fit for a Fighter: Great    primes: STR DEX and more", "Fit for a Fighter: Great",
    "Fit for a Fighter: Great    primes: STR BAD", "Fit for a Fighter: Great    primes: STR STR",
    "Fit for a Fighter: Great    primes: VOI PRE", "Fit for a Fighter: Great    primes: MP",
    "Fit for a Fighter: ??? primes: STR DEX", "Fit for a Stranger: Good primes: STR DEX",
    "Stranger favors Strength, Manual Dexterity.", "Fighter favors Strength, Something.",
  }) do
    ctx:observe(line)
    check(ctx, "Frontacian", "RuneMage", "INT CON WIL")
  end
end)

test("manual build and creator output recognize Assassin",function()
  local ctx=Context.new()
  assert(ctx:setBuild("Human","Assassin"))
  ctx:observe("Fit for an Assassin: Good    primes: STR DEX")
  check(ctx,"Human","Assassin","STR DEX")
end)
