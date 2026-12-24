local Layout=require("layout")

do
  local function finiteGeometry(layout,width,height)
    for _,key in ipairs({"chat_requested_height","chat_height","chat_output_height","console_top",
      "console_remainder","chat_width","chat_x","chat_wrap_columns","header_height","bottom",
      "minimum_console_remainder","chat_functional_minimum"}) do
      local value=layout[key]
      eq(type(value),"number"); assert(value==value and value~=math.huge and value~=-math.huge,key.." must be finite")
      assert(value>=0,key.." must not be negative")
    end
    eq(layout.console_top,layout.header_height+layout.chat_height)
    eq(layout.console_top+layout.bottom+layout.console_remainder,height)
    eq(layout.chat_x,layout.console_left); eq(layout.chat_width,layout.console_width)
    eq(layout.console_left+layout.console_width+layout.console_right,width)
  end

  test("chat size presets use canonical geometry even when old percentage overrides exist",function()
    for _,case in ipairs({{"compact",120},{"normal",240},{"large",320}}) do
      local chat={size_mode=case[1],height_percent=.7,target_height=499,min_height=450,max_height=550}
      local r=Layout.compute(1920,1080,chat)
      eq(r.chat_size_mode,case[1]); eq(r.chat_requested_height,case[2]); eq(r.chat_height,case[2])
      eq(r.minimum_console_remainder,120); finiteGeometry(r,1920,1080)
      eq(chat.target_height,499); eq(chat.height_percent,.7)
    end
  end)

  test("custom chat height rounds boundaries and stays absolute across ordinary resizes",function()
    for _,case in ipairs({{80,80},{600,600},{239.49,239},{239.5,240},{"321.5",322}}) do
      local chat={size_mode="custom",height_pixels=case[1]}
      for _,size in ipairs({{1920,1080},{3840,2160},{1400,1080},{1399,1080},{800,1080},{799,1080}}) do
        local r=Layout.compute(size[1],size[2],chat)
        eq(r.chat_size_mode,"custom"); eq(r.chat_requested_height,case[2]); eq(r.chat_height,case[2])
        finiteGeometry(r,size[1],size[2]); eq(chat.height_pixels,case[1])
      end
    end
  end)

  test("custom chat clips to preserve console space and restores the original request after short resizes",function()
    local chat={size_mode="custom",height_pixels=600}
    for _,size in ipairs({{1920,1080},{1399,400},{800,408},{799,300},{320,260},{760,150},{1920,1080}}) do
      local r=Layout.compute(size[1],size[2],chat)
      eq(r.chat_size_mode,"custom"); eq(r.chat_requested_height,600); eq(chat.height_pixels,600)
      eq(r.chat_functional_minimum,60); eq(r.minimum_console_remainder,120)
      assert(r.chat_height>=60 and r.chat_height<=600); assert(r.console_remainder>=1)
      if size[2]>=1080 then eq(r.chat_height,600) else assert(r.chat_height<600) end
      finiteGeometry(r,size[1],size[2])
    end
  end)

  test("custom chat geometry honors the functional floor and adaptive console at exact boundaries",function()
    for _,width in ipairs({760,1200,1920}) do
      local baseline=Layout.compute(width,1080,{size_mode="custom",height_pixels=600})
      local threshold=baseline.header_height+baseline.bottom+60+120
      for _,delta in ipairs({-1,0,1}) do
        local height=threshold+delta
        local r=Layout.compute(width,height,{size_mode="custom",height_pixels=600})
        eq(r.chat_requested_height,600); eq(r.chat_height,delta==1 and 61 or 60)
        eq(r.console_remainder,delta==-1 and 119 or 120); finiteGeometry(r,width,height)
      end
    end
  end)

  test("hidden custom chat retains its requested size without reserving presentation space",function()
    local chat={visible=false,size_mode="custom",height_pixels=417}
    for _,size in ipairs({{1920,1080},{1200,200},{760,150},{320,260}}) do
      local r=Layout.compute(size[1],size[2],chat)
      eq(r.chat_size_mode,"custom"); eq(r.chat_requested_height,417)
      eq(r.chat_height,0); eq(r.chat_output_height,0); eq(r.chat_functional_minimum,0)
      finiteGeometry(r,size[1],size[2]); eq(chat.height_pixels,417)
    end
  end)

  test("nonfinite chat size input cannot poison layout geometry",function()
    for _,invalid in ipairs({0/0,math.huge,-math.huge,"nan","inf","bad",false,{}}) do
      local r=Layout.compute(1920,1080,{size_mode="custom",height_pixels=invalid})
      eq(r.chat_size_mode,"normal"); finiteGeometry(r,1920,1080)
      for _,field in ipairs({"target_height","min_height","max_height","height_percent","minimum_console_remainder"}) do
        local chat={[field]=invalid}
        finiteGeometry(Layout.compute(1920,1080,chat),1920,1080)
      end
    end
  end)

  test("chat sizing leaves legacy layouts unchanged until a new size is chosen",function()
    local legacy={height_percent=.25,target_height=287,min_height=91,max_height=411}
    for _,size in ipairs({{760,700},{1200,800},{1920,1080},{3840,2160}}) do
      local r=Layout.compute(size[1],size[2],legacy)
      local configured=math.max(91,math.min(411,math.floor(size[2]*.25*(287/(1080*.21))+.5)))
      eq(r.chat_size_mode,"normal"); eq(r.chat_requested_height,configured)
      eq(r.chat_height,math.min(configured,math.max(60,size[2]-r.header_height-r.bottom-120)))
      finiteGeometry(r,size[1],size[2])
    end
  end)
