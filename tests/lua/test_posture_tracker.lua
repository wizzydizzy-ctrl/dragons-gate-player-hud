local Posture=require("posture_tracker")
local function fake()
  local f={published={}}
  function f:setPostureVariables(state) self.published[#self.published+1]={standing=state.standing,sitting=state.sitting,unconscious=state.unconscious} end
  return f
end

test("posture starts unknown and confirmed messages are mutually exclusive",function()
  local f=fake(); local p=Posture.new(f)
  eq(p:status().standing,nil); eq(p:status().sitting,nil)
  assert(p:onLine("prompt> You sit down beside the fire.")); eq(p:status().sitting,true); eq(p:status().standing,false)
  assert(p:onLine("You stand up.")); eq(p:status().standing,true); eq(p:status().sitting,false)
end)

test("posture preserves a previously confirmed state across HUD reload",function()
  local f=fake(); function f:getPostureVariables() return {standing=true,sitting=false,unconscious=false} end
  local p=Posture.new(f); eq(p:status().standing,true); eq(p:status().sitting,false); eq(p:status().unconscious,false)
  function f:getPostureVariables() return {standing=false,sitting=true} end
  p=Posture.new(f); eq(p:status().standing,false); eq(p:status().sitting,true)
  function f:getPostureVariables() return {standing=true,sitting=true} end
  p=Posture.new(f); eq(p:status().standing,nil); eq(p:status().sitting,nil)
end)

test("prone and pass-out messages intentionally map to sitting",function()
  for _,line in ipairs({"You lie down.","You stumble and fall down!","You fall back and lie down.","You pass out!","You pass out from blood loss.","You pass out from the drain!","You faint dead away.","You lose consciousness."}) do
    local f=fake(); local p=Posture.new(f); assert(p:onLine(line)); eq(p:status().sitting,true); eq(p:status().standing,false)
  end
end)

test("informational balance lines do not change posture",function()
  local p=Posture.new(fake())
  for _,line in ipairs({"You are thrown off balance!","You are knocked back!","You fall...","You must stand up first!"}) do eq(p:onLine(line),false) end
  eq(p:status().standing,nil); eq(p:status().sitting,nil)
end)

test("unconscious state is tracked independently",function()
  local p=Posture.new(fake()); assert(p:onLine("You fall asleep.")); eq(p:status().unconscious,true); eq(p:status().sitting,nil)
  assert(p:onLine("You regain consciousness.")); eq(p:status().unconscious,false)
end)

test("the exact global standing and sitting flags stay mutually exclusive through INFO, STATUS and command echoes",function()
  local adapter=require("mudlet_adapter")
  local oldStanding,oldSitting,oldUnconscious=standing,sitting,unconscious
  local ok,err=pcall(function()
    local p=Posture.new(adapter,nil,function() return "Robin Example" end)
    p:reset();eq(standing,nil);eq(sitting,nil)
    assert(p:onLine("You stand up."));eq(standing,true);eq(sitting,false)
    eq(p:onLine("sit"),false);eq(standing,true);eq(sitting,false)
    eq(p:onLine("You are standing under a tree."),false)
    eq(p:onInfo({character={full_name="Other Example"},condition_text="You are seated."}),false)
    eq(standing,true);eq(sitting,false)
    assert(p:onInfo({character={full_name="Robin Example"},condition_text="You are hidden. You are seated. You are hungry."}))
    eq(standing,false);eq(sitting,true)
    assert(p:onLine("You are already standing!"));eq(standing,true);eq(sitting,false)
    local parsed=assert(require("command_parser").parseStat({"OR: 6 DR: 105","You are seated.",">"}))
    assert(p:onLine(parsed.posture_message));eq(standing,false);eq(sitting,true)
    for _,line in ipairs({"You are already seated!", "You are lying down.", "You sit down."}) do
      assert(p:onLine("[23] 50/100 hp, 1/2 ftg >You stand up."));eq(standing,true);eq(sitting,false)
      assert(p:onLine(line));eq(standing,false);eq(sitting,true)
    end
  end)
  standing,sitting,unconscious=oldStanding,oldSitting,oldUnconscious
  assert(ok,err)
end)

test("a retreat trip and an indented fall each establish Sitting before a prompt",function()
  for _,line in ipairs({
    "You trip while attempting to step back!",
    "    You stumble and fall down!",
    "[8454] 191/214 hp, 56/88 ftg >    You stumble and fall down!",
    "> \27[31mYou are knocked down!\27[0m",
  }) do
    local p=Posture.new(fake(),nil,function() return "Tester" end)
    assert(p:onLine("You stand up."))
    assert(p:onLine(line),line)
    eq(p:status().sitting,true); eq(p:status().standing,false)
    eq(p:needs("stand"),true);eq(p:needs("sit"),false)
    for _,other in ipairs({"The 2nd wild beast stands up.","    It stumbles and falls down!",
        'Scout says, "You stand up."',"Vasha pulls you closer to her attempting to help you up.","stand"}) do
      eq(p:onLine(other),false);eq(p:status().sitting,true)
    end
    assert(p:onLine("You stand up."));eq(p:status().sitting,false);eq(p:status().standing,true)
  end
end)

test("only self knockdowns count, including during an interrupted biography",function()
  local p=Posture.new(fake(),nil,function() return "Tester" end)
  assert(p:onLine("You stand up."))
  for _,line in ipairs({"You are knocked back!", "You are thrown off balance!", "You fall...",
      "You stumble over the furrows.",'Someone says, "You stumble and fall down!"',
      "The 2nd wild beast is knocked back!","    It stumbles and falls down!",
      "You stumble and fall down! reads the sign."}) do
    eq(p:onLine(line),false);eq(p:status().standing,true)
  end
  p:onLine("You are Tester, a fighter.")
  assert(p:onLine("    You stumble and fall down!")); eq(p:status().sitting,true)
  assert(p:onLine("You stand up."));eq(p:status().standing,true)
  assert(p:onLine("You are knocked down.",false));eq(p:status().sitting,true)
  assert(p:onLine("You lose consciousness."));assert(p:onLine("    You stumble and fall down!"))
  eq(p:status().unconscious,true);eq(p:needs("stand"),false)
end)

test("silent rows accept direct falls and standing but never descriptions or enemy knockbacks",function()
  local p=Posture.new(fake())
  assert(p:onLine("You stand up.",false,true))
  eq(p:onLine("You are knocked back!",false,true),false)
  eq(p:onLine("    It stumbles and falls down!",false,true),false)
  eq(p:status().standing,true)
  assert(p:onLine("    You stumble and fall down!",false,true))
  eq(p:onLine("You are standing.",false,true),false)
  eq(p:status().sitting,true);eq(p:status().standing,false)
  assert(p:onLine("You stand up.",false,true))
  eq(p:status().standing,true);eq(p:status().sitting,false)
end)
