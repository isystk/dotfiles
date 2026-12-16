--[[
Neovim設定

前提:
- lazy.nvim: 初回起動時に自動インストール
- 外部コマンド: git / prettier / pint(PHP) / eslint (フォーマット・Lintに使用)
- ripgrep(rg) → ファイル検索(<C-p> / <Space><Space> / <leader>fg)に使用
- lazygit (https://github.com/jesseduffield/lazygit) → lazygit.nvim (<leader>g等) に使用
- Nerd Font (nvim-web-devicons のアイコン表示に必要)
- macOS: macism (brew tap laishulu/homebrew && brew install macism) → IME自動切替に使用
- WSL: windows/tools/ime-watcher.ps1 (Windows側で常駐起動) → IME自動切替に使用

主要キーマップ (<leader> = Space):
- <C-n> / <leader>e        ファイルツリー切替 (neo-tree)
- <C-p> / <Space><Space>   ファイル検索 (telescope)
- <C-f>                    ファイル内検索 (telescope)
- <C-r>                    置換 (ノーマル: バッファ全体 / ビジュアル: 選択範囲)
- <leader>sr               検索/置換 (grug-far、プロジェクト横断)
- <leader>;                パンくずをジャンプ選択 (dropbar)
- <leader>/                バッファのキーマップ一覧 (which-key。<leader>等の押下後は自動で候補表示)
- <leader>fg               全文検索
- <leader>fb               バッファ一覧
- <leader>tc               ターミナル切替
- <leader>ts (visual)      選択範囲をターミナルへ送信
- <leader>ac               ClaudeCode切替 (herdr内で起動時: herdrの右ペインで起動/フォーカス)
- <leader>g / ,st          LazyGit起動
- <leader>G                LazyGit起動 (現在ファイルの履歴に絞り込み)
- <S-Tab>                  ウィンドウ移動
- gd / K / gr / <leader>rn / <leader>ca   LSP: 定義 / hover / 参照 / rename / code action

構成:
1. 基本設定  2. プラグイン(lazy.nvim)  3. 外観・挙動  4. キーマッピング
5. 自動保存  6. OSC52クリップボード(SSH接続時)  7. macOS専用設定  8. WSL専用設定

起動モード:
- nvim <ファイルパス>
    通常起動。ファイルツリー(neo-tree)は非表示 (<C-n>/<leader>eで手動表示)。
- nvim --cmd 'let g:panels=1' <ファイルパス>
    IDEレイアウトで起動。ターミナル・ClaudeCode・ファイルツリーを含む複数パネルを展開する。
--]]

-- ==========================================================
-- 1. 基本設定 (Encoding, etc.)
-- ==========================================================
-- 読込時の文字コード自動判定候補（encoding自体は常にutf-8固定のため設定不要）
vim.opt.fileencodings = 'ucs-boms,utf-8,euc-jp,cp932'
vim.opt.fileformats   = 'unix,dos,mac'
vim.opt.termguicolors = true

-- カレントディレクトリの.nvim.lua/.nvimrc/.exrcを自動読込する(他プロジェクトでも
-- プロジェクト固有設定を上書き可能にするため)。任意コード実行を許すため信頼できる
-- プロジェクトのみで使うこと(:h exrc, :h secure)
vim.o.exrc = true

-- カレントディレクトリに.nvim.luaが無い場合、init.luaと同じディレクトリの.nvim.lua
-- (共通デフォルト設定。_G.__format_cmd等)をフォールバックとして読み込む
if vim.fn.filereadable(vim.fn.getcwd() .. '/.nvim.lua') == 0 then
  local fallback = vim.fn.stdpath('config') .. '/.nvim.lua'
  if vim.fn.filereadable(fallback) == 1 then
    dofile(fallback)
  end
end

vim.g.mapleader = ' '

-- neo-tree.nvimのreveal(非同期navigate完了時)は無条件でnvim_set_current_win()を
-- 呼び、対象ウィンドウが閉じられていると"Invalid window id"で落ちる(プラグイン側の
-- 潜在バグ)。プラグイン本体は無改造のまま、validチェック付きに差し替えて防御する。
do
  local orig_set_current_win = vim.api.nvim_set_current_win
  vim.api.nvim_set_current_win = function(win)
    if vim.api.nvim_win_is_valid(win) then
      orig_set_current_win(win)
    end
  end
end

-- 下部ターミナルの表示/非表示トグル(既存バッファを再利用)
local wsl_toggle_buf = nil
local function toggle_wsl_terminal()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.w[win].is_wsl_terminal then
      wsl_toggle_buf = vim.api.nvim_win_get_buf(win)
      vim.api.nvim_win_close(win, false)
      return
    end
  end
  local file_win = nil
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.w[win].is_file_win then
      file_win = win
      break
    end
  end
  if file_win and vim.api.nvim_win_is_valid(file_win) then
    vim.api.nvim_set_current_win(file_win)
  end

  if wsl_toggle_buf and vim.api.nvim_buf_is_valid(wsl_toggle_buf) then
    vim.cmd('belowright sbuffer ' .. wsl_toggle_buf)
  else
    vim.cmd('belowright split | terminal')
  end
  vim.w[0].is_wsl_terminal = true
  vim.api.nvim_win_set_height(0, 15) -- 既定分割比率(50%)を15行固定へ矯正
  -- sbufferでの再表示経路はTermOpenが発火しないため明示的にoff
  vim.opt_local.number = false
  vim.opt_local.relativenumber = false
end
vim.keymap.set('n', '<leader>tc', toggle_wsl_terminal, { desc = 'WSLターミナル切替' })

-- ターミナルバッファでは行番号を非表示にする(:terminal新規起動時)
vim.api.nvim_create_autocmd('TermOpen', {
  callback = function()
    vim.opt_local.number = false
    vim.opt_local.relativenumber = false
  end,
})

-- OSのファイルマネージャーでパスを開く(mac: open / WSL: explorer.exe)。
-- `open`はmacOS専用コマンドのためWSLには存在せず無反応になる。WSLではWindows側パスへ
-- 変換(wslpath -w)した上でexplorer.exeへ渡す(explorer.exeは正常時も非0終了することがあるため終了コードは無視)
local function open_in_explorer(path)
  local abs_path = vim.fn.fnamemodify(path, ':p')
  if vim.fn.has('mac') == 1 then
    vim.fn.system('open ' .. vim.fn.shellescape(abs_path))
  elseif vim.env.WSL_DISTRO_NAME then
    local win_path = vim.fn.system('wslpath -w ' .. vim.fn.shellescape(abs_path)):gsub('\n', '')
    vim.fn.system('explorer.exe ' .. vim.fn.shellescape(win_path))
  else
    vim.notify('Open Explorer: mac/WSL以外は未対応', vim.log.levels.WARN)
  end
end

-- 指定パスをGitHub上でブラウザ表示する。リモートURL(origin)をhttps形式へ正規化し、
-- 現在ブランチ・リポジトリルートからの相対パスを組み立ててOSデフォルトブラウザで開く。
-- line指定時(ファイルのみ想定)は該当行にアンカーする。ディレクトリはtree、ファイルはblob表示
local function open_github(path, line)
  -- git rev-parse --show-toplevel は実体パスを返すため、symlink経由で開いたファイルでも
  -- 相対パスがずれないよう先に実体パスへ解決する
  local abs_path = vim.fn.fnamemodify(path, ':p')
  abs_path = vim.uv.fs_realpath(abs_path) or abs_path
  if abs_path == '' or vim.fn.filereadable(abs_path) == 0 and vim.fn.isdirectory(abs_path) == 0 then
    vim.notify('Open Github: 対象パスがありません', vim.log.levels.WARN)
    return
  end
  local dir = vim.fn.isdirectory(abs_path) == 1 and abs_path or vim.fn.fnamemodify(abs_path, ':h')
  local function git(args)
    local out = vim.fn.system('git -C ' .. vim.fn.shellescape(dir) .. ' ' .. args)
    if vim.v.shell_error ~= 0 then
      return nil
    end
    return vim.trim(out)
  end
  local toplevel = git('rev-parse --show-toplevel')
  local remote_url = git('config --get remote.origin.url')
  local branch = git('rev-parse --abbrev-ref HEAD')
  if not (toplevel and remote_url and branch) then
    vim.notify('Open Github: gitリポジトリ情報の取得に失敗しました', vim.log.levels.ERROR)
    return
  end
  -- git@github.com:user/repo.git / https://github.com/user/repo.git 双方をhttps形式へ統一
  local repo = remote_url:match('github%.com[:/](.-)%.git$') or remote_url:match('github%.com[:/](.-)$')
  if not repo then
    vim.notify('Open Github: GitHubリモートではありません: ' .. remote_url, vim.log.levels.ERROR)
    return
  end
  local rel_path = abs_path:sub(#toplevel + 2)
  local kind = vim.fn.isdirectory(abs_path) == 1 and 'tree' or 'blob'
  local url = string.format('https://github.com/%s/%s/%s/%s', repo, kind, branch, rel_path)
  if line then
    url = url .. '#L' .. line
  end
  if vim.fn.has('mac') == 1 then
    vim.fn.system('open ' .. vim.fn.shellescape(url))
  elseif vim.env.WSL_DISTRO_NAME then
    vim.fn.system('explorer.exe ' .. vim.fn.shellescape(url))
  else
    vim.notify('Open Github: mac/WSL以外は未対応', vim.log.levels.WARN)
  end
end

-- ターミナルへテキスト送信(既存バッファ無ければ開く)。windowを操作するため、
-- 呼び出し元はvisualモードを抜けてノーマルモードで実行すること
local function send_text_to_terminal(text)
  local term_win = nil
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.w[win].is_wsl_terminal then
      term_win = win
      break
    end
  end
  if not term_win then
    toggle_wsl_terminal()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      if vim.w[win].is_wsl_terminal then
        term_win = win
      end
    end
  end
  if not term_win then
    return
  end
  local term_buf = vim.api.nvim_win_get_buf(term_win)
  local job_id = vim.b[term_buf].terminal_job_id
  if job_id then
    vim.fn.chansend(job_id, text)
  end
  vim.api.nvim_set_current_win(term_win) -- 送信先パネルへカーソル移動
end

-- 選択範囲をZshターミナルパネルへ送信。"zyでvisualモードを抜けてから
-- window操作する(visualモード中にsplit/closeするとレイアウトが壊れるため)
local function send_selection_to_terminal()
  vim.cmd('normal! "zy')
  local text = vim.fn.getreg('z')
  send_text_to_terminal(text)
end
vim.keymap.set('v', '<leader>ts', send_selection_to_terminal, { desc = '選択範囲をターミナルへ送信' })

-- ターミナルアプリのリサイズでSnacks/vim標準の比例縮小が起き、
-- ClaudeCode(右)幅・WSLターミナル(下)高さが崩れるため、リサイズの都度矯正する
vim.api.nvim_create_autocmd('VimResized', {
  callback = function()
    vim.schedule(function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.w[win].is_wsl_terminal then
          pcall(vim.api.nvim_win_set_height, win, 15)
        end
        local snacks_win = vim.w[win].snacks_win
        if snacks_win and snacks_win.position == 'right' then
          -- neo-tree(固定40列)・メインエディタ(最低40列)を圧迫しないよう
          -- 画面全体columnsに収まる範囲でClaudeCode幅をクランプする
          local neotree_width = 0
          for _, w in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == 'neo-tree' then
              neotree_width = 40
              break
            end
          end
          local min_editor_width = 40
          local max_allowed = vim.o.columns - neotree_width - min_editor_width
          local width = math.max(20, math.min(65, max_allowed))
          pcall(vim.api.nvim_win_set_width, win, width)
        end
      end
    end)
  end,
})

-- ターミナルバッファ内で最下部(プロンプト入力行)にいる時だけインサートモードにする。
-- 出力結果(スクロールバック領域)をクリック・カーソル移動した場合はノーマルモードのまま維持する
local function is_terminal_cursor_at_bottom()
  return vim.api.nvim_win_get_cursor(0)[1] == vim.api.nvim_buf_line_count(0)
end

vim.api.nvim_create_autocmd('WinEnter', {
  callback = function()
    if vim.bo.buftype == 'terminal' and is_terminal_cursor_at_bottom() then
      vim.cmd('startinsert')
    end
  end,
})
vim.api.nvim_create_autocmd('WinLeave', {
  callback = function()
    if vim.bo.buftype == 'terminal' then
      vim.cmd('stopinsert')
    end
  end,
})

-- ターミナルバッファ内でクリック等によりカーソル移動しノーマルモードへ落ちた場合、
-- 最下部(プロンプト入力行)ならインサートモードへ戻し、出力結果部分ならノーマルモードのまま維持する
-- (CursorMovedはノーマルモード中のカーソル移動でのみ発火するため、クリック直後のノーマル化を確実に検知できる。
-- <LeftMouse>への直接マッピングはクリック1回目がNeovim内部処理として消費され発火しなかった)
vim.api.nvim_create_autocmd('CursorMoved', {
  callback = function()
    if vim.bo.buftype == 'terminal' then
      if is_terminal_cursor_at_bottom() then
        vim.cmd('startinsert')
      else
        vim.cmd('stopinsert')
      end
    end
  end,
})

-- セッション自動保存/復元(herdr server stop等でnvimが強制終了されても状態を戻すため)。
-- 引数なし起動のときだけ保存・復元する(`nvim <file>`で他ファイルの状態が上書きされないように)。
-- nofile/terminal/neo-tree等のウィンドウはmksessionが自動で除外するため、ファイルの
-- バッファ・分割・カーソル位置のみ復元される。g:panels=1時はパネル構成を再展開するため
-- ファイルだけ(.last)復元する。強制終了でVimLeavePreが走らなくても失われないようCursorHold等でも保存する
local session_enabled = vim.fn.argc() == 0
local session_dir = vim.fn.stdpath('state') .. '/sessions'
local session_key = vim.fn.getcwd():gsub('[/\\:]', '%%')
local session_file = session_dir .. '/' .. session_key .. '.vim'
local last_file_state = session_dir .. '/' .. session_key .. '.last'
vim.opt.sessionoptions = 'buffers,curdir,tabpages,winsize,folds'

local function save_session()
  if not session_enabled then
    return
  end
  local name = vim.api.nvim_buf_get_name(0)
  if vim.bo.buftype ~= '' or name == '' or vim.fn.filereadable(name) == 0 or name:find('/.git/', 1, true) then
    return -- ターミナル・ツリー等の特殊バッファ上では保存しない
  end
  vim.fn.mkdir(session_dir, 'p')
  pcall(vim.fn.writefile, { name }, last_file_state)
  if vim.g.panels ~= 1 then
    pcall(vim.cmd, 'silent! mksession! ' .. vim.fn.fnameescape(session_file))
  end
end

vim.api.nvim_create_autocmd({ 'VimLeavePre', 'CursorHold', 'FocusLost', 'BufWritePost' }, {
  callback = save_session,
})

-- 前回開いていたファイル。.lastを優先し、無ければshadaのoldfiles(カレントディレクトリ配下)
local function last_opened_file()
  if vim.fn.filereadable(last_file_state) == 1 then
    local f = vim.fn.readfile(last_file_state)[1]
    if f and vim.fn.filereadable(f) == 1 then
      return f
    end
  end
  local cwd_prefix = vim.fn.getcwd() .. '/'
  for _, f in ipairs(vim.v.oldfiles) do
    local abs = vim.fn.fnamemodify(f, ':p')
    if abs:sub(1, #cwd_prefix) == cwd_prefix and vim.fn.filereadable(abs) == 1 and not abs:find('/.git/', 1, true) then
      return abs
    end
  end
  return nil
end
_G.__last_opened_file = last_opened_file

vim.api.nvim_create_autocmd('VimEnter', {
  nested = true,
  callback = function()
    if vim.g.panels == 1 or not session_enabled or vim.api.nvim_buf_get_name(0) ~= '' then
      return
    end
    if vim.fn.filereadable(session_file) == 1 and pcall(vim.cmd, 'silent source ' .. vim.fn.fnameescape(session_file)) then
      return
    end
    local f = last_opened_file()
    if f then
      vim.cmd('edit ' .. vim.fn.fnameescape(f))
      pcall(vim.cmd, 'silent! normal! g`"')
    end
  end,
})

-- 現在セッション内で開いたファイルのMRU(直近アクセス順)を独自管理する。
-- vim.v.oldfilesはshadaファイル由来の静的スナップショットのため、
-- セッション中の実際の閲覧順(直前に触ったファイルが先頭)とは必ずしも一致しない対策。
local session_mru = {} -- 絶対パスの配列。先頭が最新
vim.api.nvim_create_autocmd('BufEnter', {
  callback = function()
    local bufname = vim.api.nvim_buf_get_name(0)
    if bufname == '' or vim.bo.buftype ~= '' or vim.fn.filereadable(bufname) == 0 then
      return
    end
    local abs_path = vim.fn.fnamemodify(bufname, ':p')
    for i, p in ipairs(session_mru) do
      if p == abs_path then
        table.remove(session_mru, i)
        break
      end
    end
    table.insert(session_mru, 1, abs_path)
  end,
})

-- Windowsパス(.config\nvim\init.lua等)の"\"がfuzzy matchを阻害するため、
-- matcherへ渡す直前のqueryで"/"へ変換する。
-- 初期表示は最近開いたファイル(session_mru優先 + oldfilesで補完)、入力すると全ファイル検索へ動的切替する。
local function telescope_find_files_win_path()
  local pickers = require('telescope.pickers')
  local finders = require('telescope.finders')
  local conf = require('telescope.config').values

  local find_command = {
    'rg', '--files', '--hidden', '--no-ignore', -- .envなどドットファイル・.gitignore対象も検索対象に含める
    -- '**/'を付与し、gitignore流のルート限定マッチではなく全階層のnode_modules/vendor等を除外する
    '--glob', '!**/.git/*', '--glob', '!**/.history/*', '--glob', '!**/node_modules/*', '--glob', '!**/vendor/*',
  }

  local function recent_files()
    local results = {}
    local seen = {}
    -- カレントディレクトリ配下のみ対象にする
    local cwd_prefix = vim.fn.getcwd() .. '/'
    local function in_cwd(path)
      return vim.fn.fnamemodify(path, ':p'):sub(1, #cwd_prefix) == cwd_prefix
    end

    -- 今セッションで実際に開いた順(直近優先)。session_mru自体が既にMRU順のため未ソート
    for _, abs_path in ipairs(session_mru) do
      if in_cwd(abs_path) and vim.fn.filereadable(abs_path) == 1 then
        local rel = vim.fn.fnamemodify(abs_path, ':.')
        if not seen[rel] then
          seen[rel] = true
          table.insert(results, rel)
        end
      end
    end

    -- 今セッションで未アクセスの過去履歴をshadaのoldfilesから補完(重複はパス表記ゆれ込みでdedup)
    for _, f in ipairs(vim.v.oldfiles) do
      if in_cwd(f) and vim.fn.filereadable(f) == 1 then
        local rel = vim.fn.fnamemodify(f, ':.')
        if not seen[rel] then
          seen[rel] = true
          table.insert(results, rel)
        end
      end
    end

    return results
  end

  -- 全ファイル一覧は初回入力時のみrg実行しキャッシュ(入力毎の再実行を避ける)。
  -- systemlist(同期実行)はUIスレッドをブロックするため、jobstartで非同期実行しfinderをrefreshする
  local all_files_cache = nil
  local job_running = false
  local current_picker

  local function start_all_files_job()
    if job_running or all_files_cache then
      return
    end
    job_running = true
    vim.fn.jobstart(find_command, {
      stdout_buffered = true,
      on_stdout = function(_, data)
        if data then
          all_files_cache = vim.tbl_filter(function(line) return line ~= '' end, data)
        end
      end,
      on_exit = function()
        job_running = false
        if current_picker and not current_picker.closed and all_files_cache then
          current_picker:refresh(finders.new_table({
            results = all_files_cache,
            entry_maker = function(entry)
              return { value = entry, display = entry, ordinal = entry }
            end,
          }), { reset_prompt = false })
        end
      end,
    })
  end

  current_picker = pickers.new({}, {
    prompt_title = 'ファイル検索',
    sorting_strategy = 'ascending', -- 直近ファイルを画面最上部に表示(デフォルトのdescendingだと最下部に来るため)
    finder = finders.new_dynamic({
      entry_maker = function(entry)
        return { value = entry, display = entry, ordinal = entry }
      end,
      fn = function(prompt)
        if not prompt or prompt == '' then
          return recent_files()
        end
        if all_files_cache then
          return all_files_cache
        end
        start_all_files_job()
        return {}
      end,
    }),
    sorter = conf.file_sorter({}),
    previewer = conf.file_previewer({}),
    on_input_filter_cb = function(query)
      return { prompt = query:gsub('\\', '/') }
    end,
  })
  current_picker:find()
end

-- Find References: .gitignore対象のファイルを除外してtelescopeに表示する。
-- 判定はgit check-ignore(--no-index: 追跡済みでもignoreパターン一致なら除外)。git管理外なら除外しない。
local function telescope_lsp_references_no_ignored()
  vim.lsp.buf.references(nil, {
    on_list = function(res)
      local items = res.items
      local paths, seen = {}, {}
      for _, it in ipairs(items) do
        if not seen[it.filename] then
          seen[it.filename] = true
          table.insert(paths, it.filename)
        end
      end
      local r = vim.system({ 'git', 'check-ignore', '--no-index', '--stdin' },
        { stdin = table.concat(paths, '\n') .. '\n', text = true }):wait()
      if r.code == 0 and r.stdout then
        local ignored = {}
        for line in r.stdout:gmatch('[^\n]+') do ignored[line] = true end
        items = vim.tbl_filter(function(it) return not ignored[it.filename] end, items)
      end
      if #items == 0 then
        vim.notify('参照なし', vim.log.levels.INFO)
        return
      end
      require('telescope.pickers').new({}, {
        prompt_title = '参照 (.gitignore除外)',
        finder = require('telescope.finders').new_table({
          results = items,
          entry_maker = require('telescope.make_entry').gen_from_quickfix({}),
        }),
        sorter = require('telescope.config').values.generic_sorter({}),
        previewer = require('telescope.config').values.qflist_previewer({}),
      }):find()
    end,
  })
end

-- ビジュアル選択中の<C-f>は、選択テキストを検索クエリへ自動セットしてファイル内検索を開く
local function telescope_fuzzy_find_with_selection()
  vim.cmd('normal! "vy')
  local selected = vim.fn.getreg('v')
  require('telescope.builtin').current_buffer_fuzzy_find({ default_text = selected })
end

-- herdr連携: herdr内(HERDR_ENV=1)で起動した場合のみ有効。herdr外の挙動は変わらない。
-- ClaudeCodeはnvim内ターミナルではなくherdrの右ペインで動かし(herdrが作業中/承認待ちを検出)、
-- claudecode.nvimはIDE連携(WebSocket: diff表示・選択範囲送信)のみ担当する。
-- external providerのjobは即時終了すると無効扱いになり、トグルのたびにopen()が呼ばれる。
-- そのため生存判定(herdr pane get / agent get)をここで行い、生きていれば再分割せずフォーカスする。
-- Claudeの起動は`herdr pane run`ではなく`herdr agent start`を使う。pane runは新ペインのシェル
-- 初期化完了前に入力が届くと入力が消える(実機で確認)が、agent startはシェルの準備完了を待つ
local herdr = {
  enabled = vim.env.HERDR_ENV == '1' and vim.fn.executable('herdr') == 1,
  pane_id = nil, -- 起動したClaudeペインのID(例: w1:p2)
  agent_name = nil, -- herdr上のエージェント名(例: claude_w1p2)
}

local function herdr_ok(args)
  vim.fn.system(vim.list_extend({ 'herdr' }, args))
  return vim.v.shell_error == 0
end

-- herdrのセッション復元などnvim管理外で既に動いているClaudeを、同一workspace・同一cwdから探す。
-- pane_id未記録のままだと「未起動」と誤判定され、<leader>as等のFocusで別Claudeが重複起動する
local function herdr_find_existing_claude()
  local out = vim.fn.system({ 'herdr', 'agent', 'list' })
  local ok, json = pcall(vim.json.decode, out)
  if vim.v.shell_error ~= 0 or not ok or type(json) ~= 'table' or not json.result then
    return nil
  end
  for _, agent in ipairs(json.result.agents or {}) do
    if agent.agent == 'claude' and agent.workspace_id == vim.env.HERDR_WORKSPACE_ID and agent.cwd == vim.fn.getcwd() then
      return agent.pane_id
    end
  end
end

-- claudecode.nvimのexternal_terminal_cmd。返したコマンドがjobとして実行される
function herdr.claude_terminal_cmd(cmd, env)
  if not herdr.pane_id then
    local existing = herdr_find_existing_claude()
    if existing then
      herdr.pane_id = existing
      herdr.agent_name = existing -- agent focus/getはpane_idもtargetに取れる
    end
  end
  local pane_id = herdr.pane_id
  if pane_id and herdr_ok({ 'pane', 'get', pane_id }) then
    if herdr_ok({ 'agent', 'get', herdr.agent_name }) then
      return { 'herdr', 'agent', 'focus', herdr.agent_name } -- 起動済み: フォーカスのみ
    end
  else
    -- 新ペインのプロセスへIDE接続用環境変数(CLAUDE_CODE_SSE_PORT等)を渡すため--envで明示する
    -- (jobstartのenvは、herdrサーバーが起動するペインには届かない)
    local split = { 'herdr', 'pane', 'split', '--current', '--direction', 'right', '--focus', '--cwd', vim.fn.getcwd() }
    for key, value in pairs(env or {}) do
      vim.list_extend(split, { '--env', key .. '=' .. value })
    end
    local out = vim.fn.system(split)
    local ok, json = pcall(vim.json.decode, out)
    pane_id = ok and json and json.result and json.result.pane and json.result.pane.pane_id
    if vim.v.shell_error ~= 0 or not pane_id then
      vim.notify('herdr pane split失敗: ' .. vim.trim(out), vim.log.levels.ERROR)
      return nil
    end
    herdr.pane_id = pane_id
    herdr.agent_name = 'claude_' .. pane_id:gsub('[^%w]', ''):lower() -- 名前規則: [a-z][a-z0-9_-]{0,31}
  end
  -- ペインは存在するがClaudeが未起動(新規 or Claude終了後)。cmdは'claude <引数...>'形式
  local args = vim.split(cmd, '%s+', { trimempty = true })
  if args[1] == 'claude' then
    table.remove(args, 1)
  end
  local start = { 'herdr', 'agent', 'start', herdr.agent_name, '--kind', 'claude', '--pane', pane_id, '--timeout', '30000' }
  if #args > 0 then
    table.insert(start, '--')
    vim.list_extend(start, args)
  end
  -- 新規ペインはシェルのプロンプトが出る前に入力すると消える(agent startでも再現)ため、
  -- プロンプト記号(`$ `等)が画面に出るまで待ってから起動する。待機失敗(タイムアウト)でも起動は試みる
  local wait = { 'herdr', 'pane', 'wait-output', pane_id, '--regex', '[$#%>] ', '--timeout', '20000' }
  local function quote(parts)
    return table.concat(vim.tbl_map(vim.fn.shellescape, parts), ' ')
  end
  return { 'sh', '-c', quote(wait) .. ' >/dev/null 2>&1; ' .. quote(start) }
end

-- ==========================================================
-- 2. lazy.nvim (Plugin Management)
-- ==========================================================
local lazypath = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    'git', 'clone', '--filter=blob:none',
    'https://github.com/folke/lazy.nvim.git',
    '--branch=stable',
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

require('lazy').setup({

  -- --- 外観・UI ---
  { 'tomasr/molokai' },
  {
    'itchyny/lightline.vim',
    init = function()
      -- Copilotの状態をステータスライン右側に常時表示する(無効・エラー時は赤)。
      -- 状態判定は _G.__copilot_status(want_ng)(「3. 外観・挙動設定」で定義)。
      vim.cmd([[
        function! LightlineCopilotOk() abort
          return luaeval('_G.__copilot_status(false)')
        endfunction
        function! LightlineCopilotNg() abort
          return luaeval('_G.__copilot_status(true)')
        endfunction
      ]])
      vim.g.lightline = {
        active = {
          right = {
            { 'lineinfo' },
            { 'percent' },
            { 'fileformat', 'fileencoding', 'filetype' },
            { 'copilot_ng', 'copilot_ok' }, -- 先頭が右端。右側セクションの最左に出す
          },
        },
        component_function = { copilot_ok = 'LightlineCopilotOk' },
        component_expand = { copilot_ng = 'LightlineCopilotNg' },
        component_type = { copilot_ng = 'error' },
      }
    end,
  },
  {
    'lukas-reineke/indent-blankline.nvim',
    main = 'ibl',
    opts = {},
  },
  { 'bronson/vim-trailing-whitespace' },
  {
    'MeanderingProgrammer/render-markdown.nvim',
    dependencies = { 'nvim-treesitter/nvim-treesitter', 'nvim-tree/nvim-web-devicons' },
    ft = 'markdown',
    opts = {
      -- anti_concealはカーソル行のみ常に生表示にする機能(デフォルト全モード有効)。
      -- normalモードでも効いてカーソル位置だけ表示が崩れるため無効化する。
      -- insertモードはrender_modes(既定n/c/t)対象外で元々生表示のため据え置き
      anti_conceal = {
        disabled_modes = { 'n' },
      },
    },
  },
  {
    'petertriho/nvim-scrollbar',
    dependencies = { 'lewis6991/gitsigns.nvim' },
    opts = {
      handlers = {
        gitsigns = true, -- gitsigns.nvimの変更箇所をスクロールバーへマーク表示
      },
    },
  },
  {
    'Bekaboo/dropbar.nvim', -- パンくずリスト(winbar)
    event = 'BufReadPost', -- 初期表示からwinbarへパンくずを出すため即時ロード
    opts = {},
    keys = {
      { '<leader>;', function() require('dropbar.api').pick() end, desc = 'Dropbar: パンくずをジャンプ選択' },
    },
  },
  {
    'folke/which-key.nvim', -- キーマップ入力中の候補ポップアップ
    event = 'VeryLazy',
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    opts = {
      delay = 300, -- <leader>等の押下からポップアップ表示までのms
      spec = {
        { '<leader>a', group = 'Claude' },
        { '<leader>f', group = '検索' },
        { '<leader>l', group = 'Laravel' },
        { '<leader>s', group = '置換' },
        { '<leader>t', group = 'ターミナル' },
        { '<leader>x', group = '診断' },
      },
    },
    keys = {
      { '<leader>/', function() require('which-key').show({ global = false }) end, desc = 'which-key: バッファのキーマップ一覧' },
    },
  },

  -- --- 開発サポート ---
  {
    'nvim-treesitter/nvim-treesitter',
    lazy  = false, -- lazy-loading非対応プラグインのため即時ロード必須
    build = ':TSUpdate',
    config = function()
      -- blade は公式パーサー一覧に無いため TSUpdate 時にカスタム登録する
      vim.api.nvim_create_autocmd('User', {
        pattern = 'TSUpdate',
        callback = function()
          require('nvim-treesitter.parsers').blade = {
            install_info = {
              url     = 'https://github.com/EmranMR/tree-sitter-blade',
              queries = 'queries',
            },
          }
        end,
      })
      vim.filetype.add({ pattern = { ['.*%.blade%.php'] = 'blade' } })

      local ts_filetypes = { 'javascript', 'typescript', 'tsx', 'php', 'html', 'css', 'json', 'lua', 'vim', 'blade', 'markdown', 'markdown_inline' }
      require('nvim-treesitter').install(ts_filetypes)
      -- FileType はパーサー名ではなくfiletype名で一致させる(tsx→typescriptreact, jsx→javascriptreact。
      -- 言語名への対応は nvim-treesitter が登録済み)
      local ts_start_filetypes = vim.tbl_filter(function(ft)
        return ft ~= 'tsx'
      end, ts_filetypes)
      vim.list_extend(ts_start_filetypes, { 'typescriptreact', 'javascriptreact' })
      vim.api.nvim_create_autocmd('FileType', {
        pattern = ts_start_filetypes,
        callback = function()
          -- パーサー未取得(インストール未完了)時にエラーで落ちないようにする
          pcall(vim.treesitter.start)
        end,
      })
    end,
  },
  {
    'windwp/nvim-ts-autotag',
    dependencies = { 'nvim-treesitter/nvim-treesitter' },
    opts = {},
  },
  {
    'alvan/vim-closetag',
    init = function()
      vim.g.closetag_filenames = '*.html,*.xhtml,*.phtml,*.erb,*.php'
    end,
  },
  {
    'adalessa/laravel.nvim',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-telescope/telescope.nvim',
      'MunifTanjim/nui.nvim',
      'nvim-neotest/nvim-nio',
    },
    keys = {
      { '<leader>la', function() Laravel.pickers.artisan() end, desc = 'Laravel: Artisan Picker' },
      { '<leader>lr', function() Laravel.pickers.routes() end, desc = 'Laravel: Routes Picker' },
      { '<leader>lo', function() Laravel.pickers.related() end, desc = 'Laravel: Related Picker' },
      {
        'gf',
        function()
          if Laravel.app('gf').cursorOnResource() then
            return "<cmd>lua Laravel.commands.run('gf')<cr>"
          end
          return 'gf'
        end,
        expr = true, noremap = true, desc = 'Laravel: Go to resource(view/route/config等へジャンプ)',
      },
    },
    ft = { 'php', 'blade' },
    event = { 'BufEnter composer.json' },
    opts = {},
  },

  {
    'akinsho/git-conflict.nvim',
    version = '*',
    opts = {}, -- コンフリクトマーカーのハイライトとco/ct/cb/c0(ours/theirs/both/none選択)・]x/[x(次/前へ移動)を有効化
  },
  {
    'lewis6991/gitsigns.nvim',
    opts = {
      current_line_blame = true, -- カーソル行の最終コミット情報(日時・作成者・要約)を行末に透かし表示
      current_line_blame_opts = {
        delay = 300,
      },
      current_line_blame_formatter = '<author>, <author_time:%Y-%m-%d %H:%M> - <summary>',
    },
  },
  {
    'MagicDuck/grug-far.nvim', -- 検索/置換(プロジェクト横断)
    opts = {
      windowCreationCommand = [[lua vim.api.nvim_open_win(0, true, {relative='editor', width=math.floor(vim.o.columns*0.8), height=math.floor(vim.o.lines*0.8), row=math.floor(vim.o.lines*0.1), col=math.floor(vim.o.columns*0.1), style='minimal', border='rounded'})]],
    },
    cmd = 'GrugFar',
    keys = {
      { '<leader>sr', '<cmd>GrugFar<cr>', desc = 'grug-far: 検索/置換' },
    },
  },
  {
    'kdheepak/lazygit.nvim',
    dependencies = { 'nvim-lua/plenary.nvim' },
    cmd = { 'LazyGit', 'LazyGitFilterCurrentFile' },
    keys = {
      { ',st', '<cmd>LazyGit<cr>', desc = 'LazyGit起動' },
      { '<leader>g', '<cmd>LazyGit<cr>', desc = 'LazyGit起動' },
      { '<leader>G', '<cmd>LazyGitFilterCurrentFile<cr>', desc = 'LazyGit(現在ファイルの履歴)' },
    },
  },

  -- --- LSP (旧 tsuquyomi / syntastic 後継) ---
  {
    'mason-org/mason.nvim',
    opts = {},
  },
  {
    'mason-org/mason-lspconfig.nvim',
    dependencies = { 'mason-org/mason.nvim', 'neovim/nvim-lspconfig', 'saghen/blink.cmp' },
    config = function()
      vim.lsp.config('*', {
        capabilities = require('blink.cmp').get_lsp_capabilities(),
      })
      require('mason-lspconfig').setup({
        ensure_installed = { 'ts_ls', 'phpactor', 'html', 'cssls', 'jsonls' },
      })
    end,
  },
  {
    'neovim/nvim-lspconfig',
    config = function()
      vim.api.nvim_create_autocmd('LspAttach', {
        group = vim.api.nvim_create_augroup('LspKeymaps', { clear = true }),
        callback = function(args)
          local opts = { buffer = args.buf, silent = true }
          vim.keymap.set('n', 'gd', vim.lsp.buf.definition, opts)
          vim.keymap.set('n', '<C-LeftMouse>', function()
            local mouse = vim.fn.getmousepos()
            vim.api.nvim_win_set_cursor(mouse.winid, { mouse.line, mouse.column - 1 })
            vim.lsp.buf.definition()
          end, opts)
          vim.keymap.set('n', 'K', vim.lsp.buf.hover, opts)
          vim.keymap.set('n', 'gr', telescope_lsp_references_no_ignored, opts)
          vim.keymap.set('n', '<leader>rn', vim.lsp.buf.rename, opts)
          vim.keymap.set('n', '<leader>ca', vim.lsp.buf.code_action, opts)
          vim.keymap.set('n', '[d', vim.diagnostic.goto_prev, opts)
          vim.keymap.set('n', ']d', vim.diagnostic.goto_next, opts)
        end,
      })
    end,
  },
  {
    -- Markdownの画像リンクにカーソルを乗せるとフロートで画像表示する
    -- (Kitty graphics protocol対応端末が必要。herdr経由のGhosttyで動作。変換にImageMagick(magick)が必要)
    'folke/snacks.nvim',
    priority = 1000,
    lazy = false,
    opts = {
      image = {
        enabled = true,
        doc = { enabled = true, inline = false, float = true },
      },
    },
  },
  {
    'coder/claudecode.nvim',
    dependencies = { 'folke/snacks.nvim' },
    opts = {
      terminal_cmd = 'claude --agent evolver',
      -- herdr内ではClaudeをherdrの右ペインで動かす(上記herdr連携)。外では従来のnativeターミナル
      -- マウスドラッグでの範囲選択中、CursorMoved高頻度発火→selection_changedの
      -- WebSocket送信が詰まりread error(画面フリーズ)を誘発するため、selection
      -- tracking自体を無効化する。副作用: <leader>as(visual選択の自動送信)は使えなく
      -- なるため、選択範囲を送りたい場合は :ClaudeCodeSend を選択後に手動実行する
      track_selection = false,
      terminal = {
        provider = herdr.enabled and 'external' or nil,
        provider_opts = { external_terminal_cmd = herdr.enabled and herdr.claude_terminal_cmd or nil },
        -- プラグインは0〜1の比率のみ受け付ける(65等の絶対列数は警告で無視)。起動時の列数から65列相当を算出し、
        -- 以降はwinfixwidthで幅を固定する
        split_width_percentage = math.min(0.9, 65 / vim.o.columns),
        diff_split_width_percentage = math.min(0.9, 65 / vim.o.columns), -- diff表示時も同じ幅を維持
        snacks_win_opts = {
          wo = { winfixwidth = true }, -- Snacksのsplitはon_resize時に幅再計算しないため、
          -- 他ウィンドウの縮小/拡大時にVimネイティブの比例リサイズ対象から外し幅を固定する
        },
      },
      diff_opts = {
        layout = 'unified', -- 新規分割せず現在バッファ内に差分表示
        auto_resize_terminal = true, -- diff展開時のwincmd均等化後、0.30へ戻すため必須
        keep_terminal_focus = true, -- diff展開後もClaudeCodeパネルへフォーカス・インサートモードを維持する
      },
    },
    config = function(_, opts)
      require('claudecode').setup(opts)

      -- プラグイン標準のdiff表示先選定(find_main_editor_window)は自前のPRパネル(ft=ghpr)を
      -- 除外対象に持たず、list_wins順で最初に当たるそれへdiffを開いてしまう。
      -- 中央のファイル表示パネル(is_file_winマーカー)を優先し、ghprは候補から外す。
      -- diff_inline.luaはdiff._find_main_editor_windowをモジュール経由で呼ぶため差し替えが効く
      local diff = require('claudecode.diff')
      local orig_find_main_editor_window = diff._find_main_editor_window
      -- 複数ファイルのdiffが同時に開く場合、2件目以降は既存diffウィンドウを表示先に選ぶ
      -- (init側のOpenedハンドラが縦積みに移動する)。元ファイルパネルは1件目で閉じ済みのため、
      -- 標準の選定に任せると別カラムが増えてレイアウトが崩れる
      _G.__claudecode_open_diffs = _G.__claudecode_open_diffs or {}
      diff._find_main_editor_window = function()
        for _, win in pairs(_G.__claudecode_open_diffs) do
          if vim.api.nvim_win_is_valid(win) then
            return win
          end
        end
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          if vim.w[win].is_file_win and not vim.wo[win].diff then
            return win
          end
        end
        local win = orig_find_main_editor_window()
        if win and vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'ghpr' then
          return nil
        end
        return win
      end
    end,
    init = function()
      -- 以下、diff表示(ClaudeCodeDiffOpened/Closed)時のwincmd均等化によって
      -- neo-tree幅・WSLターミナル・ファイルパネルのレイアウトが崩れるのを防ぐ処理。
      -- プラグイン本体は無改造。
      local wsl_term_buf = nil

      local function find_win_by_marker(marker)
        for _, win in ipairs(vim.api.nvim_list_wins()) do
          if vim.w[win][marker] then
            return win
          end
        end
        return nil
      end

      -- ClaudeCodeパネルへフォーカス+インサートモードを戻す(複数回リトライで保険)
      local function ensure_claudecode_terminal_insert()
        local function try_focus()
          local ok, term = pcall(require, 'claudecode.terminal')
          if not ok then
            return
          end
          local term_buf = term.get_active_terminal_bufnr()
          if not term_buf then
            return
          end
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_buf(win) == term_buf then
              vim.api.nvim_set_current_win(win)
              if vim.fn.mode() ~= 't' and vim.fn.mode() ~= 'i' then
                vim.cmd('startinsert')
              end
              break
            end
          end
        end
        for _, delay in ipairs({ 0, 50, 150, 300 }) do
          vim.defer_fn(try_focus, delay)
        end
      end

      -- diff表示中はneo-tree revealのInvalid window idクラッシュを防ぐため一時停止する
      -- (再開はファイル再表示処理の最後)
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffOpened',
        callback = function()
          vim.g.__claudecode_skip_neotree_reveal = true
        end,
      })

      -- diff表示時は元ファイルパネルを閉じdiffパネルのみ表示(全幅化)。
      -- 終了後、閉じたファイルをis_file_winマーカーの位置へ再度開く。
      local hidden_diff_file_path = nil
      -- ウィンドウを閉じるとwinfixwidth指定済みのneo-treeへ空きスペースが
      -- 誤って譲渡され幅が広がることがあるため、閉じる前の幅を記憶し後で戻す
      local neotree_width_before_diff = nil

      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffOpened',
        callback = function(args)
          local data = args.data or {}
          local target_win = data.target_window
          local diff_win = data.diff_window
          if not target_win or not diff_win or target_win == diff_win then
            return
          end
          if not vim.api.nvim_win_is_valid(target_win) or not vim.api.nvim_win_is_valid(diff_win) then
            return
          end
          -- 2件目以降: 表示先が既存diffウィンドウ。閉じるとbufhidden=wipeで先行diffが
          -- rejectされるため閉じず、同じカラム内へ縦積みに移動する
          local open_diffs = _G.__claudecode_open_diffs
          for _, win in pairs(open_diffs) do
            if win == target_win then
              pcall(vim.fn.win_splitmove, diff_win, target_win, { vertical = false })
              open_diffs[data.tab_name] = diff_win
              -- 縦積みした全diffの高さを均等化(合計高さは維持)
              local wins = {}
              local total = 0
              for _, w in pairs(open_diffs) do
                if vim.api.nvim_win_is_valid(w) then
                  table.insert(wins, w)
                  total = total + vim.api.nvim_win_get_height(w)
                end
              end
              for _, w in ipairs(wins) do
                pcall(vim.api.nvim_win_set_height, w, math.floor(total / #wins))
              end
              return
            end
          end
          open_diffs[data.tab_name] = diff_win
          hidden_diff_file_path = data.file_path
          local neotree_win = nil
          for _, win in ipairs(vim.api.nvim_list_wins()) do
            if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'neo-tree' then
              neotree_win = win
              break
            end
          end
          if neotree_win then
            neotree_width_before_diff = vim.api.nvim_win_get_width(neotree_win)
          end
          vim.api.nvim_win_close(target_win, false)
        end,
      })
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffClosed',
        callback = function(args)
          local data = args.data or {}
          _G.__claudecode_open_diffs[data.tab_name] = nil
          -- 他のdiffが残っている間は元ファイル再表示しない(最後のdiff終了時に復元)
          if next(_G.__claudecode_open_diffs) ~= nil then
            return
          end
          local file_path = hidden_diff_file_path
          hidden_diff_file_path = nil
          if not file_path or file_path == '' then
            return
          end
          vim.schedule(function()
            -- 再表示中もneo-tree revealのInvalid window idクラッシュを防ぐため停止する
            vim.g.__claudecode_skip_neotree_reveal = true

            local file_win = find_win_by_marker('is_file_win')
            if not file_win or not vim.api.nvim_win_is_valid(file_win) then
              -- マーカー付きウィンドウが残ってない場合、terminal/neo-tree以外の
              -- 適当なウィンドウを探して代用する
              for _, win in ipairs(vim.api.nvim_list_wins()) do
                local buf = vim.api.nvim_win_get_buf(win)
                local buftype = vim.bo[buf].buftype
                local ft = vim.bo[buf].filetype
                if buftype ~= 'terminal' and ft ~= 'neo-tree' and ft ~= 'ghpr' then
                  file_win = win
                  break
                end
              end
            end

            if file_win and vim.api.nvim_win_is_valid(file_win) then
              vim.api.nvim_set_current_win(file_win)
            else
              -- 表示先が1つも残ってない場合は新規作成。カレントがneo-treeだと
              -- 分割時に幅・表示モードが崩れるため、先にneo-tree以外へ退避する
              if vim.bo.filetype == 'neo-tree' then
                for _, win in ipairs(vim.api.nvim_list_wins()) do
                  if vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= 'neo-tree' then
                    vim.api.nvim_set_current_win(win)
                    break
                  end
                end
              end
              vim.cmd('vsplit')
            end
            vim.cmd('edit ' .. vim.fn.fnameescape(file_path))
            vim.w[0].is_file_win = true

            vim.schedule(function()
              vim.g.__claudecode_skip_neotree_reveal = false
            end)
          end)
        end,
      })

      -- ターミナルはdiff表示中一時非表示にし、diff終了後30%高さで復元する
      -- (ファイル再表示処理の後に登録し、is_file_win復元済みの状態で高さ計算する)
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffOpened',
        callback = function()
          local win = find_win_by_marker('is_wsl_terminal')
          if not win or not vim.api.nvim_win_is_valid(win) then
            return
          end
          wsl_term_buf = vim.api.nvim_win_get_buf(win)
          vim.api.nvim_win_close(win, false)
        end,
      })
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffClosed',
        callback = function()
          if next(_G.__claudecode_open_diffs) ~= nil then
            return -- 他のdiffが残っている間はターミナルを復元しない
          end
          vim.schedule(function()
            if not wsl_term_buf or not vim.api.nvim_buf_is_valid(wsl_term_buf) then
              return
            end
            for _, win in ipairs(vim.api.nvim_list_wins()) do
              if vim.api.nvim_win_get_buf(win) == wsl_term_buf then
                wsl_term_buf = nil
                return -- 既に表示済み
              end
            end
            local file_win = find_win_by_marker('is_file_win')
            if file_win and vim.api.nvim_win_is_valid(file_win) then
              vim.api.nvim_set_current_win(file_win)
            end
            vim.cmd('belowright sbuffer ' .. wsl_term_buf)
            vim.w[0].is_wsl_terminal = true
            vim.api.nvim_win_set_height(0, 15)
            wsl_term_buf = nil
            ensure_claudecode_terminal_insert() -- sbufferでフォーカスが奪われるため即座に戻す
          end)
        end,
      })

      -- 再表示処理完了後、diff表示前のneo-tree幅へ戻す
      -- (他のDiffClosedハンドラより後に登録し、schedule済みキューの最後で実行する)
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffClosed',
        callback = function()
          if next(_G.__claudecode_open_diffs) ~= nil then
            return -- 他のdiffが残っている間は幅を戻さない
          end
          local width = neotree_width_before_diff
          neotree_width_before_diff = nil
          if not width then
            return
          end
          vim.schedule(function()
            for _, win in ipairs(vim.api.nvim_list_wins()) do
              if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == 'neo-tree' then
                pcall(vim.api.nvim_win_set_width, win, width)
                break
              end
            end
          end)
        end,
      })

      -- reveal停止フラグの保険復帰。早期returnでフラグが立ちっぱなしにならないよう
      -- diff終了ごとに必ず最後にfalseへ戻す
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffClosed',
        callback = function()
          vim.schedule(function()
            vim.g.__claudecode_skip_neotree_reveal = false
          end)
        end,
      })

      -- diff表示後、プラグイン純正のkeep_terminal_focusだけだと他のレイアウト調整
      -- (resize/wincmd=等)や非同期のジョブ出力とタイミングが競合しノーマルモードへ
      -- 戻ることがあるため、時間差を空けて複数回リトライしインサートモードへ戻す保険をかける
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffOpened',
        callback = ensure_claudecode_terminal_insert,
      })

      -- WSLターミナル再表示(belowright sbuffer)でフォーカスが奪われるため、
      -- diff終了時の再表示処理がすべて終わった後にClaudeCodeパネルへ戻す
      vim.api.nvim_create_autocmd('User', {
        pattern = 'ClaudeCodeDiffClosed',
        callback = ensure_claudecode_terminal_insert,
      })
    end,
    cmd = { 'ClaudeCode', 'ClaudeCodeFocus', 'ClaudeCodeSend', 'ClaudeCodeDiffAccept', 'ClaudeCodeDiffDeny' },
    keys = {
      { '<leader>ac', '<cmd>ClaudeCode<cr>', desc = 'Toggle Claude' },
      { '<leader>af', '<cmd>ClaudeCodeFocus<cr>', desc = 'Focus Claude' },
      { '<leader>as', '<cmd>ClaudeCodeSend<cr>', mode = 'v', desc = 'Send to Claude' },
      {
        '<leader>as',
        function()
          vim.cmd('ClaudeCodeTreeAdd')
          vim.cmd('ClaudeCodeFocus') -- 送信先パネル(ClaudeCode)へカーソル移動
        end,
        ft = { 'neo-tree' }, desc = 'Add file to Claude context',
      },
      { '<leader>aa', '<cmd>ClaudeCodeDiffAccept<cr>', desc = 'Accept diff' },
      { '<leader>ad', '<cmd>ClaudeCodeDiffDeny<cr>', desc = 'Deny diff' },
    },
  },

  -- --- フォーマット・Lint ---
  {
    'stevearc/conform.nvim',
    event = { 'BufWritePre' },
    cmd = { 'ConformInfo' },
    opts = {
      formatters_by_ft = {
        javascript = { 'prettier' },
        typescript = { 'prettier' },
        javascriptreact = { 'prettier' },
        typescriptreact = { 'prettier' },
        css = { 'prettier' },
        html = { 'prettier' },
        json = { 'prettier' },
        php = { 'pint' },
      },
      format_on_save = { timeout_ms = 2000, lsp_fallback = true },
    },
  },
  {
    'mfussenegger/nvim-lint',
    event = { 'BufWritePost', 'BufReadPost', 'InsertLeave' },
    config = function()
      require('lint').linters_by_ft = {
        javascript = { 'eslint' },
        typescript = { 'eslint' },
        javascriptreact = { 'eslint' },
        typescriptreact = { 'eslint' },
        php = { 'phpcs' },
      }
      -- 未使用変数だけを検出するローカル専用ruleset(プロジェクトには影響しない)
      local phpcs = require('lint').linters.phpcs
      phpcs.cmd = vim.fn.expand('~/.config/composer/vendor/bin/phpcs')
      phpcs.args = {
        '-q',
        '--report=json',
        '--standard=' .. vim.fn.stdpath('config') .. '/phpcs/ruleset.xml',
        '-',
      }
      vim.api.nvim_create_autocmd({ 'BufWritePost', 'BufReadPost', 'InsertLeave' }, {
        callback = function()
          require('lint').try_lint()
        end,
      })
    end,
  },

  -- --- ファイラー・検索 ---
  {
    'nvim-neo-tree/neo-tree.nvim',
    branch = 'v3.x',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-tree/nvim-web-devicons',
      'MunifTanjim/nui.nvim',
    },
    lazy = false, -- VimEnter autocmd(ツリー/ClaudeCode自動表示)を起動時に確実に登録するため即時ロード
    cmd = 'Neotree',
    -- <C-n>/<leader>eはgit_statusパネルも連動させるためconfig内でtoggle_neotree_panelsへ紐付ける
    opts = {
      close_if_last_window = true,
      filesystem = {
        hijack_netrw_behavior = 'disabled', -- ディレクトリ引数起動時のneo-tree自動オープンを止める(デフォルト非表示)
        use_libuv_file_watcher = true, -- ファイル追加/削除/変更を監視して自動更新(Shift+R不要)。Claudeが作ったファイルも反映される
        filtered_items = {
          visible = true, -- 隠しファイルも表示 (旧NERDTreeShowHidden相当)
        },
      },
      git_status = {
        window = {
          position = 'current', -- filesystemウィンドウ下の自前分割に埋め込む(position='left'は1タブ1枠のため重ね表示不可)
          -- position='current'時、標準の"open"はget_appropriate_windowを経由せず
          -- カレントウィンドウ(=git_statusパネル自身)にファイルを開いてしまうため、
          -- ファイル表示用ウィンドウへ明示的に開く独自コマンドへ差し替える
          mappings = {
            ['<cr>'] = 'open_in_file_win',
            ['<2-LeftMouse>'] = 'open_in_file_win',
          },
        },
        commands = {
          open_in_file_win = function(state)
            local node = state.tree:get_node()
            if not node then
              return
            end
            if node.type == 'directory' then
              -- フォルダはファイルウィンドウへ逃がさず通常のtoggle_node(開閉)に委譲
              require('neo-tree.sources.common.commands').toggle_node(state)
              return
            end
            local path = node.path or node:get_id()

            -- ファイル表示パネル(専用ウィンドウ、無ければneo-tree/ターミナル以外の
            -- 最初の通常ウィンドウ)にも選択ファイルを通常表示させる
            local target_win
            for _, win in ipairs(vim.api.nvim_list_wins()) do
              if vim.api.nvim_win_is_valid(win) and vim.w[win].is_file_win then
                target_win = win
                break
              end
            end
            if not target_win then
              for _, win in ipairs(vim.api.nvim_list_wins()) do
                local buf = vim.api.nvim_win_get_buf(win)
                if vim.bo[buf].filetype ~= 'neo-tree' and vim.bo[buf].buftype == '' then
                  target_win = win
                  break
                end
              end
            end
            if target_win and vim.api.nvim_win_is_valid(target_win) then
              vim.api.nvim_win_call(target_win, function()
                vim.cmd('edit ' .. vim.fn.fnameescape(path))
              end)
            end

            -- filesystemパネル側でも同じファイルをreveal(ハイライト)する。
            -- action='focus'はneo-treeウィンドウへフォーカスを奪うため、reveal後は元のウィンドウへ戻す
            local origin_win = vim.api.nvim_get_current_win()
            local ok_cmd, neotree_command = pcall(require, 'neo-tree.command')
            if ok_cmd then
              neotree_command.execute({
                action = 'focus',
                source = 'filesystem',
                position = 'left',
                reveal = true,
                reveal_file = path,
                reveal_force_cwd = true,
              })
            end
            if vim.api.nvim_win_is_valid(origin_win) then
              vim.api.nvim_set_current_win(origin_win)
            end
          end,
        },
      },
    },
    config = function(_, opts)
      require('neo-tree').setup(opts)

      -- git_statusパネルの右クリックメニュー(Show Diff)から呼ぶ。HEADとワーキングツリーをfloatで比較表示する
      _G.__git_status_show_diff = function(path)
        -- show-toplevel は実体パスを返すため、symlink経由のパスは先に実体へ解決する
        path = vim.uv.fs_realpath(path) or path
        -- HEAD時点の内容(左)とワーキングツリーの内容(右)をfloatの左右splitで
        -- 比較表示する。`git show HEAD:relpath`はgitルートからの相対パスが必要なため
        -- 変換する。新規/追跡外ファイル等HEADに存在しない場合は左を空として扱う。
        local git_root = vim.fn.systemlist({
          'git', '-C', vim.fn.fnamemodify(path, ':h'), 'rev-parse', '--show-toplevel',
        })[1]
        local relpath = path
        if vim.v.shell_error == 0 and git_root and git_root ~= '' then
          relpath = path:sub(#git_root + 2)
        end

        local head_content = vim.fn.systemlist({ 'git', 'show', 'HEAD:' .. relpath })
        if vim.v.shell_error ~= 0 then
          head_content = {}
        end
        local work_content = vim.fn.filereadable(path) == 1 and vim.fn.readfile(path) or {}

        if #head_content == 0 and #work_content == 0 then
          vim.notify('差分を表示できません: ' .. path, vim.log.levels.WARN)
          return
        end

        -- 前回開いたdiff floatが残っていれば閉じてから新規に開く
        if _G.__git_status_diff_wins then
          pcall(vim.api.nvim_win_close, _G.__git_status_diff_wins.left, true)
          pcall(vim.api.nvim_win_close, _G.__git_status_diff_wins.right, true)
          _G.__git_status_diff_wins = nil
        end

        local buf_left = vim.api.nvim_create_buf(false, true)
        local buf_right = vim.api.nvim_create_buf(false, true)
        for _, buf in ipairs({ buf_left, buf_right }) do
          vim.bo[buf].buftype = 'nofile'
          vim.bo[buf].bufhidden = 'wipe'
        end
        pcall(vim.api.nvim_buf_set_name, buf_left, 'diff://head/' .. path)
        pcall(vim.api.nvim_buf_set_name, buf_right, 'diff://working/' .. path)
        vim.api.nvim_buf_set_lines(buf_left, 0, -1, false, head_content)
        vim.api.nvim_buf_set_lines(buf_right, 0, -1, false, work_content)
        local ft = vim.filetype.match({ filename = path })
        if ft then
          vim.bo[buf_left].filetype = ft
          vim.bo[buf_right].filetype = ft
        end

        local ui = vim.api.nvim_list_uis()[1] or { width = 80, height = 24 }
        local total_width = math.min(math.max(math.floor(ui.width * 0.9), 60), 200)
        local max_lines = math.max(#head_content, #work_content)
        local height = math.min(math.max(max_lines + 2, 10), math.floor(ui.height * 0.8))
        local width = math.floor((total_width - 1) / 2)
        local row = math.floor((ui.height - height) / 2)
        local col = math.floor((ui.width - total_width) / 2)

        local win_left = vim.api.nvim_open_win(buf_left, true, {
          relative = 'editor',
          style = 'minimal',
          border = 'rounded',
          width = width,
          height = height,
          row = row,
          col = col,
          title = ' HEAD ',
          title_pos = 'center',
        })
        local win_right = vim.api.nvim_open_win(buf_right, true, {
          relative = 'editor',
          style = 'minimal',
          border = 'rounded',
          width = width,
          height = height,
          row = row,
          col = col + width + 2,
          title = ' Working Tree ',
          title_pos = 'center',
        })
        _G.__git_status_diff_wins = { left = win_left, right = win_right }

        vim.api.nvim_win_call(win_left, function() vim.cmd('diffthis') end)
        vim.api.nvim_win_call(win_right, function() vim.cmd('diffthis') end)
        vim.wo[win_left].wrap = false
        vim.wo[win_right].wrap = false

        local function close_both()
          pcall(vim.api.nvim_win_close, win_left, true)
          pcall(vim.api.nvim_win_close, win_right, true)
          _G.__git_status_diff_wins = nil
        end
        for _, buf in ipairs({ buf_left, buf_right }) do
          vim.keymap.set('n', 'q', close_both, { buffer = buf, silent = true, nowait = true })
          vim.keymap.set('n', '<Esc>', close_both, { buffer = buf, silent = true, nowait = true })
        end
      end

      -- ---- GitHub PR一覧パネル(git_statusパネルのさらに下、g:panels=1時のみ) ----
      -- neo-tree sourceではなく自前のスクラッチバッファ(filetype='ghpr')で実装する。
      -- 'gh pr list'の結果を表示し、右クリックメニュー(PopUpGhPr)でOpen Github/PR Checkoutを行う
      local ghpr = { win = nil, buf = nil, items = {}, cwd = nil, last_fetch = 0 }

      local function ghpr_open_url(url)
        if vim.fn.has('mac') == 1 then
          vim.fn.system('open ' .. vim.fn.shellescape(url))
        elseif vim.env.WSL_DISTRO_NAME then
          vim.fn.system('explorer.exe ' .. vim.fn.shellescape(url))
        else
          vim.notify('Open Github: mac/WSL以外は未対応', vim.log.levels.WARN)
        end
      end

      local function ghpr_render(lines, items)
        local buf = ghpr.buf
        if not (buf and vim.api.nvim_buf_is_valid(buf)) then
          return
        end
        ghpr.items = items or {}
        vim.bo[buf].modifiable = true
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.bo[buf].modifiable = false
        for i, item in ipairs(ghpr.items) do
          vim.api.nvim_buf_add_highlight(buf, -1, item.isDraft and 'Comment' or 'Number', i - 1, 0, #('#' .. item.number))
        end
      end

      local function ghpr_refresh()
        if not (ghpr.buf and vim.api.nvim_buf_is_valid(ghpr.buf)) then
          return
        end
        ghpr.last_fetch = vim.uv.now()
        if vim.fn.executable('gh') == 0 then
          ghpr_render({ '(gh コマンドが見つかりません)' })
          return
        end
        vim.system(
          { 'gh', 'pr', 'list', '--limit', '30', '--json', 'number,title,isDraft,url,headRefName' },
          { cwd = ghpr.cwd, text = true },
          vim.schedule_wrap(function(res)
            if res.code ~= 0 then
              ghpr_render({ '(PR取得失敗: gh auth/リモートを確認)' })
              return
            end
            local ok, items = pcall(vim.json.decode, res.stdout)
            if not ok or type(items) ~= 'table' then
              ghpr_render({ '(PR取得失敗: 応答を解析できません)' })
              return
            end
            if #items == 0 then
              ghpr_render({ '(オープンなPRなし)' })
              return
            end
            local lines = {}
            for _, item in ipairs(items) do
              table.insert(lines, string.format('#%d %s%s', item.number, item.isDraft and '[draft] ' or '', item.title))
            end
            ghpr_render(lines, items)
          end)
        )
      end

      local function ghpr_item_at_cursor()
        if not (ghpr.win and vim.api.nvim_win_is_valid(ghpr.win)) then
          return nil
        end
        return ghpr.items[vim.api.nvim_win_get_cursor(ghpr.win)[1]]
      end

      local function ghpr_checkout(item)
        if vim.fn.confirm(string.format('PR #%d (%s) をチェックアウトしますか？', item.number, item.headRefName), '&Yes\n&No', 2) ~= 1 then
          return
        end
        vim.system({ 'gh', 'pr', 'checkout', tostring(item.number) }, { cwd = ghpr.cwd, text = true }, vim.schedule_wrap(function(res)
          if res.code == 0 then
            vim.notify('PR Checkout: #' .. item.number .. ' (' .. item.headRefName .. ')')
            vim.cmd('checktime')
            pcall(function() require('neo-tree.sources.git_status').refresh() end)
          else
            vim.notify('PR Checkout失敗: ' .. vim.trim((res.stderr or '') .. (res.stdout or '')), vim.log.levels.ERROR)
          end
        end))
      end

      -- 右クリックメニュー(PopUpGhPr)から呼ぶ。textlock回避のためschedule必須
      _G.__ghpr_popup_action = function(name)
        vim.schedule(function()
          local item = ghpr_item_at_cursor()
          if not item then
            return
          end
          if name == 'open_github' then
            ghpr_open_url(item.url)
          elseif name == 'checkout' then
            ghpr_checkout(item)
          end
        end)
      end

      local function open_ghpr_panel(below_win)
        if ghpr.win and vim.api.nvim_win_is_valid(ghpr.win) then
          return
        end
        if not (below_win and vim.api.nvim_win_is_valid(below_win)) then
          return
        end
        local fs_state = require('neo-tree.sources.manager').get_state('filesystem')
        ghpr.cwd = (fs_state and fs_state.path) or vim.fn.getcwd()
        vim.api.nvim_set_current_win(below_win)
        vim.cmd('belowright split')
        vim.cmd('enew') -- 複製されたneo-treeバッファから逃がす
        local buf = vim.api.nvim_get_current_buf()
        ghpr.win, ghpr.buf = vim.api.nvim_get_current_win(), buf
        vim.bo[buf].buftype = 'nofile'
        vim.bo[buf].bufhidden = 'wipe'
        vim.bo[buf].swapfile = false
        vim.bo[buf].filetype = 'ghpr'
        vim.bo[buf].modifiable = false
        vim.api.nvim_buf_set_name(buf, 'ghpr://pull-requests')
        vim.wo[ghpr.win].winfixwidth = true
        vim.wo[ghpr.win].number = false
        vim.wo[ghpr.win].relativenumber = false
        vim.wo[ghpr.win].wrap = false
        vim.wo[ghpr.win].signcolumn = 'no'
        vim.wo[ghpr.win].winbar = ' Pull Requests'
        vim.api.nvim_win_set_height(ghpr.win, 10)

        local function open_current()
          local item = ghpr_item_at_cursor()
          if item then
            ghpr_open_url(item.url)
          end
        end
        vim.keymap.set('n', '<CR>', open_current, { buffer = buf, silent = true, desc = 'PRをブラウザで開く' })
        vim.keymap.set('n', '<2-LeftMouse>', open_current, { buffer = buf, silent = true })
        vim.keymap.set('n', 'r', ghpr_refresh, { buffer = buf, silent = true, desc = 'PR一覧を更新' })
        vim.api.nvim_create_autocmd('WinEnter', {
          buffer = buf,
          callback = function()
            -- 連打でgh APIを叩きすぎないよう30秒以内は再取得しない
            if vim.uv.now() - ghpr.last_fetch > 30000 then
              ghpr_refresh()
            end
          end,
        })
        ghpr_render({ '(読み込み中...)' })
        ghpr_refresh()
      end

      local function close_ghpr_panel()
        if ghpr.win and vim.api.nvim_win_is_valid(ghpr.win) then
          vim.api.nvim_win_close(ghpr.win, true)
        end
        ghpr.win, ghpr.buf = nil, nil
      end

      -- filesystem(左サイドバー) + git_status(その下の分割、g:panels=1時のみ)を開く。
      -- git_statusはposition='current'指定のため、事前にfilesystem下へ分割を作ってから埋め込む
      local function open_neotree_panels()
        local manager = require('neo-tree.sources.manager')
        vim.cmd('Neotree show')
        local fs_state = manager.get_state('filesystem')
        if not (fs_state and fs_state.winid and vim.api.nvim_win_is_valid(fs_state.winid)) then
          return
        end
        if vim.g.panels ~= 1 then
          return
        end
        local gs_state = manager.get_state('git_status')
        if gs_state and gs_state.winid and vim.api.nvim_win_is_valid(gs_state.winid) then
          return -- 既に開いている
        end
        vim.api.nvim_set_current_win(fs_state.winid)
        vim.cmd('belowright split')
        -- splitはfilesystemのneo-treeバッファをそのまま複製するため、filetype='neo-tree'のまま
        -- 'Neotree position=current'を実行すると、neo-tree側の安全策で継承中のposition('left')へ
        -- 上書きされてしまう。空バッファへ逃がしてから呼び出す
        vim.cmd('enew')
        vim.api.nvim_win_set_height(0, 15)
        -- dirを渡さないとstate.pathが未設定のままになり、manager.refresh()の対象外
        -- (state.path判定)になって:w保存時の自動リフレッシュが効かなくなる
        require('neo-tree.command').execute({
          action = 'show',
          source = 'git_status',
          position = 'current',
          dir = fs_state.path or vim.fn.getcwd(),
        })
        -- git_statusの下にPR一覧を追加(git_statusは現在のウィンドウに表示されている)
        open_ghpr_panel(vim.api.nvim_get_current_win())
        vim.api.nvim_set_current_win(fs_state.winid)
      end

      -- filesystem・git_status(左サイドバー内)を一括で開閉するトグル。
      -- 個別にNeotree toggleすると片方だけ開閉されずレイアウトが崩れるため
      local function toggle_neotree_panels()
        local manager = require('neo-tree.sources.manager')
        local fs_state = manager.get_state('filesystem')
        if fs_state and fs_state.winid and vim.api.nvim_win_is_valid(fs_state.winid) then
          local gs_state = manager.get_state('git_status')
          if gs_state and gs_state.winid and vim.api.nvim_win_is_valid(gs_state.winid) then
            vim.api.nvim_win_close(gs_state.winid, false)
          end
          close_ghpr_panel()
          vim.cmd('Neotree close')
        else
          open_neotree_panels()
        end
      end
      vim.keymap.set('n', '<C-n>', toggle_neotree_panels, { desc = 'ファイルツリー切替' })
      vim.keymap.set('n', '<leader>e', toggle_neotree_panels, { desc = 'ファイルツリー切替' })
      _G.__open_neotree_panels = open_neotree_panels

      local augroup = vim.api.nvim_create_augroup('NeoTreeSetting', { clear = true })
      vim.api.nvim_create_autocmd('FileType', {
        group = augroup,
        pattern = 'neo-tree',
        callback = function(args)
          -- 他ウィンドウ開閉時のwincmd均等化でNeo-tree幅が崩れないよう固定する
          vim.wo.winfixwidth = true

          -- カーソル位置ファイルのパスをターミナルへ入力(実行はしない)
          vim.keymap.set('n', '<leader>ts', function()
            local state = require('neo-tree.sources.manager').get_state('filesystem')
            local node = state and state.tree and state.tree:get_node()
            if not node then
              return
            end
            local path = node.path or node:get_id()
            path = vim.fn.fnamemodify(path, ':.')
            send_text_to_terminal(path)
          end, { buffer = args.buf, desc = 'カーソル位置ファイルパスをターミナルへ入力' })

          -- git_statusパネルにフォーカスした瞬間にリフレッシュ(定期タイマーより即時性を優先)
          vim.api.nvim_create_autocmd('WinEnter', {
            group = augroup,
            buffer = args.buf,
            callback = function()
              local ok, source = pcall(vim.api.nvim_buf_get_var, args.buf, 'neo_tree_source')
              if ok and source == 'git_status' then
                require('neo-tree.sources.git_status').refresh()
              end
            end,
          })
        end,
      })
      vim.api.nvim_create_autocmd('VimEnter', {
        group = augroup,
        callback = function()
          -- 起動時 --cmd "let g:panels=1" 指定時のみ複数パネル(ClaudeCode+ターミナル+Neotree)を展開する
          -- 通常起動時はNeo-treeをデフォルト非表示にする(<C-n>/<leader>eで手動表示)
          if vim.g.panels ~= 1 then
            vim.cmd('stopinsert')
            return
          end

          local file_name = vim.fn.expand('%')
          local has_file = file_name ~= '' and vim.fn.isdirectory(file_name) == 0

          if not has_file and vim.fn.argc() == 0 then
            -- ファイル未指定時: 前回開いていたファイルを開く
            local last = _G.__last_opened_file()
            if last then
              vim.cmd('edit ' .. vim.fn.fnameescape(last))
              pcall(vim.cmd, 'silent! normal! g`"')
              has_file = true
            end
          end

          if not has_file then
            -- 前回ファイルも無い時: カレントディレクトリの先頭ファイル(隠しファイル除く・名前順)を自動で開く
            local entries = vim.fn.readdir(vim.fn.getcwd())
            table.sort(entries)
            for _, name in ipairs(entries) do
              if vim.fn.isdirectory(name) == 0 and not name:match('^%.') then
                vim.cmd('edit ' .. vim.fn.fnameescape(name))
                has_file = true
                break
              end
            end
          end

          if has_file then
            -- 右端にClaudeCode、中央はファイル(上)・ターミナル(下)の3カラム構成にする
            local file_win = vim.api.nvim_get_current_win()
            vim.w[file_win].is_file_win = true -- diff表示時のターミナル再表示先を特定するためのマーカー
            vim.cmd('ClaudeCode')
            vim.api.nvim_set_current_win(file_win)
            vim.cmd('belowright split')
            vim.cmd('terminal')
            vim.w[0].is_wsl_terminal = true -- diff表示時の一時非表示/再表示で識別するためのマーカー
            vim.api.nvim_win_set_height(0, 15)
            -- terminal直接呼出しはTermOpenで効かないため明示的にoff
            vim.opt_local.number = false
            vim.opt_local.relativenumber = false
            vim.api.nvim_set_current_win(file_win)
          else
            local file_win = vim.api.nvim_get_current_win()
            vim.cmd('ClaudeCode')
            vim.api.nvim_win_close(file_win, false)
          end

          -- レイアウト確定後にNeotreeを開く(先に開くとwindow close処理と競合しInvalid window idになる)
          _G.__open_neotree_panels()

          -- ClaudeCode起動時に自動でインサートモードへ入る(auto_insertデフォルト)ため、
          -- 起動直後はノーマルモードへ戻す
          vim.cmd('stopinsert')
        end,
      })

      -- ファイルを開くたび・ファイルウィンドウへ移動(クリック含む)するたびNeo-treeを追従させる(reveal)
      -- BufEnterのみだと、同じバッファを表示中のウィンドウ間の移動やツリーを後から開いた場合に発火せず展開されないため、WinEnterも対象にする
      vim.api.nvim_create_autocmd({ 'BufEnter', 'WinEnter' }, {
        group = augroup,
        callback = function()
          if vim.g.__claudecode_skip_neotree_reveal then
            return -- diffパネルの閉じ直後の再表示中は、window id競合(Invalid window id)を避けるため一時停止
          end
          local bufname = vim.fn.expand('%')
          local buftype = vim.bo.buftype
          if bufname == '' or buftype ~= '' or vim.bo.filetype == 'neo-tree' then
            return
          end
          if vim.fn.isdirectory(bufname) == 1 then
            return
          end
          -- neo-treeが非表示の場合はreveal自体を行わない(action='show'は閉じていても
          -- 強制的にツリーを開くため、デフォルト非表示の意図を壊してしまう)
          local fs_state = require('neo-tree.sources.manager').get_state('filesystem')
          local tree_open = fs_state and fs_state.winid and vim.api.nvim_win_is_valid(fs_state.winid)
          if not tree_open then
            return
          end
          -- カレントのneo-tree cwd配下のファイルのみreveal。cwd外のファイルはcwdを
          -- 強制変更せず、確認ダイアログも出さず、revealだけスキップしてツリーはそのまま保つ
          require('neo-tree.command').execute({
            action = 'show',
            reveal = true,
            reveal_force_cwd = false,
            dir = fs_state.path,
          })
        end,
      })
    end,
  },
  {
    'nvim-telescope/telescope.nvim',
    dependencies = { 'nvim-lua/plenary.nvim' },
    config = function()
      require('telescope').setup({
        defaults = {
          mappings = {
            i = { ['<Esc>'] = require('telescope.actions').close },
          },
        },
      })
    end,
    keys = {
      { '<C-p>', telescope_find_files_win_path, desc = 'ファイル検索' },
      { '<Space><Space>', telescope_find_files_win_path, desc = 'ファイル検索' },
      { '<C-f>', '<cmd>Telescope current_buffer_fuzzy_find<cr>', desc = 'ファイル内検索' },
      { '<C-f>', telescope_fuzzy_find_with_selection, mode = 'v', desc = 'ファイル内検索(選択範囲)' },
      { '<leader>fg', '<cmd>Telescope live_grep<cr>', desc = '全文検索' },
      { '<leader>fb', '<cmd>Telescope buffers<cr>', desc = 'バッファ一覧' },
      { '<leader>fr', '<cmd>Telescope oldfiles<cr>', desc = '最近使ったファイル' },
    },
  },
  {
    'folke/trouble.nvim',
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    cmd = 'Trouble',
    opts = {},
    keys = {
      { '<leader>xx', '<cmd>Trouble diagnostics toggle<cr>', desc = '診断一覧' },
      { '<leader>xr', '<cmd>Trouble lsp_references toggle<cr>', desc = '参照一覧' },
    },
  },

  -- --- 入力補完 ---
  {
    'zbirenbaum/copilot.lua',
    cmd = 'Copilot',
    event = 'InsertEnter',
    opts = {
      suggestion = { enabled = false }, -- ghost text表示はblink.cmp側の補完候補に統合するため無効化
      panel      = { enabled = false },
      filetypes  = { markdown = true }, -- 既定で無効のmarkdownでもCopilotを有効化
    },
    config = function(_, opts)
      require('copilot').setup(opts)

      -- 無効・エラー状態に気付けるよう、悪化した瞬間に通知しステータスラインも更新する
      if require('copilot.client').is_disabled() then
        vim.notify('Copilot: 起動に失敗し無効化されています(:Copilot status で確認)', vim.log.levels.ERROR)
      end

      local last_status
      require('copilot.status').register_status_notification_handler(function(data)
        local s = (data.status or ''):lower()
        vim.schedule(function()
          -- 同じ異常状態が続く間は再通知しない(遷移時のみ)
          if (s == 'warning' or s == 'error') and s ~= last_status then
            local msg = (data.message or '') ~= '' and data.message or data.status
            vim.notify('Copilot: ' .. msg, vim.log.levels.WARN)
          end
          last_status = s
          pcall(vim.fn['lightline#update'])
        end)
      end)
    end,
  },
  {
    'saghen/blink.cmp',
    version = '1.*',
    dependencies = { 'fang2hou/blink-copilot' },
    opts = {
      keymap = { preset = 'super-tab' },
      completion = { documentation = { auto_show = true } },
      sources = {
        default = { 'lsp', 'path', 'snippets', 'buffer', 'copilot' },
        providers = {
          copilot = {
            name = 'copilot',
            module = 'blink-copilot',
            score_offset = 100,
            async = true,
          },
        },
      },
    },
  },

}, {
  -- lazy.nvim オプション
  install = { colorscheme = { 'molokai', 'default' } },
})