end
test("wide screens reserve seventeen percent for each HUD rail",function()
  local r=Layout.compute(1920,1080); eq(r.mode,"wide"); eq(r.left,326); eq(r.right,326); eq(r.console_gutter,10); eq(r.console_left,336); eq(r.console_width,1248); eq(r.header_height,74); eq(r.show_character_rail,true); eq(r.vitals_side,"center")
end)
test("chatbox aligns exactly with center console",function()
  local r=Layout.compute(1920,1080)
  eq(r.chat_x,r.console_left); eq(r.chat_width,r.console_width); eq(r.chat_height,240)
  eq(r.console_top,r.header_height+r.chat_height); eq(r.top,r.console_top)
end)
test("hidden chat returns its entire height to the main display",function()
  for _,size in ipairs({{760,700},{1200,800},{1920,1080},{3840,2160}}) do
    local shown=Layout.compute(size[1],size[2],{visible=true})
    local hidden=Layout.compute(size[1],size[2],{visible=false})
    eq(shown.chat_visible,true); eq(hidden.chat_visible,false)
    eq(hidden.chat_height,0); eq(hidden.chat_output_height,0)
    eq(hidden.console_top,hidden.header_height); eq(hidden.top,hidden.header_height)
    eq(hidden.console_width,shown.console_width); eq(hidden.bottom,shown.bottom)
    eq(hidden.console_remainder,shown.console_remainder+shown.chat_height)
    local restored=Layout.compute(size[1],size[2],{visible=true})
    eq(restored.console_top,shown.console_top); eq(restored.chat_height,shown.chat_height)
  end
end)
test("hidden chat stays zero height through tiny and narrow resizes",function()
  for _,size in ipairs({{120,150},{320,260},{400,300},{760,150},{1200,200}}) do
    local shown=Layout.compute(size[1],size[2])
    local hidden=Layout.compute(size[1],size[2],{visible=false,target_height=300})
    eq(hidden.chat_height,0); eq(hidden.chat_functional_minimum,0)
    eq(hidden.console_top+hidden.bottom+hidden.console_remainder,size[2])
    eq(hidden.console_remainder>=shown.console_remainder,true)
  end
end)
test("old chat settings without visibility remain shown",function()
  eq(Layout.compute(1200,800).chat_visible,true)
  eq(Layout.compute(1200,800,{enabled=true}).chat_visible,true)
end)
test("chat height scales and clamps",function()
  eq(Layout.compute(1200,650).chat_height>=160,true)
  eq(Layout.compute(3840,2160).chat_height<=320,true)
end)
test("chat allocation preserves a usable console remainder at medium and compact thresholds",function()
  for _,case in ipairs({{width=1200,header=66},{width=760,header=210}}) do
    local sample=Layout.compute(case.width,700); local threshold=case.header+sample.bottom+160+120
    local above=Layout.compute(case.width,threshold+1); local at=Layout.compute(case.width,threshold); local below=Layout.compute(case.width,threshold-1)
    eq(at.minimum_console_remainder,120)
    eq(above.chat_height,160); eq(above.console_remainder,121)
    eq(at.chat_height,160); eq(at.console_remainder,120)
    eq(below.chat_height,159); eq(below.console_remainder,120)
    eq(below.chat_height>0,true); eq(below.console_top<below.window_height,true)
  end
end)
test("short medium and compact layouts keep chat visible above the console remainder",function()
  local medium=Layout.compute(1200,200); local compact=Layout.compute(760,240)
  eq(medium.chat_height,60); eq(medium.chat_output_height,16); eq(medium.console_remainder,medium.window_height-medium.bottom-medium.console_top)
  eq(compact.chat_height,60); eq(compact.chat_output_height,16); eq(compact.console_remainder,compact.window_height-compact.bottom-compact.console_top)
  eq(medium.console_remainder>0,true); eq(compact.console_remainder>0,true)
  eq(medium.console_top<=medium.window_height,true); eq(compact.console_top<=compact.window_height,true)
end)
test("viable tiny compact windows preserve a real game console before optional lists",function()
  for _,size in ipairs({{400,300},{320,260}}) do
    for _,vitals in ipairs({{}, {psi={visible=true},web={visible=true}}}) do
      local r=Layout.compute(size[1],size[2],nil,nil,vitals)
      eq(r.chat_height,60); eq(r.console_remainder>=60,true); eq(r.console_top+r.bottom+r.console_remainder,r.window_height)
    end
  end
end)
test("functional chat chrome floor adapts the console minimum at medium and compact boundaries",function()
  for _,case in ipairs({{width=1200,header=66},{width=760,header=210}}) do
    local sample=Layout.compute(case.width,700); local threshold=case.header+sample.bottom+60+120
    local above=Layout.compute(case.width,threshold+1); local at=Layout.compute(case.width,threshold); local below=Layout.compute(case.width,threshold-1)
    eq(at.chat_functional_minimum,60); eq(at.chat_height,60); eq(at.chat_output_height,16); eq(at.console_remainder,120)
    eq(above.chat_height,61); eq(above.chat_output_height,17); eq(above.console_remainder,120)
    eq(below.chat_height,60); eq(below.chat_output_height,16); eq(below.console_remainder,119)
    eq(below.console_remainder>0,true)
  end
end)
test("extreme compact height compresses header before chat or console overrun",function()
  local r=Layout.compute(760,150)
  eq(r.header_height,56); eq(r.chat_height,60); eq(r.chat_output_height,16); eq(r.console_remainder,1)
  eq(r.console_top<=r.window_height,true)
end)
test("normal layouts retain their breakpoint headers and chat geometry",function()
  local compact=Layout.compute(760,700); local medium=Layout.compute(1200,800); local wide=Layout.compute(1920,1080)
  eq(compact.header_height,210); eq(compact.chat_height,160)
  eq(medium.header_height,66); eq(medium.chat_height,178)
  eq(wide.header_height,74); eq(wide.chat_height,240)
end)
test("chat wrap columns follow the center display width",function()
  local narrow=Layout.compute(1000,700); local wide=Layout.compute(1920,1080)
  eq(narrow.chat_wrap_columns<wide.chat_wrap_columns,true); eq(narrow.chat_wrap_columns>=30,true)
end)
test("chat wrap fallback never claims more columns than its computed width",function()
  local r=Layout.compute(120,500)
  eq(r.chat_wrap_columns,math.max(1,math.floor(r.chat_inner_width/r.chat_character_width)))
  eq(r.chat_wrap_columns<30,true)
end)
test("chat text scales slightly smaller than the surrounding HUD",function()
  eq(Layout.compute(760,700).chat_font,11)
  eq(Layout.compute(1920,1080).chat_font,13)
  eq(Layout.compute(3840,2160).chat_font,15)
end)
test("side text presets resize HUD cards without changing the main display",function()
  local small=Layout.compute(1200,800,nil,nil,nil,{side_text_scale=.9})
  local normal=Layout.compute(1200,800,nil,nil,nil,{side_text_scale=1})
  local large=Layout.compute(1200,800,nil,nil,nil,{side_text_scale=1.1})
  eq(small.body_font<normal.body_font,true); eq(large.body_font>normal.body_font,true)
  eq(small.list_font<normal.list_font,true); eq(large.list_font>normal.list_font,true)
  eq(small.console_width,normal.console_width); eq(large.console_width,normal.console_width)
  eq(small.chat_wrap_columns,normal.chat_wrap_columns); eq(large.chat_wrap_columns,normal.chat_wrap_columns)
end)
test("chat height follows supplied percentage while retaining reference target",function()
  local default=Layout.compute(1920,1080); local taller=Layout.compute(1920,1080,{height_percent=.25})
  eq(default.chat_height,240); eq(taller.chat_height>default.chat_height,true)
end)
test("medium screens preserve the seventeen sixty-six seventeen split",function()
  local r=Layout.compute(1200,800); eq(r.mode,"medium"); eq(r.left,204); eq(r.right,204); eq(r.console_gutter,6); eq(r.console_left,210); eq(r.console_width,780); eq(r.header_height,66); eq(r.show_character_rail,true); eq(r.show_room_compass,false); eq(r.vitals_side,"center")
end)
test("compact screens move all status out of side rails",function()
  local r=Layout.compute(760,700); eq(r.mode,"compact"); eq(r.left,0); eq(r.right,0); eq(r.header_height,210); eq(r.right_lists_mode,"compact-tabs"); eq(r.bottom,r.vitals_strip_height+r.command_line_clearance); eq(r.bottom>0,true); eq(r.show_room_compass,false)
end)
test("desktop breakpoint crossings retain rails until genuinely compact widths",function()
  for _,width in ipairs({999,1000,1399,1400}) do
    local r=Layout.compute(width,700)
    eq(r.mode,width>=1400 and "wide" or "medium")
    eq(r.left>0,true); eq(r.right>0,true); eq(r.console_width>0,true)
  end
end)
test("center vitals strip meets the native command line without duplicate clearance",function()
  for _,size in ipairs({{760,700},{1200,800},{2560,1400}}) do local r=Layout.compute(size[1],size[2]); eq(r.bottom,r.vitals_strip_height); eq(r.command_line_clearance,0); eq(r.console_remainder,r.window_height-r.console_top-r.bottom) end
end)
test("console gutter approximates half a percent but caps on wide displays",function()
  for _,case in ipairs({{1920,10},{2560,12},{3840,12},{7680,12}}) do
    local width,expected=case[1],case[2]
    local r=Layout.compute(width,1080)
    eq(r.console_gutter,expected)
    eq(r.console_left,r.left+expected)
    eq(r.console_right,r.right+expected)
    eq(r.console_width,width-r.console_left-r.console_right)
  end
end)
test("layout keeps a usable center console with capped gutters",function()
  for _,w in ipairs({1000,1024,1366,1400,1600,1920,2056,2560,3840,7680}) do
    local r=Layout.compute(w,900)
    eq(r.console_width>=math.floor(w*.60),true)
    eq(r.console_gutter<=12,true)
  end
end)
test("laptop layouts retain readable rails and use tabbed right cards under pressure",function()
  local small=Layout.compute(1024,600); eq(small.left>=190,true); eq(small.console_width>=math.floor(1024*.60),true); eq(small.right_lists_mode,"tabbed")
  local common=Layout.compute(1366,768); eq(common.left,math.floor(1366*.17)); eq(common.right_lists_mode,"stacked")
  local short=Layout.compute(1400,600); eq(short.right_lists_mode,"tabbed")
end)
test("responsive typography remains readable at every breakpoint",function()
  local compact=Layout.compute(760,700); local medium=Layout.compute(1200,800); local wide=Layout.compute(2056,1177); local ultra=Layout.compute(3840,2160)
  eq(compact.body_font>=16,true); eq(medium.body_font>=16,true); eq(wide.body_font>=20,true); eq(ultra.body_font>=22,true)
  eq(wide.heading_font>wide.body_font,true); eq(wide.gauge_height>=26,true); eq(wide.panel_padding>=16,true)
  eq(wide.small_font>=(wide.body_font-2)*2,true); eq(wide.gauge_height>=wide.small_font+10,true)
end)
test("equipment card typography and padding are smaller than standard cards",function()
  for _,size in ipairs({{1000,900},{1920,1080},{3840,2160}}) do
    local r=Layout.compute(size[1],size[2])
    eq(r.equipment_font<r.body_font,true)
    eq(r.equipment_font>=13,true)
    eq(r.equipment_padding<r.panel_padding,true)
  end
end)
test("scrollable rail lists keep a readable point size while headings stay larger",function()
  for _,size in ipairs({{1000,900},{1920,1080},{3840,2160}}) do
    local r=Layout.compute(size[1],size[2])
    eq(r.list_font>=13,true); eq(r.list_font<=14,true)
    eq(r.list_title_font,r.list_font+3)
  end
end)
test("multiview layout follows logical pane dimensions and stacks narrow Combat",function()
  for _,width in ipairs({800,900,960,1000,1075,1100}) do
    for _,height in ipairs({600,1000}) do
      local r=Layout.compute(width,height)
      eq(r.window_width,width); eq(r.window_height,height); eq(r.mode,"medium")
      eq(r.details_columns,1); eq(r.list_font,13); eq(r.combat_font>=13,true)
      eq(r.console_left+r.console_width+r.console_right,width)
      eq(r.console_width>=500,true); eq(r.right_lists_mode,"tabbed")
      local small=Layout.compute(width,height,nil,nil,nil,{side_text_scale=.8})
      eq(small.list_font>=12,true); eq(small.combat_font>=12,true)
    end
  end
  for _,width in ipairs({1920,2560,3840}) do
    local r=Layout.compute(width,1080)
    eq(r.details_columns,2); eq(r.right_lists_mode,"stacked")
  end
end)
test("Combat switches columns using padded seventeen-percent rail width rather than pane width",function()
  for _,font in ipairs({12,13,15,20}) do
    eq(Layout.detailsColumns(font*16-1,font),1)
    eq(Layout.detailsColumns(font*16,font),2)
    eq(Layout.detailsColumns(font*16+1,font),2)
  end
  for _,width in ipairs({800,900,960,1000,1075,1100,1400,1920,2560,3840}) do
    for _,scale in ipairs({.8,1,1.2}) do
      local r=Layout.compute(width,1000,nil,nil,nil,{side_text_scale=scale})
      local contentWidth=r.left-r.details_inset*2-r.combat_padding*2
      eq(r.details_columns,Layout.detailsColumns(contentWidth,r.combat_font))
      eq(r.list_font>=12,true); eq(r.combat_font>=12,true)
    end
  end
end)
test("header clock font fits the narrow medium identity rail",function()
  local medium=Layout.compute(1000,900); local wide=Layout.compute(1920,1080)
  eq(medium.header_clock_font,10); eq(wide.header_clock_font>=11,true)
  local estimatedLine=23*medium.header_clock_font*.6
  eq(estimatedLine<=medium.left-medium.panel_padding*2,true)
end)
test("component metrics grow without overflowing narrow layouts",function()
  for _,size in ipairs({{760,700},{900,650},{1200,800},{2056,1177},{3840,2160}}) do
    local r=Layout.compute(size[1],size[2]); eq(r.body_font<=22,true); eq(r.heading_font<=28,true); eq(r.panel_padding<=24,true); eq(r.gauge_height<=56,true)
  end
end)

