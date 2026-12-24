#!/usr/bin/env bash
# 空振り検出: cases の読み込み（tests/lib/suite-cases.sh。Issue `#2697`）は、一覧の source 行を消す・最終行を切る・ファイルを消す・完了印だけの空ファイルにする各変異が、隔離コピーで rc=1 と狙いの診断になる（2026-11-08 macOS / Bash 3.2 実測）。
# 空振り検出: 保護パターンの検証と案内（42.3b / 46.4b）は修正前の版で 6 件赤。サマリーからの呼び出しを消す変異は 5 件、未設定でも名指しする変異は 1 件、リモートの一覧を見ない変異は 2 件が赤になる。案内の組み立ては、一致したパターンを落として既定の形へ固定する変異が 3 件、一致しないパターンを引き継ぐ変異と release/* を補わない変異が各 2 件で赤（2026-12-23 macOS、/bin/bash 3.2 で実測）。
#
# merge-cleanup.sh の破壊的経路の回帰テスト。
# 空振り検出: detached linked caller の判定を除いた mutant は独立 fixture の dry-run 検査で赤になる。
# 空振り検出: --detach-base-worktree の判定を常に真にした mutant（オプトインなしで base 保持 worktree を退避する）は、独立 fixture main-caller.sh の dry-run 検査で赤になる（2026-12-16 Linux 実測、Issue `#3244`）。
# 空振り検出: 対象ブランチでの絞り込みを外すと、独立 fixture の dry-run が別のマージ済み worktree を保全しないため赤になる。
# 空振り検出: agent branch専用fixtureが削除処理の欠落・祖先判定欠落・worktree判定欠落・remote判定欠落を赤にする。
# 空振り検出: gone ancestor専用fixture（gone-ancestor.sh）が、祖先削除の欠落（no-ancestor）・取得不能/3値判定の祖先誤認（fetch-fail-as-ancestor）・複数同名PR緩和（allow-multi-pr）・dry-run本体リポジトリ汚染（dry-pollutes-repo）の各変異を赤にする（2026-11-18 macOS / Bash 3.2 実測）。
# 空振り検出: GraphQL 403 時 REST フォールバック専用 fixture（graphql-rest.sh）が、フォールバック無効化（no-fallback）・head.repo=null の false 化（head-repo-null-false）・open PR 一覧上限打ち切りの素通し（open-list-truncate-ok）・merged PR 一覧要求件数未満打ち切りの素通し（merged-list-truncate-ok）・open ガード空化（open-guard-empty）の 5 変異を赤にする（2026-11-25 macOS / Bash 3.2 実測）。
# 空振り検出: 応答しないサーバー専用 fixture（network-stall.sh）が、上限を付けない（no-limit。40 秒の期限で打ち切り）・上限を付ける呼び出しの欠落（no-call）・フックの中の別のリポジトリの core.sshCommand に勝つ（hook-leak）・失敗後に測り直さない（no-recheck）・残っているのに無いと読む（remaining-as-missing）・測れない回を無いと読む（unknown-as-missing）・push 先が別でも取得元を測る（split-as-missing）・push の後に push 先を読む（url-after-push）・先頭の push 先の OID だけを見る（first-oid-only）の 9 変異を、それぞれ狙いの理由で赤にする。修正前の版は「止まり続けた」で赤。書き換えが 1 箇所に当たらない変異、python3 の不在、途中で死んだ回も赤（2026-12-24 macOS、/bin/bash 3.2 で実測、Issue `#3333`）。
# 空振り検出: msys の core.longpaths=true を外した mutant は long-paths.sh の呼び出し記録の照合で赤になる。Windows の実機では、深い node_modules の削除が git の「Filename too long」で失敗して赤になる（2026-10-30 実測、Issue `#2479`）。
# 空振り検出: msys で ignored のリンクを外す工程を除いた mutant は、long-paths.sh の「worktree remove の時点のリンク数」が 1 になって赤になる（リンクを数えられない回は印の行で 0 にならない）。Windows の実機では windows-junctions.sh の outside の回が参照先の keep.txt の消失で、pnpm の回が単独でも「Directory not empty」で赤になる。残ったリンクの確認を除いた mutant は long-paths.sh の hidden-untracked の回が赤にする。ジャンクションを作れない回と、登録の照合が実行前に当たらない回も赤（2026-10-31 実測、Issue `#2557`）。
# 空振り検出: 入口の「ファイルが無い」分岐を外した写しを与えると、「構成ファイルを読めない入口が削除前に止まっていない（mode=missing）」の 1 件だけが赤になる（2026-10-21 実測。成功は残り全部。判定は exit 1 のまま、針「がありません」が外れ、次の分岐の「が 0 バイトです」になる。削除へは進まない）。
# 空振り検出: merge-cleanup-local.sh の WT_MERGED_MATCH != 1 ガードを `if false; then` に無効化した変異では、46.3 / 46.3b / 46.8 / 46.11a (GUARDS_OK=0) / 46.11b (先祖 OID 不一致) / 46.11c (mutant 対照) の 6 件が失敗し rc=1 になる（2026-11-14 macOS 実測、`#2791`）。
# 空振り検出: 未追跡計画書ガード案内（32.13a〜32.13h、Issue `#3034`）は、計画書のみ（空白・日本語名・core.quotePath=true・status.showUntrackedFiles=no 含む）・検出パス限定除外による Step 3 保護・単引用符含む既存除外値の安全引用・外ファイル / 非 .md / サブディレクトリ / `.md` 単体 / staged / stderr 警告の fail-closed を固定し、`guarded_status_untracked_plans_only` を常時偽にする変異写し（32.13h）で 2 択が消えることを本 suite 内で常時実測する（2026-11-27 macOS 実測）。
# 空振り検出: Step 5 の clean の確認を素の `git status --porcelain` へ戻した変異では、43b.1（対象 PR の worktree）と 43b.2（claude agent ロックの worktree）の 2 件が赤になる。設定 no で素の status が未追跡ファイルを出さない前提も同じ run で実測する（2026-12-11 Linux / git 実測、Issue `#3224`）。
# worktree一覧の不在・空・警告とremote照合失敗はfixtureでskip理由と残存を実測する。
#
# 一時 git リポジトリ（bare origin + clone）と mock gh で以下を検証する:
#   1. 対象 PR のリモートブランチが削除される（OID 一致）
#   2. 取り残し: (名前, OID) 一致のマージ済みブランチは削除される
#   3. 取り残し: 名前一致でも OID 不一致（マージ後 push あり）は削除されない
#   3b. (6.22) その OID 不一致の取り残しは、削除が lease に拒まれる前に**取り残し
#       候補一覧そのものへ載らない**（事前照合の検出力。項目 3 だけでは、照合を
#       名前一致へ退化させても lease 拒否が同じ「削除されない」観測を作る）
#   3c. (6.23) 名前と OID を別々のマージ済み PR から借りたブランチも候補にならない
#       （照合が (名前, OID) の**ペア**であり、名前の集合 × OID の集合の独立照合へ
#       退化していないこと。3b の入力では両者を区別できない）
#   4. 取り残し: open PR の head として再利用中は削除されない
#   5. 取り残し: 保護ブランチ（release/*）は照合一致でも削除されない
#   6. dirty worktree 付き [gone] ブランチは保護され、終了コードが 2（PARTIAL）になる
#   7. 未マージの固有コミットを持つ [gone] ブランチ（手動リモート削除由来）は -D されない
#   8. 対象 PR が MERGED でない場合、破壊的処理の前に exit 1 で中断する
#   9. base を保持する別 worktree が dirty なら変更せず exit 1 で中断する
#  10. --detach-base-worktree を付けた回は、base を保持する別 worktree が clean なら
#      worktree と ignored file を残したまま detached へ退避し、呼び出し元が最新 base
#      ブランチへ復帰する
#  10b. (main-caller.sh / Issue 3244) 付けない既定の回は、メインのチェックアウトから
#      起動しても別 worktree の HEAD を動かさず、自分を origin/<base> へ detach して
#      掃除を終え、base へ戻すコマンドを示す（dry-run の予定も同じ）
#  11. 対象 PR のリモートブランチが既に無い場合は、lease 拒否と誤判定しない
#  11b. (6.6b / 公開 ff-dev-toolkit#137) その場合、通常実行でも削除前の照合
#       （ls-remote --exit-code）で止まり、削除 push 自体を実行しない（mock git の
#       push 呼び出し記録で見る。消えた ref への削除 push も pre-push を起動するため）
#  11c. (6.6c) 削除前の照合そのものが失敗したら、push せず「消えた」とも推測せず
#       失敗として記録する（fail-closed）
#  12. 対象 PR のリモートブランチが別 OID で存在する場合は、lease 拒否として保護する
#  13. lease 拒否後の ref 再取得に失敗した場合は、失敗として記録し後続 Step を続行する
#      （照合は match で通し、push の lease 拒否から再取得へ落とす。ref は消さない）
#  14. lease 拒否後の ref が期待 OID のままなら、原因不明として記録し後続 Step を続行する
#  15. ref 再取得が成功し stderr に警告だけ出ても、空の stdout を存在と誤判定しない
#  15b. Step 4 の削除失敗を Step 6 の取り残し掃除が再試行して成功した場合、
#       サマリーの「対象 PR のリモートブランチ」が失敗のまま矛盾しない
#  15c. Step 4 の削除失敗の間にリモートが別 OID へ進んだ場合、Step 6 の再試行は
#       (名前, OID) 照合で弾かれ、更新済みブランチを削除しない
#  15d. Step 4 の失敗後、Step 6 の再試行時点で ref が消えていた場合も、
#       サマリーを失敗のまま残さない（already removed として反映する）
#  15e. Step 6 の再試行も失敗した場合、Step 4 と同一文言の失敗項目を 2 行並べない
#  15f. 削除反映の fetch --prune が失敗しても中断せず、失敗として記録して続行する
#  15g. (6.16) headRefOid が null で返り、取り残し一覧側の OID も null な PR では、
#       lease のアンカーが無いことを名指ししてリモート削除をスキップし（削除は
#       行わない）、PARTIAL で後続 Step を続行する
#  15h. (6.17) headRefOid は null だが取り残し一覧側の OID は正常な PR（混在ケース）
#       では、Step 6 が (名前, OID) 照合で実際に削除し、サマリーを
#       deleted_by_leftover_retry へ更新して「削除未実施」の虚偽行を出さない
#  15i. (6.18) 同じ混在ケースで Step 6 の削除が lease 拒否になった場合、削除しない
#       のは保護なので失敗として数えず、スキップした削除候補として列挙する
#  15j. (6.19) 同じ混在ケースで Step 6 の削除が一般エラーで失敗した場合、失敗行を
#       1 行に束ね（Step 4 スキップ + Step 6 失敗）、二重計上せず ref を残す
#  15k. (6.20) 同じ混在ケースで Step 6 の削除時点に ref が消えていた場合、
#       already_missing_at_leftover_retry へ更新し失敗として数えない
#  15l. (6.21) headRefOid が null で origin に ref も無い場合、実在確認（ls-remote
#       --exit-code）で already_missing と判定し、解消しない PARTIAL を出さない
#
# 上の番号（`15b` / `15g` のような枝番）は本一覧の通し番号で、実行部のインライン
# コメントは `<Step>.<連番>`（`6.11` / `6.16`）を使う別系列である。新しいケースを
# 足すときは、上のように括弧で対応するインライン番号を添えること。
#  16. 削除した worktree のトランスクリプトを、cwd 照合のうえ tar.gz へ回収する
#  17. cwd がこの worktree を指さないものは、名前が一致しても触らない
#  18. cwd を記録した jsonl が無いものは、名前が worktree 由来でも回収しない
#  19. ディレクトリを辿れない場合、読めた分だけで一致と判定せず保護する
#  19b. ファイル単位で読めない場合も同様に保護する（find は成功し grep が失敗する経路）
#  19c. jsonl はあるが cwd を含まない場合は、走査エラーと区別してスキップ扱いにする
#  20. projects 外への symlink は辿らない（リンク先には cwd 一致の中身を置いて検証）
#  21. worktree 外の cwd を併せ持つ履歴も、worktree を指す cwd があれば回収する
#  22. 2 つ目の命名規則（'.'/'_' 保持）のディレクトリも候補に入る
#  23. 保護したものは失敗（PARTIAL）と分けて列挙する
#  24. 無効化の環境変数を尊重し、不正値は黙って無効化せず PARTIAL で報告する
#  25. アーカイブに失敗したら元ディレクトリは残し、書きかけの成果物は残さない
#  26. tar が exit 0 でも中身を検証できなければ元ディレクトリを消さない
#  27. 同名のアーカイブが既にある場合、上書きせず別名で作る（リンク切れの symlink も含む）
#  27b. アーカイブ中に元が変更されたら削除しない（追記分の消失を防ぐ）
#  27c. 未変更ファイルの未来 mtime をアーカイブ中の変更と誤認しない
#  28. アーカイブ先を作れないときは中断し、「対象なし」と矛盾する報告をしない
#  29. CLAUDE_CONFIG_DIR 由来の既定パスでも回収できる（実ユーザーが通る経路）
#  30. 削除しなかった dirty worktree のトランスクリプトには触れない
#  31. 削除 push は SKIP_SIMPLE_GIT_HOOKS=1 を付け、env が無いと拒否する
#      pre-push fixture の下でもリモート削除が完了する
#  31b. (公開 ff-dev-toolkit#137) 削除 push は HUSKY=0 も付け、fixture hook の husky
#       runner 判定（`[ "${HUSKY-}" = "0" ]`）が skip 側になる。静的検査も両 env を要求する
#  32. 未コミット変更ガードのパス除外（FF_MERGE_CLEANUP_IGNORE_PATHS）
#      32.1  除外パスだけが dirty なら Step 1 を通過し、無視した変更を件数と一覧で
#            報告する（パターンは複数指定し、2 要素目も効くことを見る）
#      32.2  除外外の dirty が 1 つでもあれば中断し、中断一覧に除外済みのパスを混ぜない
#      32.3  空要素を含む指定は「ガード無効化」として中断する（空パターンは全体を除外する）
#      32.3b 前後に空白の付いたパターンは何にも一致しないので中断する
#      32.4  先頭 ':' の pathspec magic 直書きは空パターンとして中断する
#      32.4b 中間位置の magic は中断せずリテラル扱いになり、前後の実パターンだけが効く
#      32.4c 全パスに一致するパターンは、ガードが無効化される事実をログへ残す
#      32.5  除外を適用した git status の失敗を「変更なし」とみなさず中断する
#      32.5b 報告用（肯定形 pathspec）の status だけが失敗する経路でも中断する
#      32.5c 除外未設定の素の status が失敗する経路でも中断する（既定運用の経路）
#      32.6  未設定なら現行どおり dirty で中断する
#      32.7  base を保持する別 worktree の dirty が除外パスだけなら、その worktree を動かさず続行し、
#            無視した変更を報告する
#      32.7b base 所有 worktree の除外外 dirty は、除外指定があっても中断する
#      32.7c base 所有 worktree の status が exit 0 でも stderr に警告を出せば中断する
#      32.8  worktree 削除（Step 5）は除外指定の対象外で、dirty な worktree を保護する
#      32.9  一致 0 件のときは「0 件」の空報告ではなく、一致が無い事実を出して中断する
#      32.10 空文字列の指定は未設定と同じ扱いで、空パターンの die にはしない
#      32.11 除外したパスが実際に cleanup を妨げる場合は、git 自身の判定
#            （pull --ff-only の拒否）で中断する（Step 1 を緩めてよい根拠の実測）
#      32.12 作業ブランチ上に除外対象の変更を残したまま実行しても、base への切り替えが
#            変更を持ち越して完走する（実運用の中心経路）
#      32.5e stderr の無い status 失敗でも「詳細不明」の診断を出して中断する
#      32.7d base 所有 worktree のガード status だけが失敗する経路は Step 3 で中断する
#      32.13 (Issue `#3034`) 未追跡の計画書（.claude/plans/*.md）だけで止まるとき（Step 1 / Step 3）は
#            版管理方針と 2 択（commit に含める／検出パス限定の FF_MERGE_CLEANUP_IGNORE_PATHS で除外、
#            ff_shell_quote で安全引用）を名指しし、空白・日本語名・status.showUntrackedFiles=no に対応、
#            外ファイル・非 .md・サブディレクトリ・`.md` 単体・staged・stderr 警告時は従来案内のみとする（変異対照 32.13h 含む）
#      なお guarded_status の正の :(top) pathspec は、現行 git（2.49 実測）では
#      外しても挙動が変わらないため本 suite では回帰検出できない。古いバージョン差に
#      対する防御として実装側コメントに理由を残してある（テスト不在 = 不要ではない）。
#  33. (40.x / Issue 703) MERGED 一覧側の OID が null の [gone] ブランチは
#      「未マージの固有コミットの可能性」と誤帰属せず、照合材料が無いことを名指しして
#      スキップする。null 照合を無効化した mutant を実際に走らせ、旧文言へ退行する
#      （= 本 fixture が mutant を赤にできる）ことまで実測する
#  34. (41.x / Issue 835) マージ済み PR 照合上限は FF_MERGE_CLEANUP_MERGED_PR_LIMIT で
#      設定でき、打ち切りの明示と取得の進捗が出る。既定 1000 は後方互換。不正値は
#      破壊的処理前に中断する
#  35. (42.x / Issue 1056) 保護ブランチのうち release/* は
#      FF_MERGE_CLEANUP_PROTECT_BRANCHES で設定可能（既定は従来どおり保護 = 後方互換）。
#      設定保護による skip は削除コマンド付きで報告し、develop/main/master/staging/* は
#      'none' を指定しても削除されない
#  36. (43.x / Issue 914) マージ済みエージェント worktree（(名前, OID) が MERGED head と
#      一致 + claude agent ロック + untracked は .review-results のみ）は unlock + 削除
#      して PARTIAL にしない。条件が 1 つでも欠ければ従来どおり保護する
#  36b. (43b.x / Issue 3224) status.showUntrackedFiles=no でも、未追跡ファイルを持つ
#      対象 PR の worktree と claude agent ロックの worktree は「未コミット変更あり」で残し、
#      clean なマージ済み worktree は従来どおり削除する
#  37. (44.x / Issue 758 / 749) 呼び出し元が base でも PR head でもないブランチにいる
#      場合は switch せずに掃除を完遂し、base 保持 worktree は報告のみ（detach しない）。
#      dirty でも中断せず、未実施項目（base 復帰・pull）をサマリーで名指しする
#  38. (45.x / Issue 3054) 対象 PR のブランチを保持する linked worktree を cwd にして
#      起動した場合、clean かつ git fetch origin <base> に成功すれば origin/<base> の
#      detached HEAD へ自動切替して switch なし掃除モードで完走する（bare main で
#      remote.origin.fetch 未設定の構成でも明示 refspec で完走、ignored ファイル上書きは
#      --no-overwrite-ignore で保護）。未コミット変更や fetch 失敗時は破壊的処理の前に
#      中断し、main tree への cd ではなく「この worktree で detach して再実行する」案内を
#      元の CLI オプション・空白やメタ文字の引用付きで示す。main tree からの起動は完走する
#  39. (46.x) 破壊的処理を伴わない確認手段（--dry-run / --help）。--dry-run は削除対象を
#      一覧するだけでブランチ・worktree・リモート参照を 1 つも変えず、保護ブランチ・
#      dirty worktree・fail-closed な縮退の判定は通常実行と 1 行も違わない。予告は
#      実行時の削除を 1 つも取りこぼさない — 見送った prune / リモート削除の連鎖
#      （削除 → prune → 新たに [gone] → その worktree）まで予測し、通常実行が削除した
#      ものが全て予告に載っていたことを包含関係で実測する。逆に origin 上の ref を
#      read-only で照合し、OID 不一致（マージ後に再利用）・既に無い head は予告しない。
#      -d 相当の判定基準は「実行時に switch / pull した後の base」で、現在の HEAD では
#      ない。--help は PR 番号として解釈されず（gh を一度も呼ばない）、mktemp と
#      gh / jq の存在確認より前に効く。引数なしは使い方を表示して非 0 で終わる。
#      通常実行の削除と終了コード契約は従来どおり。連鎖予告なし / OID 照合なし /
#      -d の基準を現在 HEAD へ / 依存確認を --help より前へ、の 4 mutant で検出力を実測する
#      (46.9 / 公開 ff-dev-toolkit#137) 通常実行の削除前の照合も dry-run と同じ判定関数を
#      通る — 判定を常時 match にした mutant を通常実行で走らせると、消えた ref へ削除
#      push する（原本はしない）ことで実測する
#  40. (47.x) 復旧コマンドのブランチ名・refspec は 1 語ずつ引用する。' ` $ ; を含む ref 名で、
#      OID 欠損の案内と失敗行 / OID null と OID 不一致の [gone] / 設定保護パターンの取り残し /
#      headRefOid 無しの削除失敗行の 6 か所の案内を git を argv 記録だけにするスタブの下で実行し、
#      名前が 1 語のリテラルで渡り sentinel が作られないことを見る。旧形（名前を裸または単引用の
#      中へ埋め込む）では 6 か所すべてが赤になる（2026-10-28 WSL で実測: 設定保護パターンの裸の行は
#      argv が名前の途中で切れて食い違い、他の 5 か所は案内の行の形ごと見つからない）
#
# あわせて静的検査として、bash 3.2 で変数名にマルチバイト文字が取り込まれる書き方
# （"$VAR" の直後に全角文字を直付けする形）が merge-cleanup.sh と本 suite 自身に無いことを
# 確認する。検出器は共有実装（tests/lib/mbcs-guard.sh）を使い、走査できなかった場合は
# 「違反なし」ではなく失敗として報告する。
#
# 書き込み不可の環境（read-only チェックアウト等）では skip して成功扱いにする。
#
# run-all-required: no — 一時領域が無い環境の skip を許容する（一時領域依存 suite の必須判断で名簿へ載せなかった側。必須へ昇格するなら REQUIRED_SUITES へ移す）
#
# 依存の宣言（変更ベースの部分ゲートが、この suite を選ぶ変更）:
# run-all-depends: scripts/merge-cleanup.sh scripts/lib/merge-cleanup-*.sh scripts/lib/shell-quote.* scripts/lib/gh-rest-fallback.* scripts/lib/git-network-limits.* scripts/lib/git-ssh-limited.*
# run-all-depends: tests/lib/stalling-git-server.py tests/lib/git-fixture.sh tests/lib/mbcs-guard.sh tests/lib/suite-cases.sh
# run-all-not-depends: tests/run-all/verify.sh 同じ検出器を使う別 suite の説明
# run-all-not-depends: /README.md fixture リポジトリへ書くファイル名
# run-all-not-depends: /.claude/settings.json 運用の説明（読まない）
# run-all-not-depends: mcp/dist/index.js 長いパスの fixture の中のファイル名
# run-all-not-depends: mcp/.gitignore fixture リポジトリへ書くファイル名

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TARGET="$PLUGIN_ROOT/scripts/merge-cleanup.sh"
# fixture リポジトリの identity を呼び出し元へ漏らさない（Issue #1348 / #1368）
# fixture リポジトリの identity を呼び出し元へ漏らさない（Issue #1348 / #1368）
# shellcheck source=../lib/git-fixture.sh
. "$SCRIPT_DIR/../lib/git-fixture.sh"

