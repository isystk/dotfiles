#!/usr/bin/env bash
# PreToolUse hook: Bash コマンドを解析し、Allow / Deny / Ask を判定する
# settings.json の静的な allow / deny ルールを補完し、動的な判定を担当する。
# 判定結果: exit 2 でブロック、ask JSON で確認、allow JSON で許可、無出力で既定判定に委ねる。

set -u

INPUT=$(cat) || {
    echo "Guard: 入力を取得できません" >&2
    exit 2
}

# -I: 作業ディレクトリにある shlex.py などの同名ファイルを、標準ライブラリの代わりに読み込まない
python3 -I -c '
import datetime
import fnmatch
import glob
import itertools
import json
import os
import posixpath
import re
import shlex
import sys
import time

# removed: このコマンドの中で削除・移動があったか（cd 先が残っているとは限らなくなる）
STATE = {"all_allow": True, "asks": [], "cwd_unknown": False, "auto": False, "removed": False, "script": None, "unread": False, "cmd": "", "ask_cmds": []}
# auto mode のときは確認せず、auto mode の判定に任せる理由
AUTO_DELEGATED_REASONS = {"リダイレクトによるファイル書き込み"}
MAX_DEPTH = 4

def block(reason):
    print(f"Guard: {reason}", file=sys.stderr)
    sys.exit(2)

# 本当に人間へ確認する理由（戻せない操作・履歴や設定の変更・外部通信・検査できない実行）。
# これに一致しない理由は、確認を強制せず既定判定（auto mode など）に委ねる
FORCED_ASK_RE = re.compile(
    r"^(?:Git |git の -c|git による|curl の|リダイレクト|ファイルディスクリプタ|スクリプトの読み込み|find による|rm による|sort による"
    r"|.+ による(?:外部通信|スクリプト実行|コード実行|ファイル変更))"
)

def ask(reason):
    if not FORCED_ASK_RE.match(reason) or (STATE["auto"] and reason in AUTO_DELEGATED_REASONS):
        mark_unknown()
        return
    STATE["all_allow"] = False
    if reason not in STATE["asks"]:
        STATE["asks"].append(reason)
    # ログ用に、理由になったコマンドの名前を覚える
    name = STATE["cmd"] or "-"
    if name not in STATE["ask_cmds"]:
        STATE["ask_cmds"].append(name)

def mark_unknown():
    STATE["all_allow"] = False

def mark_unread():
    """読み取れない形を記録する"""
    STATE["unread"] = True
    if STATE["script"]:
        ask(STATE["script"])

# JSON取得
try:
    data = json.load(sys.stdin)
    command = data.get("tool_input", {}).get("command", "")
    if not isinstance(command, str):
        raise ValueError()
    cwd = data.get("cwd") or os.getcwd()
    STATE["auto"] = data.get("permission_mode") == "auto"
except Exception:
    block("JSON解析に失敗したため実行をブロックしました")

if not command.strip():
    sys.exit(0)

# ワークスペース内でも書き込みを確認に回すディレクトリ
WORKSPACE_PROTECTED = (".git", ".claude")
# Claude Code が作る worktree の中は、.claude の下にあっても通常の作業場所として扱う
WORKTREE_RE = re.compile(r"/\.claude/worktrees/[^/]+(?=/|$)", re.IGNORECASE)

def has_protected_part(path):
    # 大文字小文字を区別しないファイルシステム（macOS など）で .GIT のような綴りが保護を抜けないよう、小文字にそろえて比べる
    return any(part.lower() in WORKSPACE_PROTECTED for part in path.split("/"))

# 再帰的に読んでよい範囲の基準（入力の cwd。コマンド内の cd では動かさない）。ホームとその親では無効にする
_home = os.path.realpath(os.path.expanduser("~"))
_root = os.path.realpath(cwd)
READ_ROOT = None if (_home + "/").startswith(_root.rstrip("/") + "/") else _root
# 確認なしで扱える書き込み先の基準。前のコマンドの cd で .git や .claude の中に移っているときも無効にする
WORKSPACE_ROOT = READ_ROOT
if READ_ROOT is not None and has_protected_part(WORKTREE_RE.sub("", READ_ROOT)):
    WORKSPACE_ROOT = None

SEPARATORS = {";", "&&", "||", "|", "|&", "&", "(", ")"}
REDIRECTS = {">", ">>", ">|", "&>", "&>>", "<", "<<", "<<<", "<>", "<&", ">&"}
WRITE_REDIRECTS = {">", ">>", ">|", "&>", "&>>", "<>"}
ASSIGN_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "fish", "csh", "tcsh"}
INTERPRETER_RE = re.compile(
    r"^(python[0-9.]*|node|nodejs|perl|ruby|php|deno|bun|lua|luajit"
    r"|tclsh|wish|osascript|pwsh|powershell\.exe|cmd\.exe|java|Rscript"
    r"|(g|m)?awk)$",
    re.IGNORECASE,
)
DEVICE_RE = re.compile(r"^/dev/(sd|hd|vd|xvd|nvme|mmcblk|disk)")
PROC_SUBST_SHELL_RE = re.compile(
    r">\(\s*(?:[^\s()]*/)?(?:bash|sh|zsh|dash|ksh|fish|python[0-9.]*|node|nodejs"
    r"|perl|ruby|php|deno|bun|lua)\b"
)

# 秘密情報に関係するパス（.env.example などの雛形は除く）
SECRET_PATHS = [
    r"(^|/)\.ssh(/|$)",
    r"(^|/)\.aws(/|$)",
    r"(^|/)\.gnupg(/|$)",
    r"(^|/)\.config/gh(/|$)",
    r"(^|/)\.config/deepseek(/|$)",
    r"(^|/)\.setenv\.local$",
    r"(^|/)[^/]*\.env($|\.(?!example|sample|template|dist))",
    r"\.pem$",
    r"\.p12$",
    r"\.pfx$",
    r"(^|/)id_rsa[^/]*$",
    r"(^|/)id_ed25519[^/]*$",
    r"(^|/)[^/]*_ecdsa[^/]*$",
    r"(^|/)[^/]*credentials[^/]*$",
    r"(^|/)[^/]*\.key$",
    r"(^|/)secrets/.",
    r"(^|/)\.(netrc|npmrc|pgpass)$",
    r"(^|/)\.kube/config$",
    r"(^|/)\.docker/config\.json$",
    r"^/proc/([^/]+/)+environ$",
]
SECRET_RE = re.compile(
    "|".join(f"(?:{p})" for p in SECRET_PATHS),
    re.IGNORECASE,
)

EXTERNAL_COMMANDS = {"scp", "rsync", "sftp", "ftp", "socat", "wget"}
BLOCKED_NETWORK_COMMANDS = {"nc", "ncat", "telnet"}
READONLY_COMMANDS = {
    "ls", "cat", "head", "tail", "wc", "grep", "stat", "file", "pwd",
    "jq", "cut", "tr", "sort", "uniq", "basename", "dirname", "realpath",
    "test", "[", "du", "df", "echo", "printf", "sed",
}
# sed を読み取り専用として扱う形。行範囲の表示（1,30p / 5p / $p）だけ許可し、s や w、e、r などは確認に回す
SED_PRINT_RE = re.compile(r"^(?:\d+|\$)(?:,(?:\d+|\$))?p$")
# 置換は標準出力に出すだけの形に限る。区切りは / のみ、フラグは g i I p のみ（e は実行、w はファイル書き込みになるため除く）
SED_SUBST_RE = re.compile(r"^s/[^/\\\n]*/[^/\\\n]*/[gIip]*$")
# awk は {} の外のパターン部分でも system() などの任意の式を実行できる。そのため {} の有無ではなく、
# 正規表現の行範囲（/a/ / /a/,/b/ / /a/,0）と NR の比較（NR==5 / NR>=1&&NR<=30）というリテラル形だけを読み取り専用として扱う
AWK_REGEX = r"/[^/\\\n]*/"
AWK_NR = r"NR(?:==|>=|<=|>|<)\d+"
AWK_PROGRAM_RE = re.compile(
    r"^(?:" + AWK_REGEX + r"(?:,(?:" + AWK_REGEX + r"|\d+))?"
    + r"|" + AWK_NR + r"(?:&&" + AWK_NR + r")?)$"
)

CURL_BLOCK_LONG = {
    "data", "data-ascii", "data-binary", "data-raw", "data-urlencode",
    "json", "form", "form-string", "upload-file",
}
CURL_ASK_LONG = {
    "output", "remote-name", "remote-name-all", "output-dir",
    "cookie-jar", "config", "dump-header", "trace", "trace-ascii",
    "trace-time", "netrc", "netrc-file", "libcurl", "etag-save",
    "hsts", "stderr", "alt-svc",
}
CURL_ASK_TAKE_ARG_LONG = {
    "output", "output-dir", "cookie-jar", "config", "dump-header",
    "trace", "trace-ascii", "netrc-file", "etag-save", "hsts",
    "stderr", "alt-svc",
}
CURL_TAKE_ARG_LONG = {
    "header", "user-agent", "referer", "user", "cookie", "oauth2-bearer",
    "max-time", "connect-timeout", "max-redirs", "retry", "retry-delay",
    "retry-max-time", "url", "write-out", "range", "resolve", "connect-to",
    "proxy", "noproxy", "interface", "limit-rate", "speed-limit",
    "speed-time", "max-filesize", "cert", "key", "cacert", "capath",
    "ciphers", "tls-max", "cert-type", "key-type", "dns-servers",
    "local-port", "request", "keepalive-time", "parallel-max",
}
CURL_SAFE_LONG = {
    "silent", "show-error", "fail", "fail-with-body", "fail-early",
    "location", "location-trusted", "compressed", "insecure", "verbose",
    "include", "head", "get", "globoff", "path-as-is", "raw", "tr-encoding",
    "ipv4", "ipv6", "http1.0", "http1.1", "http2", "http2-prior-knowledge",
    "http3", "tlsv1.0", "tlsv1.1", "tlsv1.2", "tlsv1.3", "ssl", "ssl-reqd",
    "progress-bar", "no-progress-meter", "no-keepalive", "tcp-nodelay",
    "retry-connrefused", "retry-all-errors", "parallel",
    "suppress-connect-headers", "styled-output",
}
CURL_BLOCK_SHORT = set("dFT")
CURL_ASK_SHORT = set("ocDKO")
CURL_CONFIG_LONG = {"config", "netrc", "netrc-file"}
CURL_TAKE_ARG_SHORT = set("XbHAeEmuUwxyYzCEoDK")
CURL_SAFE_SHORT = set("sSfLiIvkGg46q0123jJRZVh")

SAFE_GIT_CONFIG_PREFIXES = ("color.", "core.quotepath", "diff.renames", "log.", "advice.")

XARGS_OPTS_WITH_ARG = {
    "-I", "-n", "-P", "-L", "-s", "-d", "-E", "-a",
    "--arg-file", "--delimiter", "--max-args", "--max-chars", "--max-procs", "--process-slot-var",
}
# xargs の渡し先のうち、標準入力から引数が加わると何をするか分からないもの（rm / mv / rmdir は別に判定する）
XARGS_ASK_TARGETS = {"find", "curl", "gh", "eval", "xargs"}
# xargs が標準入力から加える対象の代わり。展開を含むため、削除や移動の対象としては安全と判定されない
XARGS_INPUT = "$XARGS_INPUT"

# この場所を指定した実行ファイルだけは、パス指定がない形と同じに扱う
TRUSTED_BIN_DIRS = {"/bin", "/usr/bin", "/usr/local/bin", "/opt/homebrew/bin"}

