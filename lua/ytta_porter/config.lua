local M = {}

M.defaults = {
  -- Agents ytta-porter can start, by name. prompt_arg: the agent takes its first prompt as an
  -- argument; others get it through ytta send once ytta sees the session start.
  agents = {
    claude = { cmd = "claude", prompt_arg = true },
    codex = { cmd = "codex", prompt_arg = true },
    gemini = { cmd = "gemini" },
    agy = { cmd = "agy" },
    opencode = { cmd = "opencode" },
  },
  -- The agent to start when the window has none; nil asks once and remembers the answer.
  agent = nil,
  -- Width of the agent pane when ytta-porter has to start one.
  agent_size = "40%",
  -- Reload buffers changed on disk (by an agent) on focus, buffer enter and idle.
  autoreload = true,
  -- When ytta reports an agent's edit to this nvim: "open" jumps there unless you are
  -- typing or the current buffer has unsaved changes; "notify" only lists it.
  follow = "open",
  -- The ytta binary; nil finds the one ytta's tmux plugin recorded, then ytta on PATH.
  ytta_cmd = nil,
  ask_prefix = "Explain only, do not edit files.",
  coach_prefix = "Coach me: do not edit files, I will type the change myself.",
  coach_levels = {
    { name = "hint", label = "Hint", text = "Give one hint that points me in the right direction, no code." },
    { name = "steps", label = "Steps", text = "Give the steps to make the change, with names of what to touch, but no full code." },
    {
      name = "snippet",
      label = "Snippet",
      text = "Show the change as a short snippet or diff for me to type, then explain why in two lines.",
    },
  },
  check_prompt = "I typed a change in the referenced code. Review it: say what is wrong or missing and why. Do not edit files.",
  presets = {
    { name = "fix", label = "Fix", text = "Find and fix the bug in the referenced code." },
    { name = "refactor", label = "Refactor", text = "Refactor the referenced code for clarity. Keep its behaviour identical." },
    { name = "diagnostics", label = "Fix diagnostics", text = "Fix these diagnostics in the referenced code:", diagnostics = true },
    { name = "tests", label = "Add tests", text = "Add tests for the referenced code, following this repo's existing test style." },
  },
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
end

return M