[ -f "$TARGET" ] || { echo "✗ merge-cleanup.sh が見つかりません: $TARGET" >&2; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "✗ jq が必要です" >&2; exit 1; }

# mktemp の stderr を捨てない。捨てると read-only 以外の失敗（TMPDIR が不正な
# パス・quota 超過など）まで「書き込み可能な環境で再実行してください」に誤帰属し、
# 恒常的に壊れた TMPDIR が suite を exit 0 で無効化し続ける。2>&1 で受けると
# 成功時はパス・失敗時は理由が同じ変数に入る。
# rc=0 でも -d を検査する — 2>&1 の合流は「成功 + stderr 警告」の環境で変数へ
# 警告文が混入し、以後の処理が原因不明の失敗に化けるため。
if _ff_mktemp_out="$(mktemp -d 2>&1)" && [ -d "$_ff_mktemp_out" ]; then
  TMP="$_ff_mktemp_out"
else
  echo "○ skip: 一時ディレクトリを作成できない環境のためスキップ"
  printf '  mktemp: %s\n' "$_ff_mktemp_out"
  FF_REACHED_END=1
  exit 0
fi
# 途中死を沈黙させない。`set -u` 等で死んだとき、トラップ突入時の $? は **0** になるため、
# 終了ステータスを保存し直すだけでは足りない（実測）。「rc=0 なのに最後まで到達して
# いない」を中断として扱う。明示的な非 0 終了はそのまま通す。
FF_REACHED_END=0
_ff_exit_guard() {
  _ff_rc=$?
  rm -rf "$TMP"
  if [ "$_ff_rc" -eq 0 ] && [ "$FF_REACHED_END" -ne 1 ]; then
    echo "✗ merge-cleanup: 最後まで到達しませんでした（途中で中断）" >&2
    exit 1
  fi
  exit "$_ff_rc"
}
trap _ff_exit_guard EXIT