test("content boxes scale with typography instead of clipping",function()
  local compact=Layout.compute(760,700); local wide=Layout.compute(1920,1080)
  eq(wide.title_height>=wide.heading_font+24,true)
  eq(wide.room_height>=wide.heading_font+wide.body_font*6+44,true)
  eq(wide.exit_height>=wide.small_font+12,true)
  eq(wide.identity_height>=wide.heading_font+wide.body_font*6+48,true)
end)

test("new cards derive dimensions from responsive fonts",function()
  for _,size in ipairs({{760,700},{1200,800},{2056,1177},{3840,2160}}) do
    local r=Layout.compute(size[1],size[2]); eq(r.inventory_row_height>=r.inventory_font+8,true); eq(r.details_line_height>=r.body_font+4,true); eq(r.compass_cell>=r.compass_font+10,true); eq(r.utility_height>=r.utility_font+10,true); eq(r.console_width>=math.floor(size[1]*.65),true)
  end
end)
test("Combat fits below identity and above the left room panel across text scales",function()
  eq(Layout.detailsPlacement(),"left")
  for _,size in ipairs({{800,408},{960,600},{1024,600},{1200,650},{1280,720},{1366,768},{1440,900},{1920,1080},{2560,1400}}) do
    for _,scale in ipairs({.8,1,1.2}) do for _,enabled in ipairs({false,true}) do
      local r=Layout.compute(size[1],size[2],nil,nil,nil,{movement_buttons=enabled,side_text_scale=scale})
      local g=Layout.lowerPanelGeometry(r,false,false,true)
      eq(g.details_y,r.header_height+g.identity_height+10)
      local bottom=g.details_y+g.details_height
      if g.equipment_height>0 then
        eq(g.equipment_y,bottom+10); eq(g.equipment_height,r.equipment_height)
        bottom=g.equipment_y+g.equipment_height
      end
      assert(bottom<=r.window_height-g.panel_height)
      if size[2]>=600 then eq(g.details_height,r.details_height) end
      if scale==1 and size[2]>=600 then
        assert(g.room_height>=r.lower_room_min_height); eq(g.roundtime_visible,true)
        if not enabled or size[2]>=720 then assert(g.mapper_height>=r.lower_mapper_min_height+r.lower_mapper_toolbar_height) end
        eq(g.compass_height>0,enabled)
      end
    end end
  end
end)
test("combat details reserve armor stance roundtime and position rows",function()
  eq(Layout.detailsCardRows(1),11)
  eq(Layout.detailsCardRows(2),6)
  eq(Layout.detailsCardRows(4),6)
end)
test("movement requires explicit opt-in and returns all button heights and gaps when off",function()
  for _,display in ipairs({{}, {movement_buttons=false}, {movement_buttons="true"}, {movement_buttons=1}}) do
    local r=Layout.compute(1920,1080,nil,nil,nil,display)
    eq(r.movement_buttons,false); eq(r.show_room_compass,false)
    local g=Layout.lowerPanelGeometry(r,false,false,true)
    eq(g.compass_height,0); eq(g.utility_height,0)
    eq(g.mapper_y+g.mapper_height+r.lower_roundtime_gap,g.roundtime_y)
    eq(g.room_height,g.mapper_y-g.content_top-r.lower_mapper_gap)
  end
  local off=Layout.compute(1920,1080)
  local on=Layout.compute(1920,1080,nil,nil,nil,{movement_buttons=true})
  eq(on.movement_buttons,true); eq(on.show_room_compass,true)
  local a,b=Layout.lowerPanelGeometry(off,false,false,true),Layout.lowerPanelGeometry(on,false,false,true)
  eq(b.compass_height,3*on.lower_compass_cell); eq(b.utility_height,2*on.lower_utility_height+5)
  eq(a.mapper_height-b.mapper_height,b.compass_height+6+b.utility_height+on.lower_row_gap)
  local compact=Layout.compute(760,700,nil,nil,nil,{movement_buttons=true})
  eq(compact.show_room_compass,false); eq(Layout.lowerPanelGeometry(compact,false,false,true).panel_height,0)
end)
test("right-side vitals stack uses compact readable gauge typography",function()
  local r=Layout.compute(1920,1080)
  eq(r.lower_scale,.8)
  eq(r.lower_title_height,0)
  eq(r.lower_small_font<=r.lower_body_font+1,true)
  eq(r.lower_gauge_height>=r.lower_small_font+12,true)
  for _,pair in ipairs({
    {r.lower_body_font,r.body_font},{r.lower_heading_font,r.heading_font},
    {r.lower_panel_padding,r.panel_padding},{r.lower_row_gap,r.row_gap},
    {r.lower_room_height,r.room_height},{r.lower_compass_cell,r.compass_cell},
    {r.lower_utility_height,r.utility_height}
  }) do eq(pair[1],math.floor(pair[2]*.8+.5)) end
end)
test("embedded mapper is allocated immediately above enabled compass on wide screens",function()
  local r=Layout.compute(1920,1080,nil,nil,nil,{movement_buttons=true})
  eq(r.mapper_visible,true); eq(r.lower_mapper_height>=300,true)
  local g=Layout.lowerPanelGeometry(r,false,false,true)
  eq(g.mapper_y+g.mapper_height+r.lower_row_gap,g.compass_y)
end)

