-- A profile-local report. Opening it, switching pages and repainting never
-- request fresh game data. The Ready page uses the last complete self list.
local panel={}
local tabs={"summary","gains","ready","shopping","combat","skills","hunting"}
local huntControls={"huntToggle","huntTime","huntReset"}
local practiceActions={"session","lifetime","interval","restart"}
local function practicePage(page) return page=="combat" or page=="skills" end
local actions={"newer","older","preview","finish","bags","weaves","remember","forget"}
local metrics={
  {"Online time","seconds"},{"Rooms entered","visits"},{"Different rooms","unique_rooms"},
  {"Skill improvements","skill_gains"},{"Training notices","train_ready"},
  {"Stat increases","attribute_gains"},{"Fatigue increases","fatigue_gains"},
  {"Kills","kills"},{"Knockouts","knockouts"},{"Deaths","deaths"},{"Fumbles seen","fumbles"}
}
local function duration(n)
  return string.format("%dh %02dm %02ds",math.floor(n/3600),math.floor(n/60)%60,n%60)
end
local Shopping=require("shopping")
local SkillSort=require("skill_sort")
local function amount(row)
  if row.silver==nil or (row.count and row.count>0 and row.unknown==row.count) then return "Unknown" end
  return Shopping.money(row.gold,row.silver)
end
local function when(v)
  local ok,stamp=pcall(os.date,"%b %d %H:%M",v.time)
  return ok and stamp or "Unknown date"
