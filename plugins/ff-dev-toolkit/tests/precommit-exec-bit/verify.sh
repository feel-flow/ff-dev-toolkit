#!/usr/bin/env bash
# 空振り検出: 対の selftest 統合（Issue `#3194`、対照 261/0）。precommit-suites.sh の selftest_pairs_list 呼び出しを外す変異は PS 9a〜9d7b・9d5 の 21 件以上が赤（rc=1）、判定エラー（rc=2）を none（rc=1）へ倒す変異は PS 9d1〜9d6・9d5 が赤（rc=1）、precommit-selftest-pairs.sh の接尾辞を -invalid へ変える変異は PS 9a〜9d6 が赤（rc=1）。対が導出されない異常入力（diff --cached --raw の失敗・書式不正・短縮 OID・未解決衝突・lib 不在・件数不一致・契約外行/..・未 stage 編集/未追跡/未 stage 削除・実行前後の consumer/対改変・skip 判定 awk 失敗・CRLF/stderr 連結 SKIP）はいずれも rc=2（2026-12-07 macOS 実測、/bin/bash 3.2、全変異の bash 構文 rc 0）。
# 空振り検出: 固定表の種別 C から repository-test-contracts を外す変異で、プラグイン外の shell のみを stage した PS 1e を含む 6 件が赤（無変異 235 件 pass、2026-11-29 macOS）。
# 空振り検出: 種別 J（Issue `#3228`。run-all を、種別 C に当たり staged（ACDMRT）にプラグイン ff-dev-toolkit の中のパスがある回だけに当てる）は無変異 270/0。J を常に偽にする変異で PS 1・1d・1g×3・1h・1h3・1h4・3 系など 19 件、C に当たる条件を外す変異で 1h2・5 の 2 件、C に当たれば当てる（位置を問わない）変異で 1e2・1f の 2 件、中の *.sh だけに限る変異で 1h・1h3・1h4 の 3 件、削除と種別変更を数えない（ACMR）変異で 1h3・1h4 の 2 件、種別変更だけを数えない（ACDMR）変異で 1h4 の 1 件、接頭辞の末尾 / を外す変異と先頭固定を外す変異でそれぞれ 1f の 1 件が赤（各 rc=1。2026-12-10 macOS / bash 3.2 実測、各変異の bash 構文 rc 0）。外だけの回は run-all の不在に加えて C の 2 行と件数（run 2 / ran 2 本）を同じ回に要求し、出力が空の回を緑にしない。
#
# /pre-commit-check 手順 8 の lib 由来の先行検査を隔離 git fixture で直接叩く。
#   - 実行ビット検査（tests/lib/exec-bit-guard.sh の exec_bit_scan。Issue `#1741` / bundle `#1758` / OBS-206）
#   - 公開対象の changelog 断片検査（tests/lib/changelog-fragment-guard.sh の changelog_fragment_scan。
#     bundle `#1913` / OBS-099）。suite 名は歴史的経緯で exec-bit のまま（新規 suite を作らず同じ
#     「手順 8 の lib を fixture で固定する」枠へ載せる）
#
# 実行ビット検査:
#   1. staged の新規 tests/<suite>/verify.sh が 100644 → rc=1、パスを名指し
#   2. 同じファイルを 100755 で stage し直す → rc=0、`exec-bit: ok 1`
#   3. staged の新規 hooks/<名>.sh が 100644 → rc=1、パスを名指し / 100755 → rc=0
#   4. commit 済みの verify.sh を 100755 → 100644 へ mode 変更して stage → rc=1
#   5. 違反と適合が混在 → rc=1、違反だけを名指しし適合側を名指ししない
#   6. 対象外（tests/lib/*.sh・suite 配下の fixture の verify.sh・他プラグインの
#      verify.sh）だけが 100644 で staged → rc=0、`exec-bit: none`（ok とは報告しない）
#   7. staged が空 → rc=0、`exec-bit: none`（ok とは報告しない）
#   8. リポジトリではないディレクトリ → rc=2、「実行ビット未検査」
#   9. git diff --cached --raw が失敗する（PATH 先頭の stub）→ rc=2、「実行ビット未検査」
#  10. raw 出力の書式が想定と違う（stub が NUL 区切りでない別書式を返す）→ rc=2、「実行ビット未検査」
#  11. `"` を含むパスの hooks/*.sh が 100644（git が引用符で囲む形）→ rc=1、生のパスで名指し
#  12. diff.relative=true の設定下でサブディレクトリを REPO に渡す → rc=1（全パスを見る）
#  13. commit 済み symlink の hooks/*.sh を 100644 の通常ファイルへ置換（種別変更 T）→ rc=1
#  14. 未解決の衝突（U）がある → rc=2、「実行ビット未検査」
#  15. git が rc=0 のまま stderr に警告を出す → 判定材料へ混ぜず rc=0（ok 1）
#
# changelog 断片検査（公開対象 = fixture の scripts/sync-dev-toolkit-to-public.sh --list-targets stub。
# 除外集合の真実源 scripts/check-release-required.sh / scripts/release-dev-toolkit.sh は実物を複写）:
#  F1. 公開対象を staged で変更し断片なし → rc=1、先頭パスと件数を名指し / F1c. 2 件なら件数 2
#  F1b. 公開ファイルの削除だけ → rc=1
#  F2. 同じ状態へ断片を stage → rc=0（ok 1）
#  F3. 断片を前の commit で足し、次の commit で公開対象だけを stage → rc=0（merge-base 以降の追加を数える）
#  F4. base に既に在る他 PR の断片だけ → rc=1 / F4b. 既定ブランチが分岐点以降に消費した断片を branch 側の
#      追加と数えない（base = merge-base）/ F4c. base の断片の修正（M）は数えない / F4d. 既定ブランチの先端に在る断片は数えない
#  F5. 公開対象外（docs/・scripts/・他プラグイン）だけ → rc=0、`changelog-fragment: none`
#  F6. --list-targets の 2 本目の prefix（oss/ff-dev-toolkit）だけ → rc=1
#  F7. 公開対象一覧の真実源が無い・非 0・空 → rc=2「断片未検査」
#  F9. origin/HEAD を解決できない: 断片なし → rc=2 / staged の断片あり → rc=0
#  F10. 断片の削除 + 公開 CHANGELOG + 準備対象（リリース準備）→ consumed / CHANGELOG 無しの削除（F10b）・
#       削除なし（F10c / F10e）・準備対象外の公開変更の混入（F10d）→ rc=1
#  F11. changelog.d/README.md・下位ディレクトリの .md は断片として数えない
#  F12. リポジトリ外 → rc=2 / diff.relative=true のサブディレクトリから呼んでも rc=1
#  F13. 公開対象・断片削除（D）・断片追加（A）の各 git diff が失敗する（PATH 先頭の stub）→ rc=2「断片未検査」
#  F14. check-release-required.sh の META_ALLOWLIST だけ・公開 CHANGELOG だけ（footer 追従）→ none /
#       META_ALLOWLIST の真実源が無ければ除外しない（rc=1）
#  L. 配置判定 frag_layout: 真実源 2 本が在る → run / リポジトリ直下に scripts/ も docs/ も無い（公開 checkout）→ skip /
#     scripts/ はあるが真実源が無い・docs/ だけ・真実源が 1 本欠け → broken（F0 で赤。skip へ倒さない）。Issue `#1938`
#  F-ran. リポジトリ直下に scripts/ が在るのに F 系を最後まで実行しなかった回は赤
#
# 断片の帰属照合（changelog_fragment_scan の手順 6。Issue `#2127` / OBS-221。公開側は fixture の
# clone と file:// の公開リポジトリ。既定は両方とも不在に固定し、実 clone とネットワークへ出ない）:
#  A1. 変えていない公開ファイルを backtick で参照する断片 → rc=1、ATTRIBUTION_PATH 行と断片名を名指し
#      （clone 無し → 公開リポジトリの最新 SemVer タグ。v0.9.0 / v0.11.0-rc1 を最新と取り違えない）
#  A1b. 公開側 clone が在れば clone で判定 / A1c. clone に SemVer タグが無ければ公開リポジトリへ
#  A7. 作業ツリーだけ直して stage しない断片は index の内容で判定（rc=1）
#  A3. clone も公開リポジトリも引けない / A4. SemVer タグが無い / A5. 判定 helper が無い → rc=2「断片未検査」
#  A2. staged で変えた path → ok / A2b. 同じ PR の前の commit で変えた path → ok
#  A6. path 形の参照が無い断片は公開タグを引かず ok / A9. base に在る他 PR の断片は照合しない
#  A3b. タグの無い clone + 公開リポジトリ不達 → rc=2（clone の状態を「タグが無い」と名指し）
#  A10. 参照先を作業ツリーだけで変えて stage しない → 変更済みとしない（rc=1）
#  A11. 最新タグを持たない古い clone は使わず、公開リポジトリの最新タグで判定（rc=1）
#  A12〜A14. タグの fetch・断片の staged 内容の読み取りが失敗 / 判定 helper が判定不能 → rc=2
#  A16. 参照先の staged 変更の有無を判定できない → rc=2 / A15. 断片 2 件のうち違反した断片だけを名指し
#
# 変異検出: 帰属照合の呼び出しを外すと (A1)(A1b)(A1c)(A7)(A3)(A4)(A2)(A6)(A5) が、最新タグを文字列順の sort で選ぶと・SemVer 以外のタグも拾うと (A1)(A1c)(A7)(A2) が、断片を作業ツリーから読むと (A7) が、dirty_exempt を 0 にすると (A2)(A9)(A15)(A16) が、公開側 clone を使わないと (A1b) が赤になる（2026-10-18 実測）。dirty_exempt を 2（staged だけ）から 1（未コミット全般）へ戻すと (A10) が、ls-remote の最新タグを見ずに clone の最新タグを先に使うと (A11) が、複数断片の本文と断片名の対応を崩すと (A15) が赤になる（2026-10-18 実測）。
# 空振り検出: 帰属照合は、公開側 clone も公開リポジトリも引けない（A3）・SemVer タグが無い（A4）・判定 helper が無い（A5）入力で rc=2 の「断片未検査」になり ok を出さない。各取得失敗を rc=0 へ倒す変異で (A3)(A4)(A5) がそれぞれ赤になる。タグの fetch 失敗・断片の staged 内容の読み取り失敗・判定 helper の判定不能（rc=2）・staged 変更の有無の判定失敗を素通しへ倒す変異で (A12)(A13)(A14)(A16) がそれぞれ赤になる（2026-10-18 実測）。断片 0 件の入力は照合へ入らず、公開対象の変更があれば rc=1（F1）、無ければ none（F5）のままで ok にならない。
#
# 空振り検出: staged に対象が 1 件も無い入力（検査 6・7）を与えると ok ではなく none を返し、判定材料の取得失敗・リポジトリ外・NUL 区切りでない出力・未解決の衝突（検査 8・9・10・14）を与えると rc=2 の「実行ビット未検査」になる（none の緑へ倒さない）。none を ok 0 と報告する変異で (6)(7) が、NUL で終端しない断片を読み飛ばす変異で (10) が赤になる。
# 変異検出: 対象判定から verify.sh のパターンを外すと (1)(2)(4)(12)(15) が赤になる。
# 変異検出: 対象判定から hooks のパターンを外すと (3a)(3b)(5)(11)(13) が赤になる。
# 変異検出: 100755 との比較を常に適合へ倒すと (1)(3a)(4)(5)(11)(12)(13) が赤になる。
# 変異検出: git diff の失敗を `|| true` で握り潰すと (9) が赤になる（理由文まで照合する）。
# 変異検出: rev-parse の前段確認を消すと (8) が赤になる（git diff 側の失敗でも rc=2 には倒れるので、理由文まで照合する）。
# 変異検出: -z を外すと (1)〜(6)(11)〜(15) が赤になる。--no-relative を外すと (12) が、--diff-filter から T を外すと (13) が、U を外すと (14) が、stderr を判定材料へ合流させる（2>&1）と (15) が赤になる。
# 変異検出: NUL で終端しない末尾の断片を拾う `|| [ -n "$meta" ]` を外すと (10) が赤になる。
# 空振り検出: changelog 断片検査は、staged に数える公開対象が無い入力（F5・F14a・F14b）で ok ではなく none を返し、公開対象一覧の真実源が無い・非 0・空（F7）、比較 base を解決できず断片も無い（F9a）、リポジトリ外（F12a）、各 git diff の失敗（F13 / F13-D / F13-A）では rc=2 の「断片未検査」になる（none の緑へも違反の赤へも倒さない）。none を ok 0 と報告する変異で (F5)(F14a)(F14b) が、空一覧を none へ倒す変異で (F7-empty) が、base 不明を違反へ倒す変異で (F9a) が赤になる（2026-09-28 実測）。
# 変異検出: 比較 base を外す（staged の追加だけ）と (F3) が、base を既定ブランチの先端（rev-parse）にすると (F4b) が、先端に在る断片の除外を外すと (F4d) が、README.md の除外・下位ディレクトリの除外を外すと (F11) が赤になる。--diff-filter=A を AM にしても先端除外が既存断片を落とすので F4c は緑のまま（F13-A の stub 照合だけが赤）。
# 変異検出: 3 本の git diff の失敗をそれぞれ `|| true` で握り潰すと (F13)(F13-D)(F13-A) が、--list-targets の先頭 prefix だけを使うと (F6)(F10a)(F14c) が、公開パスの --diff-filter から D を外すと (F1b) が、件数を 1 に固定すると (F1c) が赤になる。
# 変異検出: consumed の条件から公開 CHANGELOG を外すと (F10b) が、断片削除 1 件以上を外すと (F10e) が、準備対象外の混入を許すと (F10d) が、META_ALLOWLIST の除外を無効にすると (F14a) が、公開 CHANGELOG を数える側へ戻すと (F10a)(F10c)(F14b) が赤になる。
# 空振り検出: 公開 checkout（リポジトリ直下の scripts/ も docs/ も無い。公開同期は plugins/ff-dev-toolkit 配下だけ）では F 系をインデント付き ○ skip で飛ばし exec-bit 節と L は実行する。scripts/ が在るのに skip する変異（実呼び出しを常に skip）で (F-ran) が、scripts/ を見ず docs/ だけで skip を判定する変異で (L-layout-run)(L-layout-nodocs-scripts)(L-layout-partial) が、broken を skip へ倒す変異で (L-layout-nodocs-scripts)(L-layout-docs-only)(L-layout-partial) が赤になる（2026-09-28 実測。Issue `#1938`）。
# 変異検出: リポジトリルートの解決をやめ REPO をそのまま使うと (F12b) が赤になる。--no-relative は root へ -C する実装では冗長な防御で、外しても赤にならない（針はルート解決側の F12b が持つ）。
#
# 一時領域と git が無い環境では skip せず赤で止める（本 suite の検出力は fixture にしか無い）。
# SKILL容量検査は skill-byte-cases.sh でindexの境界・上限定義の変更・判定不能を測る。
# skip 理由行・許容表検査は skip-line-cases.sh で index/HEAD の差分・ヘルパー呼び出し・削除のみ・未検査(rc=2)を測る。
# 固定表の一括判定（tests/lib/precommit-suites.sh の precommit_suites_scan。Issue `#3027`）は precommit-suites-cases.sh で、
# 判定器（種別 F・H・SKILL 容量）と固定表の suite を制御ファイルで振る舞いを変える stub に差し替えて測る:
#  PS1. hooks/*.sh と既存 tests/<名>/verify.sh → B・C の 4 suite（AC1）/ M だけでは G を足さない / 種別 I へ suite 名を渡す
#  PS2. staged が空 → 対象なし、SKILL 容量・fixture consumer・skip 理由行の判定器は呼ぶ（AC2）/ 判定器 F・H の run を拾う /
#       容量超過は rc=1 / 判定器の rc=2・判定行の欠落・lib 不在は rc=2（「対象なし」と要約しない）
#  PS3. --run: 1 本の非 0 は rc=1 で名指し残りも回す / suite 全体の skip は rc=2 で名指す（AC3）/ 字下げの部分 skip は PASS
#       （MSYS では実行できなかった）/ run-all の rc=2 は実行できなかった・他の rc=2 は赤 / 赤と skip の混在は rc=1 /
#       実行中（一覧の収集後の判定器の実行中を含む）に index が変わったら rc=2 / suite 不在は実行できなかった
#  PS4. 手順 6 の一致確認: 食い違うパスを名指して rc=2、--run は suite を回さない
#  PS5. 種別 A（skills/**/*.md）・D（docs/ の削除・.version-claims）・E（断片。README は除く）・G（新規 verify.sh）
#  PS6. 種別 I: コメントだけ・コメントだけの helper の削除・除外名簿・tests/lib・削除した suite は渡さない / shell 以外
#       （# 行だけ・削除も）と #! と heredoc 本文（数字の区切り語も）の # 行の変更は渡す / 除外名簿の不在・未閉・0 件は rc=2 /
#       除外名簿は index から読む / 公開 checkout は適用外 / 壊れた配置は rc=2 / 配置は index で判定する（sparse checkout）
#  PS7. --run の種別 I: staged を固めた一時 commit の worktree（node_modules はコピー）で suite 名を渡して回し、回した後に
#       worktree を外して ref を動かさない / stage していない内容は入らない / public-layout 自身の検査不成立・rc=2・合成配置の
#       suite 全体の skip・完了行の欠落は実行できなかった / public-layout の赤は対象 suite が「検査不成立」を出していても FAIL /
#       2 suite を空白区切りで渡す / commit.gpgSign が有効でも一時 commit を作る / node_modules が無ければ実行できなかった
#  PS8. 不明な引数・リポジトリ外は rc=2 / tests を持たないリポジトリは対象なし / 判定の無い種別は rc=2 / 未解決の衝突は rc=2
#  PS9. 対の selftest 統合（実物 precommit-selftest-pairs.sh 使用）: consumer のみ stage で一覧へ含める / 期待件数ずれは FAIL(rc=1) /
#       対なしは不変 / G との重複は G,selftest で 1 回実行 / 部分 SKIP・実行前後の consumer・対改変・awk ログ判定異常・
#       メタ文字クォート・未 stage 編集/未追跡/未 stage 削除・lib 不在・契約外行/..・--raw 取得異常（fail/malformed/conflict）は rc=2
# 空振り検出: 一括判定は、判定器の rc=2（staged が空の回を含む）・判定行の欠落・lib 不在・除外名簿の不在/未閉/0 件・一致確認の不一致・判定の無い種別・実行中の index の変化の入力で「対象なし」へも緑へも倒さず rc=2 を返す（staged が空で判定器がすべて none の回は rc=0 の「対象なし」）。判定器を変異させた 26 種がすべて赤（種別 I の常時 none 化で 1c/1d/7 系、shell 以外もコメント判定へ回すと 6c2、#! をコメント扱いすると 6f、heredoc を追跡しないと 6m、除外名簿を作業ツリーから読むと 6j、除外を通さないと 6b、0 件の名簿を許すと 6i、public-layout を作業ツリーで回すと 7b/7g、一時 worktree を外さないと 7c、public-layout 自身の検査不成立を赤にすると 7d、ログ全体から「（検査不成立）」を探すと 7h、合成配置の suite 全体の skip を見ないと 7i、完了行が無くても PASS にすると 7j、index の tree を照合しないと 3j、MSYS の判定を常に偽にすると 3d2、suite 全体の skip を PASS にすると 3c/3d2/3g、字下げの skip を全体の skip にすると 3d、run-all の rc=2 を赤にすると 3e、判定器の rc=2 を対象なしへ倒すと 2g/2i/2j、未検査を「対象なし」と要約すると 2g、一致確認を外すと 4/4b、staged が空で判定器を呼ばないと 2b〜2j、D を ACMR で判定すると 5b、E で README を除かないと 5e、G を ACMR で判定すると 1b/1d）。追加の 4 種のうち 3 種も赤（数字の heredoc 区切り語を認識しないと 6m2、配置を作業ツリーで判定すると 6o、index の tree を一覧の収集後に固めると 3k）。一時 commit の --no-gpg-sign を外す変異は 7m が緑のまま — git 2.49.0 の commit-tree は commit.gpgSign を見ないので等価（明示は害が無いので残す）。無変異の対照は 71 件 pass（2026-11-26 実測）。
# 空振り検出: index超過の許可は5件、WT読取への逆行は2件、定義異常の無視は3件、multi-review除外は2件、衝突無視は1件が赤。case本体を空にすると末尾sentinelが赤（2026-10-23、正常対照/良性コメント緑を含め変異ハーネスで実測）。
# 空振り検出: SKILL上限超過の針なし短縮候補提示と抽出失敗時 fail-closed について、候補生成抑止・バイト数降順ソート反転・針あり除外無効化・3バイト未満の短針切り捨て・非-F正規表現grepのfail-closed無効化・未解決変数針fail-closed無効化・未閉引用符fail-closed無効化・抽出0件fail-closed無効化・非通常index verify.sh検査無効化・worktree読み取りへの逆行の 10 変異がすべて rc=1（detected 10）、無害コメント追記 1 件のみ rc=0（green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0、対照 163 pass / 0 fail、2026-11-22 macOS 実測）。
# 空振り検出: 読み直しWARNの抑止は7件、WT本文の誤使用と対象外断片での抑止は各1件、case空は末尾sentinel1件が赤。staged/集合/保存本文の診断を一般エラーへ変える変異は各1/1/2件が赤（2026-10-24実測）。確定集合の不在/空/不正と一覧・保存本文の読取失敗はW9/W10/W11が固有診断とrc2/WARNなしを要求する。
# 空振り検出: 種別 H の常時 none 化・正規化時の行番号維持（無関係行シフトで偽陽性）・GIT_LITERAL_PATHSPECS 対応無効化・削除 D の HEAD 比較抑止・未解決衝突 U の通過・lib 不在の none 倒し（rc=0）の 6 変異がすべて rc=1、無害コメント追記 1 件のみ rc=0（7 件 / detected 6 / green-ok 1 / SURVIVED 0 / FALSE-POSITIVE 0 / NOT-APPLIED 0、正常 152 件 pass、2026-11-18 mutation-harness 実測）。
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: tests/lib/git-fixture.sh tests/lib/exec-bit-guard.sh tests/lib/changelog-fragment-guard.sh
# run-all-depends: tests/lib/skill-byte-guard.sh tests/lib/precommit-skip-line.sh tests/lib/skip-line-contract.sh
# run-all-depends: tests/lib/relay-skip-lines.* tests/lib/release-skip-profile*.sh scripts/lib/stop-block.*
# run-all-depends: scripts/lib/changelog-attribution-functions.* /scripts/check-release-required.sh /scripts/release-dev-toolkit.sh
# run-all-depends: .codex-plugin/plugin.json
# run-all-depends: tests/finish/verify.sh tests/review-rejection-discipline/verify.sh
# run-all-depends: tests/lib/precommit-suites.sh tests/lib/precommit-selftest-pairs.sh scripts/lib/wsl-notice.*
# run-all-not-depends: /scripts/sync-dev-toolkit-to-public.sh fixture に書く同名の stub（--list-targets の代役）。実物は読まない
# run-all-not-depends: /changelog.d/README.md fixture のリポジトリに作るファイルの名前
# run-all-not-depends: /README.md fixture のリポジトリに作るファイルの名前
# run-all-not-depends: tests/run-all/verify.sh 説明の言及（途中死の扱いの出典）
# run-all-not-depends: tests/run-all/fixtures/not-executable/verify.sh fixture のリポジトリで stage する対象外パスの名前
# run-all-not-depends: /oss/ff-dev-toolkit/CHANGELOG.md fixture のリポジトリで stage するパスの名前
# run-all-not-depends: /oss/ff-dev-toolkit/README.md fixture のリポジトリで stage するパスの名前
# run-all-not-depends: .claude-plugin/plugin.json fixture のリポジトリで stage するパスの名前
# run-all-not-depends: skills/close-issue/SKILL.md 容量検査の fixture に置くパスの名前（実物は読まない）
# run-all-not-depends: skills/multi-review/SKILL.md 容量検査の fixture に置くパスの名前（実物は読まない）
# run-all-not-depends: tests/lib/release-skip-profile.tsv fixture に書く同名の表（実物は読まない）
# run-all-not-depends: tests/asdd-runtime/runtime.test.mjs fixture のリポジトリに作るパスの名前
# run-all-not-depends: /oss/ff-dev-toolkit/.github/workflows/weekly-public-run-all.yml fixture に作る同名ファイル（実物は読まない）
# run-all-not-depends: docs-template/README.md 変数のディレクトリに続く README.md は fixture のリポジトリの同名ファイル（プラグイン内の README は読まない）
# run-all-not-depends: tests/public-layout/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/lib/precommit-git-fixture.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/sync-forbidden-patterns/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/adapter-env-isolation-selftest/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/shellcheck/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: tests/repository-test-contracts/verify.sh 一括判定の fixture に書く同名の stub（実物は読まない）
# run-all-not-depends: mcp/package.json 一括判定の fixture のリポジトリに作るファイルの名前
# run-all-not-depends: mcp/.gitignore 一括判定の fixture のリポジトリに作るファイルの名前

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TESTS_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=../lib/git-fixture.sh
. "$TESTS_DIR/lib/git-fixture.sh"
# shellcheck source=../lib/exec-bit-guard.sh
. "$TESTS_DIR/lib/exec-bit-guard.sh"
# shellcheck source=../lib/changelog-fragment-guard.sh
. "$TESTS_DIR/lib/changelog-fragment-guard.sh"