test("moving vitals out of the navigation rail increases usable mapper space",function()
  local wide=Layout.compute(1920,1080); local geometry=Layout.lowerPanelGeometry(wide,true,true)
  eq(geometry.show_psi,true); eq(geometry.show_web,true)
  eq(geometry.content_top,wide.lower_panel_padding)
  eq(geometry.mapper_height>=300,true)
  eq(wide.vitals_side,"center")
end)
test("mapper toolbar reserves space above the existing usable map minimum",function()
  for _,size in ipairs({{1920,1080},{1200,800},{1200,650},{1000,650}}) do
    local r=Layout.compute(size[1],size[2]); local geometry=Layout.lowerPanelGeometry(r,false,false)
    eq(r.lower_mapper_toolbar_height>0,true)
    if geometry.mapper_height>0 then eq(geometry.mapper_height-r.lower_mapper_toolbar_height>=r.lower_mapper_min_height,true) end
  end
  local compact=Layout.compute(760,700)
  eq(compact.lower_mapper_toolbar_height,0)
end)
test("configured mapper minimum height affects feasible responsive layouts",function()
  local defaultWide=Layout.compute(1920,1080,nil,{minimum_height=90})
  local customWide=Layout.compute(1920,1080,nil,{minimum_height=180})
  eq(defaultWide.lower_mapper_min_height,140); eq(customWide.lower_mapper_min_height,180)
  eq(customWide.lower_mapper_height>=180,true)
  local customMedium=Layout.compute(1200,800,nil,{minimum_height=130})
  eq(customMedium.lower_mapper_min_height,130); eq(customMedium.lower_mapper_height>=130,true)
  local infeasible=Layout.compute(1200,420,nil,{minimum_height=180})
  local geometry=Layout.lowerPanelGeometry(infeasible,false,false)
  eq(geometry.mapper_height==0 or geometry.mapper_height>=180,true)
end)
test("medium and short windows preserve mapper before optional room detail",function()
  for _,size in ipairs({{1200,800},{1200,650},{1000,650}}) do
    local r=Layout.compute(size[1],size[2])
    eq(r.mapper_visible,true); eq(r.lower_mapper_height>=90,true)
    eq(r.lower_room_visible_height<=r.lower_room_height,true)
  end
end)
test("the chat height does not hide the map at the wide layout breakpoint",function()
  for _,width in ipairs({1399,1400,1440}) do
    for _,size in ipairs({"normal","large"}) do
      local layout=Layout.compute(width,550,{size_mode=size})
      local rail=Layout.lowerPanelGeometry(layout,false,false,true)
      eq(layout.mapper_visible,true)
      assert(rail.mapper_height>=layout.lower_mapper_min_height+layout.lower_mapper_toolbar_height)
      eq(rail.mapper_y+rail.mapper_height+layout.lower_roundtime_gap,rail.roundtime_y)
      assert(rail.panel_height<=550-rail.details_y-rail.details_height)
    end
  end
  eq(Layout.compute(1400,550,nil,{minimum_height=300}).mapper_visible,false)
end)

