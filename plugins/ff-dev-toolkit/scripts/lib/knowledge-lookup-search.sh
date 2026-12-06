# shellcheck shell=bash
# pipefail-inherited: knowledge-lookup.sh が set -euo pipefail の下で source する
# knowledge-lookup-search.sh — キーワード検索のパス（全体・系統別・語ごと）の照合と出力。
#
# knowledge-lookup.sh から source する。読む変数は ROOT / TMP / FORMAT / MATCH_ALL / USE_TYPED_ARGS /
# *_STATE / *_ENTRIES / ACE_INDEX / OBS_FILE / PENDING_PRESENT / PENDING_FILE / KEYWORDS / IMPL_KEYWORDS /
# CLASS_KEYWORDS / EACH_KEYWORD、書く変数は KW_FILE / LAST_PASS_*。関数は entries_meta / filter_entries /
# emit_obs / record_word / unreflected_* を使う。単体では実行しない。入口は最終行の完了印を source の前に
# 照合する（ACE-2233-2）。
#
# 語の数だけ store を照合し直し、ヒットごとに bash のループで行を組み、状態のグループごとに awk を 2 回
# 起動していた形は、1 語あたり外部プロセス約 27 回と、ヒット数に比例するループを払っていた（Issue `#3152`）。
# ここでは全パスの語を先に決め（search_add_pass）、store ごとに全パスの照合を 1 回の走査で行い、行の
# 組み立てはヒットの和集合について 1 回だけ行う（search_prepare）。ACE と台帳についてパスごとに払うのは、
# そのパスの行を選ぶ（awk 1 回）・出力する（節ごとに awk 1 回）分で、ほかに保留候補・未反映（2 パス目以降）の
# 照合をパスごとに払う（どちらも小さい）。照合の規則（ASCII の大小だけを畳む部分一致。既定は OR、--all は
# AND）と出力の形は filter_entries / 旧 print_group と同じ。

SEARCH_PASSES=0
LAST_PASS_ACE_N=0
LAST_PASS_OBS_N=0
UNREFLECTED_COLLECTED=0
UNREFLECTED_PREFIX=""
: >"${TMP}/pass-defs"
: >"${TMP}/ace-ids-union"; : >"${TMP}/obs-ids-union"
: >"${TMP}/pending-ids-union"; : >"${TMP}/unreflected-ids-union"
for _f in ace.hits ace.rows arch.hits arch.rows obs.hits obs.rows; do : >"${TMP}/${_f}"; done

# 状態ラベル（コマンド置換を使わない。値は旧 obs_status_label / ace_status_label と同じ）
status_label() { # <ace|obs> <status> → STATUS_LABEL
  case "$1:$2" in
    obs:active) STATUS_LABEL="未対策（active。蓄積中の落とし穴 — 回避策はエントリ本文の → 以降）" ;;
    obs:promoted) STATUS_LABEL="対策 Issue あり（promoted。Issue 列の state を見る: open = 対応中 / closed = 完了照合前または対策後の再発（最新メモで区別））" ;;
    obs:mitigated) STATUS_LABEL="対策済み（mitigated。元 Issue と所在は Issue 列。最新メモの未解消再発も確認する）" ;;
    obs:archived) STATUS_LABEL="休眠（archived。再発なしで archive 済み、または統合元 — Issue 列が統合先を指す）" ;;
    ace:active) STATUS_LABEL="有効（active）" ;;
    ace:deprecated) STATUS_LABEL="非推奨（deprecated。適用しない）" ;;
    ace:archived) STATUS_LABEL="アーカイブ（playbook/archive/。stale。参考のみ）" ;;
    *) STATUS_LABEL="状態不明（$2）" ;;
  esac
}

# rows の (store, status) ごとのグループを、渡した順に 1 回の awk で出す。text は `-- <label>: N 件 --` と
# エントリの 2 行、tsv は 6 列（store / id / status / meta / title / location）。0 件のグループは出さない。
print_groups() { # <store> <status> <label> [<store> <status> <label>]...
  local spec="" rs=$'\036' us=$'\037'
  while [ "$#" -ge 3 ]; do spec="${spec}${spec:+${rs}}$1${us}$2${us}$3"; shift 3; done
  awk -F '\t' -v spec="$spec" -v fmt="$FORMAT" '
    BEGIN { ng = split(spec, g, "\036"); for (i = 1; i <= ng; i++) { split(g[i], kv, "\037"); key[kv[1] SUBSEP kv[2]] = i; lb[i] = kv[3] } }
    (($6 SUBSEP $1) in key) { i = key[$6 SUBSEP $1]; n[i]++; line[i, n[i]] = $0 }
    END {
      for (i = 1; i <= ng; i++) {
        if (n[i] == 0) continue
        if (fmt != "tsv") printf "-- %s: %d 件 --\n", lb[i], n[i]
        for (j = 1; j <= n[i]; j++) {
          split(line[i, j], c, "\t")
          if (fmt == "tsv") printf "%s\t%s\t%s\t%s\t%s\t%s\n", c[6], c[2], c[1], c[3], c[4], c[5]
          else printf "%s  %s\n      %s  (%s)\n", c[2], c[4], c[3], c[5]
        }
      }
    }' "${TMP}/rows"
}

