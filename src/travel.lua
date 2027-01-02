-- Read-only path planning over the active native graph. Never change map
-- weights to implement a character's preferences.
local Chart=require("world_mapper")
local Model=require("mapper_model")
local Places=require("world_places")
local Travel={}
Travel.modes={standard="Standard",shortest="Shortest",fastest="Fastest",dry="Avoid swimming"}
local function metadata(api,id,key)
  local value=api.getRoomUserData and api.getRoomUserData(id,"dghud."..key)
  return type(value)=="string" and value or ""
end

function Travel.water(api,id)
  local name=metadata(api,id,"room_name")
  local detail=metadata(api,id,"chart.detail")
  if Places.isSwim(id,name,detail) then return true end
  local env=metadata(api,id,"environment"):lower()
  return env=="freshwater" or env=="saltwater (ocean)" or env=="deep water"
    or detail=="Water" or detail:find(" · Water$",1)~=nil
end

function Travel.options(h)
  local t=h.map_review and h.map_review.observe and h.map_review:observe("travel") or {}
  -- Never write a temporary routing decision into a saved preference.
  local percent=Travel.fatigue(h)
  return {mode=t.mode,low=percent and percent<25,pace=t.pace,key=t.key,auto=t.auto,
    danger=t.danger,home=t.home,recent=t.recent}
end

local function blocked(opts,id)
  return opts.danger and opts.danger[id]
end

local function swimming(cmd)
  return Model.swimDirection(cmd) or cmd:lower():match("^swim%s+")
end

function Travel.allowed(api,opts,from,to,cmd)
  if blocked(opts,to) then return nil,"Avoiding flagged room #"..to end
  if opts.mode=="dry" and (Travel.water(api,to) or swimming(cmd)) then
    return nil,"No dry route. Choose another travel mode."
  end
  return true
end

-- Concealment is a hint attached to an existing native crossing.
-- It never creates an exit or supplies the command to send.
local concealed={
  [12111]={"go ledge",12137}, [2678]={"go path",2680},
  [2679]={"go trail",10738}, [10738]={"go trail",2679},
  [2282]={"go path",2415}, [5251]={"go ladder",7898},
  [8454]={"go overgrown",8455}, [8455]={"go overgrown",8454},
}

function Travel.concealed(api,from,to,cmd)
  if not cmd or not cmd:match("^go ") then return false end
  local seed=concealed[from]
  return (seed and seed[1]==cmd and seed[2]==to)
    or tonumber(metadata(api or {},from,"search."..cmd))==to
end

function Travel.rememberSearch(map,from,to,cmd)
  local api=map.api
  local key=Chart.commandKey(cmd)
  if not (api and api.setRoomUserData and map.validateRouteStep and key and key:match("^go ")
      and map:isOwned(from) and map:isOwned(to) and map:validateRouteStep(from,to,key)) then return end
  if metadata(api,from,"search."..key)~=tostring(to) then
    return api.setRoomUserData(from,"dghud.search."..key,tostring(to))
  end
end

-- Check only the selected native route first. Most walks never need a
-- second graph search. Cache lookups for this one plan, never across maps.
local function riskReader(api,destination)
  local areas,sewer,center={},{},{}
  local function area(id)
    if areas[id]==nil then areas[id]=api.getRoomArea and api.getRoomArea(id) or false end
    return areas[id]
  end
  local function classify(id)
    if sewer[id]~=nil then return end
    local name=metadata(api,id,"room_name"):lower():gsub("%.$","")
    sewer[id]=name=="sewer" or name=="sewers" or name=="the sewers"
      or metadata(api,id,"partition")=="dghud:room-288"
    center[id]=name=="town square center"
  end
  local function oneWay(id,to)
    if not (api.getRoomExits and api.getSpecialExits and area(id) and area(to)) or area(id)==area(to) then return false end
    for _,back in pairs(api.getRoomExits(to) or {}) do if tonumber(back)==id then return false end end
    for back,cmds in pairs(api.getSpecialExits(to,true) or {}) do
      if tonumber(back)==id then
        for _,lock in pairs(cmds) do if lock==false or lock==0 or lock=="0" then return false end end
      end
    end
    return true
  end
  return function(id,to,cmd)
    classify(to)
    if center[to] and to~=destination then return true end
    if sewer[to] then
      classify(id)
      if not sewer[id] and to~=destination then return true end
    end
    if Model.flight(cmd) then return true end
    if Travel.concealed(api,id,to,cmd) then return true end
    return oneWay(id,to)
  end
