#!/usr/bin/env bash
# Stop hook: 最終応答の先頭部分を読み上げる。合成・再生は scripts/tts.sh が行う（run tts と共通）
# 無効化: run tts off（~/.claude/tts-off を作成。スキル tts でも切替可）
# 要約: 応答末尾の <!-- tts: 要約 --> を優先して読む（CLAUDE.md の指示で Claude が付与）
# 調整(環境変数): TTS_MAX_CHARS(既定200)。声・エンジンの調整は scripts/tts.sh を参照

set -uo pipefail

[ -e "$HOME/.claude/tts-off" ] && exit 0

# transcript から最終 assistant テキストを抽出し、読み上げ向けに整形
python3 -c '
import sys, json, re
data = json.load(sys.stdin)
text = data.get("last_assistant_message") or ""
if not text:
    path = data.get("transcript_path", "")
    last = ""
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                try:
                    e = json.loads(line)
                except Exception:
                    continue
                m = e.get("message", {})
                if e.get("type") != "assistant" or m.get("role") != "assistant":
                    continue
                c = m.get("content", "")
                if isinstance(c, list):
                    c = "\n".join(b.get("text", "") for b in c if b.get("type") == "text")
                if c.strip():
                    last = c
    except Exception:
        pass
    text = last
# 応答末尾の読み上げ用要約 <!-- tts: ... --> があれば最後の1つだけを読む（無ければ従来どおり本文先頭）
tags = re.findall(r"<!--\s*tts:\s*(.*?)\s*-->", text, flags=re.S)
if tags and tags[-1].strip():
    text = tags[-1]
else:
    text = re.sub(r"<!--.*?-->", " ", text, flags=re.S)
text = re.sub(r"```.*?```", " ", text, flags=re.S)
text = re.sub(r"`[^`]*`", " ", text)
text = re.sub(r"https?://\S+", " ", text)
text = re.sub(r"(?:~|\.{1,2})?(?:/[\w.\-]+){2,}/?|~/[\w.\-/]*", " ", text)
text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
text = re.sub(r"[#*>|_~=-]{1,}", " ", text)
text = re.sub(r"\s+", " ", text).strip()
sys.stdout.write(text)
' 2>/dev/null | bash "$HOME/dotfiles/scripts/tts.sh" say --bg --max "${TTS_MAX_CHARS:-200}" >/dev/null 2>&1

exit 0
