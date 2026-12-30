local ChatSize=require("chat_size")
local Layout={}
-- The character cards and the bottom-anchored room panel share one left rail.
-- Card positions are relative to the root, room controls to their panel.
function Layout.lowerPanelGeometry(layout,psiVisible,webVisible,roundtimeActive)
  local top=layout.header_height
  local remaining=layout.mode=="compact" and 0 or math.max(0,layout.window_height-top-layout.command_line_clearance)
  local function take(height)
    local used=math.min(height,remaining)
    remaining=remaining-used
    return used
  end
  local gap=10
  local inset=layout.lower_panel_padding
  local identity=take(layout.heading_font+layout.body_font+2*layout.panel_padding+10)
  local details=0
  if remaining>=gap+layout.combat_line_height+2*layout.combat_padding then
    details=take(gap+layout.details_height)-gap
  end

  -- Keep the room heading and a usable map ahead of optional equipment and
  -- extra lines. Hidden groups consume neither their padding nor their gaps.
  local roundtime,room,mapper,compass,utility=0,0,0,0,0
  if roundtimeActive and remaining>=2*inset+layout.lower_roundtime_height then
    roundtime=take(2*inset+layout.lower_roundtime_height)-2*inset
  end
  local room_cost=layout.lower_room_min_height+(roundtime>0 and layout.lower_roundtime_gap or 2*inset)
  if remaining>=room_cost then
    take(room_cost)
    room=layout.lower_room_min_height
    local movement=layout.lower_compass_cell*3+6+layout.lower_utility_height*2+5+layout.lower_row_gap
    if layout.movement_buttons and remaining>=movement then
      take(movement)
      compass=layout.lower_compass_cell*3
      utility=layout.lower_utility_height*2+5
    end
    local minimum=layout.lower_mapper_min_height+layout.lower_mapper_toolbar_height
    if layout.mapper_visible and remaining>=minimum+layout.lower_mapper_gap then
      take(minimum+layout.lower_mapper_gap)
      mapper=minimum
      -- The embedded chart needs 56px above the native 61px area picker.
      local chart=math.min(layout.lower_mapper_height,layout.lower_mapper_toolbar_height+56+61)
      mapper=mapper+take(math.max(0,chart-mapper))
    end
  end
  identity=identity+take(layout.identity_height-identity)
  local equipment=0
  if remaining>=gap+layout.equipment_height then equipment=take(gap+layout.equipment_height)-gap end
  if room>0 then room=room+take(layout.lower_room_height-room) end
  if mapper>0 then mapper=mapper+take(layout.lower_mapper_height-mapper) end

  local details_y=top+identity+gap
  local equipment_y=details_y+details+gap
  local mapper_y=inset+room+(mapper>0 and layout.lower_mapper_gap or 0)
  local compass_y=mapper_y+mapper+(compass>0 and layout.lower_row_gap or 0)
  local utility_y=compass_y+compass+(compass>0 and 6 or 0)
  local roundtime_y=utility_y+utility+(roundtime>0 and room>0 and layout.lower_roundtime_gap or 0)
  local panel=(roundtime>0 or room>0) and roundtime_y+roundtime+inset or 0
  return {identity_height=identity,details_y=details_y,details_height=details,
    equipment_y=equipment_y,equipment_height=equipment,
    panel_height=panel,optional_count=(psiVisible and 1 or 0)+(webVisible and 1 or 0),show_psi=psiVisible==true,
    show_web=webVisible==true,room_height=room,
    mapper_height=mapper,content_top=inset,mapper_y=mapper_y,compass_y=compass_y,
    utility_y=utility_y,compass_height=compass,utility_height=utility,
    roundtime_visible=roundtime>0,roundtime_y=roundtime_y,roundtime_height=roundtime}
end
function Layout.detailsPlacement() return "left" end
function Layout.detailsColumns(contentWidth,font)
  return contentWidth>=font*16 and 2 or 1
end
-- Narrow cards put stance and roundtime values on their own lines and retain
-- OR, DR and posture. Include one spare line for Qt's rich-text metrics.
function Layout.detailsCardRows(columns) return columns==1 and 11 or 6 end
local function clamp(value,minimum,maximum) return math.max(minimum,math.min(maximum,math.floor(value+0.5))) end
local function finiteChatMetric(value,fallback,minimum,maximum)
  local number=(type(value)=="number" or type(value)=="string") and tonumber(value) or nil
  if not number or number~=number or number==math.huge or number==-math.huge then return fallback end
  return math.max(minimum,math.min(maximum,number))
