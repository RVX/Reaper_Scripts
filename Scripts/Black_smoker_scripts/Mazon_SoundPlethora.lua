--[[
  Mazon SoundPlethora

  Live signal generator for a selected REAPER track.
  Select one track and click USE SELECTED TRACK to add or reuse the generator.
  Run the script again and choose New instance for another window and track.
  Each window controls one track; the same track cannot be used by two windows.
  Sound settings are saved with each track in the REAPER project. Save the project
  to keep them. A new track starts with the window's current settings.
  START replaces the track's first two audio channels with the generated signal;
  STOP and closing this window return those channels to their normal input.
  Routing, record arm, monitoring, and record mode are not changed.
  To record the signal, configure the track to record its output in REAPER.
  Stop the generator before saving the project to avoid restoring it enabled.
  Click the knob's center to enter a frequency (0.1 Hz precision).
  All numeric fields edit inline: type to replace, Enter applies.
  Space toggles START/STOP; Esc cancels editing and stops. Hold Space without
  retriggering. Keyboard shortcuts apply while this window has focus.
  Drag its outer ring vertically; hold Shift for fine adjustment.
  LOW covers 0.1-200 Hz; FULL covers 0.1-20000 Hz. Changing ranges never changes
  the frequency. Above LOW, the first knob movement returns to its upper edge.
  Choose a linear or logarithmic scale, or learn an absolute MIDI CC.
  MIDI pickup re-engages after range, scale, or manual frequency changes.
  Wheel over the knob: 1 Hz per notch; Shift-wheel: 0.1 Hz.
  Click a favorite to recall it; right-click to edit its frequency inline.
  Editing a favorite saves the preset without changing the generated frequency.
  Favorites, MIDI assignment and presets are shared defaults; START does not persist.
  Windows using the same MIDI assignment can respond to the same controller.
  The track peak meter includes downstream processing. The level ceiling only
  limits this generator, not other FX, track gain, routing or speaker excursion.
  Sweep progress and frequency are read from the generator's audio processing.
  RESONANCE: start a sweep, HOLD its tone, fine-tune, then RESUME from that tone.
  COMPOSE: eight sine oscillators mixed to mono (duplicated on channels 1/2).
  Enable rows, then START. Changing pages stops the generator before switching
  engines; PRESETS recalls open the relevant engine page, still stopped.
  Hover over a page tab for its instructions.
  Each oscillator has a LOW (0.1-200 Hz) or FULL (0.1-20000 Hz) drag range.
  Click Hz to type; drag vertically to adjust, with Shift for fine adjustment.
  Switching ranges preserves Hz; dragging from above LOW returns to 200 Hz.
  Each oscillator has relative level, phase, FM depth in cents, AM depth in %,
  and a 1-3600 second modulation period shared by its FM and AM.
  FM stays between 0.1 Hz and the lower of 20000 Hz or 49% of the sample rate.
  PRESETS: Tests and Compositions banks, 16 slots each. Recall always stops;
  saving and renaming stay inline. Track selection and MIDI are not presets.
  Saving a held sweep stores a sine tone at the held frequency.
]]

local JSFX_NAME = "pyTREMOR/Mazon_SoundPlethora"
local JSFX_DESC = "SoundPlethora Generator (Mazon)"
local JSFX_CONTENT = [[
desc:SoundPlethora Generator (Mazon)

slider1:1000<0.1,20000,0.1>Frequency Hz
slider2:0<0,7,1{Sine,Pink Noise,Log Sweep,White Noise,Impulse,Square,Burst,Oct-Band}>Signal Type
slider3:-36<-60,0,0.1>Volume dBFS
slider4:0.1<0.1,20000,0.1>Sweep Low Hz
slider5:20000<0.1,20000,0.1>Sweep High Hz
slider6:5<1,120,0.1>Period sec
slider7:0<0,1,1{Off,On}>Generator
slider8:-12<-60,0,0.1>Generator level ceiling dBFS
slider9:0<0,20000,0.1>-Live sweep frequency Hz
slider10:0<0,1,0.0001>-Live sweep progress
slider11:0<0,1,1{Single,Compose}>Engine mode
slider12:0<0,1,1{Sweep,Hold}>Sweep hold
slider13:1000<0.1,20000,0.1>-Held frequency Hz
__OSCILLATOR_SLIDERS__
slider62:0<0,1000000,1>-Hold acknowledgement

@init
phase=0; sweep_t=0; imp_t=100000; burst_t=0;
b0=b1=b2=b3=b4=b5=b6=0;
oct_x1=oct_x2=oct_y1=oct_y2=0;
mix=0; last_type=-1; last_enabled=0;
last_hold=0; mode_mix=0;
osc_freq=0; osc_db=16; osc_offset=32; osc_fm=48; osc_am=64;
osc_period=80; osc_phase=96; osc_lfo=112; osc_gain=128; osc_offset_smooth=144;

@slider
_f=slider1; _t=slider2; _v=10^(min(slider3,slider8)/20);
_sl=slider4; _sh=slider5; _sd=slider6; _enabled=slider7;
_mode=slider11; _hold=slider12;
(_t!=last_type || (_enabled && !last_enabled)) ? (
  sweep_t=0; imp_t=100000; burst_t=0;
);
(_hold && !last_hold) ? (
  slider13=_sl*exp(min(1,sweep_t/_sd)*log(_sh/_sl));
  slider62=(slider62+1)%1000000;
  sliderchange(slider13);
  sliderchange(slider62);
);
(!_hold && last_hold) ? (
  sweep_t=max(0,min(1,log(max(_sl,min(_sh,slider13))/_sl)/log(_sh/_sl)))*_sd;
);
last_hold=_hold;
__OSCILLATOR_PARAMS__
last_type=_t; last_enabled=_enabled;
oct_w0=2*$pi*min(_f,srate*0.49)/srate;
oct_alpha=sin(oct_w0)*0.5/1.414;
oct_b0n=oct_alpha/(1+oct_alpha);
oct_b2n=-oct_alpha/(1+oct_alpha);
oct_a1n=(-2*cos(oct_w0))/(1+oct_alpha);
oct_a2n=(1-oct_alpha)/(1+oct_alpha);

@block
slider9=(_enabled && _t==2 && !_mode) ? (_hold ? slider13 : _sl*exp(sweep_t/_sd*log(_sh/_sl))) : 0;
slider10=(_enabled && _t==2 && !_mode) ? (_hold ?
  max(0,min(1,log(max(_sl,min(_sh,slider13))/_sl)/log(_sh/_sl))) : min(1,sweep_t/_sd)) : 0;
sliderchange(768);

@sample
_enabled ? mix=min(1,mix+1/(srate*0.01)) : mix=max(0,mix-1/(srate*0.01));
mix>0 ? (
  _t==0?(
    phase+=_f*$pi*2/srate; phase>$pi*2?phase-=$pi*2;
    s=sin(phase)*_v;
  ):_t==1?(
    white=rand(2)-1;
    b0=0.99886*b0+white*0.0555179; b1=0.99332*b1+white*0.0750759;
    b2=0.96900*b2+white*0.1538520; b3=0.86650*b3+white*0.3104856;
    b4=0.55000*b4+white*0.5329522; b5=-0.7616*b5-white*0.0168980;
    s=(b0+b1+b2+b3+b4+b5+b6+white*0.5362)*0.11*_v;
    b6=white*0.115926;
  ):_t==2?(
    !_hold ? (sweep_t+=1/srate; sweep_t>=_sd?sweep_t=0;);
    cf=_hold ? slider13 : _sl*exp(sweep_t/_sd*log(_sh/_sl));
    phase+=cf*$pi*2/srate; phase>$pi*2?phase-=$pi*2;
    s=sin(phase)*_v;
  ):_t==3?(
    s=(rand(2)-1)*_v;
  ):_t==4?(
    _enabled && mix>=1 ? (
      imp_t+=1/srate;
      imp_t>=_sd?(imp_t=0; s=_v;):(s=0;);
    ):(s=0;);
  ):_t==5?(
    phase+=_f*$pi*2/srate; phase>$pi*2?phase-=$pi*2;
    s=(sin(phase)>=0?1:-1)*_v;
  ):_t==6?(
    burst_t+=1/srate; burst_t>=_sd?burst_t=0;
    burst_t<_sd*0.3?(
      phase+=_f*$pi*2/srate; phase>$pi*2?phase-=$pi*2;
      s=sin(phase)*_v;
    ):(s=0;);
  ):(
    white=rand(2)-1;
    b0=0.99886*b0+white*0.0555179; b1=0.99332*b1+white*0.0750759;
    b2=0.96900*b2+white*0.1538520; b3=0.86650*b3+white*0.3104856;
    b4=0.55000*b4+white*0.5329522; b5=-0.7616*b5-white*0.0168980;
    pink=(b0+b1+b2+b3+b4+b5+b6+white*0.5362)*0.11;
    b6=white*0.115926;
    oct_y0=oct_b0n*pink+oct_b2n*oct_x2-oct_a1n*oct_y1-oct_a2n*oct_y2;
    oct_x2=oct_x1; oct_x1=pink; oct_y2=oct_y1; oct_y1=oct_y0;
    s=oct_y0*8*_v;
  );
  total=0; weight=0; oi=0;
  loop(8,
    target_gain=osc_db[oi]<=-61 ? 0 : 10^(osc_db[oi]/20);
    osc_gain[oi]+=(target_gain-osc_gain[oi])*min(1,1/(srate*0.01));
    osc_offset_smooth[oi]+=(osc_offset[oi]-osc_offset_smooth[oi])*min(1,1/(srate*0.01));
    osc_lfo[oi]+=2*$pi/(srate*osc_period[oi]);
    osc_lfo[oi]>=2*$pi ? osc_lfo[oi]-=2*$pi;
    of=max(0.1,min(min(20000,srate*0.49),osc_freq[oi]*2^(sin(osc_lfo[oi])*osc_fm[oi]/1200)));
    osc_phase[oi]+=of*2*$pi/srate;
    osc_phase[oi]>=2*$pi ? osc_phase[oi]-=2*$pi;
    am=1-osc_am[oi]*0.005+osc_am[oi]*0.005*sin(osc_lfo[oi]);
    total+=sin(osc_phase[oi]+osc_offset_smooth[oi]*$pi/180)*osc_gain[oi]*am;
    weight+=osc_gain[oi];
    oi+=1;
  );
  mode_mix+=(_mode-mode_mix)*min(1,1/(srate*0.01));
  s=s*(1-mode_mix)+total/max(1,weight)*_v*mode_mix;
  s=max(-_v,min(_v,s));
  spl0=spl0*(1-mix)+s*mix;
  spl1=spl1*(1-mix)+s*mix;
);
]]

