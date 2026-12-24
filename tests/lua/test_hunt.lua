local Insights=require("character_insights")
local Hunt=require("hunt")
local function tracker(token)
  local clock={now=1000}
  local h=Insights.new({fs={},home="/profiles/test",handoff=token,clock=function() return clock.now end})
  h:start("Tester")
  local function data() return h:snapshot().hunt end
  return h,data,clock
end
local function lines(h,...)
  for i=1,select("#",...) do h:onLine((select(i,...))) end
end
local ork="The ork scrabbles at the ground and squeals before becoming still."
local swing="You swing your damaged bronze saber at the ork!"
local hit="The swing is a strong blow to the torso."
local silver="You pick up 19 silver coins."

test("hunt defaults off, counts only active time and resets independently",function()
  local h,data,clock=tracker()
  eq(data().running,false)
  lines(h,silver,swing,hit,ork)
  clock.now=1050; assert(h:controlHunt("on"))
  lines(h,silver,swing,hit,ork)
  clock.now=1080; assert(h:controlHunt("on"))
  eq(data().seconds,30);eq(data().silver,19);eq(data().kills,1)
  assert(h:restartPractice());eq(data().hits,1)
  clock.now=1090; assert(h:controlHunt("off"))
  clock.now=1190;lines(h,silver,swing,hit,ork)
  eq(data().seconds,40);eq(data().hits,1);eq(data().silver,19)
  assert(h:controlHunt("on"));clock.now=1200;eq(data().seconds,50)
  assert(h:controlHunt("reset"));eq(data().running,true);eq(data().kills,0)
  eq(data().silver,0);eq(data().seconds,0);eq(next(data().targets),nil)
  eq(h:snapshot().practice.session.hits,3)
  clock.now=1210;eq(data().seconds,10)
  assert(h:controlHunt("off"));assert(h:controlHunt("reset"));eq(data().running,false)
  eq(h:controlHunt("oops"),nil)
end)

test("hunt handoff preserves counters once, drops pending events and isolates characters",function()
  local h,data,t=tracker()
  h:controlHunt("on");lines(h,silver,swing,hit,ork,swing,hit)
  t.now=1010
  local token=h:handoff()
  h:stop()
  local fresh,report,clock=tracker(token)
  eq(report().running,true);eq(report().seconds,10);eq(report().silver,19)
  lines(fresh,ork);eq(report().kills,1)
  local copy=report();copy.targets.ork=45;eq(report().targets.ork,1)
  lines(h,silver);eq(report().silver,19)
  fresh:start("Tester");eq(report().silver,19)
  clock.now=1010;fresh:stop();clock.now=1100
  eq(report().seconds,20);eq(report().running,false)
  eq(fresh:controlHunt("on"),nil)
  fresh:start("Someone");eq(report().silver,0);eq(report().seconds,0);eq(report().running,false)
  local _,other=tracker(token);eq(other().silver,0)
end)

test("hunt only counts actual proceeds once, with mixed coin types and duplicates",function()
  local h,data=tracker()
  h:controlHunt("on")
  lines(h,"You find its silver coins.","You find its gold coin.","You strip the ork's body.",
    "You have 59 silver pieces and 0 gold pieces.","You withdraw 100 silver coins.",
    "You receive 8 silver coins.","Someone picks up 4 gold coins.",'Someone says, "You pick up 1 gold coin."',
    "[GM] Someone: You pick up 18 gold coins.","You pick up -7 silver coins.",
    "You pick up 999999999999 gold coins.","You pick up 0 silver coins.",
    "You pick up 9 silver coins. You pick up 1 gold coin.","You pick up 1 gold coin.\nOther text")
  eq(data().loot,1);eq(data().kills,0);eq(data().silver,0);eq(data().gold,0)
  lines(h,"\7You pick up 1 gold coin.",silver,silver,"\27[33m[11] 12/20 hp, 3/8 ftg >You pick up 1 silver coin.\27[0m",
    ">You pick up 3 gold coins.")
  eq(data().silver,39);eq(data().gold,4);eq(data().bagSilver,0)
end)

