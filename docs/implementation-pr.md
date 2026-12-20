# 承認済みの仕様から実装と証明を作り、release に PR を出す

エージェントに依頼するときは、対象の仕様 PR を `main` にマージしてから、次のように伝えます。

> docs/implementation-pr.md に従い、最新の main の仕様を満たすように release の実装と証明を更新してください。検査に通ったら release 向けに PR を作り、CI の結果を報告してください。仕様や起動設定の変更が必要なら、該当ファイルと理由を報告してください。

**同じリポジトリから `release` に出す通常の PR は自動マージの対象です。** 人のレビューを待つ場合は、依頼に「ドラフトで作成する」と加えます。

## 1. 実装の出発点と採用する仕様を固定する

以下はリポジトリのルートで、同じ Bash セッションで実行する例です。履歴を省略していない clone、`lean-toolchain` に対応する Lake、PR 操作用の認証済み GitHub CLI を使います。各段階でエラーがあれば、原因を解消してから進みます。

```bash
git status --short
git fetch origin main release
base=$(git rev-parse origin/release)
spec=$(git rev-parse origin/main)
printf 'release=%s\nmain=%s\n' "$base" "$spec"
git diff --stat "$base" "$spec" -- . ':(exclude)LLMGenerated'
```

`git status --short` の出力が空で、対象の仕様が `$spec` に含まれていることを確認します。未マージの仕様ブランチは取り込みません。以下のブランチ名は作業ごとに変えます。

```bash
branch=impl/book-crud
git switch -c "$branch" "$base"
git merge --no-edit "$spec"
lake run pdd.check --no-llm
```

`release` から分岐すると前回の実装と証明を引き継げます。衝突が起きたら、人が管理するファイルは採用した仕様と一致させ、実装は前回の成果を確認して統合します。

## 2. 何を実装し、何を証明するか確認する

| 読む場所 | 確認すること |
| --- | --- |
| [api/openapi.yaml](../api/openapi.yaml) | 各操作の入力、応答、`x-pdd.leanStatement`、エラー応答の条件 |
| [Spec/Spec.lean](../Spec/Spec.lean) | 共通の述語、選択した推奨定理、追加で証明する定理 |
| [Config/PddConfig.lean](../Config/PddConfig.lean) | HTTP が参照する状態型、利用を許可されたストア |
| [State/](../State/) | 現在の表層状態、`head.json` と履歴、変更時は各版の `FromParent.lean` の移行関係 |
| [Entrypoint/](../Entrypoint/) | 起動処理が要求するアプリの名前と型、移行処理の呼び出し方 |

[Spec/Spec.lean](../Spec/Spec.lean) の `PddHttp.include_openapi_spec` は `Spec.Spec` のビルド時に YAML から型と証明すべき命題を生成します。生成結果は次のように確認できます。実装と証明の中身はエージェントが書きます。

```bash
lake build Spec.Spec
lake env lean --trust=0 --stdin <<'LEAN'
import Spec.Spec
open PddHttp.Generated
#print Input
#print HttpServer.RuntimeProgram
#print EndpointSpec
#print SharedContract
LEAN
```

- 状態を使わない初版では `#print Contract` と `#print Application` も確認します。JSON 応答がある場合は `#print Properties.Reply` で操作・ステータスごとのコンストラクタを確認できます。
- 状態付きの仕様では `SharedApplication model` に必要な操作と証明を確認します。固定版の例は `.lake/packages/pdd_toolkit/pdd-http/tests/Stateful.lean` にあります。例の抽象的なストアをそのまま実ストアの代用にはできません。

**実装だけで接続できるか、ここで判断します。** たとえば `http_config` に `state := some …` を指定すると、初版の `PddHttp.EntryPoint.run` は生成されません。[Entrypoint/Http.lean](../Entrypoint/Http.lean) がまだこの関数を呼ぶ場合、永続化のセットアップと `runShared` などを接続する変更が `main` 側に必要です。足りない型・設定と確認したエラーを報告し、先に仕様側で解決します。

## 3. LLMGenerated に実装と証明を書く

| 編集先 | 内容 |
| --- | --- |
| [Impl.lean](../LLMGenerated/Impl.lean) と `Impl/` | `Spec.Spec` を import し、生成された入力の全ケースを処理するハンドラーと補助関数を書く |
| `Migration.lean` と `Migration/` | 保存形式に変更があれば、旧状態を読み、新状態に移す処理を書く |
| [Proof.lean](../LLMGenerated/Proof.lean) と `Proof/` | 実装を import し、操作ごとの証明、移行の証明、失敗時の応答方針をまとめ、起動側が要求する `Bookshelf.app` を構成する |