PASS=0
FAIL=0
ok()  { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad() { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }
# 出力の照合ヘルパは最初の利用箇所より前で定義する。後ろで定義すると、手前の `if has_text …; then bad`
# が command not found（rc 127）で偽になり、その否定の検査は赤になれない。
has_line() { grep -Fqx -- "$2" <<<"$1"; }
has_text() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }

REAL_GIT="$(command -v git 2>/dev/null || true)"
if [ -z "$REAL_GIT" ]; then
  echo "✗ precommit-exec-bit: git が見つかりません（fixture を作れないので判定できません）" >&2
  exit 1
fi
if _mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_mktemp_out" ]; then
  TMP="$_mktemp_out"
else
  echo "✗ precommit-exec-bit: 一時ディレクトリを作成できません: ${_mktemp_out}" >&2
  exit 1
fi
# 途中死を沈黙させない。`set -u` 等で死んだとき、トラップ突入時の $? は 0 になるため、
# 「rc=0 なのに最後まで到達していない」を中断として扱う（素の rm -rf トラップは
# 途中死を rc=0 に上書きする。run-all/verify.sh case 12）。
FF_REACHED_END=0
_exit_guard() {
  _rc=$?
  rm -rf "$TMP"
  if [ "$_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ precommit-exec-bit: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_rc"
}
trap _exit_guard EXIT

echo "== /pre-commit-check 実行ビット検査（exec_bit_scan） =="

# run_scan <repo> → OUT / ERR / RC を設定する（set -e 下でも非 0 を受ける）
run_scan() {
  RC=0
  OUT="$(exec_bit_scan "$1" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
}

# 同じ初期状態は suite の私有 TMP に 1 回だけ作る。ケースごとに .git も含めて
# 独立に複製し、index・refs・作業ツリーを共有しない。失敗した複製は使わない。
copy_fixture() {
  local src="$TMP/$1" dst="$TMP/$2"
  [ ! -e "$dst" ] && [ ! -L "$dst" ] && cp -R "$src" "$dst" && [ -d "$dst/.git" ] || return 1
  printf '%s' "$dst"
}

init_repo_seed() {
  local dir="$TMP/$1"
  ff_git_fixture_init "$dir" >/dev/null || { echo "✗ fixture を初期化できません: $dir" >&2; exit 1; }
  : > "$dir/README.md"
  git -C "$dir" add README.md
  git -C "$dir" commit -q -m init
}
init_repo_seed seed-init
new_repo() { copy_fixture seed-init "$1"; }

SUITE_PATH='plugins/ff-dev-toolkit/tests/newsuite/verify.sh'
HOOK_PATH='plugins/ff-dev-toolkit/hooks/new-hook.sh'

# ---- 1 / 2 -------------------------------------------------------------------
R="$(new_repo r1)"
mkdir -p "$R/plugins/ff-dev-toolkit/tests/newsuite"
printf '#!/usr/bin/env bash\n' > "$R/$SUITE_PATH"
chmod 644 "$R/$SUITE_PATH"
git -C "$R" add "$SUITE_PATH"
run_scan "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${SUITE_PATH}: 100644（実行ビットなし）" ]; then
  ok "1. 新規 verify.sh が 100644 なら rc=1 でパスを名指しする"