end
local function shoppingRows(p,shop,add)
  p.receipt=nil
  if not shop then add("Enter the world first."); return end
  local list=shop.prices or shop.visits
  local idx=math.max(1,math.min(p.index or 1,#list))
  local selected=list[idx]
  local v=selected and (selected.visit or selected)
  p.index,p.receipt=idx,v
  local label=shop.prices and "Price" or (v and v==shop.current and "Current visit" or "Receipt")
  if v then
    add(label.." "..idx.." / "..#list,when(v),"#"..(v.room>0 and v.room or "?"),true)
    add(v.shop~="" and v.shop or "Unknown room",v.area~="" and v.area or "—")
  end
  if shop.prices then
    add("Last paid · "..shop.query,"Quantity","Per item",true)
    if not selected then add("No price recorded") end
    for i,match in ipairs(shop.prices) do
      local r=match.item
      local unit=r.gold%r.quantity==0 and r.silver%r.quantity==0
      local price=unit and Shopping.money(r.gold/r.quantity,r.silver/r.quantity) or ("Lot "..amount(r))
      add((i==idx and "› " or "")..r.name,r.quantity,price)
      add(match.visit.shop,when(match.visit),"#"..match.visit.room)
    end
    return
  end
  local b=idx==1 and shop.batch or (v and v.batch)
  if b then
    add("Renewal requests","Sent","Confirmed",true)
    add("Runes",b.requested,b.confirmed)
    add("Refused",b.refused)
    add("Unanswered",b.requested-b.confirmed-b.refused)
    for _,r in ipairs(b.results) do add(r.name~="" and r.name or "Unnamed rune",r.result) end
  end
  if v then
    add("Item","Count","Amount",true)
    local verbs={buy="Bought",sell="Sold",renew="Renewed"}
    local gold,silver,unknown=0,0,0
    for _,row in ipairs(v.rows) do
      add(verbs[row.kind].." · "..row.name,row.quantity,amount(row))
      if row.kind~="sell" then
        gold=gold+(row.gold or 0); silver=silver+(row.silver or 0)
        if row.silver==nil then unknown=unknown+row.quantity end
      end
    end
    if v.overflow then
      add("First 64 lines only")
      local a,b=v.totals.buy,v.totals.renew
      gold,silver,unknown=a.gold+b.gold,a.silver+b.silver,a.unknown+b.unknown
    end
    add("Known spending",unknown>0 and gold+silver==0 and "—" or Shopping.money(gold,silver),unknown>0 and (unknown.." unpriced") or "",true)
  elseif not shop.batch then add("No receipts yet") end
  add("Known amounts","Session","Lifetime",true)
  for _,field in ipairs({{"Purchases","buy"},{"Sales","sell"},{"Renewals","renew"}}) do
    local a,b=shop.totals[field[2]],shop.lifetime and shop.lifetime[field[2]]
    add(field[1],amount(a),b and amount(b) or "—")
    if a.unknown>0 or (b and b.unknown>0) then add("Unpriced items",a.unknown,b and b.unknown or "—") end
  end
  local budget=shop.budget
  if budget then add("Visit reminder",budget.amount..(budget.unit=="gold" and "gp" or "sp")) end
  add("Shopping list","Session","",true)
  for _,item in ipairs(shop.wanted) do add(item) end
  if #shop.wanted==0 then add("No items wanted") end
  add("dghud shop find <item>")
  add("dghud shop want <item>")
  add("dghud shop remove <item>")
  add("dghud shop budget 500sp")
end

local function pendingSkills(data)
  local seen,alerts={},{}
  for _,skill in ipairs(data.ready_now or {}) do
    seen[SkillSort.canonicalName(skill.name) or skill.name]=true
  end
  for _,name in ipairs(data.ready_alerts or {}) do
    if not seen[name] then alerts[#alerts+1]=name end
  end
  return alerts
end

local function progressRows(data,add)
  local uses,levels=false,false
  for _,row in ipairs(data.skill_changes or {}) do
    if row.used then
      if not uses then add("Skill progress","Used","Left",true); uses=true end
      add(row.name,row.used,row.left)
    end
  end
  for _,row in ipairs(data.skill_changes or {}) do
    if row.to then
      if not levels then add("Level gains","From","To",true); levels=true end
      add(row.name,row.from,row.to)
    end
  end
end

local function perHour(n,seconds)
  return seconds>0 and string.format("%.1f",n*3600/seconds) or "—"
end

local function rankedNames(counts,exclude)
  local names={}
  for name in pairs(counts) do
    if name~=exclude then names[#names+1]=name end
  end
  table.sort(names,function(a,b)
    if counts[a]==counts[b] then return a<b end
    return counts[a]>counts[b]
  end)
  return names
end

local function huntingRows(hunt,add,narrow)
  local function metric(label,n)
    n=n or 0
    add(label,n,perHour(n,hunt.seconds or 0))
  end
  local kills=hunt.kills or 0
  add("This hunt","Total","Per hour",true)
  metric("Kills",kills)
  metric("Estimates included",hunt.inferred)
  if (hunt.inferred or 0)>0 then
    add("Estimates use a foe's death message after your hit.")
  end
  metric("Corpses stripped",hunt.loot)
  metric("Rooms entered",hunt.rooms)

  -- Coins from containers picked up on this hunt are already in gold/silver.
  local value=(hunt.gold or 0)*100+(hunt.silver or 0)
  add(narrow and "Coins (1gp = 100sp)" or "Coins (1 gold = 100 silver)","Total","Per hour",true)
  metric("Gold",hunt.gold)
  metric("Silver",hunt.silver)
  metric("Value in silver",value)
  add("Avg silver / kill",kills>0 and string.format("%.1f",value/kills) or "—")
  add("Hunt bags (included)","Total","Per hour",true)
  metric("Bag gold",hunt.bagGold)
  metric("Bag silver",hunt.bagSilver)

  add("Combat","Total","Per hour",true)
  metric("Hits",hunt.hits)
  metric("Misses",hunt.misses)
  metric("Damage taken",hunt.takenDamage)
  metric("Deaths",hunt.deaths)
  metric("First Aid successes",hunt.aidSuccess)
  metric("Lay Hands successes",hunt.handsSuccess)
  if (hunt.practiceTargets or 0)>0 then
    metric("Practice targets",hunt.practiceTargets)
    add("Destroyed practice targets don't count as kills.")
  end

  local targets=hunt.targets or {}
  -- Unidentified kills still count toward the hunt, but aren't a creature name.
  local names=rankedNames(targets,"other")
  add("Known creatures","Kills","Per hour",true)
  for _,name in ipairs(names) do metric(name,targets[name]) end
  if #names==0 then add("No creatures identified yet.") end
end

local function practiceRows(page,stats,scope,add)
  if not stats then
    add(scope=="lifetime" and "Lifetime unavailable" or "No data yet")
    return
  end
  local seconds=stats.seconds or 0
  local function hourly(n,elapsed)
    return perHour(n,elapsed or seconds)
  end
  if page=="skills" then
    local uses=stats.uses or {}
    add("Skill","Uses","Uses/hour",true)
    local names=rankedNames(uses)
    for _,name in ipairs(names) do add(name,uses[name],hourly(uses[name])) end
    if #names==0 then add("No skills recorded") end
    return
  end

  local function rate(hits,misses)
    local attempts=hits+misses
    return attempts>0 and string.format("%.1f%%",100*hits/attempts) or "—"
  end
  local function average(total,count)
    return count>0 and string.format("%.1f",total/count) or "—"
  end
  local hits,misses=stats.hits or 0,stats.misses or 0
  local taken,avoided=stats.takenHits or 0,stats.takenMisses or 0
  local measured,received=stats.damagingHits or 0,stats.takenAmounts or 0
  add("Combat","Outgoing","Incoming",true)
  add("Hits",hits,taken)
  add("Misses",misses,avoided)
  add("Hit rate",rate(hits,misses),rate(taken,avoided))
  add("Hits/hour",hourly(hits),hourly(taken))
  add("Misses/hour",hourly(misses),hourly(avoided))
  add("Avg dmg / measured hit",average(stats.damage or 0,measured),average(stats.takenDamage or 0,received))
  add("Measured hits",measured,received)
  local function measuredValue(total,n)
    if (n or 0)>0 then return total or 0 end
    return "—"
  end
  add("Damage total",measuredValue(stats.damage,measured),measuredValue(stats.takenDamage,received))
  add("Damage/hour",measuredValue(hourly(stats.damage or 0),measured),
    measuredValue(hourly(stats.takenDamage or 0),received))
  add("Largest hit",measuredValue(stats.peakDamage,stats.peaks),measuredValue(stats.takenPeak,stats.takenPeaks))
  add("Fumbles",stats.fumbles or 0,stats.takenFumbles or 0)

  add("Defense","Full","Partial",true)
  add("Shield defenses",stats.shieldFull or 0,stats.shieldPartial or 0)
  add("Absorption messages",stats.absorbedFull or 0,stats.absorbedPartial or 0)

  -- Older histories may include First Aid outcomes from before HP tracking.
  local detailSeconds,healSeconds=stats.detailSeconds or 0,stats.healSeconds or 0
  local function outcomes(prefix,elapsed,attemptLabel,successLabel,failureLabel)
    local attempts=stats[prefix.."Attempts"] or 0
    local successes=stats[prefix.."Success"] or 0
    local failures=stats[prefix.."Failures"] or 0
    add(attemptLabel,attempts,hourly(attempts,elapsed))
    add(successLabel,successes,hourly(successes,elapsed))
    add(failureLabel,failures,hourly(failures,elapsed))
    if attempts>successes+failures then add("Unconfirmed",attempts-successes-failures,"—") end
    add("Success rate",rate(successes,failures),"")
  end
  add("Recovery","Count","Per hour",true)
  outcomes("aid",detailSeconds,"First Aid attempts","Successful treatments","Failed treatments")
  add("Other heals received",stats.restored or 0,hourly(stats.restored or 0,detailSeconds))
  add("Self Lay Hands","Count","Per hour",true)
  outcomes("hands",healSeconds,"Lay Hands attempts","Lay Hands successes","Lay Hands failures")

  add("Self healing","First Aid","Lay Hands",true)
  add("Wounds mended",stats.aidWounds or 0,stats.handsWounds or 0)
  add("Capped at full HP",stats.aidCapped or 0,stats.handsCapped or 0)
  add("Capped HP gained",measuredValue(stats.aidCappedHP,stats.aidCapped),
    measuredValue(stats.handsCappedHP,stats.handsCapped))

  local function estimates(prefix)
    local minimum=stats[prefix.."Min"] or 0
    local samples=minimum>0 and stats[prefix.."Samples"] or 0
    local total=stats[prefix.."Total"] or 0
    local measured=samples+(stats[prefix.."Capped"] or 0)
    local gained=total+(stats[prefix.."CappedHP"] or 0)
    return {samples=samples,min=measuredValue(minimum,samples),avg=average(total,samples),
      max=measuredValue(stats[prefix.."Max"],samples),total=measuredValue(gained,measured),
      hourly=measuredValue(hourly(gained,healSeconds),measured)}
  end
  local aid,hands=estimates("aid"),estimates("hands")
  add("Est. total HP",aid.total,hands.total)
  add("Est. HP/hour",aid.hourly,hands.hourly)
  add("Clean gains only","First Aid","Lay Hands",true)
  add("Isolated samples",aid.samples,hands.samples)
  add("Est. min HP",aid.min,hands.min)
  add("Est. avg HP",aid.avg,hands.avg)
  add("Est. max HP",aid.max,hands.max)

  if (stats.doneAmounts or 0)>0 or (stats.receivedAmounts or 0)>0 then
    add("Healing","Done","Received",true)
    add("Reported HP",measuredValue(stats.healingDone,stats.doneAmounts),
      measuredValue(stats.healingReceived,stats.receivedAmounts))
  end

  local function breakdown(label,values)
    local keys,sum={},0
    for name,n in pairs(values or {}) do
      if n>0 then keys[#keys+1]=name; sum=sum+n end
    end
    if sum==0 then return end
    table.sort(keys,function(a,b)
      if values[a]==values[b] then return a<b end
      return values[a]>values[b]
    end)
    add(label,"Damage","Share",true)
    for _,name in ipairs(keys) do
      add((name:gsub("^%l",string.upper)),values[name],string.format("%.1f%%",100*values[name]/sum))
    end
  end
  breakdown("Damage by location",stats.locations)
  breakdown("Damage by type",stats.types)
end

local function rows(data,page,p,stats)
  local result={}
  local function add(a,b,c,heading)
    result[#result+1]={a,b,c,heading}
  end
  if page=="shopping" then shoppingRows(p,data.shopping,add); return result end
  if page=="hunting" then huntingRows(data.hunt or {},add,p.width<440); return result end
  if practicePage(page) then practiceRows(page,stats,p.scope,add); return result end
  if page=="ready" then
    if data.skills_known then
      add("Skill","Level","Number",true)
      for _,skill in ipairs(data.ready_now) do add(skill.name,skill.level,skill.id or "—") end
      if #data.ready_now==0 then add("No skills at zero uses") end
    end
    local pending=pendingSkills(data)
    if #pending>0 then
      add("New notices","Check","Number",true)
      for _,name in ipairs(pending) do add(name,"skill",SkillSort.skillId(name) or "—") end
    end
    return result
  end
  local s,l=data.session,data.lifetime
  local saved=data.enabled and not data.error
  local function line(name,key,source,total)
    local a,b=source[key] or 0,total[key] or 0
    if key=="seconds" then a,b=duration(a),duration(b) end
    add(name,a,saved and b or "—")
  end
  if page=="summary" then
    add("Activity","Session","Lifetime",true)
    for _,field in ipairs(metrics) do line(field[1],field[2],s,l) end
    if data.active then
      local pending=pendingSkills(data)
      add("Training","At zero","To check",true)
      add("Skills",data.skills_known and #data.ready_now or "—",#pending)
      if data.shopping and data.shopping.totals then
        local totals=data.shopping.totals
        add("This session","Items","Known",true)
        for _,field in ipairs({{"Purchases","buy"},{"Sales","sell"},{"Renewals","renew"}}) do
          local t=totals[field[2]]
          add(field[1],t.count,amount(t))
          if t.unknown>0 then add("Unpriced",t.unknown,"—") end
        end
      end
    end
  else
    progressRows(data,add)
    for _,def in ipairs({{"Skill gains","skills"},{"Stat gains","attributes"},{"Ready notices","ready"}}) do
      local a,b=s[def[2]],l[def[2]]
      local names={}
      for key in pairs(a) do names[#names+1]=key end
      if saved then for key in pairs(b) do if a[key]==nil then names[#names+1]=key end end end
      table.sort(names)
      add(def[1],"Session","Lifetime",true)
      for _,key in ipairs(names) do line(key,key,a,b) end
      if #names==0 then add("None recorded") end
    end
  end
  return result
end

function panel.attach(View,helpers)
  local label,place,safe=helpers.label,helpers.place,helpers.safeText
  local function put(widget,value,font)
    local text=View.withFont(value,font)
    if widget.insights_text~=text then widget:echo(text); widget.insights_text=text end
  end
  local function create(view)
    local t,g=view.settings.theme,view.geyser
    local p={cells={},scope="session"}
    view.character_panel=p
    p.shade=label("DGHUD.Character.Shade",view.root,"background:rgba(0,0,0,0.65);",g)
    p.box=g.Container:new({name="DGHUD.Character.Panel",x=0,y=0,width=560,height=480},view.root)
    p.bg=label("DGHUD.Character.Back",p.box,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;",g)
    p.list=g.ScrollBox:new({name="DGHUD.Character.List",x=0,y=0,width=540,height=320},p.box)
    local function button(key,fn)
      p[key]=label("DGHUD.Character."..key,p.box,nil,g)
      p[key]:setClickCallback(function()
        if view.disposed or not view.character_insights_visible or view.character_panel~=p then return false end
        return fn()
      end)
    end
    for _,key in ipairs({"title","note","huntTime"}) do
      p[key]=label("DGHUD.Character."..key,p.box,"background:transparent;color:"..t.text..";",g)
    end
    for _,key in ipairs(tabs) do
      button(key,function()
        view.character_page=key
        p.index,p.warning,p.confirm=1,nil,nil
        if key=="shopping" then view.options_action_callback("shopping","reset") end
        view:renderCharacterInsights(true)
      end)
    end
    for _,key in ipairs(practiceActions) do
      button(key,function()
        if not practicePage(view.character_page) then return end
        p.warning=nil
        if key=="restart" then
          local ok,err=view.options_action_callback("practice_reset")
          if not ok then p.warning=err or "Could not restart."
          else p.scope="interval" end
        else p.scope=key end
        view:renderCharacterInsights(true)
      end)
    end
    if p.restart.setToolTip then p.restart:setToolTip("Restart Combat and Skills together. Session and Lifetime totals stay.") end
    local function huntAction(command)
      if view.character_page~="hunting" then return end
      if command=="reset" and p.confirm~="hunt" then
        p.confirm="hunt"
        p.warning="Click again to clear hunt time and totals. Hunting stays "..(p.huntRunning and "ON." or "OFF.")
      else
        p.confirm,p.warning=nil,nil
        local ok,err=view.options_action_callback("hunt",command)
        if not ok then p.warning=err or "Could not update the hunt." end
      end
      view:renderCharacterInsights()
    end
    button("huntToggle",function() huntAction(p.huntRunning and "off" or "on") end)
    button("huntReset",function() huntAction("reset") end)
    for _,key in ipairs(actions) do
      button(key,function()
        if view.character_page~="shopping" then return end
        local cmd,value=key,nil
        local confirm=p.confirm
        p.confirm,p.warning=nil,nil
        if key=="newer" or key=="older" then
          p.index=(p.index or 1)+(key=="newer" and -1 or 1)
          cmd=nil
        elseif key=="remember" then
          cmd,value="history",not p.remembered
          if not value and confirm~="history" then
            p.confirm,p.warning,cmd="history","Click again to stop saving and erase saved receipts. Totals stay.",nil
          end
        elseif key=="finish" then
          cmd=p.search and "reset" or "close"
          p.index=1
        elseif key=="forget" or key=="preview" then
          value=p.receipt
          if not value then p.warning,cmd="Select a receipt first.",nil
          elseif key=="forget" and confirm~=value then
            p.confirm,p.warning,cmd=value,"Click again to forget this receipt. Totals stay.",nil
          end
        end
        if cmd then
          local ok,err=view.options_action_callback("shopping",cmd,value)
          if not ok then p.warning=err end
        end
        view:renderCharacterInsights(true)
      end)
    end
    button("history",function()
      if view.character_page=="hunting" then return end
      local ok,err=view.options_action_callback("character_history",not p.enabled)
      p.warning=not ok and err or nil
      view:renderCharacterInsights(true)
    end)
    button("close",function() return view:hideCharacterInsights() end)
    -- A stray click outside the panel must not discard the current tab.
    p.shade:setClickCallback(function() return false end)
    if p.history.setToolTip then p.history:setToolTip("Local to this profile. Turning history off stops future saving for all characters. Existing history is kept.") end
  end

  function View:renderCharacterInsights(force)
    if not self.character_insights_visible or not self.layout or self.disposed then return end
    local data=self.options_action_callback("character_insights")
    if not data then return end
    if not self.character_panel then create(self) end
    local p,t=self.character_panel,self.settings.theme
    local page=self.character_page
    local shopping=page=="shopping"
    local shop=shopping and data.shopping
    local hunting=page=="hunting"
    local hunt=hunting and (data.hunt or {})
    local practice=practicePage(page)
    local stats=practice and data.practice and data.practice[p.scope]
    local lines=rows(data,page,p,stats)
    if shopping and p.confirm and p.confirm~="history" and p.confirm~=p.receipt then p.confirm,p.warning=nil,nil end
    if p.confirm=="hunt" and (not hunting or p.huntName~=data.name or p.huntRunning~=(hunt.running==true)) then
      p.confirm,p.warning=nil,nil
    end
    local w=p.width
    local font=(w<540 or p.compact) and 11 or 13
    local width=w-48 -- leave room for a vertical scrollbar
    local first=math.floor(width*.50)
    local last=math.floor((width-first)/2)
    p.enabled=data.enabled
    local note=p.warning or (shop and shop.error) or (not hunting and data.error)
    local details=""
    if not note then
      if hunting then
        if data.active==false then note="Enter the world to start a hunt."
        else
          note="One hunt per character session. No history."
          details="<br>Practice and lifetime totals stay separate.<br>OFF pauses and keeps totals. ON resumes."
        end
      elseif practice then
        if data.active==false then note="Enter the world to start tracking."
        elseif p.scope=="interval" and data.practice and data.practice.waiting then note="Waiting for SKILLS…"
        elseif data.enabled==false then note="Turn History on for lifetime totals."
        elseif page=="combat" then note="Scroll for defense and healing. Damage uses reported amounts."
        else note="Uses come from changes in remaining skill uses." end
      elseif not data.active then note="Enter the world to start tracking a character."
      elseif shopping then
        if shop and shop.prices then note="Past prices only. Use Newer or Older to select a location."
        elseif shop and shop.history then note="Saving the last 30 visits on this device. Preview never starts a walk."
        else note="Receipts stay in this session. Turn Save on for future visits." end
      elseif page=="ready" and #pendingSkills(data)>0 then note="New notices need a skill refresh to confirm zero uses."
      elseif page=="gains" and #(data.skill_changes or {})>0 then note="Progress compares your first and latest skill lists this session."
      elseif page=="ready" then note=data.skills_known and "Zero uses in your last skill list. Type skill to refresh." or "Type skill to check which skills have zero uses."
      elseif not data.enabled then note="Session only. Saved history stays on this device."
      else note="Lifetime includes this session. Counts start when tracking begins." end
    end
    put(p.title,"<b>"..safe(data.name or "Character").." · Insights</b>",font+2)
    local elapsed=stats and ("Elapsed "..duration(math.floor(stats.seconds or 0)).."<br>") or ""
    put(p.note,elapsed..safe(note)..details,font)
    local function button(key,title,selected)
      local item=p[key]
      local style="background:"..(selected and "#264638" or "#141f19")..";color:"..(selected and t.jade or t.text)..";border:1px solid "..(selected and t.jade or t.border)..";border-radius:4px;"
      if item.insights_style~=style then item:setStyleSheet(style); item.insights_style=style end
      put(item,"<center><b>"..title.."</b></center>",font)
    end
    button("close","CLOSE")
    button("summary","SUMMARY",page=="summary")
    button("gains","GAINS",page=="gains")
    button("ready",w<540 and "READY" or "READY TO TRAIN",page=="ready")
    button("shopping",w<440 and "SHOP" or "SHOPPING",shopping)
    button("combat","COMBAT",page=="combat")
    button("skills","SKILLS",page=="skills")
    button("hunting","HUNTING",hunting)
    if hunting then
      p.huntName,p.huntRunning=data.name,hunt.running==true
      button("huntToggle",p.huntRunning and "HUNT ON" or "HUNT OFF",p.huntRunning)
      button("huntReset",p.confirm=="hunt" and "CONFIRM" or "RESET",p.confirm=="hunt")
      put(p.huntTime,"<center>"..(w<400 and "" or "Elapsed ")..duration(math.floor(hunt.seconds or 0)).."</center>",font)
    end
    if practice then
      button("session","Session",p.scope=="session")
      button("lifetime","Lifetime",p.scope=="lifetime")
      button("interval","Since Reset",p.scope=="interval")
      button("restart","Restart")
    end
    if force or p.layoutPage~=page then
      p.layoutPage=page
      local step=p.controlStep
      local top=p.controlsTop+(shopping and 2 or (practice or hunting) and 1 or 0)*step+3
      place(p.list,12,top,w-24,math.max(28,p.height-top-p.footer))
      local footerTop=p.height-p.footer
      if hunting then
        local size=math.min(134,math.floor((w-24)*.28))
        place(p.huntToggle,12,p.controlsTop,size,step-3)
        place(p.huntTime,16+size,p.controlsTop,w-32-2*size,step-3)
        place(p.huntReset,w-12-size,p.controlsTop,size,step-3)
        p.history:hide()
        place(p.note,12,footerTop+2,w-24,p.footer-4)
      else
        for _,key in ipairs(huntControls) do p[key]:hide() end
        place(p.note,12,footerTop+3,w-153,p.footer-8)
        place(p.history,w-132,footerTop+math.floor((p.footer-32)/2),120,32)
      end
      local col=math.floor((w-36)/4)
      for i,key in ipairs(actions) do
        if shopping then place(p[key],12+((i-1)%4)*(col+4),p.controlsTop+math.floor((i-1)/4)*step,col,step-3)
        else p[key]:hide() end
      end
      local x=12
      for _,key in ipairs(practiceActions) do
        if practice then
          local size=col+(key=="interval" and 18 or -6)
          place(p[key],x,p.controlsTop,size,step-3)
          x=x+size+4
        else p[key]:hide() end
      end
    end
    if shopping then
      p.remembered=shop and shop.history==true
      p.search=shop and shop.prices~=nil
      button("newer","NEWER"); button("older","OLDER")
      button("preview","PREVIEW")
      button("finish",p.search and "BACK" or (w<480 and "END" or "END VISIT"))
      button("bags",w<480 and "BAGS" or "REFRESH BAGS")
      button("weaves",w<480 and "WEAVES" or "CHECK WEAVES")
      button("remember",p.remembered and "SAVE ON" or "SAVE OFF",p.remembered)
      button("forget","FORGET")
    end
    if not hunting then button("history","HISTORY "..(data.enabled and "ON" or "OFF"),data.enabled) end
    for i,row in ipairs(lines) do
      if not p.cells[i] then p.cells[i]={} end
      -- Hunt explanations span the list. Live updates can replace them with totals.
      local columns=hunting and row[2]==nil and 1 or 3
      for j=1,columns do
        local item=p.cells[i][j]
        if not item then
          item=label("DGHUD.Character.Cell."..i.."."..j,p.list,nil,self.geyser)
          p.cells[i][j]=item
        end
        if force or not item.insights_active or item.insights_columns~=columns then
          local cellWidth=columns==1 and width or j==1 and first or last
          place(item,j==1 and 0 or first+(j-2)*last,(i-1)*28,cellWidth,27)
          item.insights_active=true
          item.insights_columns=columns
        end
        local color=row[4] and t.accent or (j==2 and t.jade or t.text)
        local style="background:"..(row[4] and "#202d25" or (i%2==1 and "#121e19" or t.panel))..";color:"..color..";"
        if item.insights_style~=style then item:setStyleSheet(style); item.insights_style=style end
        local value=safe(row[j])
        put(item,j==1 and ("&nbsp;"..value) or ("<center>"..value.."</center>"),font)
        if item.setToolTip and item.insights_tip~=value then item:setToolTip(value); item.insights_tip=value end
      end
      for j=columns+1,#p.cells[i] do
        local item=p.cells[i][j]
        if item.insights_active then item:hide(); item.insights_active=false end
      end
    end
    for i=#lines+1,#p.cells do
      for _,item in ipairs(p.cells[i]) do
        if item.insights_active then item:hide(); item.insights_active=false end
      end
    end
  end

  function View:layoutCharacterInsights(layout)
    if not layout then return end
    local w,h=layout.window_width or 1024,layout.window_height or 768
    local notice=self.assign_notice
    if notice and self.assign_notice_text and not self.roller_settings_visible and not self.character_insights_visible then
      local left,right=layout.left or 0,layout.right or 0
      place(notice,left+4,math.max(2,(layout.top or 65)-37),math.max(40,w-left-right-8),34)
    elseif notice then notice:hide() end
    if not self.character_insights_visible then return end
    if not self.character_panel then create(self) end
    local p=self.character_panel
    local pw,ph=math.min(680,w-12),math.min(512,h-12)
    p.width,p.height=pw,ph
    place(p.shade,0,0,w,h)
    place(p.box,math.floor((w-pw)/2),math.floor((h-ph)/2),pw,ph)
    place(p.bg,0,0,pw,ph)
    p.compact=ph<350
    local top,step=p.compact and 34 or 44,p.compact and 26 or 34
    -- Keep two full rows visible even with both rows of shopping controls at 320x240.
    if ph<260 then top,step=28,23 end
    place(p.title,14,4,pw-94,top-8)
    place(p.close,pw-76,4,64,math.min(28,top-8))
    local columns=pw<640 and 4 or #tabs
    for start=1,#tabs,columns do
      local count=math.min(columns,#tabs-start+1)
      local col=math.floor((pw-20)/count)-4
      local x=12
      for i=start,start+count-1 do
        local key,size=tabs[i],col
        if columns==#tabs then
          -- Give READY TO TRAIN the spare width from the two shortest captions.
          if key=="ready" then size=col+42
          elseif key=="gains" or key=="skills" then size=col-21 end
        end
        place(p[key],x,top,size,step-4)
        x=x+size+4
      end
      top=top+step
    end
    p.controlsTop=top+1
    p.controlStep=p.compact and step or 31
    p.footer=p.compact and 48 or 67
    self:renderCharacterInsights(true)
    if p.shade.raise then p.shade:raise() end
    -- Geyser.Container only groups geometry. Raising that name does not
    -- lift any of its real windows above the full-screen input blocker.
    if p.box.raiseAll then
      p.box:raiseAll()
    else
      local function lift(item) if item and item.raise then item:raise() end end
      lift(p.bg); lift(p.list); lift(p.title); lift(p.note)
      for _,group in ipairs({tabs,actions,practiceActions,huntControls}) do
        for _,key in ipairs(group) do lift(p[key]) end
      end
      lift(p.history); lift(p.close)
    end
  end
  function View:showCharacterInsights(page)
    if self.disposed or not self.options_action_callback or not self.root then return false end
    if self.feedback_visible and not self:hideFeedback() then return false end
    self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings()
    self:hideSkillSettings(); self:hideChatSettings(); self:hideKeybindingSettings(); self:hideColorSettings(); self:hideSupport()
    self:setColorMenuVisible(false)
    self.character_insights_visible=true
    self.character_page="summary"
    for _,key in ipairs(tabs) do if page==key then self.character_page=key end end
    local p=self.character_panel
    if p then p.index,p.warning,p.confirm=1,nil,nil end
    self:layoutCharacterInsights(self.layout)
    return true
  end
  function View:hideCharacterInsights()
    self.character_insights_visible=false
    local p=self.character_panel
    if p then
      p.shade:hide(); p.box:hide()
      p.receipt,p.warning,p.confirm=nil,nil,nil
    end
    if self.assign_notice_text and not self.disposed then self:layoutCharacterInsights(self.layout) end
    return true
  end
  function View:setAssignNotice(value)
    if self.disposed or not self.root then return end
    if not value and not self.assign_notice_text then return end
    self.assign_notice_text=value
    if value then
      if not self.assign_notice then
        self.assign_notice=label("DGHUD.Assign.Notice",self.root,"background:#192d23;color:"..self.settings.theme.accent..";border-radius:4px;",self.geyser)
        self.assign_notice:setClickCallback(function()
          if not self.disposed and self.assign_notice_text then
            self:selectOptionsAction("roller_settings")
            self:openRollInsights(false)
          end
        end)
      end
      put(self.assign_notice,"<center>"..safe(value).."</center>",12)
      if self.assign_notice.setToolTip then self.assign_notice:setToolTip(value.." · Click for Roll Insights") end
    end
    self:layoutCharacterInsights(self.layout)
    if self.roller_insight_request then self:refreshRollInsights() end
  end
end
return panel
