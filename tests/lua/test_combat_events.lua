local Combat=require("combat_events")
local swing="You swing your iron sword at the guard!"
local hit="The swing is a well-delivered blow to the left leg."
local incoming="The guard hacks with a short sword at you!"
local damage="The guard's left leg takes 7 points of slash damage!"

test("weapon comparisons keep roll ownership across bundles, delayed amounts and natural attacks",function()
  local c=Combat.new()
  c:line(swing,10); c:line(hit,10); c:line(damage,10); c:line(damage,10)
  c:line(swing.." The swing misses. The swing is a good blow to the head for 5 damage!",13)
  c:line(swing.." "..hit,18)
  c:line(swing.." The swing fumbles!",21)
  c:line(incoming.." The swing is a good blow to the head for 8 damage!",22)
  c:line("You try to bite the wolf! The attack misses.",23)
  c:line("You throw your damaged wooden disc at the guard! The shot misses.",24)
  c:line('Someone says, "You swing your axe at the guard!"',25)
  c:line("The swing misses.",25)
  local rows=c:weapons("session")
  eq(#rows,3); eq(rows[1].name,"bite"); eq(rows[1].misses,1)
  eq(rows[2].name,"damaged wooden disc"); eq(rows[2].misses,1)
  local s=rows[3]
  eq(s.name,"iron sword"); eq(s.hits,3); eq(s.misses,1)
  eq(s.measured,2); eq(s.damage,12); eq(s.timedDamage,12); eq(s.seconds,8)
  s.hits=100; eq(c:weapons("session")[3].hits,3)
end)

test("weapon timing excludes swaps, long pauses, clock reversals and unknown hit amounts",function()
  local c=Combat.new()
  local strike=swing.." The swing is a good blow to the head for 6 damage!"
  c:line(strike,5); c:line(strike,20); c:line(strike,19)
  c:line("You claw at the guard! The attack misses.",21)
  c:line(swing.." "..hit,23); c:line(strike,27)
  local row=c:weapons("session")[2]
  eq(row.hits,5); eq(row.measured,4); eq(row.seconds,nil)
  c:line(swing.." The swing misses.",30); c:line(strike,34)
  row=c:weapons("session")[2]
  eq(row.timedDamage,6); eq(row.seconds,7); eq(row.timedHits,1)
  c:line("You must retreat to that target.",35); c:line(strike,38)
  c:line("You attack your opponent at the head! The attack misses.",40)
  eq(#c:weapons("session"),2); eq(c:weapons("session")[2].seconds,7)
end)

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
  e:line(incoming)
  local f=e:line("The swing fumbles!")
  eq(f.takenFumbles,1); eq(f.fumbles,nil); eq(f.takenMisses,nil)
  eq(e:line("The swing fumbles!"),nil)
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
    "The shot misses.","The wolf takes 1 point of slash damage!",">"}) do
    e:line(swing); eq(e:line(s),nil); eq(e:line(hit),nil)
  end
  e:line(swing)
  local personal=e:line("Your head takes 4 points of slash damage!")
  eq(personal.takenDamage,4); eq(personal.takenHits,nil); eq(personal.damage,nil)
  eq(personal.hits,nil); eq(e:line(hit),nil)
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

test("personal notices measure damage without inventing an attack",function()
  local e=Combat.new()
  local line="Your torso takes 9 points of slash damage!"
  local r=e:line("\27[32m> "..line.."\27[0m")
  eq(r.takenDamage,9); eq(r.takenPeak,9); eq(r.takenAmounts,1); eq(r.takenHits,nil)
  eq(r.locations.torso,9); eq(r.types.slash,9)
  local b=e:line(line.." "..line.." Your left arm takes 1 point of impact damage!")
  eq(b.takenDamage,19); eq(b.takenAmounts,3); eq(b.takenPeak,9); eq(b.takenHits,nil)
  eq(b.locations.torso,18); eq(b.locations["left arm"],1)
  eq(b.types.slash,18); eq(b.types.impact,1)
  eq(e:line("The attack misses."),nil)
end)

