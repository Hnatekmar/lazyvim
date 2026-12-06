-- Local DAP-Go ergonomics for Go projects in this setup.
--
-- Complements LazyVim's dap.core + lang.go extras (which register the Go
-- launch configs but ship no <leader>dgt/<leader>dgl mappings).
--
-- Project profiles live in each repository as .vscode/launch.json. nvim-dap
-- reads that file automatically, so nothing here needs to know about a
-- specific project. The rocketchat-mcp profiles are in
-- rocketchat-mcp/.vscode/launch.json.

return {
  "leoluz/nvim-dap-go",
  lazy = false,
  keys = {
    {
      "<leader>dgt",
      function() require("dap-go").debug_test() end,
      desc = "Debug Go Test (nearest under cursor)",
      ft = "go",
    },
    {
      "<leader>dgl",
      function() require("dap-go").debug_last_test() end,
      desc = "Debug Go Test (last)",
      ft = "go",
    },
  },
  opts = {
    delve = {
      path = "dlv",
      output_mode = "remote",
    },
  },
  config = function(_, opts)
    require("dap-go").setup(opts)
  end,
}
