-- A single profile-local window. Only the open page receives clock updates.
local Settings=require("settings")
local M={}
local names={skills="Skills",tac="Tactical",status="Combat status",inventory="Inventory",
  delay="Roundtime",info="Character",["info religion"]="Religion",["info runespells"]="Prepared spells",
  ["info languages"]="Language",time="Game Time",["info magick"]="Rune weaves"}
local pages={"schedule","reports","activity"}
local captions={schedule="Schedule",reports="Reports",activity="History"}
local profiles={
  Normal="Checks each enabled report at the selected interval.",
  Practice="Checks skills and combat often. General details wait longer.",
  Hunting="Prioritizes combat, inventory and runes during hunts.",
  Minimal="Checks skills less often and most reports every five minutes or longer.",
  Adaptive="Changes the schedule with your activity. Idle characters get fewer checks."
}
local function switch(on) return on and "ON" or "OFF" end

function M.attach(View,label,place,wrap)
  local function hide(p)
    if not p then return end
    for _,b in pairs(p.buttons) do b:hide() end
    for _,list in pairs(p.lists) do list:hide() end
    p.bg:hide();p.box:hide();p.shade:hide()
  end

  function View:hideRefreshSettings()
    self.refresh_page=false
    self.refresh_save_error=false
    if self.refresh_panel then
      hide(self.refresh_panel)
      self.refresh_panel.clock=nil
    end
    return true
  end

  local function click(v,p,key)
    if v.disposed or not v.root or not v.refresh_page or v.refresh_panel~=p then return end
    if key=="close" then return v:hideRefreshSettings() end
    if key=="back" then return v:setColorMenuVisible(true) end
    if captions[key] then
      p.page=key
    else
      if not v.options_action_callback then return end
      local ok,result=pcall(v.options_action_callback,"auto_refresh",key)
      v.refresh_save_error=not ok or type(result)~="table"
      if not v.refresh_save_error then
        local d=v.settings.display or {}
        d.refresh_profile=Settings.profile(result.refresh_profile)
        d.smart_refresh=result.smart_refresh==true
        d.refresh_on_login=result.refresh_on_login~=false
        d.auto_refresh_seconds=Settings.refreshSeconds(result.auto_refresh_seconds)
        d.auto_refresh_sections=Settings.refreshSections(result.auto_refresh_sections)
        v.settings.display=d
        -- The previous countdown no longer describes the saved schedule.
        p.clock=nil
      end
    end
    v:layoutRefreshSettings(v.layout)
    return not v.refresh_save_error
  end

  local function create(v)
    local t,g=v.settings.theme,v.geyser
    local p={buttons=v.refresh_buttons,lists={}}
    v.refresh_panel=p
    local prefix="DGHUD.Refresh."
    p.shade=label(prefix.."Shade",v.root,"background:rgba(0,0,0,0.65);",g)
    p.shade:setClickCallback(function() return click(v,p,"close") end)
    p.box=g.Container:new({name=prefix.."Panel",x=0,y=0,width=640,height=520},v.root)
    p.bg=label(prefix.."Background",p.box,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;",g)
    for _,page in ipairs(pages) do
      p.lists[page]=g.ScrollBox:new({name=prefix..page..".List",x=0,y=0,width=500,height=240},p.box)
    end
    local function add(key,page,passive)
      local b=label(prefix..tostring(key):gsub(" ","_"),p.lists[page] or p.box,nil,g)
      p.buttons[key]=b
      b.refresh_tab=page
      if not passive then b:setClickCallback(function() return click(v,p,key) end) end
    end
    add("title",nil,true);add("hint",nil,true)
    for _,key in ipairs({"back","close","stop_all","schedule","reports","activity"}) do add(key) end
    for _,n in ipairs(Settings.refreshIntervals) do add(n,"schedule") end
    for _,key in ipairs({"smart","login","profile"}) do add(key,"schedule") end
    for _,key in ipairs({"intro","profile_note","help","trouble"}) do add(key,"schedule",true) end
    add("report_note","reports",true)
    for _,key in ipairs(Settings.refreshCommands) do add(key,"reports") end
    add("history","activity",true)
    hide(p)
    return p
  end

  local function paint(p,key,text,color,font,on)
    local b=p.buttons[key]
    local style="background:transparent;color:"..color..";"
    if on~=nil then
      style=style.."background:"..(on and "#193729" or "#101814")..";border:1px solid "..(on and color or p.theme.border)..";border-radius:4px;"
    end
    if style~=b.refresh_style then b:setStyleSheet(style); b.refresh_style=style end
    local value=View.withFont(text,font)
    if value~=b.refresh_text then b:echo(value); b.refresh_text=value end
    return b
  end
  local function center(s) return "<center><b>"..s.."</b></center>" end

  local function status(v,p)
    local d=v.settings.display or {}
    local period=Settings.refreshSeconds(d.auto_refresh_seconds)
    local sections=Settings.refreshSections(d.auto_refresh_sections)
    local any=false
    for _,on in pairs(sections) do if on then any=true;break end end
    local off=Settings.manualRefreshOnly(d)
    local clock=p.clock or {}
    local msg=v.refresh_save_error and "Could not save. Try again."
      or off and "Manual only"
      or (period==0 or not any) and "Timer paused"
      or clock.auto_refresh or "Timer · "..period.."s"
    if p.narrow and #msg>20 then msg=msg:match(".* · (.+)$") or ("Timer · "..period.."s") end
    if v.refresh_save_error and p.narrow then msg="Save failed" end
    paint(p,"hint",center(msg),v.refresh_save_error and "#FF8879" or p.theme.text,p.small)
    if p.page~="reports" then return end
    for _,key in ipairs(Settings.refreshCommands) do
      local on=sections[key]
      local age=clock.section_ages and clock.section_ages[key] or "—"
      local pending=clock.refresh_stats and clock.refresh_stats.nextRead and clock.refresh_stats.nextRead[key]
      local upcoming=(period==0 or not on) and "Paused" or pending or "Waiting"
      local title=names[key].." &nbsp; "..switch(on)
      local detail="Last "..age.." · "..upcoming
      paint(p,key,center(title).."<center>"..wrap(detail,p.width-8,p.small).."</center>",on and p.theme.jade or p.theme.muted,p.small,on)
    end
  end

  local function history(p)
    local clock,t=p.clock or {},p.theme
    local lines,n={},0
    local function line(value,color)
      local text,count=wrap(value,p.width-10,p.small)
      lines[#lines+1]="<span style='color:"..color.."'>"..text.."</span>"
      n=n+count
    end
    line(clock.refresh_success and ("Last successful refresh · "..os.date("%b %d %H:%M:%S",clock.refresh_success))
      or "Waiting for a successful refresh",t.text)
    local summary=clock.refresh_stats and clock.refresh_stats.summary or {}
    for _,text in ipairs(summary) do line(text,t.text) end
    line("Last 20 checks",t.accent)
    local items=clock.refresh_history or {}
    if #items==0 then line("No completed checks yet.",t.muted) end
    for _,e in ipairs(items) do
      line(os.date("%H:%M:%S",e.at).."  "..e.kind.."  "..e.result.."  "..(e.seconds==0 and "<1" or e.seconds).."s",e.missing=="" and t.text or t.accent)
      if e.reason then line(e.reason,t.muted) end
      if e.retried~="" then line("Retried "..e.retried,t.muted) end
      if e.missing~="" then line("Missing "..e.missing..(e.retrying and " · retry queued" or ""),t.accent) end
    end
    local height=n*(p.small+6)+10
    place(paint(p,"history",table.concat(lines,"<br>"),t.text,p.small),0,0,p.width,height)
    p.lists.activity.content_height=height
    p.rows=items;p.summary=table.concat(summary,"|");p.success=clock.refresh_success
  end

  function View:updateRefreshSettings(clock)
    local p=self.refresh_panel
    if not self.refresh_page or not p or not clock then return end
    p.clock=clock
    status(self,p)
    if p.page=="activity" and (p.rows~=clock.refresh_history or p.success~=clock.refresh_success
      or p.summary~=table.concat(clock.refresh_stats and clock.refresh_stats.summary or {},"|")) then history(p) end
  end

  function View:layoutRefreshSettings(layout)
    if not self.refresh_page or not layout or not self.refresh_panel then return end
    local p,t=self.refresh_panel,self.settings.theme
    local w,h=layout.window_width or 1024,layout.window_height or 768
    local pw,ph=math.min(660,w-12),math.min(564,h-12)
    local compact=pw<450 or ph<360
    local row,font=compact and 26 or 34,compact and 11 or 13
    local pad=compact and 8 or 14
    local inner=pw-2*pad
    p.theme,p.small,p.width,p.narrow=t,font-1,inner-20,pw<480
    local d=self.settings.display or {}
    local period=Settings.refreshSeconds(d.auto_refresh_seconds)
    local off=Settings.manualRefreshOnly(d)
    local function button(key,text,x,y,width,active,color,small)
      local b=paint(p,key,center(text),color or (active and t.jade or t.text),small or font,active)
      place(b,x,y,width,row-3)
    end
    place(p.shade,0,0,w,h)
    place(p.box,math.floor((w-pw)/2),math.floor((h-ph)/2),pw,ph)
    place(p.bg,0,0,pw,ph)
    local side=compact and 58 or 84
    button("back","‹ Options",pad,6,side,false,nil,p.small)
    button("title","Refresh Settings",pad+side,6,inner-2*side,nil,t.accent,compact and 12 or 17)
    button("close","Close",pw-pad-side,6,side,false)
    for i,key in ipairs(pages) do
      local x=math.floor(inner*(i-1)/3)
      button(key,captions[key],pad+x,6+row,math.floor(inner*i/3)-x-2,key==p.page)
      if key~=p.page then p.lists[key]:hide() end
    end
    for _,b in pairs(p.buttons) do if b.refresh_tab and b.refresh_tab~=p.page then b:hide() end end
    local stopWidth=compact and 112 or 172
    button("stop_all",off and not d.smart_refresh and "All off" or "Turn all off",pw-pad-stopWidth,6+row*2,stopWidth,false,off and not d.smart_refresh and t.jade or "#FFAC96")
    place(p.buttons.hint,pad,6+row*2,inner-stopWidth-3,row-3)
    local top=10+3*row
    local list=p.lists[p.page]
    place(list,pad,top,inner,ph-top-pad)
    local y=0
    local function note(key,value,color)
      local text,n=wrap(value,p.width-8,p.small)
      local height=n*(p.small+6)+8
      place(paint(p,key,text,color or t.text,p.small),2,y,p.width-4,height)
      y=y+height+2
    end
    if p.page=="schedule" then
      note("intro","Choose a timer below. 60s is the default. OFF stops timed checks and retries. Changes save to this profile.",t.accent)
      for i,n in ipairs(Settings.refreshIntervals) do
        local x=math.floor(p.width*(i-1)/6)
        button(n,n==0 and "OFF" or n.."s",x,y,math.floor(p.width*i/6)-x-2,n==period,nil,p.small)
      end
      y=y+row+4
      local half=math.floor((p.width-4)/2)
      button("smart","Smart refresh · "..switch(d.smart_refresh),0,y,half,d.smart_refresh==true,nil,p.small)
      button("login","Login · "..switch(d.refresh_on_login~=false),half+4,y,p.width-half-4,d.refresh_on_login~=false,nil,p.small)
      y=y+row
      local profile=Settings.profile(d.refresh_profile)
      button("profile","Profile · "..profile.."  ›",0,y,p.width,profile~="Normal")
      y=y+row
      note("profile_note",profiles[profile].." Click Profile to switch schedules.")
      note("help","Smart refresh reuses recent data and can check changes early. Switching it off leaves the timer running. Login checks all reports on entry and reload, with WHO ALL on entry. Use Reports to choose individual timed checks.")
      note("trouble","Seeing stray lines or extra prompts? Click Turn all off to stop the timer, Smart refresh and login checks. Type dghud refresh for a manual check. To restart, pick an interval and turn Login on. Send Wizzy the full session log privately with the time and HUD version. Remove passwords and private details first.",t.accent)
    elseif p.page=="reports" then
      note("report_note","Select the reports to check on the timer. Login and dghud refresh check every report. Click a row to switch it on or off.")
      local columns=p.width>=500 and 2 or 1
      local height=3*(p.small+5)+5
      for i,key in ipairs(Settings.refreshCommands) do
        local col=(i-1)%columns
        local x=math.floor(col*p.width/columns)
        place(p.buttons[key],x,y,math.floor(p.width/columns)-3,height-4)
        if col==columns-1 or i==#Settings.refreshCommands then y=y+height end
      end
    else history(p) end
    if p.page~="activity" then list.content_height=y end
    status(self,p)
    if p.shade.raise then p.shade:raise() end
    if p.box.raiseAll then p.box:raiseAll()
    else
      if p.bg.raise then p.bg:raise() end
      if list.raise then list:raise() end
      for _,b in pairs(p.buttons) do if not b.refresh_tab and b.raise then b:raise() end end
    end
    return true
  end

  function View:showRefreshSettings()
    if self.disposed or not self.root or not self.layout then return false end
    self:setColorMenuVisible(false)
    local p=self.refresh_panel or create(self)
    self.refresh_page=true
    p.page="schedule"
    return self:layoutRefreshSettings(self.layout)
  end
end
return M