-- ==========================================================
-- 3. 外観・挙動設定
-- ==========================================================
vim.opt.number      = true
vim.opt.cursorline  = true
vim.opt.virtualedit = 'block'
vim.opt.laststatus  = 2
vim.opt.equalalways = false

-- Copilotの状態判定(lightlineのcomponentから呼ぶ)。
-- want_ng=true: 異常(OFF/未起動/ERR)のときだけ 'Copilot:xxx' を返す(赤表示用)
-- want_ng=false: 異常以外のとき 'Copilot:xxx' を返す
-- InsertEnter前はcopilot未ロードのため require せず '-' を返す(起動を遅らせない)
_G.__copilot_status = function(want_ng)
  local label, ng
  if not package.loaded['copilot.client'] then
    label, ng = '-', false
  else
    local client = require('copilot.client')
    local data = require('copilot.status').data
    local st = (data.status or ''):lower()
    if client.is_disabled() then
      label, ng = 'OFF', true
    elseif not client.get() then
      label, ng = '未起動', true
    elseif st == 'error' or st == 'warning' then
      label, ng = 'ERR', true
    elseif not client.buf_is_attached(0) then
      label, ng = '対象外', false
    else
      label, ng = 'OK', false
    end
  end
  if ng ~= want_ng then return '' end
  return 'Copilot:' .. label
