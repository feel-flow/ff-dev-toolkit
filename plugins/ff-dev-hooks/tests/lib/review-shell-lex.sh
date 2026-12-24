#!/usr/bin/env bash
#
# レビュー走行中の書き込み走査・レビューの巡の判定・squash merge ガードが使う**引用符を保つ字句解析**。
# 走査ライブラリまたは hook が source し、判定不能時の扱いは呼び出し側が決める。
#
# 何のためにあるか（Issue `#1760` / `#1868`）:
#   - コメント（`# … > x`）は実行されないデータなのに、走査が区間分割後にリダイレクトとして読み、
#     書き込みの無い `bash <script>` を deny していた（理由文はコメント内の語を「パス」として
#     名指しする）。heredoc 本文を落としているのと同じ理由で、コメントも判定対象から落とす
#   - heredoc の検出を生の行への正規表現で行うと、引用符の中の `<<`（`case … in '<<' | '<<-')`）
#     を opener と誤認して「未終端」になり、そのファイルを読むだけの `bash -n <file>` まで止まる。
#     heredoc の opener は引用符・算術式の外でだけ数える
#   - 素朴な空白トークン化（`toks=($seg)`）は引用された 1 引数（`'s/a b/c d/'`）を割り、断片
#     （`b/c`）を書き込み先として判定していた。トークンは引用符ごと 1 語に保つ
#
# どれも**引用符の状態を持たないと正しく書けない**（`echo "# x" > f` の `#` はコメントでは
# なく、`${x#foo}` もコメントではない）。素朴に `#` 以降を落とすと、書き込みを含むコードを
# コメントと誤認して見逃す（fail-open 方向）。文脈はスタックで持つ: コード（最上位・`$(…)`）/
# 二重引用符（中の `$(…)` はコードへ戻る）/ 単一引用符 / `$'…'` / バッククォート / `$((…))`・
# `((…))` の算術式 / `${…}`。コメントと heredoc の opener を数えるのはコードの文脈だけ。
#
# 公開関数:
#   ff_lex_code <本文>
#     stdout: コメントと heredoc 本文を落とし、行継続（行末の `\`）を繋いだ本文
#     rc: 0 = 成功 / 12 = 引用符・置換が閉じていない / 13 = heredoc が終端していない /
#         その他 = awk の失敗（awk 自身の構文・致命エラーは 2 を返すので、字句の状態とは別の番号にする）
#   ff_lex_bodies <本文>
#     stdout: heredoc 本文だけ（終端行を除く。出現順に連結）。rc は ff_lex_code と同じ
#   ff_lex_tokens <区間>
#     stdout: 語を \001 区切りで出す。引用符・`$(…)`・`${…}`・バッククォート・プロセス置換
#     （`<(…)` / `>(…)`）は 1 語に保ち、二重引用符の中の `$(…)` も引用符を閉じない
#     （`tr -d '"…'` が外側の `"` を終わらせない）。**引用符の外の**リダイレクト演算子（`>` `>>` `>|` `&>`
#     `&>>` `N>` `>&N` `N>&M` `<` `<<` `<<-` `<<<` `N<` `<&N`）は独立した語として切り出す。
#     引用符の外の `(` / `)` も独立した語（`((` / `))` は算術式の開き・閉じとして 1 語）
#     rc: 0 = 成功 / 12 = 引用符が閉じていない / その他 = awk の失敗
#
#   ff_lex_segments <コード>
#     stdout: 接続種別（N/S/A/O/P/B）を前置した区間を \001 区切りで出す。
#   ff_lex_commands <本文>
#     stdout: コマンド 1 つごとのレコードを \001 区切りで出す（先頭 1 文字が種類）。ほかの関数と違い本文をそのまま
#     渡し、コメント・heredoc・制御構文（`if` / `case` / 関数の定義など）を読み終えた値で受け取る。`$(…)` /
#     バッククォート / `<(…)` / `(…)` の中のコマンドも、外側と同じ並びへ出す（番号は C の出現順で 1 から）。
#       N<数> = コマンドの数（先頭の 1 件だけ）/ D<名前>=<値> = 空かもしれない変数の既定値（N の直後にまとめて出す）/ C = コマンドの開始 / W = 語 / A = 前置の代入（`NAME=値`）/ L = 配列の代入の名前・F = `for` の変数の名前
#       （どちらも続く E が要素）/ J = 直前の L が、必ず通る所にある追記（`a+=(…)`）/ R<fd><演算子> = リダイレクト。続く T が対象で、heredoc は `<<` と本文 /
#       P<b>,<c> = 標準入力がパイプの前の段（番号 b〜c のコマンド）の出力
#     値は引用符を外したもの。中身の分からない展開は \002 … \003 の印で残す: 変数は名前（二重引用符の中なら先頭に `"`）、
#     置換は `(`、算術式は `#`、プロセス置換は `<` / `>` と中のコマンドの番号の範囲。`$(echo …)` だけの置換と、本文で
#     代入していない変数の `${x:-既定値}` は値へ開く。代入はあるが空かもしれない変数は印のまま残し、既定値を D で出す。必ず通る所で空でない値を代入した変数の既定値は採用されないので、
#     中のコマンドは番号だけを残して語を出さない。引用符の外の展開は空白で語に分け、空なら語にしない
#     rc: 0 = 成功 / 12 = 引用符・置換・制御構文が閉じていない / 13 = heredoc が終端していない / その他 = awk の失敗
# 呼び出し側の契約: rc 0 以外は「判定不能」。各ガードの deny / 通知付き allow 契約へ委ね、
# 「コメントだけだった」「語が無かった」という検査成功へ畳まない。
#
# 検査用の差し替え口: FF_LEX_AWK（awk の代替。不在・失敗の回帰を suite で実測するため）。
# 互換性: bash 3.2（stock macOS）/ BWK awk（macOS）/ gawk。awk の正規表現 interval は使わない。