else
  bad "1. 新規 verify.sh 100644 の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
chmod 755 "$R/$SUITE_PATH"
git -C "$R" add "$SUITE_PATH"
run_scan "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "exec-bit: ok 1" ]; then
  ok "2. 同じファイルを 100755 で stage し直すと rc=0（ok 1）"
else
  bad "2. 100755 の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 3 -----------------------------------------------------------------------
R="$(new_repo r3)"
mkdir -p "$R/plugins/ff-dev-toolkit/hooks"
printf '#!/usr/bin/env bash\n' > "$R/$HOOK_PATH"
chmod 644 "$R/$HOOK_PATH"
git -C "$R" add "$HOOK_PATH"
run_scan "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${HOOK_PATH}: 100644（実行ビットなし）" ]; then
  ok "3a. 新規 hooks/*.sh が 100644 なら rc=1 でパスを名指しする"
else
  bad "3a. 新規 hook 100644 の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
chmod 755 "$R/$HOOK_PATH"
git -C "$R" add "$HOOK_PATH"
run_scan "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "exec-bit: ok 1" ]; then
  ok "3b. hooks/*.sh が 100755 なら rc=0"
else
  bad "3b. hook 100755 の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 4 -----------------------------------------------------------------------
R="$(new_repo r4)"
mkdir -p "$R/plugins/ff-dev-toolkit/tests/newsuite"
printf '#!/usr/bin/env bash\n' > "$R/$SUITE_PATH"
chmod 755 "$R/$SUITE_PATH"
git -C "$R" add "$SUITE_PATH"
git -C "$R" commit -q -m add-suite
git -C "$R" update-index --chmod=-x "$SUITE_PATH"
run_scan "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${SUITE_PATH}: 100644（実行ビットなし）" ]; then
  ok "4. 100755 → 100644 の mode 変更（中身は同じ）も rc=1 で名指しする"
