-- Reading and writing the current selection.
-- Accessibility API first; clipboard simulation only as a fallback.
local M = {}

local function saveClipboard()
  local ok, data = pcall(hs.pasteboard.readAllData)
  local text = hs.pasteboard.getContents()
  return {
    changeCount = hs.pasteboard.changeCount(),
    data = ok and type(data) == "table" and data or nil,
    text = type(text) == "string" and text or nil,
  }
end

local function restoreClipboard(snapshot, expectedCount)
  if not snapshot then
    return
  end
  if expectedCount and hs.pasteboard.changeCount() ~= expectedCount then
    return -- someone else changed the clipboard; leave it alone
  end
  local restored = false
  if snapshot.data and next(snapshot.data) then
    local ok, result = pcall(hs.pasteboard.writeAllData, nil, snapshot.data)
    if not ok then
      ok, result = pcall(hs.pasteboard.writeAllData, snapshot.data)
    end
    restored = ok and result == true
  end
  if not restored then
    if snapshot.text then
      hs.pasteboard.setContents(snapshot.text)
    else
      hs.pasteboard.clearContents()
    end
  end
end

local function focusedElement(app)
  if not app then
    return nil
  end
  local ok, appEl = pcall(hs.axuielement.applicationElement, app)
  if not ok or not appEl then
    return nil
  end
  local ok2, focused = pcall(function()
    return appEl:attributeValue("AXFocusedUIElement")
  end)
  if ok2 and focused then
    return focused
  end
  return nil
end

local function axSelectedText(focused)
  if not focused then
    return nil
  end
  local ok, text = pcall(function()
    return focused:attributeValue("AXSelectedText")
  end)
  if ok and type(text) == "string" then
    return text
  end
  return nil
end

-- Simulate Cmd+C in the target app, read the pasteboard once it changes,
-- then restore the clipboard.
local function copySelected(app, callback)
  if not app then
    callback(nil)
    return
  end
  local snapshot = saveClipboard()
  local baseCount = snapshot.changeCount
  local finished = false
  local poll

  local function finish(text, changedCount)
    if finished then
      return
    end
    finished = true
    if poll then
      poll:stop()
    end
    if changedCount then
      restoreClipboard(snapshot, changedCount)
    end
    callback(text)
  end

  hs.timer.doAfter(0.06, function()
    if finished then
      return
    end
    local front = hs.application.frontmostApplication()
    if not front or front:pid() ~= app:pid() then
      finish(nil, nil)
      return
    end
    hs.eventtap.keyStroke({ "cmd" }, "c", 20000, app)
  end)

  local ticks = 0
  poll = hs.timer.doEvery(0.03, function()
    ticks = ticks + 1
    local count = hs.pasteboard.changeCount()
    if count ~= baseCount then
      poll:stop()
      hs.timer.doAfter(0.03, function()
        local nowCount = hs.pasteboard.changeCount()
        local txt = hs.pasteboard.getContents()
        finish(type(txt) == "string" and txt or nil, nowCount)
      end)
    elseif ticks > 50 then
      finish(nil, nil)
    end
  end)
end

function M.focused(app)
  return focusedElement(app)
end

-- callback(text, focusedElement, method)
function M.read(app, callback)
  local focused = focusedElement(app)
  local text = axSelectedText(focused)
  if text and text ~= "" then
    callback(text, focused, "ax")
    return
  end
  copySelected(app, function(copied)
    if copied and copied ~= "" then
      callback(copied, focused, "clipboard")
    else
      callback(nil, focused, nil)
    end
  end)
end

-- Re-read the selection in the target app and compare it verbatim with the text
-- that was originally checked. cb(ok, focusedElement, methodOrError)
function M.verify(app, originalText, callback)
  local front = hs.application.frontmostApplication()
  if not front or not app or front:pid() ~= app:pid() then
    callback(false, nil, "could not return to the original app")
    return
  end
  local focused = focusedElement(app)
  local text = axSelectedText(focused)
  if text and text ~= "" then
    if text == originalText then
      callback(true, focused, "ax")
    else
      callback(false, focused, "the selection changed")
    end
    return
  end
  copySelected(app, function(copied)
    if not copied or copied == "" then
      callback(false, focused, "could not read the selected text")
    elseif copied == originalText then
      callback(true, focused, "clipboard")
    else
      callback(false, focused, "the selection changed")
    end
  end)
end

local function axWrite(focused, newText)
  if not focused then
    return false
  end
  local okSet, canSet = pcall(function()
    return focused:isAttributeSettable("AXSelectedText")
  end)
  if not okSet or canSet ~= true then
    return false
  end
  local ok, result = pcall(function()
    return focused:setAttributeValue("AXSelectedText", newText)
  end)
  return ok and result ~= nil
end

local function pasteWrite(app, newText, callback)
  local snapshot = saveClipboard()
  hs.pasteboard.setContents(newText)
  local pasteCount = hs.pasteboard.changeCount()
  hs.eventtap.keyStroke({ "cmd" }, "v", 20000, app)
  hs.timer.doAfter(0.8, function()
    restoreClipboard(snapshot, pasteCount)
  end)
  callback(true, nil)
end

-- Write newText over the verified selection.
-- callback(ok, err)
function M.write(app, focused, newText, method, callback)
  local front = hs.application.frontmostApplication()
  if not front or not app or front:pid() ~= app:pid() then
    callback(false, "could not return to the original app")
    return
  end
  if axWrite(focused, newText) then
    callback(true, nil)
    return
  end
  pasteWrite(app, newText, callback)
end

-- A point near the focused field (or the mouse pointer as a fallback).
function M.anchorPoint(focused)
  if focused then
    local ok, frame = pcall(function()
      return focused:attributeValue("AXFrame")
    end)
    if ok and type(frame) == "table" and frame.x and frame.y and frame.w and frame.h then
      local scr = hs.mouse.getCurrentScreen() or hs.screen.mainScreen()
      local sf = scr and scr:frame()
      if sf and frame.w <= sf.w and frame.h <= sf.h * 0.8 then
        return {
          x = frame.x + math.min(frame.w * 0.5, 260),
          y = frame.y + frame.h,
        }
      end
    end
  end
  local m = hs.mouse.absolutePosition()
  return { x = m.x, y = m.y }
end

return M