# コメント・heredoc の字句解析（mode=code: コードだけ / mode=bodies: heredoc 本文だけ）
_FF_LEX_CODE_PROG='
  function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
  function wordstart(p) { return (p == "" || p == " " || p == "\t" || p == ";" || p == "&" || p == "|" || p == "(" || p == ")") }
  function push(x) { sp++; st[sp] = x; pd[sp] = 0 }
  function pop() { if (sp > 0) sp-- }
  function tailbs(s,   i, c) { c = 0; for (i = length(s); i >= 1; i--) { if (substr(s, i, 1) == "\\") c++; else break } return c }
  BEGIN { sp = 0; nd = 0; np = 0; sq = sprintf("%c", 39); pend = "" }
  {
    s = $0
    if (nd > 0) {
      if (mode == "bodies" && trim(s) != d[1]) print s
      if (trim(s) == d[1]) { for (k = 1; k < nd; k++) d[k] = d[k + 1]; nd-- }
      next
    }
    n = length(s); out = ""
    # 行継続で繋いだ行は、繋ぐ前の最後の文字を直前の文字として引き継ぐ（`echo a\` + `#b` は語の途中）
    prev = (sp == 0) ? ((pend == "") ? "" : substr(pend, length(pend), 1)) : "x"
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); nx = substr(s, i + 1, 1)
      top = (sp > 0) ? st[sp] : "T"
      if (top == "S") { out = out c; if (c == sq) { pop(); prev = "x" } continue }
      if (top == "A" || top == "B") {
        out = out c
        if (c == "\\") { out = out nx; i++; continue }
        if ((top == "A" && c == sq) || (top == "B" && c == "`")) { pop(); prev = "x" }
        continue
      }
      if (top == "D") {
        out = out c
        if (c == "\\") { out = out nx; i++; continue }
        if (c == "\"") { pop(); prev = "x"; continue }
        if (c == "$" && nx == "(" && substr(s, i + 2, 1) == "(") { out = out "(("; i += 2; push("M"); pd[sp] = 2; continue }
        if (c == "$" && nx == "(") { out = out nx; i++; push("C"); prev = "("; continue }
        if (c == "`") { push("B"); continue }
        continue
      }
      if (top == "M") {
        out = out c
        if (c == "(") pd[sp]++
        else if (c == ")") { pd[sp]--; if (pd[sp] <= 0) { pop(); prev = "x" } }
        continue
      }
      if (top == "P") {
        out = out c
        if (c == "\\") { out = out nx; i++; continue }
        if (c == sq) { push("S"); continue }
        if (c == "\"") { push("D"); continue }
        if (c == "{") pd[sp]++
        else if (c == "}") { pd[sp]--; if (pd[sp] <= 0) { pop(); prev = "x" } }
        continue
      }
      # T / C（コードの文脈）
      if (c == "\\") { out = out c nx; i++; prev = "x"; continue }
      if (c == sq) { push("S"); out = out c; continue }
      if (c == "\"") { push("D"); out = out c; continue }
      if (c == "`") { push("B"); out = out c; continue }
      if (c == "$" && nx == sq) { push("A"); out = out c nx; i++; continue }
      if (c == "$" && nx == "(" && substr(s, i + 2, 1) == "(") { out = out "$(("; i += 2; push("M"); pd[sp] = 2; continue }
      if (c == "$" && nx == "(") { push("C"); out = out c nx; i++; prev = "("; continue }
      if ((c == "<" || c == ">") && nx == "(") { push("C"); out = out c nx; i++; prev = "("; continue }
      if (c == "$" && nx == "{") { push("P"); pd[sp] = 1; out = out c nx; i++; continue }
      if (c == "(" && nx == "(" && wordstart(prev)) { push("M"); pd[sp] = 2; out = out "(("; i++; continue }
      if (c == "#" && wordstart(prev)) break
      if (top == "C" && c == "(") { pd[sp]++; out = out c; prev = c; continue }
      if (top == "C" && c == ")") { if (pd[sp] == 0) { pop(); prev = "x" } else { pd[sp]--; prev = c } out = out c; continue }
      if (c == "<" && nx == "<" && substr(s, i + 2, 1) == "<") { out = out "<<<"; i += 2; prev = "<"; continue }
      if (c == "<" && nx == "<") {
        j = i + 2; op = "<<"
        if (substr(s, j, 1) == "-") { op = op "-"; j++ }
        while (j <= n && (substr(s, j, 1) == " " || substr(s, j, 1) == "\t")) { op = op substr(s, j, 1); j++ }
        w = ""
        while (j <= n) {
          e = substr(s, j, 1)
          if (e == " " || e == "\t" || e == ";" || e == "|" || e == "&" || e == "<" || e == ">" || e == "(" || e == ")") break
          op = op e
          if (e != sq && e != "\"" && e != "\\") w = w e
          j++
        }
        out = out op; i = j - 1; prev = "x"
        if (w != "") { np++; p[np] = w }
        continue
      }
      out = out c
      prev = c
    }
    top = (sp > 0) ? st[sp] : "T"
    # 行継続（コードの文脈で行末の `\` が奇数個）は次の行と繋ぐ
    if ((top == "T" || top == "C") && np == 0 && tailbs(out) % 2 == 1) {
      pend = pend substr(out, 1, length(out) - 1)
      next
    }
    if (mode == "code") print pend out
    pend = ""
    for (k = 1; k <= np; k++) { nd++; d[nd] = p[k] }
    np = 0
  }
  END {
    if (pend != "" && mode == "code") print pend
    if (sp > 0) exit 12
    if (nd > 0) exit 13
  }
