--[[
  SpeakerTest_64ch_SignalGenerator.lua

  64-Channel Speaker / Transducer / Subwoofer Test Tool

  HOW TO USE:
    1. Open Reaper with your multi-channel audio interface (64+ output channels).
    2. Run this script from Actions > Load ReaScript.
    3. Click "SETUP TRACKS" to create 64 routed tracks (SPK 01–SPK 64).
       - Each track routes mono to its corresponding hardware output channel.
       - A test signal generator FX is placed on each track (muted by default).
    4. Click any CH button to activate that speaker.
       - Signal plays via input monitoring — no transport needed.
    5. Click the same button again, or STOP ALL, to silence.
    6. Use AUTO SCAN to cycle through all 64 channels automatically.

  Signal types: Sine | Square | Burst | Impulse | Pink Noise | White Noise | Oct-Band Pink | Log Sweep
  VictorMazongardoqui / pyTREMOR 2025-2026
--]]

-----------------------------------------------------------------------
-- CONFIG
-----------------------------------------------------------------------
local NUM_CH        = 64
local PREFIX        = "SPK "
local DEF_FREQ      = 1000.0    -- default frequency in Hz
local DEF_VOL_DB    = -12.0     -- default volume in dBFS
local AUTO_INTERVAL = 2.0       -- seconds per channel in auto-scan
local SWEEP_LO      = 0.1       -- sweep start Hz
local SWEEP_HI      = 20000.0   -- sweep end Hz
local SWEEP_TIME    = 5.0       -- sweep duration in seconds

-- Pre-computed channel label strings (avoids per-frame allocation in grid)
local CH_LABELS = {}
for i = 1, 64 do CH_LABELS[i] = string.format("CH %02d", i) end

local TWO_PI       = math.pi * 2           -- cached 2π
local LOG_FREQ_MAX = math.log(200000)      -- log(20000/0.1), used in waveform frequency scaling

-----------------------------------------------------------------------
-- EMBEDDED JSFX (written to Reaper's Effects folder on setup)
-----------------------------------------------------------------------
local JSFX_CONTENT = [[
desc:Speaker Test Generator (pyTREMOR)

slider1:1000<0.1,20000,0.1>Frequency Hz
slider2:0<0,7,1{Sine,Pink Noise,Log Sweep,White Noise,Impulse,Square,Burst,Oct-Band}>Signal Type
slider3:-12<-60,0,0.1>Volume dBFS
slider4:0.1<0.1,20000,0.1>Sweep Low Hz
slider5:20000<0.1,20000,0.1>Sweep High Hz
slider6:5<1,120,0.1>Period sec (Sweep/Burst/Impulse)
slider7:0<0,1,1>Init Trigger

@init
phase=0; sweep_t=0; imp_t=100000; burst_t=0; warble_lfo=0;
b0=b1=b2=b3=b4=b5=b6=0;
oct_x1=oct_x2=oct_y1=oct_y2=0;

@slider
_f=slider1; _t=slider2; _v=10^(slider3/20);
_sl=slider4; _sh=slider5; _sd=slider6;
// Reset signal timers on channel activation or type change
_t==4 ? (imp_t=100000;);
_t==6 ? (burst_t=0;);
// Biquad bandpass for Oct-Band (Q=1.414 ≈ 1-octave BW)
oct_w0=2*$pi*_f/srate;
oct_alpha=sin(oct_w0)*0.5/1.414;
oct_b0n= oct_alpha/(1+oct_alpha);
oct_b2n=-oct_alpha/(1+oct_alpha);
oct_a1n=(-2*cos(oct_w0))/(1+oct_alpha);
oct_a2n=(1-oct_alpha)/(1+oct_alpha);

@sample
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
  sweep_t+=1/srate; sweep_t>=_sd?sweep_t=0;
  cf=_sl*exp(sweep_t/_sd*log(_sh/_sl));
  phase+=cf*$pi*2/srate; phase>$pi*2?phase-=$pi*2;
  s=sin(phase)*_v;
):_t==3?(
  s=(rand(2)-1)*_v;
):_t==4?(
  imp_t+=1/srate;
  imp_t>=_sd?(imp_t=0; s=_v;):(s=0;);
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
  oct_x0=pink;
  oct_y0=oct_b0n*oct_x0+oct_b2n*oct_x2-oct_a1n*oct_y1-oct_a2n*oct_y2;
  oct_x2=oct_x1; oct_x1=oct_x0; oct_y2=oct_y1; oct_y1=oct_y0;
  s=oct_y0*8*_v;
);
spl0=spl1=s;
]]

-----------------------------------------------------------------------
-- STATE
-----------------------------------------------------------------------
local active_set    = {}          -- set of active channel numbers: active_set[ch]=true
local multi_mode    = false       -- when true, channels toggle independently (up to 64 at once)
local sig_type      = 0           -- JSFX types: 0=sine 1=pink 2=sweep 3=white 4=impulse 5=square 6=burst 7=oct-band
local cur_freq      = DEF_FREQ
local cur_vol_db    = DEF_VOL_DB
local auto_scan     = false
local auto_timer    = 0.0
local auto_ch_idx   = 1
local setup_done    = false
local prev_mouse    = 0
local last_t        = reaper.time_precise()

-----------------------------------------------------------------------
-- LAYOUT
-----------------------------------------------------------------------
local WIN_W, WIN_H  = 622, 660
local COLS, ROWS    = 8, 8
local GX, GY        = 10, 270    -- grid origin x, y
local BW, BH, BP    = 72, 38, 3  -- button width, height, padding