# トランスクリプト回収の格納先を temp へ固定する。全実行の前に export するので、
# どのケースでも実際の ~/.claude/projects には触れない。
export FF_MERGE_CLEANUP_PROJECTS_DIR="$TMP/projects"
export FF_MERGE_CLEANUP_TRANSCRIPT_ARCHIVE_DIR="$TMP/archives"
mkdir -p "$FF_MERGE_CLEANUP_PROJECTS_DIR"

PASS=0
FAIL=0
ok()   { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad()  { echo "  ✗ $1" >&2; FAIL=$((FAIL + 1)); }

# ---- 静的検査: $VAR 直後のマルチバイト文字 -------------------------------------
#
# macOS 標準の bash 3.2 は $VAR の直後に続くマルチバイト文字を変数名の一部として
# 取り込む。日本語メッセージで "$name" の直後へ全角括弧を直付けすると `name（` を参照することになり、
# set -u 下では `unbound variable` で異常終了する。**これが起きるのは失敗を報告
# しようとした瞬間だけ**なので、正常系が緑のあいだは誰も気付かない。
#
# LC_ALL=C では [:print:] も [:space:] も ASCII しか含まないため、
# 「印字可能でも空白でもないバイト」= マルチバイトの先頭バイトを拾える。
#
# 検出器は共有実装 tests/lib/mbcs-guard.sh の mbcs_scan を使う（repo 横断ガード
# tests/run-all/verify.sh case 11 と同じ実体）。論理行へ畳んでから走査するので、
# バックスラッシュ行継続をまたぐ隣接も拾える。検出器そのものの回帰は専用 suite
# （tests/mbcs-guard-failclosed/）が持つため、ここに自前の probe は置かない。
# shellcheck source=../lib/mbcs-guard.sh
. "$SCRIPT_DIR/../lib/mbcs-guard.sh"

echo "== 静的検査: マルチバイト直付けの変数展開 =="

mbcs_assert_clean() {
  # $1: 検査するファイル / $2: 報告に使う表示名
  #
  # 走査の失敗（awk 非 0 = 読めない・実行できない）を「違反なし」へ倒さない。
  # 握り潰すと検査が黙って無効化され、緑のまま何も見ていない状態になる。
  local file="$1" label="$2" hits rc
  if [ ! -f "$file" ]; then
    bad "${label} を検査できない（ファイルが見つからない: ${file}）"
    return
  fi
  set +e
  hits="$(mbcs_scan "$file" 2>/dev/null)"
  rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then
    bad "${label} を走査できない（awk rc=${rc}）— このファイルの「違反 0 件」は主張できない"
    return
  fi
  if [ -z "$hits" ]; then
    ok "${label} に \$VAR 直付けのマルチバイト展開が無い"
  else
    bad "${label} に \$VAR 直付けのマルチバイト展開がある（\${VAR} 形式にすること）"
    printf '%s\n' "$hits" | sed 's/^/     /' >&2 || true
  fi
}

# 検査対象は入口 merge-cleanup.sh、構成ファイル（MC_PARTS）、本 suite の verify.sh と cases/*.sh。suite 自身を外すと、verify.sh を
# 編集した本人が単体実行では自分の違反に気付けず、repo 横断ガード（tests/run-all/verify.sh
# の case 11）まで持ち越される。しかも違反が失敗報告の文言に入った場合は、静的検査を
# すり抜けたまま実行時に `unbound variable` で suite が途中死する。二重に見えるが役割は
# 別で、ここは「書いたその場での即時フィードバック」、case 11 は「再混入の横断防止」。
#
# 本ファイル内のコメント・診断文言そのものが検査対象になる点に注意する（`$VAR` の直後へ
# 全角文字を書かない）。全角文字が続く場合は `${PASS}` のように波括弧で括ること。
# 裸で書くと `PASS（` を参照して suite が途中死する。
mbcs_assert_clean "$TARGET" "merge-cleanup.sh"
mbcs_assert_clean "$SCRIPT_DIR/verify.sh" "本 suite (tests/merge-cleanup/verify.sh)"
mbcs_assert_clean "$SCRIPT_DIR/gone-ancestor.sh" "本 suite の gone-ancestor.sh"
mbcs_assert_clean "$SCRIPT_DIR/graphql-rest.sh" "本 suite の graphql-rest.sh"
mbcs_assert_clean "$SCRIPT_DIR/network-stall.sh" "本 suite の network-stall.sh"
_mc_cases=0
for _mc_case in "$SCRIPT_DIR"/cases/*.sh; do
  [ -f "$_mc_case" ] || continue
  _mc_cases=$((_mc_cases + 1))
  mbcs_assert_clean "$_mc_case" "本 suite の cases/${_mc_case##*/}"
