# shellcheck shell=bash
# Sourced by verify.sh: 語の数・まとめるモードの木に対して、外部プロセスの起動回数と読み取りが増えないこと
# （Issue `#3152`）。導入先（playbook 114 ファイル・まとめるモード）では 1 回の呼び出しが Windows の Git Bash で
# 9〜17 分かかった。読み込みはファイルの数に、語ごとの照合と出力は語の数に、未反映の判定は木の数 × ファイルの
# 数に比例して外部プロセスを起動していた。ここでは起動回数（PATH 先頭の shim が数える）を固定する。
# fork（$(...) と subshell）は shim から見えないので、この cases では測らない（未検査として名指す）。
# verify.sh の ok / bad / TMP / LOOKUP / make_playbook / make_ledger / ff_git_fixture_init を使う。

SCALE_BIN="${TMP}/bin-scale"; mkdir -p "${SCALE_BIN}"
for tool in awk sed tr stat mktemp head cat paste sort find wc cygpath git; do
  real="$(command -v "${tool}" 2>/dev/null)" || continue
  cat >"${SCALE_BIN}/${tool}" <<EOF
#!/usr/bin/env bash
printf '%s\n' "${tool}" >>"\${KL_SCALE_LOG}"
exec "${real}" "\$@"
EOF
  chmod +x "${SCALE_BIN}/${tool}"
done
scale_count() { # <root> <args...> → SCALE_ALL / SCALE_READ / SCALE_GIT / SCALE_OUT / RC
  local root="$1" log="${TMP}/scale.log"; shift
  : >"${log}"
  set +e
  SCALE_OUT="$(KL_SCALE_LOG="${log}" PATH="${SCALE_BIN}:${PATH}" "${LOOKUP[@]}" --root "${root}" "$@" 2>&1)"; RC=$?
  set -e
  SCALE_ALL="$(awk 'END { print NR + 0 }' "${log}")"
  # 読み取り境界の snapshot が起動するもの（cat は境界の外でも使うので数えない。macOS の ACL 検査の
  # /bin/ls は絶対パスで起動するので shim に掛からず、awk も数えないので、OS を問わず成り立つ）
  SCALE_READ="$(awk '$1 == "stat" || $1 == "mktemp" || $1 == "head" || $1 == "tr" || $1 == "cygpath" { c++ } END { print c + 0 }' "${log}")"
  SCALE_GIT="$(awk '$1 == "git" { c++ } END { print c + 0 }' "${log}")"
}

# ── K49: --each の語を増やしても、読み取りは増えず、語ごとの起動は小さな定数に収まる ─────────────────
# 語ごとに払ってよいのは、その語の行を選ぶ（awk 1 回）・節ごとに出力する（awk 2 回）分だけで、上限は
# 1 語あたり 4 回。store の照合（全語を 1 回の走査で）・行の組み立て（ヒットの和集合について 1 回）を
# 語ごとへ戻すと 1 語あたり 8 回になり、上限を超える。変更前は 1 語あたり約 27 回（状態のグループごとに
# awk を 2 回・照合とメタの取り出しを store ごとに 1 回・和集合への cat を 2 回）。
ROOT49="${TMP}/scale-each"; make_playbook "${ROOT49}"; make_ledger "${ROOT49}"
scale_count "${ROOT49}" --offline --each -- hydration
k49_all1="${SCALE_ALL}"; k49_read1="${SCALE_READ}"; k49_rc1="${RC}"; k49_out1="${SCALE_OUT}"
scale_count "${ROOT49}" --offline --each -- hydration allowlist e2e nonexistent_word_49
k49_all4="${SCALE_ALL}"; k49_read4="${SCALE_READ}"; k49_rc4="${RC}"; k49_out4="${SCALE_OUT}"
k49_records4="$(printf '%s\n' "${k49_out4}" | grep -c '^RECORD each ' || true)"
k49_growth=$((k49_all4 - k49_all1))
if [[ "${k49_rc1}" -ne 0 || "${k49_rc4}" -ne 0 ]]; then
  bad "K49: 実行に失敗（rc=${k49_rc1} / ${k49_rc4}）"; printf '%s\n' "${k49_out4}" | tail -n 5 | sed 's/^/    | /' >&2
elif [[ "${k49_all1}" -eq 0 || "${k49_read1}" -eq 0 || "${k49_records4}" -ne 4 || "${k49_out1}" != *'RECORD each ace=ACE-10-1,ACE-10-2 obs=OBS-001,'* ]]; then
  bad "K49: 起動回数を測れていない、または語ごとの RECORD が揃わない（1 語 ${k49_all1} 回・読み取り ${k49_read1} 回 / RECORD ${k49_records4} 行）"
elif [[ "${k49_read4}" -ne "${k49_read1}" ]]; then
  bad "K49: 語を 3 つ増やすと読み取り境界の起動が変わった（1 語 ${k49_read1} 回 / 4 語 ${k49_read4} 回。store を語ごとに読み直している）"