-- Draw in the original layout coordinates, scaled to the current window.
local native_gfx = gfx
local ui_scale, ui_x, ui_y = 1, 0, 0
local scaled_gfx = {}
function scaled_gfx.rect(x,y,w,h,fill)
  return native_gfx.rect(ui_x+x*ui_scale, ui_y+y*ui_scale, w*ui_scale, h*ui_scale, fill)
end
function scaled_gfx.line(x1,y1,x2,y2,aa)
  if aa then
    return native_gfx.line(ui_x+x1*ui_scale, ui_y+y1*ui_scale, ui_x+x2*ui_scale, ui_y+y2*ui_scale, aa)
  end
  return native_gfx.line(ui_x+x1*ui_scale, ui_y+y1*ui_scale, ui_x+x2*ui_scale, ui_y+y2*ui_scale)
end
function scaled_gfx.setfont(index,face,size,flags)
  local scaled_size = math.max(1,math.floor(size*ui_scale+0.5))
  if flags then return native_gfx.setfont(index,face,scaled_size,flags) end
  return native_gfx.setfont(index,face,scaled_size)
end
function scaled_gfx.measurestr(text)
  local w,h = native_gfx.measurestr(text)
  return w/ui_scale,h/ui_scale
end
local gfx = setmetatable({}, {
  __index = function(_, key)
    if key == "w" then return WIN_W end
    if key == "h" then return WIN_H end
    if key == "mouse_x" or key == "x" then return (native_gfx[key] - ui_x) / ui_scale end
    if key == "mouse_y" or key == "y" then return (native_gfx[key] - ui_y) / ui_scale end
    return scaled_gfx[key] or native_gfx[key]
  end,
  __newindex = function(_, key, value)
    if key == "x" then value = ui_x + value*ui_scale end
    if key == "y" then value = ui_y + value*ui_scale end
    native_gfx[key] = value
  end
})

-----------------------------------------------------------------------
-- GFX HELPERS
-----------------------------------------------------------------------
local function C(r,g,b,a)   gfx.r,gfx.g,gfx.b,gfx.a = r,g,b,a or 1 end
local function FR(x,y,w,h)  gfx.rect(x,y,w,h,true) end

local function TC(x,y,w,h,s)
  local tw,th = gfx.measurestr(s)
  gfx.x = x+(w-tw)/2
  gfx.y = y+(h-th)/2
  gfx.drawstr(s)
end

-- Draw a button; returns true if clicked this frame
local function Btn(x,y,w,h,lbl,active,click)
  local mx,my = gfx.mouse_x, gfx.mouse_y
  local hover  = mx>=x and mx<x+w and my>=y and my<y+h
  if     active then C(0.15, 0.75, 0.28)
  elseif hover  then C(0.32, 0.32, 0.42)
  else               C(0.20, 0.20, 0.27)
  end
  FR(x,y,w,h)
  -- Subtle border
  C(0.35,0.35,0.45); gfx.rect(x,y,w,h,false)
  if active then C(0.04,0.04,0.04) else C(0.88,0.88,0.88) end
  TC(x,y,w,h,lbl)
  return hover and click
end

-- Dual-state channel button: state 0=inactive 1=CH-A(green) 2=CH-B(blue)
local function BtnCh(x,y,w,h,lbl,state,click)
  local mx,my = gfx.mouse_x, gfx.mouse_y
  local hover  = mx>=x and mx<x+w and my>=y and my<y+h
  if     state==1 then C(0.15, 0.75, 0.28)
  elseif state==2 then C(0.85, 0.45, 0.08)
  elseif hover    then C(0.32, 0.32, 0.42)
  else                 C(0.20, 0.20, 0.27)
  end
  FR(x,y,w,h)
  C(0.35,0.35,0.45); gfx.rect(x,y,w,h,false)
  if state>0 then C(0.04,0.04,0.04) else C(0.88,0.88,0.88) end
  TC(x,y,w,h,lbl)
  return hover and click
end

-- Destructive action button — red tones
local function BtnD(x,y,w,h,lbl,click)
  local mx,my = gfx.mouse_x, gfx.mouse_y
  local hover  = mx>=x and mx<x+w and my>=y and my<y+h
  if hover then C(0.70,0.20,0.18) else C(0.42,0.12,0.10) end
  FR(x,y,w,h)
  C(0.55,0.18,0.15); gfx.rect(x,y,w,h,false)
  C(0.92,0.65,0.65); TC(x,y,w,h,lbl)
  return hover and click
end

-----------------------------------------------------------------------
-- TRACK / FX HELPERS
-----------------------------------------------------------------------
local track_cache = {}  -- track_cache[ch] = track object; rebuilt on setup/delete