test("hunt tracks only newly collected bags, including late and broken containers",function()
  local h,data=tracker()
  local pickup="You pick up a closed patched pouch."
  local remove="You remove 43 silver coins from your open patched pouch."
  lines(h,pickup);h:controlHunt("on")
  lines(h,remove,pickup,"You remove 78 silver coins from your open leather pouch.")
  for i=1,600 do lines(h,"You look around.") end
  lines(h,remove,remove,"You remove 1 gold coin from your open patched pouch.")
  eq(data().gold,1);eq(data().bagGold,1);eq(data().silver,43);eq(data().bagSilver,43)
  lines(h,pickup,"You remove 29 silver coins from your broken patched pouch.",
    "You pick up a closed gold-trimmed doeskin pouch.","You remove 4 silver coins from your open gold-trimmed doeskin pouch.")
  eq(data().silver,76);eq(data().bagSilver,76)
  lines(h,pickup,"You drop a closed patched pouch.",remove)
  eq(data().silver,76)
  lines(h,pickup);h:controlHunt("off");h:controlHunt("on");lines(h,remove)
  eq(data().silver,76)
  lines(h,pickup);h:controlHunt("reset");lines(h,remove)
  eq(data().silver,0)
end)

test("hunt matches targeted death messages and upgrades a subsequent confirmation",function()
  local h,data=tracker()
  h:controlHunt("on")
  lines(h,swing,"q c","attackmob","km","kill ork","[3 sec. delay]","look",hit,
    "    The ork is knocked back!","    It stumbles and falls down!","",ork,ork)
  eq(data().targets.ork,1);eq(data().inferred,1);eq(data().kills,1)
  eq(h:snapshot().session.kills,0)
  lines(h,"You have slain the ork!")
  eq(data().inferred,0);eq(data().kills,1)
  lines(h,swing,hit,"You have killed the ork!",ork)
  eq(data().kills,2);eq(data().inferred,0)
  lines(h,"You try to bite the 2nd ork!","The attack is a well-delivered gouge to the right leg.",
    (ork:gsub("The ork","The 2nd ork")))
  eq(data().kills,3);eq(data().targets.ork,3);eq(data().inferred,1)
  lines(h,"You have killed Someone!","You have killed yourself!")
  eq(data().kills,4);eq(data().targets.other,1);eq(data().targets.someone,nil)
  lines(h,"\7You call out the name of your deity and point to the skeleton!","",
    "The skeleton writhes in great agony and is turned to dust!")
  eq(data().kills,5);eq(data().targets.skeleton,1)
end)

test("hunt rejects unrelated, stale, cross-room, unowned and paused kills",function()
  local h,data,t=tracker()
  h:controlHunt("on")
  lines(h,ork,"But the ork is dead!","You strip the ork's body.",
    "With a crash, everything it was carrying falls to the ground before you.",
    swing,"The swing misses.",ork,swing,hit,"Another hunter swings a sword at the ork!",ork,
    swing,hit,"The skeleton falls apart.",ork,swing,hit,">",ork,
    swing,hit,"[GM] Someone: "..ork,ork,swing,hit)
  t.now=t.now+4;lines(h,ork,swing,hit)
  h:onRoom({num="122"});h:onRoom(122);lines(h,ork,swing,hit)
  h:controlHunt("off");h:controlHunt("on");lines(h,ork)
  eq(data().kills,0);eq(data().rooms,1);eq(data().misses,1)
  lines(h,swing,hit);h:controlHunt("reset");lines(h,ork);eq(data().kills,0)
end)

test("practice targets, personal damage, deaths and healing stay separate",function()
  local h,data=tracker()
  h:controlHunt("on")
  lines(h,"You claw at the practice target!","The attack is a strong slash to the head.",
    "The practice target falls into several pieces.","Your torso takes 5 points of impact damage!",
    "You die!","You are dead!","You tend your wounds.","You feel a little better.",
    "You place your hands upon your chest and pray for a moment.",
    "You feel the healing power of your deity channel through you!","You suddenly feel better.")
  eq(data().practiceTargets,1);eq(data().kills,0);eq(data().hits,1)
  eq(data().takenDamage,5);eq(data().deaths,1);eq(data().aidSuccess,1);eq(data().handsSuccess,1)
end)

