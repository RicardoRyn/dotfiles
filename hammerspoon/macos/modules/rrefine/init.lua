-- rrefine: system-wide AI grammar / fluency checker for macOS.
local config = require("modules.rrefine.config")
local llm = require("modules.rrefine.llm")
local state = require("modules.rrefine.state")
local selection = require("modules.rrefine.selection")
local card = require("modules.rrefine.card")

local M = {}

local active = nil
local generation = 0
local selfPid = hs.processInfo.processID

local function notify(msg)
  hs.notify.new({
    title = "rrefine",
    informativeText = tostring(msg),
  }):send()
end

local function activateApp(app)
  if app then
    pcall(function()
      app:activate()
    end)
  end
end

local function loadingView(session)
  return {
    view = "loading",
    pinned = session and session.pinned or false,
    copied = false,
    acceptedCount = 0,
    pendingCount = 0,
    totalCount = 0,
    canUndo = false,
    canWrite = false,
    canCopy = false,
  }
end

local function buildView(session)
  if session.loading or not session.state then
    return loadingView(session)
  end
  local view = state.view(session.state)
  view.pinned = session.pinned
  view.copied = session.copied
  return view
end

local function sendView(session)
  if session.closed or not session.card then
    return
  end
  session.card:setView(buildView(session))
end

local function cancelCheck(session)
  if session.checkJob then
    local job = session.checkJob
    session.checkJob = nil
    pcall(function()
      job:cancel()
    end)
  end
end

local function cancelExplain(session)
  session.explainToken = (session.explainToken or 0) + 1
  if session.explainJob then
    local job = session.explainJob
    session.explainJob = nil
    pcall(function()
      job:cancel()
    end)
  end
  if session.state then
    session.state.explainingId = nil
  end
end

local closeCard

closeCard = function(session, opts)
  if not session or session.closed then
    return
  end
  opts = opts or {}
  session.closed = true
  session.writeToken = (session.writeToken or 0) + 1
  session.copyToken = (session.copyToken or 0) + 1
  cancelCheck(session)
  cancelExplain(session)
  if session.card then
    local c = session.card
    session.card = nil
    c:destroy()
  end
  if active == session then
    active = nil
  end
  if opts.refocus then
    activateApp(session.sourceApp)
  end
end

local startExplain
local startWrite
local handleAction

local function resetCopied(session)
  session.copied = false
  session.copyToken = (session.copyToken or 0) + 1
end

startExplain = function(session)
  if session.closed or session.loading or not session.state then
    return
  end
  local sugg = state.current(session.state)
  if not sugg then
    return
  end
  cancelExplain(session)
  session.explainToken = (session.explainToken or 0) + 1
  local token = session.explainToken
  local id = sugg.id
  session.state.explanations[id] = ""
  session.state.explainErrors[id] = nil
  session.state.explainingId = id
  sendView(session)

  local job = llm.explain(sugg, function(fullText)
    if session.closed or token ~= session.explainToken or not session.state then
      return
    end
    if session.state.explainingId ~= id then
      return
    end
    session.state.explanations[id] = fullText
    sendView(session)
  end, function(text, err)
    if session.closed or token ~= session.explainToken or not session.state then
      return
    end
    if session.state.explainingId ~= id then
      return
    end
    session.explainJob = nil
    session.state.explainingId = nil
    if text and text ~= "" then
      session.state.explanations[id] = text
    end
    if err then
      session.state.explainErrors[id] = "Explanation failed: " .. tostring(err)
    end
    sendView(session)
  end)
  if not session.closed and token == session.explainToken then
    session.explainJob = job
  end
end

startWrite = function(session)
  if session.closed or session.loading or session.busyWrite or not session.state then
    return
  end
  local st = session.state
  if state.acceptedCount(st) == 0 then
    return
  end
  cancelExplain(session)
  resetCopied(session)
  session.busyWrite = true
  session.writeToken = (session.writeToken or 0) + 1
  local token = session.writeToken
  local staged = state.stagedText(st)
  local original = session.originalText
  local app = session.sourceApp

  activateApp(app)
  hs.timer.doAfter(0.3, function()
    if session.closed or token ~= session.writeToken then
      return
    end
    selection.verify(app, original, function(ok, focused, methodOrError)
      if session.closed or token ~= session.writeToken then
        return
      end
      if not ok then
        if session.card then
          session.card:focus()
        end
        session.busyWrite = false
        notify("Could not write back: " .. tostring(methodOrError or "selection is no longer available"))
        sendView(session)
        return
      end
      selection.write(app, focused, staged, methodOrError, function(written, err)
        if session.closed or token ~= session.writeToken then
          return
        end
        if not written then
          if session.card then
            session.card:focus()
          end
          session.busyWrite = false
          notify("Could not write back: " .. tostring(err or "unknown error"))
          sendView(session)
          return
        end
        closeCard(session, { reason = "write", refocus = false })
        activateApp(app)
      end)
    end)
  end)
end