local function build_track_cache()
  track_cache = {}
  for i = 0, reaper.CountTracks(0)-1 do
    local t = reaper.GetTrack(0, i)
    local _, n = reaper.GetSetMediaTrackInfo_String(t, "P_NAME", "", false)
    if n:sub(1, #PREFIX) == PREFIX then
      local num = tonumber(n:sub(#PREFIX + 1))
      if num and num >= 1 and num <= NUM_CH then track_cache[num] = t end
    end
  end
end

local function find_track(ch)
  return track_cache[ch]
end

-- Write the JSFX file to Reaper's Effects/pyTREMOR folder; returns relative name
local function write_jsfx()
  local dir  = reaper.GetResourcePath().."/Effects/pyTREMOR"
  local path = dir.."/speaker_test_gen.jsfx"
  os.execute('mkdir -p "'..dir..'"')
  local f = io.open(path,"w")
  if f then f:write(JSFX_CONTENT); f:close() end
  return "pyTREMOR/speaker_test_gen"
end

-- Create 64 tracks with hardware output routing and test signal FX
local function setup_tracks()
  local jsfx_name = write_jsfx()
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)

  for ch=1,NUM_CH do
    local track = find_track(ch)
    if not track then
      local idx = reaper.CountTracks(0)
      reaper.InsertTrackAtIndex(idx, false)
      track = reaper.GetTrack(0,idx)
      local name  = PREFIX..string.format("%02d",ch)
      reaper.GetSetMediaTrackInfo_String(track,"P_NAME",name,true)

      -- Disable master/parent send; add direct mono hardware output
      reaper.SetMediaTrackInfo_Value(track,"B_MAINSEND",0)
      local si = reaper.CreateTrackSend(track,nil)   -- nil = hardware output
      -- Mono flag = 1024. Channel is 0-indexed.
      reaper.SetTrackSendInfo_Value(track,1,si,"I_SRCCHAN",   1024)        -- mono from track ch1
      reaper.SetTrackSendInfo_Value(track,1,si,"I_DSTCHAN", (ch-1)+1024)  -- mono to HW ch N
      reaper.SetTrackSendInfo_Value(track,1,si,"D_VOL",1.0)

      -- Mute by default
      reaper.SetMediaTrackInfo_Value(track,"B_MUTE",1)
    end

    -- Always reload JSFX from disk — clear all FX then re-add fresh
    for fi = reaper.TrackFX_GetCount(track)-1, 0, -1 do
      reaper.TrackFX_Delete(track, fi)
    end
    reaper.TrackFX_AddByName(track, jsfx_name, false, -1)
  end

  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Setup 64-Ch Speaker Test Tracks",-1)
  reaper.TrackList_AdjustWindows(false)
  build_track_cache()
  setup_done = true
end

-- Push current params to the FX on a channel track
local function apply_fx_params(ch)
  local track = find_track(ch)
  if not track or not reaper.ValidatePtr2(0, track, "MediaTrack*") then
    return false, "Channel "..ch.." is missing. Run RE-SETUP to rebuild the test tracks."
  end
  local found, fx_name = reaper.TrackFX_GetFXName(track,0,"")
  if not found or not fx_name:find("Speaker Test Generator (pyTREMOR)",1,true)
      or reaper.TrackFX_GetNumParams(track,0) < 7
      or not reaper.TrackFX_GetEnabled(track,0)
      or reaper.GetMediaTrackInfo_Value(track,"I_FXEN") == 0 then
    return false, "Channel "..ch.." has no enabled speaker test generator as its first FX.\n\n"..
      "Check the FX or run RE-SETUP on dedicated test tracks."
  end
  local _,type_min,type_max = reaper.TrackFX_GetParam(track,0,1)
  if type_min ~= 0 or type_max ~= 7 then
    return false, "Channel "..ch.." has a different version of the speaker test generator.\n\n"..
      "Run RE-SETUP on dedicated test tracks to load the MONA version."
  end
  -- TrackFX_SetParamNormalized expects 0–1 for each slider's min–max range
  local R = 20000 - 0.1
  local params = {
    {2, (cur_vol_db + 60) / 60},
    {0, (cur_freq - 0.1) / R},
    {1, sig_type / 7},
    {3, (SWEEP_LO - 0.1) / R},
    {4, (SWEEP_HI - 0.1) / R},
    {5, (SWEEP_TIME - 1) / 119}
  }
  for _,param in ipairs(params) do
    if not reaper.TrackFX_SetParamNormalized(track,0,param[1],param[2]) then
      return false, "Could not set the generator parameters for channel "..ch.."."
    end
  end
  -- Toggle slider7 to guarantee @slider fires (resets imp_t/burst_t timers)
  local trig = reaper.TrackFX_GetParamNormalized(track,0,6)
  if not reaper.TrackFX_SetParamNormalized(track,0,6, trig > 0.5 and 0.0 or 1.0) then
    return false, "Could not initialize the generator for channel "..ch.."."
  end
  return true
end

-- Returns true if channel is currently active
local function is_active(ch) return active_set[ch] == true end

-- Returns count of active channels
local function count_active()
  local n = 0; for _ in pairs(active_set) do n = n + 1 end; return n
end

-- Apply current params to all active channels
local function apply_fx_params_all()
  for ch in pairs(active_set) do
    local ok, err = apply_fx_params(ch)
    if not ok then
      local t = find_track(ch)
      if t and reaper.ValidatePtr2(0, t, "MediaTrack*") then
        reaper.SetMediaTrackInfo_Value(t, "B_MUTE", 1)
        reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 0)
        reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 0)
      end
      active_set[ch] = nil
      auto_scan = false
      reaper.ShowMessageBox(err.."\n\nThe affected channel was muted.", "Speaker Test Error", 0)
    end
  end
end

local function start_ch(ch)
  local t = find_track(ch)
  if t and reaper.ValidatePtr2(0, t, "MediaTrack*") then
    if not reaper.SetMediaTrackInfo_Value(t, "B_MUTE", 1) then
      reaper.ShowMessageBox("Could not mute channel "..ch..". Check the track before testing.",
        "Speaker Test Error", 0)
      return false
    end
  end
  local ok, err = apply_fx_params(ch)
  if not ok then
    reaper.ShowMessageBox(err.."\n\nThe channel remains muted.", "Speaker Test Error", 0)
    return false
  end
  if not reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 1)
      or not reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 1)
      or not reaper.SetMediaTrackInfo_Value(t, "B_MUTE", 0) then
    reaper.SetMediaTrackInfo_Value(t, "B_MUTE", 1)
    reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 0)
    reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 0)
    reaper.ShowMessageBox("Could not activate channel "..ch..". Check the track before testing.",
      "Speaker Test Error", 0)
    return false
  end
  active_set[ch] = true
  return true
