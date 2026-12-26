-- Condition lists are a projection of the last complete inventory. Repair
-- tickets have their own lifecycle because those items are with the smithy.
local Repairs=require("repairs")
local Server=require("server_time")
local Care={}
Care.keys={"equipped","carried","damaged","repair"}
Care.tabs={
  equipped={"Equipped","Equip","EQ","Show equipped items"},
  carried={"Carried","Carry","Bag","Show carried items"},
  damaged={"Damaged","Dmg","Dmg","Show damaged and broken items in both lists"},
  repair={"Repair","Repair","Rep","Show repairs, pickup times and shops"},
}
function Care.tab(key,width,font)
  local labels=Care.tabs[key]
  local size=math.max(9,math.min(font,math.floor((width-4)/5.2)))
  for i=1,3 do
    if #labels[i]*size*.65<=width-3 or i==3 then return labels[i],size end
  end
end

function Care.signature(view,inventory,parts)
  if view.inventory_active~="repair" and view.inventory_active~="damaged" then return end
  parts[#parts+1]=tostring(view.list_viewport_width)
  parts[#parts+1]=tostring(view.list_character_width)
  if view.inventory_active=="repair" then
    parts[#parts+1]=tostring(inventory.repairs_unsaved)
    for _,order in ipairs(inventory.repairs or {}) do
      parts[#parts+1]=tostring(order)..":"..tostring(order.ready)..":"..tostring(order.pending)..":"..tostring(order.due)
    end
  end
end

local function title(name)
  return (name:gsub("^%l",string.upper):gsub(" %l",string.upper))
end
local function wrap(lines,text,columns,color,escape)
  local line=""
  local function emit()
    local safe=escape(line)
    lines[#lines+1]=color and "<span style='color:"..color.."'><b>"..safe.."</b></span>" or safe
  end
  -- Keep short groups such as the date and room number together where
  -- possible. Fall back to individual words on small split-screen panes.
  local function add(word)
    if line~="" and #line+1+#word>columns then emit();line="" end
    line=line=="" and word or line.." "..word
  end
  for _,part in ipairs(type(text)=="table" and text or {text}) do
    if #part<=columns then add(part)
    else for word in part:gmatch("%S+") do add(word) end end
  end
  if line~="" then emit() end
end
local function wear(items,columns,t,escape)
  local groups={damaged={},broken={}}
  for _,item in ipairs(items or {}) do
    local kind,name=Repairs.condition(item.name)
    if kind then groups[kind][#groups[kind]+1]=title(name) end
  end
  local lines={}
  for _,key in ipairs({"damaged","broken"}) do
    wrap(lines,title(key)..":",columns,key=="damaged" and t.accent or t.hp,escape)
    if #groups[key]==0 then lines[#lines+1]="<span style='color:"..t.muted.."'>None</span>" end
    for _,name in ipairs(groups[key]) do wrap(lines,name,columns,nil,escape) end
    if key=="damaged" then lines[#lines+1]="&nbsp;" end
  end
  return lines
end

function Care.render(view,inventory,label,place,escape)
  local active=view.inventory_active
  local cards=view.repair_cards or {}
  view.repair_cards=cards
  local t=view.settings.theme
  local font=view.layout.list_font
  local height=math.max(view.layout.list_row_height,math.ceil(font*1.35))
  local width=math.max(1,view.list_viewport_width or 1)
  local columns=math.max(6,math.floor((width-6)/math.max(1,view.list_character_width or font)))
  local orders=active=="repair" and inventory.repairs or {}
  for i=#orders+1,#cards do
    local card=cards[i]
    if card.order then card.body:echo("");card.body:hide();card.button:hide();card.order=nil end
  end
  view.inventory_care_height=nil
  if active=="damaged" then
    local lines=wear(inventory.items,columns,t,escape)
    view.inventory_care_height=#lines*height
    return lines
  end
  if active~="repair" then return end
  local header={}
  if inventory.repairs_unsaved then wrap(header,"Repair storage unavailable",columns,t.accent,escape) end
  if #orders==0 then wrap(header,"No repairs recorded.",columns,t.muted,escape) end
  local y=#header*height
  for i,order in ipairs(orders) do
    local card=cards[i]
    if not card then
      local base="DGHUD.Inventory.Repair."..i
      card={body=label(base,view.inventory_content,nil,view.geyser),
        button=label(base..".Collected",view.inventory_content,nil,view.geyser)}
      cards[i]=card
      card.button:setClickCallback(function()
        if view.disposed or view.inventory_active~="repair" or not card.order or not card.order.ready then return end
        if view.options_action_callback then return view.options_action_callback("repair_collected",card.order) end
      end)
      if card.button.setToolTip then card.button:setToolTip("Remove this reminder after pickup. Sends no game command.") end
    end
    card.order=order
    local lines={}
    local details={title(order.name)..":"}
    if order.pending then details[2]="Waiting for TIME"
    else
      local stamp=Server.format(order.due).."."
      details[2]="Pickup after"
      if #stamp<=columns then details[3]=stamp
      else details[3],details[4],details[5]=stamp:match("^(.-) (%d%d:%d%d:%d%d) (.+)$") end
    end
    wrap(lines,details,columns,order.ready and t.jade or t.accent,escape)
    local shop=order.shop~="" and order.shop or "Unknown shop"
    local room=order.room>0 and tostring(order.room) or "Room unknown"
    local address=shop.." - "..room
    local location=#address<=columns and {"- Location:",address} or {"- Location:",shop,"- "..room}
    wrap(lines,location,columns,nil,escape)
    card.body:setStyleSheet("background:transparent;color:"..t.text..";border-bottom:1px solid "..t.border..";")
    if card.body.setFont then card.body:setFont(view.list_font_family) end
    card.body:echo(view.withFont(table.concat(lines,"<br>"),font))
    place(card.body,0,y,width,#lines*height+4)
    y=y+#lines*height+4
    if order.ready then
      card.button:setStyleSheet("background:#193024;color:"..t.jade..";border:1px solid "..t.jade..";border-radius:4px;")
      card.button:echo(view.withFont("<center><b>Mark picked up</b></center>",font))
      place(card.button,0,y,width,height+6)
      y=y+height+6
    else card.button:hide() end
    y=y+5
  end
  view.inventory_care_height=y
  return header
end
return Care