end

function Travel.preferSafer(map,route,destination,opts,avoid)
  if opts.mode and opts.mode~="standard" or not map.api then return route end
  local risky=riskReader(map.api,destination)
  for i,cmd in ipairs(route.commands) do
    local from,to=route.rooms[i],route.rooms[i+1]
    if not (from and to and Chart.isMovementCommand(cmd)) then return route end
    if risky(from,to,cmd) then
      -- Never swap in a newly discovered route through a marked fall.
      return Travel.find(map,route.rooms[1],destination,opts,avoid) or route
    end
  end
  return route
end

local function less(a,b)
  if a.wet~=b.wet then return a.wet<b.wet end
  if a.risks~=b.risks then return a.risks<b.risks end
  return a.cost<b.cost or (a.cost==b.cost and a.id<b.id)
end

local defaults={walk=500,swim=5000}
local function push(q,item)
  local i=#q+1
  while i>1 do
    local parent=math.floor(i/2)
    if not less(item,q[parent]) then break end
    q[i]=q[parent]
    i=parent
  end
  q[i]=item
end
local function pop(q)
  local first,last=q[1],table.remove(q)
  if #q>0 then
    local i=1
    while i*2<=#q do
      local child=i*2
      if child<#q and less(q[child+1],q[child]) then child=child+1 end
      if not less(q[child],last) then break end
      q[i]=q[child]
      i=child
    end
    q[i]=last
  end
  return first
end

