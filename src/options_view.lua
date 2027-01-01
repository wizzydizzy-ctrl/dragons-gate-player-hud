-- A profile owns a single reusable frame. The header stays outside the
-- scrolling list, including when a large list of pins is open.
local Panels={}
local pages={
  display_settings={title="Display & input",short="Display",
    {"text_size","Click to cycle through small, normal and large HUD text."},
    {"auto_main_wrap","Fit game text to the available width. Turn this off to use your Mudlet wrap preference."},
    {"align_main_input","Align the left edge of the input line with the game text. Search and status stay visible."},
    {"visibility_status","Show your last known hidden or visible status on the character card."},
    {"base_ui_toggle","Show Mudlet’s built-in starter panel alongside the HUD. It may cover part of the game."}},
  list_display={title="Skill display",short="Skills",
    {"main_skills","Format the skill command in the main window. The sidebar still shows your skills either way."},
    {"combine_skills_runes","Share one taller box for Skills, Runes, Spells and Tactical. Turn off to separate Skills when space allows."}},
  travel_settings={title="Movement & routes",short="Travel",
    {"movement_buttons","Show the compass and GO buttons under the map. This leaves your keypad bindings alone."},
    {"avoid_falls","Avoid known fall risks when planning a walk. Routes may be longer or unavailable."}},
  update_settings={title="HUD updates",short="Updates",
    {"auto_update","Choose whether DGHUD installs updates automatically. To check manually, type dghud update."}},
  list_pins={title="List order & pins",short="Pins"}
}
local groupOrder={"display_settings","list_display","travel_settings","update_settings"}
local function style(t,active)
  return "background:"..(active and "#193a2e" or "#192822")..";border:1px solid "..
    (active and t.jade or t.border)..";border-radius:6px;color:"..(active and t.jade or t.text)..";font-weight:700;"
