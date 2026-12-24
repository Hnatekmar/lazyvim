-- OSC 52 clipboard for SSH sessions (kiseki env, herdr remote machines).
--
-- LazyVim turns the system clipboard off when SSH_CONNECTION/SSH_TTY is set
-- because no X11/Wayland tool exists on the remote side. Neovim can instead
-- write OSC 52 to the terminal, and the client displaying the session (herdr
-- app, kitty, foot, ...) puts it on its own clipboard. Herdr app accepts OSC 52
-- writes from remote terminals up to 1 MiB and never answers reads, so only
-- copy is wired; paste stays with the terminal (ctrl-shift-v) or plain registers.
if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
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
      if vim.env.SSH_CONNECTION or vim.env.SSH_TTY then
        vim.opt.clipboard = "unnamedplus"
      end
    end,
  },
}