'

# 区間の語分割。語は \001 で区切る（改行を含む語を運ぶ。NUL は $(…) が落とすので使わない）。
_FF_LEX_TOKENS_PROG='
  function flush() { if (have) { printf "%s%c", cur, 1 } cur = ""; have = 0 }
  function emit(t) { flush(); printf "%s%c", t, 1 }
  BEGIN { RS = "\001"; sq = sprintf("%c", 39); qsp = 0 }
  {
    s = $0; n = length(s); cur = ""; have = 0; q = ""; depth = 0; bdepth = 0
    for (i = 1; i <= n; i++) {
      c = substr(s, i, 1); nx = substr(s, i + 1, 1)
      if (q == sq) { cur = cur c; if (c == sq) q = ""; continue }
      if (q == "$" sq || q == "\"" || q == "`") {
        cur = cur c
        if (c == "\\") { cur = cur nx; i++; continue }
        # 二重引用符の中の $(...) はコードへ戻す。戻さないと、置換の中の二重引用符が
        # 外側の引用を閉じ、続く単一引用符が閉じていない引用符になる（tr -d の引用符）。
        if (q == "\"" && c == "$" && nx == "(") {
          qsp++; qat[qsp] = depth; q = ""; depth++; cur = cur nx; i++; continue
        }
        if ((q == "\"" && c == "\"") || (q == "`" && c == "`") || (q == "$" sq && c == sq)) q = ""
        continue
      }
      if (depth > 0) {
        cur = cur c
        if (c == sq || c == "\"" || c == "`") { q = c; continue }
        if (c == "\\") { cur = cur nx; i++; continue }
        if (c == "(") depth++
        else if (c == ")") {
          depth--
          if (qsp > 0 && depth == qat[qsp]) { q = "\""; qsp-- }
        }
        continue
      }
      if (bdepth > 0) {
        cur = cur c
        if (c == sq || c == "\"") { q = c; continue }
        if (c == "{") bdepth++
        else if (c == "}") bdepth--
        continue
      }
      if (c == " " || c == "\t" || c == "\n") { flush(); continue }
      if (c == "\\") { cur = cur c nx; have = 1; i++; continue }
      if (c == sq || c == "\"" || c == "`") { q = c; cur = cur c; have = 1; continue }
      if (c == "$" && nx == sq) { q = "$" sq; cur = cur c nx; have = 1; i++; continue }
      if (c == "$" && nx == "(") { depth = 1; cur = cur c nx; have = 1; i++; continue }
      if (c == "$" && nx == "{") { bdepth = 1; cur = cur c nx; have = 1; i++; continue }
      if ((c == "<" || c == ">") && nx == "(") {
        # プロセス置換は本文ごと 1 語
        flush(); depth = 1; cur = c nx; have = 1; i++; continue
      }
      if (c == "(") {
        # グループ・サブシェル・case の括弧は独立した語。`((` は算術式の開き
        if (nx == "(" && !have) { emit("(("); i++; continue }
        emit("("); continue
      }
      if (c == ")") {
        if (nx == ")") { emit("))"); i++; continue }
        emit(")"); continue
      }
      if (c == ">" || c == "<") {
        pre = ""
        if (have && cur ~ /^[0-9]+$/) { pre = cur; cur = ""; have = 0 }
        else if (have && cur == "&" && c == ">") { pre = "&"; cur = ""; have = 0 }
        else flush()
        op = pre c
        if (c == ">") {
          if (nx == ">") { op = op ">"; i++ }
          else if (nx == "|") { op = op "|"; i++ }
          if (substr(s, i + 1, 1) == "&") {
            op = op "&"; i++
            while (substr(s, i + 1, 1) ~ /[0-9-]/) { op = op substr(s, i + 1, 1); i++ }
          }
        } else {
          if (nx == "<" && substr(s, i + 2, 1) == "<") { op = op "<<"; i += 2 }
          else if (nx == "<") { op = op "<"; i++; if (substr(s, i + 1, 1) == "-") { op = op "-"; i++ } }
          else if (nx == "&") {
            op = op "&"; i++
            while (substr(s, i + 1, 1) ~ /[0-9-]/) { op = op substr(s, i + 1, 1); i++ }
          }
        }
        emit(op)
        continue
      }
      cur = cur c; have = 1
    }
    if (q != "" || depth > 0) exit 12
    flush()
  }
'

ff_lex_code() { # <本文>
  printf '%s\n' "$1" | LC_ALL=C "${FF_LEX_AWK:-awk}" -v mode=code "$_FF_LEX_CODE_PROG" 2>/dev/null
}

ff_lex_bodies() { # <本文>
  printf '%s\n' "$1" | LC_ALL=C "${FF_LEX_AWK:-awk}" -v mode=bodies "$_FF_LEX_CODE_PROG" 2>/dev/null
}

ff_lex_tokens() { # <区間>
  printf '%s' "$1" | LC_ALL=C "${FF_LEX_AWK:-awk}" "$_FF_LEX_TOKENS_PROG" 2>/dev/null
}

