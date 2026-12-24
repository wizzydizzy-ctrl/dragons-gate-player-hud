local Insights=require("roll_insights")
local Roller=require("autoroller")
local Panel={}
local labels=Roller.labels
local presets={"realistic","balanced","class","exceptional"}
local descriptions={
  realistic="Realistic · at least 10% met these minimums together when selected",
  balanced="Balanced · at least 5% met these minimums together when selected",
  class="Class primes · at least 5% met these minimums together when selected",
  exceptional="Exceptional · at least 1% met these minimums together when selected"}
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
local function clone(values)
  local result={}
  for k,v in pairs(values or {}) do result[k]=v end
  return result
end

local function buildDetails(sample,pool)
  local rules=sample.rules
  local minimums={}
  for i,value in ipairs(sample.targets) do
    if value>0 then minimums[#minimums+1]=(pool and "#"..i or Roller.order[i]).." "..value end
  end
  local stop=sample.firstStop
  local rate=sample.count>0 and string.format(" (%.1f%%)",100*sample.qualified/sample.count) or ""
  return {
    "Qualify "..sample.qualified.."/"..sample.count..rate,
    "Criteria "..sample.criteria,
    "Override only "..sample.overrideOnly,
    "First stop "..(stop and ("#"..stop.number.." "..(stop.alsoCriteria and "hard + criteria" or stop.kind)) or "none"),
    "Goal "..(rules.target_total or "off").." · Hard "..(rules.hard_stop or "off"),
    "Max "..(rules.max_rolls or "off"),
    pool and ("Great+ "..(rules.minimum_greats or "off").." · Good+ "..(rules.minimum_good_plus or "off"))
      or ("Fit "..(labels[rules.minimum_fit] or "off").." · Review "..sample.reviews),
    pool and ({manual="Manual",minimums="Minimums + Auto",game_auto="Game Auto"})[rules.arrange_mode]
      or (#minimums>0 and "Met minimums "..sample.matches or "Minimums off"),
    #minimums>0 and ((sample.requireMinimums and "Required" or "Optional").." · "..table.concat(minimums,", ")) or "No targets"
  }
end

-- Read just the scoring controls. No save callback, alert preview, log paths
-- or other draft settings participate in this snapshot.
local function draftRules(view)
  local draft=view.roller_draft
  if not draft then return end
  local rules={min_stats={},use_min_stats=draft.use_min_stats==true,arrange_mode=draft.arrange_mode,
    require_min_stats_to_stop=draft.require_min_stats_to_stop~=false}
  local invalid
  local function read(key,limit,fallback)
    local field=view.roller_fields[key]
    if not field or not field.input.getText then return fallback end
    local s=tostring(field.input:getText() or ""):lower():match("^%s*(.-)%s*$")
    if s=="" or s=="off" then return nil end
    local n=tonumber(s)
    if not n or n<1 or n>limit or n~=math.floor(n) then invalid=key; return nil end
    return n
  end
  for k,max in pairs({target_total=99,hard_stop=99,minimum_fit=9,max_rolls=math.huge,minimum_greats=11,minimum_good_plus=11}) do
    rules[k]=read(k,max,draft[k])
  end
  for _,name in ipairs(Roller.order) do rules.min_stats[name]=read(name,9,draft.min_stats[name]) end
  if invalid then return nil,"Check "..invalid.." in Settings. Showing saved rules until the draft is valid." end
  return rules
end

local function copyToDraft(view,q,r)
  if r.kind=="pool" or q.draftWarning then return false end
  if q.targets then
    for i,name in ipairs(Roller.order) do
      local value=r.targets[i]
      view.roller_fields[name].input:print(value>0 and tostring(value) or "off")
      view.roller_draft.min_stats[name]=value>0 and value or nil
    end
    view.roller_draft.use_min_stats=r.enabled>0
  end
  for key,value in pairs(q.rules or {}) do
    if key=="require_min_stats_to_stop" then view.roller_draft[key]=value
    elseif view.roller_fields[key] then
      view.roller_fields[key].input:print(value>0 and tostring(value) or "off")
      view.roller_draft[key]=value>0 and value or nil
    end
  end
  return true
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
    local draft,warning=draftRules(self)
    self.roller_insight_request={history=history==true,draft=draft,draftWarning=warning,locks={}}
    return self:layoutRollerSettings(self.layout)
  end

  function View:rollInsightAction(action,index)
    local q,r=self.roller_insight_request,self.roller_insight_result
    if self.disposed or not q or not r then return false end
    if action=="back" or action=="copy" then
      if action=="copy" and not copyToDraft(self,q,r) then return false end
      self:hideRollInsights(); self:layoutRollerSettings(self.layout)
      if action=="copy" then self.roller_status:echo(View.withFont("Preview copied to draft. Review your settings, then SAVE to apply.",11)) end
      return true
    end
    q.message=nil
    if action=="compareBuilds" then
      if q.builds then
        q.builds=nil; q.buildA=nil; q.buildB=nil
      else
        -- Main owns storage. Read a snapshot only when opening the comparison.
        local builds=self.options_action_callback("roller_builds")
        q.builds=type(builds)=="table" and builds or nil
        q.buildError=not q.builds and "Saved builds are unavailable. The preview still works." or nil
      end
    elseif action=="buildA" or action=="buildB" then
      if not r.buildComparison then return false end
      local side=action=="buildA" and 1 or 2
      local other=r.buildComparison[3-side].index
      local nextIndex=(r.buildComparison[side].index-1+index)%#q.builds+1
      if nextIndex==other then nextIndex=(nextIndex-1+index)%#q.builds+1 end
      q[action]=nextIndex
    elseif action=="session" or action=="history" then
      q.history=action=="history"; q.key=nil; q.style=nil
    elseif action=="stats" or action=="pool" then
      if action~=r.kind then
        q[r.kind.."Targets"]=q.targets
        q.targets=q[action.."Targets"]; q.style=nil; q.key=nil; q.minimumEdit=nil
      end
      q.kind=action
    elseif action=="fitSummary" or action=="fitBreakdown" then q.fitDetails=action=="fitBreakdown"
    elseif action=="allBuilds" or action=="sameClass" then q.sameClass=action=="sameClass"
    elseif action=="prev" or action=="next" then q.step=action=="next" and 1 or -1; q.style=nil
    elseif action=="reset" then
      q.targets=nil; q.rules=nil; q.style=nil; q.locks={}; q.statsTargets=nil; q.poolTargets=nil; q.minimumEdit=nil
    elseif action=="lock" and r.kind=="stats" then
      local name=Roller.order[index]
      q.locks[name]=not q.locks[name] or nil
    elseif action=="suggest" and r.suggestion then
      q.targets=clone(r.suggestion.targets); q.style="Adjusted to include #"..r.suggestion.number; q.minimumEdit=nil
    elseif action=="suggestGoal" and r.suggestedGoal and r.suggestedGoal.target then
      q.rules=q.rules or {}; q.rules.target_total=r.suggestedGoal.target
    elseif action=="pin" then
      q.pinned={targets=clone(r.targets),rules=clone(q.rules)}
      q.message="Pinned until you leave Roll Insights."
    elseif action=="recall" and q.pinned then
      q.targets=clone(q.pinned.targets); q.rules=clone(q.pinned.rules); q.minimumEdit=nil
      for i,name in ipairs(Roller.order) do if q.locks[name] then q.targets[i]=r.targets[i] end end
      q.style="Pinned preview with current locks"
    elseif action=="require" then
      q.rules=q.rules or {}; q.rules.require_min_stats_to_stop=not r.rules.require_min_stats_to_stop
    elseif action=="more" or action=="less" or action=="toggle" then
      q.rules=q.rules or {}
      local current=r.rules[index] or 0
      if action=="toggle" then
        local default=({target_total=53,hard_stop=62,minimum_fit=6})[index]
        q.rules[index]=current>0 and 0 or default
      else
        q.rules[index]=math.max(0,math.min(index=="minimum_fit" and 9 or 99,current+(action=="more" and 1 or -1)))
      end
    elseif action=="up" or action=="down" then
      if r.rows[index].locked then return false end
      q.style="Custom"; q.kind=r.kind; q.targets=clone(r.targets)
      q.targets[index]=math.max(0,math.min(9,q.targets[index]+(action=="up" and 1 or -1)))
      if r.kind=="pool" then
        -- Preserve slot order without changing another preview row.
        if index>1 then q.targets[index]=math.min(q.targets[index-1],q.targets[index]) end
        if index<#q.targets then q.targets[index]=math.max(q.targets[index+1],q.targets[index]) end
      end
      q.minimumEdit={index=index,from=r.targets[index]}
    elseif descriptions[action] then q.preset=action; q.minimumEdit=nil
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
    if q.targets or (q.preset and not r.notice) then q.targets=clone(r.targets) end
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
    if not pool and not q.draftWarning and (q.targets or q.rules) then draw("copy",m+bw+gap,h-40,bw,31,"COPY TO DRAFT","copy",nil,true,true) end
    for i,text in ipairs(r.assign_lines or {}) do
      if type(text)=="string" and text~="" then paragraph("assign"..i,color(safe(text),t.accent),text) end
    end
    if q.draftWarning then paragraph("warning",color(safe(q.draftWarning),t.accent),q.draftWarning) end
    buttons({"session","history"},{"Session","History"},r.history and "history" or "session")
    buttons({"stats","pool"},{"In place","Sorted pools"},r.kind)
    if r.history and r.groups>1 then buttons({"prev","next"},{"‹ Previous group","Next group ›"}) end
    if r.history and not pool and r.groups>0 then
      buttons({"allBuilds","sameClass"},{"All groups","Compare races"},q.sameClass and "sameClass" or "allBuilds")
    end
    local build=(r.history and r.groups>0 and (r.index.."/"..r.groups.."   ") or "")..(r.race or "Race unknown").." / "..(r.class or "Class unknown")
    if not pool and r.primes~="" then build=build.."   ·   Primes "..r.primes end
    paragraph("build",color("<b>"..safe(build).."</b>",t.accent),build)
    local function info(id,text,tint)
      paragraph(id,color(safe(text),tint or t.text),text)
    end
    buttons({"compareBuilds"},{q.builds and "Hide saved builds" or "Compare saved builds"},q.builds and "compareBuilds")
    if q.buildError then info("buildError",q.buildError,t.accent)
    elseif q.builds and #q.builds<2 then
      info("buildNeed","Save at least two named builds to compare them on the same offers.",t.muted)
    elseif r.buildComparison then
      local pair=r.buildComparison
      local column=math.floor((w-gap)/2)
      local function cells(id,a,b,tint)
        local lines=math.ceil(math.max(#a,#b)*font*.74/math.max(1,column-8))
        local height=math.ceil(font*1.65)*lines+4
        draw(id.."A",0,y,column,height,color(safe(a),tint or t.text))
        draw(id.."B",column+gap,y,column,height,color(safe(b),tint or t.text))
        y=y+height
      end
      info("buildSample",r.count.." shared offers · Saved rules only · Preview edits excluded",t.muted)
      if #q.builds>2 then
        local half=math.floor((column-gap)/2)
        for side,id in ipairs({"buildA","buildB"}) do
          local x=(side-1)*(column+gap)
          draw(id.."Prev",x,y,half,29,"‹ "..id:sub(-1),id,-1)
          draw(id.."Next",x+half+gap,y,half,29,id:sub(-1).." ›",id,1)
        end
        y=y+34
      end
      -- Saved labels can be forty ASCII characters with no word breaks.
      local limit=math.max(1,math.floor((column-8)/font))
      local function title(side)
        return side.." · "..(pair[side=="A" and 1 or 2].label:gsub(string.rep(".",limit),"%0 "))
      end
      cells("buildName",title("A"),title("B"),t.accent)
      local left,right=buildDetails(pair[1],pool),buildDetails(pair[2],pool)
      for i,text in ipairs(left) do cells("buildMetric"..i,text,right[i],i==1 and t.jade or t.text) end
      info("buildGuide","Offers that meet both thresholds count once under Criteria. Override only shows offers that needed the hard stop.",t.muted)
    end
    local function ruleText(rules)
      local text="Total "..(rules.target_total or "off").." · Hard "..(rules.hard_stop or "off").." · Max "..(rules.max_rolls or "off")
      if pool then
        local mode=({manual="Manual",minimums="Minimums + Auto",game_auto="Game Auto"})[rules.arrange_mode]
        text=text.." · "..mode.." · Great+ "..(rules.minimum_greats or "off").." · Good+ "..(rules.minimum_good_plus or "off")
      else
        local mode=not rules.use_min_stats and "off" or rules.require_min_stats_to_stop and "required" or "optional"
        text=text.." · Fit "..(labels[rules.minimum_fit] or "off").." · Stats "..mode
      end
      return text
    end
    local function showGrades(id,sample)
      if not q.fitDetails or pool then return end
      local grades,best,overrides=Insights.fitDetails(sample,labels)
      if grades~="" then info(id.."Grades","Qualified / seen by Fit · "..grades) end
      if overrides then info(id.."Overrides","Of those, by override only · "..overrides,t.muted) end
      if best then info(id.."Example",best,t.jade) end
    end
    if not pool and r.count>0 then
      buttons({"fitSummary","fitBreakdown"},{"Fit summary","Fit breakdown"},q.fitDetails and "fitBreakdown" or "fitSummary")
    end
    local comparison=r.raceComparison
    if comparison then
      local message="Compare races · "..(r.class or "Unknown").." · "..ruleText(r.rules)
      info("raceRules",message,t.accent)
      if comparison.primes=="" then
        info("raceNotice","This build needs saved rolls with reported class primes.",t.muted)
      else
        local gate="Two races need "..comparison.minimum.." comparable rolls each. "
        info("raceNotice",(comparison.ready and "" or gate).."Same class and primes. Game version unknown. These are past results.",t.muted)
        for i,row in ipairs(comparison.rows) do
          local label=row.race.." · "..row.count.." rolls · "..row.sessions.." sessions"
          if row.excluded>0 then label=label.." · "..row.excluded.." excluded" end
          if row.qualified then
            info("raceRow"..i,label,row.current and t.jade or t.text)
            local hits=r.enabled>0 and (row.matches.." meet minimums · ") or ""
            local fit=row.fitCount>0 and (row.goodFit.."/"..row.fitCount.." Good+ Fit") or "Fit unavailable"
            info("raceHits"..i,hits..Insights.countText(row).." · "..fit)
            local means={}
            for j,stat in ipairs(row.averages) do means[j]=string.format("%s %.1f",stat.name,stat.value) end
            info("raceMeans"..i,"Prime averages · "..table.concat(means," · "),t.muted)
            showGrades("race"..i,row)
          else
            if row.count<comparison.minimum then label=label.." · "..(comparison.minimum-row.count).." more needed" end
            info("raceRow"..i,label,t.muted)
          end
        end
        info("raceDetail","Selected build · All retained rolls",t.accent)
      end
    end
    local average=r.average and string.format("%.2f",r.average) or "—"
    if pool and r.finalPlacement then info("finalPlacement",r.finalPlacement,t.jade) end
    info("totals",r.count.." offers · Average "..average..(r.count>0 and (" · "..Insights.bestText(r,labels)) or ""))
    if not pool and r.count>0 then
      info("fit",Insights.fitText(r,labels),t.jade)
      showGrades("fit",r)
    end
    if r.history then
      local unknown=r.unknownSessions>0 and (" · "..r.unknownSessions.." older rolls without a session ID") or ""
      info("sessions",r.sessions.." recorded sessions"..unknown,t.muted)
    end
    if r.saved then
      local hits=r.saved.rules.use_min_stats and (r.saved.matches.." meet minimums · ") or ""
      info("saved","Saved · "..ruleText(r.saved.rules).." · "..hits..Insights.countText(r.saved),t.muted)
      if r.count>0 then info("savedStop",Insights.stopText(r.saved,labels),t.muted) end
    end
    info("rules",(r.saved and "Preview" or "Saved rules").." · "..ruleText(r.rules),t.accent)
    local headline=Insights.headline(r)
    paragraph("goal",color("<b>"..headline.."</b>",r.matches==0 and t.accent or t.jade),headline)
    local prediction=Insights.predictionText(r)
    if prediction then
      -- Keep the sample and uncertainty visible even without label word wrap.
      local parts,part,limit={},"",math.floor((w-10)/(font*.72))
      for word in prediction:gmatch("%S+") do
        if part~="" and #part+1+#word>limit then parts[#parts+1]=safe(part); part="" end
        part=part=="" and word or (part.." "..word)
      end
      parts[#parts+1]=safe(part)
      line("prediction",color(table.concat(parts,"<br>"),r.prediction and r.prediction.rolls and t.jade or t.muted),#parts)
    end
    if r.count>0 then
      local text=Insights.countText(r)
      if not pool and r.qualifiedFit>0 then text=text.." · "..r.qualifiedGood.."/"..r.qualifiedFit.." Good+ Fit among rated qualifiers" end
      info("qualify",text,r.qualified>0 and t.jade or t.accent)
      if r.rules.target_total or r.rules.hard_stop then
        info("observed",(prediction and "All qualifiers · " or "")..Insights.frequencyText(r),t.muted)
      end
      info("stop",Insights.stopText(r,labels),r.firstHold and t.jade or t.accent)
      local blocks=Insights.blockText(r)
      if blocks then info("blocks",blocks,t.muted) end
      if r.first and not r.firstHold then
        info("afterStop","First qualifying offer #"..r.first.number.." would not be held because the safety stop comes first.",t.accent)
      end
    end
    if not r.rules.target_total then
      info("noTotal",r.rules.hard_stop and "Normal stops are off. Only the hard stop can qualify." or "Both totals are off. No score can qualify.",t.accent)
    end
    if pool and r.rules.arrange_mode=="game_auto" then
      info("ignored","Game Auto ignores individual stat minimums.",t.accent)
    elseif r.enabled>0 and not r.requireMinimums then
      info("ignored","Minimums are shown for comparison. They do not prevent a stop.",t.accent)
    end
    if not pool and r.rules.minimum_fit then
      info("review","Missing or ambiguous Fit pauses rolling. Hard stops override the Fit floor. "..r.reviews.." offers need review.",t.accent)
    end
    if r.count>0 then
      info("replay","Each offer counts once. Meeting both thresholds counts under Criteria. First stop checks the roll limit first.",t.muted)
    end
    if not pool then
      local function stepper(id,title,value)
        local size=compact and 32 or 40
        local x=math.floor(w*.39)
        draw(id.."Label",0,y,x-2,29,title)
        draw(id.."Less",x,y,size,29,"−","less",id)
        draw(id.."Toggle",x+size+gap,y,w-x-2*(size+gap),29,tostring(value or "Off"),"toggle",id,value~=nil)
        draw(id.."More",w-size,y,size,29,"+","more",id)
        y=y+34
      end
      stepper("target_total","Target total",r.rules.target_total)
      if r.suggestedGoal then
        info("goalAdvice",Insights.goalText(r),t.muted)
        local target=r.suggestedGoal.target
        if target and target~=r.rules.target_total then buttons({"suggestGoal"},{"Preview total "..target}) end
      end
      stepper("hard_stop","Hard stop",r.rules.hard_stop)
      stepper("minimum_fit","Minimum Fit",labels[r.rules.minimum_fit])
      buttons({"require"},{"Require stat minimums · "..(r.rules.require_min_stats_to_stop and "Yes" or "No")},r.rules.require_min_stats_to_stop and "require")
      info("ruleHelp","Tap a value to turn it off or restore its default preview. Only SAVE in Settings changes live rules.",t.muted)
    end
    if r.count>0 and r.enabled>0 then
      local c=r.closest; local misses={}
      for i,row in ipairs(r.rows) do
        local v=tonumber(c.values:sub(i,i))
        if v<row.target then misses[#misses+1]=row.name.." −"..(row.target-v) end
      end
      local closest="Closest #"..c.number.."   ·   "..c.total.."/99   ·   "..(#misses>0 and (c.short.." short   "..table.concat(misses,", ")) or "All minimums met")
      info("closest",closest)
      if #r.changes>0 then
        info("changes","Lower one minimum by one rank",t.jade)
        for i=1,math.min(3,#r.changes) do
          info("change"..i,Insights.changeText(r,r.changes[i],labels))
        end
      end
    end
    if r.suggestion then
      info("suggestion",Insights.suggestionText(r.suggestion,labels),t.jade)
      buttons({"suggest"},{"Try these changes in preview"})
    elseif r.enabled>0 and r.matches==0 and r.count>0 and not pool then
      info("locked","No offer meets the locked priorities. Unlock a stat to try other combinations.",t.accent)
    end
    if r.placement then
      local p=r.placement
      if p.plan then
        local assigned,left={},{}
        for i,entry in ipairs(p.plan) do assigned[i]=entry.stat.." "..entry.label end
        for i,v in ipairs(p.remaining) do left[i]=labels[v] end
        info("plan","Possible placement #"..p.number.." · "..table.concat(assigned,", "))
        if #left>0 then info("remaining","Remaining · "..table.concat(left,", "),t.muted) end
      else info("plan","Pool #"..p.number.." · "..p.remaining,t.accent) end
    end
    local note=pool and "Pools are sorted high to low. Raw slots have no Fit. Edited slots test feasibility only." or
      "Tap a stat to lock its target. Locks protect it from suggestions and presets. Highlighted names are class primes. Highs are observations, not caps."
    info("note",note,t.muted)
    local wide=w>=640
    local left=compact and 42 or 58
    local button=compact and 22 or 26
    local middle=compact and 62 or 84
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
      if pool then draw("name"..i,0,y,left,rh,row.name)
      else
        local name=row.name..(row.locked and "*" or "")
        draw("lock"..i,0,y+1,left-3,rh-3,row.prime and color(name,t.accent) or name,"lock",i,row.locked)
      end
      draw("down"..i,left,y+1,button,rh-3,row.locked and "·" or "−","down",i)
      draw("target"..i,left+button,y,middle,rh,centered(row.target==0 and "Off" or labels[row.target].." "..row.target))
      draw("up"..i,left+button+middle,y+1,button,rh-3,row.locked and "·" or "+","up",i)
      local avg=row.average and string.format("%.1f",row.average) or "—"
      draw("detail"..i,right,y,detailW,rh,detail(avg,row.mode or "—",high,row.first and "#"..row.first or "—",hits))
      y=y+rh
      local change=r.minimumChange
      if change and change.index==i and r.count>0 then
        local before=change.before
        info("minimumChange",string.format("%s %s → %s · Criteria %d → %d · Override only %d → %d · Qualify %d → %d of %d",
          row.name,labels[change.from] or "Off",labels[row.target] or "Off",before.criteria,r.criteria,
          before.overrideOnly,r.overrideOnly,before.qualified,r.qualified,r.count),t.jade)
      end
    end
    y=y+6
    buttons({"reset"},{"Reset preview and clear locks"})
    if not pool then
      if q.pinned then buttons({"pin","recall"},{"Replace pin","Recall pin"})
      else buttons({"pin"},{"Pin this preview until closing"}) end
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
      if r.bestFitNumber and r.bestFitNumber~=r.bestNumber then breakdown("bestFit","Best Fit #"..r.bestFitNumber,r.bestFitValues) end
      if r.closest and r.closest.number~=r.bestNumber and r.closest.number~=r.bestFitNumber then breakdown("near","Closest #"..r.closest.number,r.closest.values) end
    end
    if r.comparisons and #r.comparisons>1 then
      info("compare","History · Same preview rules for each race and class",t.accent)
      for i,b in ipairs(r.comparisons) do
        local hits=r.enabled>0 and (b.matches.." meet minimums · ") or ""
        local text=b.race.." / "..b.class.." · "..hits..Insights.countText(b)
        if b.fitCount>0 then text=text.." · "..b.goodFit.."/"..b.fitCount.." Good+ Fit" end
        if b.sessions>0 then text=text.." · "..b.sessions.." known sessions" end
        info("sample"..i,text,r.key==b.key and t.jade or t.text)
      end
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
