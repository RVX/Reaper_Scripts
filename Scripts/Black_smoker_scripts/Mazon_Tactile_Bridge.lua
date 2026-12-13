-- Mazon_Tactile_Bridge.lua
-- Background helper for Mazon_Tactile_2D_Panner.jsfx. Start it once (it stays running,
-- its action shows as "on"); run it again to stop it. It listens for the buttons in
-- the panner's ROUTING tab and does what a JSFX is not allowed to do itself:
--   APPLY TO SOUNDCARD : hardware sends, track channel n -> soundcard out n
--   SRC TRACKS         : IEM-style child tracks feeding the panner inputs
--   EXPORT / IMPORT    : speaker layouts as .json files
--   LAYOUT menu        : save / load 8 user speaker-layout presets
--                        (Data/MazonTactile_Layouts/UserPresets/slotN.json)
--   ? > OPEN FULL GUIDE: renders Mazon_Tactile_2D_Panner.md to HTML and opens it in the browser
-- While running it also keeps source child tracks coloured (and, if they still
-- have their automatic "Tactile Src n" name, named) after the source they feed.

local GMEM_NAME   = "MazonTactile"
local P_NUM_SRCS  = 20
local P_COLS      = 21
local P_ROWS      = 22
local P_ORDER     = 25
local P_OFFSET    = 26
local P_MAP_MODE  = 29
local P_SRC1_IN   = 30
local P_MON_MODE  = 34
local P_MON_OUT   = 35
local P_TOKEN     = 36
local MAP_BASE    = 100
local MAX_NODES   = 4096
local TRIM_BASE   = MAX_NODES + 200
local LAYOUT_DIR  = reaper.GetResourcePath() .. "/Data/MazonTactile_Layouts"
local USER_DIR    = LAYOUT_DIR .. "/UserPresets"
local SRC_COLORS  = { 0x00E5FF, 0xFFAB00, 0xFF4081, 0x76FF03 }
local UNUSED_GREY = 0x5A6270
local EXT_PARENT  = "P_EXT:MazonTactile_Parent"
local EXT_INPUT   = "P_EXT:MazonTactile_In"

local function msg(s) reaper.ShowMessageBox(s, "Mazon Tactile Bridge", 0) end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function int(v) return math.floor((tonumber(v) or 0) + 0.5) end
local function g(i) return reaper.gmem_read(i) end
local function gw(i, v) reaper.gmem_write(i, v) end

