# コマンド置換・プロセス置換・配列の複合代入の本文に直接書いた、CR を作る ANSI-C 引用を検出する
# 字句走査（Issue `#3300`）。Git for Windows の bash 5.2 は、その本文を一度文字列へ戻してから解析し
# 直すときに CR を落とすため、ANSI-C 引用で書いた CR がこれらの中でだけ空になる。
#
# 呼び出し: LC_ALL=C awk -v list=<一覧> -f scan.awk
#   一覧は 1 行 1 ファイルで「表示名<TAB>読むパス」。ファイルは getline で読む（argv に並べない —
#   Windows のプロセス起動の長さ上限を越えないように）。
# 出力（stdout。1 行 1 件、TAB 区切り）:
#   SCANNED   <表示名>                          読み終えたファイル
#   VIOLATION <表示名> <行> <開始行> <種類> <綴り>  置換の本文にある CR の ANSI-C 引用
#   DESYNC    <表示名> <行> <理由>                字句の追跡が破綻した（対応しない括弧・未終了など）
#   ERROR     <表示名> <理由>                     読めない
# 終了コード: 0（判定は出力の行で行う）。一覧を読めないときだけ 2。
#
# 追う文脈（スタック）:
#   T 最上位 / C コマンド置換 $( … ) / P プロセス置換 <( … ) >( … ) / G 括弧 ( … ) /
#   R 配列の複合代入 =( … )（`+=(` / `declare -a x=(` を含む）/
#   A 算術 $(( … )) と (( … )) / K case … esac / Q バッククォート / D 二重引用符 /
#   S 単一引用符 / E ANSI-C 引用 $' … ' / B パラメータ展開 ${ … }
# 判定: E を閉じた時点で、C・P・R・Q のうち最も内側が C か P か R なら違反。Q（バッククォート）の
#   本文はそのまま保存されて実行時に解析されるので、CR は落ちない。
# ヒアドキュメントの本文は読み飛ばす（データとして書くことが多く、引用符の対応を追えないため）。

function push(ctx) {
  sp++
  st[sp] = ctx
  sl[sp] = lineno
  ad[sp] = 0
  ak[sp] = 0
}

function pop() {
  if (sp > 0) sp--
}

function desync(reason) {
  if (!file_desync) printf "DESYNC\t%s\t%d\t%s\n", rel, lineno, reason
  file_desync = 1
}

function is_code(ctx) {
  return ctx == "T" || ctx == "C" || ctx == "P" || ctx == "G" || ctx == "R" || ctx == "A" || ctx == "K" || ctx == "Q"
}

function hexval(s,   i, v, d) {
  v = 0
  for (i = 1; i <= length(s); i++) {
    d = index("0123456789abcdef", tolower(substr(s, i, 1))) - 1
    v = v * 16 + d
  }
  return v
}

function octval(s,   i, v) {
  v = 0
  for (i = 1; i <= length(s); i++) v = v * 8 + (index("01234567", substr(s, i, 1)) - 1)
  return v
}

# ANSI-C 引用の中身から CR を作るエスケープを探し、最初の綴りを返す（無ければ空）
function cr_escape(s,   i, n, c, j, digits, max) {
  n = length(s)
  i = 1
  while (i <= n) {
    c = substr(s, i, 1)
    if (c != "\\") { i++; continue }
    c = substr(s, i + 1, 1)
    if (c == "r") return "\\r"
    if (c == "c") {
      # bash の \c は大文字にして 0x1f との論理積を取るので、M / m / - が CR（0x0d）になる
      if (index("Mm-", substr(s, i + 2, 1)) > 0) return "\\c" substr(s, i + 2, 1)
      i += 3
      continue
    }
    if (c == "x" || c == "u" || c == "U") {
      max = (c == "x") ? 2 : (c == "u") ? 4 : 8
      digits = ""
      j = i + 2
      while (length(digits) < max && substr(s, j, 1) ~ /^[0-9A-Fa-f]$/) {
        digits = digits substr(s, j, 1)
        j++
      }
      if (digits != "" && hexval(digits) == 13) return "\\" c digits
      i = j
      continue
    }
    if (c ~ /^[0-7]$/) {
      digits = ""
      j = i + 1
      while (length(digits) < 3 && substr(s, j, 1) ~ /^[0-7]$/) {
        digits = digits substr(s, j, 1)
        j++
      }
      # bash は 8 進の値を 8 ビットへ切り詰める（\415 も CR）
      if (octval(digits) % 256 == 13) return "\\" digits
      i = j
      continue
    }
    i += 2
  }
  return ""
}