# コマンドの前置きで指定しても実行内容が変わらない環境変数（LC_ で始まるものも含む）
SAFE_ENV_NAMES = {"LANG", "LANGUAGE", "TZ", "NO_COLOR", "COLUMNS"}
# 値が日付などに固定されていても、代入するとコマンドの解決や展開が変わる変数
UNSAFE_ASSIGN_NAMES = {"PATH", "HOME", "IFS", "ENV", "BASH_ENV", "ZDOTDIR", "SHELL", "CDPATH"}
UNSAFE_ASSIGN_PREFIXES = ("LD_", "DYLD_", "GIT_", "BASH_")
# zsh でコマンドの解決を差し替えられる小文字の特殊変数
ZSH_SPECIAL_NAMES = {"commands", "aliases", "galiases", "saliases", "functions", "builtins", "options"}

# 前置きコマンドのオプション。（値を取らない既知の形, 次の語を値として取る形）
WRAPPER_OPTS = {
    "command": (r"-[pvV]+", None),
    "exec": (r"-[cl]+", r"-[cl]*a"),
    "nohup": (r"--help|--version", None),
    "time": (r"-[pv]+|--verbose|--portability", r"-[pv]*[of]|--output|--format"),
}
ENV_VALUE_RE = r"-[i0v]*[uCa]|--unset|--chdir|--argv0"
ENV_SAFE_LONG = {
    "--ignore-environment", "--null", "--debug", "--block-signal",
    "--default-signal", "--ignore-signal", "--list-signal-handling",
}

GIT_EXEC_OPTS = ("--upload-pack", "--receive-pack", "--exec", "--open-files-in-pager", "--ext-diff", "--textconv")
# git grep の -O（-nO のようにまとめた形を含む）。-e などの値を取るフラグより後の文字は値なので除く
GREP_PAGER_RE = re.compile(r"-[^-efABCm]*O")

# 展開結果が数字・固定記号だけで、コマンドを作れない特殊パラメータ（$? $$ $# $! $-）。パスの一部にはなるため check_secret_paths と can_assemble_path で検査する
SAFE_SPECIAL_PARAMS = "?$#!-"
BACKTICK_RE = re.compile(r"`([^`]*)`")
REAL_TMP = os.path.realpath("/tmp")
SQ = chr(39)
BT = chr(96)
# 出力が固定的で安全なコマンド置換・その代入変数を、検査用に置き換える目印
GSV = "__GUARD_SAFE_VALUE__"
# date の書式は数字を出す指定子に限る。区切りは指定子の間に1文字だけ許す（2文字以上だと .. を作れる）。
# 先頭と末尾は指定子にして、リテラルが前後の文字とつながらないようにする
DATE_SPEC = r"%[-0]?[YCymdHMSNjsuwUWVGgFTR]"
DATE_FORMAT_RE = re.compile(r"^\+" + DATE_SPEC + r"(?:[-:/. ]?" + DATE_SPEC + r")*$")
# 目印語と、展開として数えない特殊パラメータ。実行時の文字列が検査した文字列と変わる（$! は空にもなる）
EXPANDED = r"(?:" + GSV + r"|\$[?$#!-])"
EXPANDED_RE = re.compile(EXPANDED)
# 英数字の直後の展開は、出力が拡張子や鍵ファイル名の一部になる（cert.p の後の 12 など）
GLUED_RE = re.compile(r"[A-Za-z0-9]" + EXPANDED)
# brace 展開（{a,b} と {a..z}）。${...} は変数展開なので除く
BRACE_RE = re.compile(r"(?<!\$)\{([^{}\s]*(?:,|\.\.)[^{}\s]*)\}")
MAX_BRACE_WORDS = 256
# エスケープと引用符で囲んだ部分。この中の brace は展開されない
QUOTED_RE = re.compile(r"\\.|" + chr(39) + "[^" + chr(39) + "]*" + chr(39) + r"|\"(?:\\.|[^\"\\])*\"", re.DOTALL)
# 書き込みを確認なしで許可するディレクトリ（Claude Code の scratchpad）
SCRATCH_RE = re.compile(
    "^" + re.escape(os.path.join(REAL_TMP, "claude-%d" % os.getuid()))
    + r"/(?:[^/]+/)*scratchpad/.+"
)
# <<EOF / <<-EOF / <<"EOF" / <<SQ EOF SQ / <<\EOF
HEREDOC_RE = re.compile(
    r"<<(-?)[ \t]*(?:([A-Za-z_][A-Za-z0-9_]*)"
    + "|\"([A-Za-z_][A-Za-z0-9_]*)\""
    + "|" + SQ + "([A-Za-z_][A-Za-z0-9_]*)" + SQ
    + r"|\\([A-Za-z_][A-Za-z0-9_]*))"
    # 区切り語の直後が空白・演算子・末尾でなければ一致させない（EO\F のような語の一部だけを区切り語と誤認して後続コマンドを読み飛ばさないため）
    + r"(?=[\s;&|<>()]|$)"
)

# preprocess は heredoc の区切り語をこの目印と番号に置き換え、本体を HEREDOCS に残す。
# コマンドに書かれた語と衝突しないよう、目印には乱数を含める
HEREDOC_MARK = "__GUARD_HEREDOC_" + os.urandom(8).hex() + "_"
# 書かれたとおりに渡る本体。展開を含みうるものと、本体を読めなかったものは None
HEREDOCS = []

def resolve_path(p, base):
    p = os.path.expanduser(p)
    if not p.startswith("/"):
        p = os.path.join(base, p)
    return os.path.realpath(posixpath.normpath(p))

def is_under_tmp(p, base):
    real = resolve_path(p, base)
    return real.startswith(REAL_TMP + "/") and real != REAL_TMP

GLOB_CHARS = ("*", "?", "[")
MAX_GLOB_MATCHES = 2000

def expand_braces(word):
    """brace 展開後の単語を返す。多すぎる分は打ち切る（展開を含むコマンドは Allow にしないため）"""
    done, todo = [], [word]
    while todo and len(done) + len(todo) <= MAX_BRACE_WORDS:
        w = todo.pop()
        m = BRACE_RE.search(w)
        if not m:
            done.append(w)
            continue
        body = m.group(1)
        if "," in body:
            items = body.split(",")
        else:
            a, b = body.split("..")[:2]
            if len(a) == 1 and len(b) == 1:
                items = [chr(c) for c in range(min(ord(a), ord(b)), max(ord(a), ord(b)) + 1)]
            elif a.isdigit() and b.isdigit():
                low, high = sorted((int(a), int(b)))
                items = [str(c) for c in range(low, min(high, low + MAX_BRACE_WORDS) + 1)]
            else:
                items = [a, b]
        todo.extend(w[:m.start()] + item + w[m.end():] for item in items)
    return done + todo

def check_secret_paths(args, base):
    for arg in args:
        for word in expand_braces(arg):
            value = word.split("=", 1)[-1].rstrip("/")
            # 展開が空になる場合に備えて取り除いた形と、$(pwd) の場合に備えて基準のディレクトリを当てはめた形も検査する
            for candidate in {value, EXPANDED_RE.sub("", value), value.replace(GSV, base)}:
                check_secret_value(candidate, base)

def is_secret_file(path):
    """リンクや . .. をたどった先が秘密情報か。ディレクトリは / を付け、ファイル名の形（*credentials* など）とは照合しない"""
    real = os.path.realpath(path)
    return bool(SECRET_RE.search(real + "/" if os.path.isdir(real) else real))

# シェルの [^x] と [[:alpha:]] を、Python の glob が解釈できる形に直す
BRACKET_RE = re.compile(r"\[[!^]?\]?(?:\[[:.=][^\]]*\]|[^\]])*\]")
POSIX_CLASSES = {
    "alpha": "a-zA-Z", "digit": "0-9", "alnum": "a-zA-Z0-9",
    "lower": "a-z", "upper": "A-Z", "xdigit": "0-9a-fA-F",
}
POSIX_CLASS_RE = re.compile(r"\[:(" + "|".join(POSIX_CLASSES) + r"):\]")
# zsh の **/ は何階層でも一致する
RECURSIVE_GLOB_RE = re.compile(r"/\*\*\*?(?=/)")
# 深い階層にあるかを調べずに、名前の指定だけで秘密ファイルに一致しうるかを見るための例
SECRET_NAME_SAMPLES = (
    ".env", ".env.local", "prod.env", ".setenv.local", ".netrc", ".npmrc", ".pgpass", "credentials",
    "id_rsa", "id_ed25519", "id_ecdsa", "x.pem", "x.key", "x.p12", "x.pfx",
)

def portable_glob(pattern):
    def fix(m):
        body = m.group(0)
        if body.startswith("[^"):
            body = "[!" + body[2:]
        body = POSIX_CLASS_RE.sub(lambda c: POSIX_CLASSES[c.group(1)], body)
        # 対応する範囲がない文字クラスは、広めに任意の 1 文字とみなす
        return "?" if re.search(r"\[[:.=]", body) else body
    return BRACKET_RE.sub(fix, pattern)

def check_secret_value(value, base):
    if not value:
        return
    path = os.path.join(base, os.path.expanduser(value))
    if SECRET_RE.search(value) or is_secret_file(path):
        block("秘密情報ファイルへのアクセスは禁止されています")
    # glob は実行時に展開されるため、.env* のような指定が名前の検査をすり抜ける。実在するファイルに展開して検査する
    if any(c in value for c in GLOB_CHARS) and GSV not in value:
        pattern = portable_glob(path)
        shallow = RECURSIVE_GLOB_RE.sub("", pattern)
        for n, hit in enumerate(itertools.chain.from_iterable(glob.iglob(p) for p in {pattern, shallow})):
            if n >= MAX_GLOB_MATCHES:
                # 調べきれない分に秘密ファイルが残っている可能性がある
                mark_unknown()
                break
            if SECRET_RE.search(hit) or is_secret_file(hit):
                block("秘密情報ファイルへのアクセスは禁止されています")
        if shallow != pattern and any(
            fnmatch.fnmatchcase(name, posixpath.basename(pattern)) for name in SECRET_NAME_SAMPLES
        ):
            mark_unknown()

# 再帰的な読み取りの起点を調べる上限。1 回の判定の合計で数える
SCAN_MAX_ENTRIES = 50000
SCAN_SECONDS = 1.0
SCAN = {"entries": 0, "until": None}

def reaches_secret(roots, base, follow, readable, skip_dir):
    """roots 以下を再帰的に読むと秘密ファイルに触れうるか。ワークスペース外や、調べきれない場合も True"""
    todo = []
    for root in roots:
        if GSV in root or any(c in root for c in ("$", BT, "{")):
            return True
        if STATE["cwd_unknown"] and not root.startswith("/"):
            return True
        path = os.path.join(base, os.path.expanduser(root))
        found = [path]
        if any(c in root for c in GLOB_CHARS):
            found = list(itertools.islice(glob.iglob(portable_glob(path)), MAX_GLOB_MATCHES))
            if len(found) == MAX_GLOB_MATCHES:
                return True
        for p in found:
            real = os.path.realpath(p)
            if os.path.isfile(real):
                # 起点に直接書いたファイルは check_secret_paths が検査している
                continue
            in_workspace = READ_ROOT is not None and (real + "/").startswith(READ_ROOT + "/")
            if not in_workspace and not SCRATCH_RE.match(real + "/."):
                return True
            todo.append(real)
    if SCAN["until"] is None:
        SCAN["until"] = time.monotonic() + SCAN_SECONDS
    while todo:
        try:
            entries = list(os.scandir(todo.pop()))
        except OSError:
            continue
        SCAN["entries"] += len(entries)
        if SCAN["entries"] > SCAN_MAX_ENTRIES or time.monotonic() > SCAN["until"]:
            return True
        for e in entries:
            path = os.path.realpath(e.path) if e.is_symlink() else e.path
            if os.path.isdir(path) if e.is_symlink() else e.is_dir():
                if e.is_symlink():
                    if follow:
                        return True
                elif not skip_dir(e.name):
                    todo.append(path)
            elif SECRET_RE.search(path) and readable(e.name):
                return True
    return False

