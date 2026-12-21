-- Rex config, migrated from tmux (~/.config/tmux/tmux.conf) and Herdr.
-- tmux prefix ctrl+space is the first key of each sequence.
--
-- Rex for Mac runs binds and actions from the config of the Mac you're sitting
-- at, even in a remote session. Panes they open run on the session's host, so
-- the programs named here have to be installed there.

local SHELL = "com.superlogical.terminal.shell"

-- Rex takes a command's environment from the account's login shell. The laptop's
-- is zsh with no startup files, so Homebrew isn't on its PATH. Name bash instead.
local LOGIN_SHELL = "bash"

-- tmux.conf  bind C-Space send-prefix
rex.bind("ctrl+space>ctrl+space", "pane.send_key", { key = "ctrl+space" })

-- tmux.conf  bind r source-file ~/.config/tmux/tmux.conf
rex.bind("ctrl+space>r", "client.config.reload")

rex.bind("ctrl+space>shift+/", "client.key_hints.show")

-- Popup terminal
rex.bind("ctrl+space>ctrl+t", "pane.new_floating")

-- Result of a Rex call, or fail the action with its message.
local function check(result, err)
  if err ~= nil then error(err, 0) end
  return result
end

-- Working directory of the program in a terminal. (The `pwd` method is empty
-- for programs that don't report a directory, such as Claude.)
local function cwd_of(block_id)
  local p = rex.block.call("com.superlogical.terminal", "process", { block_id = block_id })
  local proc = p and (p.foreground or p.child)
  return proc and proc.cwd
end

-- Side panes: left of the focused pane, 40% wide, in its directory. Like
-- ../tmux/toggle-side-pane.sh. Found again by label, within the same window.
--   on_repeat = "close"  pressing the key again closes the pane
--   on_repeat = "focus"  pressing it again only focuses it (safe for editors)
rex.action{
  name  = "side_pane",
  title = "Toggle Side Pane",
  args  = { tool = "string", command = "array", on_repeat = "string?" },
  run   = function(ctx, args)
    local label = "side:" .. args.tool
    local blocks = check(rex.session.list_blocks{}).blocks

    local window_id
    for _, b in ipairs(blocks) do
      if b.block_id == ctx.block_id then window_id = b.window_id end
    end
    if window_id == nil then error("no focused pane", 0) end

    for _, b in ipairs(blocks) do
      if b.window_id == window_id and b.label == label then
        if args.on_repeat == "focus" then
          check(rex.session.focus_block{ block_id = b.block_id })
        else
          check(rex.call("block.close", {
            session_id = ctx.session_id, block_id = b.block_id,
          }))
        end
        return
      end
    end

    check(rex.session.new_split{
      anchor_id = ctx.block_id,  -- without it, a focused floating pane is split
      direction = "horizontal",
      side      = "before",
      ratio     = 0.4,
      focus     = true,
      layout    = rex.layout.block{
        flavor  = SHELL,
        label   = label,
        options = {
          command = args.command, shell = LOGIN_SHELL, cwd = cwd_of(ctx.block_id),
        },
      },
    })
  end,
}

rex.bind("ctrl+space>g", "side_pane", { tool = "lazygit", command = { "lazygit" } })
rex.bind("ctrl+space>e", "side_pane", { tool = "nvim", command = { "nvim" }, on_repeat = "focus" })
rex.bind("ctrl+space>b", "side_pane", { tool = "yazi", command = { "yazi" } })
-- Named as a command so it's Homebrew's bash; without one, it's macOS's /bin/bash.
rex.bind("ctrl+space>t", "side_pane", { tool = "shell", command = { "bash", "-l" } })

-- Files Claude wrote in the focused pane's session, in a floating fzf picker.
-- Shares its script and claude-openers.conf with tmux.
rex.action{
  name  = "claude_files",
  title = "Pick a Claude File",
  run   = function(ctx)
    check(rex.session.new_layer{
      bounds = { 0.1, 0.1, 0.8, 0.8 },
      focus  = true,
      layout = rex.layout.block{
        flavor  = SHELL,
        label   = "claude files",
        options = {
          -- sh, to find $HOME on the session's host
          command = {
            "sh", "-c", 'exec "$HOME/.config/tmux/claude-file-picker.sh" --rex "$1"',
            "sh", ctx.block_id,
          },
          shell = LOGIN_SHELL,
          cwd = cwd_of(ctx.block_id),
        },
      },
    })
  end,
}

rex.bind("ctrl+space>ctrl+f", "claude_files")