---------------------------------------------------------------- JSON
local function json_decode(str)
  local pos = 1
  local function ws() pos = str:find("[^ \t\r\n]", pos) or #str + 1 end
  local function err(m) error(string.format("JSON error at char %d: %s", pos, m), 0) end
  local value
  local function str_lit()
    local out, i = {}, pos + 1
    while true do
      local c = str:sub(i, i)
      if c == "" then err("unterminated string") end
      if c == '"' then pos = i + 1; return table.concat(out) end
      if c == "\\" then
        local e = str:sub(i + 1, i + 1)
        local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" }
        if e == "u" then
          out[#out + 1] = utf8.char(tonumber(str:sub(i + 2, i + 5), 16) or 63); i = i + 6
        else
          out[#out + 1] = map[e] or e; i = i + 2
        end
      else
        out[#out + 1] = c; i = i + 1
      end
    end
  end
  function value()
    ws()
    local c = str:sub(pos, pos)
    if c == "{" then
      local t = {}; pos = pos + 1; ws()
      if str:sub(pos, pos) == "}" then pos = pos + 1; return t end
      while true do
        ws(); if str:sub(pos, pos) ~= '"' then err("expected key") end
        local k = str_lit(); ws()
        if str:sub(pos, pos) ~= ":" then err("expected ':'") end
        pos = pos + 1; t[k] = value(); ws()
        local d = str:sub(pos, pos); pos = pos + 1
        if d == "}" then return t end
        if d ~= "," then err("expected ',' or '}'") end
      end
    elseif c == "[" then
      local t = {}; pos = pos + 1; ws()
      if str:sub(pos, pos) == "]" then pos = pos + 1; return t end
      while true do
        t[#t + 1] = value(); ws()
        local d = str:sub(pos, pos); pos = pos + 1
        if d == "]" then return t end
        if d ~= "," then err("expected ',' or ']'") end
      end
    elseif c == '"' then return str_lit()
    elseif str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local num = str:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
      if not num or num == "" then err("unexpected '" .. c .. "'") end
      pos = pos + #num; return tonumber(num)
    end
  end
  local ok, res = pcall(value)
  if not ok then return nil, res end
  return res
end

local function jstr(s)
  return '"' .. tostring(s):gsub('[%c"\\]', function(c)
    return ({ ['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' })[c]
      or string.format("\\u%04x", c:byte())
  end) .. '"'
end

---------------------------------------------------------------- Panner lookup
local function is_panner(tr, fx)
  local _, name = reaper.TrackFX_GetFXName(tr, fx, "")
  return name:find("Tactile 2D Panner", 1, true) or name:find("Tactile_2D_Panner", 1, true)
end

-- Finds the instance whose request-token slider matches; falls back to the only
-- panner in the project if the token can't be read.
local function find_requester(token)
  local all = {}
  for t = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, t)
    for fx = 0, reaper.TrackFX_GetCount(tr) - 1 do
      if is_panner(tr, fx) then
        all[#all + 1] = { tr, fx }
        if math.abs(reaper.TrackFX_GetParam(tr, fx, P_TOKEN) - token) < 0.5 then return tr, fx end
      end
    end
  end
  if #all == 1 then return all[1][1], all[1][2] end
end

local function track_name(tr)
  local _, name = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
  if name == "" then name = "Track " .. int(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) end
  return name
end

-- Channels the panner track needs: its 4 inputs plus the highest output in use
-- (speakers and stereo preview), rounded up to an even count. Never shrinks a
-- track that already has more channels, since other FX may rely on them.
local function needed_channels()
  local top = 4
  for i = 0, clamp(int(g(10)), 0, MAX_NODES) - 1 do
    local k = int(g(MAP_BASE + i))
    if k >= 0 and k < 64 then top = math.max(top, k + 1) end
  end
  if g(14) >= 0.5 then top = math.max(top, clamp(int(g(15)), 0, 62) + 2) end
  return math.min(64, top + top % 2)
end

local function ensure_channels(tr)
  local need = needed_channels()
  if reaper.GetMediaTrackInfo_Value(tr, "I_NCHAN") < need then
    reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", need)
  end
end

---------------------------------------------------------------- Commands
-- Each returns code (1 ok, 0 cancelled, -2 error), count1, count2

local function cmd_apply(tr)
  local hw_outs = reaper.GetNumAudioOutputs()
  local used, list = {}, {}
  local function add(k) if k >= 0 and k < 64 and not used[k] then used[k] = true; list[#list + 1] = k end end
  for i = 0, clamp(int(g(10)), 0, MAX_NODES) - 1 do add(int(g(MAP_BASE + i))) end
  if g(14) >= 0.5 then add(int(g(15))); add(int(g(15)) + 1) end
  table.sort(list)

  reaper.Undo_BeginBlock()
  -- Size the track to the layout (e.g. 2x2 grid from out 3 + preview 1/2 -> 6 channels).
  reaper.SetMediaTrackInfo_Value(tr, "I_NCHAN", needed_channels())
  -- The panner's outputs go straight to the soundcard; a master send would double outs 1/2.
  reaper.SetMediaTrackInfo_Value(tr, "B_MAINSEND", 0)
  for i = reaper.GetTrackNumSends(tr, 1) - 1, 0, -1 do reaper.RemoveTrackSend(tr, 1, i) end
  local made, skipped = 0, 0
  for _, k in ipairs(list) do
    if k < hw_outs then
      local s = reaper.CreateTrackSend(tr, nil)
      reaper.SetTrackSendInfo_Value(tr, 1, s, "I_SRCCHAN", k | 1024)
      reaper.SetTrackSendInfo_Value(tr, 1, s, "I_DSTCHAN", k)
      made = made + 1
    else
      skipped = skipped + 1
    end
  end
  reaper.Undo_EndBlock("Tactile panner: apply soundcard sends", -1)
  if skipped > 0 then
    msg(string.format("%d output(s) are above your soundcard's %d outputs and were skipped.", skipped, hw_outs))
  end
  return 1, made, skipped
end

local function send_dest(t, i)
  local d = reaper.GetTrackSendInfo_Value(t, 0, i, "P_DESTTRACK")
  if type(d) == "userdata" then return d end
  if reaper.BR_GetMediaTrackSendInfo_Track then return reaper.BR_GetMediaTrackSendInfo_Track(t, 0, i, 1) end
end

-- Map: input channel (1..4) -> list of tracks feeding that panner track.
local function children_of(ptr, n_tracks)
  local guid = reaper.GetTrackGUID(ptr)
  local res = {}
  for ti = 0, n_tracks - 1 do
    local t = reaper.GetTrack(0, ti)
    if t ~= ptr then
      local in_ch
      for i = 0, reaper.GetTrackNumSends(t, 0) - 1 do
        if send_dest(t, i) == ptr then
          in_ch = (int(reaper.GetTrackSendInfo_Value(t, 0, i, "I_DSTCHAN")) & 1023) + 1
          break
        end
      end
      if not in_ch then
        local _, pg = reaper.GetSetMediaTrackInfo_String(t, EXT_PARENT, "", false)
        if pg == guid then
          local _, v = reaper.GetSetMediaTrackInfo_String(t, EXT_INPUT, "", false)
          in_ch = tonumber(v)
        end
      end
      if in_ch and in_ch >= 1 and in_ch <= 4 then res[#res + 1] = { t = t, ch = in_ch } end
    end
  end
  return res
end

-- Index of the last track inside the folder whose parent is at pidx (pidx if empty / not a folder).
local function folder_last(pidx)
  if int(reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, pidx), "I_FOLDERDEPTH")) ~= 1 then return pidx end
  local level, i, n = 1, pidx, reaper.CountTracks(0)
  while level > 0 and i < n - 1 do
    i = i + 1
    level = level + int(reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_FOLDERDEPTH"))
  end
  return i
end

-- Puts the source tracks inside the panner's folder in source order (Src 1 above Src 2...),
-- keeping the slots they occupy. Skipped when the folder holds sub-folders. Returns moves made.
local function sort_children(tr, pidx, n_src)
  if not reaper.ReorderSelectedTracks then return 0 end
  local lc = folder_last(pidx)
  if lc <= pidx + 1 then return 0 end
  for i = pidx + 1, lc - 1 do
    if int(reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_FOLDERDEPTH")) ~= 0 then return 0 end
  end

  local src_of_in = {}
  for s = n_src, 1, -1 do src_of_in[clamp(int(g(16 + s - 1)), 1, 4)] = s end
  local items = {}
  for _, c in ipairs(children_of(tr, reaper.CountTracks(0))) do
    local pos = int(reaper.GetMediaTrackInfo_Value(c.t, "IP_TRACKNUMBER")) - 1
    if pos > pidx and pos <= lc then
      items[#items + 1] = { t = c.t, pos = pos, key = src_of_in[c.ch] or (10 + c.ch) }
    end
  end
  local slots = {}
  for i, it in ipairs(items) do slots[i] = it.pos end
  table.sort(slots)
  table.sort(items, function(a, b) if a.key ~= b.key then return a.key < b.key end return a.pos < b.pos end)
  local sorted = true
  for i, it in ipairs(items) do if it.pos ~= slots[i] then sorted = false end end
  if sorted then return 0 end

  local close = int(reaper.GetMediaTrackInfo_Value(reaper.GetTrack(0, lc), "I_FOLDERDEPTH"))
  reaper.SetMediaTrackInfo_Value(reaper.GetTrack(0, lc), "I_FOLDERDEPTH", 0)
  local sel = {}
  for i = 0, reaper.CountSelectedTracks(0) - 1 do sel[#sel + 1] = reaper.GetSelectedTrack(0, i) end

  local moved = 0
  for k, it in ipairs(items) do
    local cur = int(reaper.GetMediaTrackInfo_Value(it.t, "IP_TRACKNUMBER")) - 1
    if cur ~= slots[k] then
      reaper.SetOnlyTrackSelected(it.t)
      reaper.ReorderSelectedTracks(cur > slots[k] and slots[k] or slots[k] + 1, 0)
      moved = moved + 1
    end
  end

  -- Re-assert the folder shape: flat children, the last one closes the folder.
  for i = pidx + 1, lc do reaper.SetMediaTrackInfo_Value(reaper.GetTrack(0, i), "I_FOLDERDEPTH", 0) end
  reaper.SetMediaTrackInfo_Value(reaper.GetTrack(0, lc), "I_FOLDERDEPTH", close)
  for i = 0, reaper.CountTracks(0) - 1 do reaper.SetTrackSelected(reaper.GetTrack(0, i), false) end
  for _, t in ipairs(sel) do reaper.SetTrackSelected(t, true) end
  return moved
end

local function cmd_src_tracks(tr)
  local n_src = clamp(int(g(20)), 1, 4)
  local fed = {}
  for r = 0, reaper.GetTrackNumSends(tr, -1) - 1 do
    fed[int(reaper.GetTrackSendInfo_Value(tr, -1, r, "I_DSTCHAN")) & 1023] = true
  end

  local missing = {}
  for s = 1, n_src do
    local in_ch = clamp(int(g(16 + s - 1)), 1, 4) - 1
    if not fed[in_ch] then missing[#missing + 1] = { s = s, ch = in_ch }; fed[in_ch] = true end
  end

  reaper.Undo_BeginBlock()
  reaper.PreventUIRefresh(1)
  ensure_channels(tr)
  local pidx = int(reaper.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) - 1
  local depth = int(reaper.GetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH"))
  local opened = depth <= 0
  if opened then reaper.SetMediaTrackInfo_Value(tr, "I_FOLDERDEPTH", 1) end
  -- New children go after the folder's current last track, so Src 1, Src 2... stay in order.
  local first_new, close_depth
  if opened then
    first_new, close_depth = pidx + 1, depth - 1
  else
    local lc = folder_last(pidx)
    local lt = reaper.GetTrack(0, lc)
    close_depth = int(reaper.GetMediaTrackInfo_Value(lt, "I_FOLDERDEPTH"))
    if #missing > 0 then reaper.SetMediaTrackInfo_Value(lt, "I_FOLDERDEPTH", 0) end
    first_new = lc + 1
  end
  local last
  for i, m in ipairs(missing) do
    reaper.InsertTrackAtIndex(first_new + i - 1, true)
    local ch = reaper.GetTrack(0, first_new + i - 1)
    reaper.GetSetMediaTrackInfo_String(ch, "P_NAME", "Tactile Src " .. m.s, true)
    reaper.SetMediaTrackInfo_Value(ch, "I_FOLDERDEPTH", 0)
    reaper.SetMediaTrackInfo_Value(ch, "B_MAINSEND", 0)
    local snd = reaper.CreateTrackSend(ch, tr)
    reaper.SetTrackSendInfo_Value(ch, 0, snd, "I_SRCCHAN", 0)
    reaper.SetTrackSendInfo_Value(ch, 0, snd, "I_DSTCHAN", m.ch | 1024)
    reaper.GetSetMediaTrackInfo_String(ch, EXT_PARENT, reaper.GetTrackGUID(tr), true)
    reaper.GetSetMediaTrackInfo_String(ch, EXT_INPUT, tostring(m.ch + 1), true)
    last = ch
  end
  -- The last new child takes over closing the folder (and any enclosing folders).
  if last then reaper.SetMediaTrackInfo_Value(last, "I_FOLDERDEPTH", close_depth) end
  local moved = sort_children(tr, pidx, n_src)
  reaper.PreventUIRefresh(-1)
  reaper.TrackList_AdjustWindows(false)
  reaper.Undo_EndBlock("Tactile panner: create/sort source tracks", -1)
  return 1, #missing, moved
end

local function save_path(default_name)
  reaper.RecursiveCreateDirectory(LAYOUT_DIR, 0)
  local path
  if reaper.JS_Dialog_BrowseForSaveFile then
    local rv, f = reaper.JS_Dialog_BrowseForSaveFile("Export tactile layout", LAYOUT_DIR, default_name,
      "JSON layout (*.json)\0*.json\0\0")
    if rv ~= 1 then return nil end
    path = f
  else
    local ok, f = reaper.GetUserInputs("Export tactile layout", 1, "Save as,extrawidth=420",
      LAYOUT_DIR .. "/" .. default_name)
    if not ok or f == "" then return nil end
    path = f
  end
  if not path:lower():match("%.json$") then path = path .. ".json" end
  return path
end

-- Layout data shared by EXPORT and the user presets (format version 3).
-- Free layouts store X/Y in panner units: X -1..1 left->right, Y -1..1 back->front.
local function layout_json(name)
  local free = g(24) >= 0.5
  local cols, rows = int(g(11)), int(g(12))
  local n = free and clamp(int(g(25)), 1, 64) or clamp(int(g(10)), 0, MAX_NODES)

  local L = {}
  local function add(s) L[#L + 1] = s end
  add("{")
  add('  "Name": ' .. jstr(name) .. ",")
  add('  "Description": "Mazon Tactile 2D Panner speaker layout",')
  add('  "Format": "MazonTactileLayout",')
  add('  "Version": 3,')
  add('  "Layout": { "Type": ' .. (free and '"Free"' or '"Grid"') .. ', "Name": ' .. jstr(name) .. " },")
  add(string.format('  "Grid": { "Columns": %d, "Rows": %d },', cols, rows))
  add('  "MapMode": ' .. (g(13) >= 0.5 and '"Custom"' or '"Auto"') .. ",")
  add('  "AutoOrder": ' .. (g(21) >= 0.5 and '"Serpentine"' or '"Row-Major"') .. ",")
  add(string.format('  "AutoBaseOut": %d,', int(g(22)) + 1))
  add(string.format('  "ActiveSources": %d,', int(g(20))))
  add('  "Sources": [')
  for s = 1, 4 do
    add(string.format('    { "Source": %d, "Input": %d }%s', s, int(g(15 + s)), s < 4 and "," or ""))
  end
  add("  ],")
  add(string.format('  "Preview": { "Enabled": %s, "Left": %d, "Right": %d },',
    g(14) >= 0.5 and "true" or "false", int(g(15)) + 1, int(g(15)) + 2))
  add('  "Speakers": [')
  for i = 0, n - 1 do
    local sep = i < n - 1 and "," or ""
    if free then
      add(string.format('    { "Speaker": %d, "X": %.4f, "Y": %.4f, "Locked": %s, "Output": %d }%s',
        i + 1, g(4400 + i * 2), -g(4401 + i * 2), g(4540 + i) > 0 and "true" or "false",
        int(g(MAP_BASE + i)) + 1, sep))
    else
      add(string.format('    { "Speaker": %d, "Column": %d, "Row": %d, "Output": %d }%s',
        i + 1, i % cols + 1, i // cols + 1, int(g(MAP_BASE + i)) + 1, sep))
    end
  end
  add("  ],")
  -- Per physical output gain trim (dB), e.g. to compensate worn transducers.
  local trims = {}
  for k = 0, 63 do
    local db = g(TRIM_BASE + k)
    if math.abs(db) > 0.001 then trims[#trims + 1] = string.format('    { "Output": %d, "TrimDb": %.1f }', k + 1, db) end
  end
  add('  "OutputTrims": [')
  for i, s in ipairs(trims) do add(s .. (i < #trims and "," or "")) end
  add("  ]")
  add("}")
  return table.concat(L, "\n") .. "\n", n
end

local function write_file(path, text)
  local f = io.open(path, "w")
  if not f then msg("Could not write:\n" .. path); return false end
  f:write(text)
  f:close()
  return true
end

local function read_layout(path)
  local f = io.open(path, "r")
  if not f then return nil, "Could not open:\n" .. path end
  local text = f:read("a"); f:close()
  local d, jerr = json_decode(text)
  if type(d) ~= "table" then return nil, "Invalid JSON:\n" .. tostring(jerr) end
  local free = type(d.Layout) == "table" and d.Layout.Type == "Free"
  if type(d.Speakers) ~= "table" or (not free and type(d.Grid) ~= "table") then
    return nil, "Not a tactile layout file (needs \"Speakers\" and \"Grid\" or a Free \"Layout\")."
  end
  return d
end

local function cmd_export(tr)
  local name = track_name(tr)
  local path = save_path((name:gsub('[\\/:*?"<>|]', "_")) .. ".json")
  if not path then return 0, 0, 0 end
  local text, n = layout_json(name)
  if not write_file(path, text) then return -2, 0, 0 end
  return 1, n, 0
end

-- Sends a decoded layout to the panner. full = also sources and stereo preview
-- (file import); user presets only change speakers, outputs and trims.
local function apply_layout(tr, fx, d, full, undo_name)
  local free = type(d.Layout) == "table" and d.Layout.Type == "Free"
  local cols, rows, n
  if free then
    n = clamp(#d.Speakers, 1, 64)
    for i = 0, 63 do
      gw(MAP_BASE + i, -1); gw(4400 + i * 2, 0); gw(4401 + i * 2, 0); gw(4540 + i, 0)
    end
    for i, sp in ipairs(d.Speakers) do
      local idx = sp.Speaker and int(sp.Speaker) - 1 or i - 1
      if idx >= 0 and idx < n then
        gw(4400 + idx * 2, clamp(tonumber(sp.X) or 0, -1, 1))
        gw(4401 + idx * 2, -clamp(tonumber(sp.Y) or 0, -1, 1))
        gw(4540 + idx, sp.Locked and 1 or 0)
        local out = int(sp.Output) - 1
        gw(MAP_BASE + idx, (out >= 0 and out < 64) and out or -1)
      end
    end
    gw(25, n)
    gw(9, 1)
  else
    cols = clamp(int(d.Grid.Columns), 2, 64)
    rows = clamp(int(d.Grid.Rows), 1, 64)
    n = cols * rows
    for i = 0, n - 1 do gw(MAP_BASE + i, -1) end
    for _, sp in ipairs(d.Speakers) do
      local idx
      if sp.Column and sp.Row then idx = (int(sp.Row) - 1) * cols + int(sp.Column) - 1
      elseif sp.Speaker then idx = int(sp.Speaker) - 1 end
      local out = int(sp.Output) - 1
      if idx and idx >= 0 and idx < n then gw(MAP_BASE + idx, (out >= 0 and out < 64) and out or -1) end
    end
    gw(9, 0)
  end
  gw(10, n)
  -- Older layouts have no trims: leave the panner's current trims untouched.
  if type(d.OutputTrims) == "table" then
    for k = 0, 63 do gw(TRIM_BASE + k, 0) end
    for _, t in ipairs(d.OutputTrims) do
      local k = int(t.Output) - 1
      if k >= 0 and k < 64 then gw(TRIM_BASE + k, clamp(tonumber(t.TrimDb) or 0, -24, 12)) end
    end
    gw(6, 1)
  end

  reaper.Undo_BeginBlock()
  if not free then
    reaper.TrackFX_SetParam(tr, fx, P_COLS, cols)
    reaper.TrackFX_SetParam(tr, fx, P_ROWS, rows)
  end
  reaper.TrackFX_SetParam(tr, fx, P_MAP_MODE, 1)
  if d.AutoOrder then reaper.TrackFX_SetParam(tr, fx, P_ORDER, d.AutoOrder == "Serpentine" and 1 or 0) end
  if d.AutoBaseOut then reaper.TrackFX_SetParam(tr, fx, P_OFFSET, clamp(int(d.AutoBaseOut), 1, 64) - 1) end
  if full then
    if d.ActiveSources then reaper.TrackFX_SetParam(tr, fx, P_NUM_SRCS, clamp(int(d.ActiveSources), 1, 4)) end
    if type(d.Sources) == "table" then
      for _, s in ipairs(d.Sources) do
        local si = int(s.Source)
        if si >= 1 and si <= 4 then reaper.TrackFX_SetParam(tr, fx, P_SRC1_IN + si - 1, clamp(int(s.Input), 1, 4)) end
      end
    end
    if type(d.Preview) == "table" then
      reaper.TrackFX_SetParam(tr, fx, P_MON_MODE, d.Preview.Enabled and 1 or 0)
      if d.Preview.Left then reaper.TrackFX_SetParam(tr, fx, P_MON_OUT, clamp(int(d.Preview.Left), 1, 63) - 1) end
    end
  end
  reaper.Undo_EndBlock(undo_name, -1)
  gw(5, 1)
  return n
end

local function cmd_import(tr, fx)
  reaper.RecursiveCreateDirectory(LAYOUT_DIR, 0)
  local ok, path = reaper.GetUserFileNameForRead(LAYOUT_DIR .. "/", "Import tactile layout", ".json")
  if not ok then return 0, 0, 0 end
  local d, err = read_layout(path)
  if not d then msg(err); return -2, 0, 0 end
  return 1, apply_layout(tr, fx, d, true, "Tactile panner: import layout"), 0
end

---------------------------------------------------------------- User presets (8 slots)
local function preset_path(slot) return USER_DIR .. "/slot" .. (slot + 1) .. ".json" end

local function preset_name(slot)
  local f = io.open(preset_path(slot), "r")
  if not f then return nil end
  local text = f:read("a"); f:close()
  local ok, d = pcall(json_decode, text)
  if not ok or type(d) ~= "table" then return nil end
  return tostring(d.Name or ("User " .. (slot + 1)))
end

-- Names go to gmem as ASCII codes so the panner's LAYOUT menu can list them.
local function publish_names()
  for slot = 0, 7 do
    local name = preset_name(slot)
    gw(4690 + slot, name and 1 or 0)
    local base = 4700 + slot * 40
    local clean = name and name:gsub("[^\32-\126]", "?"):sub(1, 39) or ""
    for c = 1, 39 do gw(base + c - 1, c <= #clean and clean:byte(c) or 0) end
    gw(base + 39, 0)
  end
end

local function cmd_save_preset(tr)
  local slot = clamp(int(g(23)), 0, 7)
  local default = preset_name(slot) or ("User layout " .. (slot + 1))
  local ok, name = reaper.GetUserInputs("Save tactile layout preset " .. (slot + 1), 1,
    "Preset name,extrawidth=200", default)
  if not ok then return 0, 0, 0 end
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then name = "User layout " .. (slot + 1) end
  reaper.RecursiveCreateDirectory(USER_DIR, 0)
  local text, n = layout_json(name)
  if not write_file(preset_path(slot), text) then return -2, 0, 0 end
  publish_names()
  return 1, n, 0
end

local function cmd_load_preset(tr, fx)
  local slot = clamp(int(g(23)), 0, 7)
  local d, err = read_layout(preset_path(slot))
  if not d then msg("User preset " .. (slot + 1) .. ":\n" .. err); return -2, 0, 0 end
  return 1, apply_layout(tr, fx, d, false, "Tactile panner: load layout preset " .. (slot + 1)), 0
end

---------------------------------------------------------------- Child colour sync
local function native(hex)
  return reaper.ColorToNative((hex >> 16) & 255, (hex >> 8) & 255, hex & 255) | 0x1000000
end

-- Returns the destination track of a send when the API hands back a track object.
local function sync_children()
  local n_tracks = reaper.CountTracks(0)
  for ti = 0, n_tracks - 1 do
    local tr = reaper.GetTrack(0, ti)
    for fx = 0, reaper.TrackFX_GetCount(tr) - 1 do
      if is_panner(tr, fx) then
        local n_src = clamp(int(reaper.TrackFX_GetParam(tr, fx, P_NUM_SRCS)), 1, 4)
        local src_for_in = {}
        for s = n_src, 1, -1 do
          src_for_in[clamp(int(reaper.TrackFX_GetParam(tr, fx, P_SRC1_IN + s - 1)), 1, 4)] = s
        end
        for _, c in ipairs(children_of(tr, n_tracks)) do
          local s = src_for_in[c.ch]
          local want = native(s and SRC_COLORS[s] or UNUSED_GREY)
          if int(reaper.GetMediaTrackInfo_Value(c.t, "I_CUSTOMCOLOR")) ~= want then
            reaper.SetMediaTrackInfo_Value(c.t, "I_CUSTOMCOLOR", want)
          end
          local _, name = reaper.GetSetMediaTrackInfo_String(c.t, "P_NAME", "", false)
          if name:match("^Tactile Src %d+$") or name:match("^Tactile In %d+ %(unused%)$") then
            local new = s and ("Tactile Src " .. s) or ("Tactile In " .. c.ch .. " (unused)")
            if new ~= name then reaper.GetSetMediaTrackInfo_String(c.t, "P_NAME", new, true) end
          end
        end
        break
      end
    end
  end
end

---------------------------------------------------------------- User guide
-- The guide is Markdown; Windows often has no program for .md, so it is
-- rendered to a self-contained HTML page and opened in the default browser.
local GUIDE_PATH = reaper.GetResourcePath() .. "/Effects/mazon_effects/Mazon_Tactile_2D_Panner.md"
local GUIDE_HTML = LAYOUT_DIR .. "/Mazon_Tactile_2D_Panner_Guide.html"

-- md2html begin
local function html_esc(t)
  return (t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function md_inline(t)
  local codes = {}
  t = html_esc(t)
  t = t:gsub("`([^`]+)`", function(c)
    codes[#codes + 1] = "<code>" .. c .. "</code>"
    return "\1" .. #codes .. "\2"
  end)
  t = t:gsub("%*%*(.-)%*%*", "<b>%1</b>")
  t = t:gsub("%*([^%*%s][^%*]-)%*", "<i>%1</i>")
  t = t:gsub("%[([^%]]+)%]%(([^%)]+)%)", '<a href="%2">%1</a>')
  t = t:gsub("\1(%d+)\2", function(n) return codes[tonumber(n)] end)
  return t
end

local function md_anchor(t)
  t = t:lower():gsub("[^%w%s%-]", ""):gsub("%s", "-")
  return t
end

local function md_cells(line)
  line = line:gsub("^%s*|", ""):gsub("|%s*$", "")
  local cells = {}
  for c in (line .. "|"):gmatch("(.-)|") do cells[#cells + 1] = c:match("^%s*(.-)%s*$") end
  return cells
end

local function md_to_html(md, title)
  local out = {}
  local function emit(x) out[#out + 1] = x end
  local lines = {}
  for l in (md:gsub("\r\n", "\n") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end

  local stack, para = {}, {}
  local function flush_para()
    if #para > 0 then emit("<p>" .. md_inline(table.concat(para, " ")) .. "</p>") end
    para = {}
  end
  local function close_lists(to_indent)
    while #stack > 0 and stack[#stack].ind > to_indent do
      emit("</li></" .. stack[#stack].tag .. ">")
      table.remove(stack)
    end
  end

  local i = 1
  while i <= #lines do
    local l = lines[i]
    local ind, mark, rest = l:match("^(%s*)([%-%*]) (.*)$")
    local tag = "ul"
    if not ind then
      ind, mark, rest = l:match("^(%s*)(%d+%.) (.*)$")
      tag = "ol"
    end

    if l:match("^```") then
      flush_para(); close_lists(-1)
      local code = {}
      i = i + 1
      while i <= #lines and not lines[i]:match("^```") do
        code[#code + 1] = html_esc(lines[i]); i = i + 1
      end
      emit("<pre>" .. table.concat(code, "\n") .. "</pre>")
    elseif l:match("^#+ ") then
      flush_para(); close_lists(-1)
      local hs, ht = l:match("^(#+) (.*)$")
      local n = math.min(#hs, 4)
      emit(string.format('<h%d id="%s">%s</h%d>', n, md_anchor(ht), md_inline(ht), n))
    elseif l:match("^%-%-%-+%s*$") then
      flush_para(); close_lists(-1)
      emit("<hr>")
    elseif l:match("^%s*|") then
      flush_para(); close_lists(-1)
      emit("<table>")
      local row = 0
      while i <= #lines and lines[i]:match("^%s*|") do
        local cl = lines[i]
        if not cl:match("^%s*|[%s:|%-]+|%s*$") then
          row = row + 1
          local ct = row == 1 and "th" or "td"
          local cells = md_cells(cl)
          local h = {}
          for _, c in ipairs(cells) do h[#h + 1] = "<" .. ct .. ">" .. md_inline(c) .. "</" .. ct .. ">" end
          emit("<tr>" .. table.concat(h) .. "</tr>")
        end
        i = i + 1
      end
      i = i - 1
      emit("</table>")
    elseif l:match("^>%s?") then
      flush_para(); close_lists(-1)
      local q = {}
      while i <= #lines and lines[i]:match("^>") do
        q[#q + 1] = lines[i]:gsub("^>%s?", ""); i = i + 1
      end
      i = i - 1
      emit("<blockquote>" .. md_inline(table.concat(q, " ")) .. "</blockquote>")
    elseif ind then
      flush_para()
      local n = #ind
      close_lists(n)
      local top = stack[#stack]
      if top and top.ind == n and top.tag ~= tag then
        emit("</li></" .. top.tag .. ">"); table.remove(stack); top = stack[#stack]
      end
      if top and top.ind == n then
        emit("</li><li>" .. md_inline(rest))
      else
        emit("<" .. tag .. "><li>" .. md_inline(rest))
        stack[#stack + 1] = { ind = n, tag = tag }
      end
    elseif l:match("^%s*$") then
      flush_para()
      local nx = lines[i + 1] or ""
      if #stack > 0 and not nx:match("^%s+%S") and not nx:match("^[%-%*] ") and not nx:match("^%d+%. ") then
        close_lists(-1)
      end
    elseif #stack > 0 and l:match("^%s+%S") then
      emit(" " .. md_inline(l:match("^%s*(.-)$")))
    else
      close_lists(-1)
      para[#para + 1] = l
    end
    i = i + 1
  end
  flush_para(); close_lists(-1)

  return [[<!DOCTYPE html><html><head><meta charset="utf-8"><title>]] .. html_esc(title) .. [[</title>
<style>
body{background:#0B0E13;color:#CBD5E1;font:15px/1.55 Segoe UI,Arial,sans-serif;max-width:980px;margin:0 auto;padding:24px 32px 80px}
h1{color:#F1F5F9;border-bottom:2px solid #38BDF8;padding-bottom:6px}
h2{color:#38BDF8;margin-top:36px;border-bottom:1px solid #283242;padding-bottom:4px}
h3{color:#FBBF24}
a{color:#38BDF8} b{color:#F1F5F9} hr{border:0;border-top:1px solid #283242;margin:28px 0}
code{background:#151B26;color:#FDE68A;padding:1px 5px;border-radius:3px;font-family:Consolas,monospace}
pre{background:#12161E;border:1px solid #283242;padding:12px;overflow:auto;color:#94A3B8;font-family:Consolas,monospace;font-size:13px}
table{border-collapse:collapse;margin:12px 0;width:100%}
th{background:#173545;color:#38BDF8;text-align:left}
th,td{border:1px solid #283242;padding:6px 10px;vertical-align:top}
tr:nth-child(even) td{background:#12161E}
blockquote{border-left:3px solid #FBBF24;margin:12px 0;padding:6px 14px;background:#151B26}
</style></head><body>
]] .. table.concat(out, "\n") .. "\n</body></html>\n"
end
-- md2html end

local function open_with_shell(path)
  if reaper.CF_ShellExecute then
    reaper.CF_ShellExecute(path)
  elseif reaper.GetOS():match("Win") then
    reaper.ExecProcess('cmd.exe /C start "" "' .. path:gsub("/", "\\") .. '"', -1)
  elseif reaper.GetOS():match("OSX") or reaper.GetOS():match("mac") then
    os.execute('open "' .. path .. '"')
  else
    os.execute('xdg-open "' .. path .. '" &')
  end
end

local function cmd_open_guide()
  local f = io.open(GUIDE_PATH, "rb")
  if not f then
    msg("User guide not found:\n" .. GUIDE_PATH)
    return -2, 0, 0
  end
  local md = f:read("*a")
  f:close()
  reaper.RecursiveCreateDirectory(LAYOUT_DIR, 0)
  local o = io.open(GUIDE_HTML, "wb")
  if not o then
    msg("Could not write the guide page:\n" .. GUIDE_HTML)
    return -2, 0, 0
  end
  o:write(md_to_html(md, "Mazon Tactile 2D Panner - Guide"))
  o:close()
  open_with_shell(GUIDE_HTML)
  return 1, 0, 0
end

---------------------------------------------------------------- Main loop
reaper.gmem_attach(GMEM_NAME)
gw(1, 0)
pcall(publish_names)
if reaper.set_action_options then reaper.set_action_options(1 | 4) end
reaper.atexit(function()
  gw(1, 0)
  if reaper.set_action_options then reaper.set_action_options(8) end
end)

local beat = 0
local last_sync = 0
local function loop()
  beat = (beat + 1) % 1000000
  gw(0, beat)

  local now = reaper.time_precise()
  if now - last_sync > 0.5 then
    last_sync = now
    local ok, e = pcall(sync_children)
    if not ok then reaper.ShowConsoleMsg("Mazon Tactile Bridge sync error: " .. tostring(e) .. "\n") end
  end

  local cmd = int(g(1))
  if cmd ~= 0 then
    local token = g(2)
    local tr, fx = find_requester(token)
    local code, c1, c2 = -1, 0, 0
    if tr then
      local ok, a, b, c = pcall(function()
        if cmd == 1 then return cmd_apply(tr)
        elseif cmd == 2 then return cmd_export(tr)
        elseif cmd == 3 then return cmd_import(tr, fx)
        elseif cmd == 4 then return cmd_src_tracks(tr)
        elseif cmd == 5 then return cmd_save_preset(tr)
        elseif cmd == 6 then return cmd_load_preset(tr, fx)
        elseif cmd == 7 then return cmd_open_guide() end
        msg("Unknown request " .. cmd .. " from the panner.\nThis helper is older than the panner: stop it and run it again.")
        return -2, 0, 0
      end)
      if ok then code, c1, c2 = a, b, c
      else msg("Error:\n" .. tostring(a)); code = -2 end
    end
    gw(4, code); gw(7, c1 or 0); gw(8, c2 or 0)
    gw(3, token)
    gw(1, 0)
  end
  reaper.defer(loop)
end
loop()