handleAction = function(session, action)
  if session.closed or session ~= active then
    return
  end
  if action == "pin" then
    session.pinned = not session.pinned
    sendView(session)
    return
  end
  if action == "close" then
    closeCard(session, { reason = "manual", refocus = true })
    return
  end
  if action == "cancel" then
    closeCard(session, { reason = "cancel", refocus = true })
    return
  end
  if session.loading or not session.state then
    return
  end
  local st = session.state
  if action == "accept" then
    local cur = state.current(st)
    if not cur then
      return
    end
    cancelExplain(session)
    resetCopied(session)
    state.accept(st, cur.id)
    sendView(session)
  elseif action == "dismiss" then
    local cur = state.current(st)
    if not cur then
      return
    end
    cancelExplain(session)
    resetCopied(session)
    state.dismiss(st, cur.id)
    sendView(session)
  elseif action == "prev" then
    cancelExplain(session)
    state.prev(st)
    sendView(session)
  elseif action == "next" then
    cancelExplain(session)
    state.next(st)
    sendView(session)
  elseif action == "undo" then
    cancelExplain(session)
    resetCopied(session)
    state.undo(st)
    sendView(session)
  elseif action == "explain" then
    local cur = state.current(st)
    if cur and st.explainingId == cur.id then
      cancelExplain(session)
      sendView(session)
    else
      startExplain(session)
    end
  elseif action == "copy" then
    if state.acceptedCount(st) == 0 then
      return
    end
    hs.pasteboard.setContents(state.stagedText(st))
    session.copied = true
    session.copyToken = (session.copyToken or 0) + 1
    local token = session.copyToken
    sendView(session)
    hs.timer.doAfter(1.5, function()
      if not session.closed and session.copyToken == token then
        session.copied = false
        sendView(session)
      end
    end)
  elseif action == "write" then
    startWrite(session)
  end
end

local function handleBlur(session)
  if session.closed or session ~= active then
    return
  end
  if session.pinned or session.busyWrite then
    return
  end
  closeCard(session, { reason = "blur", refocus = false })
end

local function runCheck(session, text, focused)
  session.originalText = text
  local anchor = selection.anchorPoint(focused)
  session.card = card.open({
    view = loadingView(session),
    anchor = anchor,
    onAction = function(action)
      handleAction(session, action)
    end,
    onBlur = function()
      handleBlur(session)
    end,
  })
  if not session.card then
    session.closed = true
    if active == session then
      active = nil
    end
    notify("Could not open the rrefine card.")
    activateApp(session.sourceApp)
    return
  end

  local job = llm.check(text, function(list, skipped, err)
    if session.closed or session.gen ~= generation then
      return
    end
    session.checkJob = nil
    if err then
      closeCard(session, { reason = "error", refocus = true })
      notify("Check failed: " .. tostring(err))
      return
    end
    if not list or #list == 0 then
      closeCard(session, { reason = "none", refocus = true })
      notify("No issues found.")
      return
    end
    local st = state.new(text, list)
    if #st.suggestions == 0 then
      closeCard(session, { reason = "none", refocus = true })
      notify("No issues found.")
      return
    end
    session.state = st
    session.loading = false
    sendView(session)
  end)
  if not session.closed then
    session.checkJob = job
  end
end

local pendingFocusApp = nil

local function startCheck()
  generation = generation + 1
  local myGen = generation
  local prev = active
  local frontBefore = hs.application.frontmostApplication()
  local needRefocus = nil
  if prev then
    if frontBefore and frontBefore:pid() == selfPid then
      needRefocus = prev.sourceApp
    end
    closeCard(prev, { reason = "replace", refocus = false })
  elseif frontBefore and frontBefore:pid() == selfPid and pendingFocusApp then
    needRefocus = pendingFocusApp
  end

  local function proceed()
    if myGen ~= generation then
      return
    end
    pendingFocusApp = nil
    local app = hs.application.frontmostApplication()
    if not app then
      notify("No frontmost application found.")
      return
    end
    if app:pid() == selfPid then
      notify("Select text in another app first.")
      return
    end

    local session = {
      gen = myGen,
      sourceApp = app,
      sourcePid = app:pid(),
      pinned = false,
      loading = true,
      closed = false,
      copied = false,
      busyWrite = false,
    }
    active = session

    selection.read(app, function(text, focused)
      if session.closed or session.gen ~= generation then
        return
      end
      if not text or text == "" then
        session.closed = true
        if active == session then
          active = nil
        end
        notify("Select some text first.")
        activateApp(app)
        return
      end
      if #text > config.max_bytes then
        session.closed = true
        if active == session then
          active = nil
        end
        notify(string.format("Selected text is too long (%d bytes; limit is %d).", #text, config.max_bytes))
        activateApp(app)
        return
      end
      runCheck(session, text, focused)
    end)
  end

  if needRefocus then
    pendingFocusApp = needRefocus
    activateApp(needRefocus)
    hs.timer.doAfter(0.22, function()
      if myGen ~= generation then
        return
      end
      pendingFocusApp = nil
      proceed()
    end)
  else
    proceed()
  end
end

-- Blur fallback: when another application becomes active, close an unpinned card.
local appWatcher = hs.application.watcher.new(function(_, event, app)
  if event ~= hs.application.watcher.activated then
    return
  end
  local session = active
  if not session or session.closed or not session.card then
    return
  end
  if session.pinned or session.busyWrite then
    return
  end
  if app and app:pid() ~= selfPid then
    closeCard(session, { reason = "blur", refocus = false })
  end
end)
appWatcher:start()

function M.trigger()
  startCheck()
end

function M.close()
  if active then
    closeCard(active, { reason = "manual", refocus = true })
  end
end

if M.hotkey then
  pcall(function()
    M.hotkey:delete()
  end)
end
M.hotkey = hs.hotkey.bind(config.hotkey.mods, config.hotkey.key, function()
  M.trigger()
end)

return M
