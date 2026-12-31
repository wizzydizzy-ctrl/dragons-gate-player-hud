-- A read-only, profile-wide browser. Only the selected character needs
-- a detail file. Opening a tab never queries the game or changes identity.
local Panel={}
local repairs=require("repairs")
local Server=require("server_time")
local tabs={"Overview","Skills","Inventory","Magic","Banks","Repairs"}
local filters={"All","Timers","Ready","Find","Wealth","Compare"}
local extra={"Goals","Gear","Shops","Hunts","Sessions"}
local Reports=require("account_reports")
local function reset(q,character)
  q.linking,q.message,q.skill,q.gearA,q.gearB,q.bank=nil,nil,nil,nil,nil,nil
  q.skip,q.inputKey=0,nil
  q.confirmStock=nil
  if character then q.shopQuery,q.gearQuery=nil,nil end
end
local function navigation(page,line,t,location)
  if not page.tools or not location then return end
  local name,id=location:match("^(.-)%s+#(%d+)$")
  if name then Reports.place(page,line,t,"location",{shop=name,room=tonumber(id)}) end
end
local function stamp(at)
  return os.date("%b %d, %Y  %H:%M %Z",at)
end
local function timer(r)
  local m=r.minutes
  if not m then return r.active and "In game" or "No recorded timer" end
  if r.kind=="timeout" and m>0 and r.localTime then
    return "Out until "..r.localTime..(r.unsaved and " · Not saved yet" or "")
  end
  local label=Reports.returnLabel(r,true)
  if Reports.playable(r) then
    return Reports.readyLabel.."  ·  "..label..(r.unsaved and " · Not saved yet" or ""),r.localTime
  end
  local left=Reports.countdown(r.seconds or m*60,"In game")
  return label.."  ·  "..left..(r.unsaved and " · Not saved yet" or ""),r.localTime
end

local function lifetime(page,line,t)
  local data=page.progress
  if not data then return end
  line("Character Insights","Recorded lifetime",t.accent,true)
  line("Time tracked",("%dh %02dm"):format(math.floor(data.seconds/3600),math.floor(data.seconds/60)%60))
  line("Kills / Deaths",data.kills.." / "..data.deaths)
  line("Skill gains / Stat gains",data.skill_gains.." / "..data.attribute_gains)
  line("Different rooms visited",data.unique_rooms)
