local Display=require("pinned_magic_display")
local Adapter=require("mudlet_adapter")
-- Sanitized physical lines from INFO MAGICK and INFO RUNESPELLS.
local elements="You have the following elemental runes available to you..."
local modifiers="You may use the following modifier runes upon them..."
local shapes="You may use them with the following shapes..."
local footer="See INFO RUNESPELLS for memorized corridors."
local force="   force       -  62 weaves remain"
local metal="   metal       -  59 weaves remain"
local travel="   translocation - 100 weaves remain"
local vigor="   vigor       -  51 weaves remain"
local restore="   restore     - 100 weaves remain"
local title="You have prepared the following corridors..."
local columns="Corridor   Name                 Name       Al #cast"
local fist="1          Force fist           (fist    )[N] 4"
local agility="2          Warrior's agility    (or      )[N] 4"
local globe="4          Righteous globe      (unnamed )[N] 1"
local strike="8          Dragon strike        (unnamed )[N] 1"
local prompt="[199] 301/301 hp, 173/173 ftg >"

-- Exercise the real guarded adapter against an in-memory main console.
local function fixture()
  local f={clock=100,owner="alpha",timers={},lines={},number=0,cursor=999,column=3,
    batches={},edits=0,config={runes={vigor=true},spells={["warrior's agility"]=true}}}
  function f:epoch() return self.clock end
  function f:schedule(delay,callback)
    eq(delay,0)
    self.timers[#self.timers+1]=callback
    return #self.timers
  end
  function f:cancelTimer(id) self.cancelled=id end
  function f:flush()
    local timers=self.timers
    self.timers={}
    for _,fn in ipairs(timers) do fn() end -- even cancelled callbacks may arrive
  end
  local api={
    getLines=function(n) return {f.lines[n]} end,
    getLineNumber=function() return f.cursor end,
    getColumnNumber=function() return f.column end,
    moveCursor=function(x,n) f.column=x; f.cursor=n; return true end,
    selectSection=function(start,length) eq(start,0); eq(length,#f.lines[f.cursor]); return true end,
    replace=function(text) f.lines[f.cursor]=text; f.edits=f.edits+1 end,
    setFgColor=function() end,deselect=function() end,
  }
  local native=Adapter.new()
  function f:replaceSkillOutput(rows)
    self.batches[#self.batches+1]=rows
    return native:replaceSkillOutput(rows,api)
  end
  f.d=Display.new(f,function() return f.config,f.owner end)
  function f:feed(...)
    for i=1,select("#",...) do
      local line=select(i,...)
      self.number=self.number+1
      self.lines[self.number]=line:gsub("\27%[[%d;]*m",""):gsub("\r$","")
      self.d:onLine(line,self.number)
    end
  end
  function f:magic() self:feed(elements,"",force..metal,travel..vigor,restore,"",modifiers) end
  function f:spells() self:feed(title,"",columns,fist,agility,"") end
  return f
end

test("pinned magic partitions individual rune cells in order and preserves the odd final row",function()
  for _,cmd in ipairs({"info mag","iNFO  MaGi","info magic"," INFO\tMAGICK "}) do
    local f=fixture(); f.config.runes={metal=true,restore=true}
    f.d:onOutgoing(cmd); f:magic()
    f:feed("","  small average","",shapes,"  armor  aura  blast",footer,">")
    eq(f.edits,0); f:flush()
    eq(#f.batches,1); eq(#f.batches[1],3); eq(f.edits,3)
    eq(f.lines[3],metal..restore); eq(f.lines[4],force..travel); eq(f.lines[5],vigor)
    eq(f.lines[1],elements); eq(f.lines[7],modifiers); eq(f.lines[9],"  small average")
    eq(f.lines[11],shapes); eq(f.lines[13],footer); eq(f.cursor,999); eq(f.column,3)
  end
end)

test("pinned magic preserves multiword names, hyphens, exact counts and one-column layouts",function()
  local f=fixture(); f.config.runes={["life force"]=true,["cure-all"]=true}
  f.d:onOutgoing("info magick")
  f:feed(elements,"   Force - 0 weaves remain","   Life Force - 1 weave remain",
    "\27[36m   cure-all - 200 weaves remain\27[0m\r",prompt)
  f:flush()
  eq(f.lines[2],"   Life Force - 1 weave remain"); eq(f.lines[3],"   cure-all - 200 weaves remain")
  eq(f.lines[4],"   Force - 0 weaves remain")
end)

test("pinned magic sorts spells by full name only with gaps and duplicate aliases intact",function()
  for _,word in ipairs({"rune","runes","runesp","runespe","runespel","runespell","RUNESPELLS"}) do
    local f=fixture(); f.config.spells["dragon strike"]=true; f.config.spells.fist=true
    f.d:onOutgoing("INFO "..word)
    f:feed(prompt.." "..title,"",columns,fist,agility,globe,strike,"")
    eq(f.edits,0); f:flush()
    eq(#f.batches,1); eq(#f.batches[1],4); eq(f.lines[3],columns)
    eq(f.lines[4],agility); eq(f.lines[5],strike); eq(f.lines[6],fist); eq(f.lines[7],globe)
  end
end)

test("pinned magic supports the skill tac spells magick burst without touching other output",function()
  local f=fixture()
  for _,cmd in ipairs({"skill","tac","info rune","info mag"}) do f.d:onOutgoing(cmd) end
  f:feed("Skill Remain Level"," Brawling  4  1",">","Standing in this rank is:","Tester",
    title,columns,fist,agility,elements,force..vigor,"",footer)
  f:flush()
  eq(#f.batches,2); eq(f.lines[2]," Brawling  4  1"); eq(f.lines[5],"Tester")
  eq(f.lines[8],agility); eq(f.lines[9],fist); eq(f.lines[10],elements); eq(f.lines[11],vigor..force)
end)

test("pinned magic skips absent owners, unpinned or already ordered reports and unsolicited output",function()
  for _,set in ipairs({{}, {magick=true}, {force=true}, {force=true,metal=true,translocation=true,vigor=true,restore=true}}) do
    local f=fixture(); f.config.runes=set; f.d:onOutgoing("info mag"); f:magic(); f:flush()
    eq(#f.batches,0)
  end
  local f=fixture(); f:magic(); f:spells(); f:flush(); eq(f.edits,0)
  f.owner=nil; f.d:onOutgoing("info rune"); f:spells(); f:flush(); eq(f.edits,0)
  for _,cmd in ipairs({"info","info ma","info ru","info runestone","say info rune","info rune;look",
      "info magic Other","info Other magick","info runespells Other","info Other rune"}) do
    f=fixture(); f.d:onOutgoing(cmd); f:spells(); f:magic(); f:flush(); eq(f.edits,0)
  end
end)

test("pinned magic quarantines overlapping target and self requests in either order",function()
  for _,cmd in ipairs({"info rune","info magic"}) do
    for _,first in ipairs({true,false}) do
      local f=fixture()
      local report=cmd=="info rune" and f.spells or f.magic
      f.d:onOutgoing(first and cmd or cmd.." Other")
      f.d:onOutgoing(first and cmd.." Other" or cmd)
      report(f); report(f); f:flush(); eq(f.edits,0)
      f.d:onOutgoing(cmd); report(f); f:flush(); eq(#f.batches,1)
    end
  end
  local f=fixture(); f.d:onOutgoing("info mag"); f.d:onOutgoing("info magic")
  f:magic(); f:magic(); f:flush(); eq(f.edits,0)
end)

test("pinned magic requires complete tables and rejects ambiguous or malformed cells",function()
  for _,bad in ipairs({force,force.." junk",force..metal..travel,metal..vigor,metal:sub(1,-2),
      "   vigor - -1 weaves remain","   vigor - 99999999999999 weaves remain",
      'Someone says, "vigor - 51 weaves remain"',"[Staff] "..vigor,"None.",elements,"","bad\0row"}) do
    local f=fixture(); f.d:onOutgoing("info mag")
    f:feed(elements,force,bad,vigor,modifiers); f:flush(); eq(f.edits,0)
  end
  for _,bad in ipairs({fist,columns,title,agility.." extra","2 Spell (bad alias)[N] 3",
      "2 Spell (name)[N] -1","2 Spell (name)[NN] 1","2 Spell (name)[N] 1\n",">look","chat"}) do
    local f=fixture(); f.d:onOutgoing("info rune")
    f:feed(title,columns,fist,bad,agility,">"); f:flush(); eq(f.edits,0)
  end
  local f=fixture(); f.d:onOutgoing("info mag"); f:feed(elements,force,vigor,""); f:flush(); eq(f.edits,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:feed(title,columns,fist,agility); f:flush(); eq(f.edits,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:feed(title,fist,agility,">"); f:flush(); eq(f.edits,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:spells(); f:feed(globe,">"); f:flush(); eq(f.edits,0)
end)

test("pinned magic cancels stale captures and preflights all native row coordinates",function()
  for _,action in ipairs({"cancel","owner","timeout","menu","changed","unpin","target"}) do
    local f=fixture(); f.d:onOutgoing("info rune"); f:spells()
    if action=="cancel" then f.d:cancel()
    elseif action=="owner" then f.owner="beta"
    elseif action=="timeout" then f.clock=110
    elseif action=="menu" then f:feed("Dragon's Gate Menu")
    elseif action=="changed" then f.lines[4]="Unrelated output."
    elseif action=="unpin" then f.config.spells={}
    else f.d:onOutgoing("info rune Other") end
    f:flush(); eq(f.edits,0); eq(f.lines[5],agility)
  end
  local f=fixture(); f.d:onOutgoing("info mag"); f.clock=111; f:magic(); f:flush(); eq(f.edits,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:feed(title,columns,fist)
  f.d:onLine(agility,3); f:feed(">"); f:flush(); eq(#f.batches,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:feed(title,columns,fist,agility)
  f.d:onOutgoing("look"); f:feed(">"); f:flush(); eq(f.edits,0)
end)

test("pinned magic bounds capture and fails closed on adapter or provider errors",function()
  local f=fixture(); f.d:onOutgoing("info rune")
  for i=1,260 do f:feed("earlier output") end
  f:spells(); f:flush(); eq(f.edits,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:feed(title,columns,fist,agility)
  for i=3,129 do f:feed(i.."  Spell "..i.." (unnamed)[N] 1") end
  f:feed(">"); f:flush(); eq(f.edits,0)
  f=fixture(); f.d:onOutgoing("info rune"); f:feed(string.rep("x",2049)); f:spells(); f:flush(); eq(f.edits,0)
  f=fixture(); function f:schedule() error("timer unavailable") end
  f.d:onOutgoing("info rune"); f:spells(); eq(f.edits,0)
  f=fixture(); function f:schedule(_,fn) fn(); return 1 end
  f.d:onOutgoing("info rune"); f:spells(); eq(f.edits,0); eq(f.d.spells,nil)
  f=fixture(); f.d.provider=function() error("unavailable") end
  f.d:onOutgoing("info mag"); f:magic(); f:flush(); eq(f.edits,0)
end)


test("main magic lists apply fixed positions and sort even with no pins",function()
  local Order=require("list_order")
  local f=fixture()
  local layouts=Order.defaults()
  f.config={runes={},spells={},order=layouts}
  layouts.runes.sort=Order.rules()
  layouts.runes.sort.primary="remaining"
  layouts.runes.slots.translocation=2
  f.d:onOutgoing("info magick")
  f:magic();f:flush()
  eq(f.lines[3],vigor..travel);eq(f.lines[4],metal..force);eq(f.lines[5],restore)
  eq(f.lines[7],modifiers)
  local s=Order.rules()
  s.primary,s.secondary,s.tertiary="casts","alias","name"
  layouts.spells.sort=s
  f.d:onOutgoing("info runespells")
  f:feed(title,"",columns,fist,agility,globe,strike,"")
  f:flush()
  eq(f.lines[11],strike);eq(f.lines[12],globe);eq(f.lines[13],fist);eq(f.lines[14],agility)
end)
test("all-pinned spell lists still honor manual pin order",function()
  local f=fixture()
  f.config.spells["force fist"]=true
  f.config.order={spells={top={["warrior's agility"]=1},slots={}}}
  f.d:onOutgoing("info runespells");f:spells();f:flush()
  eq(f.lines[4],agility);eq(f.lines[5],fist)
end)

test("manual rune placement uses sidebar order for the other INFO MAGICK rows",function()
  local f=fixture()
  f.config={runes={},spells={},order={runes={slots={metal=1},top={}}}}
  f.d:onOutgoing("info magick");f:magic();f:flush()
  eq(f.lines[3],metal..vigor);eq(f.lines[4],force..restore);eq(f.lines[5],travel)
end)
