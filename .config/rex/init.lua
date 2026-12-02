local REX = "/Users/flo/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
local SERVER = "unix:///Users/flo/Library/Application%20Support/rex/server.sock"
local TERMINAL = "com.superlogical.terminal"
local BUILDPLACE = "/Users/flo/ffy/RW_NEW"

local function rex_json(...)
  return rex.json.decode(rex.exec({ REX, "-S", SERVER, ... }).stdout)
end

local function pane_cwd(block_id)
  local process = rex.block.call(TERMINAL, "process", { block_id = block_id })
  return process and process.foreground and process.foreground.cwd
end

local function is_inside(path, root)
  return path == root or path:sub(1, #root + 1) == root .. "/"
end

-- Tabs are kept in this order within the session: own buildplace work, PR reviews, everything else.
local OWN_WORK, REVIEW, OTHER = 1, 2, 3

local function rank_of_path(path)
  if path:match("/pr%-%d+$") or path:match("/pr%-%d+/") then return REVIEW end
  if is_inside(path, BUILDPLACE) or is_inside(path, BUILDPLACE .. "-worktrees") then return OWN_WORK end
  return OTHER
end

local function rank_of_tab(window)
  local cwd = pane_cwd(window.focused_block_id)
  if cwd then return rank_of_path(cwd) end
  return window.label:match("^%d+/") and REVIEW or OTHER
end

local function first_words(text, count)
  local words = {}
  for word in text:gmatch("%S+") do
    if #words == count then break end
    words[#words + 1] = word
  end
  return table.concat(words, " ")
end

local function pr_topic(title)
  local scoped = title:match("^(%a+%b())!?:")
  if scoped then return scoped end
  local kind, rest = title:match("^(%a+)!?:%s*(.*)$")
  if kind then return kind .. ": " .. first_words(rest, 2) end
  return first_words(title, 3)
end

local function pr_label(number, cwd)
  local result = rex.exec({
    "/opt/homebrew/bin/gh", "pr", "view", number, "--json", "title,author",
    "--jq", '((.author.name // "") | split(" ")[0] // "") as $first | (if $first == "" then (.author.login | sub("^app/"; "")) else $first end) + "\t" + .title',
  }, { cwd = cwd, timeout = 5 })
  local author, title = (result.ok and result.stdout or ""):match("^([^\t]+)\t([^\n]+)")
  if not author then return "pr-" .. number end
  return number .. "/" .. author .. " · " .. pr_topic(title)
end

local function select_tab(session_id, window_id)
  rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
end

local function move_tab(session_id, window_id, index)
  rex.exec({ REX, "-S", SERVER, "window", "move", "-s", session_id, window_id, "--index", tostring(index) })
end

local function open_tab(session_id, rank, label, cwd, ...)
  local index = 1
  for _, window in ipairs(rex_json("window", "ls", "-s", session_id, "--json").windows) do
    if rank_of_tab(window) < rank then index = index + 1 end
  end
  local window_id = rex_json("window", "new", "-s", session_id, label, "--json", "-c", cwd, ...).window_id
  move_tab(session_id, window_id, index)
  select_tab(session_id, window_id)
end

local function runs_dev_server(process)
  local chain = { process.foreground }
  for _, ancestor in ipairs(process.ancestors or {}) do chain[#chain + 1] = ancestor end
  for _, program in ipairs(chain) do
    if program.script and program.script:match("/pnpm$") then
      local command = rex.exec({ "/bin/ps", "-o", "args=", "-p", tostring(program.pid) }).stdout
      return command:match("%sdev%s*$") ~= nil
    end
  end
  return false
end

local function open_tabs()
  local tabs = {}
  for _, session in ipairs(rex_json("ls", "--json").sessions) do
    for _, window in ipairs(rex_json("window", "ls", "-s", session.session_id, "--json").windows) do
      local tab = { label = window.label, session_id = session.session_id, window_id = window.window_id, panes = {} }
      tabs[#tabs + 1] = tab
      for _, layer in ipairs(window.layers) do
        for _, block in ipairs(layer.blocks) do
          local process = rex.block.call(TERMINAL, "process", { block_id = block.block_id })
          if process and process.foreground then
            tab.panes[#tab.panes + 1] = { cwd = process.foreground.cwd, dev = runs_dev_server(process) }
          end
        end
      end
    end
  end
  return tabs
end

local function containing_worktree(worktrees, cwd)
  local best
  for _, worktree in ipairs(worktrees) do
    if is_inside(cwd, worktree.path) and (not best or #worktree.path > #best.path) then best = worktree end
  end
  return best
end

local function parse_worktrees(listing, tabs)
  local worktrees, by_git_dir = {}, {}
  for git_dir, branch, path in listing:gmatch("W\t([^\t]+)\t([^\t]*)\t([^\n]+)") do
    local worktree = { branch = branch, path = path, activity = 0 }
    worktrees[#worktrees + 1] = worktree
    by_git_dir[git_dir] = worktree
  end
  for mtime, git_dir in listing:gmatch("T\t(%d+)\t([^\n]+)/logs/HEAD") do
    if by_git_dir[git_dir] then by_git_dir[git_dir].activity = tonumber(mtime) end
  end
  local subjects = {}
  for branch, subject in listing:gmatch("S\t([^\t]+)\t([^\n]*)") do
    subjects[branch] = subject
  end
  for _, worktree in ipairs(worktrees) do
    worktree.subject = subjects[worktree.branch]
  end
  for _, tab in ipairs(tabs) do
    for _, pane in ipairs(tab.panes) do
      local worktree = containing_worktree(worktrees, pane.cwd)
      if worktree then
        worktree.tab = worktree.tab or tab
        worktree.dev = worktree.dev or pane.dev
      end
    end
  end
  table.sort(worktrees, function(a, b) return a.activity > b.activity end)
  return worktrees
end

local function worktree_names(worktree)
  local folder = worktree.path:match("([^/]+)$")
  local pr = folder:match("^pr%-(%d+)$")
  if pr then
    local owner = worktree.branch:match("^([^/]+)/")
    return worktree.branch:match("([^/]+)$") .. "  #" .. pr, owner and ("PR · " .. owner) or "PR"
  end
  if worktree.branch == "detached" then
    return folder, "detached"
  end
  if folder ~= worktree.branch then
    return folder, worktree.branch
  end
  local subject = worktree.subject or ""
  -- A non-breaking space keeps the row two lines tall; an empty subtitle makes it shorter.
  return folder, subject:match("^Merge pull request ") and "\194\160" or subject
end

local function worktree_item(worktree)
  local title, subtitle = worktree_names(worktree)
  return {
    id = worktree.path,
    title = title,
    subtitle = subtitle,
    detail = worktree.dev and "dev  ⏵\239\184\142" or worktree.tab and "open" or "",
  }
end

local function create_worktree(ctx, cwd, name)
  local pr = name:match("^%d+$")
  local label = pr and pr_label(name, cwd) or name
  local rank = pr and REVIEW or rank_of_path(cwd)
  open_tab(ctx.session_id, rank, label, cwd, "--keep-open", "--", "/bin/sh", "/Users/flo/.config/rex/worktree.sh", name)
end

rex.action{
  name = "open_worktree",
  title = "Open or Create Worktree…",
  run = function(ctx, args)
    local cwd = pane_cwd(ctx.block_id)
    local listing = rex.exec({ "/bin/sh", "/Users/flo/.config/rex/worktrees.sh" }, { cwd = cwd })
    local worktrees = parse_worktrees(listing.stdout, open_tabs())
    local items, by_path = {}, {}
    for _, worktree in ipairs(worktrees) do
      items[#items + 1] = worktree_item(worktree)
      by_path[worktree.path] = worktree
    end

    local path = rex.ui.pick{
      title = "Worktrees",
      placeholder = "Search, branch or PR #",
      confirm = "Create worktree",
      allow_other = true,
      items = items,
    }
    if not path then return end
    if type(path) == "table" then
      local name = path.text:match("^%s*(.-)%s*$")
      if name ~= "" then create_worktree(ctx, cwd, name) end
      return
    end

    local tab = by_path[path].tab
    if tab then
      select_tab(tab.session_id, tab.window_id)
    else
      local folder = path:match("([^/]+)$")
      local pr = folder:match("^pr%-(%d+)$")
      open_tab(ctx.session_id, rank_of_path(path), pr and pr_label(pr, path) or folder, path)
    end
  end,
}

rex.action{
  name = "sort_tabs",
  title = "Sort Tabs",
  run = function(ctx, args)
    local tabs = {}
    for position, window in ipairs(rex_json("window", "ls", "-s", ctx.session_id, "--json").windows) do
      tabs[#tabs + 1] = { window_id = window.window_id, rank = rank_of_tab(window), position = position }
    end
    table.sort(tabs, function(a, b)
      if a.rank ~= b.rank then return a.rank < b.rank end
      return a.position < b.position
    end)
    for index, tab in ipairs(tabs) do
      move_tab(ctx.session_id, tab.window_id, index)
    end
  end,
}

rex.bind("cmd+o", "open_worktree")


-- German layout: { and } are option+8/9, so copy mode's shift+[ / shift+] never match.
-- Typing braces must keep working, so the paragraph motions go on shift+{ and shift+} instead.
rex.bind("alt+shift+8", "pane.copy_mode.move", { to = "paragraph_backward" })
rex.bind("alt+shift+9", "pane.copy_mode.move", { to = "paragraph_forward" })

-- cmd+r, then arrows resize the focused pane (shift for bigger steps); esc or enter leaves.
-- Replaces Rex's default cmd+r, Refresh Sessions, which stays in the command palette.
rex.mode("resize", { exclusive = true })
rex.bind("cmd+r", "client.mode.enter", { name = "resize" })
for _, direction in ipairs({ "left", "right", "up", "down" }) do
  rex.bind("resize/" .. direction, "pane.resize", { direction = direction })
  rex.bind("resize/shift+" .. direction, "pane.resize", { direction = direction, amount = 15 })
end
rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")