GREP_VALUE_LONG = {
    "--regexp", "--file", "--max-count", "--after-context", "--before-context", "--context",
    "--directories", "--devices", "--include", "--exclude", "--exclude-dir", "--exclude-from",
    "--label", "--binary-files", "--group-separator",
}

def grep_reaches_secret(options, base):
    recursive = follow = has_pattern = False
    rules, skip_dirs, words = [], [], []
    i = 0
    while i < len(options):
        a = options[i]
        i += 1
        if a == "--":
            words.extend(options[i:])
            break
        if not a.startswith("-") or a == "-":
            words.append(a)
            continue
        if a.startswith("--"):
            name, eq, value = a.partition("=")
            if name in GREP_VALUE_LONG and not eq:
                value = options[i] if i < len(options) else ""
                i += 1
            if abbreviates(a, "--recursive") or abbreviates(a, "--directories"):
                recursive = True
            elif abbreviates(a, "--dereference-recursive"):
                recursive = follow = True
            elif abbreviates(a, "--regexp") or abbreviates(a, "--file"):
                has_pattern = True
            elif name in ("--include", "--exclude", "--exclude-dir"):
                # 角括弧とエスケープは grep と解釈が違うため、除外には使わず、対象には広めに数える
                literal = not any(c in value for c in "[\\")
                if name == "--include":
                    rules.append((True, value if literal else "*"))
                elif literal:
                    if name == "--exclude":
                        rules.append((False, value))
                    else:
                        skip_dirs.append(value)
            continue
        for j, c in enumerate(a[1:], 1):
            if c in "rR":
                recursive = True
                follow = follow or c == "R"
            elif c in "efmABCdD":
                has_pattern = has_pattern or c in "ef"
                recursive = recursive or c == "d"
                if j == len(a) - 1:
                    i += 1
                break
    if not recursive:
        return False

    def readable(name):
        # 最後に一致した指定が優先される。どれにも一致しなければ、最初の指定が --include のときだけ対象外になる
        verdict = not (rules and rules[0][0])
        for included, pattern in rules:
            if fnmatch.fnmatchcase(name, pattern):
                verdict = included
        return verdict

    roots = words if has_pattern else words[1:]
    return reaches_secret(
        roots or ["."], base, follow, readable,
        lambda name: any(fnmatch.fnmatchcase(name, d) for d in skip_dirs),
    )

FIND_EXEC = ("-exec", "-execdir", "-ok", "-okdir")
# find -exec の渡し先のうち、ファイルの中身を出力しないもの
NAME_ONLY_COMMANDS = {"ls", "echo", "printf", "basename", "dirname", "realpath", "stat", "du", "wc", "test", "["}

def find_reaches_secret(options, base):
    targets = [
        options[k + 1].rsplit("/", 1)[-1]
        for k, o in enumerate(options) if o in FIND_EXEC and k + 1 < len(options)
    ]
    if all(t in NAME_ONLY_COMMANDS for t in targets):
        return False
    i = 0
    follow = "-follow" in options
    while i < len(options) and re.fullmatch(r"-[HLPD]|-O\d*", options[i]):
        follow = follow or options[i] == "-L"
        i += 2 if options[i] == "-D" else 1
    if i < len(options) and re.fullmatch(r"-[A-Za-z]", options[i]):
        # BSD の find だけにあるオプション。起点を読み違えないように、調べられない形として扱う
        return True
    roots = list(itertools.takewhile(lambda o: not o.startswith(("-", "!")) and unmask(o) != "(", options[i:]))
    # 名前の条件で絞れるのは、最初の -exec より前にあり、否定や「または」を含まないときだけ
    tests = list(itertools.takewhile(lambda o: o not in FIND_EXEC, options))
    names = [tests[k + 1].lower() for k, o in enumerate(tests) if o in ("-name", "-iname") and k + 1 < len(tests)]
    if any(o in ("-o", "-or", "!", "-not", ",") for o in options) or any(c in n for n in names for c in "[\\"):
        names = []
    return reaches_secret(
        roots or ["."], base, follow,
        lambda name: all(fnmatch.fnmatchcase(name.lower(), n) for n in names),
        lambda name: False,
    )

def git_reads_directory(sub, args, base):
    """Git の管理外のファイルまでディレクトリごと読む形か（--no-index と、リポジトリの外を指す git diff）"""
    no_index = any(abbreviates(a, "--no-index") for a in args)
    if sub == "grep":
        return no_index or any(abbreviates(a, "--untracked") for a in args)
    if sub != "diff":
        return False
    top = base
    while top != "/" and not os.path.exists(os.path.join(top, ".git")):
        top = os.path.dirname(top)
    for a in args:
        path = os.path.realpath(os.path.join(base, os.path.expanduser(a)))
        if not a.startswith("-") and os.path.isdir(path) and (
            no_index or top == "/" or not (path + "/").startswith(top + "/")
        ):
            return True
    return False

def can_assemble_path(word):
    """展開の出力が前後の文字とつながり、検査した文字列と別のパスになりうるか"""
    if not EXPANDED_RE.search(word):
        return False
    rest = EXPANDED_RE.sub("", word)
    return bool(GLUED_RE.search(word)) or any(c in rest for c in GLOB_CHARS + ("{",))

# shlex は連続する記号を 1 トークンにまとめる（); は ) と ; に分かれない）。長い演算子から順に切り分ける
PUNCT_OPS = [
    "&>>", "<<<", "&>", "<<", "<>", ">>", ">|", ">&", "<&", "&&", "||", "|&", "<(", ">(",
    ";", "(", ")", "&", "|", ">", "<",
]

def split_punct(tok):
    if not tok or any(c not in ";&|()<>" for c in tok):
        return [tok]
    out = []
    i = 0
    while i < len(tok):
        for op in PUNCT_OPS:
            if tok.startswith(op, i):
                out.append(op)
                i += len(op)
                break
    return out

# shlex は引用符を外すため、";" や \; が本物の演算子と見分けられなくなる。
# 引用符の中の演算子を私用領域の文字に置き換えておき、演算子だけの語はそのまま残して普通の引数として扱う
OPERATOR_CHARS = ";&|()<>"
LITERAL_OPS = {ord(c): 0xE000 + ord(c) for c in OPERATOR_CHARS}
PLAIN_OPS = {v: k for k, v in LITERAL_OPS.items()}

def unmask(word):
    return word.translate(PLAIN_OPS)

def tokenize(text):
    text = QUOTED_RE.sub(lambda m: m.group(0).translate(LITERAL_OPS), text)
    lexer = shlex.shlex(text, posix=True, punctuation_chars=OPERATOR_CHARS)
    lexer.whitespace_split = True
    lexer.commenters = "#"
    tokens = []
    for tok in lexer:
        word = unmask(tok)
        if word != tok and all(c in OPERATOR_CHARS for c in word):
            tokens.append(tok)
        else:
            tokens.extend(split_punct(word))
    return tokens

def tokenize_quiet(text):
    try:
        return tokenize(text)
    except ValueError:
        return []

def paren_payload(text, start):
    """text[start:] が $( で始まるとき、(中身, 閉じ括弧の位置) を返す。閉じなければ位置は -1"""
    depth = 0
    j = start + 1
    while j < len(text):
        ch = text[j]
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0:
                return text[start + 2:j], j
        j += 1
    return text[start + 2:], -1

def find_dollar_parens(text):
    results = []
    i = 0
    while True:
        start = text.find("$(", i)
        if start == -1:
            break
        payload, end = paren_payload(text, start)
        results.append(payload)
        if end == -1:
            break
        i = end + 1
    return results

def extract_substitutions(text):
    payloads = [m.group(1) for m in BACKTICK_RE.finditer(text)]
    payloads.extend(find_dollar_parens(text))
    return [p.strip() for p in payloads if p.strip()]

def substitutions_at(text, starts):
    """preprocess が記録した位置（引用符の外にある $( とバッククォート）だけから中身を取り出す"""
    payloads = []
    for s in starts:
        if text.startswith("$(", s):
            payloads.append(paren_payload(text, s)[0])
        else:
            end = text.find(BT, s + 1)
            payloads.append(text[s + 1:] if end == -1 else text[s + 1:end])
    return [p.strip() for p in payloads if p.strip()]

def preprocess(text):
    """引用符を解釈して、後続の検査で誤検知しやすい要素を整える。

    - heredoc の本体を取り除く（引用符付き区切り語の本体はデータ、無引用なら展開対象として返す）
    - 引用符の外の改行を区切り（;）に置き換える。行頭が演算子の継続行は連結する
    - 語頭のコメントを取り除く
    - 引用符の外の $( ・バッククォート・$ だけを展開として記録する（単一引用符の中は無視）
    解釈に自信がない形（$ 引用、二重引用符内のコマンド置換、括弧内の heredoc など）は None を返し、
    呼び出し側は従来どおり改行・# を含むコマンドとして確認に回す。
    """
    buf = []
    starts = []
    bodies = []
    flags = {"expands": False, "midword_hash": False}
    pending = []
    mode = ""
    paren = 0
    in_bt = False
    last = ""
    n = len(text)
    i = 0
    while i < n:
        ch = text[i]
        if ch == "\r":
            return None
        if mode == "s":
            buf.append(ch)
            last = ch
            if ch == SQ:
                mode = ""
            i += 1
            continue
        if mode == "d":
            if ch == "\\" and i + 1 < n:
                buf.append(text[i:i + 2])
                last = text[i + 1]
                i += 2
                continue
            if ch == BT or text.startswith("$(", i):
                return None
            if ch == "$":
                if text[i + 1:i + 2] in SAFE_SPECIAL_PARAMS:
                    # $? など数字や記号しか展開されない特殊パラメータは、展開として数えない
                    buf.append(text[i:i + 2])
                    last = text[i + 1]
                    i += 2
                    continue
                flags["expands"] = True
            if ch == "\"":
                mode = ""
            buf.append(ch)
            last = ch
            i += 1
            continue

        if ch == "\\":
            if i + 1 < n and text[i + 1] == "\n":
                i += 2
                continue
            buf.append(text[i:i + 2])
            last = text[i:i + 2][-1]
            i += 2
            continue
        if ch == SQ or ch == "\"":
            mode = "s" if ch == SQ else "d"
            buf.append(ch)
            last = ch
            i += 1
            continue
        if ch == "$":
            nxt = text[i + 1:i + 2]
            if nxt == SQ or nxt == "\"":
                return None
            if nxt and nxt in SAFE_SPECIAL_PARAMS:
                buf.append(text[i:i + 2])
                last = nxt
                i += 2
                continue
            flags["expands"] = True
            if nxt == "(":
                starts.append(sum(len(x) for x in buf))
            buf.append(ch)
            last = ch
            i += 1
            continue
        if ch == BT:
            flags["expands"] = True
            if not in_bt:
                starts.append(sum(len(x) for x in buf))
            in_bt = not in_bt
            buf.append(ch)
            last = ch
            i += 1
            continue
        if ch == "#":
            prev = text[i - 1] if i > 0 else " "
            if prev in " \t\n;&|()<>":
                j = text.find("\n", i)
                i = n if j == -1 else j
                continue
            flags["midword_hash"] = True
        if ch == "(":
            paren += 1
        elif ch == ")":
            paren = max(paren - 1, 0)
        if (
            ch == "<" and text.startswith("<<", i)
            and not text.startswith("<<<", i)
            and (i == 0 or text[i - 1] != "<")
        ):
            m = HEREDOC_RE.match(text, i)
            if not m or paren > 0 or in_bt:
                return None
            delim = m.group(2) or m.group(3) or m.group(4) or m.group(5)
            pending.append((delim, bool(m.group(1)), m.group(2) is None, len(HEREDOCS)))
            buf.append("<<" + HEREDOC_MARK + str(len(HEREDOCS)))
            HEREDOCS.append(None)
            last = "x"
            i = m.end()
            continue
        if ch == "\n":
            i += 1
            if pending:
                for delim, strip_tabs, quoted, number in pending:
                    body = []
                    while True:
                        if i >= n:
                            return None
                        j = text.find("\n", i)
                        line = text[i:] if j == -1 else text[i:j]
                        i = n if j == -1 else j + 1
                        if (line.lstrip("\t") if strip_tabs else line) == delim:
                            break
                        body.append(line.lstrip("\t") if strip_tabs else line)
                    if not quoted:
                        bodies.append("\n".join(body))
                    if quoted or not any(c in line for line in body for c in ("$", BT, "\\")):
                        HEREDOCS[number] = "\n".join(body)
                pending = []
                buf.append(" ; ")
                last = ";"
            elif last in ("|", "&"):
                buf.append(" ")
            else:
                buf.append(" ; ")
                last = ";"
            continue
        buf.append(ch)
        if ch not in " \t":
            last = ch
        i += 1
    if mode != "":
        return None
    return "".join(buf), starts, bodies, flags

