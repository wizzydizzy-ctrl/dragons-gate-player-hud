local Combat=require("combat_events")
local swing="You swing your iron sword at the guard!"
local hit="The swing is a well-delivered blow to the left leg."
local incoming="The guard hacks with a short sword at you!"
local damage="The guard's left leg takes 7 points of slash damage!"

test("queued claw echoes preserve the owner until one result",function()
  local e=Combat.new()
  for _,s in ipairs({"You claw at the practice target!","q c","attackmob","claws","claw target"}) do
    eq(e:line(s),nil)
  end
  local result=e:line("The attack is a strong slash to the head.")
  eq(result.hits,1); eq(result.damagingHits or 0,0)
  eq(e:line("The attack misses."),nil)
end)

test("shot survives focus, delay and command echoes",function()
  local e=Combat.new()
  for _,s in ipairs({"\27[33m>You throw your wooden disc at the guard!\27[0m","q c","attackmob",
    "km","kill guard","You get a bonus of 12 OR because you are focusing your blows!",
    "[6 sec. delay]","look","[2 sec. delay]"}) do eq(e:line(s),nil) end
  eq(e:line("The shot misses by a slim margin.").misses,1)
end)

test("a numeric follow-up adds an amount without counting the hit twice",function()
  local e=Combat.new()
  eq(e:line(swing),nil)
  eq(e:line(hit).hits,1)
  local n=e:line(damage)
  eq(n.hits or 0,0); eq(n.damage,7); eq(n.damagingHits,1)
  eq(e:line(damage),nil)
  e:line(swing)
  local zero=e:line("The guard takes 0 points of impact damage!")
  eq(zero.hits,1); eq(zero.damagingHits,1); eq(zero.damage,0)
  local inline=e:line(swing.." The swing is a good blow to the head for 1 point of damage!")
  eq(inline.hits,1); eq(inline.damagingHits,1); eq(inline.damage,1)
end)

test("one line aggregates repeated rolls and separate attackers",function()
  local e=Combat.new()
  local r=e:line(swing.." "..hit.." "..damage.." The swing barely misses. "..
    "The swing is a good blow to the head for 0 damage! The swing fumbles! "..
    incoming.." The swing misses.")
  eq(r.hits,2); eq(r.damage,7); eq(r.damagingHits,2)
  eq(r.misses,1); eq(r.fumbles,1); eq(r.takenMisses,1)
  eq(e:line(hit),nil)
end)

test("near fumbles and wild swings miss, actual fumbles stand alone",function()
  local e=Combat.new()
  for _,s in ipairs({"nearly fumbles.","goes wild.","misses its target.","barely misses."}) do
    e:line(swing)
    local r=e:line("The swing "..s)
    eq(r.misses,1); eq(r.fumbles or 0,0)
  end
  for _,s in ipairs({"fumbles!","badly fumbles."}) do
    e:line("You fire your bow at the guard!")
    local r=e:line("The shot "..s)
    eq(r.fumbles,1); eq(r.misses or 0,0)
  end
  e:line(incoming); eq(e:line("The swing fumbles!"),nil)
end)

test("bites, punches and rear legs have distinct result wording",function()
  local e=Combat.new()
  e:line("You try to bite the 2nd wolf!")
  eq(e:line("The attack is a decent gouge to the right rear leg.").hits,1)
  e:line("You punch at the guard!")
  eq(e:line("The attack is an exceptional punch to the torso.").hits,1)
end)

test("incoming hit and delayed amount stay separate from outgoing totals",function()
  local e=Combat.new()
  e:line(swing); e:line(incoming)
  local r=e:line(hit)
  eq(r.takenHits,1); eq(r.hits or 0,0)
  e:line("  Your steel armor absorbs some of the damage!")
  e:line("    Your natural protection absorbs a bit of the damage.")
  local n=e:line("    Your left leg takes 1 point of slash damage!")
  eq(n.takenAmounts,1); eq(n.takenDamage,1); eq(n.takenHits or 0,0)
  eq(n.damage or 0,0); eq(n.damagingHits or 0,0)
  e:line("The archer fires a black arrow at you!")
  local arrow=e:line("Your head takes 0 points of burn damage!")
  eq(arrow.takenHits,1); eq(arrow.takenAmounts,1); eq(arrow.takenDamage,0)
end)

test("incoming attacks can be interrupted or completely blocked",function()
  local e=Combat.new()
  e:line("The wolf snaps at you!"); e:line(""); e:line("You are startled out of your rest!")
  eq(e:line("The attack misses.").takenMisses,1)
  e:line("The wolf scratches at you!")
  local r=e:line("The attack is a decent blow to the head, but is totally deflected by your shield!")
  eq(r.takenMisses,1); eq(r.takenHits or 0,0)
end)

test("anonymous, unrelated, quoted and other-player outcomes never earn credit",function()
  local e=Combat.new()
  for _,s in ipairs({hit,damage,"The shot fumbles!",'Someone says, "'..swing..'"',
    "The sign reads: "..swing,"[OOC] "..swing,"A fighter swings his axe at the guard!",
    "The mural depicts a wolf that bites at you!","You swing the gate open."}) do
    eq(e:line(s),nil); eq(e:line(hit),nil)
  end
  for _,s in ipairs({"A fighter swings his axe at the guard!",'Someone says, "'..hit..'"',
    "The shot misses.","Your head takes 4 points of slash damage!","The wolf takes 1 point of slash damage!",">"}) do
    e:line(swing); eq(e:line(s),nil); eq(e:line(hit),nil)
  end
end)

test("pending state expires and is private to each parser",function()
  local e=Combat.new()
  e:line(swing); eq(Combat.new():line(hit),nil)
  for i=1,15 do e:line("look") end
  eq(e:line(hit),nil)
  e:line(swing); e:line(hit)
  for i=1,8 do e:line("") end
  eq(e:line(damage),nil)
end)