test("compact layouts may hide the embedded mapper",function()
  local r=Layout.compute(760,700)
  eq(r.mapper_visible,false); eq(r.lower_mapper_height,0); eq(r.lower_mapper_toolbar_height,0)
end)
test("disabled mapper releases its layout space at every noncompact resolution",function()
  for _,size in ipairs({{1920,1080},{1100,800}}) do
    local r=Layout.compute(size[1],size[2],{}, {enabled=false})
    eq(r.mapper_visible,false); eq(r.lower_mapper_height,0); eq(r.lower_mapper_toolbar_height,0)
  end
end)
test("lower panel reduction preserves location and mapper floors before hiding the mapper",function()
  local wide=Layout.compute(2560,1400); local full=Layout.lowerPanelGeometry(wide,true,true)
  eq(full.optional_count,2); eq(full.room_height,wide.lower_room_height); eq(full.mapper_height>=140,true)
  local medium=Layout.compute(1200,650); local constrained=Layout.lowerPanelGeometry(medium,true,true)
  eq(constrained.optional_count,2)
  eq(constrained.room_height>=medium.lower_room_min_height,true)
  if constrained.mapper_height>0 then eq(constrained.mapper_height>=90,true) end
  local impossible=Layout.compute(1200,420); local reduced=Layout.lowerPanelGeometry(impossible,true,true)
  eq(reduced.mapper_height,0)
  eq(reduced.panel_height<=impossible.window_height-impossible.header_height,true)
end)
test("active roundtime reserves only left navigation rail space",function()
  for _,size in ipairs({{1920,1080},{1200,800},{1000,650}}) do
    local layout=Layout.compute(size[1],size[2]); local ready=Layout.lowerPanelGeometry(layout,false,false,false); local active=Layout.lowerPanelGeometry(layout,false,false,true)
    eq(active.roundtime_visible,true); eq(active.roundtime_height,layout.lower_roundtime_height)
    eq(active.roundtime_y+active.roundtime_height,active.panel_height-layout.lower_panel_padding)
    eq(active.utility_y+active.utility_height+layout.lower_roundtime_gap,active.roundtime_y)
    eq(layout.console_width,size[1]-layout.console_left-layout.console_right)
    eq(layout.bottom,layout.vitals_strip_height+layout.command_line_clearance)
    eq(ready.roundtime_visible,false); eq(ready.utility_y+ready.utility_height,ready.panel_height-layout.lower_panel_padding)
  end
end)