else
  bad "4. mode 変更の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 5 -----------------------------------------------------------------------
R="$(new_repo r5)"
mkdir -p "$R/plugins/ff-dev-toolkit/tests/newsuite" "$R/plugins/ff-dev-toolkit/hooks"
printf '#!/usr/bin/env bash\n' > "$R/$SUITE_PATH"
printf '#!/usr/bin/env bash\n' > "$R/$HOOK_PATH"
chmod 755 "$R/$SUITE_PATH"
chmod 644 "$R/$HOOK_PATH"
git -C "$R" add "$SUITE_PATH" "$HOOK_PATH"
run_scan "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${HOOK_PATH}: 100644（実行ビットなし）" ]; then
  ok "5. 違反と適合が混在すると rc=1 で違反だけを名指しする"
else
  bad "5. 混在の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 6 -----------------------------------------------------------------------
R="$(new_repo r6)"
for p in plugins/ff-dev-toolkit/tests/lib/helper.sh \
         plugins/ff-dev-toolkit/tests/run-all/fixtures/not-executable/verify.sh \
         plugins/other-plugin/tests/somesuite/verify.sh; do
  mkdir -p "$R/$(dirname "$p")"
  printf '#!/usr/bin/env bash\n' > "$R/$p"
  chmod 644 "$R/$p"
  git -C "$R" add "$p"
done
run_scan "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "exec-bit: none" ]; then
  ok "6. 対象外（tests/lib・suite 配下の fixture・他プラグイン）だけなら none（ok とは報告しない）"
else
  bad "6. 対象外だけの判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 7 -----------------------------------------------------------------------
R="$(new_repo r7)"
run_scan "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "exec-bit: none" ]; then
  ok "7. staged が空なら none（ok とは報告しない）"
else
  bad "7. staged 空の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 8 -----------------------------------------------------------------------
mkdir -p "$TMP/not-a-repo"
# 上位ディレクトリの .git を拾わないよう、探索の天井を一時領域に置く
RC=0
OUT="$(GIT_CEILING_DIRECTORIES="$TMP" exec_bit_scan "$TMP/not-a-repo" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
case "$ERR" in
  *"実行ビット未検査: git リポジトリとして読めません"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
  ok "8. リポジトリでなければ rc=2 で「実行ビット未検査」と明示する"
else
  bad "8. リポジトリ外の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 9 / 10: PATH 先頭の git stub ----------------------------------------------
# stub は diff だけを差し替え、それ以外は解決済みの実 git へ委譲する（PATH から stub を
# 外した絶対パスなので自分自身へ再帰しない）。
write_stub() { # <dir> <mode: fail|garbage>
  mkdir -p "$1"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'for a in "$@"; do\n'
    printf '  if [ "$a" = diff ]; then\n'
    if [ "$2" = fail ]; then
      printf '    echo "fatal: index file corrupt" >&2; exit 128\n'
    else
      printf '    printf "%%s\\n" "A\tplugins/ff-dev-toolkit/tests/newsuite/verify.sh"; exit 0\n'
    fi
    printf '  fi\n'
    printf 'done\n'
    printf 'exec "%s" "$@"\n' "$REAL_GIT"
  } > "$1/git"
  chmod 755 "$1/git"
}

R="$(new_repo r9)"
mkdir -p "$R/plugins/ff-dev-toolkit/tests/newsuite"
printf '#!/usr/bin/env bash\n' > "$R/$SUITE_PATH"
chmod 755 "$R/$SUITE_PATH"
git -C "$R" add "$SUITE_PATH"

write_stub "$TMP/stub-fail" fail
RC=0
OUT="$(PATH="$TMP/stub-fail:$PATH" exec_bit_scan "$R" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
case "$ERR" in
  *"実行ビット未検査: git diff --cached --raw が失敗しました"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
  ok "9. git diff --cached --raw が失敗したら rc=2 で「実行ビット未検査」と明示する"
else
  bad "9. 判定材料の取得失敗の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

write_stub "$TMP/stub-garbage" garbage
RC=0
OUT="$(PATH="$TMP/stub-garbage:$PATH" exec_bit_scan "$R" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
case "$ERR" in
  *"実行ビット未検査: git diff --cached --raw の出力を読めません"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ]; then
  ok "10. raw 出力の書式が想定と違えば rc=2 で「実行ビット未検査」と明示する（none の緑へ倒さない）"
else
  bad "10. 書式変更の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 11: 引用符で囲まれるパス -----------------------------------------------------
R="$(new_repo r11)"
QPATH='plugins/ff-dev-toolkit/hooks/a"b.sh'
mkdir -p "$R/plugins/ff-dev-toolkit/hooks"
printf '#!/usr/bin/env bash\n' > "$R/$QPATH"
chmod 644 "$R/$QPATH"
git -C "$R" add "$QPATH"
run_scan "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${QPATH}: 100644（実行ビットなし）" ]; then
  ok "11. \" を含むパス（git が引用符で囲む形）も生のパスで名指しする"
else
  bad "11. 引用符パスの判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 12: diff.relative=true + サブディレクトリ ----------------------------------------
R="$(new_repo r12)"
mkdir -p "$R/plugins/ff-dev-toolkit/tests/newsuite" "$R/docs"
printf '#!/usr/bin/env bash\n' > "$R/$SUITE_PATH"
chmod 644 "$R/$SUITE_PATH"
git -C "$R" add "$SUITE_PATH"
git -C "$R" config --local diff.relative true
run_scan "$R/docs"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${SUITE_PATH}: 100644（実行ビットなし）" ]; then
  ok "12. diff.relative=true でサブディレクトリから呼んでも全パスを見る"
else
  bad "12. diff.relative 下の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 13: 種別変更（symlink → 通常ファイル）----------------------------------------
R="$(new_repo r13)"
mkdir -p "$R/plugins/ff-dev-toolkit/hooks"
ln -s ../../../README.md "$R/$HOOK_PATH"
git -C "$R" add "$HOOK_PATH"
git -C "$R" commit -q -m add-link
rm "$R/$HOOK_PATH"
printf '#!/usr/bin/env bash\n' > "$R/$HOOK_PATH"
chmod 644 "$R/$HOOK_PATH"
git -C "$R" add "$HOOK_PATH"
run_scan "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "${HOOK_PATH}: 100644（実行ビットなし）" ]; then
  ok "13. symlink を 100644 の通常ファイルへ置換した種別変更（T）も名指しする"
else
  bad "13. 種別変更の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 14: 未解決の衝突 ---------------------------------------------------------------
R="$(new_repo r14)"
base_branch="$(git -C "$R" symbolic-ref --short HEAD)"
printf 'a\n' > "$R/conflict.txt"
git -C "$R" add conflict.txt
git -C "$R" commit -q -m base
git -C "$R" checkout -q -b side
printf 'side\n' > "$R/conflict.txt"
git -C "$R" commit -q -am side
git -C "$R" checkout -q "$base_branch"
printf 'main\n' > "$R/conflict.txt"
git -C "$R" commit -q -am main
git -C "$R" merge -q side >/dev/null 2>&1 || true
RC=0
OUT="$(exec_bit_scan "$R" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
case "$ERR" in
  *"実行ビット未検査: 未解決の衝突があります"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
  ok "14. 未解決の衝突があれば rc=2 で「実行ビット未検査」と明示する"
else
  bad "14. 衝突時の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- 15: rc=0 の stderr 警告 ------------------------------------------------------------
mkdir -p "$TMP/stub-warn"
{
  printf '#!/usr/bin/env bash\n'
  printf 'for a in "$@"; do\n'
  printf '  if [ "$a" = diff ]; then echo "warning: exhaustive rename detection was skipped" >&2; fi\n'
  printf 'done\n'
  printf 'exec "%s" "$@"\n' "$REAL_GIT"
} > "$TMP/stub-warn/git"
chmod 755 "$TMP/stub-warn/git"
R="$(new_repo r15)"
mkdir -p "$R/plugins/ff-dev-toolkit/tests/newsuite"
printf '#!/usr/bin/env bash\n' > "$R/$SUITE_PATH"
chmod 755 "$R/$SUITE_PATH"
git -C "$R" add "$SUITE_PATH"
RC=0
OUT="$(PATH="$TMP/stub-warn:$PATH" exec_bit_scan "$R" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 0 ] && [ "$OUT" = "exec-bit: ok 1" ]; then
  ok "15. git が rc=0 のまま stderr に出した警告を判定材料へ混ぜない"