-- An optional predicate locates the nearest reachable service, not a
-- geographically close room on another floor. The selected walk is always
-- checked again against the live map before movement.
function Travel.find(map,origin,destination,opts,avoid,from,command)
  local api=map.api
  if not (api and api.getRoomExits and api.getSpecialExits and map.validateRouteStep) then
    return nil,"alternate route search is unavailable"
  end
  local match=type(destination)=="function" and destination
  local risky=(not opts.mode or opts.mode=="standard") and riskReader(api,destination)
  local q={{id=origin,cost=0,wet=0,risks=0}}
  local best,parent,move,wet={[origin]=q[1]},{},{},{}
  local pace=opts.pace or defaults
  local function water(id)
    if wet[id]==nil then wet[id]=Travel.water(api,id) end
    return wet[id]
  end
  local function expand(id)
    local function visit(cmd,target)
      local to=tonumber(target)
      if not to or to<1 or to%1~=0 or blocked(opts,to) then return end
      local prev,old=best[id],best[to]
      if old and not less(prev,old) then return end
      if id==from and Chart.commandKey(cmd)==command then return end
      if not map:isOwned(to) or (avoid and avoid(map,to)) then return end
      local ok,stored=Chart.validateStep(map,id,to,cmd)
      if not ok then return end
      local swim=swimming(stored or cmd)
      if opts.mode=="dry" and (swim or water(to)) then return end
      -- Low fatigue prefers land, then the fewest wet moves available.
      -- Only a swimming command costs swim time, even on freshwater.
      local wetStep=opts.low and (swim or water(to))
      local weight=opts.mode=="fastest" and (swim and pace.swim or pace.walk) or 1
      local nextStep={id=to,cost=prev.cost+weight,wet=prev.wet+(wetStep and 1 or 0),
        risks=prev.risks+(risky and risky(id,to,stored or cmd) and 1 or 0)}
      if old and not less(nextStep,old) then return end
      best[to],parent[to],move[to]=nextStep,id,stored or cmd
      push(q,nextStep)
    end
    local exits,err=api.getRoomExits(id)
    if not exits then return nil,err or "room exits unavailable" end
    for cmd,to in pairs(exits) do visit(cmd,to) end
    local special,why=api.getSpecialExits(id,true)
    if not special then return nil,why or "special exits unavailable" end
    for to,commands in pairs(special) do
      for cmd,lock in pairs(commands) do
        if lock==false or lock=="0" or lock==0 then visit(cmd,to) end
      end
    end
    return true
  end
  while #q>0 do
    local at=pop(q)
    local id=at.id
    if at==best[id] then
      if id==destination or (match and id~=origin and match(api,id)) then
        local nodes={}
        while id~=origin do nodes[#nodes+1]=id;id=parent[id] end
        local rooms,commands={origin},{}
        for i=#nodes,1,-1 do
          rooms[#rooms+1],commands[#commands+1]=nodes[i],move[nodes[i]]
        end
        return {rooms=rooms,commands=commands,destination=at.id}
      end
      local ok,why=expand(id)
      if not ok then return nil,why end
    end
  end
  return nil,opts.mode=="dry" and "No dry route. Choose another travel mode." or "no alternate route"
end

-- Service tags have precedence over the room title. A stream bank and
-- Merchant Walk must never match a bank or shop search by substring.
local services={bank={Bank=true},trainer={Trainer=true},healer={Healer=true},
  repair={Repair=true},merchant={Shop=true,["General store"]=true,Pawnshop=true,Herbalist=true,Gems=true}}
function Travel.service(kind,h)
  if kind=="shore" then
    return function(api,id)
      local env=metadata(api,id,"environment"):lower()
      return env~="" and env~="unknown" and env~="swamp/marsh" and not Travel.water(api,id)
    end
  end
  if not services[kind] then return end
  local shops={}
  if kind=="repair" and h and h.repairs then
    for _,ticket in ipairs(h.repairs.orders or {}) do
      if ticket.room and ticket.room>0 and ticket.shop then shops[ticket.room]=ticket.shop end
    end
  end
  return function(api,id)
    local detail=metadata(api,id,"chart.detail")
    for label in (detail.." · "):gmatch("(.-) · ") do if services[kind][label] then return true end end
    local name=metadata(api,id,"room_name"):gsub("%.$","")
    if kind=="repair" then
      return (id==1633 and name=="The Hammer and Anvil") or (shops[id] and name==shops[id]:gsub("%.$",""))
    end
    return (kind=="bank" and name=="Bank") or (kind=="trainer" and name=="Trainers")
      or (kind=="healer" and name=="Healer's shop")
  end
end

function Travel.fatigue(h)
  local g=h.adapter and h.adapter.getGMCP and h.adapter:getGMCP()
  local v=g and g.Char and g.Char.Vitals
  local ft,max=tonumber(v and v.fatigue),tonumber(v and v.fatigue_max)
  if ft and max and max>0 and ft>=0 then return math.floor(100*ft/max) end
end

function Travel.estimate(api,plan,start,pace,remaining)
  pace=pace or defaults
  local swims,total=0,0
  local map={api=api}
  for i=#plan.commands,start or 1,-1 do
    local cmd=Chart.routeCommand(map,plan.rooms[i],plan.rooms[i+1],plan.commands[i])
    local swim=swimming(cmd)
    if swim then swims=swims+1 end
    total=total+(swim and pace.swim or pace.walk)
    if remaining then remaining[i]=math.ceil(total/1000) end
  end
  return swims,math.ceil(total/1000),math.ceil(swims*pace.swim/1000)
end

function Travel.mark(h,line)
  local msg=Chart.gameMessage(line)
  if not msg then return end
  local _,_,_,deep=Chart.movementFailure(msg)
  if not deep and msg~="You are treading water quite comfortably!" and msg~="You are treading water quite uncomfortably!" then return end
  local m,map=h.automapper,h.map
  if h.map_collection_unsafe or not m or not map or not map.api then return end
  local id=m.current_id
  if not id or not map:isOwned(id) or m.ignore_sends_until or (m.queue and next(m.queue)) then return end
  if m.pending and (not deep or m.pending.from~=id or not m.pending.direction) then return end
  local api=map.api
  local g=h.adapter:getGMCP()
  local room=g and g.Room and g.Room.Info
  local name=metadata(api,id,"room_name")
  if not room or tonumber(room.num)~=id or name=="" or not api.setRoomUserData then return end
  if room.name and room.name:gsub("%.$","")~=name:gsub("%.$","") then return end
  local detail=metadata(api,id,"chart.detail")
  if #detail>480 then return end
  if not detail:find("Swimming (aqua)",1,true) then
    if not api.setRoomUserData(id,"dghud.chart.detail",(detail=="" and "" or detail.." · ").."Swimming (aqua)") then return end
    for _,view in pairs({h.world_mini,h.large_map_view_id}) do
      if type(view)=="table" and view.refreshDrop then pcall(view.refreshDrop,view,id) end
    end
  end
  return id
end
-- Warnings are informational. Standing still in deep water can cost fatigue.
function Travel.warning(h,walker,cmd)
  local n=Travel.fatigue(h)
  if not n or n>=25 or h.travelWarned or not walker.origin then return end
  local wet=swimming(cmd)
  if wet or (walker.expected and Travel.water(h.map.api,walker.expected)) then
    h.travelWarned=true
    h.adapter:reportQuickAction("Fatigue "..n.."% · "..(wet and "Swimming." or "Water ahead.")..
      " Use walkstop, then dghud map travel shore for the nearest mapped shore.")
  end
end

function Travel.cancel(h)
  h.shoreOffer=nil
  local ticket=h.travelRecovery
  h.travelRecovery=nil
  if ticket and ticket.id then pcall(h.adapter.cancelTimer,h.adapter,ticket.id) end
end

-- One new plan per interrupted trip. Require an unambiguous rejection or
-- a new positive Room.Info and the same character, map and outstanding goal.
function Travel.recover(h,b)
  if not b or h.travelRecovered or h.travelWaypoints or h.travelRecovery then return end
  local unexpected=b.reason:match("^unexpected room (%d+)$")
  local message=b.reason:lower()
  local missing=message=="wrong direction" or message:find("i don't see what you are referring to",1,true)==1
    or message:match("^there is no .+ here") or message:match("^you cannot go ") or message:match("^you cannot move in that direction")
    or b.requirement=="door" or (b.requirement=="search" and message:find("after three searches",1,true))
  if not unexpected and not (missing and b.confirmedFailure) then return end
  local opts=Travel.options(h)
  if not opts.key or not opts.auto then return end
  local expected=tonumber(unexpected) or b.from
  local ticket={}
  h.travelRecovery=ticket
  ticket.id=h.adapter:schedule(.45,function()
    if h.travelRecovery~=ticket then return end
    h.travelRecovery=nil
    local w,m=h.walker,h.automapper
    if not ticket.id or h.update_handoff or (h.updater and h.updater.lock) or not h.started or not w or w.closed or w.last_interruption~=b or b.awaiting_room or b.manual
        or w:active() or not m or m:expirePending() or m:currentRoom()~=expected or m.ignore_sends_until
        or not h.map:isOwned(expected) or h.map_collection_unsafe or (h.posture and h.posture:restProtected()) then return end
    local g=h.adapter:getGMCP()
    if not (g and g.Room and g.Room.Info and tonumber(g.Room.Info.num)==expected) then return end
    local now=Travel.options(h)
    if now.key~=opts.key or not now.auto then return end
    local P=require("world_preview")
    local plan=P.alternate(h,b.destination,b.from,b.command)
    if not plan or plan.returnable~=true or P.risk(h.map,plan.rooms) or plan.origin~=expected then return end
    if w.last_interruption~=b or w:active() then return end
    h.travelRecovered=true
    local ok=h:walkTo(b.destination,plan,nil,true)
    if ok and h.adapter.reportQuickAction then
      h.adapter:reportQuickAction("Rerouted to #"..b.destination.." · "..plan.steps..(plan.steps==1 and " step." or " steps."))
    end
  end)
  if not ticket.id then h.travelRecovery=nil end
end

local function visit(h,stops)
  local P=require("world_preview")
  local origin=h.automapper:currentRoom()
  if not origin or not h.map:isOwned(origin) then return "Check your current room." end
  local route={rooms={origin},commands={},waypoints=#stops>1}
  for _,to in ipairs(stops) do
    if not h.map:isOwned(to) then return "Unknown room #"..to.."." end
    if to~=origin then
      local part,why=P.forward(h,origin,to)
      if not part then return why or "No known route." end
      for i,c in ipairs(part.commands) do
        route.commands[#route.commands+1]=c
        route.rooms[#route.rooms+1]=part.rooms[i+1]
      end
      origin=to
    end
  end
  if #route.commands==0 then return "Already there." end
  local ok,why=h:walkTo(origin,route)
  return ok and "Walking to #"..origin.."." or why or "Route unavailable."
end

-- A preview is not a movement request. Only the fresh, matching route
-- can carry a one-use exemption from Avoid swimming into walkTo.
local shorePass={}
local function currentWater(h,origin)
  local g=h.adapter and h.adapter.getGMCP and h.adapter:getGMCP()
  local info=g and g.Room and g.Room.Info
  return origin and info and tonumber(info.num)==origin and not h.map_collection_unsafe
    and h.map:isOwned(origin) and Travel.water(h.map.api,origin)
end

function Travel.offeredShore(h,t,origin)
  local a=h.shoreOffer
  if a and a.key==t.key and a.mode==t.mode and a.route.rooms[1]==origin and os.time()<=a.expires then
    return a.route.destination
  end
end

function Travel.consumeShore(plan,t,origin,destination)
  local pass=plan[shorePass]
  if not pass then return end
  plan[shorePass]=nil
  return pass.key==t.key and pass.from==origin and pass.to==destination
end

local function shore(h,t,requested)
  local origin=h.automapper:currentRoom()
  local offer=h.shoreOffer
  h.shoreOffer=nil
  local retry="Shore preview changed or expired. Use dghud map travel shore."
  if requested then
    if not offer or offer.key~=t.key or offer.mode~=t.mode or offer.route.rooms[1]~=origin
        or os.time()>offer.expires or offer.route.destination~=requested
        or not currentWater(h,origin) then return retry end
    if h.posture and h.posture:restProtected() then return "Finish resting before walking." end
  end
  local P=require("world_preview")
  local plan=P.nearest(h,"shore")
  if not plan then return "No reachable shore found." end
  if requested then
    local prior=offer.route
    if plan.destination~=requested or #plan.commands~=#prior.commands or P.risk(h.map,plan.rooms) then return retry end
    for i,c in ipairs(plan.commands) do
      if c~=prior.commands[i] or plan.rooms[i+1]~=prior.rooms[i+1] then return retry end
    end
    plan[shorePass]={key=t.key,from=origin,to=requested}
    local ok,why=h:walkTo(requested,plan)
    return ok and "Heading to shore #"..requested.."." or why or "Route unavailable."
  end
  local to=plan.destination
  local label="Shore #"..to.." · "..#plan.commands..(#plan.commands==1 and " step" or " steps")
  if not currentWater(h,origin) then return label..". Use dghud map travel via "..to.."." end
  if P.risk(h.map,plan.rooms) then return label..". Check the fall risk on the map." end
  h.shoreOffer={route=plan,key=t.key,mode=t.mode,expires=os.time()+30}
  local swims=Travel.estimate(h.map.api,plan,1,t.pace)
  return label.." · "..swims..(swims==1 and " swim" or " swims")..". Confirm within 30s with dghud map travel escape "..to.."."
end

function Travel.action(h,arg,key)
  local t=Travel.options(h)
  if not t.key or not h.world_runtime then return "Enter the game and select a map first." end
  if key and key~=t.key then return "Character or map changed. Reopen Travel." end
  if type(arg)~="string" or #arg>128 or arg:find("%c") then return "Check the travel command." end
  local action,extra=arg:lower():match("^(%a+) *(.-) *$")
  if not action then return "Open Map Settings → Travel." end
  if action=="history" then
    local lines={}
    for i,r in ipairs(t.recent) do
      lines[i]=("%d. #%d → #%d · %d steps · %d swims · last %ds · average %ds · best %ds"):format(
        i,r.from,r.to,r.steps,r.swims,r.last,math.floor(r.total/r.count+.5),r.best)
    end
    return #lines>0 and table.concat(lines,"\n") or "No completed walks yet."
  end
  if action=="flags" then
    local list={}
    for id in pairs(t.danger) do list[#list+1]=id end
    table.sort(list)
    return #list>0 and "Avoided rooms: "..table.concat(list,", ") or "No flagged rooms."
  end
  if h.walker:active() or h.automapper:expirePending() then return "Finish your current move first." end
  if action=="shore" and extra=="" then return shore(h,t) end
  if action=="escape" and extra:match("^%d+$") then return shore(h,t,tonumber(extra)) end
  h.shoreOffer=nil
  if (action=="danger" or action=="sethome") and (extra=="" or extra:match("^%d+$"))
      or (Travel.modes[action] or action=="auto") and extra=="" then
    return h.map_review:observe("travelEdit",action,extra~="" and extra or nil)
  end
  if action=="via" then
    if not extra:match("^[%d ]+$") then return "Use dghud map travel via 123 456" end
    local stops={}
    for n in extra:gmatch("%d+") do
      local id=tonumber(n)
      if id<1 or id>2147483647 or #stops>=10 then return "Use up to ten valid room numbers." end
      stops[#stops+1]=id
    end
    if #stops>0 then return visit(h,stops) end
  elseif action=="recent" and extra:match("^%d+$") then
    local trip=t.recent[tonumber(extra)]
    if trip then return visit(h,{trip.to}) end
  elseif extra=="" then
    if action=="home" then return t.home and visit(h,{t.home}) or "Set your home room first." end
    if action=="return" then return t.recent[1] and visit(h,{t.recent[1].from}) or "Finish an autowalk first." end
    if Travel.service(action,h) then
      local plan=require("world_preview").nearest(h,action)
      if not plan then return "No matching reachable location." end
      return visit(h,{plan.destination})
    end
  end
  return "Open Map Settings → Travel or use dghud map travel history."
end
return Travel