elif [[ "${k49_growth}" -le $((3 * 4)) ]]; then
  ok "K49: 語を 3 つ増やしても読み取りは ${k49_read1} 回のまま、起動の増分は ${k49_growth} 回（1 語あたり 4 回以内。1 語 ${k49_all1} 回 / 4 語 ${k49_all4} 回）"
else
  bad "K49: 語を 3 つ増やすと起動が ${k49_growth} 回増えた（1 語あたり 4 回を超える。照合か行の組み立てを語ごとに払っている。1 語 ${k49_all1} 回 / 4 語 ${k49_all4} 回）"
fi

# ── K50: まとめるモードの未反映の判定は、木の中のファイルの数に比例しない ─────────────────────────────
# 未反映になりうるのは、staging と default で blob が違うファイル（候補）の中のエントリだけ。比べる相手の側は、
# default の先端が候補のファイルを、共通の祖先が候補のファイルと「staging と blob が違うファイル」の和集合を
# 書き出す（共通の祖先にだけ居るエントリも、default 側だけで直したエントリも比較から落とさない。規則の正本は
# scripts/lib/knowledge-lookup-unreflected.sh の unreflected_list_tree の前の説明）。
# 書き出しは全部の木の分を 1 回の git cat-file --batch で行い、まとめて snapshot する。変更前は木（staging・
# default・共通の祖先）ごとにファイル 1 件あたり git を 2 回起動し、ファイルごとに snapshot していた。
# 変わらないカテゴリ 1 件・staging で変えたカテゴリ 1 件の世界と、4 件・3 件の世界で、git と読み取り境界の
# 起動回数が同じであることを見る。あわせて、比べる相手の書き出しの範囲を 2 つの配置で固定する:
# - 共通の祖先にだけ居るエントリ: staging は ACE-501-1 を本文を変えずに moved.md から coding.md へ移し、default は
#   ACE-501-1 を moved.md から消す（moved.md は staging と default で同じ blob になる）
# - default 側だけの変更: staging が触っていない same1.md の ACE-601-1 を default だけが直す（same1.md は staging と
#   共通の祖先で同じ blob になる）
# どちらも共通の祖先と本文が同じなので未反映に数えず、staging で足したエントリ（ACE-500-1・ACE-71<j>-1）だけを数える。
k50_world() { # <dir> <変わらないカテゴリの数> <staging で変えるカテゴリの数>
  local dir="$1" n="$2" m="$3" i=0
  mkdir -p "${dir}"
  git init -q --bare "${dir}/origin.git"
  ff_git_fixture_init "${dir}/repo" "K50 Runner" "k50@example.com" >/dev/null
  (
    cd "${dir}/repo" || exit 1
    git switch -q -c develop
    mkdir -p docs/08-knowledge/playbook
    printf '# PLAYBOOK\n\n## エントリ一覧\n' >docs/08-knowledge/PLAYBOOK.md
    printf '# coding\n\n## エントリ一覧\n' >docs/08-knowledge/playbook/coding.md
    printf '# moved\n\n## エントリ一覧\n\n### ACE-501-1: 移すだけのエントリ\n\n| Category | coding | Origin | PR-501 |\n| Status | active |\n\nbatchneedle を含む移動元の本文。\n\n---\n' \
      >docs/08-knowledge/playbook/moved.md
    while [[ "${i}" -lt "${n}" ]]; do
      i=$((i + 1))
      printf '# same%s\n\n## エントリ一覧\n\n### ACE-60%s-1: 変わらないエントリ %s\n\n| Category | coding | Origin | PR-60%s |\n| Status | active |\n\nbatchneedle を含む変わらない本文 %s。\n\n---\n' \
        "${i}" "${i}" "${i}" "${i}" "${i}" >"docs/08-knowledge/playbook/same${i}.md"
    done
    i=0
    while [[ "${i}" -lt "${m}" ]]; do
      i=$((i + 1))
      printf '# chg%s\n\n## エントリ一覧\n\n### ACE-70%s-1: 前からあるエントリ %s\n\n| Category | coding | Origin | PR-70%s |\n| Status | active |\n\nbatchneedle を含む前からの本文 %s。\n\n---\n' \
        "${i}" "${i}" "${i}" "${i}" "${i}" >"docs/08-knowledge/playbook/chg${i}.md"
    done
    printf '# 観測台帳\n\n## エントリ一覧\n' >docs/08-knowledge/OBSERVATIONS.md
    printf 'mode=batch\n' >docs/08-knowledge/knowledge-delivery.conf
    git add -A
    git commit -qm "chore: k50 seed"
    git remote add origin "${dir}/origin.git"
    git push -q origin develop
    git switch -q -c knowledge/staging
    # 移動: moved.md から coding.md へ本文を変えずに移す。追加: ACE-500-1 と ACE-71<j>-1 は staging にだけある。
    printf '# moved\n\n## エントリ一覧\n' >docs/08-knowledge/playbook/moved.md
    printf '# coding\n\n## エントリ一覧\n\n### ACE-501-1: 移すだけのエントリ\n\n| Category | coding | Origin | PR-501 |\n| Status | active |\n\nbatchneedle を含む移動元の本文。\n\n---\n\n### ACE-500-1: staging にだけあるエントリ\n\n| Category | coding | Origin | PR-500 |\n| Status | active |\n\nbatchneedle を含む未反映の本文。\n\n---\n' \
      >docs/08-knowledge/playbook/coding.md
    i=0
    while [[ "${i}" -lt "${m}" ]]; do
      i=$((i + 1))
      printf '\n### ACE-71%s-1: staging で足したエントリ %s\n\n| Category | coding | Origin | PR-71%s |\n| Status | active |\n\nbatchneedle を含む足した本文 %s。\n\n---\n' \
        "${i}" "${i}" "${i}" "${i}" >>"docs/08-knowledge/playbook/chg${i}.md"
    done
    git add -A
    git commit -qm "knowledge: k50 staging"
    git push -q origin knowledge/staging
    # default: ACE-501-1 を moved.md から消す（moved.md は staging と同じ blob になる）。あわせて、staging が
    # 触っていない same1.md の ACE-601-1 の本文を default 側だけで直す（base 側だけの変更は未反映に数えない）
    git switch -q develop
    printf '# moved\n\n## エントリ一覧\n' >docs/08-knowledge/playbook/moved.md
    printf '# same1\n\n## エントリ一覧\n\n### ACE-601-1: 変わらないエントリ 1\n\n| Category | coding | Origin | PR-601 |\n| Status | active |\n\nbatchneedle を含む default で直した本文 1。\n\n---\n' \
      >docs/08-knowledge/playbook/same1.md
    git commit -qam "chore: k50 default-only changes"
    git push -q origin develop
    git fetch -q origin
  )
  git -C "${dir}/origin.git" symbolic-ref HEAD refs/heads/develop
  git -C "${dir}/repo" remote set-head origin develop >/dev/null
}
k50_unreflected() { # <RECORD 行> → 未反映の ID を , 区切りで（無ければ空）
  local rest="${1#* unreflected=}"
  [[ "${rest}" != "$1" ]] || { printf ''; return 0; }
  printf '%s' "${rest%%（*}"
}
# 小さい世界も木ごとに書き出すファイルを 2 件以上にする（1 件だけの木は 1 ファイルの読み方を通り、まとめ読みと
# stat の回数が違うので、ファイル数ではなく読み方の違いを測ってしまう）
k50_world "${TMP}/k50-small" 1 1
k50_world "${TMP}/k50-large" 4 3
scale_count "${TMP}/k50-small/repo" --offline batchneedle
k50_git1="${SCALE_GIT}"; k50_read1="${SCALE_READ}"; k50_rc1="${RC}"; k50_out1="${SCALE_OUT}"
scale_count "${TMP}/k50-large/repo" --offline batchneedle
k50_git4="${SCALE_GIT}"; k50_read4="${SCALE_READ}"; k50_rc4="${RC}"; k50_out4="${SCALE_OUT}"
k50_list1="$(k50_unreflected "$(printf '%s\n' "${k50_out1}" | grep '^RECORD ' || true)")"
k50_list4="$(k50_unreflected "$(printf '%s\n' "${k50_out4}" | grep '^RECORD ' || true)")"
k50_sorted1="$(printf '%s\n' "${k50_list1}" | tr ',' '\n' | LC_ALL=C sort | paste -sd, -)"
k50_sorted4="$(printf '%s\n' "${k50_list4}" | tr ',' '\n' | LC_ALL=C sort | paste -sd, -)"
if [[ "${k50_rc1}" -ne 0 || "${k50_rc4}" -ne 0 ]]; then
  bad "K50: 実行に失敗（rc=${k50_rc1} / ${k50_rc4}）"; printf '%s\n' "${k50_out4}" | tail -n 5 | sed 's/^/    | /' >&2