else
  bad "15. stderr 警告の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# =============================================================================
# 公開対象の changelog 断片（tests/lib/changelog-fragment-guard.sh の changelog_fragment_scan。
# bundle `#1913` / OBS-099）
# =============================================================================
echo
echo "== /pre-commit-check 公開対象の changelog 断片（changelog_fragment_scan） =="

run_frag() {
  RC=0
  OUT="$(changelog_fragment_scan "$1" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
}

# build_pub_repo <name> [targets-mode: ok|fail|empty|absent]
# 公開対象一覧の真実源（scripts/sync-dev-toolkit-to-public.sh --list-targets）を stub で置き、
# origin/HEAD → origin/develop を init commit に向けた fixture を作る（ネットワーク不要）。
build_pub_repo() {
  local dir mode="${2:-ok}"
  dir="$(new_repo "$1")" || return 1
  mkdir -p "$dir/scripts" "$dir/changelog.d"
  case "$mode" in
    ok)    printf '#!/usr/bin/env bash\n[ "$1" = --list-targets ] || exit 2\nprintf "%%s\\n" plugins/ff-dev-toolkit oss/ff-dev-toolkit\n' > "$dir/scripts/sync-dev-toolkit-to-public.sh" ;;
    fail)  printf '#!/usr/bin/env bash\nexit 3\n' > "$dir/scripts/sync-dev-toolkit-to-public.sh" ;;
    empty) printf '#!/usr/bin/env bash\nexit 0\n' > "$dir/scripts/sync-dev-toolkit-to-public.sh" ;;
    absent) ;;
  esac
  printf '# fragments\n' > "$dir/changelog.d/README.md"
  # 除外集合の真実源（META_ALLOWLIST / CHANGELOG= / PLUGIN_JSON= / AGENT_CONFIG=）は実物を置く。
  # lib は awk で読むだけで実行しないので、実物の書式が変われば fixture の判定がそのまま赤になる。
  cp "$REPO_SCRIPTS/check-release-required.sh" "$REPO_SCRIPTS/release-dev-toolkit.sh" "$dir/scripts/"
  # 帰属照合（手順 6）の判定 helper も実物を置く（lib はこれを repo ルートから読む）。
  mkdir -p "$dir/plugins/ff-dev-toolkit/scripts/lib"
  cp "$ATTRIBUTION_LIB" "$dir/plugins/ff-dev-toolkit/scripts/lib/"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m scaffold
  git -C "$dir" update-ref refs/remotes/origin/develop HEAD
  git -C "$dir" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
  printf '%s' "$dir"
}

# 除外集合の真実源（scripts/check-release-required.sh / scripts/release-dev-toolkit.sh）は SSOT 限定。
# 公開リポジトリ feel-flow/ff-dev-toolkit へは plugins/ff-dev-toolkit 配下だけが同期され、リポジトリ
# 直下の scripts/ も docs/ も無い（Issue `#1938`。v0.137.0 リリースの gate 段 public-layout で検出）。
# frag_layout <repo-root> → run（両方在る）/ skip（scripts/ も docs/ も無い公開 checkout）/
# broken（開発元の配置なのに真実源が欠けている。skip へ倒さず赤にする）
FRAG_SSOT_SRCS='check-release-required.sh release-dev-toolkit.sh'
frag_layout() {
  local root="$1" f
  if [ ! -d "$root/scripts" ] && [ ! -d "$root/docs" ]; then
    printf 'skip'
    return 0
  fi
  for f in $FRAG_SSOT_SRCS; do
    [ -f "$root/scripts/$f" ] || { printf 'broken'; return 0; }
  done
  printf 'run'
}

# ---- L: 配置判定（frag_layout）を fixture で固定する ------------------------------------------
mkdir -p "$TMP/layout-run/scripts" "$TMP/layout-pub/plugins" "$TMP/layout-nodocs-scripts/scripts" "$TMP/layout-docs-only/docs" "$TMP/layout-partial/scripts"
for f in $FRAG_SSOT_SRCS; do : > "$TMP/layout-run/scripts/$f"; done
: > "$TMP/layout-partial/scripts/check-release-required.sh"
for pair in "run:layout-run" "skip:layout-pub" "broken:layout-nodocs-scripts" "broken:layout-docs-only" "broken:layout-partial"; do
  want="${pair%%:*}"; name="${pair#*:}"
  got="$(frag_layout "$TMP/$name")"
  if [ "$got" = "$want" ]; then
    ok "L-${name}. 配置判定は ${want}"
  else
    bad "L-${name}. 配置判定が違います（want=${want} / got=${got}）"
  fi
done

FRAG_REPO_ROOT="$(cd "$TESTS_DIR/../../.." && pwd)"
REPO_SCRIPTS="$FRAG_REPO_ROOT/scripts"
ATTRIBUTION_LIB="$TESTS_DIR/../scripts/lib/changelog-attribution-functions.sh"
# 帰属照合は公開側 clone → 公開リポジトリの順に最新タグを引く。開発者の実 clone とネットワークへ
# 出ないよう、既定は「どちらも無い」に固定し、A 系だけが fixture の clone / file:// を渡す。
export FF_RELEASE_CHECK_PUBLIC="$TMP/no-public-clone"
export FF_RELEASE_CHECK_PUBLIC_URL="file://$TMP/no-public-remote"
FRAG_LAYOUT="$(frag_layout "$FRAG_REPO_ROOT")"
FRAG_RAN=0
case "$FRAG_LAYOUT" in
  skip)
    echo "  ○ skip: リポジトリ直下の scripts/ が無い公開 checkout のため changelog 断片検査（F 系）をスキップ（除外集合の真実源 scripts/check-release-required.sh / scripts/release-dev-toolkit.sh は SSOT 限定。この節の検査は 1 件も実行していません）" ;;
  broken)
    bad "F0. 開発元の配置なのに除外集合の真実源（${FRAG_SSOT_SRCS}）が ${REPO_SCRIPTS} に揃っていません（skip へ倒さない）" ;;
esac

if [ "$FRAG_LAYOUT" = run ]; then
PUB_PATH='plugins/ff-dev-toolkit/skills/x/SKILL.md'
FRAG_PATH='changelog.d/1913.fixed.sample.md'

stage_file() { # <repo> <path>
  mkdir -p "$1/$(dirname "$2")"
  printf 'x\n' >> "$1/$2"
  git -C "$1" add "$2"
}

build_pub_repo seed-pub >/dev/null
new_pub_repo() {
  if [ "${2:-ok}" = ok ]; then copy_fixture seed-pub "$1"; else build_pub_repo "$@"; fi
}

# ---- F1: 公開対象の変更 + 断片なし → rc=1 ------------------------------------------------
R="$(new_pub_repo f1)"
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "公開対象を変更したのに changelog.d/ 断片がありません: ${PUB_PATH}（公開対象 1 件）" ]; then
  ok "F1. 公開対象を変更し断片が無ければ rc=1 で先頭パスを名指しする"
else
  bad "F1. 断片欠落の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

stage_file "$R" 'plugins/ff-dev-toolkit/scripts/y.sh'
run_frag "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "公開対象を変更したのに changelog.d/ 断片がありません: plugins/ff-dev-toolkit/scripts/y.sh（公開対象 2 件）" ]; then
  ok "F1c. 公開対象 2 件なら件数を 2 と報告する（先頭は git の並び順）"
else
  bad "F1c. 件数の報告が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F1b: 公開ファイルの削除だけでも公開面の変更として数える ----------------------------------------
R1B="$(new_pub_repo f1b)"
stage_file "$R1B" "$PUB_PATH"
git -C "$R1B" commit -q -m add-pub
git -C "$R1B" update-ref refs/remotes/origin/develop HEAD
git -C "$R1B" rm -q "$PUB_PATH"
run_frag "$R1B"
if [ "$RC" -eq 1 ] && [ "$OUT" = "公開対象を変更したのに changelog.d/ 断片がありません: ${PUB_PATH}（公開対象 1 件）" ]; then
  ok "F1b. 公開ファイルの削除だけでも rc=1（削除も公開面の変更）"
else
  bad "F1b. 公開ファイル削除の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F2: 同じ変更 + staged の断片 → ok ----------------------------------------------------
stage_file "$R" "$FRAG_PATH"
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ]; then
  ok "F2. 断片を staged に足すと rc=0（ok 1）"
else
  bad "F2. 断片ありの判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F3: 同じ PR の前の commit で足した断片も数える --------------------------------------------
git -C "$R" commit -q -m first
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ]; then
  ok "F3. 前の commit で足した断片（merge-base 以降の追加）も数え、2 コミット目を赤にしない"
else
  bad "F3. branch 上の断片の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F4: base に既に在る断片（他 PR の未消費断片）は数えない -------------------------------------
R="$(new_pub_repo f4)"
stage_file "$R" 'changelog.d/1.fixed.other-pr.md'
git -C "$R" commit -q -m other-pr
git -C "$R" update-ref refs/remotes/origin/develop HEAD
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F4. base に既に在る他 PR の断片は数えない（rc=1）"
else
  bad "F4. base 側の断片の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F4b: 比較 base は既定ブランチの先端ではなく merge-base -------------------------------------------
# 分岐点に在った断片を既定ブランチが後から消費（削除）しても、branch 側の古い断片を「追加」と数えない
R="$(new_pub_repo f4b)"
stage_file "$R" 'changelog.d/1.fixed.old.md'
git -C "$R" commit -q -m old-fragment
git -C "$R" update-ref refs/remotes/origin/develop HEAD
git -C "$R" checkout -q -b feature
git -C "$R" checkout -q --detach refs/remotes/origin/develop
git -C "$R" rm -q changelog.d/1.fixed.old.md
git -C "$R" commit -q -m consume
git -C "$R" update-ref refs/remotes/origin/develop HEAD
git -C "$R" checkout -q feature
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F4b. 既定ブランチが分岐点以降に消費した断片を branch 側の追加と数えない（base = merge-base）"
else
  bad "F4b. 比較 base の取り方が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F4c: base に在る他 PR の断片を修正（M）しても数えない ------------------------------------------
