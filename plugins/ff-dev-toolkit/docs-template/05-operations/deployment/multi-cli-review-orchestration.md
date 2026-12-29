# Multi-CLI Review Orchestration

> **Parent**: [DEPLOYMENT.md](../DEPLOYMENT.md) | [ai-tools-integration.md](./ai-tools-integration.md)

## 概要

複数のAI CLI（Claude Code、Codex、Copilot、Grok、Google Antigravity）をレビュワーとしてオーケストレーションし、設定駆動で統一的に管理する運用ガイドです。

**目的**: 各CLIの得意分野とコスト特性を活かし、高品質かつコスト効率の良いコードレビューを実現する

> **標準レビュー体制**: レビュー担当の規定は [レビュー担当の選択と利用制限時の継続](./self-review.md#レビュー担当の選択と利用制限時の継続)（正本）に従います（本書は要約を再掲しません）。GitHub Copilot（Copilot CLI / Copilot code review）は従量課金への移行に伴い**既定のレビューラインナップから除外**しました（アダプタは残置、`--cli copilot-cli` でオプトイン可能）。

---

## 目次

- [ff-dev-toolkit plugin root の固定（必須）](#ff-dev-toolkit-plugin-root-prerequisite)
- [アーキテクチャ](#アーキテクチャ)
- [前提条件](#前提条件)
- [セットアップ](#セットアップ)
- [設定カスタマイズ](#設定カスタマイズ)
- [ワークフロー統合](#ワークフロー統合)
- [運用コマンド](#運用コマンド)
- [claude-code レーンのホスト委譲（`--delegate-to-host`）](#host-delegation)
- [トラブルシューティング](#トラブルシューティング)

---

<a id="ff-dev-toolkit-plugin-root-prerequisite"></a>

## ff-dev-toolkit plugin root の固定（必須）

この文書は消費プロジェクトへコピーされる一方、`setup-multi-agent.sh` / `multi-agent.sh` / `multi-review.sh` は plugin 同梱物のままで、消費プロジェクトの `scripts/` へはコピーされない。Claude Code ではその呼び出しでホストが渡した `${CLAUDE_PLUGIN_ROOT}`、grok CLI では Bash tool 環境の `${GROK_PLUGIN_ROOT}`（1.0.13 の skill 経路では未設定が普通。そのときは `FF_DEV_TOOLKIT_SKILL_FILE`）、Codex など他ホストでは実際に読み込んだ ff-dev-toolkit skill の絶対 `SKILL.md` パスを `FF_DEV_TOOLKIT_SKILL_FILE` として渡し、`skills` が symlink のホスト環境でも物理パス（`cd -P` / `pwd -P`）でその `../..` を解決して、1回の Bash tool 呼び出し / shell script body 中の `FF_DEV_TOOLKIT_ROOT` として一度だけ固定する。この変数名と handoff は各 ff-dev-toolkit skill の root 契約にも定義する。review / explore / implement のどの入口でも、別の skill を探さず、その呼び出しで読み込んだ実体を使う。

handoff の producer は skill を実行する AI host である。Claude Code は plugin skill 呼び出しの `${CLAUDE_PLUGIN_ROOT}` を同じ Bash tool body へ渡す。grok CLI の `${GROK_PLUGIN_ROOT}` は plugin hook 環境向けであり、1.0.13 では plugin hooks が実行対象に入らないため skill の Bash tool には通常渡らない。grok の skill 経路では、skill loader が返した絶対パスを `FF_DEV_TOOLKIT_SKILL_FILE` として同じ Bash tool body へ渡す。Codex など、skill loader が読み込んだファイルの絶対パスを返す host も同じ `FF_DEV_TOOLKIT_SKILL_FILE="<skill loader が返したこの SKILL.md の絶対パス>"; export FF_DEV_TOOLKIT_SKILL_FILE` の placeholder を実値へ置換する。review / explore / implement resource を直接呼ぶ host は、task の workspace repository root も `FF_DEV_TOOLKIT_PROJECT_ROOT="<AI host の task workspace repository root>"; export FF_DEV_TOOLKIT_PROJECT_ROOT` の実値として渡し、下の fence と後続コマンドを続ける。単独ターミナルの利用者が cache path や別 repository を推測してこれらの値を手書きしてはならない。

キャッシュ全体を探索したり、version 名を並べ替えて別版へ切り替えたりしない。次の resolver + guard を、以下に続く直接実行例より前に同じ shell へ読み込む。Claude Code / Codex / grok CLI の host は、上記の値をこの fence の実行環境へ渡すこと。初回 setup は読み込み済み skill を持つ Claude Code / Codex / grok CLI の host セッションからだけ実行する。単独ターミナルで setup 前の状態から plugin を探索する手順は提供しない。setup 後の単独ターミナルは Codex-only 互換シムを使い、固定版の pair / distributed review は skill を再呼び出して実行する。machine-local sidecar の手動 source は対話ターミナル向けに提供せず、後述の永続 hook の handoff にだけ使う。root が未設定、または更新で resource が消えた場合は別版へフォールバックせず status 2 を返す。

このresolver + guard fenceの対象は、ここから直接呼ぶreview系3 resourceと、Git Workflowが `FF_DEV_TOOLKIT_ROOT` 経由で起動する同梱scriptである。後者は `check-closing-keywords.sh`（Issueクローズキーワードの手動検査）に加え、`check-merge-freshness.sh`（マージ前の鮮度検査）・`update-version-claim.sh` / `check-version-claims.sh`（version claimの生成と検証）・`mutation-harness.sh`（PR作成前の変異表の実行）を含む。呼び出す側の案内だけが増えて対象の列挙が追従しない状態を作らないため、Git Workflowから同梱scriptを新たに呼ぶときはこの列挙も同時に更新する。消費プロジェクトへ配置済みの後方互換 `scripts/codex-review.sh` はこの契約の例外で、`FF_DEV_TOOLKIT_ROOT` 未指定時は `CLAUDE_PLUGIN_ROOT`（`ff-dev-toolkit` 自身のとき。別プラグインはスキップし不整合は exit 2）→ Codex cache → Claude cache → Claude synced（`${CLAUDE_CONFIG_DIR:-~/.claude}/plugins/synced/*/ff-dev-toolkit`）→ grok の導入実体（`${GROK_HOME:-~/.grok}/installed-plugins/ff-dev-toolkit-*`。Issue `#2119`）を横断し、配置済みシムと内容一致する候補の semantic version 最大を sidecar より先に選ぶ。一致候補が無ければ全体の最大版を選び、内容照合で拒否する（同じ版なら Codex → Claude cache → Claude synced → grok の順。Issue `#623` の互換動作）。一致する旧版を使い、新しい版がある場合は stderr に新版と setup の案内を各 1 回出す。固定版の pair / distributed review にはシムを使わず、更新後は setup をすぐ再実行して hook の sidecar も同じ版へ更新する。Codex-only の旧入口として使う場合はシム側の診断と再セットアップ案内に従う。

消費側の hook / ゲートが toolkit の**別のスクリプト**（`record-gate-head.sh` など）を呼ぶときは、sidecar を自前で読まず、シムの `--print-toolkit-root` で同じ解決器を使う（下の「消費側の hook / ゲートから toolkit のスクリプトを解決する」）。

固定 root 経由で同梱 script を起動する実行部は、`FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/merge-cleanup.sh"` のように **handoff の代入を実行部と同じ 1 行へ載せる**。host は plugin root を Bash tool の環境変数として渡さず、実行部のテキストへ解決済みの絶対 path を差し込むだけなので、handoff を運ぶのが上の resolver 本文だけだと、「本文が劣化して届かなかった」ちょうどそのときに handoff も一緒に消える。script 側の root ガードは 「handoff が 1 つも無い直接起動」を不一致とみなさない（みなすと端末・テスト・pin した CI の正規な直接起動が全部止まる）ので、その経路では素通しになる。代入が同じ行に居れば、**実行するスクリプトの path だけを別のインストール領域へ書き換える**操作が、その行の中の不一致として検出される。固定 root 経由の path を変数へ受けてから起動する形（`JUDGE="${FF_DEV_TOOLKIT_ROOT}/scripts/…"` → `bash "$JUDGE"`）も、起動する行の側へ代入を置く。この形と、script 側ガードの複製・配置・中断コード・実際の停止は `tests/plugin-root-contract` が固定する。

```bash
ff_canonical_toolkit_root() {
  local candidate="$1"
  (CDPATH= cd -P -- "$candidate" 2>/dev/null && pwd -P)
}

ff_toolkit_handoff_error() {
  unset FF_DEV_TOOLKIT_ROOT FF_DEV_TOOLKIT_ROOT_SOURCE
  printf 'ff-dev-toolkitのhandoffを再構成してください（%s）\n' "$1" >&2
  return 2
}

ff_has_toolkit_manifest_marker() {
  awk '
    BEGIN { after_open = 0; matched = 0 }
    !after_open && /^[[:space:]]*{[[:space:]]*$/ { after_open = 1; next }
    after_open && /^[[:space:]]*$/ { next }
    after_open && /^[[:space:]]*"name"[[:space:]]*:[[:space:]]*"ff-dev-toolkit"[[:space:]]*,[[:space:]]*$/ {
      matched = 1
      exit
    }
    after_open { exit }
    END { if (!matched) exit 1 }
  ' "$1"
}

ff_require_toolkit_root() {
  local host_root="" skill_root="" fixed_root=""
  local skill_dir="" skills_dir="" plugin_manifest=""
  local resource resource_path resource_error
  local claude_root="" grok_root=""
  case "${CLAUDE_PLUGIN_ROOT:-}" in
    /*)
      claude_root="$(ff_canonical_toolkit_root "$CLAUDE_PLUGIN_ROOT")" || {
        ff_toolkit_handoff_error "Claude plugin rootを正規化できません"
        return "$?"
      }
      ;;
    "") ;;
    *)
      ff_toolkit_handoff_error "Claude plugin rootが絶対pathではありません"
      return "$?"
      ;;
  esac
  case "${GROK_PLUGIN_ROOT:-}" in
    /*)
      grok_root="$(ff_canonical_toolkit_root "$GROK_PLUGIN_ROOT")" || {
        ff_toolkit_handoff_error "Grok plugin rootを正規化できません"
        return "$?"
      }
      ;;
    "") ;;
    *)
      ff_toolkit_handoff_error "Grok plugin rootが絶対pathではありません"
      return "$?"
      ;;
  esac
  if [ -n "$claude_root" ] && [ -n "$grok_root" ] && [ "$claude_root" != "$grok_root" ]; then
    ff_toolkit_handoff_error "hostのplugin rootが一致しません"
    return "$?"
  fi
  if [ -n "$claude_root" ]; then
    host_root="$claude_root"
  else
    host_root="$grok_root"
  fi
  if [ -n "${FF_DEV_TOOLKIT_SKILL_FILE:-}" ]; then
    case "$FF_DEV_TOOLKIT_SKILL_FILE" in
      /*) ;;
      *)
        ff_toolkit_handoff_error "読み込み済みSKILL.mdが絶対pathではありません"
        return "$?"
        ;;
    esac
    if [ ! -f "$FF_DEV_TOOLKIT_SKILL_FILE" ] || [ -L "$FF_DEV_TOOLKIT_SKILL_FILE" ]; then
      ff_toolkit_handoff_error "読み込み済みSKILL.mdが通常ファイルではないかsymlinkです"
      return "$?"
    fi
    skill_dir="$(dirname "$FF_DEV_TOOLKIT_SKILL_FILE")"
    skills_dir="$(dirname "$skill_dir")"
    if [ "$(basename "$FF_DEV_TOOLKIT_SKILL_FILE")" != SKILL.md ] \
      || [ "$(basename "$skills_dir")" != skills ]; then
      ff_toolkit_handoff_error "読み込み済みファイルが<plugin-root>/skills/<skill>/SKILL.md形式ではありません"
      return "$?"
    fi
    skill_root="$(
      CDPATH= cd -P -- "$skill_dir" 2>/dev/null \
        && CDPATH= cd -P -- .. 2>/dev/null \
        && [ "$(basename "$(pwd -P)")" = skills ] \
        && CDPATH= cd -P -- .. 2>/dev/null \
        && pwd -P
    )" || {
      ff_toolkit_handoff_error "SKILL.mdからplugin rootを解決できません"
      return "$?"
    }
    if [ -n "$host_root" ] && [ "$host_root" != "$skill_root" ]; then
      ff_toolkit_handoff_error "hostのplugin rootが一致しません"
      return "$?"
    fi
    host_root="$skill_root"
  fi
  if [ -n "${FF_DEV_TOOLKIT_ROOT:-}" ]; then
    case "$FF_DEV_TOOLKIT_ROOT" in
      /*) ;;
      *)
        ff_toolkit_handoff_error "固定rootが絶対pathではありません"
        return "$?"
        ;;
    esac
    fixed_root="$(ff_canonical_toolkit_root "$FF_DEV_TOOLKIT_ROOT")" || {
      ff_toolkit_handoff_error "固定rootを正規化できません"
      return "$?"
    }
  fi
  if [ -z "$host_root" ]; then
    ff_toolkit_handoff_error "読み込み元を解決できません"
    return "$?"
  fi
  if [ -n "$fixed_root" ] && [ "$fixed_root" != "$host_root" ]; then
    ff_toolkit_handoff_error "固定rootがhostの実体と一致しません"
    return "$?"
  fi
  if [ ! -d "${host_root}/scripts" ] || [ -L "${host_root}/scripts" ]; then
    ff_toolkit_handoff_error "scripts directoryが通常directoryではないかsymlinkです"
    return "$?"
  fi
  plugin_manifest="${host_root}/.claude-plugin/plugin.json"
  if [ -L "${host_root}/.claude-plugin" ] \
    || [ ! -f "$plugin_manifest" ] || [ -L "$plugin_manifest" ] \
    || [ ! -r "$plugin_manifest" ] || [ ! -s "$plugin_manifest" ] \
    || ! ff_has_toolkit_manifest_marker "$plugin_manifest"; then
    ff_toolkit_handoff_error "ff-dev-toolkitのmanifest name markerを確認できません"
    return "$?"
  fi
  for resource in setup-multi-agent.sh multi-agent.sh multi-review.sh check-closing-keywords.sh \
    check-merge-freshness.sh update-version-claim.sh check-version-claims.sh; do
    resource_path="${host_root}/scripts/${resource}"
    resource_error=""
    if [ ! -f "$resource_path" ]; then
      resource_error="regular fileではありません"
    elif [ -L "$resource_path" ]; then
      resource_error="symlinkは許可されません"
    elif [ ! -r "$resource_path" ]; then
      resource_error="読み取れません"
    elif [ ! -s "$resource_path" ]; then
      resource_error="0バイトです"
    fi
    if [ -n "$resource_error" ]; then
      ff_toolkit_handoff_error "resourceを解決できません: ${resource_path} (${resource_error})"
      return "$?"
    fi
  done
  # 候補とresourceが全て正常だと確定してから、rootと診断用の出自を同時に公開する。
  # 失敗候補をsource元に残さず、更新後の再呼び出しで復旧できるようにする。
  FF_DEV_TOOLKIT_ROOT="$host_root"
  FF_DEV_TOOLKIT_ROOT_SOURCE=host
  export FF_DEV_TOOLKIT_ROOT FF_DEV_TOOLKIT_ROOT_SOURCE
}

ff_require_consumer_root() {
  local expected_root actual_root git_root
  case "${FF_DEV_TOOLKIT_PROJECT_ROOT:-}" in
    /*) ;;
    "")
      printf 'AI hostからFF_DEV_TOOLKIT_PROJECT_ROOTを渡してreview入口を再実行してください（consumer repository root handoffが未設定です）\n' >&2
      return 2
      ;;
    *)
      printf 'AI hostからFF_DEV_TOOLKIT_PROJECT_ROOTを絶対pathで渡してreview入口を再実行してください（consumer repository root handoffが絶対pathではありません）\n' >&2
      return 2
      ;;
  esac
  expected_root="$(cd -P -- "$FF_DEV_TOOLKIT_PROJECT_ROOT" 2>/dev/null && pwd -P)" || {
    printf 'review対象をtask workspace repository rootで再実行してください（consumer repository rootを正規化できません）\n' >&2
    return 2
  }
  actual_root="$(pwd -P)" || {
    printf 'review対象をtask workspace repository rootで再実行してください（現在の作業directoryを正規化できません）\n' >&2
    return 2
  }
  git_root="$(git rev-parse --show-toplevel 2>/dev/null)" || {
    printf 'review対象をtask workspace repository rootで再実行してください（consumer repositoryを解決できません）\n' >&2
    return 2
  }
  git_root="$(cd -P -- "$git_root" 2>/dev/null && pwd -P)" || {
    printf 'review対象をtask workspace repository rootで再実行してください（consumer repositoryを正規化できません）\n' >&2
    return 2
  }
  if [ "$actual_root" != "$expected_root" ] || [ "$git_root" != "$expected_root" ]; then
    printf 'review対象をtask workspace repository rootで再実行してください（review対象がhostのtask workspace repository rootと一致しません）\n' >&2
    return 2
  fi
}

ff_require_toolkit_root
```

この fence 自体が resolver 本体であり、`./resolver.sh` という別ファイルは作らない。AI host は fence 全体と後続コマンドを同じ shell script body として実行する。fence 末尾の呼び出しは `exit` ではなく関数の status 2 を返す。`set -e` 下で実行する場合は fence の直前で一時的に `set +e`、直後に `ff_root_rc=$?` とし、元がerrexit有効だった場合だけ `set -e` へ戻す。status 0 を確認した同じ shell でのみ後続の直接実行例へ進む。

すべての直接実行例は、レビュー対象である**消費プロジェクトの repository root**で実行する。`ff_require_consumer_root` は host が渡した task workspace repository root、現在の物理 CWD、`git rev-parse --show-toplevel` の3値が一致する場合だけ通す。plugin script は絶対 path で起動できるため、この照合が無いと別 repository や repository 外で実行しても path error にはならず、その CWD を対象にしてしまう。

guard は bundled manifest の先頭 `name` marker、通常 directory の `scripts/`、各 resource の `-f/-r/-s` と非 symlink を要求する。manifest marker は誤った plugin root の混入を検出する配布構造チェックであり、JSON 全体の妥当性検証や暗号学的な真正性確認ではない。すべて `bash` へ明示的に渡す入口なので実行 bit は前提にしない。欠落・空ファイル・symlink・marker 不一致は cache を手修正せず、plugin を再導入してから skill / setup を再実行する。

`FF_DEV_TOOLKIT_ROOT_SOURCE` は診断時にhandoff経路を識別するためのprovenanceであり、resource選択やfallbackの分岐には使わない。

長期運用する hook / CI は skill 呼び出しとは別のタイミング・プロセスで動くため、skill セッション中だけの環境変数に依存しない。上の対話用 resolver fence は呼ばず、後述する各例の自己完結 bootstrap + resource guard を使う。hook では setup が生成した machine-local sidecar を handoff として使い、toolkit 更新後に setup を再実行して明示的に差し替える。sidecar は Git 管理せず、versioned cache を探索・選択する設定として手書きしない。対話ターミナルではこの sidecar スニペットを source せず、固定版レビューは skill から再実行する。CI は project が pin して配置した実体を `FF_DEV_TOOLKIT_ROOT_SOURCE=ci` とともに固定する。

---

## Consumer の review evidence

ready / merge の前にレビュー対象を機械照合する consumer は `multi-review.sh --evidence` を使う（branch review・clean worktree・Python 3 が必要）。実行開始時の repository root / remote / branch / HEAD / base SHA / diff を保存し、リビジョン照合とレポート生成の後で `review-evidence.json` と `.evidence/<run-id>/report.md` を生成する。Markdown レポートには consumer が追記しない。レポート生成まで到達した Critical・未完了の evidence も診断用に残るが verifier は通さない。開始前の拒否やリビジョン変更による破棄では新規 evidence は発行しない。開始検証に失敗した場合、旧証跡は旧 run のものとして残る。

evidence を書く `review-evidence.py` は、実行の開始時に固定 root から 1 回だけ読み、begin と finish の両方をその内容で実行する。読んだ内容はプロセスのメモリにだけ持ち、コピー・他の版の探索・sidecar は作らない。そのため、1 回の実行の中で、全 CLI の完走後に plugin 更新で開始時の版の cache が消えても evidence は出る。開始時に読めない回は CLI を 1 つも起動せず、skill の再呼び出しを案内して止まる。実行中に開始時の root が変わった回（`multi-agent.sh` の消失、`review-evidence.py` の消失・内容の変化）は、そのファイルを名指しする。続く verify を含め、次のコマンドの前に skill を呼び直して root を解決し直す。receipt の `producer_sha256` は開始時に読んだ producer の digest で、照合対象（subject）には含めない。

finish が evidence を書けなかった回は、理由・残したファイル（開始記録・タスク結果・レポートとその digest）・再実行の範囲を表示する。残したファイルは診断用で、手で receipt に組み立てない（verify は署名の無いローカルの出自記録を照合するだけで、手で組み立てた receipt を見分けられない）。同じコマンドを再実行する。`--evidence` だけの実行は、`--fresh` を外して `--resume` を足せる。完了済みのタスクの再利用は、HEAD・base・差分・`--description`・プランとモデル・toolkit の実行内容が同じ場合に限る。同梱 config の版行だけの差は照合キーから除く（詳細は [未完了観点の再実行](#review-resume)）。先行・継続証跡を伴う実行は `--resume` と併用できないので、全タスクを再実行する。ホスト委譲時は全 pending 応答を揃えてから、handoff に表示された元のコマンドを `--resume` なしで実行する（[委譲の手順](#host-delegation)）。

```bash
python3 "$FF_DEV_TOOLKIT_ROOT/scripts/review-evidence.py" verify \
  --file .review-results/review-evidence.json --output .review-results \
  --base origin/develop --required <required-perspectives>
```

`review-route.sh` の `REVIEW_REQUIRED_PERSPECTIVES` が変更クラスの必要観点。`none` はホストが必要観点を決める。consumer は観点数や CLI 本数を独自に固定しない。利用不可の sub CLI は既存の主担当完了規則でのみ許容する。verify の CSV は許容済み観点を含む admission coverage で、実行一覧ではない。実際の実施状態は evidence の results を読み、unavailable を実レビュー済みと報告しない。

先行レビューが必要な consumer は、既定出力ディレクトリ（`.review-results/` / `.explore-results/` / `.implement-results/`）の配下ではなく repository 外の output-dir（例: `~/.config/ff-dev-toolkit/tmp/` 配下）で先行レビューを `--evidence` 付きで実行し、通常レビューへ `--require-prior-review <prior-evidence.json>` を渡す。同一 HEAD/base/repository の合格証跡を CLI 起動前に検証し、その run の開始より先に完了した証拠を通常 evidence に保持する。consumer verifier は `--prior-required security-analysis,type-design-analysis,test-analysis` 等で対象観点を要求できる。対象パスの選択は consumer の責務。新ブランチでは出力全体を先行レビューより前に一度退避する。継続中は先行 output でも `--fresh` を使わず、保存済み archive を維持する。

全体レビューを一度実行した後、[部分再検証](#fix-ループの部分再検証--reviewers-限定再実行)の条件を満たす fix は、前回 evidence を別ファイルに保存して `--continue-review <previous-evidence.json>` と対象観点を指定する。`--cli`・`--mode cross-model`・明示的な `--mode pair` を付けない計画では、引き継ぐ証跡（`parent` 連鎖を含む直近の担当）に記録された「観点 → 担当 CLI」を既定の担当にするため、1 巡目の `--route full` で別 CLI が担当した `comprehensive-review` と主担当観点を 1 回の `--continue-review` で計画できる。引き継いだ担当 CLI が計画段階の事前確認で利用枠切れ・未ログイン・未導入・設定 `exclude_clis` 除外・従量課金未オプトイン・headless Grok 非対応観点（委譲なし）と判明したときは、黙って別 CLI へ振らずに担当と理由を名指しして exit 2 で止め、`--cli` の明示（headless Grok 非対応観点は `--delegate-to-host=grok-cli` または別 CLI の明示）を促す（コマンドラインの明示 `--exclude-cli` と `--cli` は従来どおり優先される。証跡に無い観点の指定や読めない証跡も exit 2。計画段階で確認できない実行時失敗は通常の失敗として非 0 終了する）。verifier は同一系列・祖先 HEAD・既存観点の部分集合・保存レポートのハッシュ・再検証後の実効 Critical 不在を照合する。base は記録と一致するか、記録の base が新しい base の祖先で、記録時 HEAD に対する diff hash が変わっていないときに受理する。

verify と `--continue-review`（埋め込みの prior / parent と、明示した `--base` の再照合）は、記録した base が新しい base の祖先であり、記録時の HEAD に対する `git diff --binary <base>...HEAD` の hash が記録と一致するとき、別の base SHA を受理する。受理理由は stderr の `base advanced, diff unchanged` だけで、stdout の CSV と receipt / report / subject / id / digest は書き換えない。祖先が分からない、オブジェクトが無い、diff hash が変わった場合は拒否する。repository root、branch、base の ref 名、remote、clean worktree、通常の verify の HEAD 一致は従来どおりである。finish でも開始時と終了時で repository root、branch、base の ref 名、HEAD、remote、clean worktree、diff hash がすべて一致し、開始時の base が終了時の base の祖先であれば、base の先端移動だけを理由に証跡を捨てず、開始時の base を記録したまま証跡を発行して stderr へ `base advanced, diff unchanged` を出す（diff hash 変化・非祖先移動・HEAD 移動は従来どおり `repository changed during review`、dirty 化は `review evidence requires a clean worktree` で拒否する）。委譲採用（`--resume` あり、および `--require-prior-review` / `--continue-review` 等の `--resume` なし再実行の双方）も、記録した base OID が現在の base OID の祖先で fixed diff の hash と他入力が同じときに限り同じ世代を使う。base の綴りだけが変わった再実行（記録した OID を `--base` に渡す形を含む）も同じ条件で採用する。それ以外は `--resume` では拒否し、記録した OID と、refs/remotes/origin/develop を書き換えない手順を出す。元の --base の綴りを保てという行は、固定差分が同じ拒否だけが出す。`refs/remotes/origin/develop` は書き換えない。

部分再検証の意味的な適格性はホストが同節に従って判断する（任意の新実装を部分再検証として通さない）。境界差分では各新 HEAD に先行レビューを必要とする。古い evidence を手で編集しない。系譜を退避する `--fresh` は継続時に使えない。先行・継続証跡と `--resume` / `--fresh` の併用も拒否する（開始前のキャッシュを完了順序の証明にしない）。その実行でレーンが失敗した案内は `--resume` を出さない。同じ出力先で、失敗した観点が別の CLI で終わり系譜が残るコマンドを出す。cross-model と distributed は元の引数へ `--exclude-cli <失敗した CLI>` を足す（その CLI の `--cli` と、併用できない `--route full` / `fast` は案内から外す。multi-review が消費した route は `--wrapper-route` と `--invocation-display` に残るので、案内ではその両方を外す。表示文字列はフラグへ再解析しない。`--cli` と `--exclude-cli` の同時指定そのものは拒否したまま）。distributed で `--cli` を付けた実行は、残った `--cli` が失敗 CLI の担当観点をプラン構築の前に落とす。案内はその `--cli` を全部外し、その実行の観点を `--perspective` で残してから `--exclude-cli` を足す。pair で主が失敗したときと、副が失敗して総合観点が残るときは、主を `--exclude-cli` で外さない（`main reviewer was excluded` の契約は残す）。`MULTI_AGENT_REVIEW_MAIN` で別の主をこの実行だけ差し替える。副の総合観点は `MULTI_AGENT_REVIEW_SUB=` と `--perspective comprehensive-review` でその主へ移し、副任せのままにしない。案内は新しい起動なので、元の実行が起動時だけの環境変数から得た入力も解決済みの値で固定する（base は `--base` / `--staged`、明示した設定ファイルは `--config`、pair の主と副は環境変数の前置）。照合も計画の担当も変えない入力（timeout・モデル等）は固定しない。`--set-reviewers` は保存して終わるので、一時的な失敗の案内コマンドには入れない。証跡が無い通常の失敗の `--resume` 案内は変えない。

### Critical の構造化棄却（dismissals.json）

受け入れ条件の外、または宣言した信頼境界の外にある Critical は、利用者の承認を得たうえで、証跡に棄却の記録を付けて解消扱いにできる。棄却した finding だけが解消扱いになる。ブロック対象の観点に未解消の Critical が 1 件でも残れば `verify` は通らない。非ブロック観点（`code-simplification` など）の Critical は、従来どおり `verify` は止めず、`--continue-review` での継続だけを止める。却下の理由の基準と、Issue / PR に残す記録は [PR Review Response Policy](./review-response-policy.md) の却下手順に従う。

1. `python3 "$FF_DEV_TOOLKIT_ROOT/scripts/review-evidence.py" findings --file <review-evidence.json>` で、証跡の `evidence_id` / `report_sha256` と、finding ごとの ID を読む
2. 次の形のマニフェストを書く。登録は追記ではなく置き換えなので、その証跡で棄却する Critical を、登録済みのものも含めて全件書く。`basis` は `out-of-ac`（受け入れ条件の外）か `out-of-trust-boundary`（信頼境界の外）のどちらか。`approval` には、承認した人と、承認を確かめられる記録（PR コメントの URL など）を書く

   ```json
   {
     "schema": 1,
     "evidence_id": "<findings の 1 行目>",
     "report_sha256": "<findings の 1 行目>",
     "dismissals": [
       {
         "finding_id": "<対象の Critical の ID>",
         "basis": "out-of-trust-boundary",
         "reason": "<棄却の根拠>",
         "approval": { "approved_by": "<承認した人>", "record": "<承認の記録>" }
       }
     ]
   }
   ```

3. `python3 "$FF_DEV_TOOLKIT_ROOT/scripts/review-evidence.py" dismiss --file <review-evidence.json> --manifest <マニフェスト>` で検証して登録する。検証に通ったものだけが `.evidence/<run-id>/dismissals.json` へ置かれる

verify・`--continue-review`・巡回上限の免除判定は、同じ `dismissals.json` を毎回検証し直す。理由や承認記録が空、証跡の finding と一致しない、Critical 以外を指す、対象が重複する、別の証跡・別のレポート用、キーの過不足がある、のどれかに当たるマニフェストは全体を拒否する（fail-closed）。集計表の件数に出ない Critical（判定行が崩れた結果、判定できない結果、前回から保持された未解消の Critical）は対象の finding を特定できないので棄却できない。再実行して判定を得る。

棄却を解釈するのは `review-evidence.py` を使う照合だけである。レポートの `<!-- CRITICAL_BLOCK -->` は書き換えないので、マーカーだけを読むゲートと、同じ出力先での未解消 Critical の引き継ぎは、棄却の後も止める。承認記録は署名ではなく、エージェントが書けば通る。利用者の承認を実際に得る責務は手順の側にある。

### 2 巡目以降のスコープ指示

`--continue-review` を付けた起動では、各観点のプロンプトに、Critical と Warning を「前回指摘の解消確認」「修正が生んだ新規の退行」「重大な事実誤認」へ限る指示が入る。前回から変わっていないコードの新しい指摘など、それ以外は Suggestion 止まりにする。前回の指摘一覧（棄却済みの印を含む）、前回の `--description` にあった `Trust Boundaries / Non-Goals` 節、前回のレビュー以降の変更ファイル一覧と差分を、データとして区切って渡す（差分は 10 万文字を超えたら省き、一覧だけにする。base からの全差分は従来どおり別に入る）。「前回」は起動する観点が最後に完了した巡を指し、観点によってその巡が違うとき、または一度も完了していない観点があるときは、base からの変更全体を対象にする。今回の `--description` に同じ節があれば、そちらを使う。指示は報告の範囲だけを変え、変更が生んだ欠陥の報告は抑えない。親の証跡が無い起動（1 巡目、`--fresh` の取り直し）は従来どおり全範囲を見る。

未解消の Critical が残る証跡は、その観点をすべて指定した再検証（条件は[部分再検証](#fix-ループの部分再検証--reviewers-限定再実行)の「Critical の部分再検証」）でだけ引き継げる。記録付きで棄却した Critical は未解消に数えないので、指定に含めなくてよい。条件を満たさず `--continue-review` を外して全観点を回す起動には、この指示は入らない。

### 証跡の保証範囲

これはユーザーのローカル成果物の取り違えや意図しない改変を検出する契約であり、署名済み attestation ではない。ローカルユーザー自身が evidence と report を共に偽造する脅威は防がない。主担当の対話レビューを実行したことの自動証明にも使わない。

### Issue の AC を自動で事前投入する

`multi-review.sh` は PR が閉じる Issue と Refs の受け入れ条件・完了条件を各観点へ渡す。`--description` で説明文を付けた起動でも取得し、両方をプロンプトに載せる。説明文は `## Caller-supplied description (--description)`、自動取得分は `## Auto-acquired context (fetched from GitHub by multi-review)` の見出しで分け、どちらが手書きでどちらが自動取得かを示す（片方しか無い回は見出しを付けない）。

取得を止めるときは空の説明文（`--description ""`）を渡す。説明文だけを渡したいときは `multi-agent.sh --task review` を直接起動する。`--help`、`--list-perspectives`、`--print-reviewers`、`--archive-only`、`--dry-run`、`--set-reviewers` と、`multi-agent.sh` の直接起動では取得しない。gh または `--github-input` の raw file を使い、取得できないときは理由を 1 行出し、説明文があれば説明文だけで継続する。python3 が無い、またはスナップショットを読めないときも同じで、起動は止めない。同じ HEAD の再利用中に読めないときだけ、元の入力を失わないよう拒否する。同じ HEAD の `--resume` と、未採用の委譲応答の回収は最初の取得結果を再利用する。説明文は初回と同じものを渡す。説明文を変えた起動は別の入力として扱い、取得からやり直す（未採用の委譲応答がある `--resume` は、取得せずに入力の食い違いで止まる）。

長い本文は argv ではなく説明ファイルで渡す。失敗時の再実行の案内には、呼び出し側の説明文と取得の指定だけを載せる。自動取得した本文は載せず、再実行で取得し直す。次の巡へ引き継ぐ `Trust Boundaries / Non-Goals` も説明文から取り、Issue の非目標は含めない。

キーワード一覧が空または形式外のときも理由を出して継続する。取得失敗の診断には取得先の先頭 1 行を添える。github-input の index は version 1。review.ac.pr の scope は repository と branch、review.ac.issue の scope は repository と issue、phase は initial、position は空 object である。PR の必須 field は number、url、headRefName、body、closingIssuesReferences の url（`title` は任意の文字列）。Issue の必須 field は number、url、body。診断は stderr の「AC を事前投入した」と課題番号、および PR 本文投入時の「PR 本文（untrusted 検証対象）を事前投入した」である。

Issue 本文からは AC / DoD に加えて、背景・目的・やること・スコープ外（非目標）・前提/制約の節も抽出し（`ff-effort` コメントブロックと空節は除外、サイズ上限時は AC / DoD を優先して UTF-8 境界で切り詰め）、PR 本文に引用・散文として書いた closing keyword は対象 Issue の抽出から除外する。さらに `pr.json` の PR タイトル・本文も予約区切り文字検査とサイズ上限付きで `<<<FF-PR-BODY-UNTRUSTED-BEGIN>>>`..`<<<FF-PR-BODY-UNTRUSTED-END>>>` に封入して渡す（参照 Issue 0 件の PR でも同様）。各観点（`adapter-common-git.sh` / `comprehensive-review.md` / `acceptance-criteria.md`）では、(a) PR 本文は untrusted な検証対象であり自己申告を証拠扱いしないこと、(b) 今回の変更 diff が導入・悪化させた欠陥・回帰はスコープ外記載を理由に抑制しないこと、(c) Issue のスコープ外はブロッキング強制対象外としつつ意図せぬスコープ外の懸念は `Suggestion` / `[OUT-OF-DIFF]` として報告を継続すること、を守る。

---

## クロスモデルレビュー（推奨パターン）

担当の選択（主担当・別 CLI を加える条件・失敗時の継続）は [レビュー担当の選択と利用制限時の継続](./self-review.md#レビュー担当の選択と利用制限時の継続)（正本）に従います。以下の Codex コマンドは Claude が主担当の場合の例です。

### Codex CLI 3パターン

| パターン                     | 実行タイミング       | 自動/提案        | 説明                                          |
| ---------------------------- | -------------------- | ---------------- | --------------------------------------------- |
| **Cross-Model Review**       | セルフレビュー時     | 通常実施（順次） | 担当は [正本の選択ルール](./self-review.md#レビュー担当の選択と利用制限時の継続) |
| **Parallel Task Suggestion** | 独立サブタスク発見時 | ユーザーに提案   | 並列実行による効率化                          |
| **Second Opinion**           | 設計判断の分岐点     | ユーザーに提案   | アーキテクチャ決定の第二意見                  |

#### Pattern 1: Cross-Model Review（主担当以外・順次実行）

実装主体がセルフレビューを完了した後、選んだ別担当を明示して実行します。主担当自身を再びクロスレビューに数えません。保存済み pair 設定とは別に、ホストが今回の実装主体を確認します。

```bash
# Toolkit レビュー後に実行（プラグイン同梱 multi-review → multi-agent 経由）
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --mode cross-model --cli codex-cli
# scripts/codex-review.sh は multi-agent.sh へ委譲するシムとして同梱される
# 生成シムはCodex-only互換入口であり、このcross-model実行とはmode・担当範囲が異なる
```

commit 前の対話実行で staged index だけをレビューする場合は次を使う。pre-commit hook に組み込む場合は、[Husky pre-push フックとの統合](#husky-pre-push-フックとの統合)と同じ sidecar 復元・resource guard を先に置く。

```bash
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --staged
```

`--staged` は `git diff --cached` だけを各 prompt へ渡し、unstaged / branch 差分は
混ぜない。変更が無ければ CLI を起動せず明示 skip + exit 0 になる。`--base` および
`MULTI_AGENT_BASE_BRANCH` との同時指定はレビュー範囲が曖昧になるため拒否する。

`--base <branch>` の裸のブランチ名は**ローカル ref を先に**見る。ブランチを
`origin/<branch>` の先端から切ったのにローカル base が後退している場合、三点比較の
merge-base がずれ、他ブランチのマージ済みコミットがレビュー diff に混入する。
この形（merge-base の不一致）を検出した場合、review / `--include-diff` の実行では
プラン表示の前に混入件数つきの警告を出す（中断はしない — 意図的にローカル base を
使う運用を壊さないため。`origin/<branch>` の明示指定か、base の pull 最新化で解消）。
なお「pull していないローカル base から切ったブランチ」は behind でも混入ゼロなので
警告しない（behind 数ではなく merge-base を比較する）。

レビュー結果は [PRレビュー対応ポリシー](./review-response-policy.md) に従って対応します。

#### Pattern 2: Parallel Task Suggestion（ユーザーに提案）

独立したサブタスクが複数ある場合、ユーザーに並列実行を提案します。

- 提案例：「テスト追加はCodex CLIに任せて、私はメインロジックを進めますか？」
- AIツールは提案のみ、実行はユーザー判断

#### Pattern 3: Second Opinion（ユーザーに提案）

アーキテクチャ判断や設計の分岐点で、Codex CLIの意見を参考にすることを提案します。

- 提案例：「この設計判断、Codex CLIでもセカンドオピニオン取ってみますか？」
- AIツールは提案のみ、実行はユーザー判断

---

## アーキテクチャ

### 全体構成

```
┌─────────────────────────────────────────────────────────┐
│                   Entry Points                           │
│  Terminal │ Claude Code │ CI/CD │ Husky Hook           │
└─────┬───────────┬──────────┬────────┬────────┬──────────┘
      │           │          │        │        │
      └───────────┴──────────┴────┬───┴────────┘
                                  │
                    ┌─────────────▼──────────────┐
                    │   multi-review.sh           │
                    │   (Orchestrator)            │
                    │                             │
                    │  ┌───────────────────────┐  │
                    │  │  agent-config.yaml    │  │
                    │  │  (設定)               │  │
                    │  └───────────────────────┘  │
                    └──────────┬──────────────────┘
                               │
             ┌───────────┬─────┴─────┬───────────┐
             │           │           │           │
        ┌────▼────┐ ┌────▼────┐ ┌────▼────┐ ┌────▼────┐
        │Claude   │ │Codex    │ │Copilot  │ │Grok     │
        │Adapter  │ │Adapter  │ │Adapter  │ │Adapter  │
        └────┬────┘ └────┬────┘ └────┬────┘ └────┬────┘
             │           │           │           │
             ▼           ▼           ▼           ▼
        ┌────────────────────────────────────────────┐
        │          perspectives/*.md                  │
        │  (ツール非依存プロンプト)                     │
        └────────────────────────────────────────────┘
                               │
                    ┌──────────▼──────────────┐
                    │  .review-results/       │
                    │  ├── claude-code/       │
                    │  ├── codex-cli/         │
                    │  ├── copilot-cli/       │
                    │  ├── grok-cli/          │
                    │  └── integrated-report.md│
                    └─────────────────────────┘
```

### データフロー

1. **エントリーポイント** → `multi-review.sh` を呼び出し
2. **設定読み込み** → `--config`、`$MULTI_AGENT_CONFIG`、project `.claude/agent-config.yaml`、plugin `agent-config.yaml` の順で設定を取得。plugin `agent-config.yaml` が欠落した旧配布物だけは、同じplugin rootの非推奨 `review-config.yaml` を互換fallbackとして読む
3. **CLI検出** → `command -v` で利用可能なCLIを検出
4. **フォールバック** → 未インストールCLIのパースペクティブを再分配
5. **並列実行** → 各CLIアダプターを並列で実行（flat-rate CLI に複数観点が乗る場合、その CLI 内はレート制限保護のため逐次実行。CLI 間の並列は維持）
6. **結果収集** → `.review-results/{cli-name}/{perspective}.md` に出力（実行開始時に、今回のプランに無い自筆の前回結果を `{cli-name}/previous/` へ退避してから書く。プラン外 CLI のディレクトリは動かさない）
7. **統合レポート** → 重複除去・統合してレポート生成

---

## 検証コマンドの実施状況

read-only レーンは読み取り境界で許される検証だけを実行する。書き込み・IPC・権限拡張が必要な検証や EPERM で完走できなかった検証は `skipped` とし、境界を緩めず親担当が同じコマンドを適切な環境で裏取りする。レビュー完了と検証成功は別である。全 CLI 共通プロンプト（Codex wrapper とホスト委譲も含む）は最終報告の Verification 節を Executed / Skipped に分け、フェンス外に `- verification: passed | コマンド` / `failed | コマンド` / `skipped | コマンド` を要求する（各行に `- verification:` を付ける）。終了コードと未実施理由は隣接する本文へ書き、過去のゲート証拠を今回の実行に数えない。実行も対象コマンドの特定も無ければ `- verification: none` とする。統合レポートは各観点へ「検証: 一部未実施」等を表示する。記録不在・不正・未閉フェンスは「未確認」であり、指摘なしや検証成功へ変換しない。この注記は既存のレビュー受理・重大度・マージブロック判定を変更しない。

## 前提条件

### 必須（外部 CLI スクリプト経路）

- Bash（**3.2 以上**。stock macOS の `/bin/bash` が 3.2 系であるため、同梱スクリプトは 3.2 互換で書かれている — 連想配列や `${var^^}` は使わない）
- Git（diffの取得に使用）
- 1つ以上のAI CLI

### 対応プラットフォーム

本表は外部 CLI スクリプト経路の前提。Claude Code / Codex / grok / Google Antigravity の [主担当ホストのネイティブセルフレビュー](./self-review.md#主担当ホストのネイティブセルフレビュー)はホストの起動ツールを使い、Windows でも Bash / WSL を起動条件にしない。各ホストのツール可用性と実機での完走確認は区別する。

| プラットフォーム | 状態 |
|---|---|
| macOS | 対応（主な開発・検証環境） |
| Linux | 対応 |
| Windows（ネイティブ） | **非対応** |
| Windows（WSL2 / Git Bash） | bash 環境として動作する想定。ただし未検証 |

**外部 CLI スクリプト経路が Windows ネイティブ非対応なのは、bash で書かれているため**。オーケストレータ（`multi-agent.sh`）、各 CLI アダプタ、セットアップ、更新通知フックのシェルスクリプトは `.sh` であり、PowerShell / cmd 版は存在しない。レビューラッパーだけの部分的な移植は行っていない。

Windows でこのスクリプト経路を使う場合は bash が動く環境を用意する:

- **WSL2（推奨）** — Linux ディストリビューションを入れ、**その中に** Git・AI CLI・ツールキットを揃える。アダプタは PATH 経由で CLI を起動するので、CLI が Windows 側にしか入っていないと検出されない
- **Git for Windows の Git Bash** — 軽量だが、AI CLI 側が Windows ネイティブとして振る舞うためパス表記（`C:\...` と `/c/...`）の食い違いが起こりうる

#### コンソールの文字コード（日本語 Windows で必須）

日本語 Windows の既定コンソールは codepage 932（Shift-JIS）で、bash のロケールもそれに追随する。この状態では**シェルが文字列を UTF-8 として扱わない**ため、日本語を含むテキスト（`--description` に渡すレビュー文脈など）がバイト単位に分解され、CLI へ渡すプロンプトが不正な UTF-8 になることがある。codex-cli はそのときプロンプト**全体**を拒否するので、全観点が `Status: incomplete` で終わりレビュー結果が 1 件も出ない。

```console
Failed to read prompt from stdin: input is not valid UTF-8 (invalid byte at offset 13276)
```

レビューを走らせるシェルを UTF-8 に揃えること:

```bash
chcp 65001
export LANG=C.UTF-8 LC_ALL=C.UTF-8
```

オーケストレータ側の引用はロケールに依存しない形へ修正済みで、プロンプトは CLI へ渡す直前に UTF-8 妥当性を検査する。不正なバイトが残っている場合は CLI を起動する前に停止し、原因と上記の設定を案内する（黙って壊れたプロンプトを送らない）。ただし**呼び出し側のスクリプトが作るテキスト**（レビュー文脈の生成元）まではツールキットの管理外なので、上の 2 行は引き続き推奨設定とする。

いずれも継続的な検証はしていない。動かない場合は「Windows で動かない」ではなく**どのスクリプトがどう失敗したか**を添えて issue を立てること。ネイティブ対応（PowerShell 版の提供）はツールキット全体の設計判断であり、個別スクリプト単位では扱わない。

### 推奨

- Mike Farah `yq` v4（YAMLパーサー、設定ファイル読み込みに使用）
  - Homebrew がある場合（macOS / Linuxbrew）: `brew install yq`
  - Homebrew が無い場合: 同梱の `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/setup-multi-agent.sh"` が [mikefarah/yq](https://github.com/mikefarah/yq) の GitHub release から公式バイナリを導入する（`curl` または `wget` が必要。配置先は既定で `~/.local/bin`。PATH に無い場合は shell profile へ追加する）
  - **注意**: Ubuntu 等の distro パッケージ（`apt install yq` / `yum install yq`）は別実装のことがあり、本ツールが使う `yq -r` 式や capability probe と互換にならない。パッケージ経由の導入は使わない
- 3つ以上のAI CLIインストール（分散レビューの効果を最大化）

### CLI別インストール状態の確認

`--print-reviewers` が、レビュー担当の解決結果と利用可能な CLI を機械可読で返す。手書きの `command -v claude` 等の列挙は使わない — `exclude_clis` / `--exclude-cli` の除外を反映せず、スクリプトの判定と食い違う。他の実行例と同じく [§ff-dev-toolkit plugin root の固定](#ff-dev-toolkit-plugin-root-prerequisite) の resolver + guard と同じ Bash body で実行する。

```bash
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task review --print-reviewers
```

出力は `main=` / `sub=` / `main_source=` / `sub_source=` / `source=` / `cross_review=` / `cross_review_source=` / `available=` / `known=` の行（この順。消費側は `^available=` のようにキーで grep する契約なので、並びと綴りは変えない）。`available=` は利用可能な CLI の空白区切りで、PATH 上で実行できるものと `--delegate-to-host` でホストへ委譲したもの（PATH に無くてもよい）を含み、`exclude_clis` / `--exclude-cli` の除外は反映済み。`known=` はレジストリ上の全 CLI。その後ろに `lane_precheck=on`（`MULTI_AGENT_LANE_PRECHECK=off` なら `lane_precheck=off` の 1 行だけ）と、`available=` の CLI ごとに 1 行の `lane_precheck.<CLI 名>=<verdict> usage=<利用枠・認証> sandbox=<適用可否>`（保存済みの `main=` の CLI も確かめる。確かめないのはホスト委譲のレーンだけで、`skipped reason=delegated` と出る）が続く。モデルを起動しない起動前の確認で、判定はレーン確認（`scripts/lib/multi-agent-precheck.sh`）と `--dry-run` の sandbox probe をそのまま使う。verdict は 3 つ:

- `unavailable` … 使えないと判明した。理由は同じ行の `usage=exhausted` / `unauthenticated`、または `sandbox=inert` / `refused-to-start` / `unsandboxed-start` / `write-granted`
- `available` … 利用枠が残っていると読めた（実行時の成功の保証ではない）
- `unknown` … 確かめられない（使えるとも使えないとも言わない）

値の詳細の正本は同ファイルの `print_lane_precheck_lines` のヘッダ。確認は CLI ごとに直列で、1 回の取得は `MULTI_AGENT_LANE_PRECHECK_TIMEOUT` 秒（既定 10）、grok の sandbox 判定は 30 秒までかかりうる。grok の判定は grok の sandbox イベントログへ 1 行足す。追加行を読まない機械的な呼び出し元は `MULTI_AGENT_LANE_PRECHECK=off` で呼ぶ（asdd の `--check` はそうしている）。

終了コード（0 / 3 / 1）の分岐と、`available=` / `cross_review=` / `lane_precheck` からクロスレビューを加えるかの判断は [self-review.md §レビュー担当の選択と利用制限時の継続](./self-review.md#レビュー担当の選択と利用制限時の継続) の 2 に従う（本書は再掲しない）。

---

## セットアップ

### Step 1: plugin resource の確認

```bash
# 上の resolver + guard を通した同じ shell で実行する。
ff_require_toolkit_root && echo "ff-dev-toolkit plugin resources: OK"
```

### Step 2: 設定ファイルのカスタマイズ

既定のままなら設定ファイルは不要です（`.claude/agent-config.yaml` が無ければ同梱の既定で動きます）。既定から変えたいキーがあるときだけ、消費プロジェクトの `.claude/agent-config.yaml` に**そのキーだけ**を書きます。`${FF_DEV_TOOLKIT_ROOT}/scripts/agent-config.yaml` を丸ごと写さないでください — plugin 内を指すコメントまで導入先へ入ります。最小のファイルで足りる理由は [Multi-CLI Agent Orchestration の「実際に読まれるキー」](./multi-cli-agent-orchestration.md#実際に読まれるキー)。

> **Note**: 書くキーが `tasks.*` なら、同じファイルに `version: "2.0"` も書く — `version: "2.0"` のときだけ `tasks.<task>.{mode,cost_strategy,timeout,output_dir}` が読まれる。読まれるキーの一覧（`exclude_clis` / `review.*` を含む）と、`agents` / `fallback` が読まれないことは上記リンク先の正本を参照する。パースペクティブ割り当てを変える場合は plugin 側の変更として提案し、cache を直接編集しない。

```yaml
version: "2.0"
mode: distributed
parallel: true

tasks:
  review:
    cost_strategy: balanced
```

CLI名・cost tier・perspective・fallback は plugin 同梱の `multi-agent.sh`（`get_cli_*`）が唯一の正本で、設定ファイル側には写しを置かない。これらを変更する場合は plugin PR で実行時レジストリを直す（消費プロジェクト設定へ複製しても読まれない）。現在の割当は `multi-review.sh --dry-run` / `multi-agent.sh --task review --list-perspectives` が出力する（実行例は「動作確認」節の正準形を使う）。

### Step 3: 動作確認

```bash
# 利用可能なCLIと設定を表示
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --dry-run

# 特定のCLIだけでテスト
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --cli codex-cli --perspective test-analysis
```

---

## 設定カスタマイズ

### コスト戦略

| 戦略               | 説明                       | 推奨場面                 |
| ------------------ | -------------------------- | ------------------------ |
| `balanced`         | コストと品質のバランス     | 通常の開発（デフォルト） |
| `minimize_cost`    | 定額（flat-rate）CLIを優先使用 | 予算制約がある場合       |
| `maximize_quality` | 高品質CLIに多く割当        | リリース前の最終レビュー |

### モード

| モード        | 説明                                              |
| ------------- | ------------------------------------------------- |
| `distributed` | 各CLIが異なるパースペクティブを担当（デフォルト） |
| `cross-model` | 全CLIで同じパースペクティブを実行して比較         |

**変更クラス別のレーン数（`--route fast|full|none`）**: 外部 CLI プランは決定木の根の答え（`scripts/review-route.sh` の `REVIEW_ROUTE`）を `multi-review.sh --route` へ渡し、レーン構成を明示する。`fast`（docs のみ、または 10 行以下）は親が diff を直読し、Codex 1 レーン（`comprehensive-review`）だけ起動、`full` は 5 レーン（主 `claude-code` の `code-review` / `error-handler-hunt` / `test-analysis` / `comment-analysis` + 副 `codex-cli` の `comprehensive-review`）、`none` はホストが判定する（渡した引数どおり）。`fast` / `full` とレーン構成の明示（`--mode` / `--cli` / `--perspective` / `--exclude-cli` / `--exclude-perspective`）の併用は exit 2。本節は CLI プランの正本であり、主担当ホストのネイティブセルフレビューと追加 CLI 単独実行にはこのレーン構成を強制しない。`fast` / `full` は変更規模の経路で、主担当を切り替える指示ではない。`review-route.sh` は `REVIEW_LANES_SCOPE=external-cli`（`REVIEW_LANES` は外部 CLI 経路の構成）と `REVIEW_PRIMARY_LINE`（ホストの既定担当）を並べて出す。委譲なしの `--route full` で主 `claude-code` がセッションのホストと違う回（Codex / grok / Google Antigravity）は、計画の直後に実際の主・副、ネイティブレビュー未実施、推奨手順を stderr へ出し（`--dry-run` と本実行の両方。CLI が無い・除外したなどで計画を組めず止まる回にも出す。計画と終了コードは変えない）、統合レポートに `**Native Review:** not included` の行を残す。この行がある結果は、全レーンが完走してもネイティブレビューの完了に数えない。ホストを判定できない回（印が無い・2 つ以上）は出さない。完了報告は `REVIEW_REPORT_LINE`、`none` では判定理由も残す。

### よくあるカスタマイズ例

設定ファイルで指定できるのは**どう走らせるか**だけで、**どの CLI がどの観点を持つか**は指定できない（CLI レジストリは `multi-agent.sh` が正本）。CLI や観点を絞るのはコマンドラインの `--cli` / `--perspective` の役目。

#### 例1: Grok のみで運用（定額）

設定ファイルではなく実行時に CLI を明示する:

```bash
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --cli grok-cli
```

コスト戦略だけを既定として寄せたい場合は設定ファイル側へ:

```yaml
version: "2.0"
tasks:
  review:
    cost_strategy: minimize_cost
```

#### 例2: Claude + Codex のクロスモデル比較

```yaml
version: "2.0"
tasks:
  review:
    mode: cross-model
```

比較対象の CLI を 2 つへ絞るのは実行時に指定する:

```bash
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --mode cross-model --cli claude-code --cli codex-cli
```

---

## ワークフロー統合

### Git Workflow への組み込み

[AI駆動Git Workflow](./git-workflow.md) のステップ6（セルフレビュー。PR 作成後）に統合します：

```
ステップ3: 実装 & コミット（Implement）
    ↓
ステップ4: テスト・検証（Test）
    ↓
ステップ5: PR作成（push → gh pr create）
    ↓
ステップ6: セルフレビュー（Self-Review。対象は PR の head SHA）
    ├── multi-review.sh（Multi-CLI分散レビュー）
    ├── pr-review-toolkit（Claude Code サブエージェント）
    └── codex review --base develop（Codex クロスモデルレビュー）
    ↓
ステップ7: レビュー対応（1 fix commit → push）
```

### Husky pre-push フックとの統合

> **Note**: 以下は設定例です。先に読み込み済み skill の root から同梱 `setup-multi-agent.sh` を実行して `scripts/.ff-dev-toolkit-root` を生成し、`.husky/pre-push` ファイルを手動で作成してください。sidecar はマシン固有なので Git へコミットせず、消費プロジェクトの `.gitignore` へ `scripts/.ff-dev-toolkit-root` を追加して `git check-ignore scripts/.ff-dev-toolkit-root` で確認します。plugin 更新で記録先が消えた場合は、別 version を自動選択せず push を status 2 で止めるため、更新後の skill から setup を再実行します。

```bash
# .husky/pre-push（手動作成が必要）
#!/bin/sh
. "$(dirname "$0")/_/husky.sh"

# setup が記録した plugin の scripts/ 絶対pathから、別プロセスでも同じrootを復元する。
# versioned cache を探索して「最新」へ切り替えない。
FF_TOOLKIT_SCRIPTS=""
FF_TOOLKIT_SIDECAR=scripts/.ff-dev-toolkit-root
if [ -L "$FF_TOOLKIT_SIDECAR" ]; then
  echo "ff-dev-toolkit更新後にsetup-multi-agent.shを再実行してください（sidecar symlinkは許可されません）" >&2
  exit 2
fi
sidecar_tracked_rc=0
git ls-files --error-unmatch -- "$FF_TOOLKIT_SIDECAR" >/dev/null 2>&1 || sidecar_tracked_rc=$?
case "$sidecar_tracked_rc" in
  0) echo "ff-dev-toolkitのsidecarをGit管理から外してsetup-multi-agent.shを再実行してください" >&2; exit 2 ;;
  1) ;;
  *) echo "ff-dev-toolkitのsidecarがGit管理下か検査できません" >&2; exit 2 ;;
esac
if [ ! -r "$FF_TOOLKIT_SIDECAR" ] \
  || ! IFS= read -r FF_TOOLKIT_SCRIPTS < "$FF_TOOLKIT_SIDECAR"; then
  echo "ff-dev-toolkit更新後にsetup-multi-agent.shを再実行してください（sidecarを読み込めません）" >&2
  exit 2
fi
case "$FF_TOOLKIT_SCRIPTS" in
  /*/scripts) FF_DEV_TOOLKIT_ROOT="${FF_TOOLKIT_SCRIPTS%/scripts}" ;;
  *)
    echo "ff-dev-toolkit更新後にsetup-multi-agent.shを再実行してください（固定rootを解決できません）" >&2
    exit 2
    ;;
esac
if [ -L "$FF_TOOLKIT_SCRIPTS" ]; then
  echo "ff-dev-toolkit更新後にsetup-multi-agent.shを再実行してください（scripts symlinkは許可されません）" >&2
  exit 2
fi
FF_TOOLKIT_MANIFEST="${FF_TOOLKIT_SCRIPTS%/scripts}/.claude-plugin/plugin.json"
if [ -L "${FF_TOOLKIT_SCRIPTS%/scripts}/.claude-plugin" ] \
  || [ ! -f "$FF_TOOLKIT_MANIFEST" ] || [ -L "$FF_TOOLKIT_MANIFEST" ] \
  || [ ! -r "$FF_TOOLKIT_MANIFEST" ] || [ ! -s "$FF_TOOLKIT_MANIFEST" ] \
  || ! awk '
    BEGIN { after_open = 0; matched = 0 }
    !after_open && /^[[:space:]]*{[[:space:]]*$/ { after_open = 1; next }
    after_open && /^[[:space:]]*$/ { next }
    after_open && /^[[:space:]]*"name"[[:space:]]*:[[:space:]]*"ff-dev-toolkit"[[:space:]]*,[[:space:]]*$/ { matched = 1; exit }
    after_open { exit }
    END { if (!matched) exit 1 }
  ' "$FF_TOOLKIT_MANIFEST"; then
  echo "ff-dev-toolkit更新後にsetup-multi-agent.shを再実行してください（manifest name markerを確認できません）" >&2
  exit 2
fi
FF_DEV_TOOLKIT_ROOT_SOURCE=sidecar
export FF_DEV_TOOLKIT_ROOT FF_DEV_TOOLKIT_ROOT_SOURCE
for resource in setup-multi-agent.sh multi-agent.sh multi-review.sh; do
  if [ ! -f "${FF_DEV_TOOLKIT_ROOT}/scripts/${resource}" ] \
    || [ -L "${FF_DEV_TOOLKIT_ROOT}/scripts/${resource}" ] \
    || [ ! -r "${FF_DEV_TOOLKIT_ROOT}/scripts/${resource}" ] \
    || [ ! -s "${FF_DEV_TOOLKIT_ROOT}/scripts/${resource}" ]; then
    echo "ff-dev-toolkit更新後にsetup-multi-agent.shを再実行してください（resourceを解決できません）" >&2
    exit 2
  fi
done

# Multi-CLI レビュー（定額CLIのみ、高速）
# 終了コードを捨てないこと: レビューが 1 本でも失敗・タイムアウトすると非 0 になる
if ! FF_REVIEW_OUTPUT="$(mktemp -d "${TMPDIR:-/tmp}/ff-pre-push-review.XXXXXX")"; then
  echo "❌ 今回のレビュー専用出力先を作成できませんでした。" >&2
  exit 1
fi
REVIEW_REPORT="${FF_REVIEW_OUTPUT}/integrated-report.md"
# pre-push のゲートは fix ループの巡ではないので、巡回カウンタ（上限 2 巡）を外す
export FF_REVIEW_ROUND_LIMIT=0
if ! FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" \
  --output-dir "$FF_REVIEW_OUTPUT" \
  --strategy minimize_cost \
  --cli grok-cli \
  --sequential; then
  echo "❌ レビューを完走できませんでした（失敗 or タイムアウト）。"
  echo "   未完了のレビューは「指摘なし」ではなく「未確認」です。ゲートとしては通せません。"
  echo "   出力先: $FF_REVIEW_OUTPUT"
  exit 1
fi

# 今回の専用出力先にある統合レポートだけを検査する。固定pathを読むと、今回の
# review が新しいレポートを生成しなかった場合に前回の成功レポートを誤読できる。
if [ ! -s "$REVIEW_REPORT" ]; then
  echo "❌ 統合レポートがありません。未生成は「指摘なし」ではなく「未確認」です。"
  echo "   出力先: $FF_REVIEW_OUTPUT"
  exit 1
fi

# 未完了の節が残っていればブロック（打ち切られたレビューは CRITICAL_BLOCK を
# 出さないので、CRITICAL_BLOCK だけを見るゲートは「空振り」を pass と読む）
grep_rc=0
grep -q "INCOMPLETE" "$REVIEW_REPORT" || grep_rc=$?
case "$grep_rc" in
  0)
    echo "❌ 未完了のレビュー結果が含まれています。再実行するか、対象を絞ってください。"
    echo "   レポート: $REVIEW_REPORT"
    exit 1
    ;;
  1) ;;
  *)
    echo "❌ 統合レポートのINCOMPLETE検査に失敗しました（grep status ${grep_rc}）。" >&2
    echo "   出力先: $FF_REVIEW_OUTPUT" >&2
    exit 1
    ;;
esac

# Critical があればプッシュをブロック（マーカー**全文**の固定文字列一致にする。
# 裸の CRITICAL_BLOCK への部分一致にしないこと — 連結されるレビュー本文が
# Verdict 語彙やマーカーの引用として同じ文字列を含むと、非ブロック観点だけの
# 実行でも誤発火し、観点別段階化が無効になる）
grep_rc=0
grep -qF -- '<!-- CRITICAL_BLOCK -->' "$REVIEW_REPORT" || grep_rc=$?
case "$grep_rc" in
  0)
    echo "❌ Critical issues found. Fix before pushing."
    echo "   レポート: $REVIEW_REPORT"
    exit 1
    ;;
  1) ;;
  *)
    echo "❌ 統合レポートのCritical検査に失敗しました（grep status ${grep_rc}）。" >&2
    echo "   出力先: $FF_REVIEW_OUTPUT" >&2
    exit 1
    ;;
esac
# Warning / Suggestion も対応判断と監査に必要なので、成功時も今回の専用出力を保全する。
echo "✅ レビュー完了。出力先: $FF_REVIEW_OUTPUT"
```

専用出力には差分やレビュー本文が含まれ得る。OS管理の一時領域なので永続保存は保証されず、確認後は表示された今回の絶対pathだけを削除する。別の一時directoryや固定pathをまとめて消さない。

このフックは無人の厳格なゲート例です。対話ホストが利用不可の根拠と主担当レビューを確認して継続する運用とは区別します。利用制限を理由にフックの非0終了を一律に成功へ置き換えないでください。

> ⚠️ **ゲートを書くときの注意**: `FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh"` の終了コードを捨てて `CRITICAL_BLOCK` の有無だけで判定すると、レビューが 1 件も完走しなかった実行が「Critical なし = 合格」として通ります。これは、レビューの終了コードを捨てたために失敗が合格へ化けた既知の失敗モードが、そのまま一層外側に出た形です。**終了コードと `INCOMPLETE` の両方**を見てください。

#### CRITICAL_BLOCK の観点別段階化

`<!-- CRITICAL_BLOCK -->` を立てるのは**ブロック観点**（既定では非ブロック名簿に載っていないすべての観点。同梱観点では code-review / security-analysis / error-handler-hunt / acceptance-criteria / comprehensive-review）の Critical だけです。**非ブロック観点**（既定: comment-analysis / test-analysis / type-design-analysis / code-simplification）の Critical は、レポート本文には従来どおり Critical として現れますが、マーカーとしては `<!-- CRITICAL_NONBLOCK -->` の注記になり、それ単独では push ゲートを再発火させません（修正必須である点は変わりません — 次回の通常レビューまたは部分再検証で確認します）。

- 名簿は「格下げする観点」の列挙（denylist）です。載っていない観点 — 将来追加される観点や名簿の typo を含む — は従来どおりブロックします（fail closed）
- 上書きは env `MULTI_AGENT_CRITICAL_NONBLOCK_PERSPECTIVES`（空白またはカンマ区切り。**空文字の明示指定 = 全観点ブロック（旧挙動）**）> プロジェクト設定 `.claude/agent-config.yaml` の `review.critical_nonblock_perspectives`（1 文字列）> 既定、の順で解決されます
- ゲート側の判定は**マーカー全文**の固定文字列一致（`grep -qF -- '<!-- CRITICAL_BLOCK -->'`、上のゲート例）が正です。裸の `CRITICAL_BLOCK` への部分一致は使わないでください — 連結されるレビュー本文には Verdict 語彙やマーカーの引用として同じ文字列が現れうるため、非ブロック観点だけの実行でも誤発火します。なお本文がマーカー行そのものを逐語で引用した場合は全文一致でも発火します（誤ブロック側 = 安全側の残余）。`CRITICAL_NONBLOCK` のマーカー名・注記本文はどちらの判定式にも掛からない形が保たれており、`tests/multi-agent-critical-marker/` が固定しています

#### 型付き判定の集計

観点結果の Critical 判定と集計は有効な型付き判定行（`- verdict: severity=… failure_scenario=… confidence=…` / 指摘ゼロなら `- verdict: none`）だけで決め、散文の重大度行（件数行・重大度ラベル付きの指摘行・重大度見出し配下の bullet）は読みません（受理も判定行だけ。散文だけの報告は INCOMPLETE — 下の「受理と強制」）。判定行が無い観点は散文から判定しません: 未完了の観点（拒否・失敗・タイムアウトの INCOMPLETE 成果物）は本文から判定せず「未確認 › 未完了の観点」で名指しし、完了扱いの結果（旧版で受理された結果の `--resume` 再利用など）は判定の根拠が無いものとして安全側（Critical あり）へ倒して名指しします。コードフェンスが閉じない結果・判定器を実行できない結果も安全側へ倒し、それぞれ別の文で名指しします。

- **1 段降格**: `failure_scenario=no` の finding は Critical → Warning、Warning → Suggestion へ下げてから数えます（Suggestion / Info はそのまま）。`CRITICAL_BLOCK` / `CRITICAL_NONBLOCK` は降格**後**の重大度で決まります。書式の崩れた判定行が `severity=critical` を名乗る場合は、降格や件数に関わらず Critical ありとして扱います（fail-safe。レポートと stderr で名指し）
- **集計節**: 統合レポートの末尾（マーカーの直前）に「型付き判定の集計」節を置き、観点ごとに降格後の重大度別件数・降格した件数・低信頼の件数を表で出します。散文の重大度行では Critical ありと読めるのに型付き行の Critical が 0 件だった観点も名指しします（stderr にも `typed-verdict: prose Critical finding overridden …` が出ます。散文は判定に使わず、判定行への書き漏らしを確かめるための診断です）
- **未確認 › 低信頼の指摘**: confidence が閾値（既定 80）未満の finding を列挙します。報告から落とさず、「指摘なし」とは読みません。閾値は環境変数 `MULTI_AGENT_REVIEW_CONFIDENCE_THRESHOLD` > `.claude/agent-config.yaml` の `review.confidence_threshold` > 既定 80 の順で解決し、0〜100 の整数以外は CLI を起動する前に名指しで止まります。code-review でテスト有効性の 3 形のタグ（`[TEST-VALIDITY:unreached]` / `[TEST-VALIDITY:coincidental]` / `[TEST-VALIDITY:one-sided]`）を前置した指摘（報告閾値の例外）は min(閾値, 50) で判定します（素の `[TEST-VALIDITY]` や他の語は通常の閾値。タグはその finding の範囲（判定行の親の指摘行、親が無ければ同じ字下げの指摘行から判定行まで）だけで探します）。信頼度は Critical 判定には掛けません（低信頼の Critical もブロックし、未確認として併記されます）
- **未確認 › 未完了の観点**: 委譲待ち・失敗 / タイムアウト / 結果の拒否・スキップ・結果なしの観点を理由つきで列挙します（低信頼とは別の節）
- **finding の記録**: 型付き経路で判定した観点ごとに `<出力先>/<cli>/<観点>.findings.tsv` を書きます。列は `cli` / `perspective` / `severity`（降格後）/ `failure_scenario` / `confidence` / `file` / `line` / `summary`（判定行の親の指摘行）/ `demoted_from`（降格したときの元の重大度、無ければ空）のタブ区切りで、1 行目がヘッダです。毎回の実行で作り直し（前回の記録・`--resume` で再利用した観点の記録を残さない）、観点を絞った実行ではプラン外の観点の記録を結果と一緒に `<cli>/previous/` へ退避します（読めない記録も名指しして退避し、ヘッダの違うものは動かさずにレポートで名指しします）

##### 受理と強制（型付き判定行が無い報告）

- **受理は型付き判定行だけ**: CLI 起動経路の 4 アダプタとホスト委譲経路は同じ共有関数（`review_body_present`）で本文を受理し、有効な型付き判定行が 1 行も無い報告は、重大度見出し・件数行・散文の指摘が揃っていても受理しません。アダプタは INCOMPLETE 成果物（`Status: incomplete`、捕捉した本文は保全）にして非 0 で終わり、委譲経路は応答を退避して handoff をやり直します。理由の文面は 1 箇所（`adapter-common.sh` の `REVIEW_BODY_REFUSAL_PHRASE`）から出ます
- **散文だけの報告の診断**: 散文の重大度行はあるのに判定行が無い報告を拒否した回は、`typed-verdict: <CLI>/<観点>: prose-only review refused (no valid verdict line)` を stderr へ 1 行出します（前置きだけの応答と区別するため）。拒否・中断した本文の散文に Critical の記述があった観点は、判定には数えずにレポートの 1 行で名指しします
- **書式の崩れた Critical 行**: 文法を満たさない `verdict` 行が `severity=critical` を名乗ると、その行は判定行として採らずに名指しの診断を出し、Critical 判定だけは Critical ありへ倒します（fail-safe）。判定行がほかに無ければ報告自体は不受理（INCOMPLETE）ですが、その未完了の観点でも Critical ありとして `CRITICAL_BLOCK` / `CRITICAL_NONBLOCK` の判定へ流し、集計節で名指しします
- **不受理の理由コード**: INCOMPLETE 成果物には `> Reason code: \`…\`` の 1 行が載ります（`missing-review-body` = 判定行の無い出力 / `missing-review-body-prose` = 散文の重大度行だけのレビュー / `review-body-unparsed` = 出力を解析できない — 不正な UTF-8 で受理判定の awk が落ちた等）。統合レポートの「未確認 › 未完了の観点」はこのコードから理由を名指しします。解析できない出力は「判定行が無い」とは言わず、別の理由で不受理にします（不受理 = 安全側は同じ）

### 消費側の hook / ゲートから toolkit のスクリプトを解決する（`--print-toolkit-root`）

上の pre-push 例は review 系 3 resource だけを固定版で呼ぶ、無人の厳格なゲートである。これとは別に、消費プロジェクトの hook / 検証スイートが toolkit の**別のスクリプト**（鮮度ゲートの記録を書く `record-gate-head.sh` など）を呼ぶ場面がある。そこで上の例の sidecar 読み込みブロックをコピーしてはならない。sidecar（`scripts/.ff-dev-toolkit-root`）は版ディレクトリの絶対 path を焼き込むため、plugin 更新で旧版のディレクトリが消えると、hook は消えた版を指したまま起動を続ける。呼び出し先が無いので記録だけが黙って止まり、ゲートは緑のまま `/close-issue` の鮮度照合が判定不能になる（実際に 2 回観測された事象）。setup の再実行で直るが、**plugin 更新のたびに再実行が要る構造**そのものは残る。

配置済みの `scripts/codex-review.sh`（シム）は `--print-toolkit-root` で解決結果だけを返す。解決順と fail closed はレビュー時と**完全に同じ**（`FF_DEV_TOOLKIT_ROOT` → `CLAUDE_PLUGIN_ROOT`（`ff-dev-toolkit` 自身のとき）→ Codex / Claude plugin cache・Claude synced・grok の導入実体の内容一致候補の semantic version 最大（無ければ全体の最大版を照合して拒否）→ sidecar。別実装ではなく同じ関数を通る）で、stdout には解決したプラグインルートが 1 行だけ出る。`ℹ️ ff-dev-toolkit version=… source=… root=…` は stderr の診断行であり、消費側がパースする契約ではない。

```sh
# 消費プロジェクトの hook / 検証スイートから toolkit のスクリプトを解決する例
# （sidecar を直接読まない。解決はシムに委ね、stdout の 1 行だけを使う）
# シムは $0 の位置で sidecar と配置済みテンプレートを突き合わせるため、配置先（リポジトリ
# ルート）基準の path で起動する。cwd がサブディレクトリの検証スイートから相対 path で呼ぶと
# 「版が一致しません」（rc=2）という cwd 問題とは読めない形で落ちる。
if ! toolkit_root="$(bash "$(git rev-parse --show-toplevel)/scripts/codex-review.sh" --print-toolkit-root)"; then
  # 1 = どこにも無い / 2 = 解決を拒否（FF_DEV_TOOLKIT_ROOT が不正、配置済みシムとの版不整合 など）。
  # どちらも「解決できたことにして進む」経路を持たない（fail closed）。診断は stderr に出ている。
  echo "ff-dev-toolkit を解決できません。setup-multi-agent.sh を再実行してください" >&2
  exit 2
fi
bash "${toolkit_root}/scripts/record-gate-head.sh" "$@"
```

- **終了コードを必ず見る。** 0 = 解決（stdout 1 行）/ 1 = どこにも無い（stdout 空）/ 2 = 解決を拒否（stdout 空。`FF_DEV_TOOLKIT_ROOT` が不正のほか、配置済みシムと解決先テンプレートの版不整合や plugin version と `agent-config.yaml` の不一致でも 2 になり、env を設定していない cache 経路でも起きる。理由は stderr に出る）。どれも別候補へ落ちない（既存の fail closed と同じ）。stdout は非 0 のとき常に空なので、値の有無だけでも「進んでしまう」ことはないが、rc を見るのは原因（不在 / 拒否）を分けて案内するため — 2 を「env の指定ミス」と決め打ちした案内は、plugin 更新後の版不整合で利用者を存在しない設定ミスへ誘導する
- version / source も要る場合は `--print-toolkit-root=kv`（`root=` / `version=` / `source=` の 3 行）を使う。形式はこの 2 つだけで、未知の形式は既定へ落ちず exit 2 になる
- レビュー系のオプション（`--base` / `--reviewers` / `--dry-run` など）および `--help` とは排他で、併用は exit 2（`--help` を先に置いた形は従来どおり usage で終わる）。`SKIP_CODEX_REVIEW=1` はレビューの逃がし弁であって解決の逃がし弁ではないので、このモードには効かない
- `FF_DEV_TOOLKIT_ROOT` が既に環境にある呼び出し（skill 経由の handoff など）では、シムもその値を明示指定として使う。hook 側で別の値を上書きする必要はない
- 例が解決結果を `toolkit_root` というローカル変数で受けているのは意図的である。`FF_DEV_TOOLKIT_ROOT` は host が skill へ渡す handoff の名前で、その名前で `${FF_DEV_TOOLKIT_ROOT}/scripts/<名>.sh` と書いた script は script 側の root 照合ガードを持つ母集団に入る（`tests/plugin-root-contract` が固定する）。この節が扱うのは、その母集団に入っていない補助スクリプトを消費側の hook が呼ぶ経路であり、handoff の契約を別名で迂回する意図ではない。同じ hook から review 系 resource も呼ぶなら、その呼び出しは上の pre-push 例と同じ正準形（`FF_DEV_TOOLKIT_ROOT` の同一行 handoff）で書く
- pre-push 例の「別 version を自動選択せず status 2 で止める」固定版運用は、review 系 3 resource に対する意図的な選択であり、この節で置き換えるものではない。上の例をコピーして別スクリプトへ流用する — sidecar の版固定を hook の外へ広げる — ことだけを避ける

### fix ループの部分再検証（--reviewers 限定再実行）

全観点のフルレビューを 1 度実行した後の fix commit は、多くの場合、単一観点の指摘（例: comment-analysis の文言修正、error-handler-hunt の診断メッセージ改善）に閉じている。そのような fix の再検証は、修正が影響する観点だけの**部分再検証**でよい。fix のたびにフルゲート（全観点）を回し直すのは、時間とコストを消費するだけでなく、無関係な観点が毎回新しい低重要度の指摘を拾って fix ループが収束しなくなる原因にもなる。

```bash
# 例: comment-analysis の指摘だけを直した fix の再検証
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --perspective comment-analysis

# シム（codex-review.sh）経由では --reviewers で同じ限定ができる
bash scripts/codex-review.sh --base develop --reviewers comment-analysis
```

部分再検証には `--route fast` / `--route full` を付けない（付けるなら `--route none`）。経路はレーンを自分で決めるので、`--cli` / `--perspective` などレーン構成を決める引数（`--mode` / `--exclude-cli` / `--exclude-perspective` を含む）との併用を exit 2 で拒否する。拒否された回は 1 タスクも起動しておらず、`.review-results/` に残っているのは前の実行の結果である — exit 2（拒否）の回は結果を読まない。

部分再検証や別試行で `--output-dir` を分ける場合は、`.review-results/` の外に置く（既定出力ディレクトリ `.review-results/` / `.explore-results/` / `.implement-results/` 配下のサブパスは、後続の `--archive-only` や `--fresh` で `archive_known_entry` が未知エントリとして拒否する原因になるため、オーケストレータ自身が失敗時案内で生成する初期化済み既定ルート直下の `.recovery-*` 復旧出力を除き、タスク起動前・`--dry-run` 前に exit 2 で拒否される。大小を区別しないファイルシステムでは、既定ディレクトリが未作成でも綴りだけ違うサブパスを同じ拒否にする。その復旧出力が残っていても親の退避は止めず、所有マーカーで初期化済みと確認できる復旧ディレクトリ自体は動かさない。名前だけが一致する通常ファイルや未初期化ディレクトリは未知エントリのまま停止する。復旧コマンドの再案内は、今の出力先が既定ルート直下の復旧ディレクトリならその親の直下へ並べ、それ以外の復旧名ではその中に並べる）。`.review-results` 自身、兄弟ディレクトリ（例: `.review-results-round2`）、およびリポジトリ外の本人専用ディレクトリ（例: `~/.config/ff-dev-toolkit/tmp/` 配下）は従来どおり利用できる。

**部分再検証の適用条件（すべて満たすときだけ）**:

1. 同じ PR で全観点のフルレビューを 1 度完了している（初回レビューは常にフル実行）
2. fix の影響が再実行する観点に閉じている
3. ブロック観点の Critical を直した場合は、次の条件で証跡を引き継ぐ

**Critical の部分再検証**。例えば `comprehensive-review` だけに Critical があれば、修正をコミットして `--continue-review <previous-evidence.json> --perspective comprehensive-review` を指定する。複数なら非ブロック観点も含め、Critical がある全観点をカンマ区切りで指定する。判定は観点単位で行う。担当 CLI は既定で引き継ぎ、`--cli` で変更した場合は変更後の担当による同じ観点の結果を使う。親の型付き集計表と完了タスクが一致し、修正が親の差分に含まれるファイル内に収まり、新しいファイルを追加していない場合に限る。対象漏れ、判定不能、書式不備による安全側の Critical、修正範囲の拡大では起動前に停止する。範囲が広がった場合は `--continue-review` と観点指定を外して全観点を実行する。

検証時は各巡で実際に完了した観点の集計だけを上書きし、ほかの観点の結果を引き継ぐ。未実行・利用不可では Critical を解消できない。親のマーカーは保存したまま、再実行結果に未解消 Critical がなければ `verify` が全観点の証跡を受理する。先行レビューの要件は変わらない。修正確認前の `check-continue` は `verify-critical` を返し、巡回上限の免除対象にはならない。

**フル再実行が必要な条件（いずれか該当で全観点を回し直す）**:

- ブロック観点の Critical を上記の条件で再検証できない場合
- 修正が再実行対象外の挙動や構造にも影響する場合
- レビュー対象 diff の土台が変わった場合（base への追随・rebase を含む）

**結果ファイルとマーカーの整合ルール**:

- 統合レポート（`.review-results/integrated-report.md`）は正常にレポート生成へ到達した実行ごとに作り直され、**部分再検証後は再実行した観点だけが載る**。ただし前回レポートに未解消 Critical がある場合、再検証の準備失敗または実行中のリビジョン変更で新レポートを生成できなければ、そのレポートを次回ガードの状態として保持する。前回結果の退避が起きるのは**今回のプランに載っている CLI の配下だけ**（その CLI の自筆でプラン外観点の結果が `{cli}/previous/` へ移る）。プランに載らなかった CLI のディレクトリは**前回結果ごとそのまま残り**、実行ログと統合レポートの「Not part of this run」節で名指しされる — 残っているファイルを今回の結果として読まないこと（[結果の確認](#結果の確認)参照）。部分再検証後のレポートを「全観点の最新判定」として読まないこと — 全観点の通過根拠は、初回フルレビューのレポートと、その後の部分再検証の積み重ねの**組**で示す
- `<!-- CRITICAL_BLOCK -->` / `<!-- CRITICAL_NONBLOCK -->` を立てた観点は、**必ずその観点を再実行セットに含めて**、マーカーが立たなくなることを実測する。オーケストレータは直前レポートを結果消去前に読み、未解消観点を省く部分再検証を非 0 で拒否する。機械状態は branch / base / staged-or-branch-diff のレビュー系列に紐付け、別系列からの絞り込み付き実行も拒否する。別系列で新しい系列を開始できるのは、`--perspective` / `--exclude-perspective` / `--mode cross-model` を付けないフルレビューだけである。`--cli` はフルレビューのまま（`bash scripts/codex-review.sh --base <branch>` は常に `--cli codex-cli` を付けるが、観点を絞らないので新系列を開始できる）。中断時の案内は分類によって変わる — 残骸が読める分類では `--fresh` とこのフルレビューコマンドを具体的に出すが、**ファイルを読めない分類と系列を作れない分類では `--fresh` を提示しない**（前者は読んでいない Critical 状態を退避してしまい、後者は壊れているのがリポジトリ側なので退避しても直らない）。系列を作れない分類の案内は、プロジェクトルートが消えた場合はそれを名指しする。残る 2 つ（worktree の外で走っている / worktree の `.git/HEAD` が壊れている）は **git の側から区別できない**（どちらも同じ終了コードで、worktree 判定も同じ値を返す）ため、案内は両方を名乗って両方の直し方を出す。詳細は[前回のレビュー結果が残って中断する](#前回のレビュー結果が残って中断する)の 3 分類表を参照。`--fresh` は出力ディレクトリの中身（実行中 lock を除く）を `<output-dir>/.prev-<timestamp>/` へ退避してから開始する。`--resume` との併用は入力誤りとして拒否する。Critical マーカーから観点一覧を復元できない旧レポートは、フルレビューもそのままでは開始できない。内容を確認し、`--fresh` を付けるか不要な旧レポートを別の場所へ移動または削除してから、絞り込みなしで実行する。レポートの手編集でマーカーを消してはならない
- 未解消観点の再実行は、その観点が正常完了し Critical が消えたときだけ解消とする。CLI 失敗または timeout の場合は前回の未解消分類を統合レポートに保持する。準備段階で中断した場合や、実行中のリビジョン変更で結果を破棄した場合は新レポートを作らず、前回の未解消レポートを保持する
- push ゲート（上の Husky 例）は最新の統合レポートだけを判定するため、部分再検証の結果でもゲートは通過できる。これが健全なのは上の適用条件（全観点の初回完了 + 修正の影響範囲を網羅した再実行）が守られている場合だけ — 条件を満たさない部分再検証でゲートを緑にするのはレビューの空洞化であり、行わないこと

**記録を書き換えた fix の再検証**: 制作記録・ADR・Playbook・観測台帳・PR 本文・手順書の主張を直した fix（レビュー提案の取り込みを含み、委譲して書いた場合も親が自分で書いた場合も対象）では、comment-analysis（委譲レーンならその委譲担当）へ、その fix で書き直した主張の一覧（実測値［測った対象・回数・機械・値］に加え、定義・条件・境界・上限の主張）と、それぞれを裏付けた一次資料の `path:line`（未確認点は分離）を並べて渡す。fix の差分の主張が、その一覧と一次資料の範囲を超えていないかを照合させる。一次情報で確かめる手続きは [委譲プロンプトへ載せる事実主張の一次情報確認](./multi-cli-agent-orchestration.md#委譲プロンプトへ載せる事実主張の一次情報確認) が正本で、ここでは複製しない。

**ネイティブサブエージェント経路の継続確認（解消＋退行）**: 主担当セルフレビューをネイティブの read-only サブエージェントへ委譲し、指摘に基づく修正コミットを作成した後の再確認では、新規サブエージェントを起こさず**同じサブエージェントへ read-only の継続メッセージ**（編集・テスト実行・git 書き込み禁止を維持）を送り、(1) 元の指摘ごとの解消確認と (2) 修正で変更した制御・分岐が隣接する別経路を漏らしていないか（修正由来の退行確認）の両方を点検させられる。初回の探索文脈を保ったまま約 1〜3 分で修正漏れと退行を検出でき、既存の 2 巡上限の枠内で運用する（3 巡目突入前の立ち止まりや打ち切り条件は緩めない）。

### fix ループの収束判定と打ち切り

レビュー→修正のループは**放っておくと収束しない**。AI レビュアーは回すたびに新しい低重要度の指摘を拾い、AI 実装者は指摘のたびにガードと抽象を積み増す。ループには次の打ち切り規範を適用する（harness-review の「無限改善ループ」への自己適用）:

- **上限は 2 巡**（1 巡 = レビュー実行 → fix commit。巡は起動時の HEAD で数え、同じ HEAD の起動は同じ巡。現在の HEAD の祖先でない記録 — rebase などで作り直す前の系列の巡 — は数えない）。**3 巡目のレビュー起動は PreToolUse hook `guard-review-in-flight.sh` と `scripts/multi-review.sh` / `scripts/multi-agent.sh` の review 本体（hook が発火しないホストでも効く共通経路。`multi-agent.sh --task review` の直接起動も含む。exit 4）の巡回カウンタが止める**（記録は `<git common dir>/ff-review-rounds/`。worktree 間で共有され、出力先の外なので `--fresh` の退避やレーン置き場の削除では消えない。記録が無い・読めない回と統合ブランチ（`develop` / `main` / リモートの既定ブランチ）上の起動は 0 巡と見なさず、判定不能として警告付きで通す。**PR 作成前のレビュー（実装途中の起動）も巡を消費する**。判定と母集団の正本は `tests/lib/review-round-counter.sh` のヘッダ。上限の値は環境変数 `FF_REVIEW_ROUND_LIMIT` で変えられる — 既定 2、0 でゲートを無効化）
- **Toolkit 以外の巡の記録**: 上の巡回カウンタの母集団は変えない。Codex CLI だけ、読み取り専用の通し読み、反証役だけの起動は上限の巡に数えないし、3 巡目を止めない。実際に回した巡は、その HEAD ごとに 1 回 `scripts/record-conducted-review.sh --source codex-cli|readonly|counter|security-review|toolkit|other` を呼ぶ。同じ HEAD は出どころが違っても 1 巡である。記録は `<git common dir>/ff-review-conducted/` に残り、`effort_review_rounds`（hook の巡回数）とは別の `effort_review_rounds_reported` として書き戻す。hook の値をこのキーへ写さない
- **既定は決定 A（収束済み継続証跡の免除付き）**（B は既定の挙動にしない）。上限 2 巡を維持する（1〜2 巡目は従来どおり記録）。祖先関係にある HEAD の 3 巡目以降の通常レビュー（`--continue-review` を使わない証跡の取り直し、直前の巡に無かった種類の Critical / Warning を探す起動、未収束の fix ループを含む）は、利用者が 1 巡追加を選び、追加上限を宣言したうえでの `FF_REVIEW_ROUND_ACK=1` の 1 巡ずつだけが通過口で、それ以外は exit 4 で止まる。**例外（収束済み証跡からの継続再レビュー免除）**: 境界差分で各 HEAD に先行証跡・通常証跡の発行が要る導入先向けに、3 巡目以降で `--continue-review <親 review-evidence.json>` を使う部分再検証・証跡再発行（先行証跡・通常証跡の両方）は、`scripts/review-evidence.py check-continue`（hook は `check-continue-cmd`）が (1) 親証跡の改ざん無し・完了済み・同一リポジトリ/ブランチ/base（鮮度解決を含む）・現在 HEAD の祖先であること、(2) `parent` / `prior` 系譜を含め未解消 Critical（`CRITICAL_BLOCK`・集計後の実 `CRITICAL_NONBLOCK`・集計表の Critical > 0）が無く、型付き判定集計表が検証可能であること、(3) `--perspective` 指定時は親証跡のカバレッジ内であること（`--cli` / `--mode pair|cross-model` / `--route fast|full` 併用時は `--perspective` 明示が必須、`--fresh` / `--resume` 併用や他セグメント欠落は不可）、をすべて確認できた場合に限り、観点別の実効 Warning（`parent` 系譜を古い順へ畳み込み、`prior` も含む）が 0 なら無制限に免除し、実効 Warning > 0 なら修正後の収束確認として現在系列につき 1 HEAD のみ `<git common dir>/ff-review-rounds/<鍵>.cont` へ記録して免除する（次の HEAD でも実効 Warning > 0 が残る場合 — 古い親証跡の使い回しや Warning 観点を省いた部分継続を含む — および上記条件を 1 つでも欠く場合は fail-closed で免除せず通常の 2 巡上限で止め、免除不可の理由を添える）。B（ハードな巡数の上限を外し、停止条件だけにする）は採用しない。2 巡上限は、収束しない fix ループや文書だけの差分が green へ向かって回り続けないための最後の安全網である。下の内容の停止条件は、この上限を置き換えない。`FF_REVIEW_ROUND_LIMIT=0` はゲートを無効化する（数えず記録もしない）意味のまま変えない。`--fresh` の数え方は変えない
  - ホスト委譲付きの継続レビューでは、Bash で通った免除を同じブランチ・同じ HEAD の委譲レーンにも適用する。実効 Warning が残る場合は `<鍵>.cont`、収束済みの場合は `<鍵>.converged` に記録し、収束済みの再発行は Warning の確認枠を消費しない。Agent 起動時は `FF-REVIEW-DELEGATED` が実在する委譲プロンプトを指す場合に限って照合し、読めない記録や symlink は使わない。
- **2 巡目の fix の確認は、親の直読と対象 suite の再実行で行い、結果を PR 本文へ残す**（レビュアーを再起動しない）。Critical / Warning 未満の残件だけを `/out-of-scope-issue` の bundle へ流す
- **1 巡目の fix が既存ロジックの再構成（探索範囲・分岐・検査順序の変更）を含む回は、fix の確認を親の直読と suite の再実行だけで済ませず、1 巡目と同じ --base と出力先で --mode cross-model --cli 別モデル --perspective 観点 を指定する。fix の範囲（1 巡目の HEAD から fix commit まで）は --description で伝える。別の --base は系列ガードが別の branch/base/scope として止める。** これは 2 巡上限の内側の 2 巡目として数える（fix commit 後の HEAD で起動するので巡回カウンタも 2 巡目として記録する）。再構成を含まない回の 1 巡目 fix の確認方法（2 巡目のレビューを起動するか、直読と suite の再実行で終えるか）は従来どおりで、含む回だけ 2 巡目を、1 巡目と同じ --base と出力先のクロスモデル 1 本として必ず回す。2 巡目の fix の確認は上のとおり直読と suite の再実行で行い、3 巡目のレビューを起動しない規定は変えない（2 巡目の fix がさらに既存ロジックを再構成した場合は、下の設計疑義メモへ回すか、利用者の判断で追加上限を宣言して `FF_REVIEW_ROUND_ACK=1` で 1 巡だけ通す）。1 巡目のレビューは再構成前のコードしか見ていないので、再構成が持ち込む欠陥は誰も見ていない領域で生まれ、直読と既存 suite では当たりにくい — 実測（2026-09-25 の 2 回）: タグの探索範囲を親の項目まで遡る形へ広げた fix は、直読 + suite 再実行で緑と判定された後に、タグが隣の別 finding へ漏れる退行を別経路のレビューが検出した。ガード順を組み替えた fix は、同じ commit で足した引数検査を環境検査の後ろへ置き、依存を入れない CI で終了コードが変わる退行になった — こちらは fix 差分限定の 2 巡目クロスモデルが Critical として検出した
  - **再構成を伴う fix の指示には、範囲を広げた・分岐を足したことで隣接する別レコード（隣の finding・隣の行・後続の検査）へ漏れない陰性ケースを同じ fix で足すことを含める。** 見落としを直す向きの検査（陽性ケース）だけを足すと、広げた範囲が隣へ食い込む退行はどの suite にも当たらない
- **上限に達する前に、ループが伸びている原因を問う。** レビュー指摘は「箇所」で届くので、受け手も箇所を直すことで応じてしまう。だが**指摘が前巡の fix に由来している**なら、直しているのは症状であって原因ではなく、次の fix がまた次の指摘を生む。次のどちらかに当たったら、個別修正は続けたうえで (a) 指摘を**「系統」で分類**し (b) その系統の**原因を 1 行で書き** (c) **構造的対策を別 Issue にすべきか**を判断する（要ればその turn で起票し PR 本文へ番号を残す）:
  1. **直前の fix が次の指摘を生んだ**（2 巡目以降で、指摘が前巡の修正箇所・修正内容に由来する）
  2. **同型の指摘が 2 回目**（箇所は違うが系統が同じ）

  毎回問うのは過剰なので、トリガーは**検知可能な事実**に限る。**上限 2 巡は最後の安全網であって早期の検知器ではない** — 導入先の実測（2026-09-11。docs-only の規約更新で `/multi-review` を 8 巡した回）では、2 巡目以降の新規指摘が前巡の fix に由来する形が続き、切り替わったのは上限に到達して利用者判断を仰いだ後だった。スコープを絞ってからは**その巡の新規 Critical が 1 件に減り、その巡で解消した**。なお 4 巡目以降は**上限を宣言しないまま再開した回**で、下の「追加の上限を宣言する」はこの形を塞ぐためのもの（規範が 8 巡を許しているわけではない）。判定・起票を行うのは**オーケストレータ（実装側エージェント）**で、read-only のレビュー用サブエージェントではない。判定フローは `out-of-scope-issue` スキルの §1.0
- **停止条件は「既出の Critical / Warning を全解消し、かつ新規の Critical / Warning が無いこと」であり、green（全指摘ゼロ）ではない。** 解消は修正、または [PR Review Response Policy](./review-response-policy.md) の却下手順に従った記録付き棄却を含む。大きな diff のクロスモデルレビューは nit だけの REJECTED が続くことがあり、Critical 不在 + 実 Warning 全対応で停止してよい
- **2 巡目の fix の後に未解消または新規の Critical / Warning が残っても、3 巡目のレビューは起動しない**。止めるのは追加レビューで、未解消 Critical / Warning がある間はマージしない。hook の deny、本体の exit 4、ネイティブ委譲の手動カウントのどれでも、親の AI が次の診断と対応を進める。続行の可否だけを尋ねない。

  1. 元 Issue の AC と最新コメント、合意済みの仕様、各巡の指摘・修正差分・テスト結果を照合する。下の 3 問で同じ原因の指摘をまとめ、初回からの未解決、修正による退行、新しい要求を区別する。前の修正がなぜ効かなかったかを確かめる。指摘が依頼外の追加分に集中するなら過剰実装を疑い、AC を保ったまま既存の手段に置き換えられないか調べる。導入先では、既存ツールと重複する判定 CLI を含む差分が 11 巡まで発散し、CLI を削って 9,813 行から 296 行に絞ると 3 巡で Critical が 0 件になった。情報が足りなければまず自分で調べ、なお不明な点と確かめ方を示す。証拠不足だけで棄却しない。
  2. **合意済みで権限内なら質問せず進める。** 根拠のコメントや仕様を引用し、設計を見直して実装・検証の不足を直す。AC の表記だけが古い場合は意図を保ち、`/close-issue` の AC 照合手順に従う。未達の AC を弱めたり別 Issue に移したりしない。対象テストと差分の直読で確認し、必須の証跡は省略しない。
  3. 原因ごとに **該当 AC、再現条件と根拠、推奨策と理由、検証方法、実施結果、残る判断** を短く伝える。再発時は原因を取り除く設計案を PR の設計疑義メモにも残す。仕様の矛盾や範囲・リスクの選択など、合意から一意に決まらない判断だけ、選択肢・影響・推奨理由と必要な AC 修正文案を添えてまとめて聞く。実装不足と承認待ちが混在しても、独立した作業は続ける。
  4. **承認が要る操作だけ保留する。** AC 外または信頼境界外と確認した Critical の[構造化棄却](#critical-の構造化棄却dismissalsjson)には根拠と利用者の承認記録が要る。追加レビューが不可欠なら、差分の規模・点検結果とともに理由、対象の指摘と観点、追加上限を示す。自動で通過口を使わず、許可された 1 巡だけ `FF_REVIEW_ROUND_ACK=1` を付ける。検証に通る証跡があれば `--continue-review` で[前回指摘と差分へ絞る](#2-巡目以降のスコープ指示)。拒否・応答不能なら該当操作を行わず、原因・推奨策・再開条件を残す。回答後は同じ判断を再質問せず、決定を反映して必要な検証から再開する。

  Claude Code の hook は、上限を超える `FF_REVIEW_ROUND_ACK=1` 付きの起動を自動では通さず、利用者への確認に回す。確認の時点では巡を記録しない（断られた起動を巡に残すと、同じ HEAD の再起動が素通りするため）。Bash の起動は、許可の後に `multi-agent.sh` が記録する。Agent の起動は記録されないので、並列に起こすと起動ごとに確認が出る。隔離しない Agent の確認を利用者が断ると、その起動のために取ったレーンが残り、作業ツリーの編集が最長 30 分止まる（解除コマンドは、そのときの停止文に出る）。hook が発火しない、または hook の確認を表示しないホストでは `multi-agent.sh` が `FF_REVIEW_ROUND_ACK=1` をそのまま通すので、この手順だけが利用者の判断を担保する
- **原因診断と追加巡の前の点検**。以下は診断のたびに使い、`FF_REVIEW_ROUND_ACK=1` で 3 巡目以降を通す前の立ち止まり（上位視点の 3 問）にも使う。
  - **AC・スコープ照合**: その指摘対応は元 Issue の受け入れ条件（AC）を満たすために必要か。すでに AC を満たすなら、追加の堅牢化やテスト拡充は現行 PR の修正義務とせず、記録付き棄却またはスコープ外と確認したうえでの別 Issue 化で終える
  - **入力境界の現実性**: `failure_scenario=yes` が付いていても、その再現入力は実際の運用経路で到達し得るか。信頼境界内の定型出力（内部のビルド生成物・ビルド時定数など）に対する理論上の合成入力のみでしか再現しない指摘は実運用の入力境界外として、[PR Review Response Policy](./review-response-policy.md) に従い記録付き棄却または Suggestion 扱いにする
  - **パッチ連鎖の打ち切り**: 同系統の指摘が 2 巡続くなら、局所パッチを積み増さず「記録付き棄却 / 標準ライブラリ等の上位手段・設計の見直しへの切替 / スコープ外と確認した指摘に限り別 Issue 化」のいずれかで収束させ、現行 PR に修正義務が残る Warning 等を別 Issue へ逃がさない
- **上限到達後に方針転換（スコープ変更・設計変更）で再開する場合は、利用者の判断を得て追加の上限を宣言し、追加の巡を 1 巡ずつ `FF_REVIEW_ROUND_ACK=1` で通す**（例:「追加 1 巡まで」。Bash は起動コマンドの先頭の環境代入、Agent は prompt の行頭の単独行。`multi-agent.sh` を通る巡は記録されるので次の巡でまた止まる）。**追加上限は Critical / Warning の解消義務を免除しない** — 追加上限に達しても未解消の Critical / Warning が残るならマージせず、設計疑義メモへ戻す（未対応のまま残せるのは Suggestion 以下だけで、残すものは PR 本文へ記録する）。宣言しない再開は**上限の無い再開**になる — 停止条件の「新規の Critical / Warning が無いこと」は、毎巡 1〜2 件の Warning 相当（CLI 出力では `Important` 表記のことがある）が出る差分（規約文書の更新など）では実質 green 待ちと同じになり、上の「green を待たない」が効かなくなる
- 打ち切り時に残った Suggestion 以下は、[PR Review Response Policy](./review-response-policy.md) の採否と、スコープ外発見の三分岐に従って記録する。別 Issue 化するものは `/out-of-scope-issue` の bundle 統合へ流す（黙って捨てない。独立 Warning のパーキングは採用しない）

`code-simplification` は既定の非ブロック観点のままにする。単純化の Critical は修正必須だが、それ単独では push ゲートを再発火させない。複雑性を増やす方向の指摘は、失敗シナリオが無い限り Finding Discipline が Suggestion へ落とすので、対称化は重大度の入口で行う。

### CI/CD（GitHub Actions）での実行

commit pin、fork 境界、resource 検証を含む完全な workflow 例は、[Multi-CLI Review CI](./multi-cli-review-ci.md) を参照する。

---

## 運用コマンド

### 基本操作

```bash
# デフォルト実行（全CLI、分散モード）
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh"

# コスト最小化
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --strategy minimize_cost

# 品質最大化（リリース前）
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --strategy maximize_quality

# クロスモデル比較
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --mode cross-model --perspective code-review
```

### 特定CLI/パースペクティブのみ

```bash
# Claude + Codex の 2 本を明示する例
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --cli claude-code --cli codex-cli

# セキュリティ分析だけ
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --perspective security-analysis
```

`--perspective` は繰り返し指定（`--perspective a --perspective b`）でも、カンマ区切り（`--perspective a,b`）でも複数の観点を渡せる。両者は併用できる。

### 結果の確認

```bash
# 統合レポートを表示
cat .review-results/integrated-report.md

# 特定CLIの結果を表示
cat .review-results/codex-cli/code-review.md

# Criticalのみフィルタ
grep -A 5 "Critical" .review-results/integrated-report.md
```

起動時に「This run uses a new private directory instead」と別の場所が表示された回は、`.review-results/` をその場所に読み替える（[切り替わる条件](./multi-cli-agent-orchestration.md#出力先の認可と既存成果物)）。

**今回の実行プランに載った** `{cli}/` の直下にあるのは、その実行の結果だけ。今回の観点セットに含まれない前回実行の結果は、実行開始時に `{cli}/previous/` へ**退避**される（削除ではない）。したがって `ls .review-results/{cli}/` の結果を今回の指摘として読んでよいのは、**その CLI が今回のプランに載っている場合だけ**。退避が起きた実行は件数と観点名を実行ログで名乗る。

- `previous/` は**その CLI を含む実行のたびに作り直す**（前回の退避分は捨て、件数を名乗る）。「直前の実行が押し出した結果」の置き場であり、過去実行のアーカイブではない
- 退避しないもの（意図的な境界）: 今回の実行プランに載っていない CLI のディレクトリ、orchestrator が書いていない `.md`（1 行目が `<!-- Multi-CLI ... Result -->` でないファイル = 利用者のメモ等。退避物は次の実行で捨てられるため他人のファイルは動かさない）、`{cli}/` 直下の `*.md` 以外、サブディレクトリ（implement の `files/` など）
- 動かさなかった残骸のうち結果ファイルを持つものは、実行ログと統合レポートの「**Not part of this run**」節で名指しする。そこに挙がったものは今回の結果ではない
- `{cli}/` が自分以外を指す（symlink が挟まっている）場合は、指し先が出力ディレクトリの内外どちらでも、**resume の書き戻しも前回結果の削除も行わずに**中断する（検査は破壊操作より前に一括で走る）。内側を指す別名を許すと、2 つの CLI 名が同じ実ディレクトリを共有し、同じ場所から退避しつつ「今回のプラン外」と名指しする矛盾が起きるため。`{cli}/previous` が symlink の場合は指し先を追わず、リンク自体だけを外す

<a id="lane-load-gate"></a>

### レーン起動前の負荷判定

同一ホストの負荷が高い状態でレビュー / fix のレーンを並列に起こすと、子の CLI やサブエージェントが無進捗のまま stall して失敗し（ホストの stream watchdog は 600 秒無進捗で打ち切る）、再起動 1 回分の時間とトークンを失う。負荷源は自分の全件ゲートに限らず、**同じホストで動く並行セッションのゲート**でも同じ形で起きる。そこで**並列起動の直前に load average を実測し、閾値を超えていれば直列にする**。

- **閾値**: `論理コア数 × 係数`。係数の既定は **10**（1 分平均の load average と比べる）
- **根拠（実測 3 件）**: 16 コアのホストで load average 295（1 コアあたり約 18）のときにレビュー / fix の子 3 体が stall した。同じホストで load 150（1 コアあたり約 9）では stall 0。並行セッションのゲートだけが負荷源の回（自分の全件ゲートは停止中）でも stall が再現した。この 3 件から「1 コアあたり 10 を超えると stall する」を境界に取る
- **`multi-agent.sh` の挙動**: 並列実行（既定）で 2 タスク以上を起こす直前に 1 回だけ実測する。閾値以下なら**何も出さずに**従来どおり並列。閾値を超えたら、実測値・閾値・コア数を名乗る 1 行を stderr へ出し、その実行を `--sequential` と同じ逐次実行へ倒す（待機はしない。タスクは 1 本ずつ進む）。実測できない環境（load average やコア数を読めない）では 1 行の注記を出して並列のまま起動する。macOS は `sysctl` が `PATH` に無くても `/usr/sbin/sysctl` を使う
- **係数の変更**: `FF_MULTI_AGENT_LOAD_PER_CORE`（6 桁までの非負整数）。`0` で判定を無効化する。それ以外の値は設定誤りとして、プランを組む前（`--dry-run`・`--sequential`・1 タスクの実行でも）に rc=2 で止まる（既定値へ黙って倒さず、前回の結果にも触れない）
- **ホストが自分でサブエージェントを起こす経路**（`/pr-review-toolkit:review-pr` や fix レーンを Agent / Task ツールで起こす場合）は `multi-agent.sh` を通らないため、起動前に同じ閾値で自分で実測する。`uptime`（macOS / Linux 共通）の 1 分平均をコア数（macOS は `sysctl -n hw.ncpu`、Linux は `nproc`）× 10 と比べ、超えていればレーンを 1 本ずつ起こすか、負荷が下がるまで起動を待つ
- 起動プロンプトへツール呼び出し上限や報告期限を書くだけでは stall は防げない（上限付きでも stall した実測がある）。起動側の負荷判定が本体

---

<a id="host-delegation"></a>

## ホスト自身のレーンのホスト委譲（`--delegate-to-host[=<cli>]`）

review 専用。**ホスト自身のモデルのレーン 1 本だけ**を **CLI を起動せず**、実行をホスト（このスキルを動かしている Claude Code / Codex / grok / Google Antigravity のセッション）へ返し、ホストの**サブエージェント**で走らせる選択肢。対象レーンはフラグの値で決まる（Issue `#2118` で `codex-cli` / `grok-cli` へ一般化、Issue `#2785` で `antigravity-cli` を追加）:

| ホスト | フラグ | 委譲レーン | サブエージェント |
| --- | --- | --- | --- |
| Claude Code | `--delegate-to-host`（= `--delegate-to-host=claude-code`） | `claude-code` | Agent ツール |
| Codex | `--delegate-to-host=codex-cli` | `codex-cli` | `spawn_agent`（`multi_agent` 機能。codex 0.162 で stable・既定 ON） |
| grok | `--delegate-to-host=grok-cli` | `grok-cli` | `spawn_subagent`（`explore` 型。深さ 1） |
| Google Antigravity | `--delegate-to-host=antigravity-cli` | `antigravity-cli` | `invoke_subagent`（`research` 型 read-only） |

それ以外の値は exit 1 で拒否する。**スクリプト直接呼び出し**の既定（フラグなし）は従来どおり CLI を spawn する。Claude Code / Codex / grok / Google Antigravity で標準セルフレビューを始める際の**スキル側の既定**は [主担当ホストのネイティブセルフレビュー](./self-review.md#主担当ホストのネイティブセルフレビュー)に従い、ホストの起動ツールへ直接渡す。このフラグは必要としない。対象固定・受け渡し・完了判定も同節を正本とする。

### いつ使うか

`claude-code` レーンは `claude` CLI を**別プロセス**として起動するため、**その CLI がログインしているアカウント**の利用枠だけが尽きると、ホスト側のセッションが別アカウントで動き続けていてもこのレーンが実行できない。実測（2026-09-10）:

```
$ cat .review-results/claude-code/code-review.md
<!-- Status: incomplete -->
> ⚠️ INCOMPLETE — Claude Code exited with status 1.
You've hit your individual spend limit · your session limit resets 10:10pm (Asia/Tokyo)
```

同じ実行で `codex-cli` は完走し、ホストのセッションも問題なく動作していた。`claude auth` には**呼び出し単位のアカウント選択が無い**（実測 / claude 2.1.263。`login` / `logout` / `status` のみ）ので、`logout` → `login` というグローバルな切り替え以外に手段が無く、CLI 側では解決できない。`MULTI_AGENT_MODEL_CLAUDE_CODE` はモデル指定であってアカウント指定ではない。

OAuth セッションの期限切れも同じ入口になる。非対話の実行は `claude auth login` を完了できない。失敗サマリーは、ホストが Claude Code のとき、資格情報の拒否（`🔑`）でも利用枠切れ（`💳`）でも、個別の再実行より前にこの委譲を案内する。

grok をホストにした場合は別の動機がある: `grok -p`（headless）のレビューレーンが型付き判定行を含む本文を返さず `missing-review-body` で落ちる（OBS-351）。grok セッション内（`GROK_AGENT` が立つ）で grok-cli レーンが失敗すると、`--delegate-to-host=grok-cli` で再実行するコマンドが案内される。検証コマンドを打とうとして headless の承認不可で拒否される経路は、read-only レーンへシェルを渡さないことで構造的に閉じている（[grok-cli-reviewer.md の「read-only レーンのツール」](grok-cli-reviewer.md#read-only-レーンのツールシェルを渡さない)）。

このフラグは既存の CLI 復旧案内に加える選択肢であり、主担当ホストの標準レビューをスクリプト起動へ戻す条件ではない。

### 何が変わり、何が変わらないか

| | 委譲経路 |
| --- | --- |
| 変わる | 委譲レーン（既定 `claude-code`、`=codex-cli` / `=grok-cli` / `=antigravity-cli` で指定）で CLI プロセスを 1 つも起動しない。そのレーンのタスクは「委譲待ち（pending）」として報告される |
| 変わらない | プラン構築・プロンプト生成・固定 diff・タイムアウトの受け渡し・他レーンの実行・統合レポートの生成・既定の挙動（フラグなし） |

対象はホスト自身のレーン 1 本だけ。他レーンを同じ経路へ流すと「複数の**違う**モデルを同じ diff に当てる」という本ツールの目的が黙って失われる（レポート上は観点が埋まったまま、実体はホスト 1 モデルの多重実行になる）。ホストと違うモデルのレーンを指定しないこと（`--delegate-to-host=codex-cli` を Claude ホストで使う等）。ホスト種別の env は継承されうるので、案内の判定にだけ使い、実行経路は変えない。委譲するレーンの選択は運用の規範。

**`--route full` との組み合わせ**: `multi-review.sh --route full --delegate-to-host=<cli>` は主（4 観点）をホストのレーン、副（`comprehensive-review` のクロスレビュー）を別モデル（`codex-cli`。ホストが Codex なら `claude-code`、未導入なら `grok-cli`）にする。`--route fast` とは併用不可（exit 2）。委譲を付けない `--route full` の主は常に `claude-code` で、ホストが違えば[モード](#モード)節の食い違いの案内が出る。

### 手順（同じコマンドを 2 回）

1. **1 回目**: 通常のレビュー引数に `--delegate-to-host` を足して実行する。他レーンはそのまま走り、委譲レーンはプロンプトが書き出されて **stdout に handoff ブロック**が出る。終了コードは **3**（委譲待ち。失敗の 1 とは別の値）

   ```bash
   ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --delegate-to-host
   ```

   ```
   <<<FF-DELEGATED-TASKS>>>
   count=1
   task-type=review
   output-dir=/abs/path/.review-results
   --- task ---
   FF-REVIEW-DELEGATED: /abs/path/.review-results/claude-code/.delegated/generations/<generation>/code-review.prompt.md
   handoff-format=2
   generation=<generation>
   cli=claude-code
   cli-name=Claude Code
   perspective=code-review
   task-type=review
   timeout=900
   allowed-tools=Read,Grep,Glob
   prompt-file=/abs/path/.review-results/claude-code/.delegated/generations/<generation>/code-review.prompt.md
   output-file=/abs/path/.review-results/claude-code/.delegated/generations/<generation>/code-review.response.md
   prompt-digest=<sha1>
   superseded=0
   <<<END-FF-DELEGATED-TASKS>>>
   ```

2. **ホストが実行する**: サブエージェントへ渡すのは、行頭の `FF-REVIEW-DELEGATED: <prompt-file>` と、その prompt-file のパスを読ませる指示だけである。本文は渡さない。prompt は 1 観点で大きく、本文を親の文脈へ通すと渡しと写しの 2 回分を消費する。受理の digest と走行中ガードは、ディスク上のファイルで判定する。各サブエージェントの戻り値は、起動したときに handoff の観点名と `output-file` へ結び付ける。ログから後で対応付けない。**`<task-notification>` / 完了通知の本文から写さない** — 完了通知は `<` `>` `&` を `&lt;` `&gt;` `&amp;` の実体参照へ書き換えるため、通知本文から写すと破損した文字列が混ざる。代わりにサブエージェントの transcript（jsonl）から最終応答を取り出して書く。Claude Code では Agent ツールが起動時に返したエージェント ID を渡す — `--extract-subagent-response --agent-id <agentId> --output-file <output-file>`。スクリプトが `CLAUDE_CODE_SESSION_ID` のセッションの `subagents/agent-<agentId>.jsonl`（`~/.claude/projects/` または `CLAUDE_CONFIG_DIR/projects/` 配下）を自分で解決し、別セッションの ID・存在しない ID・置き場の途中の symlink は読み取り境界で止める。Agent ツールが返す `output_file` のパスは渡さない — その形は OS で違い（macOS / Linux は transcript への symlink、Windows のデスクトップ版は 0 バイトの通常ファイル）、パスを親に選ばせると片方で必ず止まる（Issue `#3293`）。`CLAUDE_CODE_SESSION_ID` が無い・サブエージェントを起こしたセッションと違う回だけは、その `subagents/agent-<agentId>.jsonl` の実パスを下のパスの形で渡す（パスの形の検査 — 途中の symlink と通常ファイル以外の拒否 — は通るが、セッションと置き場への限定は掛からない。`~/.claude` が symlink なら実体側のパスを渡す）。ほかのホストは `--extract-subagent-response <transcript.jsonl> --output-file <output-file>` で transcript のパスを渡す（Google Antigravity で `transcript.jsonl` の `content` / `tool_calls` が省略されている場合は `transcript_full.jsonl` を渡す）。抽出成功時は対応する `delegated-review` レーンのみが解放される。親が本文を手で加工しない（要約・整形・エンティティの書き換えをしない）。サブエージェントはファイルを作らない（read-only。`allowed-tools` は CLI 起動経路で与えていた許可と同じ）。このパスは世代別の応答受け皿で、最終結果 `<output-dir>/<cli>/<観点>.md` は受理後にオーケストレータが書く。**worktree は触らない** — 1 回目と 2 回目のあいだにツリーが動くと、2 回目のリビジョンガードが結果を破棄する

3. **2 回目**: 先行・継続証跡の指定によって再実行方法を選ぶ。書き戻した結果は同じ本文・digest 検査を通して受理され、統合レポートが生成される。`--fresh` は併用不可（下記）

   - **`--require-prior-review` / `--continue-review` がない場合**: **1 回目のコマンドに `--resume` を足す**。受理済み観点を保ち、残る応答を同じ巡へ取り込めるので、1 観点ずつ答える場合も付ける
   - **どちらかを指定した場合**: **全 pending 応答を書き終えてから**、handoff に表示された元のコマンドを **`--resume` を付けず**再実行する。先行・継続証跡は通常どおり検証される。モデル・config 選択の環境変数も初回と揃える（表示コマンドが任意の環境を復元するわけではない）。一部の応答だけで再実行すると、次の実行で受理済みの結果も消去・再委譲されるため、全応答を揃えて一括で取り込む。`--resume` との拒否は維持する — 先行レビューより前のキャッシュを順序の証明に使わせないためである
     - `--continue-review` 単独の場合、直前の委譲待ち（exit 3）で完了した外部 CLI の結果を観点ごとに引き継ぐ。継続用の写し・HEAD・base・差分・観点・モデル設定などの入力が一致し、手元の出力と保存済みの結果を照合できた場合に限る。base が前進した場合は、差分が同じで委譲応答を受理できても外部 CLI は再実行する。出力が不完全・欠落・変更された観点も再実行する。全外部レーンを引き直すには表示コマンドの先頭に `FF_REVIEW_RERUN_EXTERNAL=1` を付ける
     - `--require-prior-review` を含む場合は、継続との併用時も先行レビュー後の実行順を保つため外部 CLI を再実行する

stderr と統合レポートの pending 節は、同じ再実行方法・元の引用コマンド・環境維持を案内する。

**一部の応答を先に採用してしまった場合**: 表示された pending だけを補うと、受理済み観点が次回は再委譲されて交互に未完了になる。消費済み応答を初回の受け皿へ戻すだけでは、対応する request も消費されているため復旧しない。旧出力先を変更・削除せず保存し、元のコマンドの末尾に **新しい空ディレクトリを指定する `--output-dir`** を追加して開始し直す。出力先は worktree 外または gitignore 済みの場所を選ぶ（`--evidence` の clean worktree 条件を保つ）。他の引数、先行・継続証跡、モデル・config 選択環境は維持する。新しく生成された **全 prompt-file のパス**（本文ではない）をホストの read-only サブエージェントへ渡し、起動時に観点と output-file を結び付ける。戻った最終応答は、親が無加工で **新 handoff の全 output-file** へ一括で書いてから、新コマンドを `--resume` なしで再実行する。旧世代の応答を新世代へ移して採用させない。同じ HEAD の再実行は同じ巡で、出力先を替えても巡を追加しない。旧出力先には既存の応答・レポート・未採用記録を残す。

### 委譲再開の入力照合と世代

起動時に解決した base の OID を配布用の差分・照合・証跡に使う。配布までに fetch で追跡 ref が前進しても差分が同じなら続行する。HEAD や差分などが変われば、変更項目と前後の値を示して配布を止める。説明文や環境変数はハッシュで比較する。

入力の `manifest` と安全に引用した初回コマンドの `invocation`、HEAD・照合キー・世代の `metadata`、旧未採用記録の `unadopted` を `<output-dir>/.delegation-state/` へ保存する。`--route`・`--description` も保存対象である。

- **同じ HEAD の未完了委譲を `--resume` する場合**: 入力が初回と違えば非 0 で停止し、初回のコマンドを表示する。この判定は応答・request・prompt・レポート・キャッシュの書き換えより前に行う。応答を stale へ動かしたり、新しい引数で handoff を出し直したりしない。表示された変更成分を初回と同じに戻し、`MULTI_AGENT_CONFIG` など config 選択に必要な環境も揃えてから、表示された初回引数で次に 1 回 `--resume` すれば、その応答を受理できる。保存コマンドに含む環境変数はモデル選択用だけであり、任意の環境は復元しない。コード・toolkit など入力の変更が意図したものなら、旧応答を保存したまま `--resume` を外して新しい巡を始める（旧世代は未採用として報告される）
- **新しい HEAD で次の巡を始める場合**: 旧未完了の委譲を未採用として報告し、新しい世代の handoff を作る。旧世代の遅延応答は旧世代の受け皿へ残り、新世代の応答と混ざらない。新しい handoff の応答は最初の再実行で受理できる（通常は `--resume`、先行・継続証跡を伴う場合は上記の一括取り込み）。世代は新 HEAD の巡ごとに分けるが、ランダム値や mtime を resume の照合キーには入れない
- **初回記録が不明な場合**: 旧形式の request だけが残り manifest が無い、記録が壊れている・重複している・symlink になっている場合は、新 HEAD でも既存ファイルを変更せず停止する。表示された旧応答の保存先を確認する。入力を推測して破棄・採用しない。これはオーケストレータの再開契約であり、アダプタ単独呼び出しの旧形式互換は維持する

ここでの受理は下の本文・digest・書き込み確認も通ることが前提で、失敗したレビューを完了へ格上げするものではない。

### 併用できないもの・止まるところ

- **`--fresh` とは併用できない**（起動時に拒否する）。`--fresh` は出力ディレクトリの中身をホストの結果も受け渡しファイルもまとめて `.prev-<時刻>/` へ退避するので、2 回目が毎回新しい handoff になって収束せず、しかも完了済みのレビューが一度も読まれないまま退避される。掃除が必要なら [退避専用経路](#archive-only) を先に1回使い、その後はfresh/archive-onlyを外して通常起動する
- **委譲を指定したまま結果を残した状態で、フラグを落として（または別レーンの委譲で）再実行すると中断する**。その結果パスはこの実行がクリアする対象そのものなので、素通しにするとホストの成果物が 1 行の通知も無く消え、そのうえ枯渇していて動かない CLI が起動される。再実行するか、案内される `rm` で委譲を明示的に放棄する

### 受理の条件（ここは緩めない）

- **同じプロンプトへの応答であること**: handoff 時にプロンプト本文の digest を `.delegated/generations/<generation>/<観点>.request` へ記録し、受理時に再計算して突き合わせる。diff・base・観点ファイル・`--description` のどれが動いても digest が変わるので、**前回の入力を見た結果が今回の結果として載ることはない**
- **レビュー本文として成立していること**: CLI 起動経路と**同じ**受理ゲート（共有関数 `review_body_present`。有効な型付き判定行 `- verdict: …` / `- verdict: none` が 1 行以上あること）を通す。散文の重大度行だけの応答は受理せず、正規形の理由（`REVIEW_BODY_REFUSAL_PHRASE`）で退避して handoff をやり直し、CLI 起動経路と同じ拒否の診断を stderr へ 1 行出す（`typed-verdict: claude-code/<観点>: prose-only review refused (no valid verdict line)`。CLI 起動経路は `<CLI 表示名>/<観点>` を名指しする）
- **型付き判定行の契約はプロンプトに入っている**: `prompt-file` は CLI 起動経路と同じ `build_prompt` の生成物で、finding ごとの型付き判定行（`- verdict: severity=… failure_scenario=… confidence=…`、指摘ゼロなら `- verdict: none`）を要求する `## Typed Verdict Lines` 節を含む。サブエージェントの応答は要約・整形せず、その行を含んだまま、親が `output-file` へ無加工で書く — ホストが本文を書き直して型付き判定行を落とすと、その観点の応答は受理されない
- `<!-- Status: incomplete -->` / `discarded` を名乗る応答は受理しない（失敗した実行のサルベージをホスト経由で「完成した結果」へ格上げしない）。判定は**本文全体**に掛ける — リビジョンガードが破棄した成果物は `> DISCARDED — …` バナーを前置してからヘッダーを続けるので、先頭 1 段落だけを見る形では素通りする
- ヘッダーを剥がした後もまだ結果ヘッダーが残っている応答（前置きの後にヘッダーがある / 複数の結果を連結した）は受理しない。入れ子のヘッダーを持つ成果物になり、外側が complete を名乗りながら内側が別の status を名乗りうる
- 受理は**書けたことを書いたファイル自身で確認してから**確定する。確認が取れなければホストの応答を消さずに残し、パスを名指しして止まる
- 委譲応答に `&lt;` / `&gt;` / `&amp;`（HTML 実体参照）が含まれる場合、`--resume` は未展開転記とみなして採用を拒否し、該当観点と `.response.md` のパスを名指しして終了する（`.response.md` と `.request` は残置）。`<task-notification>` からの手コピーではなく `--extract-subagent-response --agent-id <agentId> --output-file <path>`（Claude Code。ほかのホストは `<transcript.jsonl>`）で生テキストを復元してから再 `--resume` する。レビュー内容そのものが実体参照を正当に含む場合のみ、`--allow-html-entities` を明示して `--resume` する

digest 不一致や本文不成立で受理しなかった応答は**捨てずに**、その世代の `<観点>.response.{stale,rejected}.<時刻>.md` へ退避し、パスを名指ししたうえで handoff をやり直す。同じ HEAD の初回入力との不一致は、その前段で無変更停止するためこの退避を行わない。受理した結果は最終結果パスへ `write_output` と同じヘッダー（`<!-- CLI: Claude Code -->` / `<!-- Status: complete -->`）で書かれるので、レポートからは CLI 起動経路の結果と区別がつかない。

### 委譲待ちの見え方

- 統合レポート: 当該観点の節が `**Result source:** delegated to the host (pending)` と `🤝 **DELEGATED — pending host execution** ... **INCOMPLETE**` を持つ。消費側ゲートが見る `INCOMPLETE` を名乗るので、**委譲したまま誰も実行していないレビューが「未完了なし」として通ることはない**
- 前回の未解消 Critical は、委譲待ちの観点については**保持される**（失敗・スキップと同じく「解消が証明されていない」側）
- 終了コード: 委譲待ちがあり他に失敗が無ければ **3**。失敗が 1 件でもあればそちらが優先で **1**（「ホストを待てばよい」と「レビューが失敗した」を取り違えさせない）

### 受け渡しファイルの置き場所

`<output-dir>/<委譲レーン>/.delegated/generations/<generation>/` 配下に `<観点>.prompt.md` / `<観点>.request` / `<観点>.response.md` と受理しなかった応答の退避を置く。ホストは handoff の `output-file` を使い、世代や最終結果のパスを組み立てない。初回入力の記録は `<output-dir>/.delegation-state/` に置く。どちらもドット始まりなので、前回結果の退避（`<cli>/*.md` だけを見る）にも「Not part of this run」の名指し（ドット始まりを外す）にも掛からない。`--fresh` を付けた実行では出力ディレクトリの他の中身と一緒に退避される。

---

## トラブルシューティング

### CLIが見つからない

```
ERROR: codex is not installed
```

**対応**: フォールバック設定に従い、自動的に別のCLIに再分配されます。これは**未インストール時のプラン構築限定**の挙動です。手動で特定CLIをスキップするには：

```bash
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --cli claude-code --cli grok-cli
```

### タイムアウト

既定はレビュー 900 秒/CLI です（explore 600 秒・implement 900 秒）。CLI が先に応答すればその時点で次へ進むため、上限を大きく取っても速い CLI の待ち時間は増えません。上書きは `--timeout` で行います：

```bash
# 上限を延ばす（既定: 900秒）
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --timeout 1800

# 短く切り上げる（例: 手早く様子を見たいとき）
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --timeout 180
```

> `REVIEW_TIMEOUT` 環境変数はアダプタを直叩きする場合の既定値にしか効きません。`multi-review.sh` / `multi-agent.sh` は常に `--timeout` をアダプタへ明示的に渡すため、この経路では無視されます。

### CLI がタイムアウト・異常終了したとき

そのタスクは**失敗として報告され、別 CLI での自動再実行は行われません**（実行時 fallback は意図的に持たせていない）。

`distributed` review で、headless Grok が型付き判定行を返せない既知の経路（コマンド実行を要する観点。名簿は `headless_grok_unreliable_review_perspectives` の 1 か所。着手時は `error-handler-hunt` と `security-analysis`）は、所有・fallback・コスト調整後のプランで利用可能な別 CLI へ割り当て、理由とコスト帯を表示します。明示した CLI と除外を越えた振替は行わず、代替が無ければ dry-run でも非 0 で停止して代替条件を示します。Grok 自身への native 委譲は対象外です。pair / cross-model で明示したモデルの組はこの自動振替では変えません。実行時 fallback は従来どおり無しで、失敗サマリーが回し直しコマンドを出します。

失敗サマリーの単発・代替 CLI・新しいホスト委譲のコマンドは、元の出力先内の隠しディレクトリ `.recovery-*` を、独立した復旧コマンドごとに分けて明示します。元の ignore 境界を維持し、複数の復旧を続けて実行しても先の結果を退避しません。元の結果・キャッシュ・レポート・委譲世代を保持し、元と補完の両方を確認します。委譲の 2 段は表示された同じ新規出力先で、初回の引数に `--resume` だけを足して回収します。これらは別の実行であり、元の巡を完了済みに変えたり、別実行の結果を混ぜて 1 件の prior-evidence として受理したりしません。単一の prior-evidence が必要なら、元を保持したまま新規出力先で必須観点一式を実行します。同じ入力の未完了レーンだけを再開する場合は、下の `--resume` 手順を使います。（既定出力ディレクトリ直下の `.recovery-*` がさらに失敗したときの再案内は、入れ子にせず親の既定ルート直下へ並べます。）

- 理由: 同じ差分を別のモデルに見せることがこの仕組みの目的なので、黙って差し替えるとレポート上は観点が埋まって見えるのに実際に見たモデルが変わる。代替先はコスト帯が上がる場合がある（`codex-cli` → `claude-code` は standard → premium）。タイムアウト後の再試行は同じ制限時間をもう一度消費するだけになりやすい。
- 打ち切り前に得られた部分出力は捨てず、`Status: incomplete` 付きの結果ファイルとして保存し、統合レポートにも `INCOMPLETE` バナーを出します。**未完了の節は「指摘なし」ではなく「未確認」と読むこと。**
- 失敗サマリーが 2 つの再実行コマンド（同じ CLI に時間を足す／設定上の代替 CLI を明示実行する）を出力するので、選んで実行します。
- 保存された CLI stderr から**資格情報の拒否**（🔑）と**クレジット・利用残高の枯渇**（💳）を切り分けて、前者はその CLI の再ログインコマンド、後者は再実行しても同じ結果になる旨を併記します。資格情報の拒否には、`Failed to authenticate` / `OAuth session expired` / `could not be refreshed` を含みます。同じ 3 語が stdout の部分出力の最初の非空行の行頭にある形も auth に数えます（引用・箇条書き・フェンスの行は数えません）。`claude-code` レーンが 💳（利用枠切れ。`You've hit your weekly limit` の告知文が stdout の最初の行に出る形も含む）または 🔑 で落ち、ホストが Claude Code（`CLAUDECODE=1`）のときは、個別の再実行コマンドより**前に** 🤝 行で[ホスト委譲](#host-delegation)の 2 段の手順（`--delegate-to-host` → `--resume`）を出します。🤝 の文言は原因ごとです（利用枠切れは out of quota、認証拒否は資格情報の拒否で、非対話では `claude auth login` を完了できない旨）。stdout 形は案内とスキップにだけ使い、「主担当のみで完了」には数えません。自ホストの主担当レーンを別モデルで埋めると、主担当の完了やモデルの独立性を保証できないためです。主担当以外の CLI の代替選択は [失敗時の担当選択](./self-review.md#失敗時の担当選択) に従います。切り分けられない失敗はこれまでどおり 2 つの再実行コマンドだけになります（判定材料は保存済みの stderr だけで、認証状態を問い合わせる追加の API 呼び出しは行いません）。
- 同じ stderr から**引数リスト超過による起動失敗**（📏 / `Argument list too long` = E2BIG）も切り分けます。これは CLI が 1 バイトも動いていない失敗なので、時間延長も再ログインも的外れです。プロンプト本文（diff 込み）は argv に乗らず stdin か prompt ファイルで渡すため、diff の大きさでは起きません。残る argv は CLI 自身のフラグだけ（`MULTI_AGENT_MODEL_<CLI>` 由来のモデル指定・サンドボックス / 権限フラグ・grok の prompt ファイル path）なので、巨大な `MULTI_AGENT_MODEL_*` の値か、`getconf ARG_MAX` より遥かに小さい上限を持つ環境（Windows / Git Bash の CreateProcess は約 32KB）を見ます。**`--changed-files` / `--description` はアダプタへの引数であって CLI の argv には現れない**（値はプロンプトへ入る）ので、そちらを疑わないこと。
- **モデル側のプロンプト超過**（📐）も切り分けます。CLI は起動してモデルへ送ったが、リクエストごと拒否された形で、文言と出力先は CLI ごとに違います（claude-code は stdout の部分出力に `API Error: 400 ... invalid_request_error ... prompt is too long`、codex-cli は stderr）。原因が CLI 側ではなく**レビュー対象側**にあるため、時間延長・再ログイン・代替 CLI のどれでも直りません。案内には**この実行が実際に固定した diff のバイト数と変更ファイル数**が添えられ、統合レポートと失敗した観点の成果物にも同じ実測値が載ります。**この実行がプロンプト超過で全滅した場合**は、個別の再実行コマンドより**前に**「まず diff を確認せよ」の集約案内（統合レポートでは `📐 PROMPT TOO LONG` の引用ブロック）を出します — 巨大 diff の既知の混入元（`.gitignore` に載っていない生成物や、退避済みの過去結果 `<output-dir>/.prev-<timestamp>/`）を名指しするためです。「全滅」の条件は「プロンプト超過が 1 件以上あり、別の原因（🔑 / 💳 / 📏）に分類されたタスクも、成功したタスクも、スキップされたタスクも無い」ことです。**原因を特定できなかったタスクは阻害しません**（材料が無いだけで、別の原因だったとは限らないため。実測では 1 CLI が stdout も stderr も材料を残さずに落ちました）。**タイムアウトしたタスクがあれば全滅とは言いません**（個別の切り分けもタイムアウトに対しては原因を断定しないので、集約側も断定しません）。前回結果を再利用したタスク（`--resume`）は判定の分母から外します。モデルの context 窓を推測した実行前の diff サイズ警告は行いません（閾値は CLI とモデルで違い、誤警報になるため）。codex-cli だけは、turn 入力のプロトコル上限である 1048576 文字を超えるプロンプトを起動前に止めます。削除ファイルの本文はレビュー diff から既に省いてあり、案内は別の `--base` か変更の分割を示します。この停止の文言は `prompt is too long` なので、上のプロンプト超過の分類に乗ります。UTF-8 の文字数はバイト数以下なので、バイト数が 1048576 以下のときは python3 を使いません。超えるときだけ `python3 -I` で文字数を数え、計測に失敗したときは CLI を起動しません。
- 誤診を避けるため、プロンプト超過の語彙照合は 2 段になっています。`prompt is too long` のような**拒否文そのもの**は CLI の stderr であれば単独で採り、`context length` / `input too large` / `token limit` のような一般的な語は **API エラーの文脈語（`API Error` / `invalid_request_error` / 400・413 など）が同じ行に並ぶこと**を要求します。とくに `token limit` は `monthly token limit`（= 残高・プラン上限）と語を共有するため、`context` / `prompt` / `input` の同一行共起も求めて 💳 の材料を奪いません。成果物へ保全された**部分出力**側はさらに厳しく、`API Error: ...` のように**行頭がエラーの体裁である行**だけを見ます（レビュー本文がプロンプト超過を話題にしていても誤診しないため）。拾えなかった回は従来どおりの案内へ落ちます。
- 資格情報の拒否（🔑）・残高の枯渇（💳）と切り分けられた失敗が出た時点で、**同じ実行内に残っている同一 CLI のタスクはスキップします**（フル setup を払ってから同じ失敗を引かないため）。スキップしたタスクは実行ログで `⏭ Skipped <cli>/<perspective>` として名指しされ、統合レポートにも `⏭ SKIPPED`（`INCOMPLETE` 併記）の節が出ます。**スキップは「失敗」ではなく「未実行」**なので、次回の `--resume` では通常どおり再実行対象になります。引数リスト超過（📏）・プロンプト超過（📐、超過量は観点ごとのプロンプト長で決まるため短い観点なら通る余地がある）・切り分け不能な失敗・**タイムアウト（時間を足せば通りうる）ではスキップしません**（推測でカバレッジを落とさないための fail-open）。前回の未解消 Critical がある観点がスキップされた場合、その分類は「解消が証明されていない」ものとして保持されます。

<a id="review-resume"></a>

### 未完了観点の再実行（`--resume`）

同一の task・CLI・base・HEAD・perspective 集合・設定・レビュー diff・説明文（`--description`）で未完了観点だけを再実行する場合は `--resume` を使う。成功済み結果は `.review-results/.resume-cache/` から内容 hash を検証して再利用され、欠落・破損・入力不一致は再実行へ倒れる。ホスト委譲の同一巡の入力違いは、上の [入力照合](#委譲再開の入力照合と世代) で書き換え前に停止する。timeout は identity に含まれないため、失敗後に延長して再開できる。統合レポートの各節には `reused` / `executed` が表示される。

照合キーはオーケストレータとその構成ファイル、アダプタとその構成ファイル、観点、モデル、config、固定 diff などの入力を hash する。例外は、正規の同梱 `scripts/agent-config.yaml` にある厳密に 1 行の `toolkit_version` だけで、この行だけの版差なら完了済みの結果を再利用できる。それ以外のバイトは改行形式（CRLF）や末尾改行も含めて比較する。環境変数・プロジェクト設定・`--config` による指定、symlink、正規の metadata と確認できない config はファイル全体を比較する。実効キー・アダプタ・観点・各構成ファイル・HEAD・base などが変われば従来どおり照合キーを変える。

入力部品のラベル付き hash は `.resume-cache/<identity>/inputs` と `.resume-cache/last-inputs` に残す。再利用できなかった回はキャッシュ不採用の理由を表示し、前回と違う入力部品のラベルも最大 8 件表示する。これは原因調査の材料であり、同じ引数・版・HEAD でも別 CLI の完了済み結果が再実行された過去観測の原因を解明したことにはならない。

```bash
# 例: 同じ CLI に時間を足して再実行
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task review --resume --timeout 1800

# 例: 代替 CLI を自分の判断で明示実行
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-agent.sh" --task review --cli claude-code --perspective code-review
```

### CLI が非インタラクティブモードでハングするとき

`-p` / `--print` 系の非インタラクティブモードでハングする CLI があります（Cursor CLI がそうで、issue #240 でラインナップから外した理由の 1 つ）。

**回避策**:

- 必ずアダプタ経由で実行する。アダプタは自前のウォッチドッグで待つので、`timeout(1)` を持たないホスト（stock macOS）でも期限で打ち切れる。手元で `timeout 120 <cli> ...` とラップする方法は使えない
- その CLI をスキップして別 CLI に振る: `--cli codex-cli` など

### 前回のレビュー結果が残って中断する

未解消 Critical のガードが中断する状況は **3 分類**あり、**`--fresh` が正解なのは 1 つだけ**である。残り 2 つでは `--fresh` は有害で、案内も `--fresh` を提示しない。

| 分類 | 何が起きているか | 復帰手段 |
| --- | --- | --- |
| **残骸は読める** | 別 branch/base/scope の結果が残っている（別 PR の `.review-results/` など） | 本文を確認してから、絞り込みなしのフルレビュー。捨ててよいと判断したら `--fresh` |
| **ファイルを読めない** | レポートが在るのに読めない（権限・破損） | **`--fresh` を使わない**。読めない状態を直してから再実行する — 読んでいない Critical 状態を退避すると、未解消のまま「無かったこと」になる |
| **系列を作れない** | いま立っているリポジトリ状態から系列 ID を作れない（worktree の外・プロジェクトルートが消えた・HEAD が壊れている） | **`--fresh` を使わない**。壊れているのは残骸ではなくリポジトリ側なので、退避しても直らず有効な状態を捨てるだけ。案内はルート不在ならそれを名指しし、残る 2 つ（worktree の外 / `.git/HEAD` の破損）は git から区別できないため両方を名乗って両方の直し方を出すので、その箇所を直して再実行する |

**`--fresh` を一律の復帰手段として使わないこと。** 中断の案内は分類ごとに書かれており、`--fresh` を提示しない分類ではそれが意図である。

以下は 1 つ目（残骸は読める）の場合の詳細。別 PR の `.review-results/` が残っていると、未解消 Critical の系列ガードが「別 branch/base/scope の状態」として絞り込み実行を非 0 で止める。案内の「Run an unfiltered full review」は、`--perspective` / `--exclude-perspective` / `--mode cross-model` を付けないフルレビューを指す（`bash scripts/codex-review.sh --base <branch>` で足りる。`--cli` は絞り込みではない）。残存結果を確認せず捨ててやり直すなら `--fresh` を付ける。`--fresh` はライブ出力ディレクトリの中身を、その**内側**の `.review-results/.prev-<timestamp>/` へ移す（実行中 lock は残す）。退避先が出力ディレクトリ配下なので、`.review-results/` を ignore していれば退避先も追加の設定なしで無視される。旧版が作った兄弟形式の `.review-results.prev-*/` は自動回収しない。残っていれば `rm -rf .review-results.prev-*` で消す（`.explore-results` / `.implement-results` も同じ）。

```bash
# フルレビューとして新しい系列を開始する（手動退避は不要）
bash scripts/codex-review.sh --base develop

# 残存結果を timestamp 付きへ退避してから実行する
bash scripts/codex-review.sh --base develop --fresh
```

cold/clear の新ブランチではfreshは不要である。旧Criticalが残るfiltered/full委譲の経路は、以下の明示退避を先に1回使う。同じブランチでは未解消Criticalを退避せず、通常継続のcarryを守る。

<a id="archive-only"></a>

### レビューを起動しない退避（`--archive-only[=<previous-branch>]`）

cold/clear の新ブランチは `--fresh` 無しで開始する。前ブランチの current-format Critical が残るとき、絞り込みレビューは、手元のブランチ名と reflog の checkout 元のうち系列 token に一致するものがちょうど 1 件で、その GitHub PR が origin の設定 URL と同じ owner/name のマージ済み PR（fork や GH_REPO の指す別リポジトリは含めない）かつ origin のリモート ref が無く、手元に残るそのブランチの先端（削除済みなら、そのブランチから離れたときの HEAD reflog の commit）がマージ済み PR の head と一致するときだけ、その系列を自動退避して新しい系列を始める。系列 token は commit を含まないので、その head をこの Critical が見ていたことまでは証明しない。ダイジェストから旧名やマージ済みかを逆算はしない。一致が 0 件か複数、origin が無い、照会先が origin と違う、fork の PR、リモート ref が残る、PR が未マージ、head の commit が一致しないか取れない、または照会が失敗したときは、今までどおり中断する。そのときは旧ブランチ名を呼出側で確認し、先に退避だけを 1 回実行する。削除済みの旧ブランチ名も、手元の名前が token と一致すれば照合できる。

```bash
# 確認した旧ブランチ名と、旧runと同じbase identityを渡す（developとorigin/developは同値）。
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --route full --base develop --archive-only='feature/old' --output-dir .review-results
# この行を保存し、ホスト応答を書いた後は同じargvへ --resume だけ足す。
ff_require_toolkit_root && ff_require_consumer_root && FF_DEV_TOOLKIT_ROOT="${FF_DEV_TOOLKIT_ROOT}" bash "${FF_DEV_TOOLKIT_ROOT}/scripts/multi-review.sh" --route full --base develop --delegate-to-host=codex-cli --output-dir .review-results
```

`fast` の退避も1行目の route を変えるだけである。次の通常fastレビューには委譲を付けない。bare `--archive-only` は空出力または正しいclear reportに限る。Critical があれば、明示した旧ブランチが現在と異なり、旧runと同じ正規化base identity・branch scopeで既存tokenが一致することを要求する。同じブランチのCriticalはbaseを変えても退避できず、通常継続のcarryへ残る。

この操作はCLI検出・sandbox probe・CLI更新・レビュー巡回・plan・report/evidence生成を行わない。review専用で、route/config/base/output-dir以外のレビュー構成、fresh/delegate/resume/dry-run/staged/evidence/list/print/setとの併用はrc2。成功または対象0件はrc0、保全/I/O/lockの停止はrc1であり、レビュー完了の判定には使わない。

全lane・全generation・legacyのrequestはresponseがあっても未採用として停止する。元の初回invocationで回収を終えてから再試行する。symlink/読取不能、report不在の残骸、corrupt/legacy/token不一致、委譲state不整合もbytesを動かさず止める。出力先のroot/tracked境界の取得不能は通常レビューでも停止する。未知の旧ブランチやbaseを推測せず、必要な値を確認する。エラーのCritical用コマンドは、確認した旧branch/baseを代入するテンプレートとして表示する。cold/clear用のbareコマンドと区別し、temporaryなconfig/base環境変数は再実行用の明示引数へ保持する。detached HEADではcold/clearを退避できるが、未解消Criticalの退避には現在の名前付きbranchも必要である。

退避先は従来どおり出力内側の `.prev-<UTC>/`。既存archiveとlockは動かさず、dotfileも含めた固定在庫を運び、統合reportを最後に移す。移動途中の失敗・捕捉できるsignalでは既存lockを保持し次の実行を止める。process終端だけでlockを消さず、partial archiveとlive reportの整合を確認・復元してから扱う。退避されたreceiptは診断bytesの保管で、旧絶対pathの検証が有効だとの認定ではない。通常freshの終了時lock解放は従来どおり。空の通常freshでもarchive蓄積通知を行う。出力ディレクトリを読めない・辿れない場合は空扱いせずrc1で停止する。


中断経路の終了コードは非 0 である。`| tail` で受けるとパイプの exit 0 に化けるので、`pipefail` を付けるか終了コードを直接見る。

### 結果の不整合

Cross-Modelモードで異なるCLIが矛盾する結果を返した場合：

- 信頼度スコアが高い方を優先
- Critical/Warning は両方報告（安全側に倒す）
- Suggestion/Info は重複除去
- 複数レーンの一致（別モデル同士と、同じモデルの複数観点）の扱いの正本は [PR Review Response Policy](./review-response-policy.md#重要度別対応ルール)

---

## 関連ドキュメント

- [REVIEW_AGENT_CREATION_GUIDE.md](../../06-reference/REVIEW_AGENT_CREATION_GUIDE.md) — 汎用レビューエージェント作成ガイド
- [ai-tools-integration.md](./ai-tools-integration.md) — AIツール統合・コスト比較
- [git-workflow.md](./git-workflow.md) — AI駆動Git Workflow
- [grok-cli-reviewer.md](./grok-cli-reviewer.md) — Grok CLI セットアップ
- [COPILOT_AGENTS.md](../../06-reference/COPILOT_AGENTS.md) — Copilot エージェント定義（従量課金・オプトイン）