test("shields count one defense per notice and only a total block misses",function()
  local e=Combat.new()
  local first="The attack is a strong blow to the torso, but is "
  local last=" by your wooden shield!"
  for _,action in ipairs({"deflected","blocked","stopped","parried"}) do
    e:line(incoming)
    local full=e:line(first.."totally "..action..last)
    eq(full.shieldFull,1); eq(full.takenMisses,1); eq(full.takenHits,nil)
    eq(full.shieldPartial,nil); eq(e:line("The attack misses."),nil)
    for _,degree in ipairs({"barely","partially","almost completely"}) do
      local partial=e:line(incoming.." "..first..degree.." "..action..last)
      eq(partial.shieldPartial,1); eq(partial.takenHits,1); eq(partial.takenMisses,nil)
      eq(partial.shieldFull,nil)
      local n=e:line("Your torso takes 2 points of slash damage!")
      eq(n.takenHits,nil); eq(n.takenDamage,2)
    end
  end
  local solo=e:line(first.."totally blocked"..last)
  eq(solo.shieldFull,1); eq(solo.takenMisses,nil)
  local bundle=e:line(first.."barely blocked"..last.." Your torso takes 3 points of slash damage!")
  eq(bundle.shieldPartial,1); eq(bundle.takenDamage,3); eq(bundle.takenHits,nil)
  eq(e:line(first.."totally deflected by the guard's shield!"),nil)
end)

test("armor counts pieces and excludes none while preserving a delayed hit",function()
  local e=Combat.new()
  e:line(incoming); eq(e:line(hit).takenHits,1)
  eq(e:line("Your leg guard absorbs none of the damage."),nil)
  local armor=e:line("Your steel armor absorbs about half of the damage! "..
    "Your natural protection absorbs a bit of the damage.")
  eq(armor.absorbedPartial,2); eq(armor.takenHits,nil); eq(armor.absorbedFull,nil)
  local n=e:line("Your left leg takes 4 points of impale damage!")
  eq(n.takenHits,nil); eq(n.takenAmounts,1); eq(n.types.impale,4)
  local full=e:line("Your helmet absorbs all of the damage!")
  eq(full.absorbedFull,1); eq(full.takenAmounts,nil); eq(full.takenMisses,nil)
  for _,degree in ipairs({"some","most","nearly all"}) do
    eq(e:line("Your armor absorbs "..degree.." of the damage.").absorbedPartial,1)
  end
end)

test("peak is the maximum measurement and an inline hit is counted once",function()
  local e=Combat.new()
  local r=e:line(swing.." "..hit.." "..damage.." The swing is a good blow to the head for 3 damage!")
  eq(r.hits,2); eq(r.damagingHits,2); eq(r.damage,10); eq(r.peakDamage,7)
  local x=e:line(incoming.." The swing is a good blow to the head for 8 points of burn damage!")
  eq(x.takenHits,1); eq(x.takenPeak,8); eq(x.locations.head,8); eq(x.types.burn,8)
  eq(e:line("Your head takes 8 points of burn damage!"),nil)
  local z=e:line("Your head takes 0 points of burn damage!")
  eq(z.takenAmounts,1); eq(z.takenPeak,0); eq(z.takenHits,nil)
end)

test("only fixed keys reach breakdowns and unsafe or unrelated amounts are ignored",function()
  local e=Combat.new()
  eq(table.concat(Combat.locations,","),"head,torso,left arm,right arm,left leg,right leg,left rear leg,right rear leg")
  eq(table.concat(Combat.types,","),"slash,impact,impale,burn,crushing")
  for _,part in ipairs(Combat.locations) do
    local r=e:line("Your "..part.." takes 1 point of crushing damage!")
    eq(r.locations[part],1); eq(r.types.crushing,1)
  end
  local unknown=e:line("Your torso takes 2 points of frost damage!")
  eq(unknown.takenDamage,2); eq(unknown.types,nil)
  local huge=string.rep("9",400)
  local personal="Your head takes 8 points of burn damage!"
  for _,line in ipairs({"[OOC] "..personal,'A guard says, "'..personal..'"',"The sign reads "..personal,
    "Your companion's head takes 2 points of impact damage!","Your helmet takes 5 points of burn damage!",
    "Your companion's armor absorbs all of the damage!",
    "The guard's armor absorbs all of the damage!","Your head takes "..huge.." points of burn damage!",
    swing.." The guard takes "..huge.." points of impact damage!",
    swing.." The swing is a good blow to the head for "..huge.." damage!"}) do
    eq(e:line(line),nil)
  end
end)