R="$(new_pub_repo f4c)"
stage_file "$R" 'changelog.d/1.fixed.other-pr.md'
git -C "$R" commit -q -m other-pr
git -C "$R" update-ref refs/remotes/origin/develop HEAD
stage_file "$R" 'changelog.d/1.fixed.other-pr.md'
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F4c. base に在る他 PR の断片の修正（M）は自分の断片として数えない"
else
  bad "F4c. 既存断片の修正の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F4d: 既定ブランチの先端に在る断片は数えない（cherry-pick 等で同じ断片を持つ回）----------------------
R="$(new_pub_repo f4d)"
git -C "$R" checkout -q -b feature
git -C "$R" checkout -q --detach refs/remotes/origin/develop
stage_file "$R" 'changelog.d/1.fixed.landed.md'
git -C "$R" commit -q -m landed
git -C "$R" update-ref refs/remotes/origin/develop HEAD
git -C "$R" checkout -q feature
stage_file "$R" 'changelog.d/1.fixed.landed.md'
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F4d. 既定ブランチの先端に既に在る断片は他 PR のものとして数えない"
else
  bad "F4d. 先端に在る断片の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F5: 公開対象外だけ → none --------------------------------------------------------------
R="$(new_pub_repo f5)"
stage_file "$R" 'docs/foo.md'
stage_file "$R" 'scripts/other.sh'
stage_file "$R" 'plugins/other-plugin/skills/y/SKILL.md'
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: none" ]; then
  ok "F5. staged に公開対象が無ければ none（ok とは報告しない）"
else
  bad "F5. 公開対象外だけの判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F6: 一覧の 2 本目の prefix（oss/ff-dev-toolkit）も公開対象として数える ---------------------------
R="$(new_pub_repo f6)"
stage_file "$R" 'oss/ff-dev-toolkit/docs/guide.md'
run_frag "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "公開対象を変更したのに changelog.d/ 断片がありません: oss/ff-dev-toolkit/docs/guide.md（公開対象 1 件）" ]; then
  ok "F6. --list-targets の 2 本目の prefix も公開対象として数える（手書き一覧を持たない）"
else
  bad "F6. 2 本目の prefix の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F7: 公開対象一覧の真実源が無い・失敗・空 → rc=2 ------------------------------------------
for mode in absent fail empty; do
  R="$(new_pub_repo "f7-${mode}" "$mode")"
  stage_file "$R" "$PUB_PATH"
  run_frag "$R"
  case "$ERR" in
    *"断片未検査: "*) err_hit=1 ;;
    *) err_hit=0 ;;
  esac
  if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
    ok "F7-${mode}. 公開対象一覧を取れない回（${mode}）は rc=2 で「断片未検査」と明示する"
  else
    bad "F7-${mode}. 公開対象一覧の取得不能の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
  fi
done

# ---- F9: 比較 base を解決できない ------------------------------------------------------------
R="$(new_pub_repo f9)"
git -C "$R" symbolic-ref --delete refs/remotes/origin/HEAD
stage_file "$R" "$PUB_PATH"
run_frag "$R"
case "$ERR" in
  *"断片未検査: origin/HEAD を解決できず比較 base が無く"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
  ok "F9a. 比較 base を解決できず staged にも断片が無ければ rc=2（違反と言い切らない）"
else
  bad "F9a. base 不明の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
stage_file "$R" "$FRAG_PATH"
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ]; then
  if has_text "$ERR" 'WARN changelog-fragment:'; then bad "F9b. base不明を後続WARNにした"; fi
  ok "F9b. 比較 base が無くても staged の断片は数える"
else
  bad "F9b. base 不明時の staged 断片の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F10: リリース準備（断片の消費）------------------------------------------------------------
R="$(new_pub_repo f10)"
stage_file "$R" "$FRAG_PATH"
git -C "$R" commit -q -m add-fragment
git -C "$R" update-ref refs/remotes/origin/develop HEAD
git -C "$R" rm -q "$FRAG_PATH"
stage_file "$R" 'oss/ff-dev-toolkit/CHANGELOG.md'
stage_file "$R" 'plugins/ff-dev-toolkit/.claude-plugin/plugin.json'
stage_file "$R" 'plugins/ff-dev-toolkit/.codex-plugin/plugin.json'
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: consumed 1" ]; then
  if has_text "$ERR" 'WARN changelog-fragment:'; then bad "F10a. 断片消費を後続WARNにした"; fi
  ok "F10a. 断片の削除 + 公開 CHANGELOG の更新（リリース準備）は consumed として対象外"
else
  bad "F10a. 断片消費の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
git -C "$R" reset -q -- oss/ff-dev-toolkit/CHANGELOG.md
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F10b. 公開 CHANGELOG を伴わない断片削除は消費と扱わない（rc=1）"
else
  bad "F10b. CHANGELOG 無しの断片削除の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

R="$(new_pub_repo f10c)"
stage_file "$R" 'oss/ff-dev-toolkit/CHANGELOG.md'
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "公開対象を変更したのに changelog.d/ 断片がありません: ${PUB_PATH}（公開対象 1 件）" ]; then
  ok "F10c. 断片を削除しない回は公開 CHANGELOG があっても消費と扱わない（rc=1）"
else
  bad "F10c. 断片削除なしの扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
R="$(new_pub_repo f10d)"
stage_file "$R" "$FRAG_PATH"
git -C "$R" commit -q -m add-fragment
git -C "$R" update-ref refs/remotes/origin/develop HEAD
git -C "$R" rm -q "$FRAG_PATH"
stage_file "$R" 'oss/ff-dev-toolkit/CHANGELOG.md'
stage_file "$R" 'plugins/ff-dev-toolkit/.claude-plugin/plugin.json'
stage_file "$R" "$PUB_PATH"
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F10d. 消費に準備対象外の公開変更が混ざれば消費と扱わない（rc=1）"
else
  bad "F10d. 消費への混入の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

R="$(new_pub_repo f10e)"
stage_file "$R" 'oss/ff-dev-toolkit/CHANGELOG.md'
stage_file "$R" 'plugins/ff-dev-toolkit/.claude-plugin/plugin.json'
run_frag "$R"
if [ "$RC" -eq 1 ] && [ "$OUT" = "公開対象を変更したのに changelog.d/ 断片がありません: plugins/ff-dev-toolkit/.claude-plugin/plugin.json（公開対象 1 件）" ]; then
  ok "F10e. 断片を 1 件も消費しない準備対象（plugin.json）+ 公開 CHANGELOG は消費と扱わない（rc=1）"
else
  bad "F10e. 消費 0 件の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F14: 同期手順 R が断片を要求しないパス（META_ALLOWLIST・公開 CHANGELOG の footer 追従）--------------
R="$(new_pub_repo f14a)"
stage_file "$R" 'oss/ff-dev-toolkit/README.md'
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: none" ]; then
  ok "F14a. check-release-required.sh の META_ALLOWLIST（公開 README）だけなら none"
else
  bad "F14a. META_ALLOWLIST の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
R="$(new_pub_repo f14b)"
stage_file "$R" 'oss/ff-dev-toolkit/CHANGELOG.md'
run_frag "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: none" ]; then
  ok "F14b. 公開 CHANGELOG だけ（footer 追従）なら none"
else
  bad "F14b. 公開 CHANGELOG だけの扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
R="$(new_pub_repo f14c)"
rm "$R/scripts/check-release-required.sh"
git -C "$R" add -A
stage_file "$R" 'oss/ff-dev-toolkit/README.md'
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F14c. META_ALLOWLIST の真実源を読めなければ除外しない（厳しい側に倒す）"
else
  bad "F14c. 真実源不在の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F11: README.md・下位ディレクトリは断片として数えない ------------------------------------------
R="$(new_pub_repo f11)"
# README.md を base から外し、PR 側で**追加（A）**する形にする（修正 M では数え方の針にならない）
git -C "$R" rm -q changelog.d/README.md
git -C "$R" commit -q -m drop-readme
git -C "$R" update-ref refs/remotes/origin/develop HEAD
stage_file "$R" "$PUB_PATH"
stage_file "$R" 'changelog.d/README.md'
stage_file "$R" 'changelog.d/sub/1913.fixed.nested.md'
run_frag "$R"
if [ "$RC" -eq 1 ]; then
  ok "F11. changelog.d/README.md と下位ディレクトリの .md は断片として数えない"
else
  bad "F11. 断片の数え方が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F12: リポジトリ外 / diff.relative 下のサブディレクトリ ------------------------------------------
RC=0
OUT="$(GIT_CEILING_DIRECTORIES="$TMP" changelog_fragment_scan "$TMP/not-a-repo" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
case "$ERR" in
  *"断片未検査: git リポジトリとして読めません"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
  ok "F12a. リポジトリでなければ rc=2 で「断片未検査」と明示する"
else
  bad "F12a. リポジトリ外の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
R="$(new_pub_repo f12)"
stage_file "$R" "$PUB_PATH"
mkdir -p "$R/docs"
git -C "$R" config --local diff.relative true
run_frag "$R/docs"
if [ "$RC" -eq 1 ]; then
  ok "F12b. diff.relative=true でサブディレクトリから呼んでも全パスを見る"
else
  bad "F12b. diff.relative 下の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F13: git diff が失敗する（PATH 先頭の stub）→ rc=2 ---------------------------------------------
