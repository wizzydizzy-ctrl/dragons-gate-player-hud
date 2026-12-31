local function fixture()
  local f={now=100,id=19,files={}}
  function f:getGMCP() return {Room={Info={num=self.id,name="Test forge"}}} end
  function f:epoch() return self.now end
  function f:readData(name) return self.files[name] or false end
  function f:writeData(name,prev,bytes)
    if self:readData(name)~=prev then return end
    self.files[name]=bytes
    return true
  end
  return f
end
test("scripts distinguish sent posture from acknowledged standing and sitting",function()
  local f=fixture()
  local p=require("posture_tracker").new(f)
  assert(not p:needs("sit"))
  p:onLine("You stand up.")
  assert(p:needs("sit"))
  p:onOutgoing("Sit")
  eq(p:pending(),"sit")
  eq(p:status().standing,true)
  assert(not p:needs("sit"))
  f.now=f.now+7
  assert(p:needs("sit"))
  p:onOutgoing("sit")
  p:onLine("You are already seated.")
  eq(p:pending(),nil)
  assert(p:needs("stand"))
  eq(p:status().standing,false)
  p:onOutgoing("stand")
  p:reset()
  eq(p:pending(),nil)
end)
test("combat cues are action-specific and ignore other players",function()
  local cue=require("combat_events").cue
  eq(cue("You try, but find you don't have enough energy to do that!"),"LOW ENERGY")
  eq(cue("You must retreat to that target."),"RETREAT")
  eq(cue("You must move closer to your opponent's rank to engage in combat."),"ADVANCE")
  eq(cue("You swing your test blade at the ogre!"),"IN RANGE")
  eq(cue("X says, 'You must retreat to that target.'"),nil)
end)
test("a failed retreat after an approach warning gives the correct cue without double counting",function()
  local Combat=require("combat_events")
  local c,t=Combat.new(),require("tactical").new()
  local first="You must move closer to your opponent's rank to engage in combat."
  local again="You must advance to that target."
  eq(c:line(first,1).closing,1)
  eq(c:line(again,3),nil);eq(Combat.cue("> "..again),"ADVANCE")
  t:onLine(first);t:onLine(again);eq(t.hint,"Advance to the target")
  t:onLine("You advance another 5 UDs!");eq(t.hint,nil)
  eq(c:line(again,4).closing,1)
  eq(c:line(first,5).closing,1);eq(c:line(again,12).closing,1)
  eq(Combat.cue('Someone says, "'..again..'"'),nil)
end)
test("free renewal counts only on confirmation including wrapped payment lines",function()
  local parser=require("shop_parser").new()
  local start="The RuneMage waves away your coins (there is no charge today) and presses a glowing tube against the rune."
  local tail=" There is a slight stinging sensation and then the tube"
  for _,lines in ipairs({{start},{start..tail.." is removed."},{start..tail,"is removed."}}) do
    for _,line in ipairs(lines) do eq(parser:feed(line),nil) end
    if #lines==1 and lines[1]==start then parser:feed(tail.." is removed.") end
    local receipt=assert(parser:feed("The blindness rune has been renewed as requested."))
    eq(receipt.kind,"renew");eq(receipt.gold,0);eq(receipt.silver,0)
  end
  eq(parser:feed("The blindness rune has been renewed as requested.").gold,nil)
end)
test("repair fees survive restarts, update countdown, notify and charge only once",function()
  local f=fixture()
  local r=require("repairs").new(f,f)
  local alerts=0
  r.onReady=function() alerts=alerts+1 end
  r:start("Test")
  assert(r.clock:sync("Server local time is: Sat Dec 26 04:56:38 2026 PST."))
  assert(r:onLine("The smithy accepts your 3gp+5sp and takes your leather mail to repair it. Return in 2 mins to pick it up."))
  eq(r.history.spent,305); eq(r.orders[1].minutes,2)
  f.now=f.now+60
  assert(r:tick());eq(r.orders[1].minutes,1)
  r:onLine("You can claim your leather mail in 55 secs.")
  eq(r.history.count,1);eq(r.history.items["leather mail"],1)
  local h=require("hunt").new()
  assert(not r:charge(r.orders[1],h))
  h.running=true
  assert(r:charge(r.orders[1],h))
  f.now=f.now+55;r:tick();r:tick(true)
  eq(alerts,1)
  r:reset();r:start("Test")
  eq(alerts,1);eq(r.history.spent,305)
  assert(not r:charge(r.orders[1],h));eq(h.spent,305)
  assert(r:collected(r.orders[1]))
  r:start("Second");eq(r.history.spent,0)
  r:start("Test");eq(#r.orders,0);eq(r.history.count,1)
end)
test("legacy repair orders upgrade without inventing fees",function()
  local f=fixture()
  local r=require("repairs").new(f,f)
  r:start("Test")
  local body="1780000000\t4\tTest forge\tleather mail\n"
  f.files[r.leaf]="DGHUD-Repairs-1\t"..require("character_storage").checksum(r.leaf.."\n"..body).."\n"..body
  r:reset();r:start("Test")
  eq(#r.orders,1);eq(r.orders[1].fee,nil);eq(r.history.count,0)
  assert(r:onLine("The smithy accepts your 10sp and takes your leather mail to repair it. Return in 1 hour to pick it up."))
  r:reset();r:start("Test");eq(#r.orders,2);eq(r.history.spent,10)
end)
test("only personal wound confirmations carry body location",function()
  local recovery=require("recovery_events").new()
  recovery:line("You tend your wounds.",1)
  recovery:line("You feel a little better.",1)
  local event,_,part=recovery:line("The slash across your torso is healed.",1)
  eq(part,"torso");eq(event.aidWounds,1)
  eq(recovery:line("The slash across your torso is healed.",10),nil)
end)
test("only a complete recent trainer visit restricts trainall and learned alternatives survive",function()
  local f=fixture()
  local t=require("trainer_advisor").new(f,f)
  local q={"train raise 42","train raise 2"}
  local function learn(row,n)
    t:onOutgoing("train list")
    t:onLine("New skills we can teach you:")
    t:onLine(" 9. Dodging   21. Riding ")
    t:onLine("Existing skills we can train you in (when you are ready):")
    t:onLine(row)
    return t:onLine("We can only train through rank "..n.." in any skill we offer here.")
  end
  t:start("Tester")
  assert(learn("  2. Sharp Weapons     3. Blunt Weapons ",41))
  f.id=78
  assert(learn(" 42. First Aid",5))
  local picked,why=t:filter(q)
  eq(#picked,1);eq(picked[1],q[1]);assert(why:find("room 19"))
  assert(not learn(" 42. Sharp Weapons",5));eq(#t:filter(q),2)
  t:start("Other");assert(not t:report():find("Room 19"))
  t:start("Tester");assert(t:report():find("Room 19"));eq(#t:filter(q),2)
  assert(learn("None.",5));eq(#t:filter(q),0)
  f.now=f.now+301;eq(#t:filter(q),2)
end)
