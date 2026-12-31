# VSCode 拡張機能 (自作)

Laravel 向けの自作拡張機能です。各ディレクトリにソースとビルド済みの `.vsix` があります。

## 一覧

| 拡張機能 | 内容 |
|---|---|
| `laravel-phpunit-runner` | PHPUnit を Docker コンテナ内で実行する |
| `laravel-phpstan-diagnostics` | 保存時に `php -l` と PHPStan を実行し、結果をエディタに表示する |
| `laravel-blade-goto-controller` | Blade から、そのビューを描画する Controller へジャンプする |
| `laravel-goto-config` | `config()` から設定ファイルへジャンプする |
| `laravel-goto-route` | `route()` からルート定義へジャンプする |
| `laravel-blade-goto-vite` | `@vite()` から対象のアセットファイルへジャンプする |

## インストール

このディレクトリで実行します。`editors/VSCode/rsync.sh push` では、これらの拡張機能はインストールされません。

```bash
code --install-extension laravel-goto-route/laravel-goto-route-0.1.0.vsix
```

## 使い方

### laravel-phpunit-runner

| 操作 | キー |
|---|---|
| 現在のファイルのテストを実行 | `Ctrl+Shift+T` |
| カーソル位置のテストメソッドを実行（テストファイル内のみ） | `Ctrl+Shift+Alt+T` |
| テストファイルへジャンプ | `Ctrl+Shift+Alt+G` |

全テストの実行は、コマンドパレットの `PHPUnit: Run All Tests` を使います。CodeLens とステータスバーからも実行できます。
`<クラス名>.php` に対応するテストは、ワークスペース内の `<クラス名>Test.php` です。

| 設定（`laravelPhpunitRunner.*`） | 内容 | 既定値 |
|---|---|---|
| `containerName` | コンテナ名。`composePath` を指定する場合はサービス名（必須） | 空 |
| `hostProjectRoot` | ホスト側のプロジェクトルートの絶対パス（必須） | 空 |
| `containerWorkspacePath` | コンテナ側のプロジェクトルート | `/var/www/html` |
| `composePath` | `docker-compose.yml` があるディレクトリ。空なら `docker exec` を使う | 空 |
| `enableCodeLens` | CodeLens の実行ボタンを表示する | `true` |

### laravel-phpstan-diagnostics

PHP ファイルを保存すると自動で実行します。コンテナ内に `./vendor/bin/phpstan` が必要です。

| 設定（`laravelPhpstanDiagnostics.*`） | 内容 | 既定値 |
|---|---|---|
| `containerName` | コンテナ名 | `app` |
| `localWorkspacePath` | ホスト側のプロジェクトルート。この外のファイルは対象外 | `/root/projects/app` |
| `containerWorkspacePath` | コンテナ側のプロジェクトルート | `/var/www/html` |

### ジャンプ系

| 拡張機能 | 操作 | 検索対象 |
|---|---|---|
| `laravel-blade-goto-controller` | `Ctrl+Alt+G`（Mac は `Cmd+Alt+G`）、または先頭行の `Go to Controller` | `app/**/*.php` |
| `laravel-goto-config` | `config()` 上で `F12` / `Ctrl+クリック` | `config/` |
| `laravel-goto-route` | `route()` 上で `F12` / `Ctrl+クリック` | `routes/**/*.php` |
| `laravel-blade-goto-vite` | `@vite()` 上で `F12` / `Ctrl+クリック` | ワークスペースルートからのパス |

## ビルド

ソースを変更したら、対象の拡張機能のディレクトリで `.vsix` を作り直します。

```bash
npm install
npx @vscode/vsce package
```