done
[ "$_mc_cases" -gt 0 ] || bad "本 suite の cases ファイルが 1 本も見つからない（マルチバイト検査が空振りしている）"
MC_PARTS=(
  "$PLUGIN_ROOT/scripts/lib/shell-quote.sh"
  "$PLUGIN_ROOT/scripts/lib/gh-rest-fallback.sh"
  "$PLUGIN_ROOT/scripts/lib/git-network-limits.sh"
  "$PLUGIN_ROOT/scripts/lib/merge-cleanup-pre.sh"
  "$PLUGIN_ROOT/scripts/lib/merge-cleanup-remote.sh"
  "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh"
)
for _mc_lib in "${MC_PARTS[@]}"; do
  mbcs_assert_clean "$_mc_lib" "構成ファイル ${_mc_lib##*/}"
done

echo "== 静的検査: 入口と構成ファイルは 1200 行以下 =="
for _mc_size in "$TARGET" "${MC_PARTS[@]}"; do
  _mc_n="$(wc -l < "$_mc_size")"
  _mc_n="${_mc_n// /}"
  if [ "$_mc_n" -le 1200 ]; then
    ok "${_mc_size##*/} は 1200 行以下（${_mc_n} 行）"
  else
    bad "${_mc_size##*/} が 1200 行を超えている（${_mc_n} 行）"
  fi
done

# 構成ファイルが読めない入口は、削除へ進む前に exit 1 で止まる（PARTIAL の 2 ではない）。
# 入口だけを別ディレクトリへ置く。lib を置かない / 空 / 末尾を壊す / symlink の 4 通り。
stage_cleanup_mutant() { # <dir>
  mkdir -p "$1/lib"
  cp "$TARGET" "$1/merge-cleanup.sh"
  cp "${MC_PARTS[@]}" "$PLUGIN_ROOT/scripts/lib/git-ssh-limited.sh" "$1/lib/"
}
refuse_cleanup_unreadable() { # <mode> <needle>
  local mode="$1" needle="$2" dir entry rc before
  dir="$(mktemp -d)"
  mkdir -p "$dir/lib" "$dir/repo" "$dir/bin"
  printf '#!/bin/sh\nexit 0\n' > "$dir/bin/gh"
  printf '#!/bin/sh\nexit 0\n' > "$dir/bin/jq"
  chmod +x "$dir/bin/gh" "$dir/bin/jq"
  cp "$TARGET" "$dir/merge-cleanup.sh"
  entry="$dir/merge-cleanup.sh"
  git -C "$dir/repo" init -q
  ff_git_fixture_init "$dir/repo" "Refuse Test" "refuse@example.com" >/dev/null
  printf 'keep\n' > "$dir/repo/keep.txt"
  git -C "$dir/repo" add keep.txt
  git -C "$dir/repo" commit -qm keep
  git -C "$dir/repo" switch -qc keep-me
  before="$(git -C "$dir/repo" rev-parse HEAD)"
  # 先に読む共有 helper は揃え、壊すのは merge-cleanup-pre.sh だけにする（missing は lib を空のまま）
  if [ "$mode" != missing ]; then
    cp "$PLUGIN_ROOT/scripts/lib/shell-quote.sh" "$dir/lib/shell-quote.sh"
    cp "$PLUGIN_ROOT/scripts/lib/gh-rest-fallback.sh" "$dir/lib/gh-rest-fallback.sh"
    cp "$PLUGIN_ROOT/scripts/lib/git-network-limits.sh" "$dir/lib/git-network-limits.sh"
  fi
  case "$mode" in
    missing) ;;
    empty) : > "$dir/lib/merge-cleanup-pre.sh" ;;
    cut)
      cp "$PLUGIN_ROOT/scripts/lib/merge-cleanup-pre.sh" "$dir/lib/merge-cleanup-pre.sh"
      printf '\n# cut\n' >> "$dir/lib/merge-cleanup-pre.sh"
      ;;
    symlink)
      cp "$PLUGIN_ROOT/scripts/lib/merge-cleanup-pre.sh" "$dir/lib/merge-cleanup-pre.real"
      ln -s merge-cleanup-pre.real "$dir/lib/merge-cleanup-pre.sh"
      ;;
    *)
      bad "refuse mode ${mode} は未定義"
      rm -rf "$dir"
      return
      ;;
  esac
  set +e
  ( cd "$dir/repo" && PATH="$dir/bin:$PATH" bash "$entry" 1 >"$dir/out" 2>&1 )
  rc=$?
  set -e
  if [ "$rc" -eq 1 ] \
    && grep -F -q -- "$needle" "$dir/out" \
    && grep -F -q -- "まだ何も削除していません。" "$dir/out" \
    && [ "$(git -C "$dir/repo" rev-parse HEAD)" = "$before" ] \
    && git -C "$dir/repo" show-ref --verify --quiet refs/heads/keep-me; then
    ok "構成ファイルが読めないときは削除前に exit 1（mode=${mode}）"
  else
    bad "構成ファイルを読めない入口が削除前に止まっていない（mode=${mode} rc=${rc}）"
    sed -n '1,20p' "$dir/out" >&2 || true
  fi
  rm -rf "$dir"
}
echo "== 構成ファイルが読めないときは削除前に止まる =="
refuse_cleanup_unreadable missing "がありません"
refuse_cleanup_unreadable empty "が 0 バイトです"
refuse_cleanup_unreadable cut "読み込み完了の印ではありません"
refuse_cleanup_unreadable symlink "が symlink です"

# $1: 検査するファイル。delete_remote_branch_with_lease 内で、
# フラグ付きの git push が 1 行以上あり、フラグの無い git push は
# 関数本文に FF_DELETE_PUSH_SKIP_HOOKS があるときだけ許すなら 0。
# コメント内・XSKIP_ / XHUSKY・=10 / =00 は受理しない。env と git push は同じ行に置くこと。
# HUSKY=0 は husky v9 の runner（`.husky/_/h`）が本体を呼ばずに exit 0 する値
# （公開 ff-dev-toolkit#137。SKIP_SIMPLE_GIT_HOOKS だけでは husky の consumer に効かない）。
delete_push_sets_skip_hooks() {
  awk '
    /^delete_remote_branch_with_lease\(\)/ { in_fn = 1 }
    in_fn { block = block $0 "\n" }
    in_fn && /^}/ { in_fn = 0 }
    END {
      has_opt = (block ~ /FF_DELETE_PUSH_SKIP_HOOKS/)
      n = split(block, lines, "\n")
      for (i = 1; i <= n; i++) {
        line = lines[i]
        if (line !~ /git[[:space:]]+push/) continue
        seen = 1
        sub(/#.*/, "", line)
        flagged = (line ~ /(^|[^=[:alnum:]_])SKIP_SIMPLE_GIT_HOOKS=1[[:space:]]/) && (line ~ /(^|[^=[:alnum:]_])HUSKY=0[[:space:]]/)
        if (flagged) has_flagged = 1
        else if (!has_opt) missing = 1
      }
      if (seen && has_flagged && !missing) exit 0
      exit 1
    }
  ' "$1"
}

echo ""
echo "== 静的検査: 削除 push の SKIP_SIMPLE_GIT_HOOKS / HUSKY =="

SKIP_HOOKS_PROBE="$TMP/skip-hooks-probe.sh"
write_skip_hooks_probe() {
  printf '%s\n' \
    'delete_remote_branch_with_lease() {' \
    "  $1" \
    '}' \
    > "$SKIP_HOOKS_PROBE"
}

write_skip_hooks_probe 'git push --force-with-lease="refs/heads/$branch:$expected" origin ":refs/heads/$branch"'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が env 無しの git push を検出できる（self-test）"
else
  bad "検出器が env 無しの git push を見逃す — 以降の静的検査は信用しないこと"
fi
write_skip_hooks_probe 'LC_ALL=C SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0 git push --force-with-lease="refs/heads/$branch:$expected" origin ":refs/heads/$branch"'
if delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が env 付きの git push を誤検出しない（self-test）"
else
  bad "検出器が env 付きの git push を誤検出する"
fi
write_skip_hooks_probe 'git push --no-verify origin ":refs/heads/$branch" # SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器がコメント内の env を受理しない（self-test）"
else
  bad "検出器がコメント内の env を受理する"
fi
write_skip_hooks_probe 'XSKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0 git push origin ":refs/heads/$branch"'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が XSKIP_SIMPLE_GIT_HOOKS=1 を受理しない（self-test）"
else
  bad "検出器が XSKIP_SIMPLE_GIT_HOOKS=1 を受理する"
