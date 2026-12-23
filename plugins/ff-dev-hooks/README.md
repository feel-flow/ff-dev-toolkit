# ff-dev-hooks

Codex CLI 向けの独立フックプラグインです。`ff-dev-toolkit` の全イベントのフック定義と実行時依存ファイル（`hooks/`・`scripts/`・`tests/lib/` のうち実行時に必要な閉包）を自己完結の通常ファイルとして同梱します。

## なぜ分離したか

Codex CLI 0.179.0 はフック定義に加えてプラグイン同梱内容のハッシュを照合します。スキルや文書だけの更新でも同じ配布物が変わるため、同一プラグインのままだと更新のたびに `plugin contents changed; hook approval required` でフックが停止することがあります。

`ff-dev-hooks` にフックと依存先を分離し、`ff-dev-toolkit` 側の `.codex-plugin/plugin.json` から空の `hooks/hooks.codex.json`（`{"hooks": {}}`）を参照させることで、以下を両立します。

- `ff-dev-toolkit` のスキル・文書だけの更新では、`ff-dev-hooks` の内容・版・ハッシュが変わらず再承認 0 件になる
- `ff-dev-hooks` のフック定義・実行スクリプト・間接依存ファイルが変わった場合は、Codex 標準のレビューと再承認が維持される
- 承認済みの `ff-dev-hooks` から `ff-dev-toolkit` 側の未承認スクリプトを動的に実行する経路を持たない
- Claude Code / grok CLI / Google Antigravity は `ff-dev-toolkit/hooks/hooks.json` を引き続き使用する（本プラグインには `hooks/hooks.json` を置かないため二重登録されない）

## 互換性のある版の組み合わせ

| `ff-dev-hooks` | `ff-dev-toolkit` | 備考 |
| --- | --- | --- |
| `1.0.x` | `>=4.2.1 <5.0.0`（空 `hooks.codex.json` を持つ分離版） | 機械可読の正本は [compat.json](./compat.json)。分離前の `<=4.2.1` とは `hooks/hooks.codex.json` の非空検出で区別し、併用時は `double-registered` |
| 未導入（切り戻し） | `<=4.2.1`（分離前・非空 `hooks.codex.json` 版） | 旧版単独の構成（`legacy-ok`） |

## 新規導入と初回承認

```bash
# マーケットプレイス登録（未登録の場合）
codex plugin marketplace add feel-flow/ff-dev-toolkit

# 本体とフックプラグインを導入
codex plugin add ff-dev-toolkit@ff-dev-toolkit
codex plugin add ff-dev-hooks@ff-dev-toolkit
```

導入後、Codex CLI を起動すると `ff-dev-hooks` のフック定義に対する初回承認プロンプトが表示されます。内容を確認したうえで、Codex 標準の承認手順で承認してください。

> **重要**: 承認記録の自動書き換え、信頼チェックの一括無効化（`--dangerously-bypass-hook-trust` の常時利用）、配布元名だけによる自動承認は行わないでください。

## 旧版からの移行

1. マーケットプレイスを更新する: `codex plugin marketplace upgrade ff-dev-toolkit`
2. `ff-dev-toolkit` を分離対応版へ更新し、`ff-dev-hooks` を追加する:
   ```bash
   codex plugin add ff-dev-toolkit@ff-dev-toolkit
   codex plugin add ff-dev-hooks@ff-dev-toolkit
   ```
3. Codex を再起動し、`ff-dev-hooks` の初回承認を完了する。
4. 承認後、状態診断スクリプトで `status=ok`（二重登録・未承認・非互換なし）を確認する:
   ```bash
   bash <ff-dev-toolkit のパス>/scripts/check-codex-hooks-setup.sh
   ```

## 切り戻し手順

`ff-dev-hooks` に問題が見つかり旧版 `ff-dev-toolkit`（分離前・非空 `hooks.codex.json` を持つ版）へ戻す場合:

1. `ff-dev-hooks` を削除または無効化する:
   ```bash
   codex plugin remove ff-dev-hooks@ff-dev-toolkit
   ```
2. 旧版 `ff-dev-toolkit` を導入する。
3. `check-codex-hooks-setup.sh` で `status=legacy-ok`（二重登録なし）を確認し、Codex 標準の承認手順で旧版フックを承認する。

## 診断状態の一覧

`ff-dev-toolkit/scripts/check-codex-hooks-setup.sh` は read-only で Codex 環境を診断し、以下の状態を返します。

| 状態 | 意味 | 復旧手順 |
| --- | --- | --- |
| `ok` | 分離構成・互換版・承認済み | 対応不要 |
| `missing-hooks-plugin` | 新 `ff-dev-toolkit` のみで `ff-dev-hooks` 未導入（ガード欠落） | `codex plugin add ff-dev-hooks@<marketplace>` 後に初回承認 |
| `unapproved` | `ff-dev-hooks` 導入済みだが有効な承認記録なし | Codex 標準のフックレビュー・承認を実施 |
| `double-registered` | 旧 `ff-dev-toolkit` と `ff-dev-hooks` が併用 | `ff-dev-toolkit` を更新、または `ff-dev-hooks` を削除して切り戻し |
| `incompatible` | `compat.json` の互換範囲外、`config.toml` 破損、または `ff-dev-hooks` の `hooks.codex.json` が空・欠落・破損 | 上表の互換版の組み合わせに揃えるか、再インストール |
| `legacy-ok` | 分離前の旧 `ff-dev-toolkit` 単独（切り戻し完了） | 必要時に分離版へ再移行 |
| `not-installed` | `ff-dev-toolkit` / `ff-dev-hooks` のどちらも未導入または無効 | 上記「新規導入と初回承認」の手順で導入 |

> **注記**: `check-codex-hooks-setup.sh` は `config.toml` 上の承認記録（`enabled` / `trusted` / ハッシュ有無）を read-only で検査します。プラグイン内容ハッシュの再計算・照合そのものは Codex CLI 本体が実行時に行います。

## 生成と同期（開発者向け）

`plugins/ff-dev-hooks/` の実行ファイル群は `plugins/ff-dev-toolkit/` を正本とし、`scripts/sync-ff-dev-hooks.sh` で決定論的に生成します。直接編集せず正本を編集して同期してください。