def is_value_payload(payload):
    """出力が日付・カレントディレクトリ・ユーザー名・ホスト名だけで、秘密パスや任意文字列を作れない置換か"""
    if "$" in payload or BT in payload or "\n" in payload:
        return False
    toks = tokenize_quiet(payload)
    if not toks or any(t in SEPARATORS or t in REDIRECTS for t in toks):
        return False
    i = 0
    while i < len(toks) and ASSIGN_RE.match(toks[i]):
        name, _, val = toks[i].partition("=")
        if name != "TZ" or not re.fullmatch(r"[A-Za-z0-9_/+:-]*", val):
            return False
        i += 1
    words = toks[i:]
    if not words:
        return False
    cmd, args = words[0], words[1:]
    if cmd in ("pwd", "whoami", "hostname"):
        return not args
    if cmd == "date":
        # 出力指定はちょうど1つにする。指定がないと英字を含む出力になり、複数あると date が失敗して空になる
        formats = [a for a in args if a not in ("-u", "--utc")]
        return len(formats) == 1 and (formats[0] == "-I" or bool(DATE_FORMAT_RE.match(formats[0])))
    return False

def relax_safe_values(scan, starts):
    """安全な値の置換（と、それを代入した変数の参照）を目印語に置き換える。

    置き換えた値は読み取り専用コマンドの引数としてのみ許可する（check_segment で検査）。
    戻り値は (置換後テキスト, 残りの置換位置, 残りの展開の有無)。置換が無ければ None。
    """
    if GSV in scan:
        return None
    spans = []
    for st in starts:
        if scan.startswith("$(", st):
            payload, end = paren_payload(scan, st)
            if end != -1 and is_value_payload(payload.strip()):
                spans.append((st, end + 1))
    if not spans:
        return None
    new = scan
    for st, en in sorted(spans, reverse=True):
        new = new[:st] + GSV + new[en:]
    names = set(re.findall(r"(?<![\w$])([A-Za-z_][A-Za-z0-9_]*)=" + GSV + r"(?!\w)", new))
    for name in names:
        # 変数名が現れる箇所は「GSV の代入」と「$NAME / ${NAME} の参照」だけに限る。
        # printf -v・read・for・declare・${NAME:-x} などで再束縛されうる形は置換せず、変数展開として確認に回す
        bare = re.findall(r"(?<!\w)" + name + r"(?!\w)", new)
        safe_assign = re.findall(r"(?<![\w$])" + name + "=" + GSV + r"(?!\w)", new)
        reads = re.findall(r"\$\{" + name + r"\}|\$" + name + r"(?!\w)", new)
        if len(bare) != len(safe_assign) + len(reads):
            continue
        first = re.search(r"(?<![\w$])" + name + "=" + GSV, new).end()
        tail = re.sub(r"\$\{" + name + r"\}|\$" + name + r"(?!\w)", GSV, new[first:])
        new = new[:first] + tail
    again = preprocess(new)
    if again is None:
        return None
    return new, again[1], again[3]["expands"]

# for NAME in 固定の語...; do 本体; done を、語ごとに展開した通常のコマンド列として検査するための解析
FOR_VALUE = r"[A-Za-z0-9_./@%+=:,-]+"
FOR_LOOP_RE = re.compile(
    r"^(?P<prefix>\s*|.*?(?:;|&&|\|\|)\s*)for\s+(?P<name>[A-Za-z_][A-Za-z0-9_]*)\s+in\s+"
    r"(?P<vals>" + FOR_VALUE + r"(?:\s+" + FOR_VALUE + r")*)(?:\s*;)+\s*do\b(?:\s*;)*\s*"
    r"(?P<body>.*?)(?:\s*;)+\s*done\s*$",
    re.S,
)
FOR_BAIL_WORDS = {
    "for", "while", "until", "do", "done", "if", "then", "elif", "else", "fi",
    "case", "esac", "select", "function", "cd", "pushd", "popd", "{", "}",
}
FOR_MAX_VALUES = 20
# 展開してよいループ変数は、小文字始まりの通常の名前だけ。PATH・HOME・IFS などの環境変数（大文字）は、
# 再束縛でコマンドの解決やチルダ展開が変わるため展開しない。zsh では小文字の path などが PATH と連動するため、それらも除く
FOR_NAME_RE = re.compile(r"^[a-z][a-z0-9_]*$")
FOR_SPECIAL_NAMES = {
    "path", "cdpath", "fpath", "manpath", "module_path", "mailpath", "psvar", "watch", "ifs",
}

def expand_for_loop(scan):
    """末尾にある for ループを、語ごとの具体的なコマンド列に展開して返す。展開できない形は None。

    語は引用符・展開・glob を含まない固定の文字だけに限る。本体で変数名が再代入されうる形、
    入れ子のループ、cd を含む形は展開せず、従来どおりの判定に任せる。
    """
    m = FOR_LOOP_RE.match(scan)
    if not m:
        return None
    name, body = m.group("name"), m.group("body")
    if not FOR_NAME_RE.match(name) or name in FOR_SPECIAL_NAMES:
        return None
    values = m.group("vals").split()
    if not body.strip() or len(values) > FOR_MAX_VALUES:
        return None
    toks = tokenize_quiet(body)
    if not toks or any(t in FOR_BAIL_WORDS for t in toks) or "<<" in body:
        return None
    ref = re.compile(r"\$\{" + name + r"\}|\$" + name + r"(?!\w)")
    rest = ref.sub("", body)
    # 参照以外に変数名が現れる形（代入・read・printf -v など）は再束縛の恐れがあるため展開しない
    if re.search(r"(?<![\w$-])" + name + r"(?!\w)", rest):
        return None
    return [m.group("prefix") + ref.sub(lambda _m, v=v: v, body) for v in values]

def is_scratch_target(target, base):
    if any(c in target for c in ("$", BT, "{", "*", "?", "[")):
        return False
    if STATE["cwd_unknown"] and not target.startswith(("/", "~")):
        return False
    return bool(SCRATCH_RE.match(resolve_path(target, base)))

def is_workspace_path(target, base):
    """展開を含まない具体的なパスで、起動時の cwd 配下か scratchpad に閉じているか"""
    if not target or GSV in target or any(c in target for c in ("$", BT, "{", "*", "?", "[", "~")):
        return False
    if STATE["cwd_unknown"] and not target.startswith("/"):
        return False
    real = resolve_path(target, base)
    if SCRATCH_RE.match(real):
        return True
    if WORKSPACE_ROOT is None or not real.startswith(WORKSPACE_ROOT + "/"):
        return False
    return not has_protected_part(real[len(WORKSPACE_ROOT) + 1:])

def is_safe_change_target(target, base):
    """rm / mv の対象が、展開を含まない具体的なパスで、/tmp 配下かワークスペース内か"""
    if not target or GSV in target or any(c in target for c in ("$", BT, "{")):
        return False
    if STATE["cwd_unknown"]:
        return False
    return is_under_tmp(target, base) or is_workspace_path(target, base)

MV_FLAGS_OK = {"--force", "--interactive", "--verbose", "--no-clobber", "--update", "--no-target-directory"}

def mv_operands(options):
    """mv の位置引数を返す。-t / -S / --backup など対象や挙動が変わるオプションがあれば None"""
    operands, rest = [], False
    for a in options:
        if rest or not a.startswith("-") or a == "-":
            operands.append(a)
        elif a == "--":
            rest = True
        elif a.startswith("--"):
            if a not in MV_FLAGS_OK:
                return None
        elif not re.fullmatch(r"-[fivnuT]+", a):
            return None
    return operands

# explorer.exe に渡せるフォルダの形式（WSL の UNC パスと Windows のドライブパス）
WSL_UNC_RE = re.compile(r"^\\\\(?:wsl\.localhost|wsl\$)\\[^\\]+((?:\\[^\\]+)*)\\?$")
WIN_DRIVE_RE = re.compile(r"^([A-Za-z]):((?:\\[^\\]+)*)\\?$")

# macOS の open が「開く」ではなく「実行・インストール」するバンドル（実体はディレクトリ）
BUNDLE_RE = re.compile(r"\.(app|bundle|pkg|mpkg|workflow|prefpane|saver|action)(/|$)", re.I)

def is_plain_dir(real):
    """実在するフォルダで、かつアプリなどのバンドルではないか"""
    return (os.path.isdir(real)
            and not BUNDLE_RE.search(real)
            and not os.path.exists(os.path.join(real, "Contents", "Info.plist")))

def is_openable_dir(arg, base):
    """explorer.exe の引数が、実在するフォルダ 1 つを指すか（ファイル・URL・オプション・バンドルは対象外）"""
    if not arg or GSV in arg or any(c in arg for c in ("$", BT)):
        return False
    m = WSL_UNC_RE.match(arg)
    if m:
        path = m.group(1).replace("\\", "/") or "/"
    else:
        m = WIN_DRIVE_RE.match(arg)
        if m:
            path = "/mnt/" + m.group(1).lower() + (m.group(2).replace("\\", "/") or "/")
        elif "\\" in arg or ":" in arg or arg.startswith("-"):
            return False
        else:
            path = arg
    return is_plain_dir(resolve_path(path, base))

def first_command_name(words):
    i = 0
    while i < len(words):
        w = words[i]
        if w in SEPARATORS or ASSIGN_RE.match(w):
            i += 1
            continue
        name = w.rsplit("/", 1)[-1]
        if name == "env" or name == "sudo" or name in WRAPPER_OPTS:
            # 値を取るオプションは、値をコマンド名と取り違えないように次の語も読み飛ばす
            value_re = ENV_VALUE_RE if name == "env" else WRAPPER_OPTS.get(name, (None, None))[1]
            i += 1
            while i < len(words) and (
                words[i].startswith("-") or ASSIGN_RE.match(words[i])
            ):
                i += 2 if value_re and re.fullmatch(value_re, words[i]) else 1
            continue
        return name
    return ""

def is_fetch_or_decode_words(words):
    name = first_command_name(words)
    if name in ("curl", "wget"):
        return True
    if name == "base64":
        for a in words[1:]:
            if a in ("-d", "--decode", "-D"):
                return True
            if a.startswith("-") and not a.startswith("--") and "d" in a[1:]:
                return True
    if name == "xxd":
        for a in words[1:]:
            if a.startswith("-") and not a.startswith("--") and "r" in a[1:]:
                return True
    return False

def is_fetch_or_decode_text(text):
    tokens = tokenize_quiet(text)
    if not tokens:
        return False
    return is_fetch_or_decode_words(tokens)

def text_has_cd(text):
    for t in tokenize_quiet(text):
        if t.rsplit("/", 1)[-1] == "cd":
            return True
    return False

def check_executable_path(word):
    """標準の場所以外を指すパスは、名前が同じでも中身が分からないため許可しない"""
    if "/" in word and os.path.dirname(word) not in TRUSTED_BIN_DIRS:
        mark_unknown()

