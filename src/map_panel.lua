-- Shared popup for map controls and the current collection's private statistics.
local List=require("map_list")
local Panel={}
local tabs={"Map","Tools","Insights","Travel"}
local function text(s)
  return (tostring(s or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;"))
end
local function caption(w,s,color,size)
  w:echo('<center><span style="font-size:'..(size or 12)..'px;color:'..(color or "#cce5d8")..'"><b>'..text(s)..'</b></span></center>')
end
local function show(w,x,y,width,height)
  w:move(x,y)
  w:resize(math.max(1,width),math.max(1,height))
  w:show()
  w:raise()
end
local function action(v,kind,...)
  if v.map_settings_visible and v.map_settings_action_callback then
    return v.map_settings_action_callback(kind,...)
  end
end

local function insights(v)
  return v.map_settings_visible and v.map_ui.tab=="Insights"
end

local function rows(v,offset)
  local ui=v.map_ui
  local data=ui.data
  for i=1,math.min(ui.capacity,#ui.list) do
    local row,item=ui.rows[i],ui.list[offset+i]
    row.item=item
    if item then
      -- Only query visible rows, and only once per snapshot. No movement.
      item.place=item.place or action(v,"place",data.key,item.id,data.current) or {}
      local target="#"..item.id.."  "..(item.place.name or "Unknown room")
      local area=data.areas and data.areas[item.place.area]
      if area then target=target.."  ·  "..area end
      local steps=item.place.steps
      row.room:echo('<nobr><span style="font-size:12px;color:#e2eee7">&nbsp;'..text(target)..'</span></nobr>')
      row.room:setToolTip(text("Preview "..target.." on the Large Map"))
      caption(row.visits,item.count,"#f4d287")
      caption(row.steps,steps==0 and "Here" or steps or "—","#9ddbc1")
      caption(row.star,item.pin and "★" or "☆",item.pin and "#ffcc64" or "#98ac9f",16)
      row.star:setToolTip(text((item.pin and "Unpin " or "Pin ")..target))
    else
      for _,cell in ipairs(row) do cell:echo("");cell:setToolTip("") end
    end
  end
end

local function update(v,keep)
  local ui=v.map_ui
  ui.data=action(v,"summary",ui.only)
  ui.list={}
  if ui.data then
    for _,r in ipairs(ui.data.rows) do
      if not ui.only or r.pin then ui.list[#ui.list+1]=r end
    end
  end
  if not keep then ui.scroll:reset() end
end

function Panel.refresh(v,keep)
  if not insights(v) then return end
  update(v,keep)
  v:layoutMapSettings(v.layout)
end

function Panel.create(v,make)
  local ui={travelButtons={},rows={},elements={},tabs={},sections={},tab="Map"}
  v.map_ui=ui
  local function widget(key,parent,style)
    local w=make("DGHUD.MapSettings."..key,parent or v.map_settings_panel,
      "border-radius:4px;border:0px;background:"..(style or "#1c332b")..";",v.geyser)
    ui.elements[#ui.elements+1]=w
    w:hide()
    return w
  end
  ui.widget=widget
  for _,name in ipairs(tabs) do
    local w=widget("Tab"..name)
    ui.tabs[name]=w
    w:setClickCallback(function()
      if not v.map_settings_visible or ui.tab==name then return end
      ui.tab=name
      v.map_settings_status_text=nil
      if name=="Insights" then update(v) end
      if name=="Travel" then ui.travel=action(v,"travelSummary") end
      v:layoutMapSettings(v.layout)
    end)
  end
  for i=1,4 do ui.sections[i]=widget("Section"..i,v.map_settings_content,"#162820") end
  for _,name in ipairs({"totals","refresh","favorites","room","visits","steps","empty","track","thumb","close"}) do
    ui[name]=widget(name,nil,name=="thumb" and "#68af91" or name=="track" and "#14221c" or nil)
  end
  ui.scroll=List.new(ui.track,ui.thumb,function() return insights(v) end,function(offset) rows(v,offset) end)
  ui.favorites:setClickCallback(function()
    if not insights(v) then return end
    ui.only=not ui.only
    Panel.refresh(v)
  end)
  ui.refresh:setClickCallback(function()
    if insights(v) then v.map_settings_status_text=nil;Panel.refresh(v,true) end
  end)
  ui.close:setClickCallback(function() v:hideMapSettings() end)
end

function Panel.open(v,tab)
  local ui=v.map_ui
  ui.tab,ui.only,ui.data,ui.list=tab or "Map",false,nil,{}
  if insights(v) then update(v) end
end

local function newRow(v,i)
  local ui=v.map_ui
  local row={}
  for _,name in ipairs({"star","room","visits","steps"}) do
    local w=ui.widget(name..i,nil,i%2==1 and "#12251d" or "#182e26")
    row[name]=w
    row[#row+1]=w
    ui.scroll:bind(w)
  end
  row.star:setClickCallback(function(e)
    if not insights(v) or not row.item or (e and e.button and e.button~="LeftButton") then return end
    local result=action(v,"pin",ui.data.key,row.item.id)
    v.map_settings_status_text=result or "Map changed. Refresh the list."
    Panel.refresh(v,true)
  end)
  row.room:setClickCallback(function(e)
    if not insights(v) or not row.item or (e and e.button and e.button~="LeftButton") then return end
    local ok,err=action(v,"locate",ui.data.key,row.item.id)
    if ok then v:hideMapSettings()
    else v.map_settings_status_text=err or "Room unavailable on this map.";v:renderMapSettings(false) end
  end)
  ui.rows[i]=row
  return row
end

local function layoutInsights(v,w,h)
  local ui=v.map_ui
  local data=ui.data
  local small=w<480
  local numbers=small and 48 or 88
  ui.capacity=math.max(1,math.min(20,math.floor((h-196)/28)))
  local roomWidth=w-58-2*numbers-(#ui.list>ui.capacity and 14 or 0)
  local left=14
  local visits=left+30+roomWidth
  local steps=visits+numbers
  show(ui.totals,left,84,w-104,28)
  show(ui.refresh,w-86,84,72,28)
  caption(ui.refresh,"Refresh")
  local function amount(n,unit) return n.." "..unit..(n==1 and "" or "s") end
  local title=data and (amount(data.visits,"walk").."  ·  "..amount(data.unique,small and "goal" or "destination")..(small and "" or
    "  ·  "..amount(data.count,"favorite").."  ·  Steps from "..(data.current and "#"..data.current or "—"))) or "No active character or map"
  if data and data.character and w>=600 then title=data.character.."  ·  "..title end
  caption(ui.totals,title,"#efcc83",small and 10 or 12)
  local function cols(r,y,heading)
    show(heading and r.favorites or r.star,left,y,28,26)
    show(r.room,left+30,y,roomWidth-2,26)
    show(r.visits,visits,y,numbers-2,26)
    show(r.steps,steps,y,numbers-2,26)
  end
  cols(ui,116,true)
  caption(ui.favorites,ui.only and "★" or "☆","#ffd276",16)
  ui.favorites:setToolTip(ui.only and "Show all rooms" or "Show favorites only")
  caption(ui.room,ui.only and "Favorites" or "Autowalk destinations")
  caption(ui.visits,"Walks")
  ui.visits:setToolTip("Completed autowalks to this destination by the current character.")
  caption(ui.steps,"Steps")
  ui.steps:setToolTip("Mapped steps from your current room. A dash means no route was confirmed.")
  if #ui.list==0 then
    show(ui.empty,14,146,w-28,math.max(28,h-196))
    caption(ui.empty,not data and "Enter the game and enable mapping." or
      ui.only and "Star a room to pin it here." or "Finish an autowalk to begin.")
  else
    for i=1,math.min(ui.capacity,#ui.list) do cols(ui.rows[i] or newRow(v,i),146+(i-1)*28) end
  end
  ui.scroll:layout(#ui.list,ui.capacity,ui.capacity*28-2,function(obj,y,height)
    show(obj,w-24,146+y,10,height)
  end)
end

local function layoutSettings(v,w,h,font)
  local ui=v.map_ui
  local content=v.map_settings_content
  local t=v.settings.theme
  local columns=w>=530 and 2 or 1
  local full=w-48
  local cw=math.floor((full-10*(columns-1))/columns)
  local y,section=0,0
  local style="background:#080f0b;border:1px solid "..t.border..";border-radius:4px;color:"..t.text..";font-size:"..font.."px;"
  show(content,14,84,w-28,h-158)
  local function heading(s)
    section=section+1
    local label=ui.sections[section]
    show(label,0,y,full,24)
    label:echo('<span style="color:#efcb86;font-size:12px"><b>&nbsp; '..text(s)..'</b></span>')
    y=y+30
  end
  local function group(items,height)
    for i,key in ipairs(items) do
      local x=((i-1)%columns)*(cw+10)
      local top=y+math.floor((i-1)/columns)*height
      local field=v.map_settings_fields[key]
      if field then
        show(field.caption,x,top,cw,18)
        show(field.input,x,top+19,cw,26)
        field.input:setStyleSheet(style)
      else
        show(v.map_settings_toggles[key] or v["map_settings_"..key],x,top,cw,height-6)
      end
    end
    y=y+math.ceil(#items/columns)*height+6
  end
  if ui.tab=="Map" then
    heading("Map selection")
    group(v.map_settings_change and {"change","library"} or {"library"},40)
    if v.map_settings_reset then
      show(v.map_settings_reset,0,y,full,32)
      y=y+38
    end
    heading("Embedded map")
    show(v.map_settings_toggles.enabled,0,y,full,32)
    y=y+38
    if w>=640 then
      local fieldWidth=math.floor((full-20)/3)
      for i,key in ipairs({"height_percent","minimum_height","maximum_height"}) do
        local x=(i-1)*(fieldWidth+10)
        local field=v.map_settings_fields[key]
        show(field.caption,x,y,fieldWidth,18)
        show(field.input,x,y+19,fieldWidth,26)
        field.input:setStyleSheet(style)
      end
      y=y+58
    else group({"height_percent","minimum_height","maximum_height"},52) end
    heading("Walking and special exits")
    group({"walk_timeout","special_timeout"},52)
    if v.map_settings_draft.native_zoom then
      heading("Mudlet native map zoom")
      group({"zoom_step","zoom_min","zoom_max"},52)
    end
  else
    heading("Start a separate submap after")
    group({"gate","portal","door","arch","path","other"},38)
    heading("Names on this map")
    for _,part in ipairs({"area","subarea"}) do
      local field=v["map_settings_"..part.."_name"]
      local button=v["map_settings_rename_"..part]
      local bw=math.min(154,math.floor(full*.45))
      show(field,0,y,full-bw-8,30)
      show(button,full-bw,y,bw,30)
      field:setStyleSheet(style)
      y=y+38
    end
    y=y+6
    heading("Map cleanup")
    group({"clear_current","clear_all"},42)
  end
  content.content_height=y
end

-- A separate tab keeps immediate per-character actions out of the map
-- settings draft. Bind each button to the character and map shown.
local function layoutTravel(v,w,h)
  local ui=v.map_ui
  local t=ui.travel
  if not t then
    show(ui.empty,14,90,w-28,42)
    caption(ui.empty,"Enter the game and enable the mapper to use Travel.")
    return
  end
  local rowHeight=math.min(35,math.max(19,math.floor((h-140)/11)))
  local top=84
  local function line(items)
    local width=math.floor((w-28-(#items-1)*5)/#items)
    for i,item in ipairs(items) do
      local key,label,selected=item[1],item[2],item[3]
      local b=ui.travelButtons[key]
      if not b then
        b=ui.widget("Travel."..key)
        ui.travelButtons[key]=b
        if key:sub(1,1)~="_" then
          b:setClickCallback(function()
            if not v.map_settings_visible or ui.tab~="Travel" or not ui.travel or not b.enabled then return end
            v.map_settings_status_text=action(v,"travel",key,ui.travel.key,ui.travel) or "Travel unavailable."
            ui.travel=action(v,"travelSummary")
            v:layoutMapSettings(v.layout)
          end)
        end
      end
      b.enabled=label~=""
      show(b,14+(i-1)*(width+5),top,width,rowHeight-3)
      local info=key:sub(1,1)=="_"
      b:setStyleSheet("border-radius:4px;background:"..(info and "#0e1b16" or selected and "#285949" or "#1a3028")..";")
      caption(b,label,info and "#f3cb87" or selected and "#adffdb" or "#d1e6dd",w<520 and 10 or 12)
      if b.setToolTip then b:setToolTip(text(label)) end
    end
    top=top+rowHeight
  end
  line({{"_mode","ROUTE   ·   Preferences save for this character and map"}})
  line({{"standard","Standard",t.mode=="standard"},{"shortest","Shortest",t.mode=="shortest"},
    {"fastest","Fastest",t.mode=="fastest"},{"dry",w<530 and "Dry only" or "Avoid swimming",t.mode=="dry"}})
  line({{"auto","Auto detour "..(t.auto and "ON" or "OFF"),t.auto},{"danger",t.danger and "Unflag here" or "Avoid here",t.danger},
    {"flags","Flags ("..t.dangerCount..")"}})
  line({{"sethome","Set home here"},{"home",t.home and "Walk home #"..t.home or "Home unset"},{"return","Return trip"}})
  if t.shore then
    line({{"escape","Emergency Shore   ·   Go to #"..t.shore.." once",true}})
  else
    line({{"_service","WALK TO NEAREST   ·   Find shore previews first"}})
  end
  line({{"bank","Bank"},{"trainer","Trainer"},{"healer","Healer"}})
  line({{"repair","Repair"},{"merchant","Merchant"},{"shore","Find shore"}})
  local pace=t.pace
  local stats=("%d steps   ·   %d walked   ·   %d swam"):format(t.steps,t.steps-t.swims,t.swims)
  if pace and (pace.walkCount>0 or pace.swimCount>0) then
    if w<520 then stats=("%d steps · %d swims"):format(t.steps,t.swims) end
    if pace.walkCount>0 then stats=stats..("  ·  Walk %.2fs"):format(pace.walk/1000) end
    if pace.swimCount>0 then stats=stats..("  ·  Swim %.1fs"):format(pace.swim/1000) end
  end
  line({{"_stats",stats}})
  local coverage=t.total and ("%d rooms seen   ·   %d unseen"):format(t.covered,t.total-t.covered) or "Coverage unavailable"
  line({{"_count",coverage},{"_issues",t.block and ("Blocks: #"..t.block.." "..t.blockCmd.." ×"..t.blockCount) or "No blocked exits"}})
  line({{"history","Trip history  ·  Show last 10 routes in the main window"}})
  for i=1,math.min(10,#t.recent) do
    if top+rowHeight>h-45 then break end
    line({{"recent "..i,"Walk   ·   "..t.recent[i]}})
  end
end

function Panel.layout(v,layout)
  local ui=v.map_ui
  local widgets={v.map_settings_overlay,v.map_settings_panel,v.map_settings_bg,v.map_settings_content,
    v.map_settings_title,v.map_settings_status,v.map_settings_save,v.map_settings_cancel,
    v.map_settings_library,v.map_settings_clear_current,v.map_settings_clear_all,
    v.map_settings_area_name,v.map_settings_subarea_name,v.map_settings_rename_area,v.map_settings_rename_subarea}
  if v.map_settings_change then widgets[#widgets+1]=v.map_settings_change end
  if v.map_settings_reset then widgets[#widgets+1]=v.map_settings_reset end
  for _,f in pairs(v.map_settings_fields) do widgets[#widgets+1]=f.caption;widgets[#widgets+1]=f.input end
  for _,b in pairs(v.map_settings_toggles) do widgets[#widgets+1]=b end
  if not v.map_settings_visible then
    for _,w in ipairs(widgets) do w:hide() end
    for _,w in ipairs(ui.elements) do w:hide() end
    ui.data,ui.list=nil,{}
    for _,row in ipairs(ui.rows) do row.item=nil end
    return true
  end
  local width,height=layout.window_width or 1200,layout.window_height or 800
  local margin=layout.mode=="compact" and 8 or 18
  local w,h=math.min(740,width-margin*2),math.min((ui.tab=="Insights" or ui.tab=="Travel") and 596 or 540,height-margin*2)
  local font=math.max(11,math.min(14,(layout.body_font or 14)-2))
  show(v.map_settings_overlay,0,0,width,height)
  show(v.map_settings_panel,math.floor((width-w)/2),math.floor((height-h)/2),w,h)
  show(v.map_settings_bg,0,0,w,h)
  show(v.map_settings_title,16,7,w-72,32)
  caption(v.map_settings_title,ui.tab=="Insights" and "MAP INSIGHTS" or "MAP SETTINGS","#efcb86",16)
  -- Geyser can re-show children when the panel or scroll box becomes visible.
  for i=6,#widgets do widgets[i]:hide() end
  for _,wgt in ipairs(ui.elements) do wgt:hide() end
  show(ui.close,w-48,8,34,28)
  caption(ui.close,"×","#e3eee6",18)
  local widthTab=math.floor((w-28-6*(#tabs-1))/#tabs)
  for i,name in ipairs(tabs) do
    local button=ui.tabs[name]
    show(button,14+(widthTab+6)*(i-1),44,widthTab,32)
    button:setStyleSheet("border-radius:4px;background:"..(name==ui.tab and "#2a5744" or "#14231e")..";")
    caption(button,name,name==ui.tab and "#adf1ca" or "#a9bdb2")
  end
  if ui.tab=="Travel" then
    v.map_settings_content:hide()
    layoutTravel(v,w,h)
    show(v.map_settings_status,14,h-44,w-28,36)
  elseif ui.tab=="Insights" then
    v.map_settings_content:hide()
    layoutInsights(v,w,h)
    show(v.map_settings_status,14,h-44,w-28,36)
  else
    layoutSettings(v,w,h,font)
    show(v.map_settings_status,14,h-74,w-28,30)
    local bw=math.min(125,math.floor((w-36)/2))
    show(v.map_settings_cancel,w-22-bw*2,h-40,bw,30)
    show(v.map_settings_save,w-14-bw,h-40,bw,30)
    caption(v.map_settings_cancel,"Cancel")
    caption(v.map_settings_save,"Save changes","#98e7c1")
  end
  v:renderMapSettings(false)
  return true
end

return Panel
