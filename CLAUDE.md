# dotfiles

配置は `mise.toml` の `[dotfiles]` で定義したシンボリックリンクです（OS別は `mise.mac.toml` / `mise.wsl.toml`）。
リポジトリ内のファイルを編集すると `~/` 側にも反映されます。`.claude/CLAUDE.md` は `~/.claude/CLAUDE.md` そのものです。

## Commands

`-E` は Mac が `mac`、WSL が `wsl`、それ以外は省略します。

```bash
mise -C ~/dotfiles -E wsl bootstrap dotfiles status        # applied / missing / differs
mise -C ~/dotfiles -E wsl bootstrap dotfiles diff          # 適用で変わる内容
mise -C ~/dotfiles -E wsl bootstrap --only dotfiles,task   # リンク配置と雛形コピー
mise -C ~/dotfiles tasks ls                                # 手動タスク一覧
```

## Gotchas

- 配置対象を増やすときは `mise.toml` の `[dotfiles]` に追記します。リンク対象外のものもあります（`editors/` は各 `rsync.sh push/pull` で手動反映、MCP は `mise run setup:mcp`）。
- `.claude/rule-templates/` は `~/.claude/rules` として公開しません。使うときは各プロジェクトの `.claude/rules/` へコピーします（`rule-template-sync` スキル）。
- 設定やスクリプトを変更したら、`check-privacy-and-secrets` スキルで秘匿情報・個人情報の混入を確認します。
- `.setenv.local` などの個人設定は Git 管理外です。雛形は `*.example` で、`mise run bootstrap` が無い場合だけコピーします。