test("combined Skills and Runes layout flag defaults on without changing legacy modes",function()
  for _,case in ipairs({
    {1920,1080,"stacked"},{1366,768,"stacked"},{960,1000,"tabbed"},
    {1920,600,"tabbed"},{760,700,"compact-tabs"},{320,260,"compact-tabs"},
  }) do
    local r=Layout.compute(case[1],case[2])
    eq(r.combine_skills_runes,true); eq(type(r.combine_skills_runes),"boolean")
    eq(r.right_lists_mode,case[3])
  end
end)
test("combined layout preference normalizes missing values and only explicit false disables it",function()
  for _,display in ipairs({{}, {combine_skills_runes=true}, {combine_skills_runes=0}, {combine_skills_runes="false"}}) do
    local r=Layout.compute(1200,800,nil,nil,nil,display)
    eq(r.combine_skills_runes,true); eq(r.right_lists_mode,"tabbed")
  end
  local display={combine_skills_runes=false,skills_runes_tab="runes"}
  local r=Layout.compute(1200,800,nil,nil,nil,display)
  eq(r.combine_skills_runes,false); eq(r.right_lists_mode,"tabbed")
  eq(display.combine_skills_runes,false); eq(display.skills_runes_tab,"runes")
end)
test("combining lists does not change the console vitals fonts or legacy size metrics",function()
  for _,size in ipairs({{320,260},{760,700},{960,1000},{1366,768},{1920,1080},{3840,2160}}) do
    for _,scale in ipairs({.8,1,1.2}) do
      local on=Layout.compute(size[1],size[2],nil,nil,nil,{combine_skills_runes=true,side_text_scale=scale})
      local off=Layout.compute(size[1],size[2],nil,nil,nil,{combine_skills_runes=false,side_text_scale=scale})
      eq(on.combine_skills_runes,true); eq(off.combine_skills_runes,false)
      for _,key in ipairs({"mode","right_lists_mode","console_left","console_width","console_right",
        "console_top","console_remainder","header_height","chat_height","bottom","vitals_strip_height",
        "list_font","list_title_font","list_row_height","list_horizontal_scrollbar_height","combat_font"}) do
        eq(on[key],off[key])
      end
    end
  end
end)
test("combined preference survives short compact narrow and normal geometry computations",function()
  local display={combine_skills_runes=true,skills_runes_tab="runes"}
  for _,size in ipairs({{1920,1080},{960,1000},{800,408},{320,260},{760,700},{1920,1080}}) do
    local r=Layout.compute(size[1],size[2],nil,nil,nil,display)
    eq(r.combine_skills_runes,true); eq(display.combine_skills_runes,true)
    eq(display.skills_runes_tab,"runes")
    eq(r.console_top+r.console_remainder+r.bottom,size[2])
  end
end)