local oscillator_sliders,oscillator_params={},{}
local oscillator_specs={
  {"Frequency Hz","100<0.1,20000,0.1>","osc_freq"},
  {"Relative level dB","-61<-61,0,0.1>","osc_db"},
  {"Phase degrees","0<0,360,0.1>","osc_offset"},
  {"FM cents","0<0,1200,0.1>","osc_fm"},
  {"AM percent","0<0,100,0.1>","osc_am"},
  {"Modulation sec","30<1,3600,0.1>","osc_period"}
}
for i=0,7 do
  for j,spec in ipairs(oscillator_specs) do
    local slider=13+i*6+j
    oscillator_sliders[#oscillator_sliders+1]=string.format("slider%d:%sOsc %d %s",slider,spec[2],i+1,spec[1])
    oscillator_params[#oscillator_params+1]=string.format("%s[%d]=slider%d;",spec[3],i,slider)
  end
end
JSFX_CONTENT=JSFX_CONTENT:gsub("__OSCILLATOR_SLIDERS__",table.concat(oscillator_sliders,"\n"))
  :gsub("__OSCILLATOR_PARAMS__",table.concat(oscillator_params,"\n"))

local WIN_W, WIN_H = 720, 966
local freq, sig_type, vol_db = 1000, 0, -36
local sweep_lo, sweep_hi, period = 0.1, 20000, 5
local project, track, fx_guid, running = nil, nil, nil, false
local prev_mouse = 0
local knob_drag, drag_y, drag_position = false, 0, 0
local frequency_scale = "linear"
local frequency_range = "full"
local midi_learning, midi_binding, midi_picked = false, nil, false
local midi_prev, midi_last_seq = nil, 0
local MIN_FREQ, MAX_FREQ = 0.1, 20000
local LOG_FREQ_RANGE = math.log(MAX_FREQ/MIN_FREQ)
local level_ceiling = -12
local favorites = {0.1,10,20,40,80,100}
local prev_right_mouse = 0
local saved_settings = nil
local pending_settings,pending_since = nil,0
local editing,edit_text,edit_selected = nil,"",false
local status_text = ""
local space_latched = false
local page,engine_mode,sweep_held = "generate",0,false
local tab_hover,tab_hover_x,tab_hover_y,tab_hover_since = nil,0,0,0
local hold_pending,hold_serial = false,0
local oscillators={}
for i=1,8 do
  oscillators[i]={enabled=i==1,freq=100+(i-1)*0.5,level=0,phase=0,fm=0,am=0,seconds=30,range="full"}
end
local osc_drag=nil
local bank,selected_slot = "Tests",1
local preset_banks={Tests={},Compositions={}}
local extension_saved = nil
local track_settings_saved = nil
local owner_id = reaper.genGuid()
local owner_key = nil
local OWNER_SECTION = "Mazon_SoundPlethora_TrackOwners"
local TRACK_SETTINGS_KEY = "P_EXT:Mazon_SoundPlethora_Sound_v1"

local native_gfx = gfx
local scale, offset_x, offset_y = 1, 0, 0
local scaled_gfx = {}
function scaled_gfx.rect(x,y,w,h,fill)
  native_gfx.rect(offset_x+x*scale, offset_y+y*scale, w*scale, h*scale, fill)
end
function scaled_gfx.circle(x,y,r,fill,aa)
  native_gfx.circle(offset_x+x*scale, offset_y+y*scale, r*scale, fill, aa)
end
function scaled_gfx.line(x1,y1,x2,y2,aa)
  native_gfx.line(offset_x+x1*scale,offset_y+y1*scale,offset_x+x2*scale,offset_y+y2*scale,aa)
end
function scaled_gfx.setfont(index,face,size,flags)
  local n = math.max(1,math.floor(size*scale+0.5))
  if flags then native_gfx.setfont(index,face,n,flags) else native_gfx.setfont(index,face,n) end
end
function scaled_gfx.measurestr(text)
  local w,h = native_gfx.measurestr(text)
  return w/scale,h/scale
end
local gfx = setmetatable({}, {
  __index = function(_,key)
    if key == "mouse_x" or key == "x" then return (native_gfx[key]-offset_x)/scale end
    if key == "mouse_y" or key == "y" then return (native_gfx[key]-offset_y)/scale end
    return scaled_gfx[key] or native_gfx[key]
  end,
  __newindex = function(_,key,value)
    if key == "x" then value=offset_x+value*scale end
    if key == "y" then value=offset_y+value*scale end
    native_gfx[key]=value
  end
})

local function message(text)
  status_text=text:gsub("\n+"," ")
end

local function split_fields(text,separator)
  local fields={}
  for value in (text..separator):gmatch("(.-)"..separator) do fields[#fields+1]=value end
  return fields
end

local function valid_number(value,low,high)
  local n=tonumber(value)
  if n and n==n and n>=low and n<=high then return n end
end

local function composition_text()
  local fields={engine_mode}
  for _,o in ipairs(oscillators) do
    for _,v in ipairs({o.enabled and 1 or 0,o.freq,o.level,o.phase,o.fm,o.am,o.seconds}) do
      fields[#fields+1]=v
    end
  end
  for _,o in ipairs(oscillators) do fields[#fields+1]=o.range end
  return table.concat(fields,"|")
end

local function decode_composition(text)
  local fields=split_fields(text,"|")
  local mode=valid_number(fields[1],0,1)
  if (#fields~=57 and #fields~=65) or not mode or mode%1~=0 then return nil end
  local result={}
  local limits={{0,1},{0.1,20000},{-60,0},{0,360},{0,1200},{0,100},{1,3600}}
  for i=1,8 do
    local values={}
    for j,limit in ipairs(limits) do
      values[j]=valid_number(fields[1+(i-1)*7+j],limit[1],limit[2])
      if not values[j] then return nil end
    end
    if values[1]%1~=0 then return nil end
    local range=#fields==57 and "full" or fields[57+i]
    if range~="low" and range~="full" then return nil end
    result[i]={enabled=values[1]==1,freq=values[2],level=values[3],phase=values[4],
      fm=values[5],am=values[6],seconds=values[7],range=range}
  end
  return {mode=mode,oscillators=result}
end

local function sound_text(preset)
  return table.concat({freq,preset and sweep_held and 0 or sig_type,vol_db,sweep_lo,sweep_hi,period,level_ceiling,
    frequency_scale,frequency_range},"|").."~"..composition_text()
end

local function decode_sound(text)
  local base,extra=text:match("^(.-)~(.*)$")
  if not base then return nil end
  local fields=split_fields(base,"|")
  local composition=decode_composition(extra)
  local limits={{0.1,20000},{0,7},{-60,0},{0.1,20000},{0.1,20000},{1,120},{-60,0}}
  if #fields~=9 or not composition then return nil end
  for i,limit in ipairs(limits) do
    fields[i]=valid_number(fields[i],limit[1],limit[2])
    if not fields[i] then return nil end
  end
  if fields[2]%1~=0 or fields[4]>=fields[5] or
      (fields[8]~="linear" and fields[8]~="log") or
      (fields[9]~="low" and fields[9]~="full") then return nil end
  return {fields=fields,composition=composition}
end

local function save_preset(slot)
  if hold_pending then message("Wait for HOLD acknowledgement before saving the held tone."); return end
  local previous=preset_banks[bank][slot]
  local name=previous and previous.name or string.format("%s %02d",bank,slot)
  local sound=sound_text(true)
  preset_banks[bank][slot]={name=name,sound=sound}
  local encoded=name:gsub(".",function(c) return string.format("%02x",c:byte()) end)
  reaper.SetExtState("Mazon_SoundPlethora",bank.."_"..slot,encoded.."~"..sound,true)
  status_text=string.format("Saved %s slot %02d. Recall stops before applying.",bank,slot)
end

local function restore_extra()
  local text=reaper.GetExtState("Mazon_SoundPlethora","composition_v1")
  local valid_extra=text==""
  if text~="" then
    local decoded=decode_composition(text)
    if decoded then
      engine_mode,oscillators=decoded.mode,decoded.oscillators
      valid_extra=true
    else message("Saved composition settings are invalid; default oscillators will be used.") end
  end
  extension_saved=valid_extra and composition_text() or nil
  for _,name in ipairs({"Tests","Compositions"}) do
    for slot=1,16 do
      local stored=reaper.GetExtState("Mazon_SoundPlethora",name.."_"..slot)
      if stored~="" then
        local encoded,sound=stored:match("^(.-)~(.*)$")
        local decoded_name
        if encoded and #encoded>0 and #encoded<=48 and #encoded%2==0 and not encoded:find("[^0-9a-f]") then
          decoded_name=encoded:gsub("..",function(pair) return string.char(tonumber(pair,16)) end)
        end
        if decoded_name and not decoded_name:find("[^ -~]") and decode_sound(sound) then
          preset_banks[name][slot]={name=decoded_name,sound=sound}
        else message(string.format("Invalid preset in %s slot %02d was not loaded.",name,slot)) end
      end
    end
  end
end

local function settings_text()
  local fields={freq,sig_type,vol_db,sweep_lo,sweep_hi,period,level_ceiling,
    frequency_scale,frequency_range}
  for _,value in ipairs(favorites) do fields[#fields+1]=value end
  for _,key in ipairs({"device","channel","cc"}) do
    fields[#fields+1]=midi_binding and midi_binding[key] or -1
  end
  return table.concat(fields,"|")
end

local function save_settings()
  local value=settings_text()
  if value~=saved_settings then
    reaper.SetExtState("Mazon_SoundPlethora","settings_v1",value,true)
    saved_settings=value
  end
  local extra=composition_text()
  if extra~=extension_saved then
    reaper.SetExtState("Mazon_SoundPlethora","composition_v1",extra,true)
    extension_saved=extra
  end
end

local function restore_settings()
  local stored=reaper.GetExtState("Mazon_SoundPlethora","settings_v1")
  if stored=="" then return end
  local fields={}
  for value in (stored.."|"):gmatch("(.-)|") do fields[#fields+1]=value end
  local limits={{0.1,20000},{0,7},{-60,0},{0.1,20000},{0.1,20000},{1,120},{-60,0}}
  for i=10,15 do limits[i]={0.1,20000} end
  limits[16],limits[17],limits[18]={-1,65535},{-1,15},{-1,127}
  local valid=#fields==18 and (fields[8]=="linear" or fields[8]=="log")
    and (fields[9]=="low" or fields[9]=="full")
  for i,limit in pairs(limits) do
    local n=tonumber(fields[i])
    if not n or n~=n or n<limit[1] or n>limit[2] then valid=false
    else fields[i]=n end
  end
  if valid then
    valid=fields[4]<fields[5] and fields[2]%1==0
    for i=16,18 do if fields[i]%1~=0 then valid=false end end
    valid=valid and ((fields[16]==-1 and fields[17]==-1 and fields[18]==-1)
      or (fields[16]>=0 and fields[17]>=0 and fields[18]>=0))
  end
  if not valid then
    message("Saved SoundPlethora settings are invalid. Defaults will be used and saved instead.")
    return
  end
  freq,sig_type,vol_db,sweep_lo,sweep_hi,period,level_ceiling=table.unpack(fields,1,7)
  vol_db=math.min(vol_db,level_ceiling)
  frequency_scale,frequency_range=fields[8],fields[9]
  for i=1,6 do favorites[i]=fields[i+9] end
  if fields[16]>=0 then midi_binding={device=fields[16],channel=fields[17],cc=fields[18]} end
  midi_last_seq=reaper.MIDI_GetRecentInputEvent(0)
  saved_settings=settings_text()
end

local function find_fx()
  if not track or not reaper.ValidatePtr2(project,track,"MediaTrack*") then return nil end
  for i=0,reaper.TrackFX_GetCount(track)-1 do
    if reaper.TrackFX_GetFXGUID(track,i) == fx_guid then return i end
  end
end

local function owns_track()
  if not owner_key then return false end
  local owner=reaper.GetExtState(OWNER_SECTION,owner_key):match("^(.-)|")
  return owner==owner_id
end

local function release_track()
  if owns_track() then reaper.DeleteExtState(OWNER_SECTION,owner_key,false) end
  owner_key=nil
end

local function save_track_settings()
  if not find_fx() or not owns_track() then return true end
  local value=sound_text()
  if value~=track_settings_saved then
    local ok=reaper.GetSetMediaTrackInfo_String(track,TRACK_SETTINGS_KEY,value,true)
    if not ok then
      message("Could not save this track's sound settings in the project.")
      return false
    end
    track_settings_saved=value
    reaper.MarkProjectDirty(project)
  end
  return true
end

local function set_param(index,value)
  local fx = find_fx()
  if not fx then
    running = false
    message("The attached track or generator no longer exists. Select a track and attach again.")
    return false
  end
  if not owns_track() then
    running=false
    message("Another SoundPlethora window controls this track. Select a different track.")
    return false
  end
  if not reaper.TrackFX_SetParamNormalized(track,fx,index,value) then
    local stopped = reaper.TrackFX_SetParamNormalized(track,fx,6,0)
    if stopped then running = false end
    message(stopped and "Could not update the generator; it was stopped."
      or "Could not update or stop the generator. Mute the track and check its FX immediately.")
    return false
  end
  return true
end

local function stop_generator()
  if not track or not fx_guid then return true end
  if not set_param(6,0) then return false end
  running = false
  sweep_held,hold_pending=false,false
  if not set_param(11,0) then return false end
  return true
end

local function apply_params()
  local range = 20000-0.1
  vol_db=math.min(vol_db,level_ceiling)
  local params = {
    {7,(level_ceiling+60)/60},
    {2,(vol_db+60)/60},
    {0,(freq-0.1)/range},
    {1,sig_type/7},
    {3,(sweep_lo-0.1)/range},
    {4,(sweep_hi-0.1)/range},
    {5,(period-1)/119}
  }
  params[#params+1]={10,engine_mode}
  params[#params+1]={11,sweep_held and 1 or 0}
  if sweep_held and not hold_pending then params[#params+1]={12,(freq-MIN_FREQ)/range} end
  for i,o in ipairs(oscillators) do
    local first=13+(i-1)*6
    local values={(o.freq-MIN_FREQ)/range,o.enabled and (o.level+61)/61 or 0,
      o.phase/360,o.fm/1200,o.am/100,(o.seconds-1)/3599}
    for j,value in ipairs(values) do params[#params+1]={first+j-1,value} end
  end
  for _,p in ipairs(params) do
    if not set_param(p[1],p[2]) then return false end
  end
  return true
end

local function frequency_bounds()
  if sweep_held then return sweep_lo,sweep_hi end
  if frequency_range=="low" then return MIN_FREQ,200 end
  return MIN_FREQ,MAX_FREQ
end

local function frequency_in_range()
  local low,high=frequency_bounds()
  return freq>=low and freq<=high
end

local function frequency_position(value)
  value=value or freq
  local low,high=frequency_bounds()
  if frequency_scale=="linear" then return (value-low)/(high-low) end
  return math.log(value/low)/math.log(high/low)
end

local function frequency_at_position(position)
  position=math.max(0,math.min(1,position))
  local low,high=frequency_bounds()
  if frequency_scale=="linear" then return low+position*(high-low) end
  return low*math.exp(position*math.log(high/low))
end

local function set_frequency(value, from_midi)
  if hold_pending then message("Waiting for the audio engine to acknowledge HOLD."); return false end
  if running and engine_mode==0 and sig_type==2 and not sweep_held then
    message("Use HOLD before adjusting the frequency of a running sweep.")
    return false
  end
  if sweep_held and (value<sweep_lo or value>sweep_hi) then
    message("Held frequency must stay inside the sweep limits.")
    return false
  end
  value=math.floor(math.max(MIN_FREQ,math.min(MAX_FREQ,value))*10+0.5)/10
  if value == freq then return true end
  freq=value
  if not from_midi and midi_binding then
    midi_picked=false
    midi_prev=nil
  end
  if find_fx() then
    local index=sweep_held and 12 or 0
    return set_param(index,(freq-MIN_FREQ)/(MAX_FREQ-MIN_FREQ))
  end
  return true
end

local function poll_midi()
  if not midi_learning and not midi_binding then return end
  local latest = reaper.MIDI_GetRecentInputEvent(0)
  if editing or (not midi_learning and (engine_mode==1 or (running and sig_type==2 and not sweep_held))) then
    midi_last_seq=latest; return
  end
  if latest == 0 or latest == midi_last_seq then return end
  local event
  for i=0,255 do
    local seq,raw,_,device = reaper.MIDI_GetRecentInputEvent(i)
    if seq == 0 or seq == midi_last_seq then break end
    if raw and #raw >= 3 then
      local status,cc,value=raw:byte(1,3)
      local channel=status & 0x0f
      device=device & 0xffff
      if (status & 0xf0) == 0xb0 and
          (midi_learning or (midi_binding.device == device and
           midi_binding.channel == channel and midi_binding.cc == cc)) then
        event={device=device,channel=channel,cc=cc,value=value}
        break
      end
    end
  end
  midi_last_seq=latest
  if not event then return end
  if midi_learning then
    midi_binding={device=event.device,channel=event.channel,cc=event.cc}
    midi_learning=false
    midi_picked=false
    midi_prev=nil
  end
  if engine_mode==1 or (running and sig_type==2 and not sweep_held) then return end
  if not frequency_in_range() then
    midi_picked,midi_prev=false,nil
    return
  end
  local target=frequency_position()*127
  if not midi_picked and
      (math.abs(event.value-target) <= 1 or
       (midi_prev and (midi_prev-target)*(event.value-target) <= 0)) then
    midi_picked=true
  end
  midi_prev=event.value
  if midi_picked then set_frequency(frequency_at_position(event.value/127),true) end
end

local function write_jsfx()
  local dir = reaper.GetResourcePath().."/Effects/pyTREMOR"
  reaper.RecursiveCreateDirectory(dir,0)
  local path = dir.."/Mazon_SoundPlethora.jsfx"
  local f,err = io.open(path,"w")
  if not f then message("Cannot write generator FX:\n"..path.."\n\n"..tostring(err)); return nil end
  local ok,write_err = f:write(JSFX_CONTENT)
  local closed,close_err = f:close()
  if not ok or not closed then
    message("Could not save generator FX:\n"..path.."\n\n"..tostring(write_err or close_err))
    return nil
  end
  return path
end

local function attach_selected_track()
  if reaper.CountSelectedTracks(0) ~= 1 then
    message("Select exactly one track in REAPER, then click USE SELECTED TRACK.")
    return
  end
  local selected = reaper.GetSelectedTrack(0,0)
  local selected_project = reaper.EnumProjects(-1,"")
  if project == selected_project and track == selected and find_fx() then return end
  local selected_key=tostring(selected_project)..":"..reaper.GetTrackGUID(selected)
  local owner,stamp=reaper.GetExtState(OWNER_SECTION,selected_key):match("^(.-)|(.+)$")
  if owner and owner~=owner_id and tonumber(stamp) and reaper.time_precise()-tonumber(stamp)<10 then
    message("This track is already controlled by another SoundPlethora window.")
    return
  end
  local read_ok,stored=reaper.GetSetMediaTrackInfo_String(selected,TRACK_SETTINGS_KEY,"",false)
  stored=read_ok and stored or ""
  local decoded=stored~="" and decode_sound(stored) or nil
  if stored~="" and not decoded then
    message("The selected track's saved sound settings are invalid; they were not overwritten.")
    return
  end
  if not save_track_settings() then return end
  if track and fx_guid and not stop_generator() then return end
  release_track()
  project,track,fx_guid = nil,nil,nil
  local path = write_jsfx()
  if not path then return end
  local fx = nil
  for i=0,reaper.TrackFX_GetCount(selected)-1 do
    local ok,name = reaper.TrackFX_GetFXName(selected,i,"")
    if ok and name:find(JSFX_DESC,1,true) then fx=i; break end
  end
  if not fx then
    fx = reaper.TrackFX_AddByName(selected,JSFX_NAME,false,-1)
    if fx < 0 then fx = reaper.TrackFX_AddByName(selected,path,false,-1) end
    if fx < 0 then fx = reaper.TrackFX_AddByName(selected,path:gsub("%.jsfx$",""),false,-1) end
    if fx < 0 then
      message("Could not load the generator FX. Restart REAPER and try again.")
      return
    end
  end
  local named,version_name=reaper.TrackFX_GetParamName(selected,fx,61,"")
  if reaper.TrackFX_GetNumParams(selected,fx)<62 or not named
      or not version_name:find("Hold acknowledgement",1,true) then
    if not reaper.TrackFX_SetParamNormalized(selected,fx,6,0) then
      message("Could not stop the old generator. Mute the track immediately.")
      return
    end
    message("Generator updated on disk. Reload the stopped JSFX (or restart REAPER), then attach again.")
    return
  end
  project,track = selected_project,selected
  fx_guid = reaper.TrackFX_GetFXGUID(track,fx)
  if not fx_guid or fx_guid == "" then
    project,track,fx_guid = nil,nil,nil
    message("Could not identify the generator FX on the selected track.")
    return
  end
  owner_key=selected_key
  reaper.SetExtState(OWNER_SECTION,owner_key,owner_id.."|"..reaper.time_precise(),false)
  track_settings_saved=decoded and stored or nil
  if decoded then
    local fields=decoded.fields
    freq,sig_type,vol_db,sweep_lo,sweep_hi,period,level_ceiling=table.unpack(fields,1,7)
    vol_db=math.min(vol_db,level_ceiling)
    frequency_scale,frequency_range=fields[8],fields[9]
    engine_mode,oscillators=decoded.composition.mode,decoded.composition.oscillators
    page=engine_mode==1 and "compose" or "generate"
  end
  editing=nil; knob_drag=false; osc_drag=nil
  midi_picked,midi_prev=false,nil
  if not stop_generator() or not apply_params() then return end
  save_track_settings()
end

local function start_generator()
  local fx = find_fx()
  if not fx then
    message("Select one track and click USE SELECTED TRACK first.")
    return
  end
  if not reaper.TrackFX_GetEnabled(track,fx) or reaper.GetMediaTrackInfo_Value(track,"I_FXEN") == 0 then
    message("The generator or track FX chain is bypassed. Enable it before starting.")
    return
  end
  if apply_params() and set_param(6,1) then running = true end
end

local function toggle_hold()
  if not running or engine_mode~=0 or sig_type~=2 then
    message("Start a single-engine sweep before using HOLD.")
    return
  end
  if hold_pending then message("Waiting for audio processing; STOP remains available."); return end
  if sweep_held then
    if set_param(11,0) then sweep_held=false; status_text="Sweep resumed from the held frequency." end
  else
    local fx=find_fx()
    if not fx then message("The attached generator no longer exists."); return end
    hold_serial=reaper.TrackFX_GetParam(track,fx,61)
    hold_pending=true
    if set_param(11,1) then
      sweep_held=true
      status_text="Waiting for the audio engine to hold the sweep."
    else hold_pending=false end
  end
end

local function sync_hold()
  local fx=find_fx()
  if not fx then hold_pending=false; return end
  if running and engine_mode==0 and sig_type==2 and not sweep_held then
    local live=reaper.TrackFX_GetParam(track,fx,8)
    if live>=MIN_FREQ and live<=MAX_FREQ then freq=math.floor(live*10+0.5)/10 end
  end
  if not hold_pending then return end
  if reaper.TrackFX_GetParam(track,fx,61)~=hold_serial then
    freq=math.floor(reaper.TrackFX_GetParam(track,fx,12)*10+0.5)/10
    hold_pending=false
    midi_picked,midi_prev=false,nil
    status_text="Tone held. Fine-tune, then RESUME to continue from this frequency."
  end
end

local function recall_preset(slot)
  local preset=preset_banks[bank][slot]
  if not preset then message("This preset slot is empty. SAVE stores the current sound."); return end
  local decoded=decode_sound(preset.sound)
  if not decoded then message("This preset is invalid and cannot be recalled."); return end
  if not stop_generator() then return end
  local fields=decoded.fields
  local ceiling=math.min(level_ceiling,fields[7])
  freq,sig_type,vol_db,sweep_lo,sweep_hi,period=table.unpack(fields,1,6)
  level_ceiling=ceiling; vol_db=math.min(vol_db,ceiling)
  frequency_scale,frequency_range=fields[8],fields[9]
  engine_mode,oscillators=decoded.composition.mode,decoded.composition.oscillators
  sweep_held,hold_pending=false,false
  editing=nil; midi_picked,midi_prev=false,nil
  if find_fx() and not apply_params() then return end
  page=engine_mode==1 and "compose" or "generate"
  status_text="Preset recalled; generator stopped. Press START when ready."
end

local function begin_edit(kind,value)
  knob_drag=false
  editing,edit_text,edit_selected=kind,tostring(value),true
  status_text="Type a value; Enter applies, Esc cancels and stops."
end

local function edit_label(kind,label)
  return editing==kind and (edit_text.."|") or label
end

local function commit_edit()
  if not editing then return true end
  if editing=="preset_name" then
    local preset=preset_banks[bank][selected_slot]
    if not preset or edit_text:match("^%s*$") or #edit_text>24 then
      message("Save a preset first, then enter a name of 1-24 characters.")
      return false
    end
    preset.name=edit_text
    local encoded=edit_text:gsub(".",function(c) return string.format("%02x",c:byte()) end)
    reaper.SetExtState("Mazon_SoundPlethora",bank.."_"..selected_slot,encoded.."~"..preset.sound,true)
    editing=nil; status_text="Preset renamed."
    return true
  end
  local limits={
    frequency={sweep_held and sweep_lo or MIN_FREQ,sweep_held and sweep_hi or MAX_FREQ},
    period={1,120},volume={-60,level_ceiling},
    low={MIN_FREQ,MAX_FREQ},high={MIN_FREQ,MAX_FREQ},ceiling={-60,0}
  }
  local favorite_index=type(editing)=="number" and editing or nil
  local osc_index,osc_key
  if type(editing)=="string" then osc_index,osc_key=editing:match("^osc(%d)_(%a+)$") end
  osc_index=tonumber(osc_index)
  local osc_limits={freq={MIN_FREQ,MAX_FREQ},level={-60,0},phase={0,360},
    fm={0,1200},am={0,100},seconds={1,3600}}
  local limit=osc_index and osc_limits[osc_key] or (favorite_index and {MIN_FREQ,MAX_FREQ} or limits[editing])
  local value=tonumber(edit_text)
  if not value or value~=value or value<limit[1] or value>limit[2] then
    status_text=string.format("Enter a value from %.1f to %.1f. Esc cancels and stops.",limit[1],limit[2])
    return false
  end
  value=math.floor(value*10+0.5)/10
  if (editing=="low" and value>=sweep_hi) or (editing=="high" and value<=sweep_lo) then
    status_text="Sweep low must be less than sweep high. Esc cancels and stops."
    return false
  end
  if osc_index then
    oscillators[osc_index][osc_key]=value
    if find_fx() and not apply_params() then return false end
  elseif favorite_index then
    favorites[favorite_index]=value
  elseif editing=="frequency" then
    if not set_frequency(value,false) then return false end
  else
    if editing=="period" then period=value
    elseif editing=="volume" then vol_db=value
    elseif editing=="low" then sweep_lo=value; if sweep_held then freq=math.max(freq,value) end
    elseif editing=="high" then sweep_hi=value; if sweep_held then freq=math.min(freq,value) end
    elseif editing=="ceiling" then level_ceiling=value; vol_db=math.min(vol_db,value) end
    if find_fx() and not apply_params() then return false end
  end
  editing=nil
  status_text=""
  return true
end

local function edit_frequency()
  begin_edit("frequency",freq)
end

local function request_start()
  if page=="presets" then
    message("Recall a preset or select an engine page before starting.")
    return
  end
  if commit_edit() and not running then start_generator() end
end

local function switch_page(target)
  if target==page then return end
  local was_held=sweep_held and not hold_pending
  if not stop_generator() then return end
  if target=="compose" then engine_mode=1
  elseif target=="generate" or target=="resonance" then
    engine_mode=0
    if target=="resonance" then sig_type=2 end
  elseif target=="presets" and was_held then
    engine_mode,sig_type=0,0
  end
  page=target
  editing=nil; knob_drag=false; osc_drag=nil
  midi_picked,midi_prev=false,nil
  status_text="Generator stopped. Select START when ready."
end

local function start_sweep()
  if not commit_edit() or not stop_generator() then return end
  engine_mode,sig_type,sweep_held,hold_pending=0,2,false,false
  start_generator()
end

local function color(r,g,b,a) gfx.r,gfx.g,gfx.b,gfx.a=r,g,b,a or 1 end
local function text(x,y,s) gfx.x=x; gfx.y=y; gfx.drawstr(s) end
local function centered(x,y,w,h,s)
  local tw,th=gfx.measurestr(s)
  text(x+(w-tw)/2,y+(h-th)/2,s)
end
local function rounded(x,y,w,h,r)
  local left=math.floor(offset_x+x*scale+0.5)
  local top=math.floor(offset_y+y*scale+0.5)
  local width=math.max(1,math.floor(w*scale+0.5))
  local height=math.max(1,math.floor(h*scale+0.5))
  local radius=math.min(r*scale,width/2,height/2)
  -- Pixel-aligned scanlines avoid seams between overlapping corner circles.
  for row=0,height-1 do
    local distance=math.max(0,radius-math.min(row+0.5,height-row-0.5))
    local inset=math.ceil(radius-math.sqrt(math.max(0,radius*radius-distance*distance)))
    native_gfx.rect(left+inset,top+row,math.max(0,width-2*inset),1,true)
  end
end
local function button(x,y,w,h,label,active,click,kind)
  local hover=gfx.mouse_x>=x and gfx.mouse_x<x+w and gfx.mouse_y>=y and gfx.mouse_y<y+h
  color(0.015,0.03,0.045); rounded(x,y+2,w,h,8)
  if active then color(0.25,0.76,0.66)
  elseif kind=="stop" then color(0.43,0.23,0.29)
  elseif hover then color(0.29,0.43,0.48)
  else color(0.20,0.30,0.35) end
  rounded(x,y,w,h,8)
  if active then color(0.08,hover and 0.43 or 0.35,hover and 0.37 or 0.31)
  elseif kind=="stop" then
    if hover then color(0.39,0.17,0.23) else color(0.25,0.11,0.16) end
  elseif hover then color(0.16,0.25,0.30)
  else color(0.09,0.15,0.20) end
  rounded(x+1,y+1,w-2,h-2,7)
  color(active and 0.61 or 0.88,active and 1.0 or 0.94,active and 0.89 or 0.96)
  centered(x,y,w,h,label)
  return hover and click
end

local types={{0,"Sine"},{5,"Square"},{6,"Burst"},{4,"Impulse"},
             {1,"Pink"},{3,"White"},{7,"Oct-Band"},{2,"Sweep"}}

local function draw_preview()
  local x,y,w,h=24,16,672,86
  color(0.035,0.075,0.10); rounded(x,y,w,h,10)
  color(0.09,0.16,0.19)
  for i=1,7 do gfx.line(x+i*w/8,y+12,x+i*w/8,y+h-12) end
  for i=1,3 do gfx.line(x+10,y+i*h/4,x+w-10,y+i*h/4) end

  local now=reaper.time_precise()
  local left,width,mid,amp=x+14,w-28,y+h/2,h*0.29
  local cycles=1+7*math.log(freq/MIN_FREQ)/LOG_FREQ_RANGE
  local scroll=now*2.5
  local sweep_ratio=math.log(sweep_hi/sweep_lo)
  local py
  color(0.24,0.91,0.76)
  for px=0,width,2 do
    local t=px/width
    local sample
    if engine_mode==1 then
      local weight=0
      sample=0
      for _,o in ipairs(oscillators) do
        if o.enabled then
          local gain=10^(o.level/20)
          local lfo=math.sin(now*2*math.pi/o.seconds)
          local cycles_o=1+7*math.log(o.freq/MIN_FREQ)/LOG_FREQ_RANGE
          local mod_freq=2^(lfo*o.fm/1200)
          local mod_amp=1-o.am*0.005+o.am*0.005*lfo
          sample=sample+math.sin(t*cycles_o*mod_freq*2*math.pi+scroll+o.phase*math.pi/180)*gain*mod_amp
          weight=weight+gain
        end
      end
      sample=sample/math.max(1,weight)
    elseif sig_type==0 or (sig_type==2 and sweep_held) then
      sample=math.sin(t*cycles*2*math.pi+scroll)
    elseif sig_type==5 then
      sample=math.sin(t*cycles*2*math.pi+scroll)>=0 and 1 or -1
    elseif sig_type==6 then
      local gate=(t*2.5+now/period)%1 < 0.3
      sample=gate and math.sin(t*cycles*2*math.pi+scroll) or 0
    elseif sig_type==4 then
      local position=(t*3+now/period)%1
      sample=position<0.015 and 1 or 0
    elseif sig_type==2 then
      local phase=20*(math.exp(sweep_ratio*t)-1)/(math.exp(sweep_ratio)-1)
      sample=math.sin(phase*2*math.pi+scroll)
    else
      local offset=math.floor(now*(sig_type==3 and 120 or 70))
      local n=math.sin((px+offset)*127.1+311.7)*43758.5453
      sample=((n-math.floor(n))*2-1)*(sig_type==7 and 0.65 or 0.9)
    end
    local ny=mid-sample*amp
    if py then gfx.line(left+px-2,py,left+px,ny,1) end
    py=ny
  end
  local fx=find_fx()
  local live_sweep=fx and running and sig_type==2 and engine_mode==0
    and reaper.TrackFX_GetEnabled(track,fx)
    and reaper.GetMediaTrackInfo_Value(track,"I_FXEN")~=0
  local sweep_position=live_sweep and reaper.TrackFX_GetParam(track,fx,9) or 0
  local sweep_frequency=live_sweep and reaper.TrackFX_GetParam(track,fx,8) or 0
  if sig_type==2 and live_sweep then
    local marker=left+math.max(0,math.min(1,sweep_position))*width
    color(0.50,0.96,0.85,0.65); gfx.line(marker,y+12,marker,y+h-12,1)
  end
  gfx.setfont(1,"Arial",11,string.byte("b"))
  color(0.50,0.73,0.72); text(x+12,y+7,"SIGNAL PREVIEW")
  local label
  for _,t in ipairs(types) do if t[1]==sig_type then label=t[2]:upper(); break end end
  if engine_mode==1 then label="8-OSC MONO" elseif sweep_held then label="HELD TONE" end
  local tw=gfx.measurestr(label)
  color(0.60,0.88,0.82); text(x+w-tw-12,y+7,label)
  if sig_type==2 and engine_mode==0 then
    gfx.setfont(1,"Arial",10)
    color(0.57,0.75,0.73)
    text(x+12,y+h-17,string.format("%.1f Hz",sweep_lo))
    local high=string.format("%.1f Hz",sweep_hi)
    tw=gfx.measurestr(high); text(x+w-tw-12,y+h-17,high)
    centered(x,y+h-18,w,16,live_sweep and
      string.format("LIVE %.1f Hz / %.0f%%",sweep_frequency,sweep_position*100) or "SWEEP STOPPED")
  end
end

local function draw_frequency_knob(click,mouse)
  local cx,cy,r=360,246,70
  local dx,dy=gfx.mouse_x-cx,gfx.mouse_y-cy
  local center_hover=dx*dx+dy*dy<=(r-22)*(r-22)
  local wheel=gfx.mouse_wheel
  if wheel~=0 then
    gfx.mouse_wheel=0
    if dx*dx+dy*dy<=(r+10)*(r+10) and not editing then
      local low,high=frequency_bounds()
      local step=(gfx.mouse_cap & 8)~=0 and 0.1 or 1
      local value=frequency_in_range() and freq+wheel/120*step or high
      set_frequency(math.max(low,math.min(high,value)),false)
      knob_drag=false
    end
  end
  if click and dx*dx+dy*dy <= (r+10)*(r+10) then
    if center_hover then
      edit_frequency()
    else
      editing=nil
      knob_drag=true
      drag_y=gfx.mouse_y
      drag_position=math.max(0,math.min(1,frequency_position()))
    end
  end
  if mouse==0 then knob_drag=false end
  if knob_drag and gfx.mouse_y~=drag_y then
    local fine=(gfx.mouse_cap & 8)~=0
    if frequency_in_range() then
      drag_position=math.max(0,math.min(1,drag_position+(drag_y-gfx.mouse_y)/(fine and 60000 or 600)))
    end
    drag_y=gfx.mouse_y
    set_frequency(frequency_at_position(drag_position),false)
  end

  color(0.015,0.035,0.05); gfx.circle(cx,cy+5,r+12,true,1)
  color(0.12,0.20,0.25); gfx.circle(cx,cy,r+9,true,1)
  color(0.035,0.08,0.11); gfx.circle(cx,cy,r+3,true,1)
  local position=math.max(0,math.min(1,frequency_position()))
  for i=0,48 do
    local angle=(-0.75+1.5*i/48)*math.pi
    local inner=r+2
    local outer=r+(i%8==0 and 10 or 6)
    if frequency_in_range() and i/48 <= position then color(0.28,0.92,0.77)
    else color(0.23,0.34,0.37) end
    gfx.line(cx+math.sin(angle)*inner,cy-math.cos(angle)*inner,
      cx+math.sin(angle)*outer,cy-math.cos(angle)*outer,1)
  end
  color(0.15,0.23,0.27); gfx.circle(cx,cy,r-8,true,1)
  color(0.08,0.14,0.18); gfx.circle(cx,cy-2,r-12,true,1)
  if center_hover and not knob_drag then color(0.08,0.19,0.22) else color(0.055,0.11,0.15) end
  gfx.circle(cx,cy,r-22,true,1)
  local angle=(-0.75+1.5*position)*math.pi
  if frequency_in_range() then color(0.42,1.0,0.86) else color(1.0,0.69,0.32) end
  gfx.circle(cx+math.sin(angle)*(r-16),cy-math.cos(angle)*(r-16),4,true,1)
  gfx.setfont(1,"Arial",17,string.byte("b")); color(0.83,1.0,0.96)
  local label=edit_label("frequency",string.format("%.1f",freq))
  local font_size=17
  while gfx.measurestr(label)>94 and font_size>10 do
    font_size=font_size-1; gfx.setfont(1,"Arial",font_size,string.byte("b"))
  end
  centered(cx-47,cy-13,94,23,label)
  gfx.setfont(1,"Arial",10,string.byte("b")); color(0.48,0.75,0.72)
  centered(cx-35,cy+11,70,15,center_hover and not knob_drag and "EDIT Hz" or "Hz")
end

local function draw_composition(click,mouse)
  gfx.setfont(1,"Arial",14,string.byte("b"))
  if button(210,218,300,33,"USE 8-OSC MONO ENGINE",engine_mode==1,click) then
    if commit_edit() then
      if engine_mode~=1 and not stop_generator() then return end
      engine_mode=1; sweep_held,hold_pending=false,false
      if find_fx() then apply_params() end
    end
  end
  local columns={{"freq","Hz",80,91},{"level","dB rel.",232,75},{"phase","Phase",315,70},
    {"fm","FM cents",393,88},{"am","AM %",489,72},{"seconds","Mod sec",569,127}}
  gfx.setfont(1,"Arial",12,string.byte("b")); color(0.65,0.81,0.80)
  centered(24,260,48,20,"ON")
  centered(179,260,45,20,"RANGE")
  for _,c in ipairs(columns) do centered(c[3],260,c[4],20,c[2]) end
  if osc_drag then
    local o=oscillators[osc_drag.index]
    if mouse==1 then
      local delta=osc_drag.y-gfx.mouse_y
      if not osc_drag.moved and math.abs(gfx.mouse_y-osc_drag.start_y)>=3 then
        osc_drag.moved=true
        editing=nil
      end
      if osc_drag.moved and delta~=0 then
        local high=o.range=="low" and 200 or MAX_FREQ
        if o.freq>high then
          osc_drag.position=1
        else
          local fine=(gfx.mouse_cap & 8)~=0
          osc_drag.position=math.max(0,math.min(1,osc_drag.position+delta/(fine and 60000 or 600)))
        end
        local value=math.floor((MIN_FREQ+osc_drag.position*(high-MIN_FREQ))*10+0.5)/10
        if value~=o.freq then
          o.freq=value
          if find_fx() and not set_param(13+(osc_drag.index-1)*6,(value-MIN_FREQ)/(MAX_FREQ-MIN_FREQ)) then
            osc_drag=nil
          end
        end
      end
      if osc_drag then osc_drag.y=gfx.mouse_y end
    else
      if not osc_drag.moved then begin_edit("osc"..osc_drag.index.."_freq",o.freq) end
      osc_drag=nil
    end
  end
  for i,o in ipairs(oscillators) do
    local y=286+(i-1)*34
    gfx.setfont(1,"Arial",12)
    if button(24,y,48,29,tostring(i),o.enabled,click) then
      o.enabled=not o.enabled
      if find_fx() then apply_params() end
    end
    if button(179,y,45,29,o.range=="low" and "LOW" or "FULL",o.range=="low",click) then
      o.range=o.range=="low" and "full" or "low"
      status_text=o.range=="low" and "LOW: 0.1-200 Hz. Range change keeps the current frequency."
        or "FULL: 0.1-20000 Hz. Range change keeps the current frequency."
    end
    for _,c in ipairs(columns) do
      local kind="osc"..i.."_"..c[1]
      local pressed=button(c[3],y,c[4],29,edit_label(kind,string.format("%.1f",o[c[1]])),editing==kind,click)
      if pressed then
        if c[1]=="freq" then
          local high=o.range=="low" and 200 or MAX_FREQ
          osc_drag={index=i,start_y=gfx.mouse_y,y=gfx.mouse_y,moved=false,
            position=math.max(0,math.min(1,(o.freq-MIN_FREQ)/(high-MIN_FREQ)))}
        else
          begin_edit(kind,o[c[1]])
        end
      end
    end
  end
  color(0.65,0.81,0.80); gfx.setfont(1,"Arial",11)
  centered(0,550,WIN_W,14,"Hz: click to type or drag vertically; Shift = fine. LOW: 0.1-200 Hz.")
  centered(0,565,WIN_W,14,"FM/AM share a period. Relative levels are mixed within the master ceiling.")
end

local function draw_presets(click)
  gfx.setfont(1,"Arial",13,string.byte("b"))
  for i,name in ipairs({"Tests","Compositions"}) do
    if button(180+(i-1)*190,218,170,32,name:upper(),bank==name,click) then
      editing=nil; bank=name
    end
  end
  gfx.setfont(1,"Arial",12)
  for slot=1,16 do
    local x=24+((slot-1)%4)*170
    local y=264+math.floor((slot-1)/4)*46
    local preset=preset_banks[bank][slot]
    local name=preset and preset.name or "Empty"
    local label=string.format("%02d %s",slot,name)
    while gfx.measurestr(label)>146 and #label>6 do label=label:sub(1,-5).."..." end
    if button(x,y,162,38,label,selected_slot==slot,click) then editing=nil; selected_slot=slot end
  end
  local preset=preset_banks[bank][selected_slot]
  if button(105,462,510,32,edit_label("preset_name",preset and preset.name or "Save this slot before naming it"),
      editing=="preset_name",click) then
    if preset then begin_edit("preset_name",preset.name) else message("Save the current sound into this slot first.") end
  end
  if button(105,505,250,36,"SAVE CURRENT SOUND",false,click) and commit_edit() then save_preset(selected_slot) end
  if button(365,505,250,36,"RECALL (STOP FIRST)",false,click) then recall_preset(selected_slot) end
  color(0.65,0.81,0.80)
  centered(0,552,WIN_W,20,"Select a slot, SAVE or RECALL. Click its name to rename. Recall never raises the ceiling.")
end

local tab_info={
  {"generate","GENERATOR",{
    "Choose a waveform and set frequency, level, period",
    "and sweep range. Select a track, then press START.",
    "The signal replaces the track input on channels 1/2."}},
  {"resonance","RESONANCE",{
    "Set sweep limits and period, then START SWEEP.",
    "HOLD captures a tone; fine-tune it and RESUME",
    "from that frequency. This does not measure acoustics."}},
  {"compose","COMPOSE",{
    "Enable up to eight mono sine oscillators.",
    "Click Hz to type or drag; Shift gives fine control.",
    "Set relative level, phase and slow FM/AM per row."}},
  {"presets","PRESETS",{
    "Select Tests or Compositions and choose a slot.",
    "SAVE stores settings; click the name to rename.",
    "RECALL stops and opens the saved engine page."}}
}

local function draw_tab_help()
  if not tab_hover or reaper.time_precise()-tab_hover_since<0.7 then return end
  local tab=tab_info[tab_hover]
  local x=math.max(12,math.min(WIN_W-408,68+(tab_hover-1)*148))
  local y=171
  color(0.01,0.025,0.035); rounded(x+2,y+3,396,84,8)
  color(0.24,0.55,0.51); rounded(x,y,396,84,8)
  color(0.045,0.105,0.13); rounded(x+1,y+1,394,82,7)
  gfx.setfont(1,"Arial",12,string.byte("b")); color(0.54,0.96,0.84)
  text(x+12,y+7,tab[2])
  gfx.setfont(1,"Arial",12); color(0.85,0.93,0.92)
  for i,line in ipairs(tab[3]) do text(x+12,y+23+(i-1)*17,line) end
end

local function main()
  local char=gfx.getchar()
  if char==-1 then return end
  if owner_key then
    if owns_track() then
      reaper.SetExtState(OWNER_SECTION,owner_key,owner_id.."|"..reaper.time_precise(),false)
    else
      project,track,fx_guid,running=nil,nil,nil,false
      owner_key=nil
      message("Another SoundPlethora window took control of the track.")
    end
  end
  local space_down=gfx.getchar(32)==1
  if editing then
    if char==13 then commit_edit()
    elseif char==27 then editing=nil; status_text=""
    elseif char==8 or char==127 or char==6579564 then
      edit_text=edit_selected and "" or edit_text:sub(1,-2); edit_selected=false
    elseif char>=32 and char<=126 then
      local key=string.char(char)
      local name_edit=editing=="preset_name"
      if (name_edit or key:match("[0-9.eE+%-]")) and (edit_selected or #edit_text<(name_edit and 24 or 14)) then
        edit_text=edit_selected and key or edit_text..key; edit_selected=false
      end
    end
  end
  if char==27 then osc_drag=nil; knob_drag=false; stop_generator() end
  if space_down and not space_latched and editing~="preset_name" then
    if running then stop_generator() else request_start() end
  end
  space_latched=space_down
  scale=math.max(0.01,math.min(native_gfx.w/WIN_W,native_gfx.h/WIN_H))
  offset_x=(native_gfx.w-WIN_W*scale)/2
  offset_y=(native_gfx.h-WIN_H*scale)/2
  native_gfx.r,native_gfx.g,native_gfx.b,native_gfx.a=0.035,0.055,0.075,1
  native_gfx.rect(0,0,native_gfx.w,native_gfx.h,true)
  local mouse=gfx.mouse_cap & 1
  local click=mouse==1 and prev_mouse==0
  prev_mouse=mouse
  local right_mouse=gfx.mouse_cap & 2
  local right_click=right_mouse==2 and prev_right_mouse==0
  prev_right_mouse=right_mouse
  sync_hold()
  poll_midi()

  draw_preview()
  gfx.setfont(1,"Arial",25,string.byte("b")); color(0.81,0.98,0.94)
  centered(0,106,WIN_W,31,"SOUNDPLETHORA")
  gfx.setfont(1,"Arial",12,string.byte("b"))
  local hovered_tab
  for i,tab in ipairs(tab_info) do
    local x=68+(i-1)*148
    if gfx.mouse_x>=x and gfx.mouse_x<x+140 and gfx.mouse_y>=137 and gfx.mouse_y<164 then hovered_tab=i end
    if button(x,137,140,27,tab[2],page==tab[1],click) then switch_page(tab[1]) end
  end
  if hovered_tab~=tab_hover or
      math.abs(gfx.mouse_x-tab_hover_x)>2 or math.abs(gfx.mouse_y-tab_hover_y)>2 or mouse==1 then
    tab_hover=hovered_tab
    tab_hover_x,tab_hover_y=gfx.mouse_x,gfx.mouse_y
    tab_hover_since=reaper.time_precise()
  end

  local fx=find_fx()
  local name="No track attached"
  if fx then
    local _,track_name=reaper.GetTrackName(track)
    name="Track: "..track_name
  elseif track then
    release_track()
    project,track,fx_guid,running=nil,nil,nil,false
  end

  local single_page=page=="generate" or page=="resonance"
  if single_page then
  draw_frequency_knob(click,mouse)
  gfx.setfont(1,"Arial",13,string.byte("b"))
  if page=="generate" then
  for i,t in ipairs(types) do
    local x=i<=4 and 24 or 536
    local y=176+((i-1)%4)*34
    if button(x,y,160,30,t[2],sig_type==t[1],click) then
      if not sweep_held or stop_generator() then
        engine_mode=0; sig_type=t[1]; if fx then apply_params() end
      end
    end
  end
  else
    if button(24,176,160,34,"START SWEEP",false,click) then start_sweep() end
    if button(536,176,160,34,sweep_held and "RESUME" or "HOLD TONE",sweep_held,click) then toggle_hold() end
    color(0.65,0.81,0.80); gfx.setfont(1,"Arial",12)
    centered(24,224,160,30,"Sweep > Hold > Tune")
    centered(536,224,160,30,"Resume from held Hz")
  end

  gfx.setfont(1,"Arial",14,string.byte("b"))
  if button(24,312,160,34,running and "RUNNING" or "START",running,click) then request_start() end
  if button(536,312,160,34,"STOP",false,click,"stop") then stop_generator() end

  gfx.setfont(1,"Arial",13,string.byte("b"))
  if frequency_in_range() then color(0.57,0.78,0.77) else color(1.0,0.69,0.32) end
  centered(0,326,WIN_W,20,sweep_held and "HELD Hz / SWEEP LIMITS" or
    (frequency_in_range() and "FREQUENCY" or "DRAG TO RETURN TO LOW RANGE"))
  gfx.setfont(1,"Arial",14)
  local step
  if button(96,350,50,37,"-1",false,click) then step=-1 end
  if button(153,350,56,37,"-0.1",false,click) then step=-0.1 end
  if button(511,350,56,37,"+0.1",false,click) then step=0.1 end
  if button(574,350,50,37,"+1",false,click) then step=1 end
  if step then
    local value=freq+step
    if frequency_in_range() then
      local low,high=frequency_bounds()
      value=math.max(low,math.min(high,value))
    end
    set_frequency(value,false)
  end
  if button(216,350,288,37,edit_label("frequency",string.format("%.1f Hz",freq)),editing=="frequency",click) then
    edit_frequency()
  end
  gfx.setfont(1,"Arial",12,string.byte("b"))
  local new_scale,new_range
  if button(92,395,120,29,"LINEAR",frequency_scale=="linear",click) then new_scale="linear" end
  if button(220,395,120,29,"LOG",frequency_scale=="log",click) then new_scale="log" end
  if button(348,395,120,29,"LOW 0.1-200",frequency_range=="low",click) then new_range="low" end
  if button(476,395,152,29,"FULL 0.1-20000",frequency_range=="full",click) then new_range="full" end
  if (new_scale and new_scale~=frequency_scale) or (new_range and new_range~=frequency_range) then
    frequency_scale=new_scale or frequency_scale
    frequency_range=new_range or frequency_range
    knob_drag=false
    midi_picked,midi_prev=false,nil
  end

  gfx.setfont(1,"Arial",14,string.byte("b")); color(0.82,0.86,0.90)
  centered(30,436,320,20,"PERIOD")
  centered(370,436,320,20,"VOLUME")
  gfx.setfont(1,"Arial",14)
  if button(30,460,50,37,"-",false,click) then period=math.max(1,period-1); if fx then apply_params() end end
  if button(87,460,206,37,edit_label("period",string.format("%.1f s",period)),editing=="period",click) then
    begin_edit("period",period)
  end
  if button(300,460,50,37,"+",false,click) then period=math.min(120,period+1); if fx then apply_params() end end
  if button(370,460,50,37,"-",false,click) then vol_db=math.max(-60,vol_db-3); if fx then apply_params() end end
  if button(427,460,206,37,edit_label("volume",string.format("%.1f dBFS",vol_db)),editing=="volume",click) then
    begin_edit("volume",vol_db)
  end
  if button(640,460,50,37,"+",false,click) then vol_db=math.min(level_ceiling,vol_db+3); if fx then apply_params() end end

  gfx.setfont(1,"Arial",14,string.byte("b")); color(0.82,0.86,0.90)
  centered(0,507,WIN_W,20,"SWEEP RANGE")
  gfx.setfont(1,"Arial",14)
  if button(105,530,250,37,edit_label("low",string.format("LOW %.1f Hz",sweep_lo)),editing=="low",click) then
    begin_edit("low",sweep_lo)
  end
  if button(365,530,250,37,edit_label("high",string.format("HIGH %.1f Hz",sweep_hi)),editing=="high",click) then
    begin_edit("high",sweep_hi)
  end
  else
    gfx.setfont(1,"Arial",14,string.byte("b"))
    if page=="compose" and button(24,176,160,34,running and "RUNNING" or "START",running,click) then request_start() end
    if button(536,176,160,34,"STOP",false,click,"stop") then stop_generator() end
    if page=="compose" then draw_composition(click,mouse) else draw_presets(click) end
  end

  gfx.setfont(1,"Arial",14)
  if button(180,580,360,37,"USE SELECTED TRACK",false,click) then
    attach_selected_track()
    fx=find_fx()
    if fx then local _,n=reaper.GetTrackName(track); name="Track: "..n end
  end
  color(0.64,0.88,0.83); centered(0,622,WIN_W,22,name)

  gfx.setfont(1,"Arial",12,string.byte("b"))
  if button(225,652,170,30,midi_learning and "CANCEL LEARN" or "MIDI LEARN",midi_learning,click) then
    midi_learning=not midi_learning
    midi_last_seq=reaper.MIDI_GetRecentInputEvent(0)
  end
  if button(405,652,90,30,"CLEAR",false,click) then
    midi_binding,midi_learning,midi_picked,midi_prev=nil,false,false,nil
  end
  local midi_status
  if midi_learning then midi_status="Move an absolute MIDI CC knob"
  elseif engine_mode==1 then midi_status="MIDI frequency controls the single engine / held tone, not the oscillator rows."
  elseif midi_binding then
    midi_status=string.format("CC %d / Ch %d%s",midi_binding.cc,midi_binding.channel+1,
      not frequency_in_range() and " - drag knob into LOW to enable pickup" or
      (midi_picked and "" or " - move to pickup"))
  else midi_status="MIDI: not assigned" end
  gfx.setfont(1,"Arial",12); color(0.65,0.81,0.80)
  centered(0,686,WIN_W,20,midi_status)

  gfx.setfont(1,"Arial",13,string.byte("b")); color(0.65,0.81,0.80)
  centered(0,710,WIN_W,20,"FAVORITE FREQUENCIES")
  gfx.setfont(1,"Arial",12)
  for i,value in ipairs(favorites) do
    local x=95+(i-1)*90
    if right_click and gfx.mouse_x>=x and gfx.mouse_x<x+80 and
        gfx.mouse_y>=734 and gfx.mouse_y<766 then
      begin_edit(i,value)
    end
    if button(x,734,80,32,edit_label(i,string.format("%.1f Hz",value)),
        editing==i or freq==value,click) and editing~=i then
      editing=nil; set_frequency(value,false)
    end
  end
  gfx.setfont(1,"Arial",13)
  if button(180,780,360,34,edit_label("ceiling",string.format("LEVEL CEILING: %.1f dBFS",level_ceiling)),
      editing=="ceiling",click) then begin_edit("ceiling",level_ceiling) end

  gfx.setfont(1,"Arial",11,string.byte("b"))
  color(0.65,0.81,0.80); text(95,825,"TRACK PEAK")
  for channel=0,1 do
    local peak=fx and reaper.Track_GetPeakInfo(track,channel) or 0
    local db=peak>0 and 20*math.log(peak)/math.log(10) or -math.huge
    local y=823+channel*16
    color(0.09,0.16,0.20); rounded(195,y,320,10,3)
    if db>=0 then color(0.96,0.32,0.35)
    elseif db>-12 then color(0.92,0.70,0.29) else color(0.22,0.79,0.65) end
    local width=320*math.max(0,math.min(1,(db+60)/60))
    if width>0 then gfx.rect(195,y,width,10,true) end
    color(0.72,0.88,0.86)
    text(525,y-2,(channel==0 and "L " or "R ")..
      (peak>0 and string.format("%.1f dBFS",db) or "-inf dBFS"))
  end

  gfx.setfont(1,"Arial",12)
  color(0.98,0.73,0.40)
  local notice=status_text
  while gfx.measurestr(notice)>WIN_W-40 and #notice>3 do notice=notice:sub(1,-5).."..." end
  centered(0,855,WIN_W,18,notice)
  color(0.63,0.75,0.76)
  centered(0,877,WIN_W,16,"Space = start/stop; Esc = cancel and stop. Enter applies typed values.")
  centered(0,893,WIN_W,16,"Drag ring or use wheel; Shift = fine. Favorites: click recalls, right-click edits.")
  centered(0,909,WIN_W,16,"Resonance: START SWEEP > HOLD > tune > RESUME. Held-tone saves recall as sine.")
  centered(0,925,WIN_W,16,"Ceiling limits generator only, not downstream gain. Settings are remembered.")
  centered(0,941,WIN_W,16,"Run again for another window. Stop generators before saving projects.")
  local state=settings_text().."~"..composition_text()
  if state~=pending_settings then pending_settings,pending_since=state,reaper.time_precise() end
  if reaper.time_precise()-pending_since>=1 then
    save_settings()
    save_track_settings()
  end
  draw_tab_help()
  gfx.update()
  reaper.defer(main)
end

reaper.atexit(function()
  if not save_track_settings() then
    reaper.ShowConsoleMsg("SoundPlethora: "..status_text.."\n")
  end
  if track and fx_guid and not stop_generator() then
    reaper.ShowConsoleMsg("SoundPlethora: "..status_text.."\n")
  end
  release_track()
  save_settings()
end)
restore_settings()
restore_extra()
if engine_mode==1 then page="compose" end
local mx,my=reaper.GetMousePosition()
local left,top,right,bottom=reaper.my_getViewport(0,0,0,0,mx,my,mx+1,my+1,true)
local initial_scale=math.min(1.5,(right-left-40)/WIN_W,(bottom-top-80)/WIN_H)
local width,height=math.floor(WIN_W*initial_scale),math.floor(WIN_H*initial_scale)
gfx.init("Mazon SoundPlethora",width,height,0,
  left+math.floor((right-left-width)/2),top+math.floor((bottom-top-height-40)/2))
main()