end
local function chatMetrics(width,height,layout,settings)
  settings=ChatSize.forLayout(type(settings)=="table" and settings or {})
  layout.chat_visible=settings.visible~=false
  local default_percent=.21
  local target=finiteChatMetric(settings.target_height,240,0,1000000)
  local minimum=finiteChatMetric(settings.min_height,160,0,1000000)
  local maximum=finiteChatMetric(settings.max_height,320,0,1000000)
  local percent=finiteChatMetric(settings.height_percent,default_percent,0,1)
  local minimum_console_remainder=math.floor(finiteChatMetric(settings.minimum_console_remainder,120,1,1000000))
  local chat_chrome_height=44
  local chat_output_minimum=16
  local chat_functional_minimum=layout.chat_visible and (chat_chrome_height+chat_output_minimum) or 0
  if maximum<minimum then maximum=minimum end
  local bottom=tonumber(layout.bottom) or 0
  layout.header_height=math.min(layout.top,math.max(0,height-bottom-chat_functional_minimum-1))
  local configured_height=settings.size_mode=="custom" and settings.height_pixels or clamp(height*percent*(target/(1080*default_percent)),minimum,maximum)
  layout.chat_size_mode=settings.size_mode
  layout.chat_requested_height=configured_height
  local available=math.max(0,height-layout.header_height-bottom)
  local adaptive_console_remainder=math.min(minimum_console_remainder,math.max(1,available-chat_functional_minimum))
  local available_chat=math.min(math.max(0,available-1),math.max(chat_functional_minimum,available-adaptive_console_remainder))
  layout.minimum_console_remainder=minimum_console_remainder
  layout.chat_functional_minimum=chat_functional_minimum
  layout.chat_height=layout.chat_visible and math.min(configured_height,available_chat) or 0
  layout.chat_x=layout.console_left
  layout.chat_width=layout.console_width
  layout.chat_padding=8
  layout.chat_scrollbar_allowance=18
  layout.chat_font=clamp(width/148,11,15)
  layout.chat_character_width=math.max(6,layout.chat_font*.62)
  layout.chat_inner_width=math.max(1,layout.chat_width-(2*layout.chat_padding)-layout.chat_scrollbar_allowance)
  layout.chat_wrap_columns=math.max(1,math.floor(layout.chat_inner_width/layout.chat_character_width))
  layout.console_top=layout.header_height+layout.chat_height
  layout.console_remainder=math.max(0,height-bottom-layout.console_top)
  layout.chat_output_height=math.max(0,layout.chat_height-chat_chrome_height)
  layout.top=layout.console_top
  return layout
