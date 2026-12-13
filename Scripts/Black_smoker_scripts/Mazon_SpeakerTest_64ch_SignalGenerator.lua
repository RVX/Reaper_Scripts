--[[
  SpeakerTest_64ch_SignalGenerator.lua

  64-Channel Speaker / Transducer / Subwoofer Test Tool

  HOW TO USE:
    1. Open Reaper with your multi-channel audio interface (64+ output channels).
    2. Run this script from Actions > Load ReaScript.
    3. Click "SETUP TRACKS" to create 64 routed tracks (SPK 01–SPK 64).
       - Each track routes mono to its corresponding hardware output channel.
       - A test signal generator FX is placed on each track (muted by default).
    4. Click CH buttons to toggle speakers independently; multiple can play at once.
       - Signal plays via input monitoring — no transport needed.
    5. Click an active button again, or STOP ALL, to silence.
    6. Use AUTO SCAN to cycle through channels one at a time.

  Signal types: Sine | Square | Warble | Burst | Impulse | Pink Noise | White Noise | Oct-Band Pink | Log Sweep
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

-----------------------------------------------------------------------
-- EMBEDDED JSFX (written to Reaper's Effects folder on setup)
-----------------------------------------------------------------------
local JSFX_CONTENT = [[
desc:Speaker Test Generator (pyTREMOR)

slider1:1000<0.1,20000,0.1>Frequency Hz
slider2:0<0,8,1{Sine,Pink Noise,Log Sweep,White Noise,Impulse,Square,Warble,Burst,Oct-Band}>Signal Type
slider3:-12<-60,0,0.1>Volume dBFS
slider4:0.1<0.1,20000,0.1>Sweep Low Hz
slider5:20000<0.1,20000,0.1>Sweep High Hz
slider6:5<1,120,0.1>Period sec (Sweep/Burst/Impulse)
slider7:0<0,1,1>Init Trigger

@init
phase=0; sweep_t=0; imp_t=100000; burst_t=0; warble_lfo=0;
b0=b1=b2=b3=b4=b5=b6=0;
oct_x1=oct_x2=oct_y1=oct_y2=0;
last_t=slider2; last_out=0; fade_from=0; fade_pos=0; fade_len=max(2,floor(srate*0.01));

@slider
_f=slider1; _t=slider2; _v=10^(slider3/20);
_sl=slider4; _sh=slider5; _sd=slider6;
_t!=last_t ? (
  fade_from=last_out; fade_pos=0; last_t=_t;
);
// Reset signal timers on channel activation or type change
_t==4 ? (imp_t=100000;);
_t==7 ? (burst_t=0;);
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
  warble_lfo+=5*$pi*2/srate; warble_lfo>$pi*2?warble_lfo-=$pi*2;
  wf=_f*exp(sin(warble_lfo)*0.05776);
  phase+=wf*$pi*2/srate; phase>$pi*2?phase-=$pi*2;
  s=sin(phase)*_v;
):_t==7?(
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
fade_pos<fade_len ? (
  s=fade_from*(1-fade_pos/(fade_len-1))+s*(fade_pos/(fade_len-1));
  fade_pos+=1;
);
last_out=s;
spl0=spl1=s;
]]

-----------------------------------------------------------------------
-- STATE
-----------------------------------------------------------------------
local active_channels = {}
local sig_type      = 0           -- JSFX types: 0=sine 1=pink 2=sweep 3=white 4=impulse 5=square 6=warble 7=burst 8=oct-band
local cur_freq      = DEF_FREQ
local cur_vol_db    = DEF_VOL_DB
local auto_scan     = false
local auto_timer    = 0.0
local auto_ch_idx   = 1
local setup_done    = false
local prev_mouse    = 0
local last_t        = reaper.time_precise()
local num_hw_outs   = nil          -- detected hardware output channel count (nil = not yet checked)

-----------------------------------------------------------------------
-- LAYOUT
-----------------------------------------------------------------------
local WIN_W, WIN_H  = 622, 660
local COLS, ROWS    = 8, 8
local GX, GY        = 10, 270    -- grid origin x, y
local BW, BH, BP    = 72, 38, 3  -- button width, height, padding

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
local function find_track(ch)
  local name = PREFIX..string.format("%02d",ch)
  for i=0,reaper.CountTracks(0)-1 do
    local t = reaper.GetTrack(0,i)
    local _,n = reaper.GetSetMediaTrackInfo_String(t,"P_NAME","",false)
    if n == name then return t end
  end
end

-- Write the JSFX file to Reaper's Effects/pyTREMOR folder.
-- Returns (abs_path, relative_name) so setup_tracks() can try loading the FX
-- multiple ways -- a fresh install may not have re-scanned the Effects folder
-- yet, so the relative "pyTREMOR/speaker_test_gen" name can fail right after
-- the file is written even though the absolute path works (or vice versa).
local function write_jsfx()
  local dir  = reaper.GetResourcePath().."/Effects/pyTREMOR"
  local path = dir.."/speaker_test_gen.jsfx"
  reaper.RecursiveCreateDirectory(dir, 0)  -- native, cross-platform (no shell dependency)
  local f = io.open(path,"w")
  if not f then
    reaper.ShowMessageBox(
      "Could not write JSFX file to:\n"..path..
      "\n\nCheck folder permissions.", "Setup Error", 0)
    return nil
  end
  f:write(JSFX_CONTENT); f:close()
  return path, "pyTREMOR/speaker_test_gen"
end

-- Count actual hardware output channels available on the current audio device
local function count_hw_outputs()
  local n = 0
  for i=0,255 do
    local name = reaper.GetOutputChannelName(i)
    if name == nil or name == "" then break end
    n = i+1
  end
  return n
end

-- Create 64 tracks with hardware output routing and test signal FX
local function setup_tracks()
  local jsfx_path, jsfx_relname = write_jsfx()
  if not jsfx_path then return end  -- write_jsfx already showed an error

  num_hw_outs = count_hw_outputs()
  if num_hw_outs > 0 and num_hw_outs < NUM_CH then
    reaper.ShowMessageBox(
      string.format(
        "This audio device only exposes %d hardware output channel(s), but %d test tracks will be created.\n\n"..
        "Channels above %d will not produce audible sound until more outputs are added.",
        num_hw_outs, NUM_CH, num_hw_outs),
      "Limited Hardware Outputs", 0)
  end

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)

  local fx_failures = 0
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
    -- Try the relative resource name first (normal path), then fall back to
    -- absolute path variants in case the Effects folder hasn't been re-scanned
    -- yet (e.g. first run on a freshly deployed machine).
    local fxidx = reaper.TrackFX_AddByName(track, jsfx_relname, false, -1)
    if fxidx < 0 then fxidx = reaper.TrackFX_AddByName(track, jsfx_path, false, -1) end
    if fxidx < 0 then
      local path_noext = jsfx_path:gsub("%.jsfx$", "")
      fxidx = reaper.TrackFX_AddByName(track, path_noext, false, -1)
    end
    if fxidx < 0 then fx_failures = fx_failures + 1 end
  end

  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock("Setup 64-Ch Speaker Test Tracks",-1)
  reaper.TrackList_AdjustWindows(false)
  setup_done = true

  if fx_failures > 0 then
    reaper.ShowMessageBox(
      string.format("%d of %d tracks failed to load the test-signal FX.\n\n"..
        "Try running SETUP TRACKS again, or restart REAPER once and retry.",
        fx_failures, NUM_CH),
      "FX Load Warning", 0)
  end
end

-- Push current params to the FX on a channel track
local function apply_fx_params(ch)
  local track = find_track(ch)
  if not track then return end
  if reaper.TrackFX_GetNumParams(track,0) < 6 then return end
  -- TrackFX_SetParamNormalized expects 0–1 for each slider's min–max range
  local R = 20000 - 0.1
  reaper.TrackFX_SetParamNormalized(track,0,0, (cur_freq  - 0.1) / R)  -- freq 0.1–20000
  reaper.TrackFX_SetParamNormalized(track,0,1, sig_type           / 8) -- type 0–8
  reaper.TrackFX_SetParamNormalized(track,0,2, (cur_vol_db + 60) / 60)-- vol -60–0
  reaper.TrackFX_SetParamNormalized(track,0,3, (SWEEP_LO  - 0.1) / R) -- swp lo 0.1–20000
  reaper.TrackFX_SetParamNormalized(track,0,4, (SWEEP_HI  - 0.1) / R) -- swp hi 0.1–20000
  reaper.TrackFX_SetParamNormalized(track,0,5, (SWEEP_TIME - 1)  / 119)-- swp dur (1–120s)
  -- Toggle slider7 to guarantee @slider fires (resets imp_t/burst_t timers)
  if reaper.TrackFX_GetNumParams(track,0) >= 7 then
    local trig = reaper.TrackFX_GetParamNormalized(track,0,6)
    reaper.TrackFX_SetParamNormalized(track,0,6, trig > 0.5 and 0.0 or 1.0)
  end
end

local function apply_active_fx_params()
  for ch=1,NUM_CH do
    if active_channels[ch] then apply_fx_params(ch) end
  end
end

local function set_ch_active(ch, on)
  local track = find_track(ch)
  if not track then
    active_channels[ch] = nil
    return
  end
  active_channels[ch] = on or nil
  if on then apply_fx_params(ch) end
  reaper.SetMediaTrackInfo_Value(track, "B_MUTE",   on and 0 or 1)
  reaper.SetMediaTrackInfo_Value(track, "I_RECARM", on and 1 or 0)
  reaper.SetMediaTrackInfo_Value(track, "I_RECMON", on and 1 or 0)
end

-- Mute all test tracks, disarm monitoring, stop auto-scan
local function stop_all()
  active_channels = {}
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

local function active_channel_count()
  local count = 0
  for ch=1,NUM_CH do
    if active_channels[ch] then count = count + 1 end
  end
  return count
end

local function check_setup()
  setup_done = (find_track(1) ~= nil)
end

local function delete_tracks()
  active_channels = {}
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
  setup_done = false
end

-----------------------------------------------------------------------
-- MAIN LOOP
-----------------------------------------------------------------------
local function main_frame()
  local now = reaper.time_precise()
  local dt  = math.min(now - last_t, 0.1)  -- cap delta to avoid jumps
  last_t    = now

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
  local active_count = active_channel_count()
  local st = active_count > 0 and string.format("Active: %d channel(s)",active_count) or "Idle"
  if auto_scan then
    st = st..string.format("  |  Auto-scan: CH %02d  (%.1f / %.1fs)",
                           auto_ch_idx, auto_timer, AUTO_INTERVAL)
  end
  st = st.."  |  Transport: "..(playing and "playing" or "stopped (not required)")
  C(active_count > 0 and 0.3 or 0.45, active_count > 0 and 0.9 or 0.6, 0.35)
  gfx.x=8; gfx.y=84; gfx.drawstr(st)

  -- ---- Controls row 1 (y=106): Setup / Delete ----
  local ry = 106
  gfx.setfont(1,"Arial",12)

  if Btn(8,ry,108,26,setup_done and "RE-SETUP" or "SETUP TRACKS",false,click) then
    setup_tracks()
  end

  -- Delete all SPK tracks (right-aligned)
  if setup_done then
    if BtnD(514,ry,100,26,"DEL TRACKS",click) then
      delete_tracks()
    end
  end

  -- ---- Controls row 2 (y=136): Signal type selector (9 types) ----
  ry = 136
  gfx.setfont(1,"Arial",11)
  local SIG_TYPES = {
    {0,"Sine"},{5,"Square"},{6,"Warble"},{7,"Burst"},{4,"Impulse"},
    {1,"Pink"},{3,"White"},{8,"Oct-Band"},{2,"Sweep"}
  }
  for i,s in ipairs(SIG_TYPES) do
    if Btn(8+(i-1)*68,ry,67,26,s[2], sig_type==s[1], click) then
      sig_type = s[1]
      apply_active_fx_params()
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
    apply_active_fx_params()
  end
  C(0.15,0.15,0.20); FR(64,ry,76,20)
  C(0.55,0.90,0.55); gfx.setfont(1,"Arial",11)
  local freq_disp = cur_freq<10 and string.format("%.1f Hz",cur_freq) or string.format("%.0f Hz",cur_freq)
  TC(64,ry,76,20,freq_disp)
  if Btn(142,ry,18,20,"+",false,click) then
    cur_freq = math.min(20000, cur_freq < 1 and cur_freq+0.1 or cur_freq*1.25)
    cur_freq = math.floor(cur_freq*10+0.5)/10
    apply_active_fx_params()
  end

  -- Period / repeat time control (Sweep duration / Impulse repeat / Burst cycle)
  C(0.55,0.55,0.60); gfx.setfont(1,"Arial",10)
  gfx.x=183; gfx.y=ry+4; gfx.drawstr("Period:")
  if Btn(233,ry,18,20,"-",false,click) then
    local step = SWEEP_TIME <= 2.0 and 0.5 or (SWEEP_TIME <= 10.0 and 1.0 or 5.0)
    SWEEP_TIME = math.max(1.0, SWEEP_TIME - step)
    apply_active_fx_params()
  end
  C(0.15,0.15,0.20); FR(253,ry,68,20)
  C(0.55,0.82,0.92); gfx.setfont(1,"Arial",11)
  local period_disp = SWEEP_TIME < 10 and string.format("%.1f s",SWEEP_TIME) or string.format("%.0f s",SWEEP_TIME)
  TC(253,ry,68,20,period_disp)
  if Btn(323,ry,18,20,"+",false,click) then
    local step = SWEEP_TIME < 2.0 and 0.5 or (SWEEP_TIME < 10.0 and 1.0 or 5.0)
    SWEEP_TIME = math.min(120.0, SWEEP_TIME + step)
    apply_active_fx_params()
  end

  -- Volume control
  C(0.55,0.55,0.60); gfx.setfont(1,"Arial",10)
  gfx.x=500; gfx.y=ry+4; gfx.drawstr("Vol:")
  if Btn(522,ry,18,20,"-",false,click) then
    cur_vol_db = math.max(-60, cur_vol_db-3)
    apply_active_fx_params()
  end
  C(0.15,0.15,0.20); FR(542,ry,56,20)
  C(0.92,0.80,0.45); gfx.setfont(1,"Arial",11)
  TC(542,ry,56,20,string.format("%.0f dB",cur_vol_db))
  if Btn(600,ry,18,20,"+",false,click) then
    cur_vol_db = math.min(0, cur_vol_db+3)
    apply_active_fx_params()
  end

  -- ---- Controls row 4 (y=190): Frequency presets ----
  ry = 190
  gfx.setfont(1,"Arial",10)
  local presets = {
    {0.1,"0.1Hz"},{0.5,"0.5Hz"},{1,"1Hz"},{5,"5Hz"},{10,"10Hz"},{15,"15Hz"},{20,"20Hz"},
    {40,"40Hz"},{100,"100Hz"},{440,"440Hz"},{1000,"1kHz"},{10000,"10kHz"},{20000,"20kHz"}
  }
  for i,p in ipairs(presets) do
    if Btn(8+(i-1)*47,ry,43,20,p[2], cur_freq==p[1], click) then
      cur_freq = p[1]
      apply_active_fx_params()
    end
  end

  -- ---- Waveform visualization ----
  local vx, vy, vw, vh = 8, 214, WIN_W-16, 50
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
    local cycles = 1 + 7 * math.log(math.max(cur_freq,0.1)/0.1) / math.log(20000/0.1)
    local scroll  = now * 2.5
    local py = mid - math.sin(scroll) * amp
    for px=1,vw-1 do
      local ny = mid - math.sin(px/vw * cycles * math.pi*2 + scroll) * amp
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
    local cycles = 1 + 5 * math.log(math.max(cur_freq,0.1)/0.1) / math.log(20000/0.1)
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
    -- Warble: sine with LFO ±1 semitone wobble on cycle density
    local cycles_base = 1 + 7 * math.log(math.max(cur_freq,0.1)/0.1) / math.log(20000/0.1)
    local wobble = 1.0 + 0.06 * math.sin(now * 5 * math.pi * 2)
    local scroll  = now * 2.5
    local py = mid - math.sin(scroll) * amp
    for px=1,vw-1 do
      local ny = mid - math.sin(px/vw * cycles_base * wobble * math.pi*2 + scroll) * amp
      gfx.line(vx+px-1, py, vx+px, ny, 1)
      py = ny
    end

  elseif sig_type == 7 then
    -- Burst: sine with periodic gaps (30% on, 70% off)
    local cycles = 1 + 7 * math.log(math.max(cur_freq,0.1)/0.1) / math.log(20000/0.1)
    local scroll = now * 2.5
    local burst_period = vw / 2.5
    local boff = math.fmod(now, SWEEP_TIME) / SWEEP_TIME * burst_period
    local py = nil
    for px=0,vw-1 do
      local pos = math.fmod(px + boff, burst_period) / burst_period
      if pos < 0.32 then
        local ny = mid - math.sin(px/vw * cycles * math.pi*2 + scroll) * amp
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
    local lo_x = vx + vw * math.log(math.max(cur_freq*0.707,0.1)/0.1) / math.log(20000/0.1)
    local hi_x = vx + vw * math.log(math.min(cur_freq*1.414,20000)/0.1) / math.log(20000/0.1)
    C(0.10,0.50,0.22)
    gfx.line(lo_x, vy+2, lo_x, vy+vh-2, 1)
    gfx.line(hi_x, vy+2, hi_x, vy+vh-2, 1)
    C(0.20,0.85,0.40)
  end

  -- Centered label
  C(0.18,0.60,0.28); gfx.setfont(1,"Arial",9)
  local viz_lbl =
    sig_type==0 and string.format("SINE  %.1f Hz",cur_freq) or
    sig_type==1 and "PINK NOISE" or
    sig_type==2 and string.format("LOG SWEEP  %.1f – %.0f Hz  (%.0fs)",SWEEP_LO,SWEEP_HI,SWEEP_TIME) or
    sig_type==3 and "WHITE NOISE" or
    sig_type==4 and string.format("IMPULSE  (%.0fs repeat)",SWEEP_TIME) or
    sig_type==5 and string.format("SQUARE  %.1f Hz",cur_freq) or
    sig_type==6 and string.format("WARBLE  %.1f Hz  ±1 semitone",cur_freq) or
    sig_type==7 and string.format("BURST  %.1f Hz  (%.0fs cycle)",cur_freq,SWEEP_TIME) or
    string.format("OCT-BAND PINK  %.0f Hz  (±½ oct)",cur_freq)
  local lw,_ = gfx.measurestr(viz_lbl)
  gfx.x=vx+(vw-lw)/2; gfx.y=vy+vh-13; gfx.drawstr(viz_lbl)

  -- ---- Channel grid ----
  gfx.setfont(1,"Arial",11)
  for ch=1,NUM_CH do
    local c  = (ch-1) % COLS
    local r  = math.floor((ch-1) / COLS)
    local bx = GX + c*(BW+BP)
    local by = GY + r*(BH+BP)
    if Btn(bx,by,BW,BH,string.format("CH %02d",ch), active_channels[ch], click) then
      auto_scan = false
      set_ch_active(ch, not active_channels[ch])
    end
  end

  -- ---- Bottom row ----
  local bot = GY + ROWS*(BH+BP) + 6
  gfx.setfont(1,"Arial",12)

  if Btn(GX,bot,100,28,"STOP ALL",false,click) then
    stop_all()
  end

  if Btn(GX+108,bot,120,28, auto_scan and "AUTO: ON" or "AUTO SCAN", auto_scan, click) then
    if auto_scan then
      stop_all()
    else
      stop_all()
      auto_scan = true
      auto_ch_idx=1; auto_timer=0
      set_ch_active(1,true)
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

  -- Help text
  C(0.35,0.35,0.42); gfx.setfont(1,"Arial",10)
  gfx.x=GX+340; gfx.y=bot+10
  gfx.drawstr("Toggle channels independently. Multiple may play. ESC = stop all.")

  -- ---- Auto-scan logic ----
  if auto_scan then
    auto_timer = auto_timer + dt
    if auto_timer >= AUTO_INTERVAL then
      auto_timer   = 0
      set_ch_active(auto_ch_idx,false)
      auto_ch_idx  = (auto_ch_idx % NUM_CH) + 1
      set_ch_active(auto_ch_idx,true)
    end
  end

  -- ---- Keyboard shortcuts ----
  gfx.update()
  local char = gfx.getchar()
  if char == -1 then stop_all(); return false end  -- window closed: stop deferring
  if char == 27 or char == 32 then stop_all() end  -- ESC or Space = stop
  return true
end

-- Fail-safe wrapper: if anything in main_frame() errors mid-frame, mute all
-- channels immediately instead of leaving a speaker/sub stuck driven with
-- signal (critical for unattended/remote-controlled operation).
local function main()
  local ok, keep_going = pcall(main_frame)
  if not ok then
    -- keep_going holds the error message here
    stop_all()
    reaper.ShowConsoleMsg("SpeakerTest error (all channels muted): "..tostring(keep_going).."\n")
    keep_going = true  -- stay alive in a muted/safe state rather than hanging
  end
  if keep_going ~= false then
    reaper.defer(main)
  end
end

-----------------------------------------------------------------------
-- INIT
-----------------------------------------------------------------------
check_setup()
reaper.atexit(stop_all)  -- safety net: mute all outputs if the script exits unexpectedly
gfx.init("STONESPEAKERS — 64Ch Test Generator", WIN_W, WIN_H, 0, 80, 80)
gfx.setfont(1,"Arial",12)
main()