end

-- Toggle one channel on/off independently (multi mode)
local function toggle_ch(ch)
  local t = find_track(ch)
  if is_active(ch) then
    active_set[ch] = nil
    if t and reaper.ValidatePtr2(0, t, "MediaTrack*") then
      reaper.SetMediaTrackInfo_Value(t, "B_MUTE",   1)
      reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 0)
      reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 0)
    end
    return true
  else
    return start_ch(ch)
  end
end

-- Activate one channel exclusively; silence all others
local function activate_ch_single(ch)
  active_set = {}
  for i=1,NUM_CH do
    local t = find_track(i)
    if t and reaper.ValidatePtr2(0, t, "MediaTrack*") then
      reaper.SetMediaTrackInfo_Value(t, "B_MUTE",   1)
      reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 0)
      reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 0)
    end
  end
  if not start_ch(ch) then auto_scan = false end
end

-- Mute all test tracks, disarm monitoring, stop auto-scan
local function stop_all()
  active_set = {}
  auto_scan  = false
  for i=1,NUM_CH do
    local t = find_track(i)
    if t then
      reaper.SetMediaTrackInfo_Value(t, "B_MUTE",   1)
      reaper.SetMediaTrackInfo_Value(t, "I_RECARM", 0)
      reaper.SetMediaTrackInfo_Value(t, "I_RECMON", 0)
    end
  end
end

local function check_setup()
  build_track_cache()
  setup_done = (track_cache[1] ~= nil)
end