test("hunt requires the complete wrapped academy message and a matching ordinal",function()
  local h,data=tracker()
  h:controlHunt("on")
  local attack="You swing your sword at the academy bully!"
  local death="The academy bully glares and lunges at you as he suddenly falls to the ground in a heap, but he departs to the House of the Dead before you can "
  lines(h,attack,hit,death,"An unrelated message.","torment his ghost.")
  eq(data().kills,0)
  lines(h,attack,hit,death,"torment his ghost.")
  eq(data().kills,1);eq(data().targets["academy bully"],1)
  lines(h,"You swing your sword at the 2nd ork!",hit,ork)
  eq(data().kills,1)
end)

test("hunt keeps the exact numbered enemy through knockback, damage and death",function()
  local h,data=tracker()
  h:controlHunt("on")
  local attack="You swing your sword at the 2nd ork!"
  local knock="The 2nd ork is knocked back!"
  local death="The 2nd ork scrabbles at the ground and squeals before becoming still."
  lines(h,attack,hit,knock,death,"You strip the 2nd ork's body.")
  eq(data().kills,1);eq(data().inferred,1);eq(data().targets.ork,1);eq(data().loot,1)
  lines(h,"You have slain the 2nd ork!")
  eq(data().kills,1);eq(data().inferred,0)
  lines(h,attack,hit,"The 1st ork is knocked back!",death,
    attack,hit,knock,ork,attack,hit,"The 3rd ork's torso takes 8 points of damage!",death,
    attack,hit,"The webs entangling the 1st ork suddenly fade away!",death)
  eq(data().kills,1)
  lines(h,attack,hit,"The 2nd ork's torso takes 8 points of damage!",knock,
    "The webs entangling the 2nd ork suddenly fade away!",death,
    "You call out the name of your deity and point to the 3rd skeleton!",
    "The 3rd skeleton writhes in great agony and is turned to dust!")
  eq(data().kills,3);eq(data().targets.ork,2);eq(data().targets.skeleton,1)
end)

test("late confirmations reconcile exact enemies without losing the new hit",function()
  local h,data,clock=tracker()
  h:controlHunt("on")
  local attack="You swing your sword at the 2nd ork!"
  local death="The 2nd ork scrabbles at the ground and squeals before becoming still."
  lines(h,swing,hit,ork,attack,hit,"You have killed the ork!",death)
  eq(data().kills,2);eq(data().inferred,1)
  lines(h,"You swing your sword at the skeleton!",hit,"The skeleton falls apart.")
  clock.now=clock.now+4
  lines(h,"You have slain the skeleton!","You have killed the 2nd ork!",
    "You have slain the ork!","You have slain the 2nd ork!")
  eq(data().kills,3);eq(data().inferred,0);eq(data().targets.ork,2)
  lines(h,swing,hit,"You have slain the ork!",ork)
  eq(data().kills,4)
end)

test("confirmations consume separate same-name estimates and expire locally",function()
  local h,data,clock=tracker()
  h:controlHunt("on")
  local confirm="You have killed the ork!"
  lines(h,swing,hit,ork,swing,hit,ork,confirm)
  eq(data().kills,2);eq(data().inferred,1)
  lines(h,confirm,confirm)
  eq(data().kills,2);eq(data().inferred,0)
  clock.now=clock.now+7;lines(h,confirm);eq(data().kills,3)
  h:onRoom({num=12});lines(h,confirm);eq(data().kills,4)
  h:controlHunt("off");h:controlHunt("on");lines(h,confirm);eq(data().kills,5)
  for i=1,25 do lines(h,"") end
  lines(h,confirm);eq(data().kills,6)
  h:controlHunt("reset");lines(h,confirm);eq(data().kills,1)
end)