end
-- :Copilot disable 等はイベントが無いため、カーソル停止時にlightlineを再評価する
vim.api.nvim_create_autocmd('CursorHold', {
  callback = function() pcall(vim.fn['lightline#update']) end,
})

-- 外部(Claude Code、git reset等)によるファイル変更を自動検知して再読込する
vim.opt.autoread = true
vim.api.nvim_create_autocmd({ 'FocusGained', 'BufEnter', 'WinEnter', 'CursorHold', 'CursorHoldI', 'TermLeave' }, {
  command = 'checktime',
})

-- ブランチ切替(.git/HEAD の書き換え)を検知して phpactor を再起動する
-- (長時間セッションでブランチを切り替えると phpactor の解決結果が古くなり gd が効かなくなるため)
local git_head_watchers = {}
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('PhpactorRestartOnBranchSwitch', { clear = true }),
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if not client or client.name ~= 'phpactor' or not client.root_dir then return end
    local res = vim.system({ 'git', 'rev-parse', '--absolute-git-dir' }, { cwd = client.root_dir, text = true }):wait()
    if res.code ~= 0 then return end
    local git_dir = vim.trim(res.stdout)
    if git_head_watchers[git_dir] then return end
    local watcher = vim.uv.new_fs_event()
    local timer = vim.uv.new_timer()
    -- git は HEAD を rename で置き換えるため、ファイルではなくディレクトリを監視して HEAD だけ拾う
    watcher:start(git_dir, {}, function(err, fname)
      if err or fname ~= 'HEAD' then return end
      -- rebase 等で連続して書き換わるため 1 秒デバウンス
      timer:stop()
      timer:start(1000, 0, vim.schedule_wrap(function()
        vim.cmd('checktime')
        vim.cmd('lsp restart phpactor')
        vim.notify('ブランチ切替を検知: phpactor を再起動しました')
      end))
    end)
    git_head_watchers[git_dir] = watcher
  end,
})

