-- Floating webview card for rrefine.
local M = {}
local Card = {}
Card.__index = Card
local MAX_HEIGHT_RATIO = 0.65

local function moduleDir()
  local source = debug.getinfo(1, "S").source
  local path = source:match("^@(.+)$") or source
  return path:match("^(.*/)[^/]*$") or "./"
end

local cachedHtml
local function cardHtml()
  if cachedHtml then
    return cachedHtml
  end
  local file, err = io.open(moduleDir() .. "card.html", "r")
  if not file then
    cachedHtml = "<html><body style='font:13px -apple-system;padding:12px'>rrefine card error: "
      .. tostring(err):gsub("<", "&lt;") .. "</body></html>"
    return cachedHtml
  end
  cachedHtml = file:read("*a")
  file:close()
  return cachedHtml
end

local function clamp(v, lo, hi)
  if v < lo then
    return lo
  end
  if v > hi then
    return hi
  end
  return v
end

local function screenForAnchor()
  local scr = hs.mouse.getCurrentScreen() or hs.screen.mainScreen()
  local f = scr and scr:frame() or { x = 0, y = 0, w = 1440, h = 900 }
  return { x = f.x, y = f.y, w = f.w, h = f.h }
end

function Card:evaluateView(view)
  if not self.wv or self.closed then
    return
  end
  local ok, json = pcall(hs.json.encode, view)
  if not ok or type(json) ~= "string" then
    return
  end
  json = json:gsub("\226\128\168", "\\u2028"):gsub("\226\128\169", "\\u2029")
  self.wv:evaluateJavaScript("window.rrefine && window.rrefine.setState(" .. json .. ");")
end

function Card:setView(view)
  if self.closed then
    return
  end
  self.view = view
  self.pendingView = view
  if self.ready then
    self:evaluateView(view)
  end
end

function Card:applyFrame(x, y, w, h)
  local sr = self.screenRect
  w = math.floor(w + 0.5)
  h = math.floor(h + 0.5)
  x = clamp(math.floor(x + 0.5), sr.x + 8, sr.x + sr.w - w - 8)
  y = clamp(math.floor(y + 0.5), sr.y + 8, sr.y + sr.h - h - 8)
  self.x, self.y, self.w, self.h = x, y, w, h
  if self.wv and not self.closed then
    self.wv:frame({ x = x, y = y, w = w, h = h })
  end
end

function Card:moveTo(x, y)
  self:applyFrame(x, y, self.w, self.h)
end

function Card:handleResize(requested)
  local maxH = math.max(90, math.floor(self.screenRect.h * MAX_HEIGHT_RATIO))
  local h = clamp(tonumber(requested) or self.h, 64, maxH)
  local x, y, w = self.x, self.y, self.w
  if y + h > self.screenRect.y + self.screenRect.h - 8 then
    y = self.screenRect.y + self.screenRect.h - 8 - h
  end
  self:applyFrame(x, y, w, h)
end

function Card:stopDrag()
  if self.drag then
    if self.drag.timer then
      self.drag.timer:stop()
    end
    self.drag = nil
  end
end

function Card:startDrag()
  if self.drag or self.closed then
    return
  end
  local frame = self.wv:frame()
  local mouse = hs.mouse.absolutePosition()
  local startFrame = { x = frame.x, y = frame.y }
  local startMouse = { x = mouse.x, y = mouse.y }
  local drag = {}
  drag.timer = hs.timer.doEvery(0.016, function()
    if self.closed then
      self:stopDrag()
      return
    end
    local buttons = hs.mouse.getButtons()
    if not buttons or not buttons.left then
      self:stopDrag()
      return
    end
    local m = hs.mouse.absolutePosition()
    self:moveTo(startFrame.x + (m.x - startMouse.x), startFrame.y + (m.y - startMouse.y))
  end)
  self.drag = drag
end

function Card:focus()
  if self.closed or not self.wv then
    return
  end
  self.wv:show(0)
  self.wv:bringToFront(true)
  local ok, win = pcall(function()
    return self.wv:hswindow()
  end)
  if ok and win then
    pcall(function()
      win:focus()
    end)
  end
end

function Card:destroy()
  if self.closed then
    return
  end
  self.closed = true
  self:stopDrag()
  if self.armTimer then
    self.armTimer:stop()
    self.armTimer = nil
  end
  local wv = self.wv
  self.wv = nil
  if wv then
    pcall(function()
      wv:windowCallback(nil)
    end)
    pcall(function()
      wv:hide(0)
    end)
    pcall(function()
      wv:delete()
    end)
  end
  if self.uco then
    pcall(function()
      self.uco:setCallback(nil)
    end)
    self.uco = nil
  end
end

-- opts = { view = viewTable, anchor = {x=,y=}, onAction = function(action, msg), onBlur = function() }
function M.open(opts)
  local card = setmetatable({ opts = opts, closed = false, ready = false, blurArmed = false }, Card)
  local sr = screenForAnchor()
  card.screenRect = sr
  local width = math.max(320, math.min(560, math.floor(sr.w * 0.6)))
  local maxH = math.max(90, math.floor(sr.h * MAX_HEIGHT_RATIO))
  local initialH = opts.view and opts.view.view == "loading" and 108 or math.min(360, maxH)
  local anchor = opts.anchor or hs.mouse.absolutePosition()
  local x = (anchor.x or 0) - math.floor(width * 0.25)
  local y = (anchor.y or 0) + 12
  x = clamp(x, sr.x + 8, sr.x + sr.w - width - 8)
  y = clamp(y, sr.y + 8, sr.y + sr.h - initialH - 8)
  card.x, card.y, card.w, card.h = x, y, width, initialH

  local uco = hs.webview.usercontent.new("rrefine")
  uco:setCallback(function(message)
    if card.closed then
      return
    end
    local msg = message and (message.body or message) or {}
    if type(msg) ~= "table" then
      return
    end
    local action = msg.action
    if action == "ready" then
      card.ready = true
      if card.pendingView then
        card:evaluateView(card.pendingView)
      end
    elseif action == "resize" then
      card:handleResize(msg.height)
    elseif action == "dragStart" then
      card:startDrag()
    elseif action and card.opts.onAction then
      card.opts.onAction(action, msg)
    end
  end)
  card.uco = uco
  card.pendingView = opts.view

  local wv = hs.webview.new({ x = x, y = y, w = width, h = initialH }, {
    developerExtrasEnabled = false,
  }, uco)
  if not wv then
    uco:setCallback(nil)
    return nil
  end
  card.wv = wv
  wv:allowTextEntry(true)
  wv:windowStyle({ "borderless" })
  wv:transparent(true)
  wv:shadow(true)
  wv:level(hs.drawing.windowLevels.floating)
  wv:behaviorAsLabels({ "moveToActiveSpace", "transient", "fullScreenAuxiliary" })
  wv:windowCallback(function(action, _, state)
    if card.closed then
      return
    end
    if action == "focusChange" and state == false and card.blurArmed then
      if card.opts.onBlur then
        card.opts.onBlur()
      end
    end
  end)
  wv:html(cardHtml())
  card:focus()
  card.armTimer = hs.timer.doAfter(0.25, function()
    card.armTimer = nil
    if not card.closed then
      card.blurArmed = true
    end
  end)
  return card
end

return M