fi
write_skip_hooks_probe 'SKIP_SIMPLE_GIT_HOOKS=10 HUSKY=0 git push origin ":refs/heads/$branch"'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が SKIP_SIMPLE_GIT_HOOKS=10 を受理しない（self-test）"
else
  bad "検出器が SKIP_SIMPLE_GIT_HOOKS=10 を受理する"
fi
# HUSKY 側の self-test（公開 ff-dev-toolkit#137）。SKIP_SIMPLE_GIT_HOOKS=1 だけの旧形を
# 受理しないこと = husky の consumer でフルゲートが走る形へ戻したら赤になること。
write_skip_hooks_probe 'LC_ALL=C SKIP_SIMPLE_GIT_HOOKS=1 git push --force-with-lease="refs/heads/$branch:$expected" origin ":refs/heads/$branch"'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が HUSKY=0 の無い旧形の git push を検出できる（self-test）"
else
  bad "検出器が HUSKY=0 の無い git push を見逃す"
fi
write_skip_hooks_probe 'SKIP_SIMPLE_GIT_HOOKS=1 XHUSKY=0 git push origin ":refs/heads/$branch"'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が XHUSKY=0 を受理しない（self-test）"
else
  bad "検出器が XHUSKY=0 を受理する"
fi
write_skip_hooks_probe 'SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=00 git push origin ":refs/heads/$branch"'
if ! delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が HUSKY=00 を受理しない（self-test）"
else
  bad "検出器が HUSKY=00 を受理する"
fi

if delete_push_sets_skip_hooks "$TARGET"; then
  ok "delete_remote_branch_with_lease の git push に SKIP_SIMPLE_GIT_HOOKS=1 と HUSKY=0 がある"
else
  bad "delete_remote_branch_with_lease の git push に SKIP_SIMPLE_GIT_HOOKS=1 / HUSKY=0 が揃っていない"
fi
printf '%s\n' \
  'delete_remote_branch_with_lease() {' \
  '  if [ "${FF_DELETE_PUSH_SKIP_HOOKS-1}" = "1" ]; then' \
  '    LC_ALL=C SKIP_SIMPLE_GIT_HOOKS=1 HUSKY=0 git push origin ":refs/heads/$branch"' \
  '  else' \
  '    git push origin ":refs/heads/$branch"' \
  '  fi' \
  '}' \
  > "$SKIP_HOOKS_PROBE"
if delete_push_sets_skip_hooks "$SKIP_HOOKS_PROBE"; then
  ok "検出器が FF_DELETE_PUSH_SKIP_HOOKS 付きの素の git push を許す（self-test）"
else
  bad "検出器がオプトアウト付きの素の git push を拒否する"
fi
# --no-verify / hooksPath 無効化 / export は契約外。env の command-scoped 代入だけを許す。
if awk '
  /^delete_remote_branch_with_lease\(\)/ { in_fn = 1 }
  in_fn && /^}/ { in_fn = 0 }
  in_fn && /--no-verify|core\.hooksPath|GIT_CONFIG_COUNT|export[[:space:]]+(SKIP_SIMPLE_GIT_HOOKS|HUSKY)/ { bad = 1 }
  END { exit bad ? 1 : 0 }
' "$TARGET"; then
  ok "delete_remote_branch_with_lease に --no-verify / hooksPath 無効化 / export が無い"
else
  bad "delete_remote_branch_with_lease が env 以外の hook 回避を使っている"
fi


echo ""
echo "== 実行: FF_DELETE_PUSH_SKIP_HOOKS =="
HOOK_RT="$TMP/hook-rt"
rm -rf "$HOOK_RT"
mkdir -p "$HOOK_RT/hooks"
git init -q --bare "$HOOK_RT/origin.git"
ff_git_fixture_init "$HOOK_RT/repo"
git -C "$HOOK_RT/repo" config commit.gpgsign false
git -C "$HOOK_RT/repo" config core.hooksPath "$HOOK_RT/hooks"
git -C "$HOOK_RT/repo" checkout -q -b feature
printf 'a\n' >"$HOOK_RT/repo/a.txt"
git -C "$HOOK_RT/repo" add a.txt
git -C "$HOOK_RT/repo" commit -qm a
git -C "$HOOK_RT/repo" remote add origin "$HOOK_RT/origin.git"
git -C "$HOOK_RT/repo" push -q origin feature
HOOK_OID="$(git -C "$HOOK_RT/repo" rev-parse HEAD)"
cat >"$HOOK_RT/hooks/pre-push" <<'HOOK'
#!/bin/sh
if [ "${SKIP_SIMPLE_GIT_HOOKS:-}" = "1" ] && [ "${HUSKY:-}" = "0" ]; then
  printf '%s\n' 'skip=1 husky=skip' >"${HOOK_LOG:?}"
  exit 0
fi
printf '%s\n' 'block=1 husky=run' >"${HOOK_LOG:?}"
exit 1
HOOK
chmod +x "$HOOK_RT/hooks/pre-push"
awk '
  /^delete_remote_branch_with_lease\(\)/ { p = 1 }
  p { print }
  p && /^}/ { exit }
' "$TARGET" >"$HOOK_RT/fn.sh"
run_delete_push() {
  local mode="$1" rc=0
  rm -f "$HOOK_RT/log"
  (
    set +e
    # shellcheck disable=SC1091
    . "$HOOK_RT/fn.sh"
    WORK_TMP="$(mktemp -d)"
    cd "$HOOK_RT/repo" || exit 9
    export HOOK_LOG="$HOOK_RT/log"
    unset SKIP_SIMPLE_GIT_HOOKS HUSKY
    if [ "$mode" = keep ]; then
      export FF_DELETE_PUSH_SKIP_HOOKS=0
    else
      unset FF_DELETE_PUSH_SKIP_HOOKS
    fi
    delete_remote_branch_with_lease feature "$HOOK_OID"
  ) >/dev/null 2>&1 || rc=$?
  printf '%s' "$rc"
}
HOOK_RC="$(run_delete_push skip)"
if [ "$HOOK_RC" = "0" ] && [ "$(cat "$HOOK_RT/log" 2>/dev/null)" = "skip=1 husky=skip" ]; then
  ok "既定の削除 push は SKIP_SIMPLE_GIT_HOOKS=1 と HUSKY=0 で hook 本体を走らせない"
else
  bad "既定の削除 push の hook 観測が違う（rc=${HOOK_RC} log=$(cat "$HOOK_RT/log" 2>/dev/null)）"
fi
git -C "$HOOK_RT/origin.git" update-ref refs/heads/feature "$HOOK_OID"
HOOK_RC="$(run_delete_push keep)"
if [ "$HOOK_RC" != "0" ] && [ "$(cat "$HOOK_RT/log" 2>/dev/null)" = "block=1 husky=run" ]; then
  ok "FF_DELETE_PUSH_SKIP_HOOKS=0 の削除 push は hook を起動する"
else
  bad "オプトアウトの削除 push が hook を起動していない（rc=${HOOK_RC} log=$(cat "$HOOK_RT/log" 2>/dev/null)）"
fi
BAD_ENV_RC=0
BAD_ENV_ERR="$(FF_DELETE_PUSH_SKIP_HOOKS=yes bash "$TARGET" 1 2>&1 >/dev/null)" || BAD_ENV_RC=$?
if [ "$BAD_ENV_RC" -eq 1 ] && printf '%s' "$BAD_ENV_ERR" | awk 'index($0, "FF_DELETE_PUSH_SKIP_HOOKS") { f = 1 } END { exit f ? 0 : 1 }'; then
  ok "FF_DELETE_PUSH_SKIP_HOOKS の不正値は削除の前に rc 1"
else
  bad "不正な FF_DELETE_PUSH_SKIP_HOOKS の扱いが違う（rc=${BAD_ENV_RC}）${BAD_ENV_ERR}"
fi

# ── 検査本体（機能別 cases ファイル。Issue `#2697` で分割） ────────────────
#
# 各ファイルは同一プロセスで source され、上の fixture・関数・PASS/FAIL を共有する。
# **この一覧の順序が契約**で、分割前の verify.sh の行の順序そのもの。後ろの cases は前の cases
# が作った fixture の状態（ブランチ・ログ・mock）を使う。1 ファイルだけを実行する入口は置かない。
# shellcheck source=../lib/suite-cases.sh
. "$SCRIPT_DIR/../lib/suite-cases.sh"
suite_cases_source_setup "$SCRIPT_DIR/cases" fixtures.sh
suite_cases_source "$SCRIPT_DIR/cases" destructive-paths.sh
suite_cases_source "$SCRIPT_DIR/cases" transcripts.sh
suite_cases_source "$SCRIPT_DIR/cases" pr-matching-and-protection.sh
suite_cases_source "$SCRIPT_DIR/cases" agent-worktrees.sh
suite_cases_source "$SCRIPT_DIR/cases" uncommitted-guard.sh
suite_cases_source "$SCRIPT_DIR/cases" cwd-and-dry-run.sh
suite_cases_assert_all_sourced "$SCRIPT_DIR/cases"

echo ""
if [ "$FAIL" -gt 0 ]; then
  echo "✗ merge-cleanup verify: $FAIL 件失敗（詳細: 実行ログ抜粋）" >&2
  tail -40 "$TMP/run.log" >&2
  exit 1
fi

# 本体とは別の最小 fixture でも削除・skip を実測する。処理を除いた mutant が
# 赤になることを検証し、候補集合ゼロや名前だけ残った実装を成功へ倒さない。
if bash "$SCRIPT_DIR/agent-branches.sh" "$TARGET"; then
  ok "worktree-agent ブランチの削除条件・dry-run・fail-closed"