-- インデント
vim.opt.expandtab   = true
vim.opt.tabstop     = 2
vim.opt.softtabstop = 2
vim.opt.shiftwidth  = 2
vim.opt.autoindent  = true
vim.opt.smartindent = true

-- 検索
vim.opt.incsearch  = true
vim.opt.ignorecase = true
vim.opt.smartcase  = true
vim.opt.hlsearch   = true

-- コマンド・マウス
vim.opt.wildmenu = true
vim.opt.history  = 5000
vim.opt.mouse    = 'a'

-- セッション復元などで filetype が空のまま残ったファイルバッファは、色も診断も出ないので、
-- 入った時点で判定し直し、判定できたら lint も走らせる。
-- nvim-lint は lazy ロードで、復元されたバッファではイベントが発火せず設定が走らないため、
-- プラグイン設定の外に置く(require で nvim-lint がロードされる)
vim.api.nvim_create_autocmd({ 'BufEnter', 'BufWinEnter' }, {
  callback = function(args)
    if vim.bo[args.buf].filetype ~= '' or vim.bo[args.buf].buftype ~= '' or vim.api.nvim_buf_get_name(args.buf) == '' then
      return
    end
    vim.cmd('filetype detect')
    if vim.bo[args.buf].filetype ~= '' then
      require('lint').try_lint()
    end
  end,
})