def abbreviates(arg, full):
    """GNU 系のコマンドと git は長いオプションを先頭部分に省略できるため、省略形も一致とみなす"""
    name = arg.split("=", 1)[0]
    return len(name) > 2 and name.startswith("--") and full.startswith(name)

def is_safe_env_assign(word):
    name = word.split("=", 1)[0]
    return name in SAFE_ENV_NAMES or name.startswith("LC_")

def is_safe_shell_assign(word):
    """コマンドを伴わない代入。小文字の通常の変数か、固定的な置換の値だけを認める"""
    name, _, value = word.partition("=")
    if is_safe_env_assign(word):
        return True
    if name in FOR_SPECIAL_NAMES or name in ZSH_SPECIAL_NAMES or name.lower().endswith("_proxy"):
        return False
    if FOR_NAME_RE.match(name):
        return True
    return value == GSV and name not in UNSAFE_ASSIGN_NAMES and not name.startswith(UNSAFE_ASSIGN_PREFIXES)

def skip_wrapper_options(words, i, name):
    flag_re, value_re = WRAPPER_OPTS[name]
    while i < len(words) and words[i].startswith("-"):
        a = words[i]
        i += 1
        if a == "--":
            break
        if value_re and re.fullmatch(value_re, a):
            # 値をコマンド名と取り違えないように読み飛ばす
            mark_unknown()
            i += 1
        elif not re.fullmatch(flag_re, a):
            mark_unknown()
    return i

def check_env_value_option(option):
    """env の -C / --chdir と -a / --argv0 は、実行内容を変えるため許可しない"""
    if option in ("C", "--chdir"):
        # 以降の相対パスは基準が分からないため、安全な対象とみなさない
        STATE["cwd_unknown"] = True
        mark_unknown()
    elif option in ("a", "--argv0"):
        mark_unknown()

def skip_env_options(words, i, assigns):
    split_reason = "env -S による文字列の分割実行は禁止されています"
    while i < len(words):
        a = words[i]
        if ASSIGN_RE.match(a):
            assigns.append(a)
            i += 1
            continue
        if not a.startswith("-"):
            break
        i += 1
        if a in ("-", "--"):
            continue
        if a.startswith("--"):
            opt, eq, _ = a.partition("=")
            if abbreviates(a, "--split-string"):
                block(split_reason)
            if opt in ("--unset", "--chdir", "--argv0"):
                check_env_value_option(opt)
                if not eq:
                    i += 1
            elif opt not in ENV_SAFE_LONG:
                ask(f"env {opt} によるコード実行")
            continue
        for j in range(1, len(a)):
            c = a[j]
            if c == "S":
                block(split_reason)
            if c in "uCa":
                check_env_value_option(c)
                if j == len(a) - 1:
                    i += 1
                break
            if c not in "i0v":
                ask(f"env -{c} によるコード実行")
    return i

def strip_prefixes(words):
    i = 0
    assigns = []
    while i < len(words):
        w = words[i]
        if ASSIGN_RE.match(w):
            assigns.append(w)
            i += 1
            continue
        name = w.rsplit("/", 1)[-1]
        if name == "sudo":
            block("sudo の実行は禁止されています")
        if name in WRAPPER_OPTS:
            check_executable_path(w)
            i = skip_wrapper_options(words, i + 1, name)
            continue
        if name == "env":
            check_executable_path(w)
            i = skip_env_options(words, i + 1, assigns)
            if i >= len(words):
                block("環境変数の一括表示は禁止されています")
            continue
        break
    rest = words[i:]
    is_safe = is_safe_env_assign if rest else is_safe_shell_assign
    if not all(is_safe(a) for a in assigns):
        mark_unknown()
    return rest

def find_shell_command(options):
    for i, a in enumerate(options):
        if a == "--":
            return None
        if a.startswith("-") and not a.startswith("--") and "c" in a[1:]:
            return options[i + 1] if i + 1 < len(options) else None
        if a == "--command":
            return options[i + 1] if i + 1 < len(options) else None
        if not a.startswith("-"):
            return None
    return None

def is_script_file(arg, cwd):
    """シェルに読ませる引数が、標準入力ではないファイルを指すと言えるか"""
    if not arg or arg.startswith(("-", "+")):
        return False
    if arg.endswith(".sh"):
        return True
    if GSV in arg or any(c in arg for c in ("$", BT, "{") + GLOB_CHARS):
        return False
    # /dev/stdin や /proc/self/fd/0 は標準入力を読む。リンクをたどる前と後の両方で確かめる
    path = "/" + posixpath.normpath(os.path.join(cwd, os.path.expanduser(arg))).lstrip("/")
    real = os.path.realpath(path)
    return not any(p.startswith(("/dev/", "/proc/")) for p in (path, real)) and real != os.path.realpath("/dev/stdin")

def runs_script_file(options, cwd):
    """単純なフラグ（-e -u -x -v -n）の後に、スクリプトファイルが指定されているか"""
    for a in options:
        if re.fullmatch(r"-[euxvn]+", a):
            continue
        return is_script_file(a, cwd)
    return False

# 本体を検査できる構文のシェル
POSIX_SHELLS = {"bash", "sh", "zsh", "dash", "ksh"}

def shell_heredoc_body(executable, options, stdin_from):
    """シェルが読む標準入力が 1 つの heredoc だけだと言えるとき、その本体を返す"""
    if executable not in POSIX_SHELLS or len(stdin_from) != 1:
        return None
    fd, op, target = stdin_from[0]
    if fd not in ("", "0") or op != "<<" or not target.startswith(HEREDOC_MARK):
        return None
    flags = list(itertools.takewhile(lambda a: re.fullmatch(r"-[euxvns]+", a), options))
    rest = options[len(flags):]
    # -s がなければ、残りの引数はスクリプトファイルか、読み違えうるオプション
    if rest and not (any("s" in f for f in flags) and (rest[0] == "--" or not rest[0].startswith(("-", "+")))):
        return None
    return HEREDOCS[int(target[len(HEREDOC_MARK):])]

# then や timeout のように、フックが解釈しない語の後ろにあれば、別のコマンドとして動きうる語
HIDDEN_COMMAND_RE = re.compile(
    r"(?<![\w-])(?:git(?!\w)|(?:gh|curl|wget|sudo|rm|rmdir|mv|dd|scp|rsync|sftp|ftp|socat|nc|ncat|telnet|chmod|mkfs"
    r"|env|printenv|eval|source|find|xargs|bash|sh|zsh|dash|ksh)(?![\w-]))"
)

def may_hide_command(words):
    """フックが解釈しないコマンドの語の並びが、検査の対象になる別のコマンドを動かしうるか"""
    if any(c in w for w in words[:2] for c in ("$", BT)) or any(GSV in w for w in words[:2]):
        return True
    # /usr/bin/gi? や {git,push} は、展開した後の名前で動く
    if words[0] not in ("{", "[[") and any(c in words[0] for c in ("{",) + GLOB_CHARS):
        return True
    return any(HIDDEN_COMMAND_RE.search(w) for w in words)

def check_script_body(body, depth, cwd, reason):
    """シェルに渡す本体を検査する。見分けられない形は、許可も委譲もせず確認に回す"""
    before = STATE["script"]
    STATE["script"] = reason
    check_text(body, depth, cwd)
    STATE["script"] = before
    mark_unknown()

def skip_xargs_options(options):
    i = 0
    while i < len(options):
        a = options[i]
        if a == "--":
            return options[i + 1:]
        if a.startswith("-") and a != "-":
            if a in XARGS_OPTS_WITH_ARG:
                i += 2
            else:
                i += 1
            continue
        return options[i:]
    return []

# サブコマンドの前に置けるオプションのうち、次の語を値として取るもの（-C と設定は別に扱う）
GIT_GLOBAL_VALUE_OPTS = (
    "--git-dir", "--work-tree", "--namespace", "--attr-source", "--shallow-file", "--super-prefix",
)
# 同じく、値を取らず、実行内容を変えないもの
GIT_GLOBAL_FLAGS = {
    "-v", "--version", "-h", "--help", "-p", "--paginate", "-P", "--no-pager", "--bare",
    "--html-path", "--man-path", "--info-path", "--exec-path", "--no-replace-objects",
    "--no-lazy-fetch", "--no-optional-locks", "--no-advice", "--literal-pathspecs",
    "--glob-pathspecs", "--noglob-pathspecs", "--icase-pathspecs",
}

def parse_git(words):
    """(サブコマンド, その引数, -c の設定, -C の移動先, 知らないオプション) を返す"""
    i = 1
    configs = []
    dirs = []
    unknown = []
    while i < len(words):
        arg = words[i]
        if arg == "--":
            return None, [], configs, dirs, unknown
        if arg == "-C":
            dirs.extend(words[i + 1:i + 2])
            i += 2
            continue
        if arg in GIT_GLOBAL_VALUE_OPTS:
            i += 2
            continue
        if arg in ("-c", "--config-env"):
            if i + 1 < len(words):
                configs.append(words[i + 1])
            i += 2
            continue
        if arg.startswith("-c") and len(arg) > 2:
            configs.append(arg[2:])
            i += 1
            continue
        if arg.startswith("--config-env="):
            configs.append(arg.split("=", 1)[1])
            i += 1
            continue
        if arg.startswith("-"):
            if arg not in GIT_GLOBAL_FLAGS and not arg.startswith(tuple(o + "=" for o in GIT_GLOBAL_VALUE_OPTS)):
                unknown.append(arg)
            i += 1
            continue
        return arg, words[i + 1:], configs, dirs, unknown
    return None, [], configs, dirs, unknown

GIT_ALLOW_SUBS = {
    "status", "diff", "log", "show", "blame", "describe", "rev-parse",
    "ls-files", "ls-tree", "show-ref", "cat-file", "merge-base",
    "name-rev", "shortlog", "whatchanged", "grep", "check-ignore",
    "rev-list", "for-each-ref", "count-objects", "diff-tree", "diff-index", "diff-files",
    "check-attr", "check-ref-format", "check-mailmap", "cherry", "range-diff",
    "show-branch", "annotate", "version",
}

ARCHIVE_SAFE_OPT_RE = re.compile(r"-v|--verbose|-l|--list|--worktree-attributes|-[0-9]|--format=(tar|zip|tgz|tar\.gz)|--prefix=.*|--mtime=.*")

def is_git_read_form(sub, args):
    """書き込みもできるサブコマンドのうち、参照だけの形か"""
    if sub == "reflog":
        return not args or args[0] == "show" or args[0].startswith("-")
    if sub == "hash-object":
        # -w はオブジェクトを書き込む。-wt のようにまとめた指定も含めて除く
        return not any(a.startswith("-") and not a.startswith("--") and "w" in a for a in args)
    return (sub, args[:1]) in (("worktree", ["list"]), ("stash", ["show"]))