end
local function metrics(width,height,layout,chatSettings,mapperSettings,vitals,displaySettings)
  layout.console_gutter=layout.mode=="compact" and 0 or math.min(12,math.floor(width*.005+.5))
  layout.console_left=layout.left+layout.console_gutter
  layout.console_right=layout.right+layout.console_gutter
  layout.console_width=width-layout.console_left-layout.console_right
  -- Leave room for Mudlet's main-console scrollbar and inner frame when
  -- translating the live pixel width into a character wrap width.
  layout.main_wrap_scrollbar_allowance=24
  displaySettings=type(displaySettings)=="table" and displaySettings or {}
  local textScale=math.max(.8,math.min(1.2,tonumber(displaySettings.side_text_scale) or 1))
  local baseBody=clamp(width/100,16,22)
  local baseHeading=clamp(baseBody+5,21,27)
  local basePanelPadding=clamp(width/120,12,22)
  local baseRowGap=clamp(baseBody*.7,11,15)
  local baseEquipmentFont=clamp(baseBody-3,13,18)
  local baseInventoryFont=clamp(baseBody-2,14,20)
  -- Geyser.Label:setFontSize uses points. Keep rail lists readable without
  -- changing the separate, height-constrained compact header band.
  local baseListFont=clamp(baseInventoryFont-4,layout.mode=="compact" and 10 or 13,14)
  local baseCompassFont=clamp(baseBody,16,22)
  local baseUtilityFont=clamp(baseBody-4,12,18)
  layout.side_text_scale=textScale
  layout.body_font=clamp(baseBody*textScale,13,27); layout.small_font=clamp((layout.body_font-2)*2,24,44); layout.heading_font=clamp(baseHeading*textScale,17,32)
  layout.equipment_font=clamp(baseEquipmentFont*textScale,11,21)
  layout.equipment_line_height=layout.equipment_font+4
  layout.header_clock_font=layout.mode=="medium" and 10 or clamp(layout.body_font-5,11,17)
  layout.color_toggle_font=clamp(layout.body_font-5,10,14)
  layout.color_toggle_height=clamp(layout.color_toggle_font+8,20,24)
  layout.attribute_strip_font=clamp(layout.console_width/100,10,14)
  layout.panel_padding=clamp(basePanelPadding*textScale,8,26); layout.gauge_height=clamp(layout.small_font+10,34,54); layout.row_gap=clamp(baseRowGap*textScale,8,18)
  layout.equipment_padding=clamp(layout.panel_padding*.7,6,16)
  layout.combat_font=clamp(math.max(13,baseEquipmentFont-1)*textScale,12,20); layout.combat_line_height=layout.combat_font+5; layout.combat_padding=clamp(layout.equipment_padding-1,5,14)
  layout.movement_buttons=displaySettings.movement_buttons==true
  -- On laptop rails, first use the card margins, then at most one font
  -- pixel, to fit both Combat columns. Narrow panes keep stacked values.
  local inner=layout.left-layout.combat_padding*2
  local fit=math.floor((inner-8)/16)
  if fit>=12 and fit==layout.combat_font-1 then
    layout.combat_font=fit
    layout.combat_line_height=fit+5
  end
  layout.details_inset=layout.panel_padding
  if fit>=layout.combat_font then
    layout.details_inset=math.min(layout.panel_padding,math.floor((inner-layout.combat_font*16)/2))
  end
  layout.details_columns=Layout.detailsColumns(inner-2*layout.details_inset,layout.combat_font)
  layout.details_height=layout.combat_line_height*Layout.detailsCardRows(layout.details_columns)+layout.combat_padding*2+4
  -- Four compact rows, with extra leading at larger text scales.
  layout.equipment_padding=math.min(layout.equipment_padding,layout.left<225 and 3 or layout.left<275 and 5 or 8)
  layout.equipment_height=4*layout.equipment_line_height+4+math.max(0,layout.equipment_font-14)
  layout.title_height=layout.heading_font+30
  layout.room_height=layout.heading_font+layout.body_font*6+54; layout.exit_height=layout.small_font+16
  -- Allow a full name and six detail rows, including language and visibility.
  layout.identity_height=math.max(layout.heading_font+layout.body_font*7+56,
    2*layout.panel_padding+math.ceil(1.3*(layout.heading_font+layout.body_font*6))+4)
  layout.inventory_font=clamp(baseInventoryFont*textScale,11,23); layout.inventory_row_height=layout.inventory_font+10
  layout.list_font=clamp(baseListFont*textScale,layout.mode=="compact" and 9 or 12,17); layout.list_title_font=layout.list_font+3; layout.list_row_height=math.ceil(layout.list_font*1.3); layout.list_visible_rows=5
  layout.list_padding=clamp(layout.panel_padding*.5,4,12)
  layout.list_horizontal_scrollbar_height=clamp(layout.list_font+3,16,20)
  layout.details_line_height=layout.body_font+6; layout.compass_font=clamp(baseCompassFont*textScale,13,27); layout.compass_cell=layout.compass_font+14
  layout.utility_font=clamp(baseUtilityFont*textScale,10,22); layout.utility_height=layout.utility_font+12
  local function scaled(value) return math.floor(value*.8+.5) end
  layout.lower_scale=.8
  layout.lower_body_font=scaled(layout.body_font); layout.lower_small_font=layout.lower_body_font; layout.lower_heading_font=scaled(layout.heading_font)
  layout.lower_panel_padding=scaled(layout.panel_padding); layout.lower_gauge_height=layout.lower_small_font+14; layout.lower_row_gap=scaled(layout.row_gap)
  layout.lower_title_height=0; layout.lower_room_height=scaled(layout.room_height)
  layout.lower_room_min_height=math.max(layout.lower_heading_font+layout.lower_body_font+20,56)
  layout.lower_compass_font=scaled(layout.compass_font); layout.lower_compass_cell=scaled(layout.compass_cell)
  layout.lower_utility_font=scaled(layout.utility_font); layout.lower_utility_height=scaled(layout.utility_height); layout.lower_section_gap=scaled(44)
  layout.lower_roundtime_font=math.max(11,layout.lower_utility_font-1)
  layout.lower_roundtime_height=layout.lower_roundtime_font+10
  layout.lower_roundtime_gap=5
  layout.vitals_strip_padding=6
  layout.vitals_strip_gap=6
  local active=2+((vitals and vitals.psi and vitals.psi.visible) and 1 or 0)+((vitals and vitals.web and vitals.web.visible) and 1 or 0)
  layout.vitals_strip_rows=(layout.mode=="compact" and active>2) and 2 or 1
  -- Keep top/side breathing room, but no lower inset: the gauges should meet
  -- Mudlet's native command line without a visible empty band.
  layout.vitals_strip_height=layout.lower_gauge_height*layout.vitals_strip_rows+layout.vitals_strip_gap*(layout.vitals_strip_rows-1)+layout.vitals_strip_padding
  -- Geyser's usable root already ends above Mudlet's native command line.
  -- Reserving its height again creates a visible empty band above the input.
  layout.command_line_clearance=0
  layout.bottom=layout.vitals_strip_height+layout.command_line_clearance; layout.window_height=height
  if layout.mode=="compact" then
    -- On exceptionally short windows, essential game output wins over the
    -- optional compact list band. Keep at least three lines of console while
    -- allowing the list strip to grow back automatically as height returns.
    local consoleFloor=math.min(120,math.max(60,math.floor(height*.20)))
    layout.top=math.max(62,math.min(layout.top,height-layout.bottom-60-consoleFloor))
  end
  chatMetrics(width,height,layout,chatSettings)
  layout.compact_minimal_header=layout.mode=="compact" and layout.header_height<90
  layout.compact_band_top=layout.compact_minimal_header and 28 or 62
  layout.lower_mapper_gap=layout.lower_row_gap
  if layout.mode=="compact" or (type(mapperSettings)=="table" and mapperSettings.enabled==false) then
    layout.mapper_visible=false; layout.lower_mapper_height=0; layout.lower_mapper_min_height=0; layout.lower_mapper_toolbar_height=0
  else
    mapperSettings=type(mapperSettings)=="table" and mapperSettings or {}
    local responsiveMinimum=layout.mode=="wide" and 140 or 90
    local minimum=math.max(responsiveMinimum,math.floor(tonumber(mapperSettings.minimum_height) or 90))
    local toolbar=scaled(30)
    layout.lower_mapper_min_height=minimum
    layout.lower_mapper_toolbar_height=toolbar
    local available=math.max(0,height-layout.header_height-layout.command_line_clearance)
    local percent=math.max(.20,math.min(.70,tonumber(mapperSettings.height_percent) or .40))
    local maximum=clamp(tonumber(mapperSettings.maximum_height) or 380,minimum,700)
    local desired=clamp(available*percent,minimum,maximum)
    -- Chat uses the middle column. Let the actual side rail decide whether
    -- the map fits, including the space for roundtime and movement controls.
    layout.mapper_visible=true
    layout.lower_mapper_height=desired+toolbar
  end
  local lower=Layout.lowerPanelGeometry(layout,false,false,true)
  if layout.mapper_visible and lower.mapper_height==0 then
    local minimum=math.max(90,math.floor(tonumber(mapperSettings.minimum_height) or 90))
    if minimum<layout.lower_mapper_min_height then
      layout.lower_mapper_min_height=minimum
      lower=Layout.lowerPanelGeometry(layout,false,false,true)
    end
    if lower.mapper_height==0 then layout.mapper_visible=false; layout.lower_mapper_height=0 end
  end
  layout.lower_room_visible_height=lower.room_height
  layout.show_room_compass=lower.compass_height>0
  return layout