-- 診断を VSCode(Error Lens) 風に表示する: 該当箇所に波線、行末に本文、重大度の高いものを優先
vim.diagnostic.config({
  virtual_text = { prefix = '●', spacing = 2, source = 'if_many' },
  underline = true,
  signs = true,
  severity_sort = true,
  update_in_insert = false,
  float = { border = 'rounded', source = true },
})

-- Molokai カスタム配色
local mycolors_group = vim.api.nvim_create_augroup('MyColors', { clear = true })
vim.api.nvim_create_autocmd('ColorScheme', {
  group   = mycolors_group,
  pattern = 'molokai',
  callback = function()
    vim.cmd('highlight Normal      ctermbg=none')
    vim.cmd('highlight Comment     ctermfg=22 guifg=#008800')
    vim.cmd('highlight Visual      ctermfg=8  guifg=#EEEEEE')
    vim.cmd('highlight MatchParen  cterm=underline gui=underline guibg=NONE')

    -- 診断の下線を VSCode と同じ波線にする(sp で線の色だけを付け、文字色は変えない)
    vim.cmd('highlight DiagnosticUnderlineError cterm=undercurl gui=undercurl guisp=#f92672')
    vim.cmd('highlight DiagnosticUnderlineWarn  cterm=undercurl gui=undercurl guisp=#e6db74')
    vim.cmd('highlight DiagnosticUnderlineInfo  cterm=undercurl gui=undercurl guisp=#66d9ef')
    vim.cmd('highlight DiagnosticUnderlineHint  cterm=undercurl gui=undercurl guisp=#75715e')

    -- render-markdown.nvim: デフォルトはtreesitterの@markup系グループにリンクされるが、
    -- molokaiでは定義が薄く見出し/コードブロックのコントラストが弱いため明示的に上書きする
    vim.cmd('highlight RenderMarkdownH1Bg guibg=#3c3d37 guifg=#f92672 gui=bold')
    vim.cmd('highlight RenderMarkdownH2Bg guibg=#3c3d37 guifg=#a6e22e gui=bold')
    vim.cmd('highlight RenderMarkdownH3Bg guibg=#3c3d37 guifg=#66d9ef gui=bold')
    vim.cmd('highlight RenderMarkdownH4Bg guibg=#3c3d37 guifg=#e6db74 gui=bold')
    vim.cmd('highlight RenderMarkdownH5Bg guibg=#3c3d37 guifg=#fd971f gui=bold')
    vim.cmd('highlight RenderMarkdownH6Bg guibg=#3c3d37 guifg=#ae81ff gui=bold')
    vim.cmd('highlight RenderMarkdownCode guibg=#272822')
    vim.cmd('highlight RenderMarkdownCodeInline guibg=#3c3d37 guifg=#e6db74')
    vim.cmd('highlight RenderMarkdownBullet guifg=#a6e22e')
    vim.cmd('highlight RenderMarkdownQuote guifg=#75715e')
    vim.cmd('highlight RenderMarkdownDash guifg=#75715e')
    vim.cmd('highlight RenderMarkdownLink guifg=#66d9ef gui=underline')
    vim.cmd('highlight RenderMarkdownSign guifg=#75715e')
    vim.cmd('highlight RenderMarkdownTableHead guifg=#66d9ef')
    vim.cmd('highlight RenderMarkdownTableRow guifg=#f8f8f2')
    vim.cmd('highlight RenderMarkdownTableFill guifg=#75715e')
  end,
})