elif [[ "${k50_git1}" -eq 0 || "${k50_read1}" -eq 0 ]]; then
  bad "K50: git・読み取りの起動回数を測れていない（git ${k50_git1} 回 / 読み取り ${k50_read1} 回）"
elif [[ "${k50_sorted1}" != 'ACE-500-1,ACE-711-1' || "${k50_sorted4}" != 'ACE-500-1,ACE-711-1,ACE-712-1,ACE-713-1' ]]; then
  bad "K50: 未反映が staging で足したエントリだけにならない（共通の祖先にだけ居る ACE-501-1・default 側だけで直した ACE-601-1 を数えた等。小: [${k50_list1}] / 大: [${k50_list4}]）"
elif [[ "${k50_git4}" -ne "${k50_git1}" || "${k50_read4}" -ne "${k50_read1}" ]]; then
  bad "K50: 木の中のファイルを増やすと起動が変わった（git ${k50_git1} → ${k50_git4} 回 / 読み取り ${k50_read1} → ${k50_read4} 回。木をファイルごとに書き出すか読んでいる）"
else
  ok "K50: 変わらないカテゴリ 1→4 件・変えたカテゴリ 1→3 件でも git は ${k50_git1} 回・読み取りは ${k50_read1} 回のまま、未反映は staging で足したエントリだけ（共通の祖先にだけ居る ACE-501-1・default 側だけで直した ACE-601-1 は数えない）"
fi
scale_checks_finished=1