def check_git_inner(words):
    sub, args, configs, _, unknown = parse_git(words)

    if any(o.startswith("--exec-path=") for o in unknown):
        # git が呼び出す gpg などの外部コマンドを、指定した場所のものに差し替えられる
        ask("git による外部コマンド実行")
    elif unknown and "push" in args:
        # 知らないオプションの値を、サブコマンドと読み違えている可能性がある
        ask("Git push の実行")

    for cfg in configs:
        key = cfg.split("=", 1)[0].strip().lower()
        if not key.startswith(SAFE_GIT_CONFIG_PREFIXES) and not (
            key.startswith("alias.") or key in (
            "core.sshcommand", "core.hookspath", "core.fsmonitor",
            "core.pager", "diff.external",
        )):
            ask("git の -c による設定上書き")
        if key.startswith("alias.") or key in (
            "core.sshcommand", "core.hookspath", "core.fsmonitor",
            "core.pager", "diff.external",
        ):
            block("git の設定上書き（alias・外部コマンド実行・pager など）は禁止されています")

    if not sub:
        mark_unknown()
        return

    # apply は、読み取りだけの指定がありほかの指定がない形だけ許可する。展開を含む引数は --apply になり得るため除く
    if sub == "apply":
        options = args[: args.index("--")] if "--" in args else args
        options = [a for a in options if a.startswith("-") and a != "-"]
        read_only = {"--check", "--stat", "--numstat", "--summary"}
        if (
            any(a in read_only for a in options)
            and all(a in read_only | {"-v", "--verbose"} for a in options)
            and not any(c in a for a in args for c in "$`{*?[")
        ):
            return True

    # archive は標準出力に出すだけの形を許可する。ファイル出力・外部通信・外部コマンドの指定を避けるため、指定できるオプションを限る
    if sub == "archive":
        options = args[: args.index("--")] if "--" in args else args
        if all(
            not a.startswith("-") or ARCHIVE_SAFE_OPT_RE.fullmatch(a) for a in options
        ) and not any(c in a for a in args for c in "$`{*?["):
            return True

    read_form = is_git_read_form(sub, args)
    network = sub in ("fetch", "ls-remote")
    if sub in GIT_ALLOW_SUBS or network or read_form:
        # 外部と通信するものは許可しない
        allowed =sub in GIT_ALLOW_SUBS or read_form
        if any(abbreviates(a, "--output") for a in args):
            ask("git によるファイル出力")
        for a in args:
            if (
                a.startswith(("--upload-pack", "--receive-pack", "--exec", "--open-files-in-pager"))
                # --text は --textconv の省略形ではなく、別の正規のオプション
                or (a != "--text" and any(abbreviates(a, full) for full in GIT_EXEC_OPTS))
                or (sub == "grep" and GREP_PAGER_RE.match(a))
                or (network and "::" in a)
            ):
                ask("git による外部コマンド実行")
                break
        return allowed

    if sub == "branch":
        delete = False
        listing = False
        positional = []
        for a in args:
            if a == "--":
                continue
            if a.startswith("--"):
                name = a.split("=", 1)[0]
                if name == "--delete":
                    delete = True
                elif name in (
                    "--copy", "--move", "--force", "--track",
                    "--set-upstream-to", "--unset-upstream",
                ):
                    ask("Git branch の変更")
                    return
                elif name in (
                    "--list", "--contains", "--no-contains", "--merged",
                    "--no-merged", "--points-at", "--sort", "--format",
                    "--column", "--show-current", "--all", "--remotes",
                    "--verbose",
                ):
                    listing = True
                continue
            if a.startswith("-") and a != "-":
                if a in ("-d", "-D"):
                    delete = True
                    continue
                if a in ("-l", "-a", "-r", "-v", "-vv"):
                    listing = True
                    continue
                if any(c in a[1:] for c in "cCmMftu"):
                    ask("Git branch の変更")
                    return
                continue
            positional.append(a)
        if delete:
            ask("Git branch の削除")
            return
        if positional and not listing:
            ask("Git branch の作成")
            return
        return

    if sub == "tag":
        listing = False
        for a in args:
            if a in (
                "-d", "--delete", "-f", "--force", "-a", "--annotate",
                "-s", "--sign", "-m", "--message", "-u", "--local-user",
            ):
                ask("Git tag の変更")
                return
            if a in (
                "-l", "--list", "-n", "--contains", "--merged",
                "--points-at", "--sort", "--format",
            ):
                listing = True
                continue
            if a.startswith("-"):
                if not a.startswith("--") and any(c in a[1:] for c in "dfamsu"):
                    ask("Git tag の変更")
                    return
                continue
            if not listing:
                ask("Git tag の作成")
                return
        return

    if sub == "remote":
        if not args or all(a in ("-v", "--verbose") for a in args):
            return
        if args[0] in ("show", "get-url"):
            return
        ask("Git remote の変更")
        return

    if sub == "stash":
        if args and args[0] == "list":
            return
        ask("Git stash の操作")
        return

    if sub == "config":
        if any(
            a in ("--get", "--get-all", "--get-regexp", "--list", "-l")
            or a.startswith("--get=")
            or a.startswith("--get-regexp=")
            for a in args
        ):
            return
        ask("Git config の変更")
        return

    # 参照系の一覧にない（別名を含む）サブコマンドはローカル変更の可能性があるため確認する
    ask(f"Git {sub} の実行")

def check_git(words, cwd):
    # 履歴・差分・内容を読むだけのサブコマンドだけ許可する。それ以外の参照系（branch / tag / remote / stash list / config --get / fetch / ls-remote）は既定判定に委ねる
    if not check_git_inner(words):
        mark_unknown()
    sub, args, _, dirs, unknown = parse_git(words)
    base = cwd
    for d in dirs:
        base = resolve_path(d, base)
    if dirs:
        # 引数の相対パスは -C の移動先が基準になる
        check_secret_paths(args, base)
    if unknown or any(c in d for d in dirs for c in GLOB_CHARS) or git_reads_directory(sub, args, base):
        mark_unknown()

# スキームを省略したとき、curl がホスト名の先頭を見て HTTP 以外を選ぶもの
CURL_GUESSED_PREFIXES = ("ftp.", "dict.", "ldap.", "imap.", "smtp.", "pop3.")

def check_curl_url(url):
    low = url.strip().lower()
    if low.startswith("file:"):
        block("curl の file: URL は禁止されています")
    m = re.match(r"([a-z][a-z0-9+.-]*):/", low)
    if m:
        if m.group(1) in ("telnet", "gopher", "gophers"):
            # 任意のデータを送れるため、telnet / nc コマンドと同じ扱いにする
            block("curl の telnet: / gopher: URL は禁止されています")
        is_http = m.group(1) in ("http", "https")
    else:
        host = re.split(r"[/?#]", low, maxsplit=1)[0].rsplit("@", 1)[-1]
        # curl は {} と [] を自分で展開するため、スキームやホストの位置にあると通信先が分からない（IPv6 の [::1] は除く）
        globbed = any(c in re.sub(r"^\[[0-9a-f:.%]+\]", "", host) for c in "{[")
        is_http = not globbed and not host.startswith(CURL_GUESSED_PREFIXES) and not low.startswith("@")
    if not is_http:
        ask("curl による外部通信（HTTP 以外）")

def check_curl_write_out(value):
    """%output{} はファイルに書き込み、@ は書式をファイルから読む"""
    if value.startswith("@") or "%output{" in value:
        mark_unknown()

def check_curl(options):
    for a in options:
        if "$" in a or "`" in a:
            block("curl で変数展開を含む引数は禁止されています")

    i = 0
    while i < len(options):
        a = options[i]
        if a == "--":
            for u in options[i + 1:]:
                check_curl_url(u)
            i += 1
            continue
        if a.startswith("--"):
            name, eq, val = a[2:].partition("=")
            if name in CURL_BLOCK_LONG:
                block("curl によるデータ送信・アップロードは禁止されています")
            if name in CURL_ASK_LONG:
                # 設定ファイルは Deny の対象（データ送信など）を含められるため確認する。ファイル出力は既定判定に委ねる
                if name in CURL_CONFIG_LONG:
                    ask("curl の設定ファイル読み込み")
                else:
                    mark_unknown()
                if name in CURL_ASK_TAKE_ARG_LONG and not eq:
                    i += 1
                i += 1
                continue
            if name in CURL_TAKE_ARG_LONG:
                if not eq:
                    i += 1
                    val = options[i] if i < len(options) else ""
                if name == "request" and val.strip().upper() not in ("GET", "HEAD"):
                    block("curl による GET/HEAD 以外のメソッド指定は禁止されています")
                if name == "header" and val.startswith("@"):
                    block("curl の @file によるファイル読み込みは禁止されています")
                if name == "cookie" and "=" not in val:
                    ask("curl のクッキーファイル読み込み")
                if name == "url":
                    check_curl_url(val)
                if name == "write-out":
                    check_curl_write_out(val)
                i += 1
                continue
            if name in CURL_SAFE_LONG:
                i += 1
                continue
            mark_unknown()
            i += 1
            continue
        if a.startswith("-") and a != "-":
            j = 1
            unknown_opt = False
            while j < len(a):
                ch = a[j]
                if ch in CURL_BLOCK_SHORT:
                    block("curl によるデータ送信・アップロードは禁止されています")
                if ch in CURL_ASK_SHORT:
                    if ch == "K":
                        ask("curl の設定ファイル読み込み")
                    else:
                        mark_unknown()
                    if ch in CURL_TAKE_ARG_SHORT:
                        if j + 1 >= len(a):
                            i += 1
                        break
                    j += 1
                    continue
                if ch in CURL_TAKE_ARG_SHORT:
                    if j + 1 < len(a):
                        val = a[j + 1:]
                    else:
                        i += 1
                        val = options[i] if i < len(options) else ""
                    if ch == "X" and val.strip().upper() not in ("GET", "HEAD"):
                        block("curl による GET/HEAD 以外のメソッド指定は禁止されています")
                    if ch == "H" and val.startswith("@"):
                        block("curl の @file によるファイル読み込みは禁止されています")
                    if ch == "b" and "=" not in val:
                        ask("curl のクッキーファイル読み込み")
                    if ch == "w":
                        check_curl_write_out(val)
                    break
                if ch in CURL_SAFE_SHORT:
                    j += 1
                    continue
                unknown_opt = True
                j += 1
            if unknown_opt:
                mark_unknown()
            i += 1
            continue
        check_curl_url(a)
        i += 1

# gh のうち、リモートを変更しない（ローカルの設定・認証・検索など）グループ
GH_LOCAL_GROUPS = {
    "config", "alias", "extension", "auth", "completion", "browse", "status",
    "search", "help", "version", "ruleset", "attestation",
}
# リモートを変更する動詞。`item-create` のようなハイフン連結は各部分で照合する
GH_REMOTE_VERBS = {
    "create", "merge", "close", "reopen", "edit", "comment", "review", "ready",
    "update", "delete", "transfer", "lock", "unlock", "pin", "unpin", "upload",
    "fork", "rename", "archive", "unarchive", "sync", "run", "rerun", "cancel",
    "enable", "disable", "set", "add", "remove", "import", "link", "unlink",
    "copy", "move", "revoke", "develop", "new",
}

# PR の作成とレビュー投稿は確認、他のリモート変更は拒否
GH_PR_CREATE_REASON = "gh による外部通信（PR の作成）"
GH_REVIEW_REASON = "gh による外部通信（PR レビューの投稿）"
# gh api でレビューの投稿とみなすエンドポイント
GH_REVIEW_ENDPOINT_RE = re.compile(r"^/?repos/[^/]+/[^/]+/pulls/\d+/reviews(?:/\d+/events)?$")
# gh api で値を取るオプション。値をメソッドや位置引数と読み違えないように読み飛ばす
GH_API_VALUE_FLAGS = {
    "-X", "--method", "-f", "--raw-field", "-F", "--field", "-H", "--header",
    "-q", "--jq", "-t", "--template", "-p", "--preview", "--hostname", "--input", "--cache",
}