vim.g.molokai_original    = 1
vim.g.re_visual_selection = 0
vim.cmd('colorscheme molokai')

-- ==========================================================
-- 3.5 右クリックメニュー(PopUp)のカスタマイズ
-- ==========================================================
-- 既定のPopUpメニューは標準ランタイムのmenu.vimで定義され、右クリック初回表示時に遅延読込される。
-- 事前にruntimeしてロードした上で、既定メニューを丸ごと外し実用的な構成に作り直す。
vim.cmd('runtime! menu.vim')
vim.cmd('silent! aunmenu PopUp')
-- Neovim組み込みのMenuPopup autocmd(nvim.popupmenu augroup)が既定PopUp項目名
-- (Go to definition等)をenable/disableしようとするが、上でメニューを作り直したため
-- 項目が存在せずE329エラーになる。組み込みautocmdごと無効化する。
pcall(vim.api.nvim_del_augroup_by_name, 'nvim.popupmenu')

-- menu選択時のコールバックはpopup表示中(textlock)の同期コンテキストで実行され、その中で
-- テキスト変更・ウィンドウ生成を行うとE565(Not allowed to change text or change window)になるため、
-- 実処理は必ずvim.schedule()でtextlock解除後まで遅延させる。
-- (menuコマンドはVimscript文字列で関数呼び出しを書けないため、lua関数はグローバル経由で呼ぶ)
_G.__popup_actions = {
  inspect = function() vim.cmd('Inspect') end,
  go_to_definition = function() vim.lsp.buf.definition() end,
  references = function() telescope_lsp_references_no_ignored() end,
  hover = function() vim.lsp.buf.hover() end,
  rename = function() vim.lsp.buf.rename() end,
  code_action = function() vim.lsp.buf.code_action() end,
  document_symbols = function() require('telescope.builtin').lsp_document_symbols() end,
  show_diagnostics = function() vim.cmd('Trouble diagnostics toggle') end,
  grep_word = function()
    local word = vim.fn.expand('<cword>')
    require('telescope.builtin').live_grep({ default_text = word })
  end,
  yank_path_line = function()
    local path = vim.fn.expand('%:.')
    local line = vim.api.nvim_win_get_cursor(0)[1]
    local text = string.format('%s:%d', path, line)
    vim.fn.setreg('+', text)
    vim.fn.setreg('"', text)
    vim.notify('yank: ' .. text)
  end,
  reveal_in_tree = function() vim.cmd('Neotree reveal') end,
  -- Open Explorer/Run Format/Run Test: 対象は現在編集中ファイルの相対パス
  open_explorer = function()
    open_in_explorer(vim.fn.expand('%:.'))
  end,
  open_github = function()
    open_github(vim.fn.expand('%:p'), vim.api.nvim_win_get_cursor(0)[1])
  end,
  -- Run Format/Run Test の実行コマンドは_G.__format_cmd/_G.__test_cmd(.nvim.luaで
  -- プロジェクト毎に定義。未定義時は何もしない)を使う
  run_format = function()
    if not _G.__format_cmd then
      vim.notify('_G.__format_cmd が未設定です(.nvim.lua参照)', vim.log.levels.WARN)
      return
    end
    send_text_to_terminal(_G.__format_cmd .. ' ' .. vim.fn.shellescape(vim.fn.expand('%:.')) .. '\n')
  end,
  run_test = function()
    if not _G.__test_cmd then
      vim.notify('_G.__test_cmd が未設定です(.nvim.lua参照)', vim.log.levels.WARN)
      return
    end
    send_text_to_terminal(_G.__test_cmd .. ' ' .. vim.fn.shellescape(vim.fn.expand('%:.')) .. '\n')
  end,
  paste = function() vim.cmd('normal! "+gP') end,
  select_all = function() vim.cmd('normal! ggVG') end,
  -- Visualモードで確定した選択範囲('<,'>マーク)とクリップボード(+レジスタ)を
  -- 新規タブの左右split(diffthis)で比較表示する。
  compare_clipboard = function()
    -- <Cmd>マッピングはVisualモードを保持したまま実行されるため、'<,'>マークが
    -- 未確定(直前の古い値)のままになる場合がある(初回のみ失敗する原因)。
    -- Visual中ならEscでモードを抜けマークを確定させてから読む。
    if vim.fn.mode():match('^[vV\22]') then
      vim.cmd('normal! \27')
    end
    local start_pos = vim.fn.getpos("'<")
    local end_pos = vim.fn.getpos("'>")
    if start_pos[2] == 0 or end_pos[2] == 0 then
      vim.notify('比較対象の選択範囲が取得できません', vim.log.levels.WARN)
      return
    end
    local lines = vim.fn.getline(start_pos[2], end_pos[2])
    if vim.fn.visualmode() == 'v' and #lines > 0 then
      lines[#lines] = lines[#lines]:sub(1, end_pos[3])
      lines[1] = lines[1]:sub(start_pos[3])
    end
    local selected = table.concat(lines, '\n') .. '\n'

    local clipboard = vim.fn.getreg('+')
    if clipboard == '' then
      vim.notify('クリップボードが空です', vim.log.levels.WARN)
      return
    end
    if not clipboard:match('\n$') then
      clipboard = clipboard .. '\n'
    end

    local diff = vim.diff(clipboard, selected, { result_type = 'unified', ctxlen = 3 })
    if not diff or diff == '' then
      vim.notify('クリップボードと選択範囲は同一です')
      return
    end

    local buf_left = vim.api.nvim_create_buf(false, true)
    local buf_right = vim.api.nvim_create_buf(false, true)
    for _, buf in ipairs({ buf_left, buf_right }) do
      vim.bo[buf].buftype = 'nofile'
      vim.bo[buf].bufhidden = 'wipe'
    end
    pcall(vim.api.nvim_buf_set_name, buf_left, 'diff://clipboard')
    pcall(vim.api.nvim_buf_set_name, buf_right, 'diff://selection')
    vim.api.nvim_buf_set_lines(buf_left, 0, -1, false, vim.split(clipboard, '\n'))
    vim.api.nvim_buf_set_lines(buf_right, 0, -1, false, vim.split(selected, '\n'))

    local ui = vim.api.nvim_list_uis()[1] or { width = 80, height = 24 }
    local total_width = math.min(math.max(math.floor(ui.width * 0.9), 60), 200)
    local max_lines = math.max(#vim.split(clipboard, '\n'), #vim.split(selected, '\n'))
    local height = math.min(math.max(max_lines + 2, 10), math.floor(ui.height * 0.8))
    local width = math.floor((total_width - 1) / 2)
    local row = math.floor((ui.height - height) / 2)
    local col = math.floor((ui.width - total_width) / 2)

    local win_left = vim.api.nvim_open_win(buf_left, true, {
      relative = 'editor',
      style = 'minimal',
      border = 'rounded',
      width = width,
      height = height,
      row = row,
      col = col,
      title = ' Clipboard ',
      title_pos = 'center',
    })
    local win_right = vim.api.nvim_open_win(buf_right, true, {
      relative = 'editor',
      style = 'minimal',
      border = 'rounded',
      width = width,
      height = height,
      row = row,
      col = col + width + 2,
      title = ' Selection ',
      title_pos = 'center',
    })

    vim.api.nvim_win_call(win_left, function() vim.cmd('diffthis') end)
    vim.api.nvim_win_call(win_right, function() vim.cmd('diffthis') end)
    vim.wo[win_left].wrap = false
    vim.wo[win_right].wrap = false

    -- q または Esc で両方のフロートを閉じる(スクラッチバッファなのでbufhidden=wipeで自動破棄される)
    local function close_both()
      pcall(vim.api.nvim_win_close, win_left, true)
      pcall(vim.api.nvim_win_close, win_right, true)
    end
    for _, buf in ipairs({ buf_left, buf_right }) do
      vim.keymap.set('n', 'q', close_both, { buffer = buf, silent = true, nowait = true })
      vim.keymap.set('n', '<Esc>', close_both, { buffer = buf, silent = true, nowait = true })
    end
  end,
  -- Stage/UnstageはLazyGitの操作段数が多く実用的でないため、gitコマンドを直接叩く
  git_stage_file = function() __git_file_cmd('add') end,
  git_unstage_file = function() __git_file_cmd('reset') end,
  -- Diff/Blame/HistoryはLazyGit経由(fugitive等を未導入のため)。開いた後はLazyGit側の
  -- キー操作(コミット選択→d でdiff、b でblame等)で該当情報まで辿る
  git_file_history = function() vim.cmd('LazyGitFilterCurrentFile') end,
  lazygit = function() vim.cmd('LazyGit') end,
  cheatsheet = function() _G.__show_cheatsheet() end,
}
_G.__popup_run = function(name)
  local fn = _G.__popup_actions[name]
  if fn then
    vim.schedule(fn)
  end
end

-- カレントファイルに対して`git -C <dir> <subcmd> -- <file>`を実行する共通ヘルパー
_G.__git_file_cmd = function(subcmd)
  local file = vim.fn.expand('%:p')
  if file == '' then
    vim.notify('保存されたファイルがありません', vim.log.levels.WARN)
    return
  end
  local dir = vim.fn.fnamemodify(file, ':h')
  local cmd = string.format('git -C %s %s -- %s', vim.fn.shellescape(dir), subcmd, vim.fn.shellescape(file))
  local out = vim.fn.system(cmd)
  if vim.v.shell_error ~= 0 then
    vim.notify('git ' .. subcmd .. ' failed: ' .. out, vim.log.levels.ERROR)
  else
    vim.notify('git ' .. subcmd .. ': ' .. vim.fn.fnamemodify(file, ':t'))
  end
end

vim.cmd([[
  nnoremenu 1.10 PopUp.Inspect <Cmd>lua __popup_run('inspect')<CR>
  nnoremenu 1.20 PopUp.-1- <Nop>
  nnoremenu 1.21 PopUp.Go\ to\ Definition <Cmd>lua __popup_run('go_to_definition')<CR>
  nnoremenu 1.22 PopUp.Find\ References <Cmd>lua __popup_run('references')<CR>
  nnoremenu 1.23 PopUp.Hover <Cmd>lua __popup_run('hover')<CR>
  nnoremenu 1.24 PopUp.Rename\ Symbol <Cmd>lua __popup_run('rename')<CR>
  nnoremenu 1.25 PopUp.Code\ Action <Cmd>lua __popup_run('code_action')<CR>
  nnoremenu 1.26 PopUp.Document\ Symbols <Cmd>lua __popup_run('document_symbols')<CR>
  nnoremenu 1.30 PopUp.-2- <Nop>
  nnoremenu 1.31 PopUp.Show\ All\ Diagnostics <Cmd>lua __popup_run('show_diagnostics')<CR>
  nnoremenu 1.40 PopUp.-3- <Nop>
  nnoremenu 1.41 PopUp.Grep\ Word <Cmd>lua __popup_run('grep_word')<CR>
  nnoremenu 1.42 PopUp.Yank\ Path:Line <Cmd>lua __popup_run('yank_path_line')<CR>
  nnoremenu 1.43 PopUp.Reveal\ in\ Tree <Cmd>lua __popup_run('reveal_in_tree')<CR>
  nnoremenu 1.44 PopUp.-3a- <Nop>
  nnoremenu 1.45 PopUp.Open\ Explorer <Cmd>lua __popup_run('open_explorer')<CR>
  nnoremenu 1.46 PopUp.Open\ Github <Cmd>lua __popup_run('open_github')<CR>
  nnoremenu 1.47 PopUp.Run\ Format <Cmd>lua __popup_run('run_format')<CR>
  nnoremenu 1.48 PopUp.Run\ Test <Cmd>lua __popup_run('run_test')<CR>
  nnoremenu 1.50 PopUp.-4- <Nop>
  nnoremenu 1.51 PopUp.Paste <Cmd>lua __popup_run('paste')<CR>
  nnoremenu 1.52 PopUp.Select\ All <Cmd>lua __popup_run('select_all')<CR>
  nnoremenu 1.60 PopUp.-5- <Nop>
  nnoremenu 1.62 PopUp.Git:\ File\ History <Cmd>lua __popup_run('git_file_history')<CR>
  nnoremenu 1.63 PopUp.Git:\ LazyGit <Cmd>lua __popup_run('lazygit')<CR>
  nnoremenu 1.70 PopUp.-6- <Nop>
  nnoremenu 1.71 PopUp.Help <Cmd>lua __popup_run('cheatsheet')<CR>

  " ビジュアルモード専用メニュー(選択範囲に対するクリップボード操作のみ)。
  " PopUp本体はnnoremenu(Normal専用)項目主体のため、Visualモードで開くと
  " 無効項目のセパレータだけが残り余白だらけになる問題を避けるため別メニューにする。
  vnoremenu 1.10 PopUpVisual.Copy\ to\ Clipboard "+y
  vnoremenu 1.11 PopUpVisual.Cut\ to\ Clipboard  "+d
  vnoremenu 1.12 PopUpVisual.Paste                "+p
  vnoremenu 1.13 PopUpVisual.Compare\ with\ Clipboard <Cmd>lua __popup_run('compare_clipboard')<CR>
]])

-- neo-tree用: ファイル操作コマンドをカーソル位置ノードに対して実行する共通ヘルパー(同じくschedule必須)
_G.__neotree_popup_cmd = function(name)
  vim.schedule(function()
    local state = require('neo-tree.sources.manager').get_state('filesystem')
    local ok_fs, fs_commands = pcall(require, 'neo-tree.sources.filesystem.commands')
    local ok_common, common_commands = pcall(require, 'neo-tree.sources.common.commands')
    local fn = (ok_fs and fs_commands[name]) or (ok_common and common_commands[name])
    if fn then
      fn(state)
    end
  end)
end

-- neo-tree用: Open Explorer/Run Format/Run Test。対象はカーソル位置ノードの相対パス。
-- Run Format/Run Testの実行コマンドは_G.__format_cmd/_G.__test_cmd(.nvim.luaでプロジェクト
-- 毎に定義。未定義時は何もしない)を使う
_G.__neotree_popup_action = function(name)
  vim.schedule(function()
    local state = require('neo-tree.sources.manager').get_state('filesystem')
    local node = state and state.tree and state.tree:get_node()
    if not node then
      return
    end
    local path = vim.fn.fnamemodify(node.path or node:get_id(), ':.')
    if name == 'copy_path' then
      vim.fn.setreg('+', path)
      vim.fn.setreg('"', path)
      vim.notify('yank: ' .. path)
    elseif name == 'open_explorer' then
      open_in_explorer(path)
    elseif name == 'open_github' then
      open_github(path)
    elseif name == 'run_format' then
      if not _G.__format_cmd then
        vim.notify('_G.__format_cmd が未設定です(.nvim.lua参照)', vim.log.levels.WARN)
        return
      end
      send_text_to_terminal(_G.__format_cmd .. ' ' .. vim.fn.shellescape(path) .. '\n')
    elseif name == 'run_test' then
      if not _G.__test_cmd then
        vim.notify('_G.__test_cmd が未設定です(.nvim.lua参照)', vim.log.levels.WARN)
        return
      end
      send_text_to_terminal(_G.__test_cmd .. ' ' .. vim.fn.shellescape(path) .. '\n')
    end
  end)
end

-- neo-tree用(git_statusパネル専用): ステージ/アンステージ/リセット。
-- コマンド本体はneo-tree標準のsources/common/commands.lua実装をそのまま使う。
-- git_statusはposition='current'のためstateがwinid単位で管理されており、
-- winid未指定のget_stateだとtree未構築の別state(nil)を掴んでエラーになる
_G.__neotree_git_popup_cmd = function(name)
  local winid = vim.api.nvim_get_current_win()
  vim.schedule(function()
    local state = require('neo-tree.sources.manager').get_state('git_status', nil, winid)
    if name == 'show_diff' then
      local node = state and state.tree and state.tree:get_node()
      if node and node.type ~= 'directory' then
        _G.__git_status_show_diff(node.path or node:get_id())
      end
      return
    end
    if name == 'copy_path' then
      local node = state and state.tree and state.tree:get_node()
      if not node then
        return
      end
      local path = vim.fn.fnamemodify(node.path or node:get_id(), ':.')
      vim.fn.setreg('+', path)
      vim.fn.setreg('"', path)
      vim.notify('yank: ' .. path)
      return
    end
    local ok, common_commands = pcall(require, 'neo-tree.sources.common.commands')
    local fn = ok and common_commands[name]
    if fn then
      fn(state)
    end
  end)
end

vim.cmd([[
  nnoremenu 1.05 PopUpNeoTreeGit.Show\ Diff <Cmd>lua __neotree_git_popup_cmd('show_diff')<CR>
  nnoremenu 1.07 PopUpNeoTreeGit.-0- <Nop>
  nnoremenu 1.10 PopUpNeoTreeGit.Stage\ File <Cmd>lua __neotree_git_popup_cmd('git_add_file')<CR>
  nnoremenu 1.11 PopUpNeoTreeGit.Unstage\ File <Cmd>lua __neotree_git_popup_cmd('git_unstage_file')<CR>
  nnoremenu 1.20 PopUpNeoTreeGit.-1- <Nop>
  nnoremenu 1.21 PopUpNeoTreeGit.Reset\ File <Cmd>lua __neotree_git_popup_cmd('git_revert_file')<CR>
  nnoremenu 1.30 PopUpNeoTreeGit.-2- <Nop>
  nnoremenu 1.31 PopUpNeoTreeGit.Copy\ Path <Cmd>lua __neotree_git_popup_cmd('copy_path')<CR>
]])

vim.cmd([[
  nnoremenu 1.10 PopUpGhPr.Open\ Github <Cmd>lua __ghpr_popup_action('open_github')<CR>
  nnoremenu 1.11 PopUpGhPr.PR\ Checkout <Cmd>lua __ghpr_popup_action('checkout')<CR>
]])

vim.cmd([[
  nnoremenu 1.10 PopUpNeoTree.Add\ File <Cmd>lua __neotree_popup_cmd('add')<CR>
  nnoremenu 1.11 PopUpNeoTree.Add\ Directory <Cmd>lua __neotree_popup_cmd('add_directory')<CR>
  nnoremenu 1.20 PopUpNeoTree.-1- <Nop>
  nnoremenu 1.21 PopUpNeoTree.Rename <Cmd>lua __neotree_popup_cmd('rename')<CR>
  nnoremenu 1.22 PopUpNeoTree.Delete <Cmd>lua __neotree_popup_cmd('delete')<CR>
  nnoremenu 1.30 PopUpNeoTree.-2- <Nop>
  nnoremenu 1.31 PopUpNeoTree.Copy\ Path <Cmd>lua __neotree_popup_action('copy_path')<CR>
  nnoremenu 1.32 PopUpNeoTree.Copy\ to\ Clipboard <Cmd>lua __neotree_popup_cmd('copy_to_clipboard')<CR>
  nnoremenu 1.33 PopUpNeoTree.Cut\ to\ Clipboard <Cmd>lua __neotree_popup_cmd('cut_to_clipboard')<CR>
  nnoremenu 1.34 PopUpNeoTree.Paste <Cmd>lua __neotree_popup_cmd('paste_from_clipboard')<CR>
  nnoremenu 1.40 PopUpNeoTree.-3- <Nop>
  nnoremenu 1.41 PopUpNeoTree.Open\ Explorer <Cmd>lua __neotree_popup_action('open_explorer')<CR>
  nnoremenu 1.42 PopUpNeoTree.Open\ Github <Cmd>lua __neotree_popup_action('open_github')<CR>
  nnoremenu 1.43 PopUpNeoTree.Run\ Format <Cmd>lua __neotree_popup_action('run_format')<CR>
  nnoremenu 1.44 PopUpNeoTree.Run\ Test <Cmd>lua __neotree_popup_action('run_test')<CR>
]])

-- mousemodelのpopup_setpos任せだとクリック位置へカーソルが移動し切らずGrep Word等が
-- <cword>を取得できない場合があるため、右クリック時に明示的にカーソルを移動してからメニューを開く。
-- neo-treeバッファ上ではファイル操作用の別メニュー(PopUpNeoTree/PopUpNeoTreeGit)を開く。
-- filesystem/git_statusは同じfiletype='neo-tree'のため、バッファ変数neo_tree_sourceで判別する
-- <RightRelease>(離上)でメニューを開くと、そのイベント自体が即座にメニューへの
-- クリックとして扱われ全項目で開いた瞬間に閉じてしまったため、押下側の<RightMouse>に戻す。
-- ただし即時にpopupを開くと対応する<RightRelease>がまだ処理待ちのままメニューに
-- click-throughして即座に閉じるため、vim.scheduleで1ティック遅延させてから開く。
-- <RightRelease>を素通しするとpopup表示直後のreleaseが「離した位置の項目を
-- 選択」動作(press-drag-release型選択)として処理され、カーソル位置の項目が
-- 誤実行される。releaseイベント自体を無害化する。
vim.keymap.set({ 'n', 'v' }, '<RightRelease>', '<Nop>')
vim.keymap.set({ 'n', 'v' }, '<RightMouse>', function()
  -- Visualモード中はカーソル移動・ウィンドウ切替を行うと選択範囲(gv対象)が
  -- クリック位置基準に壊れ、その後のCopy/Cut/Pasteが選択範囲に効かなくなるためスキップする。
  local is_visual = vim.fn.mode():match('^[vV\22]') ~= nil
  if not is_visual then
    local mouse = vim.fn.getmousepos()
    if mouse.winid ~= 0 then
      vim.api.nvim_set_current_win(mouse.winid)
      -- ターミナルパネルでは右クリックメニューを出さない(通常の右クリック挙動に任せる)
      if vim.bo.buftype == 'terminal' then
        return
      end
      -- git_statusパネルから開いたdiff表示バッファでも右クリックメニューを出さない
      if vim.api.nvim_buf_get_name(0):match('^diff://') then
        return
      end
      pcall(vim.api.nvim_win_set_cursor, mouse.winid, { mouse.line, math.max(mouse.column - 1, 0) })
    end
  end
  if is_visual then
    vim.schedule(function() vim.cmd('popup PopUpVisual') end)
    return
  end
  local menu = 'PopUp'
  if vim.bo.filetype == 'neo-tree' then
    local ok, source = pcall(vim.api.nvim_buf_get_var, 0, 'neo_tree_source')
    menu = (ok and source == 'git_status') and 'PopUpNeoTreeGit' or 'PopUpNeoTree'
  end
  if vim.bo.filetype == 'ghpr' then
    menu = 'PopUpGhPr'
  end
  vim.schedule(function() vim.cmd('popup ' .. menu) end)
end, { desc = '右クリックメニュー(カーソル位置確定後に表示)' })

-- ==========================================================
-- 4. キーマッピング
-- ==========================================================
local noremap_silent = { noremap = true, silent = true }

-- 検索ハイライト切り替え
vim.keymap.set('n', '<Esc><Esc>', ':<C-u>set nohlsearch!<CR>', noremap_silent)

-- Tab / インデント
vim.keymap.set('n', '<Tab>', '%',    noremap_silent)
vim.keymap.set('v', '<Tab>', '>gv',  noremap_silent)
vim.keymap.set('v', '<S-Tab>', '<gv', noremap_silent)

-- ヤンク・ペースト
vim.keymap.set('v', 'p',    '"0p', noremap_silent)
vim.keymap.set('v', '<S-p>', '"0p', noremap_silent)

-- インサートモード移動
vim.keymap.set('i', '<C-k>', '<Up>',    noremap_silent)
vim.keymap.set('i', '<C-j>', '<Down>',  noremap_silent)
vim.keymap.set('i', '<C-h>', '<Left>',  noremap_silent)
vim.keymap.set('i', '<C-l>', '<Right>', noremap_silent)

-- Windows 風操作
vim.keymap.set('n', '<C-a>', 'ggVG',     noremap_silent)
vim.keymap.set('i', '<C-a>', '<Esc>ggVG', noremap_silent)
vim.keymap.set('n', '<C-z>', 'u',         noremap_silent)
vim.keymap.set('i', '<C-z>', '<C-o>u',    noremap_silent)
vim.keymap.set('v', '<C-z>', '<Esc>u',    noremap_silent)
vim.keymap.set('n', '<C-y>', '<C-r>',     noremap_silent)
vim.keymap.set('i', '<C-y>', '<C-o><C-r>', noremap_silent)
vim.keymap.set('n', '<C-S-z>', '<C-r>',     noremap_silent)
vim.keymap.set('i', '<C-S-z>', '<C-o><C-r>', noremap_silent)
vim.keymap.set('v', '<C-S-z>', '<Esc><C-r>', noremap_silent)
vim.keymap.set('v', '<C-x>', 'x',         noremap_silent)
vim.keymap.set('v', '<C-c>', 'y',         noremap_silent)
vim.keymap.set('i', '<C-v>', '<C-r>*',    noremap_silent)
vim.keymap.set('v', '<C-v>', '"0p',       noremap_silent)
-- <C-q> で矩形選択（ターミナルが <C-v> を横取りする場合の代替）
vim.keymap.set('n', '<C-q>', '<C-v>', { noremap = true })

-- 置換（ノーマル: バッファ全体 / ビジュアル: 選択範囲。gcで置換毎に確認）
vim.keymap.set('n', '<C-r>', ':%s//gc<Left><Left><Left>', { noremap = true })

-- ビジュアル選択中の<C-r>は、選択テキストを検索パターンへ自動セットしてから置換欄へ入る
-- (正規表現特殊文字はescapeでエスケープ、複数行選択時の改行は\nへ変換して1パターンにまとめる)
local function visual_replace_with_selection()
  vim.cmd('normal! "vy')
  local selected = vim.fn.getreg('v')
  local pattern = vim.fn.escape(selected, '/\\.*$^~[]'):gsub('\n', '\\n')
  local keys = ':s/' .. pattern .. '//gc<Left><Left><Left>'
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'n', false)
end
vim.keymap.set('v', '<C-r>', visual_replace_with_selection, { desc = '選択範囲を検索欄にセットして置換' })

-- ジャンプ履歴（前/次に閲覧していた位置へ移動。ブラウザの戻る/進むに相当）
vim.keymap.set('n', '<C-Left>',  '<C-o>', noremap_silent)
vim.keymap.set('n', '<C-Right>', '<C-i>', noremap_silent)

-- ウィンドウ移動
vim.keymap.set('n', '<S-Tab>', '<C-w>w', noremap_silent)


-- チートシート(_G.__cheatsheet_path。.nvim.luaでプロジェクト毎に定義)をフロートウィンドウで
-- 表示する。表示中バッファは使い捨て(bufhidden=wipe)にし、q/<Esc>で閉じられるようにする。
-- 右クリックメニュー(PopUp.Cheatsheet)からも呼ぶためグローバル登録する
_G.__show_cheatsheet = function()
  if not _G.__cheatsheet_path then
    vim.notify('_G.__cheatsheet_path が未設定です(.nvim.lua参照)', vim.log.levels.WARN)
    return
  end
  local path = vim.fn.expand(_G.__cheatsheet_path)
  if vim.fn.filereadable(path) == 0 then
    vim.notify('cheatsheet.mdが見つかりません: ' .. path, vim.log.levels.ERROR)
    return
  end

  local width = math.floor(vim.o.columns * 0.8)
  local height = math.floor(vim.o.lines * 0.8)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].modifiable = false

  local win = vim.api.nvim_open_win(buf, true, {
    relative = 'editor',
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    style = 'minimal',
    border = 'rounded',
    title = ' Cheatsheet ',
    title_pos = 'center',
  })
  vim.wo[win].wrap = false

  local close_opts = { buffer = buf, noremap = true, silent = true }
  vim.keymap.set('n', 'q', '<cmd>close<CR>', close_opts)
  vim.keymap.set('n', '<Esc>', '<cmd>close<CR>', close_opts)