function close_ansi(   esc, k) {
  esc = cr_escape(ebuf)
  pop()
  if (esc == "") return
  for (k = sp; k >= 1; k--) {
    if (st[k] == "Q") return
    if (st[k] == "C" || st[k] == "P" || st[k] == "R") {
      printf "VIOLATION\t%s\t%d\t%d\t%s\t%s\n", rel, estart, sl[k], (st[k] == "C" ? "command-substitution" : st[k] == "P" ? "process-substitution" : "array-assignment"), esc
      return
    }
  }
}

# 語の始まりか。bash の定義どおり、引用されていない空白かメタ文字（; & | ( )）の直後（と、本文が
# 新しいコマンドとして解析されるバッククォートの開きの直後）だけを始まりとする。次の位置は同じ語の
# 途中なので始まりではない:
#   - 語の途中で閉じた $( … ) / <( … ) / $(( … )) / バッククォート（閉じの位置を wcont に持つ）の直後
#   - エスケープした文字の直後（`\ ` / `\;` なども語の一部。位置を wcont に持つ）
#   - 語の途中で行末のバックスラッシュがつないだ次の行の行頭（lead_cont）
# `{` / `}` は単独の語のときだけ予約語になるので、直後の文字を語の始まりにしない
function word_start(line, i,   p) {
  if (i == 1) return !lead_cont
  if (i - 1 == wcont) return 0
  p = substr(line, i - 1, 1)
  return index(" \t;&|()`", p) > 0
}

# コマンドの位置か（算術コマンド (( … )) を置ける位置）。bash の文法どおり、行頭（字下げを除く）と、
# 制御演算子（; & |）・括弧（サブシェルの開き・case のパターンの閉じ）・`{` / `!`・バッククォートの
# 開き・予約語（if then else elif while until do for time）の直後だけをコマンドの位置とする。予約語は
# 語として独立しているもの（`for((` を含む）に限る。`[[ … =~ … ]]` の正規表現の位置はコマンドの位置でない
function cmd_position(line, i,   j, w) {
  j = i - 1
  while (j >= 1 && index(" \t", substr(line, j, 1)) > 0) j--
  if (j < 1) return 1
  if (index(";&|(){!`", substr(line, j, 1)) > 0) return 1
  w = ""
  while (j >= 1 && substr(line, j, 1) ~ /^[a-z]$/) { w = substr(line, j, 1) w; j-- }
  if (j >= 1 && index(" \t;&|()`", substr(line, j, 1)) == 0) return 0
  return w ~ /^(if|then|else|elif|while|until|do|for|time)$/
}

function word_end(line, j,   q) {
  q = substr(line, j, 1)
  return q == "" || index(" \t;&|)`", q) > 0
}

# ヒアドキュメントの開始（i は最初の < の位置）。読み終えた位置を返す
function heredoc_start(line, i,   n, j, strip, delim, ch, k) {
  n = length(line)
  j = i + 2
  strip = 0
  if (substr(line, j, 1) == "-") { strip = 1; j++ }
  while (j <= n && index(" \t", substr(line, j, 1)) > 0) j++
  delim = ""
  while (j <= n) {
    ch = substr(line, j, 1)
    if (ch == "'" || ch == "\"") {
      k = index(substr(line, j + 1), ch)
      if (k == 0) { desync("ヒアドキュメントの区切り語の引用符が閉じていない"); return n }
      delim = delim substr(line, j + 1, k - 1)
      j += k + 1
      continue
    }
    if (ch == "\\") { delim = delim substr(line, j + 1, 1); j += 2; continue }
    if (index(" \t;&|<>()", ch) > 0) break
    delim = delim ch
    j++
  }
  if (delim == "") { desync("ヒアドキュメントの区切り語を読めない"); return n }
  hn++
  hd[hn] = delim
  hs[hn] = strip
  return j - 1
}

