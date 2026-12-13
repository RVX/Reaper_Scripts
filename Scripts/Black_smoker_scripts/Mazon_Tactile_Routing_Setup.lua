-- Mazon_Tactile_Routing_Setup.lua
-- Builds an IEM MultiEncoder-style layout for Mazon_Tactile_2D_Panner.jsfx:
--   * Parent track "Tactile Panner" (only the channels it needs, no master send) with the panner FX
--   * Child tracks "Tactile Src n" that feed panner inputs 1..n
--   * Hardware output sends: track channel k -> soundcard out k (1:1),
--     so panner "OUT k" is exactly soundcard output k
--   * Optional stereo preview pair (e.g. outs 1/2 for headphones)
-- If the selected track already contains the panner, only its parameters and
-- hardware sends are rebuilt (child tracks are left alone).

local FX_FILE = "JS:mazon_effects/Mazon_Tactile_2D_Panner.jsfx"
local FX_DESC = "Tactile 2D Panner"

-- Panner parameter indices (slider number - 1)
local P_NUM_SRCS   = 20
local P_COLS       = 21
local P_ROWS       = 22
local P_OUT_OFFSET = 26
local P_MAP_MODE   = 29
local P_MON_MODE   = 34
local P_MON_OUT    = 35

local function msg(s) reaper.ShowMessageBox(s, "Tactile Routing Setup", 0) end

local function find_panner(tr)
  for i = 0, reaper.TrackFX_GetCount(tr) - 1 do
    local _, name = reaper.TrackFX_GetFXName(tr, i, "")
    if name:find("Tactile 2D Panner", 1, true) or name:find("Tactile_2D_Panner", 1, true) then
      return i
    end
  end
  return -1
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

local hw_outs = reaper.GetNumAudioOutputs()
if hw_outs < 1 then hw_outs = 64 end

local sel = reaper.GetSelectedTrack(0, 0)
local existing_fx = sel and find_panner(sel) or -1
local rebuild = existing_fx >= 0

local def_cols, def_rows, def_srcs = 4, 2, 2
if rebuild then
  def_srcs = math.floor(reaper.TrackFX_GetParam(sel, existing_fx, P_NUM_SRCS) + 0.5)
  def_cols = math.floor(reaper.TrackFX_GetParam(sel, existing_fx, P_COLS) + 0.5)
  def_rows = math.floor(reaper.TrackFX_GetParam(sel, existing_fx, P_ROWS) + 0.5)
end

local ok, csv = reaper.GetUserInputs(
  rebuild and "Tactile routing (rebuild selected panner)" or "Tactile routing setup", 5,
  "Sources (1-4),Grid columns (2-64),Grid rows (1-64),First speaker soundcard out,Preview L out (0 = none),extrawidth=80",
  string.format("%d,%d,%d,3,1", def_srcs, def_cols, def_rows))
if not ok then return end