end
vim.keymap.set('n', '<leader>?', _G.__show_cheatsheet, { desc = 'チートシートをフロート表示' })

-- ==========================================================
-- 5. 自動保存
-- ==========================================================
vim.api.nvim_create_autocmd({ 'TextChanged', 'InsertLeave' }, {
  pattern = '*',
  callback = function()
    if vim.bo.modifiable and vim.bo.buftype == '' and vim.fn.expand('%') ~= '' then
      vim.cmd('silent! write')
    end
  end,
})

-- ==========================================================
-- 6. OSC 52 クリップボード (SSH 接続時)
-- ==========================================================
vim.opt.clipboard:append('unnamedplus')

if vim.env.SSH_CONNECTION or vim.env.SSH_CLIENT or vim.env.SSH_TTY then
  local function osc52_copy(lines)
    local str    = table.concat(lines, '\n')
    local base64 = vim.fn.system('base64 | tr -d "\\n"', str)
    local osc52  = '\027]52;c;' .. base64 .. '\007'
    if vim.env.TMUX then
      osc52 = '\027Ptmux;\027' .. osc52 .. '\027\\'
    end
    vim.fn.writefile({ osc52 }, '/dev/stderr', 'b')
  end

  vim.g.clipboard = {
    name  = 'osc52-custom',
    copy  = {
      ['+'] = osc52_copy,
      ['*'] = osc52_copy,
    },
    paste = {
      ['+'] = function() return { vim.fn.getreg('+'), vim.fn.getregtype('+') } end,
      ['*'] = function() return { vim.fn.getreg('*'), vim.fn.getregtype('*') } end,
    },
  }
  vim.opt.clipboard:append('unnamedplus')
