---
name: privacy-review
description: 公開・共有の前やコミット前に、gitleaks では拾えない個人情報（メールアドレス、ローカル絶対パス、個人サイトのURL）や顧客名・案件名などのプロジェクト固有情報、秘匿ファイルの誤追跡が混入していないかを確認し、リスクレベル付きで判定する。「個人情報が含まれていないか確認して」「公開して大丈夫か見て」等の依頼で使う。コードの脆弱性は security-review の対象。
---

# Privacy Review

APIキー・トークン・秘密鍵などの秘密情報の検査は `gitleaks` に任せ、このスキルは gitleaks が拾わないものを確認する。

## 1. 対象を決める

指定がなければ、コミット前の変更（`git diff --cached`、`git diff`、`git ls-files --others --exclude-standard`）を読む。公開前の確認では、追跡ファイル全体と履歴を対象にする。

## 2. 秘密情報は gitleaks で検査する

```bash
gitleaks git --staged --redact --no-banner   # ステージ済み
gitleaks dir . --redact --no-banner          # 作業ツリー全体
gitleaks git . --redact --no-banner          # 履歴（公開前）
```

`gitleaks` が無い場合は未検査として報告し、導入（`mise install`）を案内する。

## 3. 秘匿ファイルが追跡されていないか確認する

```bash
git ls-files | grep -E '(^|/)(\.env(\..+)?|\.setenv\.local|\.gitconfig\.local|hosts\.yml)$|\.(pem|key)$' | grep -v '\.example$'
```

## 4. 個人情報を検索する

```bash
# メールアドレス
git grep --untracked -nIE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' | grep -vE '@example\.|noreply'
# ローカル絶対パス
git grep --untracked -nIE '(/Users/|/home/|[A-Za-z]:\\+Users\\+)[A-Za-z0-9._-]+'
# 履歴の作者・コミッターのメールアドレス（公開前）
git log --all --format='%ae%n%ce' | sort -u
```

## 5. 内容を読んで確認する

検索では拾えないので、対象の差分やファイルを読んで次を確認する。

- 顧客名、社内の案件コード、未公開のプロダクト名
- 社内限定のドメインや IP アドレス
- 個人のサイトやブログの URL、氏名

## 6. 判定して報告する

| レベル | 対象 | 対処 |
|---|---|---|
| Critical | 本物の秘密情報、秘匿ファイルの追跡 | コミット・公開を止めて修正する。公開済みなら鍵を失効させる |
| Warning | 個人のメールアドレス・URL、顧客名、固有の絶対パス | 公開してよいかユーザーに確認する |
| Review | ダミー値か実値か判断しにくいもの | 文脈で判断し、理由を添える |
| Safe | `example.com` などのダミー値 | 対応不要 |

報告には、総合判定、レベル別の件数、該当ファイルと行、推奨する対処、実行しなかった検査を書く。秘密情報の値は伏せる。
