-- OSC 52 clipboard for terminals without a local clipboard.
--
-- LazyVim turns the system clipboard off when SSH_CONNECTION/SSH_TTY is set
-- because no X11/Wayland tool exists on the remote side. Neovim can instead
-- write OSC 52 to the terminal, and the client displaying the session (herdr
-- app, kitty, foot, ...) puts it on its own clipboard. Herdr app accepts OSC 52
-- writes from remote terminals up to 1 MiB and never answers reads, so only
-- copy is wired; paste stays with the terminal (ctrl-shift-v) or plain registers.
--
-- Terminals started by a remote daemon (herdr-core machine terminals in a
-- kiseki env) carry no SSH_* variables at all, so the test is "SSH session or
-- Linux without a display", not SSH alone.
local osc52_needed = vim.env.SSH_CONNECTION or vim.env.SSH_TTY
  or (vim.fn.has("linux") == 1 and not (vim.env.DISPLAY or vim.env.WAYLAND_DISPLAY))

if osc52_needed then
  local osc52 = require("vim.ui.clipboard.osc52")
  vim.g.clipboard = {
    name = "OSC 52",
    copy = {
      ["+"] = osc52.copy("+"),
      ["*"] = osc52.copy("*"),
    },
    paste = {
      ["+"] = function()
        return {}
      end,
      ["*"] = function()
        return {}
      end,
    },
  }
end

return {
  {
    "LazyVim/LazyVim",
    init = function()
      -- LazyVim's own options run after config/options.lua, so the clipboard
      -- option has to be restored from a plugin init (after its defaults).
      if osc52_needed then
        vim.opt.clipboard = "unnamedplus"
      end
    end,
  },
}
