-- A review of changes: gitsigns lists the files in a tree and shows each one next to its old version.
local function review(revision, paths, commit)
  -- side by side needs room; in half a screen, show the removed lines above the new ones instead
  local layout = vim.o.columns >= 160 and "split" or "unified"
  local root = LazyVim.root.git() .. "/"
  require("gitsigns").diff(revision, paths, { diff = layout, commit = commit }, function()
    if vim.bo.filetype == "gitsigns-diff" then
      -- in the list Space stages the file or takes it out again, so a pause after the leader key did that
      vim.keymap.set("n", "<Space>", function()
        require("which-key").show("<Space>")
      end, { buffer = true, desc = "Leader key" })
    end
  end)

  -- Claude Code edits files from the next window, and gitsigns only sees that in the ones that are open.
  -- Its own event makes the list of an open review follow when you come back.
  vim.api.nvim_create_autocmd("FocusGained", {
    group = vim.api.nvim_create_augroup("review_refresh", { clear = true }),
    callback = function()
      vim.api.nvim_exec_autocmds("User", { pattern = "GitSignsChanged", data = { file = root } })
    end,
  })
end

-- The key that opens a review closes it too, from any of its windows.
local function close_review()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "gitsigns-diff" then
      vim.api.nvim_set_current_win(win)
      vim.cmd.normal("q")
      return true
    end
  end
end

-- The commit where this branch left the main one. A repository that was not cloned has no origin/HEAD.
local function branch_start()
  local root = LazyVim.root.git()
  for _, main in ipairs({ "origin/HEAD", "origin/main", "origin/master", "main", "master" }) do
    local git = vim.system({ "git", "-C", root, "merge-base", "HEAD", main }, { text = true }):wait()
    if git.code == 0 then
      return git.stdout:sub(1, 10)
    end
  end
end

-- Enter used to run `git checkout` in these lists. In the history of a line or a file, that put the old
-- version of the file over the current one, uncommitted work included, without asking.
local commits = {
  confirm = "commit_open",
  win = { input = { keys = { ["<c-y>"] = { "commit_yank", mode = { "n", "i" } } } } },
}

return {
  {
    "lewis6991/gitsigns.nvim",
    keys = {
      {
        "<leader>gr",
        function()
          if not close_review() then
            review()
          end
        end,
        desc = "Review Changes",
      },
      {
        "<leader>gR",
        function()
          if close_review() then
            return
          end
          local start = branch_start()
          if start then
            review(start)
          else
            LazyVim.warn("No main or master branch to compare with", { title = "Review Branch" })
          end
        end,
        desc = "Review Branch",
      },
    },
  },

  {
    "folke/snacks.nvim",
    -- <leader>gR shows the same changes, and works without origin/HEAD
    keys = { { "<leader>gD", false } },
    opts = {
      -- pacman updates lazygit; without this it opens with a reminder for each new version
      lazygit = { config = { update = { method = "never" } } },
      picker = {
        actions = {
          commit_open = function(picker, item)
            picker:close()
            if item then
              -- the history of one file opens just that file, under each name it has had
              local paths = vim.tbl_map(function(path)
                return path:find("^/") and path or ":(top)" .. path
              end, item.files or {})
              review(item.commit, paths, true)
            end
          end,
          commit_yank = { action = "yank", field = "commit", desc = "Copy Hash" },
        },
        sources = { git_log = commits, git_log_file = commits, git_log_line = commits },
      },
    },
  },
}
