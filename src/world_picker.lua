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
function Picker.cancel(hud)
  local timer=hud.world_use_timer
  hud.world_use_timer=nil
  if timer then pcall(hud.adapter.cancelTimer,hud.adapter,timer) end
end

local function selected(hud,item,why)
  if not item then return report(hud,why) end
  if hud.reportMapTransfer then hud:reportMapTransfer("Now using "..item.name..". Change maps in Map Settings.",false) end
  return item
end

-- Let Mudlet paint the message and dismiss the picker before touching the
-- native map. Keep the actual backup and switch together so other events
-- cannot see or edit a partially installed map.
local function requestWorld(hud,world,reset)
  local manager=hud.map_collections
  local current=manager and manager:active()
  if not current then return report(hud,"No active map. Check My Maps first.") end
  if hud.reportMapTransfer then hud:reportMapTransfer("Opening World Map. Please wait...",false) end
  local timer
  timer=hud.adapter:schedule(0.05,function()
    if not timer or hud.world_use_timer~=timer then return end
    hud.world_use_timer=nil
    if not hud.started or hud.update_handoff or hud.map_collections~=manager then return end
    local active=manager:active()
    if not active or active.id~=current.id then return report(hud,"Your map changed. Please choose again.") end
    if reset then
      local item,why=world.reset(hud)
      if not item then return report(hud,why) end
      if hud.reportMapTransfer then
        hud:reportMapTransfer("Now using "..item.name..". Your previous map is in My Maps under "..current.name..".",false)
      end
      return item
    end
    return selected(hud,world.use(hud))
  end)
  if not timer then return report(hud,"Could not start the map switch. Please try again.") end
  hud.world_use_timer=timer
  return true
end

function Picker.action(hud,action)
  if not hud.started then return end
  hud.world_update_cancelled=true
  local world=require("world_map")
  Picker.close(hud)
  if (action=="use" or action=="reset") and hud.world_use_timer then return true end
  Picker.cancel(hud)
  if action=="reset" then return Picker.open(hud,false,true) end
  if action=="keep" then
    local saved,why=world.keep(hud)
    if not saved then return report(hud,why) end
    return true
  end
  if action=="preview" then
    local data,why=world.preview(hud)
    if not data then return report(hud,why) end
    local viewer,err=hud:openLargeMap(data)
    if not viewer then return report(hud,err) end
    return viewer
  end
  if action=="use" then return requestWorld(hud,world) end
  if action=="blank" then
    local item,why=hud:newPersonalMap()
    if item then hud:presentMapCollections() end
    return selected(hud,item,why)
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

function Picker.open(hud,notice,reset)
  if not hud.started or not hud.view or not Geyser or not Geyser.Label then return nil,"Map controls unavailable." end
  if notice and (hud.world_use_timer or hud.large_map_view_id or hud.world_widgets or hud.view.map_settings_visible or hud.view.map_library_visible) then return end
  Picker.cancel(hud)
  Picker.close(hud)
  hud:closeLargeMap()
  if hud.view.hideMapSettings then hud.view:hideMapSettings() end
  if hud.view.hideMapLibrary then hud.view:hideMapLibrary() end
  if hud.view.setColorMenuVisible then hud.view:setColorMenuVisible(false) end
  local manager=hud.map_collections
  local active=manager and manager:active()
  local name=active and active.name or "Native map"
  local count=active and active.snapshot and active.snapshot.room_count
  local ww,wh=getMainWindowSize()
  local width=math.min(496,math.max(260,ww-20))
  -- Reserve the credit before sizing the controls, including the first-run choice.
  local narrow=width<420
  local wrap=narrow and "<br>" or " "
  local credit="<font color='#eab558'>6,552 rooms across 32 areas.</font><br>"..
    "World Map layout and labels"..wrap.."are in large part from the<br>"..
    "Merlin Client starter map,"..wrap.."mapped by <b>Daemon</b>.<br>Used with permission."
  local creditH=(narrow and 6 or 4)*17+4
  local rows=reset and 1 or notice and 2 or 5
  local top=reset and (narrow and 113 or 94) or wh<370 and 56 or 70
  local step=math.min(46,math.max(22,math.floor((wh-top-creditH-34)/rows)))
  local footer=top+rows*step
  local height=footer+creditH+26
  local x,y=math.floor((ww-width)/2),math.max(0,math.floor((wh-height)/2))
  local widgets={}
  hud.world_widgets=widgets
  local function add(id,left,top,w,h,html,action)
    local item=Geyser.Label:new({name="DGHUD.World.Picker."..id,x=x+left,y=y+top,width=w,height=h})
    widgets[#widgets+1]=item
    local bg=action and ((action=="use" or action=="confirm") and "#21533e" or "#172c26") or "#0e1916"
    local border=action and "#50796b" or id=="panel" and "#aa8750" or "transparent"
    item:setStyleSheet("background-color:"..bg..";border:1px solid "..border..";border-radius:5px;color:#e8f4f0;font-size:12px;")
    item:echo("<center>"..html.."</center>")
    if action then
      item:setClickCallback(function()
        if hud.world_widgets~=widgets then return end
        if action=="confirm" then
          Picker.close(hud)
          local current=manager and manager:active()
          if not active or not current or hud.map_collections~=manager or active.id~=current.id then
            return report(hud,"Your map changed. Please choose again.")
          end
          return requestWorld(hud,require("world_map"),true)
        end
        if action=="cancel" then return Picker.close(hud) end
        local ok,why=pcall(Picker.action,hud,action)
        if not ok then report(hud,why) end
      end)
    end
    item:show()
    item:raise()
    return item
  end
  add("panel",0,0,width,height,"")
  add("heading",8,5,width-16,23,"<b><font color='#eab558'>"..(reset and "Reset to World Map?" or notice and "Dragons Gate World Map is ready" or "Change Map").."</font></b>")
  local display=#name>36 and name:sub(1,33):gsub("[\194-\244][\128-\191]*$","").."…" or name
  local message="Active · "..safe(display)..(count and " · "..count.." rooms" or "")
  if reset then
    message="Keep your current map in <b>My Maps</b>.<br>Turn on the mapper and open"..wrap.."a fresh World Map.<br>Your edits stay on the old map."
  end
  add("current",8,28,width-16,top-32,message)
  local cell=math.floor((width-30)/2)
  local function pair(n,a,text,b,other)
    local row=top+n*step
    add(a,11,row,cell,step-5,text,a)
    add(b,19+cell,row,cell,step-5,other,b)
  end
  if reset then
    pair(0,"cancel","Cancel","confirm","<b>Reset Map</b>")
  else
    pair(0,"preview","Preview World Map","use","<b>Use World Map</b>")
    if not notice then
      pair(1,"collections","My Maps","library","Community Maps")
      pair(2,"blank","New Blank Map","editor",hud.native_map and "Embedded Map" or "Native Editor")
      add("reset",11,top+3*step,width-22,step-5,"Reset to World Map…","reset")
    end
    add("keep",11,footer-step,width-22,step-5,notice and "Keep My Map" or "Keep My Map · Close","keep")
  end
  add("credit",8,footer,width-16,creditH,credit)
  local site=add("website",math.floor((width-160)/2),footer+creditH,160,21,
    "See <font color='#83d9bf'><u>merlinclient.com</u></font>.")
  site:setClickCallback(function()
    if hud.world_widgets==widgets and type(openUrl)=="function" then openUrl("https://merlinclient.com/") end
  end)
  return true
end
return Picker