join_lines() { # <file> → JOINED（行を , でつなぐ。空行も 1 つの欄として残す paste -sd, と同じ形。外部プロセスを起動しない）
  local line first=1
  JOINED=""
  while IFS= read -r line || [ -n "$line" ]; do
    if [ "$first" -eq 1 ]; then JOINED="$line"; first=0; else JOINED="${JOINED},${line}"; fi
  done <"$1"
}
count_lines() { # <file> → COUNTED
  local line
  COUNTED=0
  while IFS= read -r line || [ -n "$line" ]; do COUNTED=$((COUNTED + 1)); done <"$1"
}

search_add_pass() { # <keywords file> → パスを 1 つ足す（pass-defs へ `<パス番号><TAB><語>`）
  local kw
  SEARCH_PASSES=$((SEARCH_PASSES + 1))
  while IFS= read -r kw || [ -n "$kw" ]; do printf '%s\t%s\n' "$SEARCH_PASSES" "$kw" >>"${TMP}/pass-defs"; done <"$1"
}

# 全パスの照合を 1 回の走査で行う。出力は `<パス番号><TAB><エントリの行番号>`（ヒットだけ）。
search_match() { # <entries file> <hits out>
  awk -F '\037' -v defs="${TMP}/pass-defs" -v all="${MATCH_ALL}" '
    BEGIN {
      while ((getline line < defs) > 0) {
        t = index(line, "\t"); p = substr(line, 1, t - 1) + 0; kw = substr(line, t + 1)
        if (kw == "") continue
        n[p]++; k[p, n[p]] = tolower(kw); if (p > np) np = p
      }
      close(defs)
    }
    {
      hay = tolower($4)
      for (p = 1; p <= np; p++) {
        hit = 0; miss = 0
        for (i = 1; i <= n[p]; i++) { if (index(hay, k[p, i]) > 0) hit++; else miss++ }
        if ((all == 1 && miss == 0 && n[p] > 0) || (all == 0 && hit > 0)) print p "\t" NR
      }
    }' "$1" >"$2"
}