end
function Panels.attach(View,label,place,wrap)
  -- Shared visual hierarchy for existing editors. Keep their own draft,
  -- confirmation and save callbacks, including sound preview cleanup.
  function View:styleOptionWindows()
    local t=self.settings.theme
    for _,id in ipairs({"chat_settings","color_settings","skill_settings","map_settings","keybindings","roller","help","map_library","support","feedback"}) do
      local shade,frame,title=self[id.."_overlay"],self[id.."_bg"],self[id.."_title"]
      shade:setStyleSheet("background:rgba(0,0,0,0.65);")
      frame:setStyleSheet("background:"..t.panel..";border:2px solid "..t.accent..";border-radius:9px;")
      title:setStyleSheet("background:transparent;color:"..t.accent..";font-weight:700;border-bottom:1px solid "..t.border..";")
      for _,key in ipairs({"close","save","cancel"}) do
        local b=self[id.."_"..key]
        if b then b:setStyleSheet(style(t,key=="save")) end
      end
    end
    for id,definition in pairs({chat_settings={"chat_settings_visible","hideChatSettings"},
        keybindings={"keybindings_visible","hideKeybindingSettings"},roller={"roller_settings_visible","hideRollerSettings"}}) do
      local x=label("DGHUD.Preferences.Close."..id,self[id.."_panel"],style(t),self.geyser)
      self[id.."_x"]=x
      x:echo(View.withFont("<center>×</center>",16))
      if x.setToolTip then x:setToolTip(id=="chat_settings" and "Close" or "Close without saving") end
      x:setClickCallback(function()
        if self.disposed or not self.root or not self[definition[1]] then return end
        return self[definition[2]](self)
      end)
      x:hide()
    end
  end

  function View:createPreferences(labels)
    local t,g=self.settings.theme,self.geyser
    local p={keys={},notes={}}
    self.preferences=p
    local prefix="DGHUD.Preferences."
    p.shade=label(prefix.."Shade",self.root,"background:rgba(0,0,0,0.65);",g)
    p.box=g.Container:new({name=prefix.."Frame",x=0,y=0,width=660,height=480},self.root)
    p.bg=label(prefix.."Background",p.box,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:9px;",g)
    p.title=label(prefix.."Title",p.box,"background:transparent;color:"..t.accent..";",g)
    p.back=label(prefix.."Back",p.box,style(t),g)
    p.close=label(prefix.."Close",p.box,style(t),g)
    p.body=g.ScrollBox:new({name=prefix.."Body",x=0,y=40,width=620,height=370},p.box)
    p.status=label(prefix.."Status",p.box,nil,g)
    p.frame={p.shade,p.box,p.bg,p.title,p.back,p.close,p.body,p.status}
    for _,w in ipairs(p.frame) do w:hide() end
    local function active()
      return not self.disposed and self.root and self.preferences==p and self.preference_page
    end
    local function close() if active() then return self:setColorMenuVisible(false) end end
    p.shade:setClickCallback(close); p.close:setClickCallback(close)
    p.back:setClickCallback(function() if active() then return self:setColorMenuVisible(true) end end)
    for _,id in ipairs(groupOrder) do
      local page=pages[id]
      for i,row in ipairs(page) do
        local key=row[1]
        local b=label(prefix..key,p.body,nil,g)
        self.option_action_buttons[key]=b
        b.option_text=labels[key]
        p.keys[key]=id
        b:hide()
        if not p.notes[i] then
          p.notes[i]=label(prefix.."Note"..i,p.body,"background:transparent;color:"..t.text..";",g)
          p.notes[i]:hide()
        end
        b:setClickCallback(function()
          if active()~=id or p.saving then return end
          p.saving=true
          local ok,result,err=pcall(self.selectOptionsAction,self,key)
          p.saving=nil
          if not ok then result,err=nil,"Unable to change this setting." end
          if active()==id then
            p.error=result==nil and (err or "Could not save this change.") or nil
            self:layoutPreferences(self.layout)
          end
          return result,err
        end)
      end
    end
  end

  function View:hidePreferences()
    local p=self.preferences
    if not p then return end
    self.preference_page,self.pin_page,p.error=nil,nil,nil
    for _,w in ipairs(p.frame) do w:hide() end
    for key in pairs(p.keys) do self.option_action_buttons[key]:hide() end
    for _,w in ipairs(p.notes) do w:hide() end
    for _,w in pairs(self.pin_buttons or {}) do w:hide() end
  end

  function View:showPreferences(id)
    if not pages[id] or self.disposed or not self.root or not self.layout then return end
    self:setColorMenuVisible(false)
    self.preference_page=id
    if id=="list_pins" then return self:showPinMenu("skills") end
    return self:layoutPreferences(self.layout)
  end

  function View:layoutPreferences(layout)
    local id=self.preference_page
    local page=pages[id]
    if not page or not layout or self.disposed then return end
    local p,t=self.preferences,self.settings.theme
    local w,h=layout.window_width or 1200,layout.window_height or 800
    local compact=w<520 or h<400
    local pad=compact and 7 or 14
    local width=math.max(1,math.min(id=="list_pins" and 810 or 680,w-pad*2))
    local row=compact and 28 or 35
    local font=compact and 11 or 13
    local inner=math.max(1,width-2*pad)
    local body=math.max(1,inner-22)
    local side=math.min(compact and 54 or 90,math.floor(inner*.30))
    local head=row+pad*2
    local footer=id=="list_pins" and 0 or row+4
    local rows,total={},0
    for i,r in ipairs(page) do
      local key,note=r[1],r[2]
      if key=="auto_update" and self.settings.developer_build then note="Developer packages are installed locally. Automatic updates are unavailable." end
      local b=self.option_action_buttons[key]
      local text,lines=wrap(b.option_text,body,font)
      local hint,count=wrap(note,body-6,font)
      local bh=math.max(row,lines*(font+5)+10)
      local nh=count*(font+5)+10
      rows[i]={key=key,b=b,text=text,hint=hint,h=bh,n=nh}
      total=total+bh+nh+8
    end
    local height=math.min(math.max(1,h-pad*2),id=="list_pins" and 710 or (head+total+footer+pad))
    if height<head+footer+pad+18 then footer=0 end
    local shift=math.floor((w-width)/2)
    place(p.shade,0,0,"100%","100%"); place(p.box,shift,math.floor((h-height)/2),width,height)
    place(p.bg,0,0,width,height)
    place(p.back,pad,pad,side,row);place(p.close,width-pad-side,pad,side,row)
    local tw=math.max(1,inner-2*side-6)
    place(p.title,pad+side+3,pad,tw,row)
    p.title:echo(View.withFont("<center><b>"..wrap(tw<180 and page.short or page.title,tw,compact and 12 or 16).."</b></center>",compact and 12 or 16))
    p.back:echo(View.withFont("<center>"..(compact and "‹ Back" or "‹ Options").."</center>",font))
    p.close:echo(View.withFont("<center>Close</center>",font))
    place(p.body,pad,head,inner,math.max(1,height-head-pad-footer))
    -- Geyser can reveal all children when their container is shown.
    for key in pairs(p.keys) do self.option_action_buttons[key]:hide() end
    for _,b in pairs(self.pin_buttons) do if b~=p.back and b~=p.close then b:hide() end end
    for _,note in ipairs(p.notes) do note:hide() end
    local raised={p.shade,p.box,p.bg,p.title,p.back,p.close,p.body}
    if footer>0 then
      local hint=p.error or (id=="update_settings" and ("Installed version  "..tostring(self.settings.version or "unknown")) or "Changes save immediately in this profile.")
      p.status:setStyleSheet("border-top:1px solid "..t.border..";color:"..(p.error and t.hp or t.jade)..";")
      local text,count=wrap(hint,inner,font-1)
      if count>2 then text=p.error and "Change failed" or "Auto-save" end
      if p.status.setToolTip then p.status:setToolTip((wrap(hint,2000,font-1))) end
      p.status:echo(View.withFont("<center>"..text.."</center>",font-1))
      place(p.status,pad,height-pad-row,inner,row)
      raised[#raised+1]=p.status
    else p.status:hide() end
    if id=="list_pins" then
      total=self:layoutPinMenu(body,row,font,raised)
    else
      local y=0
      for i,r in ipairs(rows) do
        local b=r.b
        local on=b.option_text:match(": ON$") or r.key=="text_size"
        b:setStyleSheet(style(t,on));b:echo(View.withFont("<center><b>"..r.text.."</b></center>",font))
        place(b,0,y,body,r.h)
        local note=p.notes[i]
        note:echo(View.withFont(r.hint,font))
        place(note,3,y+r.h,math.max(1,body-6),r.n)
        raised[#raised+1]=b;raised[#raised+1]=note
        y=y+r.h+r.n+8
      end
    end
    p.body.content_height=total
    View.raiseCards(raised)
    return true
  end
end
function Panels.validate(v,widget,label)
  local p=v.preferences
  if not p or not v.option_action_buttons or not p.notes or not p.keys or not p.frame or not widget(p.box) or not widget(p.body) then return nil,"Missing preferences frame" end
  for _,key in ipairs({"back","close","title","status","bg","shade"}) do
    if not label(p[key]) then return nil,"Missing preferences header" end
  end
  for _,id in ipairs(groupOrder) do
    for i,r in ipairs(pages[id]) do
      if p.keys[r[1]]~=id or not label(p.notes[i]) or not label(v.option_action_buttons[r[1]]) then return nil,"Missing preference "..r[1] end
    end
  end
  return true
end
function Panels.has(id) return pages[id]~=nil end
return Panels