end

-- ==========================================================
-- 7. macOS専用設定 (他OSでは本セクションごと除外可能)
-- ==========================================================
if vim.fn.has('mac') == 1 then
  -- IME自動切替: InsertLeave(挿入モード終了)・WinLeave(分割ウィンドウ間移動)で英数入力ソース(ABC)へ切替
  -- 要 macism (brew tap laishulu/homebrew && brew install macism)
  if vim.fn.executable('macism') == 1 then
    vim.api.nvim_create_autocmd({ 'InsertLeave', 'WinLeave' }, {
      pattern = '*',
      callback = function()
        vim.fn.system('macism com.apple.keylayout.ABC')
      end,
    })
  end

  -- Cmd+c/v/z/Shift+z を Windows風操作(4.キーマッピングの<C-z>等)と同じ挙動にする。
  -- ターミナル経由のnvimはCmdキーを既定で受信しない。iTerm2はCmd+C/VをEdit menuの
  -- コピー/ペーストとして横取りし、そもそもキーイベントをnvimへ渡さない(Kitty Keyboard
  -- Protocol関連設定を有効にしても、iTerm2のメニューショートカットが先にヒットするため無効)。
  -- そのためiTerm2側 Preferences > Profiles > 対象プロファイル > Keys > Key Bindings で
  -- 明示的なキーバインドを追加し、対応するControlキー相当のバイト列を送出させる
  -- (Cmd+CはCtrl+Cと同じ0x03、Cmd+ZはCtrl+Zと同じ0x1aを送信)。
  -- 明示バインドはメニューショートカットより優先されるためこれで転送できる。
  -- Cmd+Shift+ZはCtrl相当のバイト列が存在しないため、未使用のF5キーコード(\x1b[15~)を
  -- 代替に使い、iTerm2側でCmd+Shift+Z → F5送出の設定を追加する。
  -- Cmd+VはCtrl+V(0x16)にすると、下部ターミナルパネル(zsh)側でreadlineの
  -- quoted-insertとして横取りされ通常ペーストできなくなるため、Ctrl+Vとは別の
  -- 未使用のF6キーコード(\x1b[17~)を使う。iTerm2側でCmd+V → F6送出の設定を追加する。
  -- (Kitty Keyboard Protocol対応ターミナルへ乗り換えた場合用に<D-...>も残しておく)
  vim.keymap.set('n', '<D-z>', 'u',         noremap_silent)
  vim.keymap.set('i', '<D-z>', '<C-o>u',    noremap_silent)
  vim.keymap.set('v', '<D-z>', '<Esc>u',    noremap_silent)
  vim.keymap.set('n', '<D-S-z>', '<C-r>',     noremap_silent)
  vim.keymap.set('i', '<D-S-z>', '<C-o><C-r>', noremap_silent)
  vim.keymap.set('v', '<D-S-z>', '<Esc><C-r>', noremap_silent)
  vim.keymap.set('v', '<D-c>', 'y',         noremap_silent)
  vim.keymap.set('i', '<D-v>', '<C-r>*',    noremap_silent)
  vim.keymap.set('v', '<D-v>', '"0p',       noremap_silent)

  -- iTerm2側でCmd+Shift+Z → F5送出に割り当てた場合の受け口(Cmd+Shift+Zの代替)
  vim.keymap.set('n', '<F5>', '<C-r>',     noremap_silent)
  vim.keymap.set('i', '<F5>', '<C-o><C-r>', noremap_silent)
  vim.keymap.set('v', '<F5>', '<Esc><C-r>', noremap_silent)

  -- iTerm2側でCmd+V → F6送出に割り当てた場合の受け口(Cmd+Vの代替)。
  -- 下部ターミナルパネル(:terminalバッファ)はterminal-mode('t')経由でキー入力が
  -- 直接ジョブへ流れるため、i/vモードのマッピングでは捕捉できない。't'モード側で
  -- クリップボード内容をジョブへ直接送信する。
  vim.keymap.set('i', '<F6>', '<C-r>*', noremap_silent)
  vim.keymap.set('v', '<F6>', '"0p',    noremap_silent)
  vim.keymap.set('t', '<F6>', function()
    local job_id = vim.b.terminal_job_id
    if job_id then
      vim.fn.chansend(job_id, vim.fn.getreg('+'))
    end
  end, { desc = 'ターミナルへクリップボードをペースト(Cmd+V)' })
end

-- ==========================================================
-- 8. WSL専用設定 (他OSでは本セクションごと除外可能)
-- ==========================================================
if vim.env.WSL_DISTRO_NAME then
  -- IME自動切替: InsertLeave(挿入モード終了)・WinLeave(分割ウィンドウ間移動)でIMEをオフへ切替
  -- 実際のIME操作(GetForegroundWindow等)はWindows側常駐スクリプト(windows/tools/ime-watcher.ps1)が
  -- 行う。WSL側からexeを都度起動してIME操作自体を行う方式はGetForegroundWindowの対象がずれ
  -- 切替が効かないため使わない。
  -- \\wsl.localhost経由のファイルポーリングは高頻度なUNC越しアクセスが
  -- WSL2の9pファイルシステム層に負荷をかけWSLイメージ破損を招くため、
  -- WSL側はNamed Pipe(nvim-ime-off)へ1行書き込み通知するだけのpush型にする。
  -- InsertLeave/WinLeaveの都度powershell.exeを起動すると起動オーバーヘッドで
  -- 体感できる遅延が出るため、常駐させたpowershell.exeへjobsendで1行渡すだけにする。
  local ime_notify_cmd = {
    'powershell.exe',
    '-NoProfile',
    '-NonInteractive',
    '-WindowStyle', 'Hidden',
    '-Command',
    [[
    $p = New-Object System.IO.Pipes.NamedPipeClientStream('.', 'nvim-ime-off', [System.IO.Pipes.PipeDirection]::Out)
    $p.Connect(2000)
    $w = New-Object System.IO.StreamWriter($p)
    $w.AutoFlush = $true
    while ($line = [Console]::In.ReadLine()) {
      try { $w.WriteLine('off') } catch { break }
    }
    ]],
  }
  local ime_notify_job = vim.fn.jobstart(ime_notify_cmd)

  -- ジョブが死んでいれば(Windows再起動・パイプ切断等)透過的に再起動する
  local function ensure_ime_notify_job()
    if ime_notify_job <= 0 or vim.fn.jobwait({ ime_notify_job }, 0)[1] ~= -1 then
      ime_notify_job = vim.fn.jobstart(ime_notify_cmd)
    end
    return ime_notify_job
  end

  vim.api.nvim_create_autocmd({ 'InsertLeave', 'WinLeave' }, {
    pattern = '*',
    callback = function()
      pcall(vim.fn.jobsend, ensure_ime_notify_job(), 'off\n')
    end,
  })

  vim.api.nvim_create_autocmd('VimLeavePre', {
    once = true,
    callback = function()
      pcall(vim.fn.jobstop, ime_notify_job)
    end,
  })

  -- Windows Terminalのブラケットペーストでvisual選択に貼り付ける際、標準処理だと
  -- 選択範囲の削除で無名レジスタが書き換わり、unnamedplus経由でクリップボードも
  -- 汚染されて連続貼り付けができなくなる(2回目以降、直前に選択していたテキストが貼られる)。
  -- visualモード中のペーストだけ、選択範囲をblackholeレジスタで削除してから挿入し回避する。
  -- (Windows TerminalはCtrl+Vをターミナル側で横取りしvimのkeymapを経由しないため、
  -- 4.キーマッピングの<C-v>単体のkeymapでは対処できず、ここでvim.paste自体を上書きする)
  local default_paste = vim.paste
  vim.paste = function(lines, phase)
    local mode = vim.api.nvim_get_mode().mode
    if mode:match('^[vV\22]') and (phase == 1 or phase == -1) then
      vim.cmd('normal! "_d')
      vim.api.nvim_put(lines, 'c', false, true)
      return true
    end
    -- visual以外(cmdlineの`:` `/`入力中等)はNeovim標準実装に委譲する。
    -- nvim_putはバッファへの挿入専用APIのため、丸ごと上書きするとコマンドライン入力中の貼り付けが効かなくなる
    return default_paste(lines, phase)
  end
end

-- 長時間セッションでメモリが増える問題の調査用。:NvimMem で RSS と増加要因の候補を表示する。
-- バッファはロード済みのみをバイト数降順に並べる(get_offset(-1)は最終行の開始バイト位置)。
vim.api.nvim_create_user_command('NvimMem', function()
  local function proc_status(pattern)
    local ok, file = pcall(io.open, '/proc/self/status', 'r')
    if not ok or not file then
      return nil
    end
    local content = file:read('a')
    file:close()
    return tonumber(content:match(pattern))
  end

  local function to_mb(kb)
    return kb and string.format('%.1f MB', kb / 1024) or 'n/a(non-Linux)'
  end

  print(string.format(
    'memory: RSS=%s HWM=%s swap=%s',
    to_mb(proc_status('VmRSS:%s*(%d+)')),
    to_mb(proc_status('VmHWM:%s*(%d+)')),
    to_mb(proc_status('VmSwap:%s*(%d+)'))
  ))
  print(string.format(
    'state: loaded_buffers=%d listed_buffers=%d autocmds=%d lsp_clients=%d',
    #vim.fn.getbufinfo({ bufloaded = 1 }),
    #vim.fn.getbufinfo({ buflisted = 1 }),
    #vim.api.nvim_get_autocmds({}),
    #vim.lsp.get_clients()
  ))

  local buffers = vim.fn.getbufinfo({ bufloaded = 1 })
  local total = 0
  for _, b in ipairs(buffers) do
    local ok, size = pcall(vim.api.nvim_buf_get_offset, b.bufnr, -1)
    b._size = ok and size or 0
    total = total + b._size
  end
  table.sort(buffers, function(a, b)
    return a._size > b._size
  end)

  print(string.format('buffer_bytes_total=%.1f MB', total / 1024 / 1024))
  for i = 1, math.min(#buffers, 15) do
    local b = buffers[i]
    print(string.format(
      '  #%-4d %9.2f MB mod=%d %-8s %s',
      b.bufnr,
      b._size / 1024 / 1024,
      b.changed,
      b.buftype ~= '' and b.buftype or 'file',
      b.name ~= '' and b.name or '[No Name]'
    ))
  end
end, { desc = 'nvimのRSSとロード済みバッファの内訳を表示' })