end
local function details(page,line,t)
  local parts=page.sheet and page.sheet.parts or {}
  local function block(key,title,empty)
    local part=parts[key]
    if not part then
      if empty then line(title,empty,t.muted) end
      return
    end
    local n=#part.rows
    if title then line(title,stamp(part.at),t.accent,true) end
    if n==0 then line("None recorded","",t.muted) end
    for _,row in ipairs(part.rows) do
      local color
      if key=="skills" and row[2]:match("·  0 left$") then color=t.jade
      elseif (key=="gear" or key=="pack") and repairs.condition(row[1]) then color="#ff9588" end
      line(row[1],row[2],color)
    end
  end
  local function list(key,title,cmd)
    local part=parts[key]
    block(key,title..(part and "  ·  "..#part.rows or ""),"Waiting for "..cmd)
  end
  local tab=page.tab
  if page.sheetError then line("Not saved yet","Some readings may be missing.",t.hp) end
  if tab=="Overview" then
    local r=page.selected
    local state,due=timer(r)
    line(r.details or r.name,state,t.accent,true,nil,Reports.playable(r))
    if due then line("Local return time",due) end
    if not next(parts) then
      line("No saved readings yet","Play this character to start saving details.",t.muted)
      return lifetime(page,line,t)
    end
    block("exit","Last exit")
    if not parts.exit or parts.room and parts.room.at>parts.exit.at or r.active then block("room","Last room seen") end
    local last=parts.room
    if parts.exit and not r.active and (not last or parts.exit.at>=last.at) then last=parts.exit end
    if r.active and parts.exit and parts.exit.rows[1] then
      navigation(page,line,t,parts.exit.rows[1][1])
    elseif last then navigation(page,line,t,last.rows[1] and last.rows[1][1]) end
    block("wallet","Coins")
    local ready,damaged=0,0
    if parts.skills then
      for _,row in ipairs(parts.skills.rows) do if row[2]:match("·  0 left$") then ready=ready+1 end end
      line("Skills at zero uses",ready.." of "..#parts.skills.rows,ready>0 and t.jade or nil)
    end
    for _,key in ipairs({"gear","pack"}) do
      if parts[key] then
        for _,row in ipairs(parts[key].rows) do if repairs.condition(row[1]) then damaged=damaged+1 end end
      end
    end
    if damaged>0 then line("Damaged or broken",damaged.." items","#ff9588") end
    if page.orders and #page.orders>0 then line("Repairs",#page.orders.." outstanding") end
    local latest=0
    for _,key in ipairs({"hp","fatigue","carry","psi","web"}) do
      if parts[key] then latest=math.max(latest,parts[key].at) end
    end
    if latest>0 then
      line("Vitals","Latest reading  ·  "..stamp(latest),t.accent,true)
      for _,k in ipairs({"hp","fatigue","carry","psi","web"}) do
        local part=parts[k]
        if part and (k~="psi" and k~="web" or part.rows[1] and part.rows[1][2]~="0 / 0") then
          if latest-part.at>=60 then line("Observed",stamp(part.at),t.muted) end
          block(k)
        end
      end
    end
    block("food");block("water")
    block("combat","Combat");block("stance");block("faith","Religion");block("body","Character");block("attributes","Attributes")
    lifetime(page,line,t)
  elseif tab=="Skills" then
    list("skills","Skills","SKILLS")
  elseif tab=="Inventory" then
    block("wallet","Coins");block("weight")
    list("gear","Equipped","INVENTORY");list("pack","Carried","INVENTORY")
  elseif tab=="Magic" then
    list("spells","Prepared spells","INFO RUNESPELLS");list("runes","Runes","INFO MAGICK")
  elseif tab=="Banks" then
    -- Room IDs distinguish identical "Bank" titles. Even possibly shared
    -- boxes retain their own evidence and dates. Never add branch balances.
    local cities={["1453"]="Spur",["8329"]="Aerhauven",["7805"]="Edgewater",["258"]="Training Grounds"}
    local ids,rooms={},{}
    for k,part in pairs(parts) do
      local kind,id=k:match("^(%a+)(%d+)$")
      if id and (kind=="box" or kind=="moves" or kind=="balance") and part.rows[1] then
        if not rooms[id] then
          local title=part.rows[1][1]
          if cities[id] and title:match("^Bank +#") then title=cities[id].." · "..title end
          rooms[id]={label=title,at=0}
          ids[#ids+1]=id
        end
        local r=rooms[id]
        r.at=math.max(r.at,part.at)
        r[kind]=part.rows[1][2]
      end
    end
    table.sort(ids,function(a,b) return rooms[a].at>rooms[b].at or rooms[a].at==rooms[b].at and a<b end)
    local id=page.bank
    local r=rooms[id]
    if not r then
      line("Choose a bank","Separate readings by room. No combined totals.",t.accent,true)
      if #ids==0 then line("No readings yet","Ask a teller for a balance or request your box.") end
      for _,n in ipairs(ids) do
        local room=rooms[n]
        local box=room.box and "Box · "..room.box or "Box not inspected"
        if room.moves then box=box.."  ·  Changes recorded" end
        line("›  "..room.label.."  ·  "..stamp(room.at),(room.balance or "Balance unknown").."  /  "..box,t.text,false,n)
      end
    else
      line(r.label,"Last seen  ·  "..stamp(r.at),t.accent,true)
    end
    if (not id or id=="1453" or id=="2807") and (rooms["1453"] or rooms["2807"]) then
      line("Possible shared box","Spur and Treehaven may share a box. Check both dates.",t.accent)
    end
    line("Update a box","Use LOOK IN BOX after taking it from the teller.",t.muted)
    if r then
      local source=parts["box"..id] or parts["balance"..id] or parts["moves"..id]
      navigation(page,line,t,source and source.rows[1] and source.rows[1][1])
      if page.tools then Reports.links(page,line,t) end
      block("balance"..id,"Balance","No confirmed teller balance")
      block("moves"..id,"Box changes · latest 25")
      block("box"..id,"Box last inspected","No confirmed inspection")
    end
  elseif tab=="Repairs" then
    if page.repairError then line("Repairs · Not saved yet","Existing records preserved.",t.hp) end
    if not page.repairError and #page.orders==0 then line("No outstanding repairs recorded","",t.muted) end
    for _,o in ipairs(page.orders) do
      local ready=not o.pending and o.due<=os.time()
      line(o.name,o.pending and "Awaiting server time" or (ready and "Ready  ·  " or "Pickup  ·  ")..Server.formatLocal(o.due),
        ready and t.jade or t.accent,true)
      if page.tools then Reports.place(page,line,t,"repair shop",o) end
      line(o.shop,"Room #"..o.room..(o.fee and "  ·  "..o.fee.." silver" or ""))
    end
  end
end

function Panel.attach(View,label,place,wrap,input)
  local function create(v)
    local g,t=v.geyser,v.settings.theme
    local p={cells={}}
    v.account_buttons=p
    p.shade=label("DGHUD.Account.Shade",v.root,"background:rgba(0,0,0,0.65);",g)
    p.box=g.Container:new({name="DGHUD.Account",x=0,y=0,width=640,height=480},v.root)
    p.bg=label("DGHUD.Account.Background",p.box,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;",g)
    p.list=g.ScrollBox:new({name="DGHUD.Account.List",x=0,y=0,width=600,height=400},p.box)
    local function button(key,fn)
      p[key]=label("DGHUD.Account."..key,p.box,nil,g)
      if fn then p[key]:setClickCallback(function()
        if not v.disposed and v.account_page and v.account_buttons==p then fn(v.account_page) end
      end) end
    end
    button("title")
    button("titleIndex",function(q)
      if not q.key then return end
      reset(q)
      q.more=not q.more
      q.tab=q.more and "Goals" or "Overview"
      v:updateAccountInfo(true)
    end)
    p.input=input("DGHUD.Account.Query",p.box,g)
    local function submit(q,value)
      if not q.inputKey then return end
      local ok,err=Reports.submit(q,value)
      q.message=err or ok and q.tab=="Goals" and q.key and "Goal saved." or nil
      q.inputKey=nil
      v:updateAccountInfo(true)
      return true
    end
    p.input:setAction(function(value)
      if v.disposed or v.account_buttons~=p or not v.account_page then return true end
      return submit(v.account_page,value or p.input:getText())
    end)
    button("submit",function(q) submit(q,p.input:getText()) end)
    button("clear",function(q)
      if q.key and q.tab=="Goals" then p.input:print("");return end
      submit(q,"")
    end)
    button("close",function() v:hideAccountInfo() end)
    button("back",function(q)
      if q.bank and not q.fromFind then reset(q);v:updateAccountInfo(true)
      elseif q.key then
        q.savedParts=nil
        reset(q,true)
        q.key,q.more,q.fromFind=nil,nil,nil
        q.skip=q.returnSkip or 0;q.returnSkip=nil
        v:updateAccountInfo(true)
      else v:setColorMenuVisible(true) end
    end)
    local function change(q,step)
      if not q.index or #q.rows<2 then return end
      reset(q,true);q.fromFind=nil
      q.key=q.rows[(q.index-1+step)%#q.rows+1].key
      v:updateAccountInfo(true)
    end
    button("prev",function(q) change(q,-1) end)
    button("next",function(q) change(q,1) end)
    for _,group in ipairs({tabs,filters,extra}) do
      for _,key in ipairs(group) do
        button(key,function(q)
          reset(q)
          if q.key then q.tab=key;q.fromFind=nil else q.filter=key;q.savedParts=nil end
          v:updateAccountInfo(true)
        end)
      end
    end
    return p
  end

  function View:hideAccountInfo()
    self.account_page=nil
    local p=self.account_buttons
    if p then
      p.input:print("");p.input:hide();p.shade:hide();p.box:hide()
      for _,c in ipairs(p.cells) do
        c.key=nil;c.left:hide();c.right:hide()
      end
    end
    return true
  end
  function View:showAccountInfo()
    if not self.color_menu_visible or not self.options_action_callback or self.disposed then return end
    self:setColorMenuVisible(false)
    self.account_page={filter="All",tab="Overview"}
    return self:updateAccountInfo(true)
  end
  function View:updateAccountInfo(force)
    local q=self.account_page
    if not q or self.disposed then return end
    local rows,warn,saving,tools=self.options_action_callback("account_info")
    q.tools=tools
    if type(rows)~="table" then rows,warn={},true end
    local changed=force or rows~=q.rows or warn~=q.unsaved or saving~=q.saving
    if q.saving~=saving or tools and q.cachedActive~=tools.h.sheets.active then
      q.cachedActive=tools and tools.h.sheets.active
      q.savedParts=nil
    end
    q.saving=saving
    q.rows,q.unsaved=rows,warn
    q.index,q.selected=nil,nil
    if q.key then
      for i,r in ipairs(rows) do if r.key==q.key then q.index,q.selected=i,r;break end end
      if not q.index then reset(q,true);q.key=nil;q.more=nil;changed=true end
    end
    local sheet,orders,bad,version,progress
    if q.key then sheet,orders,bad,version,progress=self.options_action_callback("account_sheet",q.key) end
    local revision=sheet and sheet.revision
    local err=q.key and (not sheet or sheet.unsaved)
    local now=os.time()
    if q.tools and not q.key and (q.filter=="Timers" or q.filter=="Ready" or q.filter=="Find" or q.filter=="Wealth" or q.filter=="Compare") then
      local active=q.tools.h.sheets.active
      local current=q.tools.h.repairs.expected
      if current~=q.repairBytes or active~=q.current or active and active.revision~=q.currentRevision then changed=true end
      q.repairBytes,q.current,q.currentRevision=current,active,active and active.revision
    end
    if q.sheet and sheet and q.tab=="Gear" and (sheet~=q.sheet or q.gearReading~=sheet.parts.gear or q.packReading~=sheet.parts.pack) then
      q.gearA,q.gearB=nil,nil
    end
    if sheet then q.gearReading,q.packReading=sheet.parts.gear,sheet.parts.pack end
    if changed or progress~=q.progress or sheet~=q.sheet or revision~=q.revision or err~=q.sheetError
        or bad~=q.repairError or version~=q.orderVersion or q.nextDue and now>=q.nextDue then
      q.progress=progress
      q.sheet,q.revision,q.sheetError=sheet,revision,err
      q.orders,q.repairError,q.orderVersion=orders or {},bad,version
      q.nextDue=nil
      for _,o in ipairs(q.orders) do
        if not o.pending and o.due>now and (not q.nextDue or o.due<q.nextDue) then q.nextDue=o.due end
      end
      self:layoutAccountInfo(self.layout)
    end
    return true
  end
  function View:layoutAccountInfo(layout)
    local q,t=self.account_page,self.settings.theme
    if not layout or not q then return end
    local p=self.account_buttons or create(self)
    local sw,sh=layout.window_width,layout.window_height
    local w,h=math.min(750,sw-10),math.min(565,sh-10)
    local compact=w<510 or h<320
    local font,step=compact and 11 or 13,compact and 25 or 34
    place(p.shade,0,0,sw,sh)
    place(p.box,math.floor((sw-w)/2),math.floor((sh-h)/2),w,h)
    place(p.bg,0,0,w,h)
    local function control(key,text,x,y,width,on)
      local b=p[key]
      b:setStyleSheet("background:"..(on and t.jade or t.panel)..";color:"..(on and "#081710" or t.text)..
        ";border:1px solid "..t.border..";border-radius:4px;")
      b:echo(View.withFont("<center><b>"..text.."</b></center>",font))
      place(b,x,y,width,step-3)
    end
    local edge,top=compact and 58 or math.min(108,math.floor(w*.15)),7
    control("back",q.fromFind and "‹ Find" or q.bank and "‹ Banks" or q.key and "‹ List" or "‹ Options",7,top,edge)
    control("close","Close",w-edge-7,top,edge)
    local title=q.selected and q.selected.name or "Account Info"
    local ready=0
    if q.selected then
      if Reports.playable(q.selected) then title=title.."  ·  READY";ready=1 end
    else
      for _,r in ipairs(q.rows) do if Reports.playable(r) then ready=ready+1 end end
      if ready>0 then title=title.."  ·  "..ready.." READY" end
    end
    local slot=w-2*edge-24
    local fitted,nTitle=wrap(title,slot,font)
    local titleHeight=math.max(step-3,nTitle*(font+4))
    p.title:echo(View.withFont("<center><b>"..fitted.."</b></center>",font))
    local highlight="background:#12452e;color:#8affb1;"
    p.title:setStyleSheet(ready>0 and highlight.."border-radius:4px;" or "color:"..t.accent..";background:transparent;")
    place(p.title,edge+12,top,slot,titleHeight)
    top=top+titleHeight+3
    for _,group in ipairs({tabs,filters,extra}) do for _,key in ipairs(group) do p[key]:hide() end end
    if q.key then
      control("prev","‹ Previous",7,top,edge+12)
      control("next","Next ›",w-edge-19,top,edge+12)
      local caption=q.more and "‹ Details" or "Tools ›"
      if w>=660 and not compact then caption=q.index.." / "..#q.rows.."  ·  "..(q.more and "‹ Details" or "Goals, gear, shops, hunts & sessions ›") end
      local width=w-2*edge-46
      control("titleIndex",caption,edge+23,top,width)
      top=top+step
    else p.prev:hide();p.next:hide();p.titleIndex:hide() end
    local group=q.key and (q.more and extra or tabs) or filters
    local cols=compact and 3 or #group
    for i,k in ipairs(group) do
      local x=7+math.floor((i-1)%cols*(w-14)/cols)
      local x2=7+math.floor(((i-1)%cols+1)*(w-14)/cols)
      control(k,k,x,top,x2-x-3,k==(q.key and q.tab or q.filter))
      if i%cols==0 or i==#group then top=top+step end
    end
    local form=(q.key and (q.tab=="Goals" or q.tab=="Shops" or q.tab=="Gear") and q.tab) or
      (not q.key and q.filter=="Find" and "Find")
    if form then
      if q.inputKey~=form then
        q.inputKey=form
        local value=({Find=q.query,Gear=q.gearQuery,Shops=q.shopQuery})[form]
        p.input:print(value or "")
      end
      local bw=compact and 46 or 78
      place(p.input,7,top,w-2*bw-20,step-3)
      control("submit",form=="Goals" and "Save" or "Find",w-2*bw-10,top,bw)
      control("clear","Clear",w-bw-7,top,bw)
      top=top+step
    else
      q.inputKey=nil;p.input:hide();p.submit:hide();p.clear:hide()
    end
    place(p.list,7,top+2,w-14,math.max(14,h-top-10))
    local y,used,width=0,0,w-40
    local function line(left,right,color,heading,key,playable)
      used=used+1
      local c=p.cells[used]
      if not c then
        c={}
        p.cells[used]=c
        for _,side in ipairs({"left","right"}) do
          c[side]=label("DGHUD.Account."..used..side,p.list,nil,self.geyser)
          c[side]:setClickCallback(function()
            local page=self.account_page
            if self.disposed or not page or not c.key then return end
            if type(c.key)=="table" then
              local a=c.key
              page.message=nil
              if a.jump then
                page.returnSkip=page.skip
                reset(page,true)
                page.fromFind=page.filter=="Find"
                page.key,page.tab,page.bank=a.jump,a.tab,a.bank
              else
                local ok,err=Reports.apply(page,a)
                if a.route and ok then return self:hideAccountInfo() end
                page.message=err
              end
            elseif page.key then
              if page.tab~="Banks" or page.bank then return end
              page.bank=c.key
            else reset(page,true);page.key=c.key;page.tab="Overview" end
            self:updateAccountInfo(true)
          end)
        end
      end
      c.key=key
      local split=right and right~="" and width>=400
      local lw=split and math.floor(width*.47) or width
      local rw=split and width-lw or width
      local a,n=wrap(left,lw-8,font)
      local b,m=wrap(right or "",rw-8,font)
      if key or heading then a="<b>"..a.."</b>" end
      if playable then b="<b>"..b.."</b>" end
      if not split and b~="" then a=a.."<br>"..b;n=n+m end
      local height=(split and math.max(n,m) or n)*(font+6)+(key and 14 or 8)
      local style="background:"..(heading and "#17362c" or used%2==0 and "#12211c" or t.panel)..";border:none;padding:0 4px;color:"
      local bright=playable and highlight.."border:none;padding:0 4px;"
      c.left:setStyleSheet(bright or style..(color or t.text)..";")
      c.left:echo(View.withFont(a,font))
      place(c.left,0,y,lw,height)
      if split then
        c.right:setStyleSheet(bright or style..(heading and t.text or color or t.text)..";")
        c.right:echo(View.withFont("<div align='right'>"..b.."</div>",font))
        place(c.right,lw,y,rw,height)
      else c.right:hide() end
      y=y+height+(key and 4 or 1)
    end
    if q.saving==false then line("History is off","New details stay in this session.",t.accent) end
    if q.unsaved then line("Not saved yet","Keep Mudlet open while checking DGHUDData.",t.hp) end
    if q.message then line(q.message,"",t.accent,true) end
    if Reports.draw(q,line,t) then
      -- Account reports provide their own headings and actions.
    elseif q.selected then details(q,line,t)
    else
      line(#q.rows.." characters on this profile","Choose a name  ·  Local time",t.accent,true)
      local count=0
      for _,r in ipairs(q.rows) do
        if q.filter=="All" or q.filter=="Timers" and r.minutes or q.filter=="Ready" and Reports.playable(r) then
          local state,due=timer(r)
          local extra=r.details and r.details~="— · —" and "  ·  "..r.details or ""
          line("›  "..r.name..extra,state..(due and "  ·  "..due or ""),
            r.active and t.jade or r.kind=="death" and "#ff9588" or t.text,false,r.key,Reports.playable(r))
          count=count+1
        end
      end
      if count==0 then line(#q.rows==0 and "Select a character to populate this list." or "No matching timers.","",t.muted) end
    end
    for i=used+1,#p.cells do local c=p.cells[i];c.key=nil;c.left:hide();c.right:hide() end
    if p.shade.raise then p.shade:raise() end
    if p.box.raiseAll then p.box:raiseAll()
    else
      for _,b in ipairs({p.bg,p.list,p.title,p.close,p.back,p.prev,p.next,p.titleIndex}) do if b.raise then b:raise() end end
      for _,k in ipairs(group) do if p[k].raise then p[k]:raise() end end
      if form then
        for _,b in ipairs({p.input,p.submit,p.clear}) do if b.raise then b:raise() end end
      end
    end
  end
end
return Panel
