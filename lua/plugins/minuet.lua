-- Drop-in replacement for the minuet block in your dots repo.
-- Requires repo_context.lua on 'runtimepath' (e.g. ~/.config/nvim/lua/repo_context.lua).
local M = {}

function M.config()
  local rc = require("repo_context")

  -- Refresh on BufEnter / BufWritePost / LspAttach / InsertLeave, debounced.
  -- max_chars is the whole budget for injected cross-file context. 2400 chars
  -- is ~600 tokens: the measured sweet spot. Wider windows raise the rate of
  -- the right callee by ~2 points and double the degenerate-output rate.
  rc.setup({
    enabled = true,
    max_chars = 2400,
    max_files = 3,
    debounce_ms = 1500,
  })

  require("minuet").setup({
    provider = "openai_fim_compatible",
    request_timeout = 10,
    n_completions = 2,
    throttle = 1000,
    debounce = 50,
    context_window = 32000,
    add_single_line_entry = false,
    virtualtext = {
      auto_trigger_ft = { "*" },
      show_on_completion_menu = false,
      keymap = {
        accept = "<A-CR>",
        accept_line = "<A-a>",
        accept_n_lines = "<A-z>",
        next = "<A-n>",
        prev = "<A-p>",
        dismiss = "<A-e>",
      },
    },
    provider_options = {
      openai_fim_compatible = {
        api_key = function()
          return "noop"
        end,
        name = "mellum",
        end_point = "https://proxy.personal-hermes.hnatekmar.dev/v1/completions",
        model = "mellum-fim",
        stream = true,
        optional = {
          max_tokens = 64,
          stop = { "<|im_end|>", "<|endoftext|>", "\n" },
        },
        template = {
          prompt = function(context_before_cursor, context_after_cursor, _)
            -- Cross-file context goes FIRST and is byte-stable between
            -- keystrokes, so vLLM's prefix cache keeps hitting; anything
            -- volatile placed ahead of it would force a full re-prefill.
            return require("repo_context").get(0)
              .. "<fim_prefix>"
              .. context_before_cursor
              .. "<fim_suffix>"
              .. context_after_cursor
              .. "<fim_middle>"
          end,
          suffix = false,
        },
      },

      -- Qwen4-35B-A3B as a *chat-framed* completion lane (switch with
      -- :MinuetBackend qwen4|mellum).
      --
      -- Why chat and not FIM: Qwen4 carries the <|fim_*|> tokens in its vocab but
      -- was not trained on infill. Measured on the live lane, /v1/completions with
      -- PSM sentinels returns `return a + b` and then keeps writing `def sub`,
      -- `def mul`, ... into the file. The same gap asked as a chat instruction
      -- returns exactly the gap.
      --
      -- Prompt shape is load-bearing, not cosmetic: the same rules as a *system*
      -- message scored 2/8 on a realistic battery (it narrates); inlined in the
      -- user turn they score 7/8, and the two rules that actually matter are
      -- "never emit a closer that already follows the cursor" and "do not repeat
      -- the enclosing def/class line".
      --
      -- Why the endpoint is the ingress and not the lmproxy: lmproxy's qwen4
      -- endpoint carries `max_tokens_override: 65536`, which is a FLOOR (it raises
      -- the client's max_tokens), so a 64-token completion would be inflated to 64K
      -- and every keystroke would stall for minutes. Going direct also lets us pin
      -- reasoning_effort=none, since only the proxy's qwen4-instruct lane does that.
      --
      -- Remaining known failure: an ambiguous gap (e.g. bare `try:`) can still leak
      -- a "Thinking Process:" preamble into content. Mitigated by `stop` below;
      -- reject-filters would need a response hook minuet does not expose.
      openai_compatible = {
        api_key = function()
          return "noop"
        end,
        name = "qwen4",
        end_point = "https://llm.dev-k8s.srv.hnatekmar.dev/qwen4-35b/v1/chat/completions",
        model = "qwen4-35b-a3b",
        stream = true,
        -- rules live in the user turn; empty system keeps the framing that tested best
        system = { template = "" },
        chat_input = {
          -- repo_context mirrors the FIM lane: cross-file context ahead of the
          -- file body and byte-stable between keystrokes, so prefix cache keeps
          -- hitting.
          repo_context = function()
            return require("repo_context").get(0)
          end,
          template = table.concat({
            "You are a code completion engine. Fill the <cursorPosition> in the file below.",
            "Return ONLY the code that replaces <cursorPosition>, with correct indentation, and nothing else.",
            "Do not add new functions, explanations, or markdown fences.",
            "Never emit a closing brace, parenthesis or bracket that already follows <cursorPosition> in the file.",
            "If the surrounding code is incomplete and no single correct completion exists, return nothing at all.",
            "If <cursorPosition> sits inside a function or method body, do not repeat the enclosing def/class line or its signature.",
            "{{{language}}}",
            "{{{repo_context}}}",
            "",
            "FILE:",
            "{{{context_before_cursor}}}<cursorPosition>{{{context_after_cursor}}}",
          }, "\n"),
        },
        few_shots = {
          {
            role = "user",
            content = "FILE:\ndef mul(a, b):\n    <cursorPosition>\n\nprint(mul(3, 4))\n",
          },
          { role = "assistant", content = "return a * b" },
        },
        optional = {
          max_tokens = 64,
          temperature = 0,
          -- vLLM rejects more than FOUR stop strings, so this is a budget:
          -- fences, a runaway block, and the two prose preambles the model
          -- actually opens with when it refuses ("The cursor is inside…",
          -- "This code…"). A prose answer that starts with any of them truncates
          -- to an empty completion, which is the behaviour we want.
          stop = { "```", "\n\n\n", "The cursor", "This code" },
          chat_template_kwargs = { reasoning_effort = "none" },
        },
      },
    },
  })
end

return {
  {
    "milanglacier/minuet-ai.nvim",
    -- The completion endpoint is the homelab proxy; machines that cannot
    -- reach it (isolated VLANs, off-site laptops) would pay a 10s timeout on
    -- the first insert pause. Set MINUET_OFF=1 in the machine's shell profile.
    enabled = vim.env.MINUET_OFF ~= "1",
    config = function()
      M.config()

      -- :MinuetBackend qwen4|mellum — flip the completion backend.
      -- context_window is global (read per request), so it rides along: the Mellum
      -- FIM lane keeps the 32K window because its prefill is cheap, while the Qwen4
      -- chat lane drops to 8K — at 7.3K tok/s prefill a 32K prompt is ~4.4s before
      -- the first token, which a completion menu cannot absorb.
      vim.api.nvim_create_user_command("MinuetBackend", function(opts)
        local minuet = require("minuet")
        if opts.args == "qwen4" then
          minuet.config.context_window = 8000
          minuet.change_provider("openai_compatible")
        elseif opts.args == "mellum" then
          minuet.config.context_window = 32000
          minuet.change_provider("openai_fim_compatible")
        else
          vim.notify("MinuetBackend: expected qwen4 or mellum", vim.log.levels.ERROR)
          return
        end
        vim.notify("minuet backend -> " .. opts.args, vim.log.levels.INFO)
      end, { nargs = 1, complete = function() return { "qwen4", "mellum" } end })
    end,
  },
}
