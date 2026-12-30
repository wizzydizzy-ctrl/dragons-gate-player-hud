local Repairs=require("repairs")
local Server=require("server_time")
local line="Server local time is: Sat Dec 26 04:56:38 2026 PST."
local wood="The smithy accepts your 1gp+50sp and takes your simple wooden boomerang to repair it.  Return in 6 hours to pick it up."
local mail="The smithy accepts your 5gp+56sp and takes your leather mail to repair it.  Return in 21 hours to pick it up."
local function fixture()
  local f={now=200,room={num="10539",name="Academy Pawn"},files={}}
  function f:epoch() return self.now end
  function f:getGMCP() return {Room={Info=self.room}} end
  function f:readData(key) return self.files[key] or false end
  function f:writeData(key,old,bytes)
    if self:readData(key)~=old then return nil end
    self.files[key]=bytes; return true
  end
  local r=Repairs.new(f,f)
  r:start("Tester")
  return r,f
end
test("server TIME advances in real seconds, preserves good samples and ignores world time",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  eq(Server.format(r.clock:now()+13*3600),"Sat Dec 26 17:56:38 2026 PST")
  f.now=f.now+71
  for _,bad in ipairs({"Today is the 50th day of Rina in the year 362. The time is 17:53.",
      "Friend says, "..line,line:gsub("Sat Dec 26","Mon Feb 30"),(line:gsub("04:56","25:03"))}) do
    eq(r.clock:sync(bad),false)
  end
  eq(Server.format(r.clock:now()),"Sat Dec 26 04:57:49 2026 PST")
  assert(r.clock:sync("Server local time is: Fri Oct  9 04:24:27 2026 (pacific)."))
  eq(Server.format(r.clock:now()),"Fri Oct 9 04:24:27 2026 PDT")
end)
test("server pickup crosses daylight saving, midnight, leap day and year boundaries",function()
  local r=fixture()
  for _,pair in ipairs({
    {"Sun Mar 8 01:25:00 2026 PST","Sun Mar 8 03:25:00 2026 PDT"},
    {"Sun Nov 1 01:25:00 2026 PDT","Sun Nov 1 01:25:00 2026 PST"},
    {"Thu Dec 31 23:10:00 2026 PST","Fri Jan 1 00:10:00 2027 PST"},
    {"Mon Feb 28 23:59:59 2028 PST","Tue Feb 29 00:59:59 2028 PST"},
  }) do
    assert(r.clock:sync("Server local time is: "..pair[1].."."))
    eq(Server.format(r.clock:now()+3600),pair[2])
  end
end)
test("inventory condition recognizes damaged and broken gear independent of source",function()
  for _,name in ipairs({"A damaged leather mail","Some damaged gloves","A pair of heavily damaged boots"}) do
    eq(Repairs.condition(name),"damaged")
  end
  eq(Repairs.condition("An extremely rare ring"),nil)
  eq(Repairs.condition("A broken simple wooden boomerang"),"broken")
  eq(Repairs.condition("A sword of broken promises"),nil)
end)
test("repair receipts preserve the shop and timer through moves, restarts and character changes",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  f.now=f.now+22
  assert(r:onLine(wood))
  f.room={num=1633,name="The Hammer and Anvil"}
  assert(r:onLine(mail))
  eq(r.orders[1].room,10539);eq(r.orders[1].shop,"Academy Pawn")
  eq(Server.format(r.orders[1].due),"Sat Dec 26 10:57:00 2026 PST")
  eq(Server.format(r.orders[2].due),"Sun Dec 27 01:57:00 2026 PST")
  r:start("Other");eq(#r.orders,0)
  local reloaded=Repairs.new(f,f,r.clock)
  reloaded:start("Tester")
  eq(#reloaded.orders,2);eq(reloaded.orders[2].shop,"The Hammer and Anvil");eq(reloaded.orders[2].room,1633)
  eq(reloaded:collected(reloaded.orders[1]),false)
  f.now=f.now+21600
  assert(reloaded:tick());eq(reloaded.orders[1].ready,true);eq(reloaded.orders[2].ready,false)
  local old=reloaded.orders[1]
  assert(reloaded:collected(old));eq(reloaded:collected(old),false)
  r:start("Tester");eq(#r.orders,1);eq(r.orders[1].name,"leather mail")
end)
test("repair before first TIME rebases once from handoff, even across restart",function()
  local r,f=fixture()
  assert(r:onLine(wood));eq(r.orders[1].pending,true)
  f.now=f.now+60
  r=Repairs.new(f,f);r:start("Tester")
  assert(r.clock:sync(line));assert(r:tick(true))
  eq(Server.format(r.orders[1].due),"Sat Dec 26 10:55:38 2026 PST")
  assert(r.clock:sync("Server local time is: Sat Dec 26 05:05:00 2026 PST."))
  r:tick(true)
  r:reset();r:start("Tester")
  eq(r.orders[1].pending,false);eq(Server.format(r.orders[1].due),"Sat Dec 26 10:55:38 2026 PST")
end)
test("repair accepts wrapped and repeated receipts but ignores quotes, unrelated speech, refusals and stale fragments",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  for _,s in ipairs({"That thing is pretty badly damaged, it's going to cost 1gp+50sp to repair.",
      "This object is beyond repair!","Sorry, we don't repair things here.","Someone says, "..wood,
      "shop repair boom",wood:gsub("6 hours","0 hours"),wood:gsub("6 hours","5 rounds"),"The smithy accepts your 1gp and takes your mail"}) do
    assert(not r:onLine(s))
  end
  f.now=f.now+5
  assert(not r:onLine("to repair it. Return in 1 hour to pick it up."));eq(#r.orders,0)
  assert(not r:onLine("> \27[32mThe smithy accepts your 5sp and takes your leather mail to repair it.\27[0m"))
  f.now=f.now+2;f.room=nil
  assert(r:onLine("Return in 1 day, 1 hour and 2 mins to pick it up."))
  eq(Server.format(r.orders[1].due),"Sun Dec 27 05:58:43 2026 PST")
  eq(r.orders[1].room,10539)
  assert(r:onLine(mail));assert(r:onLine(mail));eq(#r.orders,3);eq(r.orders[1].room,0)
  f.now=f.now+21*3600;assert(r:tick());assert(r:collected(r.orders[2]));eq(#r.orders,2)
end)
test("repair never replaces altered storage",function()
  local r,f=fixture()
  f.files[r.leaf]="bad data"
  assert(r:onLine(mail));eq(f.files[r.leaf],"bad data");eq(r.unsaved,true)
  r:reset();r:start("Tester");eq(#r.orders,0);eq(r.unsaved,true)
  assert(r:onLine(wood));eq(f.files[r.leaf],"bad data")
end)

local claim="You can claim your leather mail in 1 hr, 57 mins, 58 secs."
test("shop claim restores an older repair, resyncs the same ticket and survives a restart",function()
  local r,f=fixture()
  f.room={num=1633,name="The Hammer and Anvil"}
  assert(r.clock:sync(line))
  assert(r:onLine(claim))
  local item=r.orders[1]
  eq(item.name,"leather mail");eq(item.room,1633);eq(item.shop,"The Hammer and Anvil")
  eq(Server.format(item.due),"Sat Dec 26 06:54:36 2026 PST")
  f.now=f.now+30
  r:onLine("You can claim your leather mail in 1 hr, 57 mins, 28 secs.")
  eq(#r.orders,1);eq(r.orders[1],item);eq(item.due,r.clock:now()+7048)
  assert(r:onLine("> You can claim your Leather Mail in 1 min, 2 secs."))
  eq(#r.orders,1);eq(item.due,r.clock:now()+62);eq(item.ready,false)
  r:start("Other");eq(#r.orders,0)
  r:start("Tester");eq(#r.orders,1);eq(r.orders[1].due,item.due)
  f.now=f.now+62;assert(r:tick());eq(r.orders[1].ready,true)
  assert(r:onLine(claim));eq(#r.orders,1);eq(r.orders[1].ready,false)
end)

test("shop claim corrects the closest matching receipt only at this shop and resorts pickups",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  assert(r:onLine(mail));local elsewhere=r.orders[1]
  f.room={num=1633,name="The Hammer and Anvil"}
  assert(r:onLine(wood))
  assert(r:onLine(mail))
  assert(r:onLine(mail:gsub("21 hours","3 hours")))
  local nearest=r.orders[1]
  assert(r:onLine(claim));eq(#r.orders,4);eq(r.orders[1],nearest)
  eq(nearest.due,r.clock:now()+7078);eq(elsewhere.due,r.clock:now()+21*3600)
  assert(r:onLine("You can claim your simple wooden boomerang in 17 secs."))
  eq(#r.orders,4);eq(r.orders[1].name,"simple wooden boomerang")
  eq(r.orders[2],nearest)
end)

test("shop claim handles a wrapped remaining time before TIME and rejects unrelated messages",function()
  local r,f=fixture()
  for _,s in ipairs({"shop claim","You step forward and speak with the proprietor...", "I don't see what you are referring to.",
      'A friend says, "'..claim..'"',"You can claim your leather mail in 1 hr, 4 hrs.",
      "You can claim your leather mail in 3 days, not now.","You can claim your leather mail in 5 turns."}) do
    assert(not r:onLine(s))
  end
  eq(#r.orders,0)
  assert(not r:onLine("[9006] 100/100 hp, 80/80 ftg >\27[32mYou can claim your leather mail in 1 day, 1 hr,\27[0m"))
  f.now=f.now+2;f.room={num=1234,name="Another shop"}
  assert(r:onLine("1 min, 1 sec."))
  eq(r.orders[1].room,10539);eq(r.orders[1].pending,true)
  f.now=f.now+15;assert(r.clock:sync(line));assert(r:tick(true))
  eq(r.orders[1].due,r.clock:now()+90061-17)
end)

test("repair recovery keeps both paid orders through a failed write and character change",function()
  local r,f=fixture()
  assert(r.clock:sync(line));assert(r:onLine(mail))
  local write=f.writeData
  f.writeData=function() return nil end
  assert(r:onLine(wood))
  eq(r.unsaved,true)
  r:start("Other")
  eq(#r.orders,0);eq(#r:pendingFor("tester"),2)
  f.writeData=write
  assert(r:retry())
  eq(r:pendingFor("tester"),nil)
  r:start("Tester");eq(#r.orders,2);eq(r.history.count,2)
  eq(r.history.spent,706)
end)
test("a temporary repair read fault preserves fees and treats a claim as a correction",function()
  local r,f=fixture()
  assert(r.clock:sync(line));assert(r:onLine(mail))
  local read=f.readData
  f.readData=function() return nil end
  r:reset();r:start("Tester")
  assert(r:onLine("You can claim your leather mail in 20 hours."))
  assert(r:onLine(wood))
  f.readData=read
  assert(r:retry())
  r:reset();r:start("Tester")
  eq(#r.orders,2);eq(r.history.spent,706)
  eq(r.orders[2].fee,556)
end)

local proprietor="You step forward and speak with the proprietor..."
local collectedMail="You claim your leather mail."
test("only a completed pickup at the original room clears a due reminder and persists without changing fees",function()
  local r,f=fixture()
  assert(r.clock:sync(line));assert(r:onLine(mail))
  local ticket=r.orders[1]
  f.now=f.now+21*3600-1
  assert(not r:onLine(collectedMail));eq(#r.orders,1)
  f.now=f.now+1
  for _,msg in ipairs({"shop claim","You have nothing waiting to be claimed at this shop.",
      "You claim your mail.","You claim your leather mail sleeves.","You pick up a leather mail.",
      "You claim your leather mail!","You claim your leather mail. More text.",
      'A friend says, "You claim your leather mail."',"[GM] Friend: "..collectedMail,
      "[123] 10/10 hp, 20/20 ftg >"..collectedMail}) do
    assert(not r:onLine(msg));eq(r.orders[1],ticket)
  end
  f.room.num=76
  assert(not r:onLine(collectedMail))
  f.room.num=nil
  assert(not r:onLine(collectedMail))
  f.room.num=10539
  eq(ticket.ready,false)
  assert(r:onLine("[10539] 10/10 hp, 20/20 ftg >\27[32mYou claim your Leather Mail.\27[0m"))
  eq(#r.orders,0);eq(r:collected(ticket),false)
  r:reset();r:start("Tester")
  eq(#r.orders,0);eq(r.history.count,1);eq(r.history.spent,556);eq(r.history.items["leather mail"],1)
end)

test("two identical pickups between wait messages leave the correct copies and unrelated shops alone",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  assert(r:onLine(mail));local elsewhere=r.orders[1]
  f.room={num=1633,name="The Hammer and Anvil"}
  for _,hours in ipairs({19,20,22,39}) do assert(r:onLine((mail:gsub("21 hours",hours.." hours")))) end
  f.now=f.now+21*3600
  local first,second,near,far=r.orders[1],r.orders[2],r.orders[4],r.orders[5]
  r:onLine(proprietor);r:onLine("")
  assert(r:onLine("You can claim your leather mail in 18 hrs, 9 mins, 45 secs."))
  assert(r:onLine(collectedMail));eq(r:has(first),false);eq(r:has(second),true)
  assert(r:onLine(collectedMail));eq(r:has(second),false)
  assert(r:onLine("You can claim your leather mail in 1 hr, 26 mins, 58 secs."))
  eq(#r.orders,3);eq(r.orders[1],elsewhere);eq(r.orders[2],near);eq(r.orders[3],far)
  assert(not r:onLine(collectedMail));eq(#r.orders,3)
  eq(r.history.count,5);eq(r.history.spent,5*556)
end)

test("each row of a shop report tracks a different copy even when estimates nearly coincide",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  assert(r:onLine(mail)); f.now=f.now+21*3600
  for pass=1,2 do
    r:onLine(proprietor);r:onLine("")
    r:onLine("You can claim your leather mail in 18 hrs, 2 mins, 10 secs.")
    r:onLine("You can claim your leather mail in 18 hrs, 2 mins, 11 secs.")
    if pass==1 then assert(r:onLine(collectedMail)) end
    r:onLine(">")
    eq(#r.orders,2);eq(r.orders[2].due-r.orders[1].due,1)
    eq(r.history.count,1)
  end
end)

test("unknown locations, moving during a reply and missing TIME never clear an unrelated shop",function()
  local r,f=fixture()
  local shop=f.room
  assert(r:onLine(mail));f.now=f.now+21*3600
  assert(not r:onLine(collectedMail))
  f.room=nil;assert(r:onLine(mail));f.now=f.now+21*3600
  assert(r.clock:sync(line));assert(r:tick(true))
  assert(not r:onLine(collectedMail));eq(#r.orders,2)
  r:onLine(proprietor);f.room=shop;assert(not r:onLine(collectedMail))
  r:onLine(">")
  r:onLine("You claim your leather")
  f.room={num=941,name=shop.name}
  assert(not r:onLine("mail."));eq(#r.orders,2)
  f.room=shop;r:onLine("You claim your leather");f.now=f.now+4
  assert(not r:onLine("mail."));eq(#r.orders,2)
  r:onLine("> You claim your leather");assert(r:onLine("mail."));eq(#r.orders,1)
  eq(r.orders[1].room,0); assert(not r:onLine(collectedMail))
end)

test("a pickup is scoped to the active character and a failed save retries on character change",function()
  local r,f=fixture()
  assert(r.clock:sync(line));assert(r:onLine(mail));r:start("Other");assert(r:onLine(mail))
  f.now=f.now+21*3600
  local write=f.writeData
  f.writeData=function() return nil end
  assert(r:onLine(collectedMail));eq(r.unsaved,true);eq(#r.orders,0)
  r:start("Tester");eq(#r.orders,1);eq(#r:pendingFor("other"),0)
  f.writeData=write;assert(r:retry())
  r:start("Other");eq(#r.orders,0);eq(r.history.count,1)
  r:start("Tester");eq(#r.orders,1)
end)

test("four ready leather mails clear in receipt order one confirmation at a time, even across restarts",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  for fee,hours in ipairs({4,3,2,1}) do
    assert(r:onLine(("The smithy accepts your %dsp and takes your leather mail to repair it. Return in %d hours to pick it up."):format(fee,hours)))
    f.now=f.now+1
  end
  f.now=f.now+4*3600
  r:reset();r:start("Tester")
  eq(#r.orders,4);eq(r.orders[1].fee,4);eq(r.orders[4].fee,1)
  r:onLine(proprietor)
  assert(r:onLine(collectedMail));eq(#r.orders,3);eq(r.orders[3].fee,2)
  assert(r:onLine(collectedMail));eq(#r.orders,2)
  r:reset();r:start("Tester")
  eq(#r.orders,2);eq(r.orders[1].fee,4);eq(r.orders[2].fee,3)
  eq(r.history.count,4);eq(r.history.spent,10)
  assert(r:onLine(collectedMail));eq(#r.orders,1);eq(r.orders[1].fee,4)
end)

test("older unfinished mail stays put and a new ticket after removal is last even with tied times",function()
  local r,f=fixture()
  assert(r.clock:sync(line));assert(r:onLine(mail))
  for fee=1,3 do
    assert(r:onLine(("The smithy accepts your %dsp and takes your leather mail to repair it. Return in 1 sec to pick it up."):format(fee)))
  end
  f.now=f.now+2
  assert(r:onLine(collectedMail));eq(r.orders[1].fee,2)
  assert(r:onLine("The smithy accepts your 4sp and takes your leather mail to repair it. Return in 1 sec to pick it up."))
  f.now=f.now+1
  assert(r:onLine(collectedMail));assert(r:onLine(collectedMail))
  eq(#r.orders,2);eq(r.orders[1].fee,4);eq(r.orders[2].fee,556)
  assert(r:onLine(collectedMail));assert(not r:onLine(collectedMail))
  eq(#r.orders,1);eq(r.orders[1].fee,556)
end)

local emptyShop="You have nothing waiting to be claimed at this shop."
test("a confirmed empty shop clears this character's ready and future tickets here only",function()
  local r,f=fixture()
  assert(r.clock:sync(line))
  f.room={num=1633,name="The Hammer and Anvil"}
  assert(r:onLine(mail));r:start("Other");assert(r:onLine(mail));r:start("Tester")
  f.now=f.now+21*3600
  assert(r:onLine(mail))
  r:onLine(proprietor)
  assert(r:onLine("You can claim your copper armor in 1 day, 5 hrs, 59 mins, 53 secs."))
  f.room.num=83;assert(r:onLine(wood));local elsewhere=r.orders[2]
  f.room.num=1633;eq(#r.orders,4)
  local writes,write=0,f.writeData
  function f:writeData(...) writes=writes+1;return write(self,...) end
  r:onLine(">shop claim");r:onLine(proprietor);r:onLine("")
  assert(r:onLine(emptyShop));eq(#r.orders,1);eq(r.orders[1],elsewhere);eq(writes,1)
  r:onLine(proprietor);assert(not r:onLine(emptyShop));eq(writes,1)
  f.now=f.now+21600;assert(r:tick());assert(elsewhere.ready)
  r:start("Other");eq(#r.orders,1);eq(r.orders[1].room,1633)
  r:start("Tester");eq(#r.orders,1);eq(r.orders[1].room,83)
  eq(r.history.spent,1262);eq(r.history.count,3);eq(r.history.items["leather mail"],2)
end)

test("empty confirmation accepts wrapped text and a matching prompt without TIME",function()
  local r,f=fixture()
  assert(r:onLine(mail));assert(r.orders[1].pending)
  f.room.num=nil;assert(r:onLine(wood));f.room.num=10539
  r:onLine("[10539] 10/10 hp, 20/20 ftg >"..proprietor);r:onLine(" ")
  r:onLine("> \27[32mYou have nothing waiting to be\27[0m")
  assert(r:onLine("  claimed at this shop."))
  eq(#r.orders,1);eq(r.orders[1].room,0);eq(r.history.spent,706)
  r:reset();r:start("Tester");eq(#r.orders,1);eq(r.orders[1].room,0)
end)

test("empty shop requires a fresh unambiguous reply for the same room",function()
  local r,f=fixture()
  assert(r:onLine(mail))
  for _,s in ipairs({"There is no shop here!", "Sorry, we don't repair things here.",
    "You need to unready that item so I can look at it.","This object is beyond repair!",
    "You have nothing waiting to be claimed at this shop. Later.", ">", "A friend says, "..emptyShop,
    "[GM] Someone: "..emptyShop, "[999] 10/10 hp, 20/20 ftg >"..emptyShop,
    "You can claim your leather mail in 9 hrs, 8 mins, 43 secs.","You claim your bone shield."}) do
    r:onLine(proprietor);r:onLine(s);assert(not r:onLine(emptyShop));eq(#r.orders,1)
  end
  r:onLine(proprietor);f.now=f.now+4;assert(not r:onLine(emptyShop))
  r:onLine("[999] 10/10 hp, 20/20 ftg >"..proprietor);assert(not r:onLine(emptyShop))
  f.room.num=55;r:onLine(proprietor);f.room.num=10539;assert(not r:onLine(emptyShop))
  f.room.num=nil;r:onLine(proprietor);assert(not r:onLine(emptyShop))
  f.room.num=10539;r:onLine(proprietor);r:onLine("You have nothing waiting")
  f.room.num=66;assert(not r:onLine("to be claimed at this shop."))
  f.room.num=10539;r:onLine(proprietor);r:start("Other");assert(r:onLine(wood))
  assert(not r:onLine(emptyShop));eq(#r.orders,1);r:start("Tester");eq(#r.orders,1)
end)

test("empty shop survives write retries and a temporary read fault without losing later handoffs",function()
  local r,f=fixture()
  assert(r:onLine(mail));local write=f.writeData
  f.writeData=function() return nil end
  r:onLine(proprietor);assert(r:onLine(emptyShop));assert(r.unsaved);eq(#r.orders,0)
  r:start("Other");f.writeData=write;assert(r:retry())
  r:start("Tester");eq(#r.orders,0);eq(r.history.spent,556)
  assert(r:onLine(mail));f.room.num=33;assert(r:onLine(mail));f.room.num=10539
  r:reset();local read=f.readData; f.readData=function() return nil end
  r:start("Tester");r:onLine(proprietor);r:onLine(emptyShop);assert(r:onLine(wood))
  r:start("Other");f.readData=read;assert(r:retry());r:start("Tester")
  eq(#r.orders,2);eq(r.orders[1].name,"simple wooden boomerang");eq(r.orders[2].room,33)
  eq(r.history.spent,1818);eq(r.history.count,4)
end)

test("an empty-shop correction survives a deferred merge when the saved list is full",function()
  local r,f=fixture()
  local data="1798289798\t10539\tAcademy Pawn\tleather mail\n"..("1798289798\t88\tOther Shop\tbone shield\n"):rep(255)
  f.files[r.leaf]="DGHUD-Repairs-1\t"..require("character_storage").checksum(r.leaf.."\n"..data).."\n"..data
  local read=f.readData; f.readData=function() return nil end
  r:reset();r:start("Tester");r:onLine(proprietor);r:onLine(emptyShop)
  assert(r:onLine(wood));f.room.num=92;assert(r:onLine(mail))
  f.readData=read;assert(not r:retry());assert(r.unsaved)
  r:onLine(proprietor);assert(r:onLine(emptyShop));assert(r:retry())
  r:reset();r:start("Tester");eq(#r.orders,256);eq(r.history.count,2)
  for _,order in ipairs(r.orders) do assert(order.name~="leather mail") end
end)