def check_gh_api(options):
    method = None
    has_fields = False
    has_input = False
    positional = []
    i = 0
    while i < len(options):
        a = options[i]
        i += 1
        if not a.startswith("-"):
            positional.append(a)
            continue
        # -i は値を取らないため、-iXDELETE のように他の短いオプションとまとめて書ける
        if re.match(r"-i+[A-Za-z]", a):
            a = "-" + a[1:].lstrip("i")
        if a.startswith("--"):
            name, attached, value = a.partition("=")
        else:
            name, attached, value = a[:2], a[2:], a[2:]
        if name not in GH_API_VALUE_FLAGS:
            continue
        if not attached:
            value = options[i] if i < len(options) else ""
            i += 1
        if name in ("-X", "--method"):
            method = value.upper()
        elif name == "--input":
            has_input = True
        elif name in ("-f", "-F", "--field", "--raw-field"):
            has_fields = True
            key, _, content = value.lstrip("=").partition("=")
            # query 全体をファイル・変数・コマンド置換で渡すと mutation を検査できない
            if key == "query" and "graphql" in options and content.lstrip().startswith(("@", "$", BT)):
                block("gh api graphql の query をファイル・変数・コマンド置換で渡すことは禁止されています")
    if method not in (None, "GET", "HEAD", "POST"):
        block("gh api による GET/HEAD/POST 以外のメソッド指定は禁止されています")
    graphql = "graphql" in options
    if graphql and "mutation" in " ".join(options).lower():
        block("gh api graphql の mutation は禁止されています")
    # 書き込みは POST の明示・--input・フィールド指定（暗黙の POST）。GET を明示したフィールドと graphql の query は除く
    if method == "POST" or has_input or (has_fields and method is None and not graphql):
        # positional は ["api", エンドポイント] の形だけをレビューの投稿とみなす
        if len(positional) != 2 or not GH_REVIEW_ENDPOINT_RE.match(positional[1]):
            block("gh api による PR レビュー以外のリモート変更は禁止されています（手動で実行してください）")
        ask(GH_REVIEW_REASON)

def check_gh_files(options, cwd):
    """key=@path と -F の直後に続くファイル名は引数全体の検査をすり抜けるため、取り出して検査する"""
    for a in options:
        if "=@" in a:
            check_secret_paths([a.split("=@", 1)[1]], cwd)
        elif a.startswith("-F") and len(a) > 2:
            check_secret_paths([a[2:]], cwd)

def check_gh(options, cwd):
    check_gh_files(options, cwd)
    positional = []
    unknown_flag = False
    i = 0
    while i < len(options) and len(positional) < 2:
        a = options[i]
        if a == "--":
            break
        if a in ("-R", "--repo", "--hostname"):
            i += 2
            continue
        if not a.startswith("-"):
            positional.append(a)
        elif not a.startswith(("-R", "--repo=", "--hostname=")):
            unknown_flag = True
        i += 1
    if not positional:
        return
    group = positional[0]
    if group == "api":
        check_gh_api(options)
        return
    if group in GH_LOCAL_GROUPS or len(positional) < 2:
        return
    action = positional[1]
    # 未知のオプションの値を action と読み違えうるときは緩めない
    if group == "pr" and not unknown_flag:
        if action in ("create", "new"):
            ask(GH_PR_CREATE_REASON)
            return
        if action == "review":
            ask(GH_REVIEW_REASON)
            return
    if action != "set-default" and any(p in GH_REMOTE_VERBS for p in action.split("-")):
        block("gh によるリモートの変更は禁止されています（手動で実行してください）")

def check_segment(words, depth, cwd, piped=True):
    # 入れ子の検査から戻ったら、呼び出し元のコマンド名に戻す
    outer = STATE["cmd"]
    # リダイレクトや env の検査は実行ファイルの確定前に確認を出すため、先に仮の名前を入れる
    STATE["cmd"] = first_command_name([
        w for i, w in enumerate(words)
        if w not in REDIRECTS and (i == 0 or words[i - 1] not in REDIRECTS)
    ])
    try:
        return inspect_segment(words, depth, cwd, piped)
    finally:
        STATE["cmd"] = outer

def inspect_segment(words, depth, cwd, piped):
    """1 つのコマンドを検査する。piped は、標準入力がパイプから来るか（分からないときは True）"""
    original = words
    # grep の --exclude は読まないファイルの指定なので、秘密パスとして扱わない
    check_secret_paths([
        w for w in original
        if original[0] != "grep" or not w.startswith(("--exclude=", "--exclude-dir="))
    ], cwd)
    if any(w in ("<(", ">(") for w in original):
        mark_unread()

    clean = []
    stdin_from = []
    fd = ""
    i = 0
    while i < len(original):
        w = original[i]
        if w in REDIRECTS:
            target = original[i + 1] if i + 1 < len(original) else ""
            if w.startswith("<"):
                stdin_from.append((fd, w, target))
            fd = ""
            if w in WRITE_REDIRECTS:
                if DEVICE_RE.match(target):
                    block("デバイスファイルへの書き込みは禁止されています")
                if not (target == "/dev/null" and w in (">", ">>")) and not (
                    w != "<>" and is_scratch_target(target, cwd)
                ):
                    if w != "<>" and is_workspace_path(target, cwd):
                        mark_unknown()
                    else:
                        ask("リダイレクトによるファイル書き込み")
            elif w in (">&", "<&"):
                if not target.isdigit():
                    ask("ファイルディスクリプタの操作")
            i += 2
            continue
        if w.isdigit() and i + 1 < len(original) and original[i + 1] in REDIRECTS:
            fd = w
            i += 1
            continue
        if w in ("<(", ">("):
            mark_unknown()
            i += 1
            continue
        clean.append(w)
        i += 1

    words = strip_prefixes(clean)
    if not words:
        return None

    executable = words[0].rsplit("/", 1)[-1]
    STATE["cmd"] = executable
    options = words[1:]
    check_executable_path(words[0])

    if any(GSV in w for w in words):
        if GSV in words[0] or (executable not in READONLY_COMMANDS and executable != "cd"):
            ask("コマンド置換・変数展開の値を読み取り専用以外のコマンドに渡す")
    # echo と printf はファイルを読まないため対象外（入力リダイレクト先の秘密パスは check_secret_paths が検査する）
    if executable not in ("echo", "printf") and any(can_assemble_path(w) for w in original):
        ask("展開の値が前後の文字とつながり、別のパスになりうる形")

    if executable == "printenv":
        block("環境変数の一括表示は禁止されています")
    if executable == "export" and "-p" in options:
        block("環境変数の一括表示は禁止されています")
    if executable in BLOCKED_NETWORK_COMMANDS:
        block(f"{executable} の実行は禁止されています")
    if executable.startswith("mkfs"):
        block("ファイルシステムの作成は禁止されています")
    if executable == "dd" and any(x.startswith("of=") for x in options):
        block("dd による書き込みは禁止されています")
    if executable == "chmod" and any(
        x in ("777", "0777", "a+rwx") for x in options
    ):
        block("chmod 777 による権限変更は禁止されています")

    if executable in EXTERNAL_COMMANDS:
        ask(f"{executable} による外部通信")
        return None

    if executable in SHELLS:
        payload = find_shell_command(options)
        if payload is None:
            reason = f"{executable} によるスクリプト実行"
            # auto mode ではスクリプトファイルの実行を auto mode の判定に任せる。
            # 本体がコマンドに書かれた heredoc は中身を検査し、それ以外の標準入力などから読む形は確認する
            body = None
            if STATE["auto"] and not any(w in ("<(", ">(") for w in original):
                if runs_script_file(options, cwd):
                    mark_unknown()
                    return None
                if not piped:
                    # zsh はパイプと heredoc の両方をつなげて読むため、パイプの後ろでは中身を確定できない
                    body = shell_heredoc_body(executable, options, stdin_from)
            if body is None:
                ask(reason)
            else:
                check_script_body(body, depth + 1, cwd, reason)
        else:
            check_text(payload, depth + 1, cwd)
        return None

    if executable in ("awk", "gawk", "mawk"):
        # 許可するのは「awk リテラル形のプログラム + ファイル」だけ。オプション・var=val 代入・他のプログラムは既定判定に委ねる
        ok = (
            bool(options)
            and bool(AWK_PROGRAM_RE.match(options[0]))
            and not any(a.startswith("-") or "=" in a for a in options[1:])
        )
        if not ok:
            mark_unknown()
        return None

    if INTERPRETER_RE.match(executable):
        # インタプリタは中身を検査せず既定判定に委ねる（秘密パスを引数に含むものは冒頭の検査で Block する）
        mark_unknown()
        return None

    if executable == "eval":
        payload = " ".join(unmask(o) for o in options)
        if text_has_cd(payload):
            STATE["cwd_unknown"] = True
        check_text(payload, depth + 1, cwd)
        return None

    if executable in ("source", "."):
        if (
            STATE["auto"] and options and is_script_file(options[0], cwd)
            and not any(w in ("<(", ">(") for w in original)
        ):
            mark_unknown()
            # 読み込んだファイルの中の cd は、このシェルの現在地を変える
            STATE["cwd_unknown"] = True
        else:
            ask("スクリプトの読み込み（source / .）")
        return None

    if executable == "xargs":
        # 実際の引数は標準入力から来るため検査できない。許可はせず、渡し先に応じて判定を強める
        mark_unknown()
        rest = skip_xargs_options(options)
        if not rest:
            return None
        target = strip_prefixes(rest)
        if not target:
            ask("xargs によるコード実行")
            return None
        name = target[0].rsplit("/", 1)[-1]
        if name in ("rm", "mv", "rmdir"):
            check_segment(rest + [XARGS_INPUT], depth, cwd)
            return None
        check_segment(rest, depth, cwd)
        if name in XARGS_ASK_TARGETS or name in SHELLS or (
            name == "git" and parse_git(target)[0] not in GIT_ALLOW_SUBS
        ):
            ask(f"xargs {name} によるコード実行")
        return None

    if executable == "find":
        if find_reaches_secret(options, cwd):
            mark_unknown()
        j = 0
        while j < len(options):
            o = options[j]
            if o in FIND_EXEC:
                k = j + 1
                cmd_words = []
                while k < len(options) and unmask(options[k]) not in (";", "+"):
                    cmd_words.append(options[k])
                    k += 1
                if cmd_words:
                    check_segment(cmd_words, depth, cwd)
                j = k
            elif o == "-delete":
                ask("find によるファイル削除")
            elif o in (
                "-fprint", "-fprint0", "-fprintf", "-fls", "-files0-from"
            ):
                mark_unknown()
            j += 1
        return None

    if executable == "cd":
        target = options[0] if options else os.path.expanduser("~")
        prefix = [w for w in clean[:len(clean) - len(words)] if not ASSIGN_RE.match(w)]
        if (
            # env や nohup を前置きした形と、パスを指定した形は、このシェルの cwd を変えない
            words[0] != "cd" or any(w != "command" for w in prefix)
            or len(options) > 1 or target.startswith(("-", "+")) or GSV in target
            or any(c in target for c in ("$", BT, "{") + GLOB_CHARS)
            # ~- や ~+ など、シェルだけが解釈できる形
            or (target.startswith("~") and os.path.expanduser(target) == target)
        ):
            mark_unknown()
            STATE["cwd_unknown"] = True
            return None
        return resolve_path(target, cwd)

    if executable in ("open", "explorer.exe"):
        # open は引数なしでカレントディレクトリを開く。どちらも実在するフォルダ 1 つだけ許可する
        no_arg_ok = executable == "open" and not options and is_plain_dir(cwd)
        if not no_arg_ok and not (len(options) == 1 and is_openable_dir(options[0], cwd)):
            mark_unknown()
        return None

    if executable == "curl":
        check_curl(options)
        return None

    if executable == "git":
        # GIT_SSH_COMMAND など、環境変数経由で外部コマンドや設定を差し込む形は確認する
        if any(ASSIGN_RE.match(w) and w.startswith("GIT_") for w in clean[:len(clean) - len(words)]):
            ask("Git の環境変数指定")
        check_git(words, cwd)
        return None

    if executable == "gh":
        check_gh(options, cwd)
        mark_unknown()
        return None

    if executable in ("rm", "mv", "rmdir"):
        STATE["removed"] = True

    if executable == "rm":
        recursive = False
        force = False
        targets = []
        after_dd = False
        for a in options:
            if after_dd:
                targets.append(a)
                continue
            if a == "--":
                after_dd = True
                continue
            if a.startswith("--"):
                if a == "--recursive":
                    recursive = True
                elif a == "--force":
                    force = True
                continue
            if a.startswith("-") and a != "-":
                recursive = recursive or ("r" in a[1:] or "R" in a[1:])
                force = force or ("f" in a[1:])
                continue
            targets.append(a)
        all_safe = bool(targets) and all(is_safe_change_target(t, cwd) for t in targets)
        if recursive and force and not all_safe:
            block("rm -rf は /tmp 配下かワークスペース内のみ許可されています")
        if not all_safe:
            ask("rm による削除")
        return None

    if executable == "mv":
        # rm と同じく、すべての対象が /tmp 配下かワークスペース内のときだけ確認しない
        operands = mv_operands(options)
        if operands is None or len(operands) < 2 or not all(
            is_safe_change_target(t, cwd) for t in operands
        ):
            ask("mv によるファイル変更")
        return None

    if executable == "rmdir":
        # rm と同じく、すべての対象が /tmp 配下かワークスペース内のときだけ確認しない。-p は親ディレクトリまで消すため確認に回す
        targets = [a for a in options if not a.startswith("-") or a == "-"]
        flags = [a for a in options if a.startswith("-") and a != "-"]
        if (
            not targets
            or any(a not in ("-v", "--verbose", "--ignore-fail-on-non-empty") for a in flags)
            or not all(is_safe_change_target(t, cwd) for t in targets)
        ):
            ask("rmdir によるファイル変更")
        return None

    if executable in READONLY_COMMANDS:
        if executable == "jq" and any(
            re.search(r"(\$ENV|\benv\b|\binput_filename\b)", a) for a in options
        ):
            block("jq による環境変数の参照は禁止されています")
        if executable == "grep" and grep_reaches_secret(options, cwd):
            mark_unknown()
        if executable == "sort" and any(
            abbreviates(a, "--compress-program") for a in options
        ):
            ask("sort による外部プログラム実行")
        if executable == "sort" and any(
            abbreviates(a, "--output") or abbreviates(a, "--files0-from")
            or (a.startswith("-") and not a.startswith("--") and "o" in a[1:])
            for a in options
        ):
            mark_unknown()
        # printf -v は変数への代入で、PATH などを書き換えられる
        if executable == "printf" and options and options[0].startswith("-v"):
            mark_unknown()
        if executable == "sed":
            # 許可するのは「sed -n 範囲p」と「sed s/a/b/フラグ」の形だけ。-i / -e / -f / -s などのオプションと、他のスクリプトは確認に回す
            flags = [a for a in options if a.startswith("-")]
            plain = [a for a in options if not a.startswith("-")]
            ok = "--" not in options and bool(plain) and (
                (flags == ["-n"] and SED_PRINT_RE.match(plain[0]))
                or (flags in ([], ["-n"]) and SED_SUBST_RE.match(plain[0]))
            )
            if not ok:
                mark_unknown()
        if executable == "uniq":
            # 2 つ目の位置引数は出力先として書き込まれる（-f / -s / -w の値は位置引数に数えない）
            positional, skip, rest = 0, False, False
            for a in options:
                if skip:
                    skip = False
                elif rest or not a.startswith("-") or a == "-":
                    positional += 1
                elif a == "--":
                    rest = True
                elif a in ("-f", "-s", "-w"):
                    skip = True
            if positional >= 2:
                mark_unknown()
        if executable == "file" and any(
            abbreviates(a, "--compile") or (a.startswith("-") and not a.startswith("--") and "C" in a[1:])
            for a in options
        ):
            # file -C は magic ファイルを書き出す
            mark_unknown()
        return None

    if may_hide_command(words):
        mark_unread()
    mark_unknown()
    for k, w in enumerate(words):
        if unmask(w) in SEPARATORS:
            # ssh などは引数をつなげて別のシェルに渡すため、引用符で囲んだ区切りの後ろもコマンドとして検査する
            if words[k + 1:]:
                check_segment(words[k + 1:], depth, cwd)
            break
    return None