test("delayed confirmations survive a switch back to an identical target",function()
  local h,data=tracker()
  h:controlHunt("on")
  lines(h,swing,hit,ork,"You swing your sword at the skeleton!",hit,"The skeleton falls apart.",
    swing,hit,"You have slain the ork!")
  eq(data().kills,2);eq(data().inferred,1)
  lines(h,"You have slain the skeleton!",ork,"You have killed the ork!")
  eq(data().kills,3);eq(data().targets.ork,2);eq(data().inferred,0)
end)

test("late confirmations match before grouping unknown creatures and exclude practice targets",function()
  local h,data=tracker()
  h:controlHunt("on")
  lines(h,"You claw at the practice target!","The attack is a strong slash to the head.",
    "The practice target falls into several pieces.",
    "You swing your sword at the cave crab!",hit,"The cave crab dies.",
    "You have slain the practice target!","You have slain the cave bat!")
  eq(data().practiceTargets,1);eq(data().inferred,1);eq(data().kills,2)
  lines(h,"You have slain the cave crab!")
  eq(data().inferred,0);eq(data().targets.other,2);eq(data().targets["cave crab"],nil)
end)

test("hunt start room survives travel, pauses and reload, reset captures the current room",function()
  local h=Hunt.new()
  h:location("42","  The  King's Road  ")
  eq(h:snapshot().startRoom,0)
  h:control("on")
  h:location(44,"North Gate");h:room()
  h:control("off");h:location(45,"Market");h:control("on")
  local copy=Hunt.new(h:snapshot())
  copy:location(46,"East Gate")
  eq(copy:snapshot().startRoom,42);eq(copy:snapshot().startName,"The King's Road")
  copy:location(46,nil)
  copy:control("reset");eq(copy:snapshot().startRoom,46);eq(copy:snapshot().startName,"East Gate")
  copy:control("off");copy:control("reset");eq(copy:snapshot().startRoom,0)
  local fresh=Hunt.new({running=true,targets={}})
  fresh:location(0,"Wrong");fresh:location("bad","Wrong");fresh:location(53,nil)
  fresh:location(53,"Bridge");fresh:location(54,"Town")
  eq(fresh:snapshot().startName,"Bridge");eq(fresh:snapshot().startRoom,53)
end)

test("hunt receipts use silver equivalents and count only priced, active transactions",function()
  local h=Hunt.new()
  h:transaction("buy",1,1);h:control("on")
  h:transaction("buy",2,8);h:transaction("renew",0,15);h:transaction("sell",1,3)
  h:transaction("refusal",4,2);h:transaction("buy",nil,nil)
  h:transaction("sell",-1,99);h:transaction("buy",1,1.5);h:transaction("renew",0,math.huge)
  h:transaction("buy","5",1);h:transaction("sell",1e15,0)
  h:line("you pick up 1 gold coin.",1);h:line("you pick up 9 silver coins.",1)
  h:control("off");h:transaction("sell",1,5)
  local copy=Hunt.new(h:snapshot())
  local s=copy:snapshot()
  eq(s.spent,223);eq(s.sold,103);eq(s.gold,1);eq(s.silver,9);eq(s.net,-11)
  copy:control("reset")
  eq(copy:snapshot().sold,0);eq(copy:snapshot().spent,0);eq(copy:snapshot().net,0)
end)

test("hunt limits unclaimed bags, ignores deposits and never treats a decaying corpse as a kill",function()
  local h,data=tracker()
  h:controlHunt("on")
  lines(h,"You pick up a closed patched pouch.","You put 20 silver coins in your open patched pouch.",
    "You remove 20 silver coins from your open patched pouch.",swing,hit,"The ork turns to dust.")
  eq(data().silver,0);eq(data().kills,0)
  lines(h,"You pick up a closed patched pouch.")
  for i=1,100 do lines(h,"You pick up a closed spare bag.") end
  eq(#h.run.hunt.bags,64)
  lines(h,"You remove 20 silver coins from your open patched pouch.")
  eq(data().silver,0);eq(data().bags,nil);eq(data().pending,nil)
end)
