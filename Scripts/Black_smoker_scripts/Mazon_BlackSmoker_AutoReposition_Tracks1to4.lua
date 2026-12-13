-- @description Black Smoker: Random Repositioning of Media Items on Tracks 1–4
-- @version 1.1
-- @author Victor Mazon Gardoqui
-- @about
--   This script runs at the end of each looped section and:
--   - Deletes previous items on tracks 1–4
--   - Loads random media from folders per track
--   - Places each item randomly inside the looped selection, skipping first N seconds
--   - Ensures a minimum spacing between items
--   - Applies fade-in and fade-out to each item
--   - All parameters are hardcoded for installation and automation

-- === CONFIGURATION ===
local fadeInOutTime = 1         -- seconds of fade in and out on each media item
local minGap = 60               -- seconds of min space between each media item
local skipFirstSeconds = 10     -- seconds start placing after start point of the loop

-- Folder names relative to project folder
local folders = {
  [0] = "Wales",
  [1] = "Sonars",
  [2] = "Ships",
  [3] = "Random Wales"
}

-- === UTILITY FUNCTIONS ===

local function getProjectFolder()
  local _, proj_path = reaper.EnumProjects(-1, "")
  return proj_path
end

local function getMediaFiles(folderPath)
  local files = {}
  local command = string.format('dir "%s" /b /a:-d', folderPath)
  local p = io.popen(command)
  if p then
    for file in p:lines() do
      if file:match("%.wav$") or file:match("%.mp3$") or file:match("%.flac$") or file:match("%.mp4$") or file:match("%.mov$") then
        table.insert(files, folderPath .. "\\" .. file)
      end
    end
    p:close()
  end
  return files
end

local function deleteItems(track)
  for i = reaper.CountTrackMediaItems(track) - 1, 0, -1 do
    local item = reaper.GetTrackMediaItem(track, i)
    reaper.DeleteTrackMediaItem(track, item)
  end
end

local function getLoopTime()
  local start_pos = reaper.GetSet_LoopTimeRange(false, false, 0, 0, false)
  local end_pos = reaper.GetSet_LoopTimeRange(false, true, 0, 0, false)
  if end_pos - start_pos < 1 then return nil, nil end
  return start_pos, end_pos
end

local function placeItemsRandomly(track, files, loopStart, loopEnd)
  local placed = {}
  local tries = 0
  while tries < 100 and #placed < 1 do
    local itemPath = files[math.random(#files)]
    local itemLen = reaper.GetMediaFileMetadata(itemPath, "LENGTH")
    local itemDuration = tonumber(itemLen) or 30
    local availableRange = loopEnd - loopStart - skipFirstSeconds - itemDuration - fadeInOutTime * 2
    if availableRange <= 0 then return end

    local pos = math.random() * availableRange + loopStart + skipFirstSeconds
    local valid = true
    for _, p in ipairs(placed) do
      if math.abs(p - pos) < minGap then
        valid = false
        break
      end
    end

    if valid then
      local newItem = reaper.AddMediaItemToTrack(track)
      local take = reaper.AddTakeToMediaItem(newItem)
      reaper.BR_SetTakeSourceFromFile(take, itemPath, false)
      reaper.SetMediaItemInfo_Value(newItem, "D_POSITION", pos)
      reaper.SetMediaItemInfo_Value(newItem, "D_FADEINLEN", fadeInOutTime)
      reaper.SetMediaItemInfo_Value(newItem, "D_FADEOUTLEN", fadeInOutTime)
      reaper.SetMediaItemInfo_Value(newItem, "D_LENGTH", itemDuration)
      table.insert(placed, pos)
    end
    tries = tries + 1
  end
end

-- === MAIN ===
reaper.Undo_BeginBlock()
local projFolder = getProjectFolder()
local loopStart, loopEnd = getLoopTime()

if loopStart and loopEnd and loopEnd > loopStart then
  for i = 0, 3 do
    local track = reaper.GetTrack(0, i)
    if track then
      local folderPath = projFolder .. "\\" .. folders[i]
      local mediaFiles = getMediaFiles(folderPath)
      if #mediaFiles > 0 then
        deleteItems(track)
        placeItemsRandomly(track, mediaFiles, loopStart, loopEnd)
      end
    end
  end
end

reaper.UpdateArrange()
reaper.Undo_EndBlock("Black Smoker Auto Reposition", -1)