R="$(new_pub_repo f13)"
stage_file "$R" "$PUB_PATH"
RC=0
OUT="$(PATH="$TMP/stub-fail:$PATH" changelog_fragment_scan "$R" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
case "$ERR" in
  *"断片未検査: 公開対象の staged パスを取得できません"*) err_hit=1 ;;
  *) err_hit=0 ;;
esac
if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
  ok "F13. git diff が失敗したら rc=2 で「断片未検査」と明示する（none の緑へ倒さない）"
else
  bad "F13. 判定材料の取得失敗の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- F13b / F13c: 断片削除・断片追加の取得だけが失敗する ------------------------------------------------
write_filter_stub() { # <dir> <失敗させる --diff-filter の値>
  mkdir -p "$1"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'for a in "$@"; do\n'
    printf '  if [ "$a" = "--diff-filter=%s" ]; then echo "fatal: stub" >&2; exit 128; fi\n' "$2"
    printf 'done\n'
    printf 'exec "%s" "$@"\n' "$REAL_GIT"
  } > "$1/git"
  chmod 755 "$1/git"
}
write_filter_stub "$TMP/stub-fail-d" D
write_filter_stub "$TMP/stub-fail-a" A
for pair in "D:staged の断片削除を取得できません:stub-fail-d" "A:追加した断片を取得できません:stub-fail-a"; do
  label="${pair%%:*}"; rest="${pair#*:}"; want="${rest%%:*}"; stub="${rest#*:}"
  RC=0
  OUT="$(PATH="$TMP/${stub}:$PATH" changelog_fragment_scan "$R" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
  case "$ERR" in
    *"断片未検査: ${want}"*) err_hit=1 ;;
    *) err_hit=0 ;;
  esac
  if [ "$RC" -eq 2 ] && [ "$err_hit" -eq 1 ] && [ -z "$OUT" ]; then
    ok "F13-${label}. --diff-filter=${label} の取得失敗も rc=2 で「断片未検査」（断片 0 件の違反へ倒さない）"
  else
    bad "F13-${label}. --diff-filter=${label} の取得失敗の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
  fi
done

# =============================================================================
# 断片の帰属照合（手順 6。Issue `#2127` / OBS-221）
# =============================================================================
# 公開リポジトリの fixture（公開 layout: plugins/ff-dev-toolkit/ 配下）。v0.10.0 が最新で、
# skills/x/SKILL.md・scripts/y.sh の内容は SSOT fixture の base と同一。v0.9.0 と v0.11.0-rc1 は
# SKILL.md の内容が違う（文字列順の sort・SemVer 以外のタグを拾う変異で A1 が緑へ倒れる）。
ATTR_SKILL='plugins/ff-dev-toolkit/skills/x/SKILL.md'
ATTR_Y='plugins/ff-dev-toolkit/scripts/y.sh'
ATTR_FRAG='changelog.d/2127.fixed.attr.md'
PUBSRC="$TMP/pubsrc"
ff_git_fixture_init "$PUBSRC" >/dev/null || { echo "✗ 公開 fixture を初期化できません: $PUBSRC" >&2; exit 1; }
mkdir -p "$PUBSRC/plugins/ff-dev-toolkit/skills/x" "$PUBSRC/plugins/ff-dev-toolkit/scripts"
printf 'old skill\n' > "$PUBSRC/$ATTR_SKILL"
printf 'y v1\n' > "$PUBSRC/$ATTR_Y"
git -C "$PUBSRC" add -A && git -C "$PUBSRC" commit -q -m v0.9.0 && git -C "$PUBSRC" tag v0.9.0
printf 'skill v1\n' > "$PUBSRC/$ATTR_SKILL"
git -C "$PUBSRC" add -A && git -C "$PUBSRC" commit -q -m v0.10.0 && git -C "$PUBSRC" tag v0.10.0
printf 'skill rc\n' > "$PUBSRC/$ATTR_SKILL"
git -C "$PUBSRC" add -A && git -C "$PUBSRC" commit -q -m rc && git -C "$PUBSRC" tag v0.11.0-rc1
PUB_URL="file://$PUBSRC"
# タグはあるが SemVer が 1 つも無い公開リポジトリ
PUBSRC_NOTAG="$TMP/pubsrc-notag"
ff_git_fixture_init "$PUBSRC_NOTAG" >/dev/null || { echo "✗ 公開 fixture を初期化できません: $PUBSRC_NOTAG" >&2; exit 1; }
: > "$PUBSRC_NOTAG/README.md"
git -C "$PUBSRC_NOTAG" add -A && git -C "$PUBSRC_NOTAG" commit -q -m init && git -C "$PUBSRC_NOTAG" tag release-1

# new_attr_repo <name> → base に公開 fixture と同一内容の SKILL.md / y.sh を持つ SSOT fixture
new_attr_repo() {
  local dir
  dir="$(new_pub_repo "$1")"
  mkdir -p "$dir/plugins/ff-dev-toolkit/skills/x"
  printf 'skill v1\n' > "$dir/$ATTR_SKILL"
  printf 'y v1\n' > "$dir/$ATTR_Y"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m same-as-public
  git -C "$dir" update-ref refs/remotes/origin/develop HEAD
  printf '%s' "$dir"
}

# run_attr <clone> <url> <repo> — 公開側の取得元を指定して changelog_fragment_scan を呼ぶ
run_attr() {
  RC=0
  OUT="$(FF_RELEASE_CHECK_PUBLIC="$1" FF_RELEASE_CHECK_PUBLIC_URL="$2" changelog_fragment_scan "$3" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
}

ATTR_HIT="ATTRIBUTION_PATH=skills/x/SKILL.md -> ${ATTR_SKILL} (v0.10.0 と同一 object)"
ATTR_NAME="✗ ${ATTR_FRAG}: 前版 v0.10.0 と同一内容の path を backtick で参照している"

# ---- A1: 変えていない公開ファイルを参照する断片（clone 無し → 公開リポジトリ）→ rc=1 ----------------
R="$(new_attr_repo a1)"
stage_file "$R" "$ATTR_Y"
printf -- '- `skills/x/SKILL.md` の挙動を直した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT" && has_text "$OUT" "$ATTR_NAME"; then
  ok "A1. 変えていない path を参照する断片は rc=1 で断片名と path を名指しする（公開リポジトリの最新 SemVer タグ v0.10.0 と照合）"
else
  bad "A1. 帰属違反の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A1b: 公開側 clone が在ればそれを使う（公開リポジトリへ出ない）------------------------------------
git clone -q "$PUBSRC" "$TMP/pub-clone" 2>/dev/null
run_attr "$TMP/pub-clone" "file://$TMP/no-public-remote" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT" && has_text "$OUT" "$ATTR_NAME"; then
  ok "A1b. 公開側 clone が在れば clone の最新タグと照合する（公開リポジトリが引けなくても判定する）"
else
  bad "A1b. clone 経由の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A1c: clone に SemVer タグが無ければ公開リポジトリへ倒す ---------------------------------------
git clone -q "$PUBSRC_NOTAG" "$TMP/notag-clone" 2>/dev/null
run_attr "$TMP/notag-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT"; then
  ok "A1c. clone に SemVer タグが無ければ公開リポジトリの最新タグで判定する"
else
  bad "A1c. タグの無い clone の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A7: 判定は index（commit される内容）で行う --------------------------------------------------
printf -- '- 役割名だけで書いた\n' > "$R/$ATTR_FRAG"   # 作業ツリーだけ直して stage しない
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT"; then
  ok "A7. 作業ツリーだけ直して stage しない断片は index の内容で判定する（rc=1）"
else
  bad "A7. index 側の判定が違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A3: clone も公開リポジトリも引けない → rc=2（違反なしと報告しない）------------------------------
printf -- '- `skills/x/SKILL.md` の挙動を直した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/no-public-clone" "file://$TMP/no-public-remote" "$R"
if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && has_text "$ERR" "断片未検査: 帰属照合の公開タグを引けません"; then
  ok "A3. 公開側 clone も公開リポジトリも引けなければ rc=2 で「断片未検査」（ok を出さない）"
else
  bad "A3. 公開タグ取得失敗の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A4: 公開リポジトリに SemVer タグが無い → rc=2 ------------------------------------------------
run_attr "$TMP/no-public-clone" "file://$PUBSRC_NOTAG" "$R"
if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && has_text "$ERR" "SemVer タグがありません"; then
  ok "A4. 公開リポジトリに SemVer タグが無ければ rc=2 で「断片未検査」"
else
  bad "A4. SemVer タグ不在の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A2: 今回 staged で変えた path を参照する断片 → ok -------------------------------------------
R="$(new_attr_repo a2)"
stage_file "$R" "$ATTR_Y"
printf -- '- `scripts/y.sh` の挙動を直した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ] && has_text "$ERR" "帰属検査: 断片 1 件を 公開リポジトリ ${PUB_URL} の v0.10.0 と照合（違反なし）"; then
  ok "A2. staged で変えた path を参照する断片は緑（照合した相手を stderr に出す）"
else
  bad "A2. 変えた path の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A2b: 同じ PR の前の commit で変えた path も変更済みとして扱う ----------------------------------
git -C "$R" commit -q -m change-y
stage_file "$R" "$PUB_PATH"
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ]; then
  ok "A2b. 前の commit で変えた path を参照する断片も緑（HEAD の object がタグと違う）"
else
  bad "A2b. 前の commit で変えた path の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A6: path 形の参照が無い断片は公開タグを引かない -------------------------------------------------
R="$(new_attr_repo a6)"
stage_file "$R" "$ATTR_Y"
printf -- '- 断片の帰属照合を commit 前へ移した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/no-public-clone" "file://$TMP/no-public-remote" "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ] && has_text "$ERR" "path 形の参照なし"; then
  ok "A6. path 形の参照が無い断片は公開タグを引かずに緑（取得元が無くても止めない）"
else
  bad "A6. path 形の参照なしの扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A9: 他 PR の未消費断片（base に在る）は照合しない -----------------------------------------------