test("shield percentage counts contacts once including total blocks, never ordinary misses or damage repeats",function()
  local e=Combat.new()
  local full="The attack is a good blow to the torso, but is totally parried by your bone shield!"
  local partial="The attack is a decent blow to the right leg, but is almost completely stopped by your light leather buckler!"
  local plain="The attack is a strong blow to the left arm."
  local r=e:line(incoming.." "..full.." "..partial.." "..plain.." The attack misses. The attack fumbles!")
  eq(r.shieldHits,3);eq(r.shieldFull,1);eq(r.shieldPartial,1)
  eq(r.takenHits,2);eq(r.takenMisses,2);eq(r.takenFumbles,1)
  eq(e:line("Your left arm takes 2 points of impact damage!").shieldHits,nil)
  eq(e:line(full).shieldHits,1)
  eq(e:line(partial.." Your right leg takes 2 points of slash damage!").shieldHits,1)
  eq(e:line(incoming.." The attack misses.").shieldHits,nil)
  eq(e:line(incoming.." The attack fumbles.").shieldHits,nil)
  local dagger=e:line(incoming.." "..partial:gsub("light leather buckler","simple wooden parrying dagger"))
  eq(dagger.shieldHits,1);eq(dagger.shieldPartial,nil)
  eq(e:line(swing.." "..hit).shieldHits,nil)
  eq(e:line('Someone says, "'..partial..'"'),nil)
  for _,attack in ipairs({"The ghoul vomits bile at you!","The flesh-eating zombie grabs at you!",
      "The ice elemental breathes a blast of ice at you!"}) do
    e:line(attack);eq(e:line(plain).shieldHits,1)
    e:line(attack);eq(e:line("The attack misses.").shieldHits,nil)
  end
end)

test("personal crested knight's shields count without accepting another owner's equipment",function()
  local c=Combat.new()
  local line="The attack is a strong blow to the left leg, but is partially deflected by your "
  local item="coat of arms crested drathain knight's shield!"
  local r=c:line(line..item)
  eq(r.shieldHits,1);eq(r.shieldPartial,1);eq(r.shieldFull,nil)
  c:line(incoming)
  r=c:line((line..item):gsub("partially","totally"))
  eq(r.shieldHits,1);eq(r.shieldFull,1);eq(r.shieldPartial,nil)
  eq(c:line(line.."companion's shield!"),nil)
  eq(c:line(line.."companion's knight's shield!"),nil)
  eq(c:line('A guard says, "'..line..item..'"'),nil)
  eq(c:line(line:gsub("by your","by his")..item),nil)
end)

test("legacy staff defense requires a nearby personal block percentage exactly once",function()
  local c=Combat.new()
  local line="The attack is a good blow to the left leg, but stopped by your coat of arms crested drathain knight's shield"
  local calculation="[New Use Calc : Att Or 247 Targ Dr 55 Base Use 1 New Use 0]"
  local percent="[Dodge: 95% (no), Parry: 17% (yes)  Blocked: 100%]"
  eq(c:line(percent,5),nil)
  for _,cut in ipairs({" Base"," Base Use 1 New"," Base Use 1 New Use"}) do
    local at=assert(calculation:find(cut,1,true))+#cut
    eq(c:line(line..calculation:sub(1,at-1),5),nil)
    eq(c:line(calculation:sub(at),5),nil)
    eq(c:line(calculation,5),nil)
    local e=c:line(percent,5)
    eq(e.shieldHits,1);eq(e.shieldFull,1);eq(e.shieldPartial,nil)
    eq(c:line(percent,5),nil)
  end
  c:line(line..calculation,10)
  eq(c:line(percent,20),nil)
  c:line(line..calculation,21)
  c:line("The swing misses.",21)
  eq(c:line(percent,21),nil)
  c:line(line:gsub("knight's shield","parrying dagger")..calculation,22)
  eq(c:line(percent,22),nil)
  c:line(line..calculation,23)
  eq(c:line((percent:gsub("100","0")),23),nil)
  c:line(line..calculation,24)
  local part=c:line((percent:gsub("100","65")),24)
  eq(part.shieldPartial,1);eq(part.shieldHits,1)
end)