# ヒットの和集合の ACE エントリについて、旧 emit_ace と同じ行を `<行番号><TAB><行>` で組む（awk 1 回）。
search_ace_rows() { # <entries file> <hits> <forced status or ""> <rows out>
  # root は ENVIRON で渡す（-v は値のバックスラッシュを解釈するので、パスの綴りが変わりうる）
  KL_SEARCH_ROOT="${ROOT}/" awk -F '\037' -v hits="$2" -v forced="$3" '
    function meta(key,   j, nf, f, i, name, v) {
      for (j = 1; j <= nl; j++) {
        nf = split(lines[j], f, "|")
        for (i = 2; i < nf; i++) {
          name = f[i]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
          if (name == key) { v = f[i + 1]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", v); return v }
        }
      }
      return ""
    }
    BEGIN { root = ENVIRON["KL_SEARCH_ROOT"]; while ((getline line < hits) > 0) { t = index(line, "\t"); want[substr(line, t + 1) + 0] = 1 } close(hits) }
    (NR in want) {
      nl = split($4, lines, "\036")
      st = meta("Status"); cat = meta("Category"); helpful = meta("Helpful")
      if (forced != "") st = forced; else if (st == "") st = "unknown"
      rel = $3; if (index(rel, root) == 1) rel = substr(rel, length(root) + 1)
      printf "%d\t%s\t%s\tCategory=%s Helpful=%s\t%s\t%s#%s\tace\n", NR, st, $1, (cat == "" ? "?" : cat), (helpful == "" ? "?" : helpful), $2, rel, tolower($1)
    }' "$1" >"$4"
}

# ヒットの和集合の台帳エントリを抜き出し、emit_obs で `<行番号><TAB><行>` を組む（Issue 列の state の
# 照会は repo ごとに 1 回で、パスの数だけ増えない）。
search_obs_rows() { # <entries file> <hits> <rows out>
  awk -v hits="$2" -v part="${TMP}/obs-union" -v keys="${TMP}/obs-union.keys" '
    BEGIN { while ((getline line < hits) > 0) { t = index(line, "\t"); want[substr(line, t + 1) + 0] = 1 } close(hits); printf "" > part; printf "" > keys }
    (NR in want) { print > part; print NR > keys }' "$1"
  : >"$3"
  emit_obs "${TMP}/obs-union" "$3" "${TMP}/obs-union.keys"
}

# 全パスの照合とヒットの和集合の行の組み立てを、store ごとに 1 回だけ行う。条件は旧 run_search_pass と同じ
# （live が空でも archive は引く。台帳は ok のときだけ）。
search_prepare() {
  if [ "${ACE_STATE}" = "ok" ] || [ "${ACE_STATE}" = "empty" ]; then
    if [ -s "${ACE_ENTRIES}" ]; then
      search_match "${ACE_ENTRIES}" "${TMP}/ace.hits"
      [ ! -s "${TMP}/ace.hits" ] || search_ace_rows "${ACE_ENTRIES}" "${TMP}/ace.hits" "" "${TMP}/ace.rows"
    fi
    if [ -s "${ACE_ARCHIVE_ENTRIES}" ]; then
      search_match "${ACE_ARCHIVE_ENTRIES}" "${TMP}/arch.hits"
      [ ! -s "${TMP}/arch.hits" ] || search_ace_rows "${ACE_ARCHIVE_ENTRIES}" "${TMP}/arch.hits" archived "${TMP}/arch.rows"
    fi
  fi
  if [ "${OBS_STATE}" = "ok" ] && [ -s "${OBS_ENTRIES}" ]; then
    search_match "${OBS_ENTRIES}" "${TMP}/obs.hits"
    [ ! -s "${TMP}/obs.hits" ] || search_obs_rows "${OBS_ENTRIES}" "${TMP}/obs.hits" "${TMP}/obs.rows"
  fi
}

# パス 1 つ分の行を、ACE（live → archive）→ 台帳の順に rows へ足し、ID を ace-ids / obs-ids と和集合へ書く。
search_select_pass() { # <パス番号> → LAST_PASS_ACE_N / LAST_PASS_OBS_N
  awk -F '\t' -v p="$1" -v ha="${TMP}/ace.hits" -v hr="${TMP}/arch.hits" -v ho="${TMP}/obs.hits" \
      -v ra="${TMP}/ace.rows" -v rr="${TMP}/arch.rows" -v ro="${TMP}/obs.rows" -v rows="${TMP}/rows" \
      -v aid="${TMP}/ace-ids" -v oid="${TMP}/obs-ids" -v aidu="${TMP}/ace-ids-union" -v oidu="${TMP}/obs-ids-union" '
    FILENAME == ha || FILENAME == hr || FILENAME == ho { if ($1 == p) want[FILENAME, $2] = 1; next }
    { h = (FILENAME == ra) ? ha : ((FILENAME == rr) ? hr : ho) }
    ((h SUBSEP $1) in want) {
      print substr($0, index($0, "\t") + 1) >> rows
      if (FILENAME == ro) { print $3 >> oid; print $3 >> oidu; no++ } else { print $3 >> aid; print $3 >> aidu; na++ }
    }
    END { printf "%d %d\n", na, no }' \
    "${TMP}/ace.hits" "${TMP}/arch.hits" "${TMP}/obs.hits" "${TMP}/ace.rows" "${TMP}/arch.rows" "${TMP}/obs.rows" >"${TMP}/pass-counts"
  read -r LAST_PASS_ACE_N LAST_PASS_OBS_N <"${TMP}/pass-counts"
}

# active な Playbook タイトルから作業クラス語候補を最大 8 件抽出して stdout（text 時）へ出す。
# LC_ALL=C 下で扱うため長さ閾値（全体 8..42B / 左右各 4B 以上 / 補完 4..36B）はバイト基準。
# 第 1 層で `<左>の<右>` 句を頻度順→初出順で採り、8 件に満たない分を第 2 層（非ストップワード短句）で補う。
emit_class_candidates() {
  local existing_kws="" _kw="" class_candidates=""
  [ "$USE_TYPED_ARGS" -eq 1 ] && [ "${FORMAT}" = "text" ] && [ "${ACE_STATE}" = "ok" ] && [ -s "${ACE_ENTRIES}" ] || return 0
  for _kw in ${KEYWORDS[@]+"${KEYWORDS[@]}"}; do
    existing_kws="${existing_kws:+${existing_kws}$'\037'}${_kw}"
  done
  if ! class_candidates="$(KL_CAND_EXISTING_KWS="$existing_kws" LC_ALL=C awk -F '\037' '
    BEGIN {
      len_no = length("の")
      if (ENVIRON["KL_CAND_EXISTING_KWS"] != "") {
        kn = split(ENVIRON["KL_CAND_EXISTING_KWS"], karr, "\037")
        for (ki = 1; ki <= kn; ki++) {
          k = tolower(karr[ki])
          if (k != "") passed[k] = 1
        }
      }
    }
    {
      if ($4 ~ /\|[[:space:]]*Status[[:space:]]*\|[[:space:]]*(deprecated|archived)[[:space:]]*\|/) next
      t = $2
      gsub(/[[:cntrl:]]/, " ", t)
      if (t == "") next
      gsub(/`|、|。|（|）|「|」|『|』|—|–|→|⇒|：|／|・|　|[()\[\],;:|\/]/, "\n", t)
      n = split(t, segs, "\n")
      for (i = 1; i <= n; i++) {
        s = segs[i]
        gsub(/(ときは|場合は|には|では|とは|から|まで|より|ため|ほど|など|だけ|ごと|つつ|ずに|せず|しない|して|した|する|され|させ|ある|ない|なる|へ|を|が|は|に|で|と)/, "\n", s)
        m = split(s, parts, "\n")
        for (j = 1; j <= m; j++) {
          p = parts[j]
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", p)
          while (substr(p, 1, len_no) == "の") p = substr(p, 1 + len_no)
          while (length(p) >= len_no && substr(p, length(p) - len_no + 1) == "の") p = substr(p, 1, length(p) - len_no)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", p)
          if (p == "" || tolower(p) in passed) continue
          pos = index(p, "の")
          if (pos > 1 && length(p) >= 8 && length(p) <= 42) {
            left = substr(p, 1, pos - 1)
            right = substr(p, pos + len_no)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", left)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", right)
            if (length(left) >= 4 && length(right) >= 4 && index(right, "の") == 0 \
                && left !~ /^(こ|そ|あ|ど|この|その|あの|どの|別|同|他|全|各|次|前|後|元|今|自|ここ|そこ|これ|それ|あれ|どれ|どちら|すべて|両方|片方|複数|既存|新規|実際|対象|該当|同じ|別の|他の|前の|次の)$/ \
                && right !~ /^(まま|ほう|方|もの|こと|うち|あいだ|中|上|下|前|後|先|側|分|ぶん|場|行|値|数|点|件|回|度|とき|場合|ため|よう|だけ|ほど|まで|から|より|ほうへ|まま通る|ほうを|一部|全部|全体|中身|末尾|先頭|直前|直後|外側|内側|片側|両方)$/) {
              t1_freq[p]++
              if (!(p in t1_first)) t1_first[p] = ++t1_ord
              continue
            }
          }
          if (length(p) >= 4 && length(p) <= 36 \
              && p !~ /^[[:space:]]*$/ \
              && p !~ /^(こ|そ|あ|ど|この|その|あの|どの|別|同|他|全|各|次|前|後|元|今|自|ここ|そこ|これ|それ|あれ|どれ|どちら|すべて|両方|片方|複数|既存|新規|実際|対象|該当|同じ|別の|他の|前の|次の|まま|ほう|方|もの|こと|ため|場合|とき)$/) {
            t2_freq[p]++
            if (!(p in t2_first)) t2_first[p] = ++t2_ord
          }
        }
      }
    }
    END {
      out = ""
      count = 0
      for (k = 1; k <= 8; k++) {
        best = ""; best_f = 0; best_o = 0
        for (p in t1_freq) {
          if (used[p]) continue
          if (t1_freq[p] > best_f || (t1_freq[p] == best_f && t1_first[p] < best_o)) {
            best = p; best_f = t1_freq[p]; best_o = t1_first[p]
          }
        }
        if (best == "") break
        used[best] = 1
        out = (out == "" ? best : out " / " best)
        count++
      }
      while (count < 8) {
        best = ""; best_f = 0; best_o = 0
        for (p in t2_freq) {
          if (used[p]) continue
          if (t2_freq[p] > best_f || (t2_freq[p] == best_f && t2_first[p] < best_o)) {
            best = p; best_f = t2_freq[p]; best_o = t2_first[p]
          }
        }
        if (best == "") break
        used[best] = 1
        out = (out == "" ? best : out " / " best)
        count++
      }
      if (out != "") printf "%s", out
    }
  ' "${ACE_ENTRIES}" 2>/dev/null)"; then
    printf '%s\n' '警告: 作業クラス語の候補を抽出できませんでした' >&2
    class_candidates=""
  fi
  if [ -n "$class_candidates" ]; then
    printf '\n== 作業クラス語の候補（Playbook タイトル由来） ==\n  %s\n' "$class_candidates"
  fi
}

# 1 系統ぶん（または全体・1 語ぶん）の検索を出し、指定形式で出力と RECORD 行を出す。照合は search_prepare で
# 済んでいるので、ここでは保留候補・未反映（どちらも小さい）とこのパスの行の選択・出力だけを行う。
run_search_pass() { # <パス番号> <axis_tag> <axis_heading> <パスの語のファイル> <候補を出すか>
  local pass="$1" axis_tag="$2" axis_heading="$3" pass_kw_file="$4" show_candidates="$5"
  local id title src anchor cat origin end rel ace_n obs_n kw_desc place
  local l1 l2 l3 l4 l5

  KW_FILE="$pass_kw_file"
  : >"${TMP}/rows"; : >"${TMP}/ace-ids"; : >"${TMP}/obs-ids"; : >"${TMP}/pending-ids"; : >"${TMP}/unreflected-ids"
  pending_n=0

  if [ "$PENDING_PRESENT" -eq 1 ]; then
    filter_entries <"${TMP}/pending-entries" >"${TMP}/pending-hit"
    entries_meta "${TMP}/pending-hit" Category Origin >"${TMP}/pending-meta"
    while IFS=$'\037' read -r id title src anchor cat origin end <&3; do
      case "$src" in "${ROOT}"/*) rel="${src#"${ROOT}"/}" ;; *) rel="$src" ;; esac
      # rows の内部形式は status が先頭、store が第 6 列。print_groups が公開 TSV の列順へ並べ替える。
      printf 'pending\t%s\tCategory=%s Origin=%s\t%s\t%s#%s\tpending\n' \
        "$id" "$cat" "$origin" "$title" "$rel" "$anchor" >>"${TMP}/rows"
      printf '%s\n' "$id" >>"${TMP}/pending-ids"
      printf '%s\n' "$id" >>"${TMP}/pending-ids-union"
      pending_n=$((pending_n + 1))
    done 3<"${TMP}/pending-meta"
  fi

  if [ "$UNREFLECTED_COLLECTED" -eq 0 ]; then
    unreflected_collect
    UNREFLECTED_COLLECTED=1
    if [ "$UNREFLECTED_STATE" != off ]; then
      UNREFLECTED_PREFIX="$(git -C "${ROOT}" rev-parse --show-prefix 2>/dev/null)" || UNREFLECTED_PREFIX=""
    fi
  elif [ "$UNREFLECTED_STATE" != off ] && [ "$UNREFLECTED_STATE" != error ] && [ -s "${TMP}/unreflected-ace.refs" ]; then
    unreflected_emit ace "${TMP}/unreflected-root.ace" "${TMP}/unreflected-ace.refs" "${TMP}/unreflected-root" "$UNREFLECTED_PREFIX" Category Helpful
    unreflected_emit obs "${TMP}/unreflected-root.obs" "${TMP}/unreflected-obs.refs" "${TMP}/unreflected-root" "$UNREFLECTED_PREFIX" Kind Count Last
  fi
  if [ -s "${TMP}/unreflected-ids" ]; then
    while IFS= read -r id; do printf '%s\n' "$id" >>"${TMP}/unreflected-ids-union"; done <"${TMP}/unreflected-ids"
  fi

  search_select_pass "$pass"
  ace_n="$LAST_PASS_ACE_N"; obs_n="$LAST_PASS_OBS_N"
  join_lines "${KW_FILE}"; kw_desc="$JOINED"

  if [ "${FORMAT}" = "text" ]; then
    if [ -n "$axis_heading" ]; then
      printf '%s\n' "$axis_heading"
    fi
    if [ -n "${ACE_INDEX}" ]; then place="${ACE_INDEX#"${ROOT}"/}"; else place="${ACE_STATE}"; fi
    printf '== ACE Playbook（%s） ==\n' "$place"
    case "${ACE_STATE}" in
      ok) if [ "${ace_n}" -eq 0 ]; then printf '（0 件: %s）\n' "${kw_desc}"; fi ;;
      empty) if [ "${ace_n}" -eq 0 ]; then printf '%s\n' "（0 件: Playbook はあるが live エントリが無い）"; fi ;;
      absent) printf '%s\n' "（Playbook なし — ACE 未導入。/ace-setup で配置できる）" ;;
      *) record_word "${ACE_STATE}" /dev/null ""; printf '（読み取り失敗: %s）\n' "$RECORD_WORD" ;;
    esac
    status_label ace active; l1="$STATUS_LABEL"; status_label ace deprecated; l2="$STATUS_LABEL"
    status_label ace archived; l3="$STATUS_LABEL"; status_label ace unknown; l4="$STATUS_LABEL"
    print_groups ace active "$l1" ace deprecated "$l2" ace archived "$l3" ace unknown "$l4"
    if [ -n "${OBS_FILE}" ]; then place="${OBS_FILE#"${ROOT}"/}"; else place="${OBS_STATE}"; fi
    printf '\n== 観測台帳（%s） ==\n' "$place"
    case "${OBS_STATE}" in
      ok) if [ "${obs_n}" -eq 0 ]; then printf '（0 件: %s）\n' "${kw_desc}"; fi ;;
      empty) printf '%s\n' "（0 件: 台帳はあるがエントリが無い）" ;;
      absent) printf '%s\n' "（台帳なし — /retrospective が初回実行時にテンプレートから作成する）" ;;
      *) record_word "${OBS_STATE}" /dev/null ""; printf '（読み取り失敗: %s）\n' "$RECORD_WORD" ;;
    esac
    status_label obs active; l1="$STATUS_LABEL"; status_label obs promoted; l2="$STATUS_LABEL"
    status_label obs mitigated; l3="$STATUS_LABEL"; status_label obs archived; l4="$STATUS_LABEL"
    status_label obs unknown; l5="$STATUS_LABEL"
    print_groups obs active "$l1" obs promoted "$l2" obs mitigated "$l3" obs archived "$l4" obs unknown "$l5"
    if [ "$PENDING_PRESENT" -eq 1 ]; then
      printf '\n== ACE 保留候補（%s） ==\n' "${PENDING_FILE#"${ROOT}"/}"
      if [ "$pending_n" -eq 0 ]; then printf '（0 件: %s）\n' "${kw_desc}"; fi
      print_groups pending pending '保留（pending。採用前の候補、有効なACEではない）'
    fi
    unreflected_print_text
    if [ "$show_candidates" -eq 1 ]; then
      emit_class_candidates
    fi
    printf '\n'
  else
    set -- ace active x ace deprecated x ace archived x ace unknown x \
      obs active x obs promoted x obs mitigated x obs archived x obs unknown x
    if [ "$PENDING_PRESENT" -eq 1 ]; then set -- "$@" pending pending x; fi
    if [ "$UNREFLECTED_STATE" != off ]; then set -- "$@" ace unreflected x obs unreflected x; fi
    print_groups "$@"
  fi

  record_word "${ACE_STATE}" "${TMP}/ace-ids" "Playbook なし"; l1="$RECORD_WORD"
  record_word "${OBS_STATE}" "${TMP}/obs-ids" "台帳なし"; l2="$RECORD_WORD"
  if [ -n "$axis_tag" ]; then
    printf 'RECORD %s ace=%s obs=%s' "$axis_tag" "$l1" "$l2"
  else
    printf 'RECORD ace=%s obs=%s' "$l1" "$l2"
  fi
  if [ "$PENDING_PRESENT" -eq 1 ]; then record_word ok "${TMP}/pending-ids" ''; printf ' pending=%s' "$RECORD_WORD"; fi
  if [ "$UNREFLECTED_STATE" != off ]; then printf ' unreflected=%s' "$(unreflected_record_word)"; fi
  if [ -z "$axis_tag" ] && [ "$USE_TYPED_ARGS" -eq 1 ]; then
    if [ "${#IMPL_KEYWORDS[@]}" -eq 0 ]; then printf ' impl=未指定'; fi
    if [ "${#CLASS_KEYWORDS[@]}" -eq 0 ]; then printf ' class=未指定'; fi
  fi
  # 語は行の最後の欄に置く（空白を含む語でも、keyword= から行末までが語）。
  if [ "$axis_tag" = each ]; then printf ' keyword=%s' "$EACH_KEYWORD"; fi
  printf '\n'
}
# knowledge-lookup-search-end
