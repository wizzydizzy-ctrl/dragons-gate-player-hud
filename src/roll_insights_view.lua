local Insights=require("roll_insights")
local Roller=require("autoroller")
local Panel={}
local labels=Roller.labels
local presets={"realistic","balanced","class","exceptional"}
local descriptions={
  realistic="Realistic · matched at least 10% of this sample when selected",
  balanced="Balanced · matched at least 5% of this sample when selected",
  class="Class primes · matched at least 5% of this sample when selected",
  exceptional="Exceptional · matched at least 1% of this sample when selected"}
local function centered(text) return "<center><b>"..text.."</b></center>" end
local function color(text,hex) return "<span style='color:"..hex.."'>"..text.."</span>" end
local function style(t,on)
  return "background:"..(on and "#193024" or "#101b17")..";border:1px solid "..(on and t.jade or t.border)..";border-radius:4px;color:"..(on and t.jade or t.text)..";"
end
local function tableRow(items,widths)
  local parts={"<table width='100%' cellspacing='0' cellpadding='0'><tr>"}
  for i,text in ipairs(items) do parts[#parts+1]="<td width='"..widths[i].."%'>"..text.."</td>" end
  return table.concat(parts).."</tr></table>"
end
function Panel.attach(View,helpers)
  local label,place,safe=helpers.label,helpers.place,helpers.safeText
  function View:createRollInsights()
    self.roller_insight_tab=label("DGHUD.RollerSettings.Insights",self.roller_panel,style(self.settings.theme,true),self.geyser)
    self.roller_insight_tab:setClickCallback(function() return self:openRollInsights(false) end)
    self.roller_insight_tab:hide()
  end

  function View:hideRollInsights()
    self.roller_insight_request=nil; self.roller_insight_result=nil; self.roller_insight_size=nil
    if self.roller_insight_tab then self.roller_insight_tab:hide() end
    if self.roller_insight_scroll then self.roller_insight_scroll:hide() end
    for _,widget in pairs(self.roller_insight_items or {}) do widget:hide(); widget.insight_shown=false end
  end

  function View:openRollInsights(history)
    if self.disposed or not self.roller_settings_visible or not self.layout or not self.options_action_callback then return false end
    self:stopRollerAlertPreview()
    self.roller_insight_request={history=history==true}
    return self:layoutRollerSettings(self.layout)
  end

  function View:rollInsightAction(action,index)
    local q,r=self.roller_insight_request,self.roller_insight_result
    if self.disposed or not q or not r then return false end
    if action=="back" or action=="copy" then
      if action=="copy" then
        if r.kind=="pool" or r.enabled==0 then return false end
        for i,name in ipairs(Roller.order) do
          local value=r.targets[i]
          self.roller_fields[name].input:print(value>0 and tostring(value) or "off")
          self.roller_draft.min_stats[name]=value>0 and value or nil
        end
        self.roller_draft.use_min_stats=true
      end
      self:hideRollInsights(); self:layoutRollerSettings(self.layout)
      if action=="copy" then self.roller_status:echo(View.withFont("Stat minimums copied to draft. Check your stop rules, then SAVE to apply.",11)) end
      return true
    end
    q.message=nil
    if action=="session" or action=="history" then
      q.history=action=="history"; q.key=nil; q.style=nil; q.targets=nil
    elseif action=="stats" or action=="pool" then q.kind=action; q.targets=nil; q.style=nil
    elseif action=="prev" or action=="next" then q.step=action=="next" and 1 or -1; q.style=nil; q.targets=nil
    elseif action=="reset" then q.targets=nil; q.style=nil
    elseif action=="up" or action=="down" then
      q.style="Custom"; q.kind=r.kind; q.targets=q.targets or r.targets
      q.targets[index]=math.max(0,math.min(9,q.targets[index]+(action=="up" and 1 or -1)))
      if r.kind=="pool" then
        -- Preserve slot order without changing another preview row.
        if index>1 then q.targets[index]=math.min(q.targets[index-1],q.targets[index]) end
        if index<#q.targets then q.targets[index]=math.max(q.targets[index+1],q.targets[index]) end
      end
    elseif descriptions[action] then q.preset=action
    else return false end
    return self:refreshRollInsights()
  end

  function View:layoutRollInsights(w,h,font)
    if not self.roller_insight_scroll then
      self.roller_insight_items={}
      self.roller_insight_scroll=self.geyser.ScrollBox:new({name="DGHUD.RollInsights.Scroll",x=0,y=0,width=100,height=100},self.roller_panel)
    end
    self.roller_insight_tab:hide()
    local margin=math.min(14,math.floor(w*.035))
    local width=math.max(1,w-2*margin)
    self.roller_insight_size={w=math.max(1,width-20),h=h,font=font,margin=margin}
    place(self.roller_insight_scroll,margin,40,width,math.max(1,h-88))
    View.raiseCards({self.roller_insight_scroll})
    return self:refreshRollInsights()
  end

  function View:refreshRollInsights()
    local q,sz=self.roller_insight_request,self.roller_insight_size
    if self.disposed or not q or not sz then return false end
    local r=self.options_action_callback("roller_insights",q)
    if type(r)~="table" then self:hideRollInsights(); self:layoutRollerSettings(self.layout); return false end
    if q.preset and not r.notice then q.style=descriptions[q.preset] end
    q.message=r.notice or q.message
    if q.kind or r.count>0 or q.history then q.kind=r.kind end
    if q.targets or q.preset then q.targets=r.targets end
    q.key=r.key; q.step=nil; q.preset=nil
    self.roller_insight_result=r
    local items=self.roller_insight_items
    local t=self.settings.theme
    local w,h,font=sz.w,sz.h,sz.font
    local compact=w<540
    if compact then font=math.min(font,11) end
    local used={}
    local function draw(key,x,y,width,height,text,action,index,selected,header)
      local item=items[key]
      local css=action and style(t,selected) or ("background:transparent;color:"..t.text..";")
      if not item then
        item=label("DGHUD.RollInsights."..key,header and self.roller_panel or self.roller_insight_scroll,css,self.geyser)
        items[key]=item
        if action then item:setClickCallback(function() return self:rollInsightAction(action,index) end) end
      end
      if css~=item.insight_css then item:setStyleSheet(css); item.insight_css=css end
      local html=View.withFont(action and centered(text) or text,font)
      if item.insight_html~=html then item:echo(html); item.insight_html=html end
      if not item.insight_shown or item.x~=x or item.y~=y or item.width~=width or item.height~=height then
        place(item,x,y,math.max(1,width),height); item:raise(); item.insight_shown=true
      end
      used[key]=true
    end
    local y,gap=0,5
    local function line(key,text,lines)
      local height=math.ceil(font*1.65)*(lines or 1)+4
      draw(key,0,y,w,height,text); y=y+height
    end
    local function buttons(actions,texts,chosen)
      local bw=math.floor((w-gap*(#actions-1))/#actions)
      for i,id in ipairs(actions) do draw(id,(i-1)*(bw+gap),y,bw,29,texts[i],id,nil,chosen==id) end
      y=y+34
    end
    local function paragraph(id,text,plain)
      local lines=math.max(1,math.ceil(#(plain or text)*font*.72/math.max(1,w-10)))
      line(id,text,lines)
    end
    local pool=r.kind=="pool"
    local m=sz.margin
    draw("title",m,5,w,30,color("<b>ROLL INSIGHTS</b>",t.accent).." &nbsp; Preview only",nil,nil,nil,true)
    local bw=math.floor((w+20-gap)/2)
    draw("back",m,h-40,bw,31,"BACK TO SETTINGS","back",nil,false,true)
    if not pool and r.enabled>0 then draw("copy",m+bw+gap,h-40,bw,31,"COPY TO DRAFT","copy",nil,true,true) end
    buttons({"session","history"},{"Session","History"},r.history and "history" or "session")
    buttons({"stats","pool"},{"In place","Sorted pools"},r.kind)
    if r.history and r.groups>1 then buttons({"prev","next"},{"‹ Previous build","Next build ›"}) end
    local build=(r.history and r.groups>0 and (r.index.."/"..r.groups.."   ") or "")..(r.race or "Race unknown").." / "..(r.class or "Class unknown")
    if not pool and r.primes~="" then build=build.."   ·   Primes "..r.primes end
    paragraph("build",color("<b>"..safe(build).."</b>",t.accent),build)
    local totals=string.format("%d rolls   ·   Average %s   ·   Best %s",r.count,r.average and string.format("%.2f",r.average) or "—",r.best>0 and r.best.."/99" or "—")
    paragraph("totals","<b>"..totals.."</b>",totals)
    local headline=Insights.headline(r)
    paragraph("goal",color("<b>"..headline.."</b>",r.matches==0 and t.accent or t.jade),headline)
    if r.count>0 and r.enabled>0 then
      local c=r.closest; local misses={}
      for i,row in ipairs(r.rows) do
        local v=tonumber(c.values:sub(i,i))
        if v<row.target then misses[#misses+1]=row.name.." −"..(row.target-v) end
      end
      local info="Closest #"..c.number.."   ·   "..c.total.."/99   ·   "..(#misses>0 and (c.short.." short   "..table.concat(misses,", ")) or "All minimums met")
      paragraph("closest",info)
      if #r.changes>0 then
        local changes={}
        for i=1,math.min(3,#r.changes) do
          local c1=r.changes[i]; changes[i]=c1.name.." to "..labels[c1.target].." → "..c1.matches.."/"..r.count
        end
        local text="Try one change   "..table.concat(changes,"   ·   ")
        paragraph("changes",color(text,t.jade),text)
      end
    end
    local note=pool and "Pools are sorted high to low. Edit slot minimums to test raw pool values." or "Use − and + to try minimums. Other stop rules are excluded. Highs are observations, not caps."
    paragraph("note",color(note,t.muted),note)
    local wide=w>=640
    local left=compact and 34 or 52
    local button=compact and 22 or 26
    local middle=compact and 58 or 84
    local right=left+2*button+middle+9
    local detailW=w-right
    local widths=wide and {14,20,24,15,27} or {18,27,26,29}
    local function detail(avg,mode,high,first,hits)
      if compact then return avg.." &nbsp; "..high.."<br>"..mode.." &nbsp; "..hits end
      return tableRow(wide and {avg,mode,high,first,hits} or {avg,mode,high,hits},widths)
    end
    local rh=compact and 42 or math.max(29,font*2+6)
    draw("names",0,y,left,rh,pool and "Slot" or "Stat")
    draw("targets",left,y,right-left-5,rh,centered("Target"))
    draw("headers",right,y,detailW,rh,detail("Avg","Typical","Best","First","Hits"))
    y=y+rh
    for i,row in ipairs(r.rows) do
      local high=labels[row.high] or "—"
      local hits="—"
      if row.hits and r.count>0 then
        local pct=string.format("%.1f%%",row.hits*100/r.count)
        hits=color((wide and row.hits.." · " or "")..pct,row.hits==0 and t.accent or t.jade)
      end
      draw("name"..i,0,y,left,rh,color("<b>"..row.name.."</b>",row.prime and t.accent or t.text))
      draw("down"..i,left,y+1,button,rh-3,"−","down",i)
      draw("target"..i,left+button,y,middle,rh,centered(row.target==0 and "Off" or labels[row.target].." "..row.target))
      draw("up"..i,left+button+middle,y+1,button,rh-3,"+","up",i)
      local avg=row.average and string.format("%.1f",row.average) or "—"
      draw("detail"..i,right,y,detailW,rh,detail(avg,row.mode or "—",high,row.first and "#"..row.first or "—",hits))
      y=y+rh
    end
    y=y+6
    buttons({"reset"},{"Reset preview to saved targets"})
    if not pool then
      paragraph("presets",q.message or q.style or (r.count<100 and "Build suggestions unlock at 100 assigned rolls." or "Try a build based on these rolls. Rates describe this sample only."))
      if compact then
        buttons({"realistic","balanced"},{"Realistic","Balanced"})
        buttons({"class","exceptional"},{"Class primes","Exceptional"})
      else buttons(presets,{"Realistic","Balanced","Class primes","Exceptional"}) end
    end
    if r.count>0 then
      local function breakdown(id,title,values)
        local parts={}
        for i,row in ipairs(r.rows) do parts[i]=row.name.." "..values:sub(i,i) end
        paragraph(id,title.."   "..table.concat(parts,"   ·   "))
      end
      breakdown("best","Best total #"..r.bestNumber,r.bestValues)
      if r.closest and r.closest.number~=r.bestNumber then breakdown("near","Closest #"..r.closest.number,r.closest.values) end
    end
    local storage
    if r.storageError or r.unavailable then storage="Local history unavailable. Session tracking still works."
    elseif not r.logging then storage="Logging off. New rolls stay in this session only."
    elseif r.history then storage="Local history includes saved rolls from this session. Numbers refer to this build's retained rows."
    elseif not r.race or not r.class then storage="Session only until race and class are known. Use rr build Race / Class if needed."
    else storage="Saved locally by race, class and method. The newest rolls are retained." end
    paragraph("storage",color(safe(storage),t.muted),storage)
    for id,item in pairs(items) do if not used[id] then item:hide(); item.insight_shown=false end end
    self.roller_insight_scroll.content_height=y+6
    return true
  end
end
return Panel