end
function Layout.compute(width,height,chatSettings,mapperSettings,vitals,displaySettings)
  width=tonumber(width) or 1200; height=tonumber(height) or 800
  local rail=math.floor(width*.17)
  -- Keep the requested 17% desktop proportion, but do not let common laptop
  -- windows squeeze both rails below a readable width while ample center space
  -- still exists. Very narrow windows retain the proportional fallback and use
  -- tabbed list cards rather than sacrificing the game console.
  if width>=1000 then rail=math.max(190,rail) end
  rail=math.min(rail,math.max(0,math.floor((width-520)/2)))
  local result
  if width>=1400 then result=metrics(width,height,{mode="wide",left=rail,right=rail,top=74,bottom=0,show_character_rail=true,vitals_side="center"},chatSettings,mapperSettings,vitals,displaySettings)
  elseif width>=800 then result=metrics(width,height,{mode="medium",left=rail,right=rail,top=66,bottom=0,show_character_rail=true,vitals_side="center"},chatSettings,mapperSettings,vitals,displaySettings)
  else result=metrics(width,height,{mode="compact",left=0,right=0,top=210,bottom=0,show_character_rail=false,vitals_side="center"},chatSettings,mapperSettings,vitals,displaySettings) end
  result.window_width=width
  result.window_height=height
  result.narrow_rails=result.mode~="compact" and rail<205
  result.combine_skills_runes=not (type(displaySettings)=="table" and displaySettings.combine_skills_runes==false)
  result.right_lists_mode=result.mode=="compact" and "compact-tabs" or ((result.narrow_rails or height<760) and "tabbed" or "stacked")
  return result
end
return Layout