function scan_line(line,   n, i, c, nx, ctx, k, kw) {
  n = length(line)
  # case / esac を含まない行では、コードの文脈で英字を 1 字ずつ見る必要が無い
  kw = index(line, "case") > 0 || index(line, "esac") > 0
  lead_cont = bscont
  bscont = 0
  wcont = 0
  i = 1
  while (i <= n) {
    ctx = st[sp]
    # 文脈ごとに意味を持つ文字まで読み飛ばす（結果は 1 字ずつ読むのと同じ）
    if (ctx == "S") {
      k = index(substr(line, i), "'")
      if (k == 0) return
      pop()
      i += k
      continue
    }
    if (ctx == "E") {
      if (match(substr(line, i), /[\\']/) == 0) { ebuf = ebuf substr(line, i); return }
      ebuf = ebuf substr(line, i, RSTART - 1)
      i += RSTART - 1
    } else if (ctx == "D") {
      if (match(substr(line, i), /[\\"`$]/) == 0) return
      i += RSTART - 1
    } else if (ctx == "B") {
      if (match(substr(line, i), /[\\}'"`$]/) == 0) return
      i += RSTART - 1
    } else if (!kw) {
      if (match(substr(line, i), /[\\#'"`$()<>]/) == 0) return
      i += RSTART - 1
    }
    c = substr(line, i, 1)
    nx = substr(line, i + 1, 1)

    if (ctx == "E") {
      if (c == "\\") { ebuf = ebuf c nx; i += 2; continue }
      if (c == "'") { close_ansi(); i++; continue }
      ebuf = ebuf c
      i++
      continue
    }
    if (ctx == "D") {
      if (c == "\\") { i += 2; continue }
      if (c == "\"") { pop(); i++; continue }
      if (c == "`") { push("Q"); i++; continue }
      if (c == "$") {
        if (nx == "(" && substr(line, i + 2, 1) == "(") { push("A"); ak[sp] = 1; i += 3; continue }
        if (nx == "(") { push("C"); i += 2; continue }
        if (nx == "{") { push("B"); i += 2; continue }
      }
      i++
      continue
    }
    if (ctx == "B") {
      if (c == "\\") { i += 2; continue }
      if (c == "}") { pop(); wcont = i; i++; continue }
      if (c == "'") { push("S"); i++; continue }
      if (c == "\"") { push("D"); i++; continue }
      if (c == "`") { push("Q"); i++; continue }
      if (c == "$") {
        if (nx == "'") { push("E"); ebuf = ""; estart = lineno; i += 2; continue }
        if (nx == "(" && substr(line, i + 2, 1) == "(") { push("A"); ak[sp] = 1; i += 3; continue }
        if (nx == "(") { push("C"); i += 2; continue }
        if (nx == "{") { push("B"); i += 2; continue }
      }
      i++
      continue
    }

    # ここから先はコードの文脈（T C P G R A K Q）
    # エスケープした文字は語の一部。行末のバックスラッシュは次の行をつなぐので、つないだ先の行頭が
    # 語の途中か（バックスラッシュ自体が語の途中か）を次の行へ持ち越す
    if (c == "\\") {
      if (i >= n) bscont = !word_start(line, i)
      else wcont = i + 1
      i += 2
      continue
    }
    if (c == "#" && ctx != "A" && word_start(line, i)) {
      # バッククォートの本文は閉じのバッククォートを先に探してから解析されるので、
      # 本文の中のコメントは閉じを越えない（"… `#123` …" の形）
      if (ctx != "Q") return
      k = index(substr(line, i + 1), "`")
      if (k == 0) return
      pop()
      wcont = i + k
      i += k + 1
      continue
    }
    if (c == "'") { push("S"); i++; continue }
    if (c == "\"") { push("D"); i++; continue }
    if (c == "`") {
      if (ctx == "Q") { pop(); wcont = i } else push("Q")
      i++
      continue
    }
    if (c == "$") {
      if (nx == "'") { push("E"); ebuf = ""; estart = lineno; i += 2; continue }
      if (nx == "\"") { push("D"); i += 2; continue }
      if (nx == "(" && substr(line, i + 2, 1) == "(") { push("A"); ak[sp] = 1; i += 3; continue }
      if (nx == "(") { push("C"); i += 2; continue }
      if (nx == "{") { push("B"); i += 2; continue }
      i++
      continue
    }
    if (ctx == "A") {
      if (c == "(") { ad[sp]++; i++; continue }
      if (c == ")") {
        if (ad[sp] > 0) { ad[sp]--; i++; continue }
        if (nx == ")") { k = ak[sp]; pop(); if (k) wcont = i + 1; i += 2; continue }
        desync("算術展開の閉じ括弧が対応しない")
        pop()
        i++
        continue
      }
      i++
      continue
    }
    if ((c == "<" || c == ">") && nx == "(") { push("P"); i += 2; continue }
    if (c == "<" && nx == "<") {
      if (substr(line, i + 2, 1) == "<") { i += 3; continue }
      i = heredoc_start(line, i) + 1
      continue
    }
    # 配列の複合代入（`a=(` / `a+=(`）。並びは文字列へ戻して解析し直されるので、置換と同じく CR が落ちる
    if (c == "(" && i > 1 && substr(line, i - 1, 1) == "=") { push("R"); i++; continue }
    if (c == "(") {
      # 算術コマンド (( … )) はコマンドの位置にだけ置ける。それ以外の位置（`[[ $v =~ ((a|b)-x)$ ]]` の
      # 正規表現・extglob の `@((`）の (( は括弧の入れ子。迷う位置は算術と読む側へ倒す — 算術と読み
      # 違えても対応しない閉じ括弧で検査不成立になるだけだが、括弧と読み違えると中の `<<` を
      # ヒアドキュメントと読んで後続の行を読み飛ばしうる
      if (nx == "(" && cmd_position(line, i)) { push("A"); i += 2; continue }
      push("G")
      i++
      continue
    }
    if (c == ")") {
      if (ctx == "C" || ctx == "P") { pop(); wcont = i; i++; continue }
      if (ctx == "G" || ctx == "R") { pop(); i++; continue }
      if (ctx == "K") { i++; continue }
      desync("対応する開き括弧が無い )")
      i++
      continue
    }
    if (c == "c" && substr(line, i, 4) == "case" && word_start(line, i) && (substr(line, i + 4, 1) == "" || index(" \t", substr(line, i + 4, 1)) > 0)) {
      push("K")
      i += 4
      continue
    }
    # パターンの並び（`fi|done|esac)`）の途中の esac は予約語ではない
    if (c == "e" && substr(line, i, 4) == "esac" && word_start(line, i) && substr(line, i - 1, 1) != "|" && word_end(line, i + 4)) {
      if (ctx == "K") pop(); else desync("対応する case が無い esac")
      i += 4
      continue
    }
    i++
  }
}

function scan_file(path,   r, line, t) {
  sp = 0
  st[0] = "T"
  sl[0] = 0
  hn = 0
  hi = 0
  lineno = 0
  file_desync = 0
  bscont = 0
  while ((r = (getline line < path)) > 0) {
    lineno++
    sub(/\r$/, "", line)
    if (hi > 0) {
      bscont = 0
      t = line
      if (hs[hi]) sub(/^\t+/, "", t)
      if (t == hd[hi]) {
        hi++
        if (hi > hn) { hi = 0; hn = 0 }
      }
      continue
    }
    scan_line(line)
    if (st[sp] == "E") ebuf = ebuf "\n"
    if (hn > 0) hi = 1
  }
  if (r < 0) {
    printf "ERROR\t%s\t読めない\n", rel
    close(path)
    return
  }
  close(path)
  if (hi > 0) desync("ヒアドキュメントが閉じないままファイルが終わった（区切り語 " hd[hi] "）")
  else if (sp > 0) desync("文脈 " st[sp] " が閉じないままファイルが終わった（" sl[sp] " 行目で開始）")
  printf "SCANNED\t%s\n", rel
}

BEGIN {
  if (list == "") { print "ERROR\t-\t一覧が指定されていない"; exit 2 }
  while ((r = (getline entry < list)) > 0) {
    tab = index(entry, "\t")
    if (tab == 0) { printf "ERROR\t%s\t一覧の行に TAB が無い\n", entry; continue }
    rel = substr(entry, 1, tab - 1)
    scan_file(substr(entry, tab + 1))
  }
  if (r < 0) { print "ERROR\t-\t一覧を読めない"; exit 2 }
  close(list)
}