else
  bad "worktree-agent ブランチの回帰"
  exit 1
fi
for mutation in missing ancestor worktree remote; do
  AGENT_DIR="$TMP/agent-mutant-${mutation}"
  stage_cleanup_mutant "$AGENT_DIR"
  awk -v mutation="$mutation" '
    /^# agent-branch-cleanup:start/ { inside = 1 }
    inside && mutation == "missing" { if ($0 ~ /^# agent-branch-cleanup:end/) inside = 0; next }
    inside && mutation == "ancestor" && /elif ! git merge-base --is-ancestor/ { print "    elif false; then"; next }
    inside && mutation == "worktree" && /elif grep -qxF "branch refs/ { print "    elif false; then"; next }
    inside && mutation == "remote" && /AGENT_REMOTE_RC=0/ { print "      AGENT_REMOTE_RC=2"; next }
    inside && mutation == "remote" && /git ls-remote --exit-code --heads origin/ { next }
    { print }
    /^# agent-branch-cleanup:end/ { inside = 0 }
  ' "$AGENT_DIR/lib/merge-cleanup-local.sh" > "$AGENT_DIR/lib/merge-cleanup-local.new"
  mv "$AGENT_DIR/lib/merge-cleanup-local.new" "$AGENT_DIR/lib/merge-cleanup-local.sh"
  AGENT_MUTANT="$AGENT_DIR/merge-cleanup.sh"
  if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$AGENT_DIR/lib/merge-cleanup-local.sh"; then
    bad "agent mutant ${mutation} が原本と同一（空振り）"
    exit 1
  fi
  if bash "$SCRIPT_DIR/agent-branches.sh" "$AGENT_MUTANT" > "$TMP/agent-mutant-${mutation}.log" 2>&1; then
    bad "agent mutant ${mutation} が生き残った"
    exit 1
  else
    ok "agent mutant ${mutation} をfixtureが赤にする"
  fi
done

if bash "$SCRIPT_DIR/detached-caller.sh" "$TARGET"; then
  ok "detached linked caller は dry-run・実行・dirty でも両 worktree の HEAD を保つ"
else
  bad "detached linked caller の回帰"
  exit 1
fi
stage_cleanup_mutant "$TMP/detached-mutant"
awk '
  /elif \[ -z "\$CURRENT_BRANCH_BEFORE" \]; then/ { print "elif false; then"; next }
  { print }
' "$TMP/detached-mutant/lib/merge-cleanup-pre.sh" > "$TMP/detached-mutant/lib/merge-cleanup-pre.new"
mv "$TMP/detached-mutant/lib/merge-cleanup-pre.new" "$TMP/detached-mutant/lib/merge-cleanup-pre.sh"
if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-pre.sh" "$TMP/detached-mutant/lib/merge-cleanup-pre.sh"; then
  bad "detached caller mutant が原本と同一（空振り）"
  exit 1
fi
if bash "$SCRIPT_DIR/detached-caller.sh" "$TMP/detached-mutant/merge-cleanup.sh" > "$TMP/detached-mutant.log" 2>&1; then
  bad "detached caller の判定欠落を fixture が検出できない"
  exit 1
else
  ok "detached caller の判定を除いた mutant を fixture が赤にする"
fi

# Issue `#3244`: メインのチェックアウトからの起動も、既定では base を保持する別の worktree を動かさない
if bash "$SCRIPT_DIR/main-caller.sh" "$TARGET"; then
  ok "メインのチェックアウトは自分を detach し、別の worktree の退避は --detach-base-worktree の回だけ"
else
  bad "メインのチェックアウトからの起動（base を別の worktree が保持）の回帰"
  exit 1
fi
stage_cleanup_mutant "$TMP/main-caller-mutant"
sed 's/^  if \[ "\$DETACH_BASE_WORKTREE" = "1" \]; then$/  if true; then/' \
  "$TMP/main-caller-mutant/lib/merge-cleanup-remote.sh" > "$TMP/main-caller-mutant/changed.sh"
mv "$TMP/main-caller-mutant/changed.sh" "$TMP/main-caller-mutant/lib/merge-cleanup-remote.sh"
if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-remote.sh" "$TMP/main-caller-mutant/lib/merge-cleanup-remote.sh"; then
  bad "常に退避する mutant が原本と同一（空振り）"
  exit 1
fi
if bash "$SCRIPT_DIR/main-caller.sh" "$TMP/main-caller-mutant/merge-cleanup.sh" > "$TMP/main-caller-mutant.log" 2>&1; then
  bad "オプトインなしで別の worktree を退避しても fixture が通った"
elif ! grep -qF 'dry-run plan does not detach only the caller' "$TMP/main-caller-mutant.log"; then
  bad "常に退避する mutant が別の理由で落ちた"
else
  ok "オプトインなしで別の worktree を退避する mutant を dry-run の検査が赤にする"
fi

stage_cleanup_mutant "$TMP/worktree-scope-mutant"
sed 's/! worktree_branch_requested "\$branch"; then/false; then/' \
  "$TMP/worktree-scope-mutant/lib/merge-cleanup-local.sh" > "$TMP/worktree-scope-mutant/changed.sh"
mv "$TMP/worktree-scope-mutant/changed.sh" "$TMP/worktree-scope-mutant/lib/merge-cleanup-local.sh"
if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$TMP/worktree-scope-mutant/lib/merge-cleanup-local.sh"; then
  bad "worktree の範囲を絞る mutant が原本と同一（空振り）"
  exit 1
fi
if bash "$SCRIPT_DIR/detached-caller.sh" "$TMP/worktree-scope-mutant/merge-cleanup.sh" > "$TMP/worktree-scope-mutant.log" 2>&1; then
  bad "別のマージ済み worktree の保全を外しても fixture が通った"
elif ! grep -qF 'dry did not protect the other merged worktree' "$TMP/worktree-scope-mutant.log"; then
  bad "worktree の範囲を絞る mutant が別の理由で落ちた"
else
  ok "別のマージ済み worktree の保全を外した mutant を dry-run の検査が赤にする"
fi

# Issue `#2479`: Windows の長いパスの worktree は core.longpaths=true で消し、サマリーに名指しする
if bash "$SCRIPT_DIR/long-paths.sh" "$TARGET"; then
  ok "Windows（msys）は core.longpaths=true で worktree を消して名指しし、他の OS の削除経路は変えない"
else
  bad "長いパスの worktree 削除の回帰"
  exit 1
fi
stage_cleanup_mutant "$TMP/longpaths-mutant"
awk '
  /WT_REMOVE_GIT=\(git -c core\.longpaths=true\)/ { print "    WT_REMOVE_GIT=(git)"; next }
  { print }
' "$TMP/longpaths-mutant/lib/merge-cleanup-local.sh" > "$TMP/longpaths-mutant/lib/merge-cleanup-local.new"
mv "$TMP/longpaths-mutant/lib/merge-cleanup-local.new" "$TMP/longpaths-mutant/lib/merge-cleanup-local.sh"
if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$TMP/longpaths-mutant/lib/merge-cleanup-local.sh"; then
  bad "long paths mutant が原本と同一（空振り）"
  exit 1
fi
if bash "$SCRIPT_DIR/long-paths.sh" "$TMP/longpaths-mutant/merge-cleanup.sh" > "$TMP/longpaths-mutant.log" 2>&1; then
  bad "core.longpaths の欠落を fixture が検出できない"
  exit 1
else
  ok "core.longpaths を外した mutant を fixture が赤にする"
fi

# Issue `#2557`: Windows の git は worktree remove でジャンクションをたどるので、ignored のリンクを先に外す
if bash "$SCRIPT_DIR/windows-junctions.sh" "$TARGET"; then
  ok "Windows のジャンクションの参照先が残り、pnpm と同じ形の worktree が消え、確認後に足したリンクは git が拒否する（他の OS は理由つきの部分 skip）"
else
  bad "Windows のジャンクションを置いた worktree の削除の回帰"
  exit 1
fi
stage_cleanup_mutant "$TMP/junction-mutant"
awk '
  /wt_unlink_ignored_links "\$1" \|\| return 1/ { print "    :"; next }
  { print }
' "$TMP/junction-mutant/lib/merge-cleanup-local.sh" > "$TMP/junction-mutant/lib/merge-cleanup-local.new"
mv "$TMP/junction-mutant/lib/merge-cleanup-local.new" "$TMP/junction-mutant/lib/merge-cleanup-local.sh"
if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$TMP/junction-mutant/lib/merge-cleanup-local.sh"; then
  bad "junction mutant が原本と同一（空振り）"
  exit 1
fi
if bash "$SCRIPT_DIR/long-paths.sh" "$TMP/junction-mutant/merge-cleanup.sh" > "$TMP/junction-mutant.log" 2>&1; then
  bad "リンクを外す工程の欠落を fixture が検出できない"
  exit 1
elif ! grep -qF 'the ignored link was still in the worktree' "$TMP/junction-mutant.log"; then
  bad "リンクを外す工程を除いた mutant は赤だが、針（呼び出し時点のリンク数）以外の理由で落ちた"
  exit 1
else
  ok "リンクを外す工程を除いた mutant を long-paths.sh の呼び出し時点のリンク数が赤にする"
fi
case "${OSTYPE:-}" in
  msys* | cygwin*)
    # 回ごとに確かめる（最初の回の失敗で後の回が走らず、pnpm の回の検出力が隠れないように）
    for junction_case in outside pnpm; do
      if JUNC_CASES="$junction_case" bash "$SCRIPT_DIR/windows-junctions.sh" "$TMP/junction-mutant/merge-cleanup.sh" > "$TMP/junction-mutant-$junction_case.log" 2>&1; then
        bad "リンクを外す工程の欠落を Windows の実物のジャンクション（${junction_case} の回）が検出できない"
        exit 1
      else
        ok "リンクを外す工程を除いた mutant を windows-junctions.sh の ${junction_case} の回が実物のジャンクションで赤にする"
      fi
    done
    ;;
esac
stage_cleanup_mutant "$TMP/stray-mutant"
awk '
  /if \[ -n "\$stray" \]; then/ { print "  if false; then"; next }
  { print }
' "$TMP/stray-mutant/lib/merge-cleanup-local.sh" > "$TMP/stray-mutant/lib/merge-cleanup-local.new"
mv "$TMP/stray-mutant/lib/merge-cleanup-local.new" "$TMP/stray-mutant/lib/merge-cleanup-local.sh"
if cmp -s "$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh" "$TMP/stray-mutant/lib/merge-cleanup-local.sh"; then
  bad "stray mutant が原本と同一（空振り）"
  exit 1
fi
if bash "$SCRIPT_DIR/long-paths.sh" "$TMP/stray-mutant/merge-cleanup.sh" > "$TMP/stray-mutant.log" 2>&1; then
  bad "追跡していないリンクが残る回の停止の欠落を fixture が検出できない"
  exit 1
elif ! grep -qF '(stop hidden-untracked)' "$TMP/stray-mutant.log"; then
  bad "残ったリンクの確認を除いた mutant は赤だが、hidden-untracked の回以外の理由で落ちた"
  exit 1
else
  ok "残ったリンクの確認を除いた mutant を long-paths.sh の hidden-untracked の回が赤にする"
fi

if bash "$SCRIPT_DIR/gone-ancestor.sh" "$TARGET"; then
  ok "[gone] ブランチの祖先判定（ローカル/取得・非祖先・取得失敗・複数 PR/fork/worktree 保護・dry-run）"
else
  bad "[gone] ブランチの祖先判定の回帰"
  exit 1
fi
for ga_mut in no-ancestor fetch-fail-as-ancestor allow-multi-pr dry-pollutes-repo; do
  GA_DIR="$TMP/ga-mutant-${ga_mut}"
  stage_cleanup_mutant "$GA_DIR"
  case "$ga_mut" in
    no-ancestor)
      awk '
        /if \[ "\$ANC_VERDICT" = "ancestor" \]; then/ { print "        if false; then"; next }
        { print }
      ' "$GA_DIR/lib/merge-cleanup-local.sh" > "$GA_DIR/lib/merge-cleanup-local.new"
      mv "$GA_DIR/lib/merge-cleanup-local.new" "$GA_DIR/lib/merge-cleanup-local.sh"
      ga_changed_base="$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh"
      ga_changed_mut="$GA_DIR/lib/merge-cleanup-local.sh"
      ;;
    fetch-fail-as-ancestor)
      awk '
        /^mc_ancestor_verdict\(\)/ { in_fn = 1 }
        in_fn && /unreachable/ && /printf/ { sub(/unreachable/, "ancestor"); print; next }
        { print }
        in_fn && /^\}$/ { in_fn = 0 }
      ' "$GA_DIR/lib/merge-cleanup-local.sh" > "$GA_DIR/lib/merge-cleanup-local.new"
      mv "$GA_DIR/lib/merge-cleanup-local.new" "$GA_DIR/lib/merge-cleanup-local.sh"
      ga_changed_base="$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh"
      ga_changed_mut="$GA_DIR/lib/merge-cleanup-local.sh"
      ;;
    allow-multi-pr)
      awk '
        /select\(length == 1\)/ { sub(/select\(length == 1\)/, "select(length >= 1)"); print; next }
        { print }
      ' "$GA_DIR/lib/merge-cleanup-remote.sh" > "$GA_DIR/lib/merge-cleanup-remote.new"
      mv "$GA_DIR/lib/merge-cleanup-remote.new" "$GA_DIR/lib/merge-cleanup-remote.sh"
      ga_changed_base="$PLUGIN_ROOT/scripts/lib/merge-cleanup-remote.sh"
      ga_changed_mut="$GA_DIR/lib/merge-cleanup-remote.sh"
      ;;
    dry-pollutes-repo)
      awk '
        /^mc_ancestor_verdict\(\)/ { in_fn = 1 }
        in_fn && /if \[ "\$\{DRY_RUN:-0\}" = "1" \]; then/ { print "    if false; then"; next }
        { print }
        in_fn && /^\}$/ { in_fn = 0 }
      ' "$GA_DIR/lib/merge-cleanup-local.sh" > "$GA_DIR/lib/merge-cleanup-local.new"
      mv "$GA_DIR/lib/merge-cleanup-local.new" "$GA_DIR/lib/merge-cleanup-local.sh"
      ga_changed_base="$PLUGIN_ROOT/scripts/lib/merge-cleanup-local.sh"
      ga_changed_mut="$GA_DIR/lib/merge-cleanup-local.sh"
      ;;
  esac
  if cmp -s "$ga_changed_base" "$ga_changed_mut"; then
    bad "gone-ancestor mutant ${ga_mut} が原本と同一（空振り）"
    exit 1
  fi
  if bash "$SCRIPT_DIR/gone-ancestor.sh" "$GA_DIR/merge-cleanup.sh" > "$TMP/ga-mutant-${ga_mut}.log" 2>&1; then
    bad "gone-ancestor mutant ${ga_mut} が生き残った"
    exit 1
  else
    ok "gone-ancestor mutant ${ga_mut} を fixture が赤にする"
  fi