local f = {}
for v in (csv .. ","):gmatch("([^,]*),") do f[#f + 1] = tonumber(v) end
local n_src  = clamp(math.floor(f[1] or 2), 1, 4)
local cols   = clamp(math.floor(f[2] or 4), 2, 64)
local rows   = clamp(math.floor(f[3] or 2), 1, 64)
local first  = clamp(math.floor(f[4] or 3), 1, 64)
local prev_l = clamp(math.floor(f[5] or 0), 0, 63)

local n_spk = math.min(cols * rows, 64)
local last = first + n_spk - 1
local warnings = {}

if last > 64 then
  warnings[#warnings + 1] = string.format(
    "Speakers %d..%d exceed 64 panner outputs; only outs %d..64 are used.", first, last, first)
  last = 64
end
if last > hw_outs then
  warnings[#warnings + 1] = string.format(
    "Your soundcard has %d outputs; sends above out %d were skipped.", hw_outs, hw_outs)
end
if prev_l > 0 and prev_l + 1 >= first and prev_l <= last then
  warnings[#warnings + 1] = string.format(
    "Preview outs %d/%d overlap speaker outs %d..%d.", prev_l, prev_l + 1, first, last)
end

reaper.Undo_BeginBlock()
reaper.PreventUIRefresh(1)

local parent, fx
if rebuild then
  parent, fx = sel, existing_fx
else
  local idx = reaper.CountTracks(0)
  reaper.InsertTrackAtIndex(idx, true)
  parent = reaper.GetTrack(0, idx)
  reaper.GetSetMediaTrackInfo_String(parent, "P_NAME", "Tactile Panner", true)
  fx = reaper.TrackFX_AddByName(parent, FX_FILE, false, -1)
  if fx < 0 then fx = reaper.TrackFX_AddByName(parent, FX_DESC, false, -1) end
  if fx < 0 then
    reaper.DeleteTrack(parent)
    reaper.PreventUIRefresh(-1)
    reaper.Undo_EndBlock("Tactile routing setup (failed)", -1)
    msg("Could not load the panner FX.\nCheck that Effects\\mazon_effects\\Mazon_Tactile_2D_Panner.jsfx exists.")
    return
  end
end

-- Only as many track channels as the layout uses (4 inputs, speakers, preview), even count.
local n_ch = math.max(4, last, prev_l > 0 and prev_l + 1 or 0)
reaper.SetMediaTrackInfo_Value(parent, "I_NCHAN", math.min(64, n_ch + n_ch % 2))
reaper.SetMediaTrackInfo_Value(parent, "B_MAINSEND", 0)

reaper.TrackFX_SetParam(parent, fx, P_NUM_SRCS, n_src)
reaper.TrackFX_SetParam(parent, fx, P_COLS, cols)
reaper.TrackFX_SetParam(parent, fx, P_ROWS, rows)
reaper.TrackFX_SetParam(parent, fx, P_OUT_OFFSET, first - 1)
reaper.TrackFX_SetParam(parent, fx, P_MAP_MODE, 0)
reaper.TrackFX_SetParam(parent, fx, P_MON_MODE, prev_l > 0 and 1 or 0)
if prev_l > 0 then reaper.TrackFX_SetParam(parent, fx, P_MON_OUT, prev_l - 1) end

-- Hardware sends: remove old ones, then track ch k -> soundcard out k
for i = reaper.GetTrackNumSends(parent, 1) - 1, 0, -1 do
  reaper.RemoveTrackSend(parent, 1, i)
end
for k = first, math.min(last, hw_outs) do
  local s = reaper.CreateTrackSend(parent, nil)
  reaper.SetTrackSendInfo_Value(parent, 1, s, "I_SRCCHAN", (k - 1) | 1024)
  reaper.SetTrackSendInfo_Value(parent, 1, s, "I_DSTCHAN", k - 1)
end
if prev_l > 0 and prev_l + 1 <= hw_outs then
  local s = reaper.CreateTrackSend(parent, nil)
  reaper.SetTrackSendInfo_Value(parent, 1, s, "I_SRCCHAN", prev_l - 1)
  reaper.SetTrackSendInfo_Value(parent, 1, s, "I_DSTCHAN", prev_l - 1)
end

-- Source child tracks (IEM MultiEncoder style): each child's stereo output is
-- summed to mono and sent to parent channel n = panner Input n.
if not rebuild then
  local pidx = math.floor(reaper.GetMediaTrackInfo_Value(parent, "IP_TRACKNUMBER")) - 1
  reaper.SetMediaTrackInfo_Value(parent, "I_FOLDERDEPTH", 1)
  for s = 1, n_src do
    reaper.InsertTrackAtIndex(pidx + s, true)
    local ch = reaper.GetTrack(0, pidx + s)
    reaper.GetSetMediaTrackInfo_String(ch, "P_NAME", "Tactile Src " .. s, true)
    reaper.SetMediaTrackInfo_Value(ch, "B_MAINSEND", 0)
    local snd = reaper.CreateTrackSend(ch, parent)
    reaper.SetTrackSendInfo_Value(ch, 0, snd, "I_SRCCHAN", 0)
    reaper.SetTrackSendInfo_Value(ch, 0, snd, "I_DSTCHAN", (s - 1) | 1024)
    reaper.GetSetMediaTrackInfo_String(ch, "P_EXT:MazonTactile_Parent", reaper.GetTrackGUID(parent), true)
    reaper.GetSetMediaTrackInfo_String(ch, "P_EXT:MazonTactile_In", tostring(s), true)
    reaper.SetMediaTrackInfo_Value(ch, "I_FOLDERDEPTH", s == n_src and -1 or 0)
  end
end

reaper.PreventUIRefresh(-1)
reaper.TrackList_AdjustWindows(false)
reaper.Undo_EndBlock("Tactile routing setup", -1)

local summary = string.format(
  "Done.\n\nSpeakers 1..%d -> soundcard outs %d..%d\nSources: %d%s\n%s",
  last - first + 1, first, last, n_src,
  rebuild and " (existing child tracks kept)" or " child tracks created",
  prev_l > 0 and string.format("Preview: outs %d/%d", prev_l, prev_l + 1) or "Preview: off")
if #warnings > 0 then summary = summary .. "\n\nWarnings:\n- " .. table.concat(warnings, "\n- ") end
msg(summary)