local function delete_tracks()
  active_set = {}
  auto_scan = false
  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  for i = reaper.CountTracks(0)-1, 0, -1 do
    local t = reaper.GetTrack(0, i)
    local _, n = reaper.GetSetMediaTrackInfo_String(t, "P_NAME", "", false)
    if n:sub(1, #PREFIX) == PREFIX then
      local num = tonumber(n:sub(#PREFIX + 1))
      if num and num >= 1 and num <= NUM_CH then
        reaper.DeleteTrack(t)
      end
    end
  end
  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Delete 64-Ch Speaker Test Tracks", -1)
  reaper.TrackList_AdjustWindows(false)
  track_cache = {}
  setup_done = false
end

-----------------------------------------------------------------------
-- MAIN LOOP
-----------------------------------------------------------------------
local SIG_TYPES = {
  {0,"Sine"},{5,"Square"},{6,"Burst"},{4,"Impulse"},
  {1,"Pink"},{3,"White"},{7,"Oct-Band"},{2,"Sweep"}
}

local FREQ_PRESETS = {
  {0.1,"0.1Hz"},{0.5,"0.5Hz"},{1,"1Hz"},{5,"5Hz"},{10,"10Hz"},{15,"15Hz"},{20,"20Hz"},
  {40,"40Hz"},{100,"100Hz"},{440,"440Hz"},{1000,"1kHz"},{10000,"10kHz"},{20000,"20kHz"}
}

local function main()
  local now = reaper.time_precise()
  local dt  = math.min(now - last_t, 0.1)  -- cap delta to avoid jumps
  last_t    = now

  ui_scale = math.max(0.01, math.min(native_gfx.w/WIN_W, native_gfx.h/WIN_H))
  ui_x = (native_gfx.w - WIN_W*ui_scale)/2
  ui_y = (native_gfx.h - WIN_H*ui_scale)/2
  native_gfx.r,native_gfx.g,native_gfx.b,native_gfx.a = 0.10,0.10,0.13,1
  native_gfx.rect(0,0,native_gfx.w,native_gfx.h,true)

  -- Edge-detect left mouse button
  local mouse = gfx.mouse_cap & 1
  local click = (mouse==1 and prev_mouse==0)
  prev_mouse  = mouse

  -- ---- Background ----
  C(0.10,0.10,0.13); FR(0,0,gfx.w,gfx.h)

  -- ---- Header ----
  -- Top band: blue-slate
  C(0.11,0.14,0.22); FR(0,0,gfx.w,40)
  -- Bottom band: deeper navy
  C(0.05,0.06,0.11); FR(0,40,gfx.w,40)
  -- Band divider line (full width)
  C(0.16,0.22,0.38); gfx.line(0,40,gfx.w,40)
  -- Left AND right accent bars (symmetric, 5px each)
  C(0.20,0.90,0.42)
  FR(0,0,5,80)
  FR(gfx.w-5,0,5,80)
  -- Top edge highlight (full width)
  C(0.15,0.55,0.28); gfx.line(0,0,gfx.w-1,0)
  -- Brand name with glow effect
  gfx.setfont(1,"Arial",30,string.byte('b'))
  local _hbr="STONESPEAKERS"
  local _hbw,_hbh=gfx.measurestr(_hbr)
  local _hbx=math.floor((gfx.w-_hbw)/2)
  local _hby=math.floor((40-_hbh)/2)
  -- Outer glow (4 directions, dark green)
  C(0.03,0.18,0.08)
  gfx.x=_hbx-2;gfx.y=_hby;   gfx.drawstr(_hbr)
  gfx.x=_hbx+2;gfx.y=_hby;   gfx.drawstr(_hbr)
  gfx.x=_hbx;  gfx.y=_hby-2; gfx.drawstr(_hbr)
  gfx.x=_hbx;  gfx.y=_hby+2; gfx.drawstr(_hbr)
  -- Inner glow (4 directions, medium green)
  C(0.08,0.42,0.18)
  gfx.x=_hbx-1;gfx.y=_hby;   gfx.drawstr(_hbr)
  gfx.x=_hbx+1;gfx.y=_hby;   gfx.drawstr(_hbr)
  gfx.x=_hbx;  gfx.y=_hby-1; gfx.drawstr(_hbr)
  gfx.x=_hbx;  gfx.y=_hby+1; gfx.drawstr(_hbr)
  -- Main text (bright phosphor green)
  C(0.22,0.92,0.44)
  gfx.x=_hbx; gfx.y=_hby; gfx.drawstr(_hbr)
  -- Row 2: product subtitle
  gfx.setfont(1,"Arial",14,string.byte('b')); C(0.62,0.78,0.68)
  TC(5,41,gfx.w-10,20,"64 Channel Speaker, Transducer & Subwoofer")
  -- Row 3: function subtitle
  gfx.setfont(1,"Arial",12,string.byte('b')); C(0.38,0.52,0.44)
  TC(5,61,gfx.w-10,18,"Room Acoustics Test Generator")
  -- Bottom separator (full width, shadow + bright accent)
  C(0.08,0.24,0.13); gfx.line(0,80,gfx.w,80)
  C(0.18,0.76,0.35); gfx.line(0,79,gfx.w,79)

  -- ---- Status bar ----
  C(0.07,0.07,0.10); FR(0,80,gfx.w,22)
  gfx.setfont(1,"Arial",11)
  local playing = reaper.GetPlayState()&1 == 1
  local n_active = count_active()
  local st
  if multi_mode then
    st = n_active > 0 and string.format("MULTI: %d ch active", n_active) or "MULTI: none"
  else
    local sch = next(active_set)
    st = sch and ("Active: CH "..string.format("%02d",sch)) or "Idle"
  end
  if auto_scan then
    st = st..string.format("  |  Auto-scan: CH %02d  (%.1f / %.1fs)",
                           auto_ch_idx, auto_timer, AUTO_INTERVAL)
  end
  st = st.."  |  Transport: "..(playing and "playing" or "stopped")
  gfx.setfont(1,"Arial",11)
  local st_w,_ = gfx.measurestr(st)
  C(n_active>0 and 0.20 or 0.38, n_active>0 and 1.0 or 0.72, 0.42)
  gfx.x=math.floor((gfx.w-st_w)/2); gfx.y=84; gfx.drawstr(st)

  -- ---- Controls row 1 (y=106): Setup / Delete ----
  local ry = 106
  gfx.setfont(1,"Arial",12)

  if Btn(8,ry,108,26,setup_done and "RE-SETUP" or "SETUP TRACKS",false,click) then
    setup_tracks()
  end

  -- Delete all SPK tracks (right-aligned, always visible, disabled when no tracks)
  if setup_done then
    if BtnD(gfx.w-108,ry,100,26,"DEL TRACKS",click) then
      delete_tracks()
    end
  else
    C(0.25,0.08,0.07); FR(gfx.w-108,ry,100,26)
    C(0.35,0.14,0.12); gfx.rect(gfx.w-108,ry,100,26,false)
    C(0.45,0.30,0.30); gfx.setfont(1,"Arial",12); TC(gfx.w-108,ry,100,26,"DEL TRACKS")
  end

  -- ---- Controls row 2 (y=136): Signal type selector (full width) ----
  ry = 136
  gfx.setfont(1,"Arial",11)
  do
    local n  = #SIG_TYPES
    local bw = math.floor((gfx.w - 16 - (n-1)*2) / n)
    for i,s in ipairs(SIG_TYPES) do
      if Btn(8+(i-1)*(bw+2),ry,bw,26,s[2], sig_type==s[1], click) then
        sig_type = s[1]
        apply_fx_params_all()
      end
    end
  end

  -- ---- Controls row 3 (y=166): Freq + Period + Vol ----
  ry = 166
  gfx.setfont(1,"Arial",10); C(0.55,0.55,0.60)

  -- Frequency control
  gfx.x=8; gfx.y=ry+4; gfx.drawstr("Freq:")
  if Btn(44,ry,18,20,"-",false,click) then
    cur_freq = math.max(0.1, cur_freq < 2 and cur_freq-0.1 or cur_freq/1.25)
    cur_freq = math.floor(cur_freq*10+0.5)/10
    apply_fx_params_all()
  end
  C(0.15,0.15,0.20); FR(64,ry,76,20)
  C(0.55,0.90,0.55); gfx.setfont(1,"Arial",11)
  local freq_disp = cur_freq<10 and string.format("%.1f Hz",cur_freq) or string.format("%.0f Hz",cur_freq)
  TC(64,ry,76,20,freq_disp)
  -- Mouse wheel over freq display
  do
    local wh = gfx.mouse_wheel; gfx.mouse_wheel = 0
    if wh ~= 0 and gfx.mouse_x>=44 and gfx.mouse_x<160 and gfx.mouse_y>=ry and gfx.mouse_y<ry+22 then
      if wh > 0 then cur_freq = math.min(20000, cur_freq < 1 and cur_freq+0.1 or cur_freq*1.25)
      else            cur_freq = math.max(0.1,   cur_freq < 2 and cur_freq-0.1 or cur_freq/1.25) end
      cur_freq = math.floor(cur_freq*10+0.5)/10
      apply_fx_params_all()
    end
  end
  if Btn(142,ry,18,20,"+",false,click) then
    cur_freq = math.min(20000, cur_freq < 1 and cur_freq+0.1 or cur_freq*1.25)
    cur_freq = math.floor(cur_freq*10+0.5)/10
    apply_fx_params_all()
  end

  -- Period / repeat time control (Sweep duration / Impulse repeat / Burst cycle)
  C(0.55,0.55,0.60); gfx.setfont(1,"Arial",10)
  gfx.x=183; gfx.y=ry+4; gfx.drawstr("Period:")
  if Btn(233,ry,18,20,"-",false,click) then
    local step = SWEEP_TIME <= 2.0 and 0.5 or (SWEEP_TIME <= 10.0 and 1.0 or 5.0)
    SWEEP_TIME = math.max(1.0, SWEEP_TIME - step)
    apply_fx_params_all()
  end
  C(0.15,0.15,0.20); FR(253,ry,68,20)
  C(0.55,0.82,0.92); gfx.setfont(1,"Arial",11)
  local period_disp = SWEEP_TIME < 10 and string.format("%.1f s",SWEEP_TIME) or string.format("%.0f s",SWEEP_TIME)
  TC(253,ry,68,20,period_disp)
  if Btn(323,ry,18,20,"+",false,click) then
    local step = SWEEP_TIME < 2.0 and 0.5 or (SWEEP_TIME < 10.0 and 1.0 or 5.0)
    SWEEP_TIME = math.min(120.0, SWEEP_TIME + step)
    apply_fx_params_all()
  end

  -- Volume control
  C(0.55,0.55,0.60); gfx.setfont(1,"Arial",10)
  gfx.x=500; gfx.y=ry+4; gfx.drawstr("Vol:")
  if Btn(522,ry,18,20,"-",false,click) then
    cur_vol_db = math.max(-60, cur_vol_db-3)
    apply_fx_params_all()
  end
  C(0.15,0.15,0.20); FR(542,ry,56,20)
  C(0.92,0.80,0.45); gfx.setfont(1,"Arial",11)
  TC(542,ry,56,20,string.format("%.0f dB",cur_vol_db))
  if Btn(600,ry,18,20,"+",false,click) then
    cur_vol_db = math.min(0, cur_vol_db+3)
    apply_fx_params_all()
  end

  -- ---- Controls row 4 (y=190): Frequency presets (full width, pixel-perfect) ----
  ry = 190
  gfx.setfont(1,"Arial",10)
  do
    local n    = #FREQ_PRESETS
    local avail = gfx.w - 16
    local bw   = math.floor(avail / n)
    local rem  = avail - bw * n
    for i,p in ipairs(FREQ_PRESETS) do
      local bx = 8 + (i-1)*bw + math.min(i-1, rem)
      local w  = bw + (i <= rem and 1 or 0)
      if Btn(bx,ry,w,20,p[2], cur_freq==p[1], click) then
        cur_freq = p[1]
        apply_fx_params_all()
      end
    end
  end

  -- ---- Waveform visualization ----
  local vx, vy, vw, vh = 8, 214, gfx.w-16, 50
  C(0.06,0.06,0.09); FR(vx,vy,vw,vh)

  -- Reference grid (±50% guides + zero line)
  C(0.12,0.12,0.18)
  gfx.line(vx, vy+vh/4,   vx+vw-1, vy+vh/4)
  gfx.line(vx, vy+3*vh/4, vx+vw-1, vy+3*vh/4)
  C(0.18,0.20,0.26)
  gfx.line(vx, vy+vh/2, vx+vw-1, vy+vh/2)

  local mid = vy + vh * 0.50
  local amp = vh * 0.38
  C(0.20,0.85,0.40)  -- unified green for all signal types

  if sig_type == 0 then
    -- Sine: visible cycles proportional to log(freq), scrolls right→left
    local cycles = 1 + 7 * math.log(math.max(cur_freq,0.1)/0.1) / LOG_FREQ_MAX
    local scroll  = now * 2.5
    local py = mid - math.sin(scroll) * amp
    for px=1,vw-1 do
      local ny = mid - math.sin(px/vw * cycles * TWO_PI + scroll) * amp
      gfx.line(vx+px-1, py, vx+px, ny, 1)
      py = ny
    end

  elseif sig_type == 1 then
    -- Pink noise: deterministic hash scrolling left at 80 px/s
    local offset = math.floor(math.fmod(now, 1000) * 80) % 100003
    local py = mid
    for px=0,vw-1 do
      local h = math.sin((px+offset)*127.1 + 311.7)*43758.5453
      h = h - math.floor(h)
      local ny = mid + (h*2-1)*amp
      if px>0 then gfx.line(vx+px-1, py, vx+px, ny, 1) end
      py = ny
    end

  elseif sig_type == 2 then
    -- Log sweep: lo freq left → hi freq right, animated
    local sweep_pos = math.fmod(now, SWEEP_TIME) / SWEEP_TIME
    C(0.08,0.28,0.14)
    FR(vx + math.floor(sweep_pos*vw) - 1, vy+1, 3, vh-2)
    C(0.20,0.85,0.40)
    local norm = 6 * math.pi * 2 / vw
    local phase = now * 6.0
    local py = mid - math.sin(phase) * amp
    for px=1,vw-1 do
      local t  = px / vw
      local cf = math.max(SWEEP_LO,0.1) * math.exp(t * math.log(
                   math.max(SWEEP_HI / math.max(SWEEP_LO,0.1), 1.001)))
      phase = phase + norm * (cf / SWEEP_HI)
      local ny = mid - math.sin(phase) * amp
      gfx.line(vx+px-1, py, vx+px, ny, 1)
      py = ny
    end
    C(0.15,0.55,0.28); gfx.setfont(1,"Arial",9)
    gfx.x=vx+4;     gfx.y=vy+4; gfx.drawstr(string.format("%.1fHz",SWEEP_LO))
    gfx.x=vx+vw-46; gfx.y=vy+4; gfx.drawstr(string.format("%.0fHz",SWEEP_HI))

  elseif sig_type == 3 then
    -- White noise: flat spectrum, faster hash scroll
    local offset = math.floor(math.fmod(now, 1000) * 120) % 100003
    local py = mid
    for px=0,vw-1 do
      local h = math.sin((px+offset)*97.3 + 441.1)*43758.5453
      h = h - math.floor(h)
      local ny = mid + (h*2-1)*amp
      if px>0 then gfx.line(vx+px-1, py, vx+px, ny, 1) end
      py = ny
    end

  elseif sig_type == 4 then
    -- Impulse: periodic spikes scrolling left
    local period_px = math.max(40, math.floor(vw / 4))
    local offset_px = math.floor(math.fmod(now, SWEEP_TIME) / SWEEP_TIME * period_px)
    gfx.line(vx, mid, vx+vw-1, mid)  -- baseline
    for spike=0,5 do
      local sx = vx + (vw - 1 - (offset_px + spike * period_px) % vw)
      if sx >= vx and sx < vx+vw then
        gfx.line(sx, mid, sx, mid - amp, 1)
        gfx.line(sx, mid, sx, mid + amp * 0.15, 1)
      end
    end

  elseif sig_type == 5 then
    -- Square wave: scrolling, with vertical transitions drawn explicitly
    local cycles = 1 + 5 * math.log(math.max(cur_freq,0.1)/0.1) / LOG_FREQ_MAX
    local scroll  = math.fmod(now * cycles * 0.8, 1.0)
    for px=1,vw-1 do
      local ph  = math.fmod(px * cycles / vw + scroll, 1.0)
      local pph = math.fmod((px-1) * cycles / vw + scroll, 1.0)
      local sy  = ph  < 0.5 and (mid - amp) or (mid + amp)
      local psy = pph < 0.5 and (mid - amp) or (mid + amp)
      gfx.line(vx+px-1, psy, vx+px, psy, 1)
      if sy ~= psy then gfx.line(vx+px, psy, vx+px, sy, 1) end
    end

  elseif sig_type == 6 then
    -- Burst: sine with periodic gaps (30% on, 70% off)
    local cycles = 1 + 7 * math.log(math.max(cur_freq,0.1)/0.1) / LOG_FREQ_MAX
    local scroll = now * 2.5
    local burst_period = vw / 2.5
    local boff = math.fmod(now, SWEEP_TIME) / SWEEP_TIME * burst_period
    local py = nil
    for px=0,vw-1 do
      local pos = math.fmod(px + boff, burst_period) / burst_period
      if pos < 0.32 then
        local ny = mid - math.sin(px/vw * cycles * TWO_PI + scroll) * amp
        if py then gfx.line(vx+px-1, py, vx+px, ny, 1) end
        py = ny
      else
        if py then gfx.line(vx+px-1, mid, vx+px, mid, 1) end
        py = mid
      end
    end

  else
    -- Oct-Band: band-limited pink noise with ±½-oct boundary markers
    local offset = math.floor(math.fmod(now, 1000) * 60) % 100003
    local py = mid
    for px=0,vw-1 do
      local h = math.sin((px+offset)*127.1 + 311.7)*43758.5453
      h = h - math.floor(h)
      local ny = mid + (h*2-1)*amp*0.7
      if px>0 then gfx.line(vx+px-1, py, vx+px, ny, 1) end
      py = ny
    end
    -- Vertical lines marking the ±½-octave band edges
    local lo_x = vx + vw * math.log(math.max(cur_freq*0.707,0.1)/0.1) / LOG_FREQ_MAX
    local hi_x = vx + vw * math.log(math.min(cur_freq*1.414,20000)/0.1) / LOG_FREQ_MAX
    C(0.10,0.50,0.22)
    gfx.line(lo_x, vy+2, lo_x, vy+vh-2, 1)
    gfx.line(hi_x, vy+2, hi_x, vy+vh-2, 1)
    C(0.20,0.85,0.40)
  end

  -- Centered label (bright, with shadow for readability over waveform)
  gfx.setfont(1,"Arial",10)
  local viz_lbl =
    sig_type==0 and string.format("SINE  %.1f Hz",cur_freq) or
    sig_type==1 and "PINK NOISE" or
    sig_type==2 and string.format("LOG SWEEP  %.1f – %.0f Hz  (%.0fs)",SWEEP_LO,SWEEP_HI,SWEEP_TIME) or
    sig_type==3 and "WHITE NOISE" or
    sig_type==4 and string.format("IMPULSE  (%.0fs repeat)",SWEEP_TIME) or
    sig_type==5 and string.format("SQUARE  %.1f Hz",cur_freq) or
    sig_type==6 and string.format("BURST  %.1f Hz  (%.0fs cycle)",cur_freq,SWEEP_TIME) or
    string.format("OCT-BAND PINK  %.0f Hz  (±½ oct)",cur_freq)
  local lw,_ = gfx.measurestr(viz_lbl)
  local lx = vx+(vw-lw)/2; local ly = vy+vh-14
  C(0.02,0.04,0.02); gfx.x=lx+1; gfx.y=ly+1; gfx.drawstr(viz_lbl)
  C(0.82,1.00,0.82); gfx.x=lx; gfx.y=ly; gfx.drawstr(viz_lbl)

  -- ---- Channel grid ----
  gfx.setfont(1,"Arial",11)
  for ch=1,NUM_CH do
    local c  = (ch-1) % COLS
    local r  = math.floor((ch-1) / COLS)
    local bx = GX + c*(BW+BP)
    local by = GY + r*(BH+BP)
    if BtnCh(bx,by,BW,BH,CH_LABELS[ch], is_active(ch) and (multi_mode and 2 or 1) or 0, click) then
      if not multi_mode then
        if is_active(ch) then stop_all()
        else activate_ch_single(ch); auto_scan=false end
      else
        toggle_ch(ch)
        auto_scan = false
      end
    end
  end

  -- ---- Bottom row ----
  local bot = GY + ROWS*(BH+BP) + 6
  gfx.setfont(1,"Arial",12)

  if Btn(GX,bot,100,28,"STOP ALL",false,click) then
    stop_all()
  end

  if Btn(GX+108,bot,120,28, auto_scan and "AUTO: ON" or "AUTO SCAN", auto_scan, click) then
    auto_scan = not auto_scan
    if auto_scan then
      auto_ch_idx=1; auto_timer=0; activate_ch_single(1)
    else
      stop_all()
    end
  end

  -- Auto-scan speed controls
  if auto_scan then
    C(0.55,0.55,0.60); gfx.setfont(1,"Arial",10)
    gfx.x=GX+236; gfx.y=bot+10
    gfx.drawstr(string.format("%.1f s/ch",AUTO_INTERVAL))
    if Btn(GX+285,bot,22,28,"-",false,click) then AUTO_INTERVAL=math.max(0.5,AUTO_INTERVAL-0.5) end
    if Btn(GX+309,bot,22,28,"+",false,click) then AUTO_INTERVAL=math.min(30,AUTO_INTERVAL+0.5)  end
  end

  -- MULTI mode toggle (orange when active)
  do
    local bx,by,bw,bh = 522,bot,90,28
    local hover = gfx.mouse_x>=bx and gfx.mouse_x<bx+bw and gfx.mouse_y>=by and gfx.mouse_y<by+bh
    if multi_mode then C(0.85,0.45,0.08) elseif hover then C(0.32,0.32,0.42) else C(0.20,0.20,0.27) end
    FR(bx,by,bw,bh)
    if multi_mode then C(0.55,0.30,0.08) else C(0.28,0.28,0.38) end
    gfx.rect(bx,by,bw,bh,false)
    if multi_mode then C(0.04,0.04,0.04) else C(0.88,0.88,0.88) end
    TC(bx,by,bw,bh, multi_mode and "MULTI: ON" or "MULTI")
    if hover and click then
      if multi_mode then stop_all() end
      multi_mode = not multi_mode
    end
  end

  -- MULTI quick-select buttons (ALL / ODD / EVEN / NONE)
  if multi_mode and not auto_scan then
    gfx.setfont(1,"Arial",11)
    if Btn(240,bot,58,28,"ALL",  false, click) then
      for i=1,NUM_CH do if track_cache[i] and not is_active(i) and not toggle_ch(i) then break end end
    end
    if Btn(302,bot,58,28,"ODD",  false, click) then
      for i=1,NUM_CH,2 do if track_cache[i] and not is_active(i) and not toggle_ch(i) then break end end
    end
    if Btn(364,bot,58,28,"EVEN", false, click) then
      for i=2,NUM_CH,2 do if track_cache[i] and not is_active(i) and not toggle_ch(i) then break end end
    end
    if Btn(426,bot,58,28,"NONE", false, click) then
      stop_all(); multi_mode = true
    end
  end

  -- Help text (centered below bottom row)
  gfx.setfont(1,"Arial",10); C(0.52,0.52,0.60)
  local ht = "Click CH  |  scroll wheel = freq  |  1-8 = signal type  |  ESC/Space = stop all"
  local htw,_ = gfx.measurestr(ht)
  gfx.x=math.floor((gfx.w-htw)/2); gfx.y=bot+32; gfx.drawstr(ht)

  -- ---- Auto-scan logic ----
  if auto_scan then
    auto_timer = auto_timer + dt
    if auto_timer >= AUTO_INTERVAL then
      auto_timer   = 0
      auto_ch_idx  = (auto_ch_idx % NUM_CH) + 1
      activate_ch_single(auto_ch_idx)
    end
  end

  -- ---- Keyboard shortcuts ----
  gfx.update()
  local char = gfx.getchar()
  if char == -1 then stop_all(); return end  -- window closed
  if char == 27 or char == 32 then stop_all() end  -- ESC or Space = stop
  -- Keys 1-8: select signal type in display order
  for ki=1,#SIG_TYPES do
    if char == 48+ki then sig_type = SIG_TYPES[ki][1]; apply_fx_params_all() end
  end

  reaper.defer(main)
end

-----------------------------------------------------------------------
-- INIT
-----------------------------------------------------------------------
check_setup()
local mx,my = reaper.GetMousePosition()
local left,top,right,bottom = reaper.my_getViewport(0,0,0,0,mx,my,mx+1,my+1,true)
local initial_scale = math.min(1.6, (right-left-40)/WIN_W, (bottom-top-80)/WIN_H)
local width,height = math.floor(WIN_W*initial_scale), math.floor(WIN_H*initial_scale)
gfx.init("STONESPEAKERS — 64Ch Test Generator", width, height, 0,
  left+math.floor((right-left-width)/2), top+math.floor((bottom-top-height-40)/2))
main()
