-- Map choice is separate from the native area selector and all movement.
local Picker={}
local function safe(text)
  return tostring(text or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")
end
function Picker.close(hud)
  local widgets=hud.world_widgets
  hud.world_widgets=nil
  if widgets then
    for i=#widgets,1,-1 do
      local w=widgets[i]
      w:hide()
      if w.delete then pcall(w.delete,w) end
    end
  end
end

local function report(hud,why)
  if hud.adapter.reportCommandError then hud.adapter:reportCommandError(tostring(why or "Could not change maps.")) end
  return nil,why
end
function Picker.action(hud,action)
  if not hud.started then return end
  local world=require("world_map")
  Picker.close(hud)
  if action=="keep" then return world.keep(hud) end
  if action=="preview" then
    local data,why=world.preview(hud)
    if not data then return report(hud,why) end
    local viewer,err=hud:openLargeMap(data)
    if not viewer then return report(hud,err) end
    return viewer
  end
  if action=="use" or action=="blank" then
    local item,why
    if action=="use" then item,why=world.use(hud)
    else item,why=hud:newPersonalMap() end
    if not item then return report(hud,why) end
    hud:presentMapCollections()
    if hud.reportMapTransfer then hud:reportMapTransfer("Now using "..item.name..". Change maps in Map Settings.",false) end
    return item
  end
  if action=="collections" or action=="library" then
    hud:presentMapCollections()
    hud.view:showMapLibrary()
    local ok,err=hud.view:setMapLibraryMode(action)
    if ok and action=="library" and hud.view.map_library_action_callback then
      return hud.view.map_library_action_callback("browse")
    end
    return ok,err
  end
  if action=="editor" then
    hud.native_map=not hud.native_map
    require("world_embed").schedule(hud,true)
    return true
  end
end

function Picker.open(hud,notice)
  if not hud.started or not hud.view or not Geyser or not Geyser.Label then return nil,"Map controls unavailable." end
  if notice and (hud.large_map_view_id or hud.world_widgets or hud.view.map_settings_visible or hud.view.map_library_visible) then return end
  Picker.close(hud)
  hud:closeLargeMap()
  if hud.view.hideMapSettings then hud.view:hideMapSettings() end
  if hud.view.hideMapLibrary then hud.view:hideMapLibrary() end
  if hud.view.setColorMenuVisible then hud.view:setColorMenuVisible(false) end
  local active=hud.map_collections and hud.map_collections:active()
  local name=active and active.name or "Native map"
  local count=active and active.snapshot and active.snapshot.room_count
  local ww,wh=getMainWindowSize()
  local width=math.min(496,math.max(260,ww-20))
  -- Reserve the credit before sizing the controls, including the first-run choice.
  local narrow=width<420
  local wrap=narrow and "<br>" or " "
  local credit="<font color='#eab558'>4k+ rooms across 25 areas.</font><br>"..
    "World Map layout and labels"..wrap.."are in large part from the<br>"..
    "Merlin Client starter map,"..wrap.."mapped by <b>Daemon</b>.<br>Used with permission."
  local creditH=(narrow and 6 or 4)*17+4
  local rows=notice and 2 or 4
  local top=wh<370 and 56 or 70
  local step=math.min(46,math.max(24,math.floor((wh-top-creditH-34)/rows)))
  local footer=top+rows*step
  local height=footer+creditH+26
  local x,y=math.floor((ww-width)/2),math.max(0,math.floor((wh-height)/2))
  local widgets={}
  hud.world_widgets=widgets
  local function add(id,left,top,w,h,html,action)
    local item=Geyser.Label:new({name="DGHUD.World.Picker."..id,x=x+left,y=y+top,width=w,height=h})
    widgets[#widgets+1]=item
    local bg=action and (action=="use" and "#21533e" or "#172c26") or "#0e1916"
    local border=action and "#50796b" or id=="panel" and "#aa8750" or "transparent"
    item:setStyleSheet("background-color:"..bg..";border:1px solid "..border..";border-radius:5px;color:#e8f4f0;font-size:12px;")
    item:echo("<center>"..html.."</center>")
    if action then
      item:setClickCallback(function()
        if hud.world_widgets~=widgets then return end
        local ok,why=pcall(Picker.action,hud,action)
        if not ok then report(hud,why) end
      end)
    end
    item:show()
    item:raise()
    return item
  end
  add("panel",0,0,width,height,"")
  add("heading",8,5,width-16,23,"<b><font color='#eab558'>"..(notice and "Dragons Gate World Map is ready" or "Change Map").."</font></b>")
  local display=#name>36 and name:sub(1,33):gsub("[\194-\244][\128-\191]*$","").."…" or name
  add("current",8,28,width-16,top-32,"Active · "..safe(display)..(count and " · "..count.." rooms" or ""))
  local cell=math.floor((width-30)/2)
  local function pair(n,a,text,b,other)
    local row=top+n*step
    add(a,11,row,cell,step-5,text,a)
    add(b,19+cell,row,cell,step-5,other,b)
  end
  pair(0,"preview","Preview World Map","use","<b>Use World Map</b>")
  if not notice then
    pair(1,"collections","My Maps","library","Community Maps")
    pair(2,"blank","New Blank Map","editor",hud.native_map and "Embedded Map" or "Native Editor")
  end
  add("keep",11,footer-step,width-22,step-5,notice and "Keep My Map" or "Keep My Map · Close","keep")
  add("credit",8,footer,width-16,creditH,credit)
  local site=add("website",math.floor((width-160)/2),footer+creditH,160,21,
    "See <font color='#83d9bf'><u>merlinclient.com</u></font>.")
  site:setClickCallback(function()
    if hud.world_widgets==widgets and type(openUrl)=="function" then openUrl("https://merlinclient.com/") end
  end)
  return true
end
return Picker
