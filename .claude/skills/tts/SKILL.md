---
name: tts
description: Use when the user wants Claude Code (or the terminal) to speak - turn spoken (text-to-speech) replies on or off, check status, read a given text aloud, stop playback, or set up the VOICEVOX engine. Triggers on "音声読み上げをON/OFF", "読み上げを止めて", "しゃべらせて", "これを読み上げて", "TTSオフ", "VOICEVOXを構築して", "音が出ない", "/tts".
---

# tts

## 概要

音声読み上げ（VOICEVOX ずんだもん）の操作は `~/dotfiles/scripts/tts.sh`（`run tts`）にまとまっている。このスキルは指示に合うサブコマンドを実行するだけで、docker や kill を直接打たない。

Claude Code の応答は Stop フック `~/.claude/hooks/tts-speak.sh` が同じスクリプトで読み上げる。`run` はシェルのエイリアスなので、Bash ツールからは `bash ~/dotfiles/scripts/tts.sh` を呼ぶ。

## 操作

| 指示 | コマンド（`bash ~/dotfiles/scripts/tts.sh` に続ける） |
|---|---|
| ON にして | `on` |
| OFF にして / 読み上げを止めて | `off`（再生とエンジンも停止） |
| 指定なし（`/tts` のみ） | `toggle` |
| 状態を教えて | `status` |
| 「〜」としゃべって | `say '〜'` |
| ファイルや出力を読んで | `... \| bash ~/dotfiles/scripts/tts.sh say` |
| 音声ファイルにして | `say --out 出力先.wav '〜'`（`.mp3` も可。再生せず保存し、同名は上書き） |
| 今の再生だけ止めて | `stop` |
| 構築して / 音が出ない | `setup -y` |

`say` のオプション: `--speaker N`（既定3=ずんだもん） / `--speed X`（0.5〜2.0、既定1.5） / `--max N`（N文字以内の文末で切る）

`say` は `--bg` を付けず前景で実行する。裏で再生すると、応答の終わりに Stop フックの読み上げが始まって途中で打ち切られる。長文は Bash の `timeout` を延ばす。

実行後は ON/OFF とエンジンの状態を簡潔に報告する。

## 注意

- `--out` で作った音声を公開するときは「VOICEVOX:ずんだもん」などのクレジット表記が必要
- ON/OFF のフラグ `~/.claude/tts-off` はグローバルなので、全プロジェクト・全セッションに効く。`say` は OFF 中でも読む
- 初回の `setup` はイメージ取得で数分かかる。実行前にユーザーへ伝え、Bash のタイムアウトを延ばすかバックグラウンドで実行する
- Docker が使えない macOS は `brew install --cask voicevox` を提案し、承諾後に実行する。前提が足りないときは伝えて終了し、勝手にインストールしない
- `setup` が「SoX がない」と出たら、`sudo apt install sox` をユーザーに実行してもらう
- 起動に失敗するときは `docker logs voicevox_engine_tts` で原因を確認する
- 音声入力（`/voice`、マイク入力）とは別機能
