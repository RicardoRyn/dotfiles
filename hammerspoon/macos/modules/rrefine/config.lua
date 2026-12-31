-- rrefine configuration
return {
  hotkey = { mods = { "alt" }, key = "g" },
  url = "http://localhost:3425",
  model = "group/deepseek-flash",
  api_key = "magpie",
  timeout = 90, -- seconds
  max_bytes = 30000,
}