PIPES = ("|", "|&")
# 同時に追う cwd の数の上限
MAX_CWDS = 8

def split_states(states, op):
    """演算子 op の次のコマンドが動く状態と、飛ばされる状態に分ける"""
    if op not in ("&&", "||"):
        return states, set()
    running = {s for s in states if s[1] == (op == "&&")}
    # 動く状態が 1 つもないと後ろのコマンドを検査できないため、すべての状態で動くとみなす
    return (running, states - running) if running else (states, set())

def fresh_states(cwds):
    """区切りの直後など、直前の成否が次のコマンドに影響しない状態"""
    return {(c, ok, True) for c in cwds for ok in (True, False)}

def next_states(running, moved, uncertain):
    """コマンドを実行した後の状態。moved は実行前の cwd から cd 先（cd でなければ None）への対応"""
    out = set()
    for before, _, likely in running:
        after = moved[before]
        if after is None:
            out |= {(before, True, likely), (before, False, likely)}
        elif uncertain:
            out |= {(c, ok, likely) for c in (before, after) for ok in (True, False)}
        else:
            exists = os.path.isdir(after) and os.access(after, os.X_OK) and not STATE["removed"]
            out |= {(after, True, likely), (before, False, likely and not exists)}
    return out

def check_text(text, depth, cwd):
    if depth > MAX_DEPTH:
        block("ラッパーの入れ子が深すぎるため実行をブロックしました")
    prep = preprocess(text)
    if prep is None:
        if STATE["script"]:
            ask(STATE["script"])
        # 解釈しきれない形。shlex は改行を区切りとせず、語中の # 以降も捨てるため、後続コマンドを検査できない
        if "\n" in text or "\r" in text or re.search(r"\S#", text):
            ask("改行またはコメント記号を含むコマンド")
        # 確認を強制しない代わりに、後続の行も Block 判定にかけられるよう、改行を区切りとして扱う（引用符の中では文字のまま）
        # 先に行継続（バックスラッシュと改行）を連結する。連結しないと git の次の行の push が別の語になり、検査をすり抜ける
        scan = re.sub(r"\r?\n|\r", " ; ", re.sub(r"\\\r?\n", "", text))
    else:
        scan, starts, bodies, flags = prep
        # 引用符の中を文字に置き換えてから、引用符の外の brace 展開を探す
        if BRACE_RE.search(QUOTED_RE.sub("x", scan)):
            ask("brace 展開で単語が増えるコマンド")
        if flags["midword_hash"]:
            # shlex は語中の # 以降を捨てるが、シェルでは文字として扱われる
            ask("語中に # を含むコマンド")
        if not bodies:
            expanded = expand_for_loop(scan)
            if expanded is not None:
                for text_i in expanded:
                    check_text(text_i, depth + 1, cwd)
                return
        relaxed = relax_safe_values(scan, starts)
        if relaxed:
            scan, starts, relaxed_expands = relaxed
            flags = dict(flags, expands=relaxed_expands)
    if re.search(r":\s*\(\s*\)\s*\{", scan):
        block("フォークボムの実行は禁止されています")
    if re.search(r"<\([^)]*(?:\bcurl\b|\bwget\b|\bbase64\b)", scan):
        block("取得・復号した内容の直接実行は禁止されています")
    if PROC_SUBST_SHELL_RE.search(scan):
        block("取得・復号した内容の直接実行は禁止されています")

    try:
        tokens = tokenize(scan)
    except ValueError:
        block("コマンド解析に失敗したため実行をブロックしました")

    if prep is None:
        subs = extract_substitutions(text)
        expands = any("$" in t or "`" in t for t in tokens)
    else:
        subs = substitutions_at(scan, starts)
        expands = flags["expands"]
        for body in bodies:
            # 引用符なしの heredoc 本体ではコマンド置換と変数展開が実行される
            subs.extend(extract_substitutions(body))
            if "$" in body or BT in body:
                expands = True
    for payload in subs:
        check_text(payload, depth + 1, cwd)

    if subs:
        if any(is_fetch_or_decode_text(p) for p in subs):
            first = first_command_name(tokens)
            stripped = scan.lstrip()
            if (
                stripped.startswith(("$(", "`"))
                or first in SHELLS
                or first in ("eval", "source", ".")
                or INTERPRETER_RE.match(first or "")
            ):
                block("取得・復号した内容の直接実行は禁止されています")
        ask("コマンド置換を含む引数")
    elif expands:
        ask("変数展開を含む引数")

    chain = []
    current = []
    for token in tokens:
        if token in SEPARATORS:
            chain.append((current, token))
            current = []
        else:
            current.append(token)
    if current:
        chain.append((current, ""))

    pipeline_source = False
    # 各コマンドが動きうる状態の集合 {(cwd, 直前のコマンドが成功したか, 起こりうるか)}。
    # cd の成否と && || をたどり、動きうるすべての cwd で検査する。起こりにくい失敗も、|| の後の検査のために残す
    states = line_start = fresh_states([cwd])
    running, skipped = states, set()
    subshells = []
    prev_sep = ""
    for words, sep_after in chain:
        if prev_sep not in PIPES:
            running, skipped = split_states(states, prev_sep)
        if words:
            if prev_sep not in PIPES:
                pipeline_source = False
            if pipeline_source:
                name = first_command_name(words)
                if name in SHELLS or INTERPRETER_RE.match(name):
                    block("取得・復号した内容の直接実行は禁止されています")
            if is_fetch_or_decode_words(words):
                pipeline_source = True
            piped = prev_sep in PIPES
            moved = {c: check_segment(words, depth, c, piped) for c in sorted({s[0] for s in running})}
            if sep_after not in PIPES:
                # パイプの最後のコマンドの cd は、zsh では残り、bash では残らない
                states = skipped | next_states(running, moved, prev_sep in PIPES)
        elif sep_after not in PIPES:
            pipeline_source = False

        prev_sep = sep_after
        if sep_after == "(":
            subshells.append((running, skipped, line_start))
            states = line_start = fresh_states(s[0] for s in running)
        elif sep_after == ")":
            if subshells:
                # サブシェルの中の cd は外に残らない
                running, skipped, line_start = subshells.pop()
                states = skipped | {(c, ok, likely) for c, _, likely in running for ok in (True, False)}
        elif sep_after in (";", "&"):
            # & で裏に回したコマンドの cd も残らない
            before = line_start if sep_after == "&" else states
            states = line_start = fresh_states(c for c, _, likely in before if likely)
        if len({s[0] for s in states}) > MAX_CWDS:
            mark_unknown()
            STATE["cwd_unknown"] = True
            states = line_start = fresh_states([cwd])

check_text(command, 0, cwd)

# push の deny はないため、読み取れない形でも確認する
if STATE["unread"] and re.search(r"(?<![\w-])git(?!\w)", command) and re.search(r"push(?!\w)", command):
    STATE["cmd"] = "git"
    ask("Git push の実行")

if STATE["asks"]:
    # 何が確認に回りやすいかを後で集計するための記録（コマンドの引数は残さず、理由と、理由になったコマンド名だけ）
    try:
        log_path = os.environ.get("GUARD_ASK_LOG") or os.path.expanduser("~/.claude/logs/guard-asks.log")
        os.makedirs(os.path.dirname(log_path), exist_ok=True)
        with open(log_path, "a", encoding="utf-8") as f:
            f.write("%s\t%s\t%s\n" % (
                datetime.datetime.now().strftime("%Y-%m-%dT%H:%M:%S"),
                " / ".join(STATE["ask_cmds"]),
                " / ".join(STATE["asks"]),
            ))
    except Exception:
        pass
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "ask",
            "permissionDecisionReason": "Guard: " + " / ".join(STATE["asks"]),
        }
    }, ensure_ascii=False))
elif STATE["all_allow"]:
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "allow",
            "permissionDecisionReason": "Guard: 読み取り専用と判定したため許可",
        }
    }, ensure_ascii=False))

sys.exit(0)
' <<< "$INPUT"

status=$?
# python3 が起動できない場合など、想定外の終了コードも安全側（ブロック）に倒す
if [ "$status" -ne 0 ] && [ "$status" -ne 2 ]; then
    echo "Guard: 判定処理を実行できませんでした（exit $status）" >&2
    exit 2
fi

exit "$status"