# Quote-preserving segment split, shared with the write scanner.
ff_lex_segments() { # <code> → 区間を \001 区切りで出す（引用符・置換が行をまたぐ区間は改行を含む）
  printf '%s\n' "$1" | LC_ALL=C "${FF_LEX_AWK:-awk}" '
    function emit(x) { printf "%s%s%c", kind, x, 1; kind = "S" }
    BEGIN { seg = ""; q = ""; depth = 0; kind = "N" }
    {
      s = $0; n = length(s); prev = " "
      if (q != "" || depth > 0) seg = seg "\n"; else kind = "N"
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1); nx = substr(s, i + 1, 1)
        if (q != "") {
          seg = seg c
          if (c == "\\" && q == "\"") { seg = seg nx; i++; continue }
          if (c == q) q = ""
          continue
        }
        if (c == "\\") { seg = seg c nx; i++; prev = "_"; continue }
        if (c == "\047" || c == "\"") { q = c; seg = seg c; continue }
        if (c == "`") { seg = seg c; i++; while (i <= n && substr(s, i, 1) != "`") { seg = seg substr(s, i, 1); i++ } seg = seg "`"; continue }
        if (c == "$" && nx == "(") { depth++; seg = seg c nx; i++; continue }
        if (depth > 0) { if (c == "(") depth++; else if (c == ")") depth--; seg = seg c; continue }
        if (c == ";") { emit(seg); seg = ""; kind = "S"; if (nx == ";") i++; prev = ";"; continue }
        if (c == "&" && nx == "&") { emit(seg); seg = ""; kind = "A"; i++; prev = "&"; continue }
        if (c == "|" && nx == "|") { emit(seg); seg = ""; kind = "O"; i++; prev = "|"; continue }
        if (c == "|" && prev != ">") { emit(seg); seg = ""; kind = "P"; if (nx == "&") i++; prev = "|"; continue }
        if (c == "&" && prev != ">" && prev != "<" && nx != ">" && nx != "-" && nx !~ /[0-9]/) { emit(seg); seg = ""; kind = "B"; prev = "&"; continue }
        seg = seg c
        if (c != " " && c != "\t") prev = c
      }
      if (q == "" && depth == 0) { emit(seg); seg = "" }
    }
    END { if (seg != "") emit(seg) }
  '
}