done

if bash "$SCRIPT_DIR/graphql-rest.sh" "$TARGET"; then
  ok "GraphQL 403 時の REST API フォールバック（PR 取得・複数ページ一覧・CLOSED/head.repo=null 正規化・--github-input 案内）"
else
  bad "GraphQL 403 時の REST API フォールバック回帰"
  exit 1
fi
for gr_mut in no-fallback head-repo-null-false open-list-truncate-ok merged-list-truncate-ok open-guard-empty; do
  GR_DIR="$TMP/gr-mutant-${gr_mut}"
  stage_cleanup_mutant "$GR_DIR"
  case "$gr_mut" in
    no-fallback)
      awk '
        /^ff_gh_is_graphql_unavailable\(\)/ { print; print "  return 1"; next }
        { print }
      ' "$GR_DIR/lib/gh-rest-fallback.sh" > "$GR_DIR/lib/gh-rest-fallback.new"
      mv "$GR_DIR/lib/gh-rest-fallback.new" "$GR_DIR/lib/gh-rest-fallback.sh"
      ;;
    head-repo-null-false)
      awk '
        /if \(\.head\.repo == null\) or \(\.base\.repo == null\) then true/ {
          sub(/then true/, "then false")
        }
        { print }
      ' "$GR_DIR/lib/gh-rest-fallback.sh" > "$GR_DIR/lib/gh-rest-fallback.new"
      mv "$GR_DIR/lib/gh-rest-fallback.new" "$GR_DIR/lib/gh-rest-fallback.sh"
      ;;
    open-list-truncate-ok)
      awk '
        /if \[ "\$mode" = "open" \] && \[ "\$complete" -ne 1 \]; then/ {
          sub(/\[ "\$complete" -ne 1 \]/, "false")
        }
        { print }
      ' "$GR_DIR/lib/gh-rest-fallback.sh" > "$GR_DIR/lib/gh-rest-fallback.new"
      mv "$GR_DIR/lib/gh-rest-fallback.new" "$GR_DIR/lib/gh-rest-fallback.sh"
      ;;
    merged-list-truncate-ok)
      awk '
        /if \[ "\$mode" = "merged" \] && \[ "\$complete" -ne 1 \] && \[ "\$total" -lt "\$limit" \]; then/ {
          sub(/\[ "\$complete" -ne 1 \]/, "false")
        }
        { print }
      ' "$GR_DIR/lib/gh-rest-fallback.sh" > "$GR_DIR/lib/gh-rest-fallback.new"
      mv "$GR_DIR/lib/gh-rest-fallback.new" "$GR_DIR/lib/gh-rest-fallback.sh"
      ;;
    open-guard-empty)
      awk '
        /jq -c '\''\[\.\[\] \| \{headRefName: \(\.head\.ref \/\/ null\)\}\]'\''/ {
          sub(/\[\.\[\] \| \{headRefName: \(\.head\.ref \/\/ null\)\}\]/, "[]")
        }
        { print }
      ' "$GR_DIR/lib/gh-rest-fallback.sh" > "$GR_DIR/lib/gh-rest-fallback.new"
      mv "$GR_DIR/lib/gh-rest-fallback.new" "$GR_DIR/lib/gh-rest-fallback.sh"
      ;;
  esac
  if cmp -s "$PLUGIN_ROOT/scripts/lib/gh-rest-fallback.sh" "$GR_DIR/lib/gh-rest-fallback.sh"; then
    bad "graphql-rest mutant ${gr_mut} が原本と同一（空振り）"
    exit 1
  fi
  if bash "$SCRIPT_DIR/graphql-rest.sh" "$GR_DIR/merge-cleanup.sh" > "$TMP/gr-mutant-${gr_mut}.log" 2>&1; then
    bad "graphql-rest mutant ${gr_mut} が生き残った"
    exit 1
  else
    ok "graphql-rest mutant ${gr_mut} を fixture が赤にする"
  fi
done