R="$(new_attr_repo a9)"
printf -- '- `skills/x/SKILL.md` の挙動を直した\n' > "$R/changelog.d/9999.fixed.other.md"
git -C "$R" add -A
git -C "$R" commit -q -m other-pr-fragment
git -C "$R" update-ref refs/remotes/origin/develop HEAD
stage_file "$R" "$ATTR_Y"
printf -- '- `scripts/y.sh` の挙動を直した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 0 ] && [ "$OUT" = "changelog-fragment: ok 1" ]; then
  ok "A9. base に在る他 PR の断片は照合しない（この PR の断片だけを見る）"
else
  bad "A9. 他 PR の断片の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A5: 判定 helper が無い → rc=2 -----------------------------------------------------------
R="$(new_attr_repo a5)"
git -C "$R" rm -q plugins/ff-dev-toolkit/scripts/lib/changelog-attribution-functions.sh
git -C "$R" commit -q -m drop-lib
git -C "$R" update-ref refs/remotes/origin/develop HEAD
stage_file "$R" "$ATTR_Y"
printf -- '- 断片の帰属照合を commit 前へ移した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && has_text "$ERR" "断片未検査: 帰属照合の判定 helper を読めません"; then
  ok "A5. 帰属照合の判定 helper が無ければ rc=2 で「断片未検査」（照合を飛ばした緑にしない）"
else
  bad "A5. helper 不在の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A3b: タグの無い clone が在り公開リポジトリへ届かない → rc=2、clone は「無い」ではなく「タグが無い」と書く --
R="$(new_attr_repo a3b)"
stage_file "$R" "$ATTR_Y"
printf -- '- `skills/x/SKILL.md` の挙動を直した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/notag-clone" "file://$TMP/no-public-remote" "$R"
if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && has_text "$ERR" "SemVer タグが無く"; then
  ok "A3b. タグの無い clone + 公開リポジトリ不達は rc=2 で、clone の状態（タグが無い）を正しく名指しする"
else
  bad "A3b. タグの無い clone + 不達の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A10: 参照先を作業ツリーだけで変えて stage しない → 変更済みとしない（rc=1）--------------------------
printf 'y edited\n' >> "$R/$ATTR_Y"   # y.sh は stage 済みの変更あり。SKILL.md を作業ツリーだけで変える
printf 'skill wt only\n' >> "$R/$ATTR_SKILL"
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT"; then
  ok "A10. 参照先の作業ツリーだけの編集は commit に入らないので変更済みとしない（rc=1）"
else
  bad "A10. 未 stage の参照先の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A11: 古い clone（最新タグを持たない）は使わず公開リポジトリの最新タグで照合する ---------------------------
git clone -q "$PUBSRC" "$TMP/stale-clone" 2>/dev/null
git -C "$TMP/stale-clone" tag -d v0.10.0 v0.11.0-rc1 >/dev/null
R="$(new_attr_repo a11)"
stage_file "$R" "$ATTR_Y"
printf -- '- `skills/x/SKILL.md` の挙動を直した\n' > "$R/$ATTR_FRAG"
git -C "$R" add "$ATTR_FRAG"
run_attr "$TMP/stale-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT"; then
  ok "A11. 最新タグを持たない古い clone では照合せず、公開リポジトリの最新タグ v0.10.0 で判定する"
else
  bad "A11. 古い clone の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A12〜A14: 取得・読み取り・判定の途中失敗 → rc=2（PATH 先頭の git stub）----------------------------------
write_word_stub() { # <dir> <失敗させるサブコマンド>
  mkdir -p "$1"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'for a in "$@"; do\n'
    printf '  if [ "$a" = "%s" ]; then echo "fatal: stub %s" >&2; exit 128; fi\n' "$2" "$2"
    printf 'done\n'
    printf 'exec "%s" "$@"\n' "$REAL_GIT"
  } > "$1/git"
  chmod 755 "$1/git"
}
write_word_stub "$TMP/stub-fetch" fetch
write_word_stub "$TMP/stub-show" show
write_word_stub "$TMP/stub-lstree" ls-tree
for spec in "A12:stub-fetch:公開タグ v0.10.0 を取得できません:タグの fetch が失敗した" \
            "A13:stub-show:断片の staged 内容を読めません:断片の staged 内容を読めなかった" \
            "A14:stub-lstree:の帰属を判定できません:判定 helper が判定不能を返した"; do
  label="${spec%%:*}"; rest="${spec#*:}"; stub="${rest%%:*}"; rest="${rest#*:}"; want="${rest%%:*}"; what="${rest#*:}"
  RC=0
  OUT="$(PATH="$TMP/${stub}:$PATH" FF_RELEASE_CHECK_PUBLIC="$TMP/no-public-clone" FF_RELEASE_CHECK_PUBLIC_URL="$PUB_URL" changelog_fragment_scan "$R" 2>"$TMP/err")" || RC=$?
  ERR="$(cat "$TMP/err")"
  if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && has_text "$ERR" "断片未検査: " && has_text "$ERR" "$want"; then
    ok "${label}. ${what}ら rc=2 で「断片未検査」（ok を出さない）"
  else
    bad "${label}. ${what}回の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
  fi
done

# ---- A16: 参照先の staged 変更の有無（git diff --cached --quiet）を判定できない → rc=2 ------------------------
mkdir -p "$TMP/stub-cached-quiet"
{
  printf '#!/usr/bin/env bash\n'
  printf 'd=0; q=0\n'
  printf 'for a in "$@"; do [ "$a" = diff ] && d=1; [ "$a" = --quiet ] && q=1; done\n'
  printf 'if [ "$d" = 1 ] && [ "$q" = 1 ]; then echo "fatal: stub diff --quiet" >&2; exit 128; fi\n'
  printf 'exec "%s" "$@"\n' "$REAL_GIT"
} > "$TMP/stub-cached-quiet/git"
chmod 755 "$TMP/stub-cached-quiet/git"
RC=0
OUT="$(PATH="$TMP/stub-cached-quiet:$PATH" FF_RELEASE_CHECK_PUBLIC="$TMP/no-public-clone" FF_RELEASE_CHECK_PUBLIC_URL="$PUB_URL" changelog_fragment_scan "$R" 2>"$TMP/err")" || RC=$?
ERR="$(cat "$TMP/err")"
if [ "$RC" -eq 2 ] && [ -z "$OUT" ] && has_text "$ERR" "staged 変更の有無を判定できない"; then
  ok "A16. 参照先の staged 変更の有無を判定できなければ rc=2（変更済み扱いの緑へ倒さない）"
else
  bad "A16. staged 変更判定の失敗の扱いが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi

# ---- A15: 断片 2 件のうち 2 件目だけが違反 → 2 件目だけを名指しする（本文と断片名の対応）-----------------------
R="$(new_attr_repo a15)"
stage_file "$R" "$ATTR_Y"
printf -- '- `scripts/y.sh` の挙動を直した\n' > "$R/changelog.d/2127.fixed.aaa.md"
printf -- '- `skills/x/SKILL.md` の挙動を直した\n' > "$R/changelog.d/2127.fixed.zzz.md"
git -C "$R" add changelog.d
run_attr "$TMP/no-public-clone" "$PUB_URL" "$R"
if [ "$RC" -eq 1 ] && has_line "$OUT" "$ATTR_HIT" && has_text "$OUT" "✗ changelog.d/2127.fixed.zzz.md: " \
  && ! has_text "$OUT" "changelog.d/2127.fixed.aaa.md"; then
  ok "A15. 断片が複数でも違反した断片だけを名指しする（本文と断片名の対応が崩れない）"
else
  bad "A15. 複数断片の名指しが違います（rc=${RC} / out=${OUT} / err=${ERR}）"
fi
FRAG_RAN=1
FRAGMENT_RECHECK_CASES_REACHED=0
# shellcheck source=fragment-recheck-cases.sh
. "$SCRIPT_DIR/fragment-recheck-cases.sh"
run_fragment_recheck_cases
if [ "$FRAGMENT_RECHECK_CASES_REACHED" -ne 1 ]; then bad "断片読み直しcaseが末尾へ到達していません"; fi
fi

# scripts/ が在るのに F 系を最後まで走らせなかった回は赤（skip 条件の取り違えを緑にしない）
if [ -d "$REPO_SCRIPTS" ] && [ "$FRAG_RAN" -ne 1 ]; then
  bad "F-ran. ${REPO_SCRIPTS} が在るのに changelog 断片検査（F 系）が最後まで実行されていません"
fi

echo
SKILL_BYTE_CASES_REACHED=0
# shellcheck source=skill-byte-cases.sh
. "$SCRIPT_DIR/skill-byte-cases.sh"
run_skill_byte_cases
if [ "$SKILL_BYTE_CASES_REACHED" -ne 1 ]; then bad "SKILL容量caseが末尾へ到達していません"; fi

echo
SKIP_LINE_CASES_REACHED=0
# shellcheck source=skip-line-cases.sh
. "$SCRIPT_DIR/skip-line-cases.sh"
run_skip_line_cases
if [ "$SKIP_LINE_CASES_REACHED" -ne 1 ]; then bad "skip理由行caseが末尾へ到達していません"; fi

echo
echo "== /pre-commit-check 固定表の一括判定（precommit_suites_scan） =="
PRECOMMIT_SUITES_CASES_REACHED=0
# shellcheck source=precommit-suites-cases.sh
. "$SCRIPT_DIR/precommit-suites-cases.sh"
run_precommit_suites_cases
if [ "$PRECOMMIT_SUITES_CASES_REACHED" -ne 1 ]; then bad "固定表の一括判定caseが末尾へ到達していません"; fi

echo "precommit-exec-bit: passed=${PASS} failed=${FAIL}"
FF_REACHED_END=1
[ "$FAIL" -eq 0 ]