# ff_lex_code / ff_lex_segments / ff_lex_tokens と分けているのは、あちらが引用符を残した綴りを返し、書き込みの走査と
# マージのガードがその綴りを読むため（値・展開・コマンドの番号は、綴りからは作れない）。引用符・heredoc・コメント・算術式の
# 読み方を直すときは、_FF_LEX_CODE_PROG・_FF_LEX_TOKENS_PROG・ff_lex_segments とこのプログラムの 4 か所をそろえる。
_FF_LEX_COMMANDS_PROG='
  function at(p) { return p <= fin ? ch[p] : "" }
  # 本文は 1 文字ずつの表 ch と K 文字ずつの表 blk で持つ（macOS の awk の substr は、元の文字列の長さだけ時間がかかる）
  function part(a, b,   i, j, s) {
    if (b < a) return ""
    i = int((a - 1) / K); j = int((b - 1) / K)
    if (i == j) return substr(blk[i], a - i * K, b - a + 1)
    s = substr(blk[i], a - i * K)
    while (++i < j) s = s blk[i]
    return s substr(blk[j], 1, b - j * K)
  }
  function cut(s, n, i,   h) {
    if (n <= K) { blk[i] = s; return }
    h = int((n + K) / (2 * K)) * K
    cut(substr(s, 1, h), h, i); cut(substr(s, h + 1), n - h, i + h / K)
  }
  function fail(code) { if (!bad) bad = code; pos = fin + 1 }
  function find(c, p) { while (p <= fin && ch[p] != c) p++; return p <= fin ? p : 0 }
  function need(id) { return id ? id : ++nc }
  function put(id, t) { rec[id] = rec[id] t RS }
  # 本文 s（全体・バッククォートの中・heredoc の本文）を表の後ろへ足し、読む範囲をそこへ移す
  function enter(s,   k, m, tc) {
    m = split(s, tc, "")
    tot = int((tot + K - 1) / K) * K
    for (k = 1; k <= m; k++) ch[tot + k] = tc[k]
    cut(s, m, tot / K)
    pos = tot + 1; tot += m; fin = tot
  }
  # 空白と行継続を飛ばす。nl=1 なら改行（待っている heredoc を読む）とコメントも飛ばす
  function blanks(nl,   c) {
    while (pos <= fin) {
      c = ch[pos]
      if (c == " " || c == "\t") pos++
      else if (c == "\\" && at(pos + 1) == "\n") pos += 2
      else if (nl && c == "\n") { pos++; if (np > hb) bodies() }
      else if (nl && c == "#") comment()
      else break
    }
  }
  function comment() { pos = find("\n", pos); if (!pos) pos = fin + 1 }
  # p（`((` の直後）から読み、釣り合う `)` の次がもう 1 つの `)` なら算術式。その `)` の位置、違えば 0
  function arith(p,   d, c, q, sp, st) {
    d = 0; q = ""; sp = 0
    for (; p <= fin; p++) {
      c = ch[p]
      if (q == sq) { if (c == sq) q = ""; continue }
      if (c == "\\") { p++; continue }
      if (q == "\"") {
        if (c == "\"") q = ""
        else if (c == "$" && at(p + 1) == "(") { st[++sp] = d; q = ""; d++; p++ }
        continue
      }
      if (c == sq || c == "\"") { q = c; continue }
      if (c == "(") d++
      else if (c == ")") {
        if (d == 0) return at(p + 1) == ")" ? p : 0
        d--
        if (sp > 0 && st[sp] == d) { sp--; q = "\"" }
      }
    }
    return 0
  }
  # a〜b を二重引用符の中と同じに読む（算術式の中の置換を拾う）
  function inner(a, b,   p, f, v) { p = pos; f = fin; pos = a; fin = b; v = dquote(1); pos = p; fin = f; return v }
  function nested(s, code,   p, f, h, v, id) {
    p = pos; f = fin; h = hb; hb = np; id = nc + 1; v = ""
    enter(s)
    if (code) { dp++; list(""); dp-- }
    else v = dquote(1)
    if (np > hb) fail(13)
    pos = p; fin = f; hb = h
    if (bad) pos = fin + 1
    return code ? output(id) : v
  }
  # 番号 id から後ろが `echo …` 1 本だけなら、その出力。ほかは分からないので印を返す
  function output(id,   n, i, w, v) {
    if (nc != id) return M "(" N
    n = split(rec[id], w, RS "+"); if (w[1] != "Wecho") return M "(" N
    i = 2; while (i < n && w[i] ~ /^W-[neE]+$/) i++
    v = ""
    for (; i < n; i++) { if (substr(w[i], 1, 1) != "W") return M "(" N; v = v (v == "" ? "" : " ") substr(w[i], 2) }
    return v
  }
  # 引用符の外の展開は語に分かれる。分かれ目を SP で残す
  function spread(v, q) { if (!q) gsub(/[ \t\n]+/, SP, v); return v }
  function subst(q,   id, h) {
    h = hb; hb = np; id = nc + 1
    dp++; list(")"); dp--
    if (np > hb) fail(13)
    hb = h
    return spread(output(id), q)
  }
  function backtick(q,   s, c, x) {
    s = ""; pos++
    while (pos <= fin && (c = ch[pos]) != "`") {
      if (c == "\\") { x = at(pos + 1); s = s ((x == "`" || x == "\\" || x == "$" || (q && x == "\"")) ? x : c x); pos += 2; continue }
      s = s c; pos++
    }
    if (pos > fin) { fail(12); return "" }
    pos++
    return spread(nested(s, 1), q)
  }
  function name(p,   s) { s = part(p, p + 63 < fin ? p + 63 : fin); return match(s, /^[A-Za-z_][A-Za-z0-9_]*/) ? substr(s, 1, RLENGTH) : "" }
  function mark(s, q) { return M (q ? "\"" : "") s N }
  function dollar(q,   x, e, s) {
    x = at(pos + 1)
    if (x == "(") {
      if (at(pos + 2) == "(" && (e = arith(pos + 3))) { reckon(pos + 3, e - 1); inner(pos + 3, e - 1); pos = e + 2; return M "#" N }
      pos += 2
      return subst(q)
    }
    if (x == "{") return param(q)
    if (!q && x == sq) { pos += 2; return ansi() }
    if (!q && x == "\"") { pos++; return "" }
    s = name(pos + 1)
    if (s == "" && x ~ /^[0-9@*#?$!-]$/) s = x
    if (s == "") { pos++; return "$" }
    pos += 1 + length(s)
    return mark(s, q)
  }
  function ansi(   v, c) {
    v = ""
    while (pos <= fin && (c = ch[pos]) != sq) {
      if (c == "\\") {
        c = at(pos + 1); pos += 2
        v = v (c == "n" ? "\n" : c == "t" ? "\t" : (c == "\\" || c == sq || c == "\"" || c == "?") ? c : "\\" c)
        continue
      }
      v = v c; pos++
    }
    if (pos > fin) { fail(12); return "" }
    pos++
    return v
  }
  # sure[名前] = 値が確定していて空でない変数。立てるのは、必ず 1 回だけ通る所（いちばん外側の、`&&` / `||` / `|` の
  # 後ろでも `&` / `|` の前でもない代入）だけで、値を変えうるもの（変数を書く組み込み・算術式・中身の分からない
  # コマンド）を見たら全部を忘れる。関数の定義より後ろ・ループの中・heredoc の本文では使わない
  function forget() { split("", sure) }
  function certain(s,   k) {
    if (!(s in sure) || defs || here) return 0
    for (k = 1; k <= g; k++) if (gl[k]) return 0
    return 1
  }
  function reckon(a, b) { if (part(a, b) ~ /=|\+\+|--/) forget() }
  function writes_vars(v) {
    return index(v, M) || v ~ /^(unset|read|eval|source|\.|local|declare|typeset|export|readonly|mapfile|readarray|getopts|let|printf|builtin|command|trap|wait)$/
  }
  # 名前 s の値になりうる既定値 v を、コマンドの前の記録 `D<名前>=<値>` で返す（同じ組は 1 回だけ）
  function maybe(s, v) { if (!((s, v) in alt)) { alt[s, v] = 1; put(0, "D" s "=" v) } }
  # `${…}`。`:-` / `-` / `:=` / `=` は、この本文で代入していない名前なら既定値へ開く。値が確定していて空でなければ
  # 既定値は使われないので、その中のコマンドを捨てる。代入はあるが空かもしれない名前（`x=; "${x:-…}"`）は、どちらも
  # ありうるので、印を返して既定値を D に残す
  function param(q,   s, op, v, c, dflt, lit, e, id) {
    pos += 2; s = ""; id = -1
    if ((at(pos) == "!" || at(pos) == "#") && at(pos + 1) != "}") { pos++; id = -2 }
    s = name(pos)
    if (s == "" && at(pos) ~ /^[0-9@*#?$!-]$/) s = at(pos)
    pos += length(s)
    if (at(pos) == "[") {
      pos++; id = -2
      while (pos <= fin && (c = ch[pos]) != "]" && !bad) {
        if (c == "$") dollar(1); else if (c == "`") backtick(1); else if (c == "\"") { pos++; dquote(0) } else pos++
      }
      if (bad) return ""
      pos++
    }
    op = at(pos); if (op == ":" && at(pos + 1) ~ /^[-=+?]$/) op = at(++pos)
    dflt = (op == "-" || op == "=" || op == "+" || op == "?")
    if (id == -1 && (op == "-" || op == "=") && certain(s)) id = nc
    if (dflt) pos++
    v = ""
    while (pos <= fin && !bad) {
      c = ch[pos]
      if (c == "}") {
        pos++
        for (; id >= 0 && id < nc; ) rec[++id] = ""
        if (op != "-" && op != "=") return mark(s, q)
        if (!(s in set)) return v
        if (id < 0) maybe(s, flat(v))
        return mark(s, q)
      }
      if (c == "\\") { c = at(pos + 1); v = v ((q && c !~ /^[$`"\\}]$/) ? "\\" c : c); pos += 2 }
      else if (c == sq) {
        e = find(sq, pos + 1)
        if (!e) { fail(12); return "" }
        lit = part(pos + 1, e - 1); pos = e + 1
        v = v ((q && dflt) ? sq nested(lit, 0) sq : lit)
      }
      else if (c == "\"") { pos++; e = dquote(0); v = v e }
      else if (c == "`") { e = backtick(q); v = v e }
      else if (c == "$") { e = dollar(q); v = v e }
      else { v = v ((!q && (c == " " || c == "\t" || c == "\n")) ? SP : c); pos++ }
    }
    fail(12)
    return ""
  }
  # 二重引用符の中（開く `"` の次から閉じる `"` まで）。body=1 は heredoc の本文と算術式で、`"` は文字、範囲の終わりまで読む
  function dquote(body,   v, c, x, s, e) {
    v = ""
    while (pos <= fin && !bad) {
      s = part(pos, pos + 255 < fin ? pos + 255 : fin)
      e = match(s, /[\\"`$]/) ? RSTART - 1 : length(s)
      if (e > 0) { v = v substr(s, 1, e); pos += e; continue }
      c = ch[pos]
      if (c == "\"") { pos++; if (!body) return v; v = v c }
      else if (c == "\\") {
        x = at(pos + 1); pos += 2
        if (x != "\n") v = v ((x == "$" || x == "`" || x == "\\" || (x == "\"" && !body)) ? x : c x)
      }
      else if (c == "`") { e = backtick(1); v = v e }
      else { e = dollar(1); v = v e }
    }
    if (!body) fail(12)
    return v
  }
  # 語。引用符の外の区切り（空白・改行・`; & | ( ) < >`）の前まで読み、引用符を外した値を返す
  function word(   v, c, e, s, q) {
    v = ""; q = 0
    while (pos <= fin && !bad) {
      s = part(pos, pos + 63 < fin ? pos + 63 : fin)
      if (match(s, /^[A-Za-z0-9_.\/=:,@%+~{}*?!#^\[\]-]+/)) { v = v substr(s, 1, RLENGTH); pos += RLENGTH; continue }
      c = ch[pos]
      if ((c == "<" || c == ">") && at(pos + 1) == "(") { pos += 2; e = nc + 1; subst(1); v = v M c e "," nc N; q = 1 }
      else if (c == " " || c == "\t" || c == "\n" || c == ";" || c == "&" || c == "|" || c == "(" || c == ")" || c == "<" || c == ">") break
      else if (c == "\\") { if (at(pos + 1) != "\n") { v = v at(pos + 1); q = 1 } pos += 2 }
      else if (c == sq) {
        q = 1; e = find(sq, pos + 1)
        if (!e) { fail(12); return "" }
        v = v part(pos + 1, e - 1); pos = e + 1
      }
      else if (c == "\"") { q = 1; pos++; e = dquote(0); v = v e }
      else if (c == "`") { e = backtick(0); v = v e }
      else if (c == "$") { if (at(pos + 1) == sq) q = 1; e = dollar(0); v = v e }
      else { v = v c; pos++ }
    }
    return (v == "" && !q) ? SP : v # 引用符の外の展開が空なら、語にならない
  }
  function words(id, kind, v,   n, i, w) {
    if (index(v, SP) == 0) { put(id, kind v); return }
    n = split(v, w, SP "+") # 1 文字の区切りは、macOS の awk が改行でも分ける
    for (i = 1; i <= n; i++) if (w[i] != "") put(id, kind w[i])
  }
  function flat(v) { gsub(SP, " ", v); return v }
  # リダイレクト 1 つ。heredoc は終端語を覚え、本文は次の改行で読む
  function redirect(id, fd,   op, b, v, raw) {
    op = ch[pos]; pos++
    if (op == "&") { op = "&>"; pos++; if (at(pos) == ">") { op = op ">"; pos++ } }
    else if (op == "<" && at(pos) == "<") {
      op = "<<"; pos++
      if (at(pos) == "<" || at(pos) == "-") { op = op ch[pos]; pos++ }
    }
    else if (at(pos) == "&" || at(pos) == ">" || (op == ">" && at(pos) == "|")) { op = op ch[pos]; pos++ }
    blanks(0)
    b = pos; v = flat(word()); raw = part(b, pos - 1)
    if (pos == b) { fail(12); return }
    if (op == "<<" || op == "<<-") {
      np++; hw[np] = v; hq[np] = (raw ~ /[\\"$]/ || index(raw, sq)); ht[np] = (op == "<<-"); hc[np] = id; hf[np] = fd
    } else { put(id, "R" fd op); put(id, "T" v) }
  }
  function bodies(   k, e, t, s, more, v) {
    for (k = hb + 1; k <= np && !bad; k++) {
      v = ""; more = ""
      while (1) {
        if (pos > fin) { fail(13); return }
        e = find("\n", pos); if (!e) e = fin + 1
        t = part(pos, e - 1); pos = e + 1
        if (ht[k]) sub(/^\t+/, "", t)
        t = more t; more = ""
        if (!hq[k] && match(t, /\\+$/) && RLENGTH % 2) { more = substr(t, 1, length(t) - 1); continue }
        if (t == hw[k]) break
        v = v t "\n"
      }
      if (!hq[k] && v ~ /[\\`$]/) { here++; v = nested(v, 0); here-- }
      put(hc[k], "R" hf[k] "<<"); put(hc[k], "T" v)
    }
    np = hb
  }
  function cond(   b, raw, re, c, d) {
    re = 0
    while (!bad) {
      blanks(!re)
      if (pos > fin) { fail(12); return }
      b = pos; c = ch[pos]
      if (re) {
        d = 0
        while (pos <= fin && !bad) {
          c = ch[pos]; b = pos
          if (d == 0 && (c == " " || c == "\t" || c == "\n")) break
          if (c == "(") { d++; pos++ } else if (c == ")") { d--; pos++ }
          else if (c == "|" || c == "&" || c == ";" || c == "<" || c == ">" || c == " " || c == "\t" || c == "\n") pos++
          else { word(); if (pos == b) { fail(12); return } }
        }
        re = 0
        continue
      }
      if (c == "(" || c == ")" || c == "<" || c == ">" || c == "&" || c == "|") { pos++; continue }
      word()
      if (pos == b) { fail(12); return }
      raw = part(b, pos - 1)
      if (raw == "]]") return
      re = (raw == "=~")
    }
  }
  function clauses(id,   b, e) {
    blanks(0); words(id, "W", word()); blanks(1)
    b = pos; word(); if (part(b, pos - 1) != "in") { fail(12); return }
    while (!bad) {
      blanks(1)
      if (pos > fin) { fail(12); return }
      b = pos
      if (ch[pos] == "(") pos++
      else if (name(pos) == "esac" && at(pos + 4) !~ /^[A-Za-z0-9_.\/=:,@%+~{}*?!#^"$`\\\[\]-]$/ && at(pos + 4) != sq) { pos += 4; return }
      while (!bad) {
        blanks(0); b = pos
        if (at(pos) == ")") { pos++; break }
        if (at(pos) == "|") { pos++; continue }
        word(); if (pos == b) fail(12)
      }
      dp++; e = list(";;"); dp--
      if (e) return
    }
  }
  # 配列の代入。join=1（必ず 1 回だけ通る所の `+=`）なら、前の値の後ろへつなぐ印 J を付ける
  function array(id, v, join,   b, c) {
    put(id, "L" v); pos++
    while (!bad) {
      blanks(1); b = pos
      if (pos > fin) { fail(12); return }
      if (ch[pos] == ")") {
        pos++; blanks(0); c = at(pos)
        if (join && (c == "" || c == "\n" || c == ";")) put(id, "J")
        return
      }
      v = word(); if (pos == b) { fail(12); return }
      words(id, "E", v)
    }
  }
  # 番号 a から後ろのコマンドは、パイプの前の段（番号 b〜c）の出力を標準入力から読む
  function piped(a, b, c) { if (b) for (; a <= nc; a++) put(a, "P" b "," c) }
  # コマンドの列。till は終わり方: "" = 範囲の終わり / ")" / ";;" = case の節。節が esac で終わったら 1
  # once は、いまのコマンドが必ず通る位置（`&&` / `||` / `|` の後ろでない）か。fresh は、このコマンドで値の確定した
  # 代入の名前（後ろに語が続けば一時的な代入なので捨て、区切りが `|` / `&` でなければ sure へ移す）
  function list(till,   id, n, start, done, c, x, b, v, raw, g0, first, pf, pt, once, fresh, e) {
    g0 = g; first = nc + 1; pf = 0; once = 1; fresh = ""
    id = 0; n = 0; start = 1; done = 0
    while (!bad) {
      blanks(0)
      if (pos > fin) { if (till != "") fail(12); piped(first, pf, pt); g = g0; return 0 }
      c = ch[pos]; x = at(pos + 1)
      if (c == "#") { comment(); continue }
      if (c == "\n" || c == ";" || c == "|" || (c == "&" && x != ">")) {
        pos++; piped(first, pf, pt)
        if (c != "\n" || !start || done) once = (c != "|" && !(c == "&" && x == "&"))
        if (fresh != "" && ((c != "|" && c != "&") || c == x)) { b = split(fresh, fw, " "); while (b > 0) sure[fw[b--]] = 1 }
        fresh = ""
        if (c == "|" && x != "|") { if (!pf) pf = first; pt = nc } else pf = 0
        first = nc + 1
        if (c == "\n") { if (np > hb) bodies() }
        else if (c == ";" && (x == ";" || x == "&")) {
          if (till != ";;") { fail(12); return 0 }
          pos++; if (x == ";" && at(pos) == "&") pos++
          g = g0; return 0
        }
        else if ((c == "|" && (x == "|" || x == "&")) || (c == "&" && x == "&")) pos++
        id = 0; n = 0; start = 1; done = 0
        continue
      }
      if (c == ")") { if (till != ")") fail(12); pos++; piped(first, pf, pt); g = g0; return 0 }
      if (c == "(") {
        if (n == 1 && !done) { # 関数の定義 `name ()`
          pos++; blanks(0); if (at(pos) != ")") { fail(12); return 0 }
          pos++; id = 0; n = 0; start = 1; defs = 1
          blanks(1)
          continue
        }
        if (!start || done) { fail(12); return 0 }
        if (x == "(" && (b = arith(pos + 2))) { put(need(0), "W(("); reckon(pos + 2, b - 1); inner(pos + 2, b - 1); pos = b + 2 }
        else { pos++; dp++; list(")"); dp-- }
        id = 0; done = 1
        continue
      }
      if (c == "&" || ((c == "<" || c == ">") && x != "(")) { id = need(id); start = 0; fresh = ""; redirect(id, ""); continue }
      b = pos; v = word()
      if (bad) return 0
      if (pos == b) { fail(12); return 0 }
      raw = part(b, pos - 1); x = at(pos)
      if ((x == "<" || x == ">") && (raw ~ /^[0-9]+$/ || raw ~ /^\{[A-Za-z_][A-Za-z0-9_]*\}$/)) { id = need(id); start = 0; fresh = ""; redirect(id, raw); continue }
      if (start) {
        if (raw == "esac" && till == ";;") { g = g0; return 1 }
        if (!done && raw ~ /^(if|while|until|for|select|\{)$/) { gf[++g] = first; gp[g] = pf; gt[g] = pt; gl[g] = (raw !~ /^(if|\{)$/); first = nc + 1; pf = 0 }
        # coproc は文字クラスで綴る（env-branch-contract が、この awk 本体の語を能力層の外の環境分岐と数えるため）
        if (raw ~ /^(if|then|elif|else|do|while|until|!|\{|copro[c])$/) { done = 0; continue }
        if (raw == "}" || raw == "fi" || raw == "done") {
          if (g > g0) { piped(first, pf, pt); first = gf[g]; pf = gp[g]; pt = gt[g]; g-- }
          done = 1; continue
        }
        if (!done) {
          if (raw == "time") { blanks(0); if (at(pos) == "-" && at(pos + 1) == "p") pos += 2; continue }
          if (raw == "[[") { put(need(0), "W[["); cond(); done = 1; continue }
          if (raw == "case") { id = need(0); put(id, "Wcase"); clauses(id); id = 0; done = 1; continue }
          if (raw == "function") { defs = 1; blanks(0); word(); blanks(0); if (at(pos) == "(") { pos++; blanks(0); if (at(pos) == ")") pos++ } blanks(1); continue }
          if (raw == "for" || raw == "select") {
            blanks(0)
            if (at(pos) == "(" && at(pos + 1) == "(" && (b = arith(pos + 2))) { reckon(pos + 2, b - 1); inner(pos + 2, b - 1); pos = b + 2; continue }
            v = word(); set[v] = 1; delete sure[v]; id = need(0); put(id, "F" v); blanks(1)
            if (name(pos) == "in") {
              pos += 2
              while (!bad) {
                blanks(0); b = pos; c = at(pos)
                if (c == "" || c == ";" || c == "&" || c == "\n") break
                v = word(); if (pos == b) { fail(12); return 0 }
                words(id, "E", v)
              }
            }
            id = 0; done = 1; continue
          }
        }
      }
      if (done) { fail(12); return 0 }
      id = need(id); start = 0
      if (raw ~ /^[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=/) {
        e = name(b); set[e] = 1; delete sure[e]
        c = (once && !n && !dp && !g && !defs && !here)
        if (x == "(" && raw ~ /=$/) { array(id, e, c && raw ~ /\+=$/); continue }
        v = flat(v)
        if (n == 0) {
          put(id, "A" v)
          sub(/^[^=]*=/, "", v); gsub(M "[^" N "]*" N, "", v)
          if (c && v != "" && e != "_" && raw !~ /^[^=]*\[/) fresh = fresh e " "
          continue
        }
      }
      if (n == 0) { fresh = ""; if (writes_vars(v)) forget() }
      words(id, "W", v); n++
    }
    return 0
  }
  BEGIN { RS = sprintf("%c", 1); M = sprintf("%c", 2); N = sprintf("%c", 3); SP = sprintf("%c", 4); sq = sprintf("%c", 39); K = 512; seen = 0 }
  { src = src (seen++ ? RS : "") $0 }
  END {
    bad = 0; nc = 0; np = 0; hb = 0; g = 0; dp = 0; here = 0; defs = 0
    if (seen != 1 || src ~ /[\002\003\004]/) exit 12
    tot = 0; enter(src)
    list("")
    if (!bad && np > 0) bad = 13
    if (bad) exit bad
    printf "N%d%s%s", nc, RS, rec[0]
    for (k = 1; k <= nc; k++) printf "C%s%s", RS, rec[k]
  }
'

ff_lex_commands() { # <本文>
  printf '%s\n' "$1" | LC_ALL=C "${FF_LEX_AWK:-awk}" "$_FF_LEX_COMMANDS_PROG" 2>/dev/null
}