1. `Input` の各ケースで、成功とエラーの分岐を実装します。たとえば ID を指定する更新では、対象がある場合の応答と更新内容に加え、ない場合の 404 と状態の不変性も仕様に従って扱います。
2. 各分岐について、実際に返す値、エンコードした応答、操作の命題を結びつけます。`Spec.Spec` の追加定理も証明し、証明済みのハンドラーを `Bookshelf.app` に渡します。実装から証明モジュールへの逆向きの import はできません。
3. 状態付きの場合は、許可されたストアの操作でハンドラーを構成します。`SharedContract.serial` で並行実行を直列実行で説明し、`transitions` で同じ実行の入出力・前後状態・イベントが `EndpointSpec` を満たすことを証明します。サーバーが複数あるため、プロセス内のロックだけに依存できません。
4. 移行が必要なら `release` から今回の仕様までの状態履歴を順に確認します。各版の移行関係を満たし、保存形式だけを変える場合は表層状態を保つことを示します。必要な移行を起動側から実行できない場合も、先に `main` 側で接続を整えます。

`sorry`、`admit`、新しい `axiom`、`unsafe`、直接の `IO` は使いません。証明が通らない場合は反例と失敗箇所を調べます。仕様・信頼するライブラリ・検査設定の変更が必要なら、実装 PR に含めずに報告します。

現在の `bookshelf` では表層状態の履歴を管理しています。`State/` の版の作成・確定は仕様 PR で済んでいます。実装 PR で `pdd.spec next` や `pdd.release prepare` を実行したり、`archive/` を編集したりする必要はありません。

## 4. 変更した操作を確認し、候補コミットを検査する

```bash
lake build LLMGenerated.Impl LLMGenerated.Proof
lake build
lake test
```

現行の [lake test](../lakefile.lean) が確認するのは、起動したサーバーの `GET /health` が 204 を返すことです。変更した操作は個別に確認します。たとえば CRUD を実装したら、テスト専用の保存先を使って `lake exe HttpApp 8080` で起動し、別の端末から作成・読取・更新・削除を順に行い、再起動後の読取や存在しない ID の応答も確認します。終わったらサーバーを停止します。

```bash
git add -A -- ':(glob)LLMGenerated/**/*.lean'
git diff --cached --check
git diff --cached
git commit -m 'Book の CRUD を実装し、状態遷移を証明'
candidate=$(git rev-parse HEAD)
git status --short
git merge-base --is-ancestor "$base" "$candidate"
git diff --no-renames --name-status "$spec" "$candidate"
```

コミット文は実際の変更に合わせます。検査の前後で、未追跡ファイルを含め `git status --short` の出力が空であることを確認します。CI は次の 2 点も検査します。

- 候補の履歴に `$base` が含まれる。上の `merge-base` は成功時に終了コード 0 を返します。
- `$spec` と候補の差分が `LLMGenerated/` 内の実行権限のない通常の `.lean` ファイルだけである。2 つのコミットの内容を直接比較します。`release` から見た PR の差分には取り込んだ仕様も含まれます。

次のコマンドで Git の履歴と差分、状態履歴、`lake run pdd.check`、ビルド、テストをまとめて検査します。CI では [ワークフロー](../.github/workflows/pdd-release.yml) が固定した toolkit を別途取得して検査します。

```bash
lake exe pdd.ci release --git --base "$base" --spec "$spec" --candidate "$candidate"
git fetch origin main release
git rev-parse origin/release origin/main HEAD
```

最後の `git rev-parse` の出力が順に `$base`、`$spec`、`$candidate` と一致することを確認します。`main` や `release` が進んだ場合は最新のコミットを作業ブランチに取り込み、変更点を確認して、各 SHA の取得と検査をやり直します。PR 作成後の更新にも同じ手順を使います。

## 5. release に PR を作る

変更した操作、移行の有無、確認結果と未確認の範囲を Bash 変数 `summary` に設定します。以下は同じリポジトリに通常の PR を作る例です。レビュー待ちにする場合は `gh pr create` に `--draft` を付けます。

```bash
git push -u origin "$branch"
gh pr create --base release --head "$branch" --title "$(git log -1 --format=%s)" \
  --body "採用した main は $spec、変更前の release は $base です。
候補 $candidate で pdd.ci release を実行しました。
${summary:?PR の説明を設定してください}"
gh pr checks "$branch" --watch
gh pr view "$branch" --json url,state,isDraft,headRefOid,autoMergeRequest
```

同じリポジトリからの通常の PR は `PDD verification for release` の成功後、リポジトリ設定が有効なら CI が自動マージを要求します。PR の URL、検査対象の SHA、検査結果、実際のマージ状況を報告します。