# Issue `#3333`: 削除 push の応答が返らないとき、止まり続けず、測り直した状態で分ける。
# 待つ時間が大半なので、原本と変異を同時に走らせる（各回は自分のサーバーとリポジトリを持つ）
NS_DIR="$TMP/network-stall"
ns_start() { # <変異名> <回> <書き換えるファイル> <元の文字列> <置き換え>
  local name="$1" cases="$2" file="$NS_DIR/$1/$3"
  stage_cleanup_mutant "$NS_DIR/$name"
  NS_OLD="$4" NS_NEW="$5" awk '
    BEGIN { old = ENVIRON["NS_OLD"]; new = ENVIRON["NS_NEW"] }
    (i = index($0, old)) { $0 = substr($0, 1, i - 1) new substr($0, i + length(old)); n++ }
    { print }
    END { exit n == 1 ? 0 : 1 }
  ' "$file" > "$file.new" || { bad "network-stall mutant ${name} の書き換えが 1 箇所に当たらない（空振り）"; exit 1; }
  mv "$file.new" "$file"
  NS_DEADLINE=40 NS_CASES="$cases" bash "$SCRIPT_DIR/network-stall.sh" "$NS_DIR/$name/merge-cleanup.sh" > "$NS_DIR/$name.log" 2>&1 &
  NS_PIDS+=("$!")
}
ns_expect_red() { # <変異名> <赤になる理由>
  local pid="${NS_PIDS[$NS_NEXT]}"
  NS_NEXT=$((NS_NEXT + 1))
  if wait "$pid"; then
    bad "network-stall mutant ${1} が生き残った"
  elif grep -qF -- "$2" "$NS_DIR/$1.log"; then
    ok "network-stall mutant ${1} を fixture が赤にする"
  else
    bad "network-stall mutant ${1} が別の理由で落ちた"
    tail -3 "$NS_DIR/$1.log" >&2
  fi
}
mkdir -p "$NS_DIR"
NS_PIDS=()
NS_NEXT=0
# 上限を付けない / 上限を付ける呼び出しが無い / フックの中の別のリポジトリの ssh の設定に勝つ
ns_start no-limit push-done lib/git-network-limits.sh 'export GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME="$secs"' ':'
ns_start no-call normal lib/merge-cleanup-pre.sh 'ff_git_network_limits' ':'
ns_start hook-leak normal lib/git-network-limits.sh 'export GIT_SSH=' 'export GIT_SSH_COMMAND='
# 失敗の後に測り直さない / 残っているのに無いと読む / 測れない回を無いと読む / push 先が別でも取得元を測る
ns_start no-recheck push-done merge-cleanup.sh "grep -q '[^[:space:]]' <<<\"\$out\" || out='詳細不明'" 'echo "$out" > "$WORK_TMP/last_push_error"; return 1'
ns_start remaining-as-missing push-lost merge-cleanup.sh 'if [ -z "$remote_out" ]; then' 'if :; then'
ns_start unknown-as-missing dark merge-cleanup.sh 'if ! found="$(LC_ALL=C git ls-remote --heads "$url" "refs/heads/$branch" 2>>"$remote_err")"; then' 'found="$(LC_ALL=C git ls-remote --heads "$url" "refs/heads/$branch" 2>>"$remote_err")" || :; if false; then'
ns_start split-as-missing split merge-cleanup.sh '[ "$push_urls" != "$(git remote get-url origin 2>/dev/null)" ] || push_urls=origin' 'push_urls=origin'
# push の後に push 先を読む / 先頭の push 先の OID だけを見る
ns_start url-after-push multi merge-cleanup.sh 'done <<<"$push_urls"' 'done <<<"$(git remote get-url --push --all origin)"'
ns_start first-oid-only multi merge-cleanup.sh "'\$1 == oid { hit = 1 }" "'NR == 1 && \$1 == oid { hit = 1 }"
if bash "$SCRIPT_DIR/network-stall.sh" "$TARGET"; then
  ok "応答しないサーバーでも止まり続けず、消えた / 残っている / 測れない / push 先が別・複数、の各回を分ける"
else
  bad "応答しないサーバーでの削除 push の回帰"
fi
ns_expect_red no-limit 'push-done: 止まり続けた'
ns_expect_red no-call '既定の 60 秒が削除 push に届いていない'
ns_expect_red hook-leak '別のリポジトリの core.sshCommand が使われていない'
ns_expect_red no-recheck '消えたことを確かめた回を成功にしていない'
ns_expect_red remaining-as-missing '残っている回を PARTIAL にしていない'
ns_expect_red unknown-as-missing '判定できないと表示していない'
ns_expect_red split-as-missing '取得元に無いことを、削除済みと読んだ'
ns_expect_red url-after-push '送っていない場所を測って、削除済みと読んだ'
ns_expect_red first-oid-only '残っている push 先があるのに、競合として読んだ'

# 秒数と ssh の指定（使えない値は既定の 60 へ戻す。利用者が決めた ssh には触らない）。変数の値ではなく、
# git が実際に呼んだ ssh の名前と引数で見る
ns_limits() { # <GIT_HTTP_LOW_SPEED_TIME> [環境変数=値...]
  local secs="$1"
  shift
  : > "$NS_DIR/ssh.log"
  (cd "$NS_DIR/repo" && env -u GIT_SSH_COMMAND -u GIT_SSH PATH="$NS_DIR/bin:$PATH" NS_SSH_LOG="$NS_DIR/ssh.log" \
    GIT_HTTP_LOW_SPEED_TIME="$secs" "$@" bash -euc '. "$1"; ff_git_network_limits; git ls-remote ssh://x.invalid/a >/dev/null 2>&1 || :
      printf "%s|%s\n" "$GIT_HTTP_LOW_SPEED_TIME" "$(cat "$NS_SSH_LOG")"' \
    _ "$NS_LIMITS_LIB" 2>"$NS_DIR/limits.err")
}
NS_LIMITS_LIB="$PLUGIN_ROOT/scripts/lib/git-network-limits.sh"
ff_git_fixture_init "$NS_DIR/repo"
mkdir -p "$NS_DIR/bin"
for ns_ssh in ssh mine; do
  printf '#!/bin/sh\ncase " $* " in *" -G "*) exit 0 ;; esac\necho "%s $*" >> "$NS_SSH_LOG"\nexit 1\n' "$ns_ssh" > "$NS_DIR/bin/$ns_ssh"
  chmod +x "$NS_DIR/bin/$ns_ssh"
done
for ns_value in 7 99999; do
  ns_got="$(ns_limits "$ns_value")"
  case "$ns_got" in
    "${ns_value}|ssh -o ConnectTimeout=${ns_value} -o ServerAliveInterval=$(((ns_value + 3) / 4)) -o ServerAliveCountMax=3 "*" x.invalid git-upload-pack "*)
      if [ ! -s "$NS_DIR/limits.err" ]; then
        ok "GIT_HTTP_LOW_SPEED_TIME=${ns_value} をそのまま使う"
      else
        bad "GIT_HTTP_LOW_SPEED_TIME=${ns_value} で警告が出た"
      fi
      ;;
    *) bad "GIT_HTTP_LOW_SPEED_TIME=${ns_value} が使われていない（${ns_got}）" ;;
  esac
done
for ns_value in 0 -5 1.5 abc 100000; do
  ns_got="$(ns_limits "$ns_value")"
  if [ "${ns_got%%|*}" = 60 ] && grep -qF -- "'${ns_value}'" "$NS_DIR/limits.err"; then
    ok "GIT_HTTP_LOW_SPEED_TIME=${ns_value} は名指しして 60 へ戻す"
  else
    bad "GIT_HTTP_LOW_SPEED_TIME=${ns_value} が 60 へ戻っていない（${ns_got}）"
  fi
done
for ns_owner in GIT_SSH_COMMAND GIT_SSH core.sshCommand; do
  if [ "$ns_owner" = core.sshCommand ]; then
    git -C "$NS_DIR/repo" config core.sshCommand mine
    ns_got="$(ns_limits 7)"
  else
    ns_got="$(ns_limits 7 "$ns_owner=mine")"
  fi
  case "$ns_got" in
    *ConnectTimeout*) bad "利用者が ${ns_owner} で決めた ssh に、指定を足した（${ns_got}）" ;;
    "7|mine "*) ok "利用者が ${ns_owner} で決めた ssh には触らない" ;;
    *) bad "利用者が ${ns_owner} で決めた ssh が使われていない（${ns_got}）" ;;
  esac
done
git -C "$NS_DIR/repo" config --unset core.sshCommand
# 実行できない git-ssh-limited.sh を渡すと、git は通信ごと失敗する。渡さずに、理由を表示する
mkdir -p "$NS_DIR/noexec"
cp "$NS_LIMITS_LIB" "$PLUGIN_ROOT/scripts/lib/git-ssh-limited.sh" "$NS_DIR/noexec/"
chmod -x "$NS_DIR/noexec/git-ssh-limited.sh"
NS_LIMITS_LIB="$NS_DIR/noexec/git-network-limits.sh"
ns_got="$(ns_limits 7)"
case "$ns_got" in
  "7|ssh "*)
    if grep -qF 'git-ssh-limited.sh を実行できないため' "$NS_DIR/limits.err"; then
      ok "git-ssh-limited.sh を実行できない配置では、理由を表示して素の ssh で通信する"
    else
      bad "git-ssh-limited.sh を実行できないことを表示していない"
    fi
    ;;
  *) bad "git-ssh-limited.sh を実行できない配置で、通信できない（${ns_got}）" ;;
esac

if [ "$FAIL" -ne 0 ]; then
  echo "✗ merge-cleanup verify: ${FAIL} 件 fail" >&2
  exit 1
fi
echo "✓ merge-cleanup verify: 全 $PASS 件 pass"
FF_REACHED_END=1
