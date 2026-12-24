local Recovery=require("recovery_events")
local tend="You tend your wounds."
local better="You feel a little better."
local deity="You feel the healing power of your deity channel through you!"
local full="You are healed and restored to full vitality!"

local function check(actual,expected)
  assert(type(actual)=="table")
  for key,value in pairs(expected) do eq(actual[key],value) end
  for key,value in pairs(actual) do eq(value,expected[key]) end
end

test("personal first aid survives queued commands and counts only one result",function()
  local p=Recovery.new()
  check(p:line("\7\27[32m"..tend.."\27[0m"),{aidAttempts=1})
  for _,s in ipairs({"q c","treat Tester","",">stand","[3 sec. delay]"}) do eq(p:line(s),nil) end
  check(p:line(better),{aidSuccess=1})
  check(p:line("The slash across your left arm is healed."),{aidWounds=1})
  check(p:line("The burn on your head is healed."),{aidWounds=1})
  for _,s in ipairs({better,"More bandages down the drain...","\7 ** You are fully healed."}) do eq(p:line(s),nil) end
end)

test("each distinct failed treatment closes exactly one attempt",function()
  local p=Recovery.new()
  for _,s in ipairs({"The bandage you applied comes loose and falls off.",
    "Your first aid teacher would be most disappointed.","You're not certain if that helped or hurt.",
    "You drop your bandages and have to start again.","More bandages down the drain...",
    "You don't think you succeeded in treating the injury.",
    "You were unable to find the source of the injury."}) do
    eq(p:line(s),nil)
    check(p:line(tend),{aidAttempts=1})
    eq(p:line("q c"),nil); eq(p:line("stand"),nil)
    check(p:line(s),{aidFailures=1})
    eq(p:line(better),nil)
  end
end)

test("only exact personal messages can start or finish treatment",function()
  local p=Recovery.new()
  for _,s in ipairs({"[Chat] "..tend,'A guard says, "'..tend..'"',"You say: "..tend,
    "Someone tends your wounds.","You tend the guard's wounds.","treat self",
    "The guard is examining your wounds.",tend.." Something else.","[Guild] "..full,
    "The guard says "..deity,"[12] 4/30 HP, 5/20 FTG >","[12] 30/30 HP, 5/20 FTG >"}) do
    eq(p:line(s),nil); eq(p:line(better),nil)
  end
  check(p:line("[12] 4/30 HP, 5/20 FTG > "..tend.." "..better),{aidAttempts=1,aidSuccess=1})
  eq(p:line(better),nil)
end)

test("an unrelated event, invalid input or a long gap ends the wait",function()
  local p=Recovery.new()
  for _,s in ipairs({">","[Chat] "..better,"The guard swings at you!","You stand up.",
    "Someone tends your wounds.",string.rep(" ",4097),false}) do
    p:line(tend); eq(p:line(s),nil); eq(p:line(better),nil)
  end
  p:line(tend)
  for i=1,10 do eq(p:line("q c"),nil) end
  eq(p:line(better),nil)
  p:line(tend); check(p:line(tend),{aidAttempts=1})
  eq(Recovery.new():line(better),nil)
  check(p:line(better),{aidSuccess=1}); eq(p:line(better),nil)
end)

test("deity, full restores and healing effects count once without inventing HP",function()
  local p=Recovery.new()
  p:line(tend)
  eq(p:line(deity),nil)
  check(p:line("You suddenly feel better."),{restored=1})
  for _,s in ipairs({"A slash across your torso is healed.",
    better,"You feel your deity smiling down upon you.","You are fully healed.",
    "You are fully rested.","shop heal all"}) do eq(p:line(s),nil) end
  for _,s in ipairs({deity.." You suddenly feel better.",full,"You are granted restored health and vitality!",
    "You feel healthier!","You feel healthier."}) do check(p:line(s),{restored=1}) end
end)

test("explicit HP messages distinguish given, received and self healing",function()
  local p=Recovery.new()
  check(p:line("You heal Tester for 8 HP."),{healingDone=8,doneAmounts=1})
  check(p:line("Tester heals you for 1 hit point!"),{healingReceived=1,receivedAmounts=1,restored=1})
  check(p:line("You are healed for 6 hit points."),{healingReceived=6,receivedAmounts=1,restored=1})
  check(p:line("You heal yourself for 5 HP!"),
    {healingDone=5,doneAmounts=1,healingReceived=5,receivedAmounts=1,restored=1})
  for _,s in ipairs({"Tester heals Someone for 8 HP.","You heal Tester for 0 HP.","You heal Tester for 8.",
    "You heal Tester for 8 fatigue.","[Chat] Tester heals you for 8 HP.","You pay for 8 HP.",
    "'Tester heals you for 8 HP.","You heal - for 8 HP.",
    "You are healed for 12 points of damage.","You are healed for 3 HP. You say hello."}) do
    eq(p:line(s),nil)
  end
end)
