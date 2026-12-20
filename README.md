# bookshelf

[prover-driven-toolkit](https://github.com/White-Green/prover-driven-toolkit) は [lakefile.lean](lakefile.lean) で指定したコミットを Lake が GitHub から取得します。`main` の仕様は `lake run pdd.check --no-llm` で検査します。

toolkit を更新する場合は `lakefile.lean` のコミットを変更し、`lake update pdd_toolkit` を実行します。`lake-manifest.json` と、検査用に別途取得する [.github/workflows/pdd-spec.yml](.github/workflows/pdd-spec.yml) と [pdd-release.yml](.github/workflows/pdd-release.yml) の toolkit の `ref` も同じコミットに揃えます。

## Book の仕様

[OpenAPI](api/openapi.yaml) に認証なしの CRUD を定義しています。Book の実装と証明は `release` 向けの作業です。現行の `lake test` は HTTP サーバーを起動して `GET /health` の 204 応答を確認します。

| 操作 | 成功時の応答 |
| --- | --- |
| `POST /books` | 201 と採番済みの本 |
| `GET /books` | 200 と登録順の本の配列 |
| `GET /books/{bookId}` | 200 と指定した本 |
| `PUT /books/{bookId}` | 200 とタイトルを更新した本 |
| `DELETE /books/{bookId}` | 204、本体なし |

作成と更新では `{"title":"Lean"}` のようにタイトルだけを送ります。ID は 1 から順に割り当て、削除後も再利用しません。指定した ID の本がない場合、取得・更新・削除は状態を変えずに 404 を返します。

[表層状態](State/State.lean) には本の一覧と次の ID を保存します。同じファイルの `invariant` で、ID が正かつ重複せず、次の ID が正で既存のすべての ID より大きいことを要求しています。HTTP と永続化は [同じ不変条件を参照します](Config/PddConfig.lean)。

[初版からの移行](State/FromParent.lean) では元の並び順に ID を付け、同名の本も別々に残します。ID の再利用は [各操作の状態遷移](api/openapi.yaml) で防ぎます。作成時にのみ次の ID を 1 増やし、削除しても戻しません。

[Entrypoint/Migrate.lean](Entrypoint/Migrate.lean) には証明済みの更新を受け取る関数だけを置いています。移行用の実行ファイルとデプロイ処理は未登録です。

## 変更手順

1. 仕様を変えるときは `main` から分岐し、`api/`、`Spec/` などを編集して `main` に PR を作ります。状態を変える場合は編集前に `lake run pdd.spec next` を実行し、`State/FromParent.lean` と合わせて `lake run pdd.spec seal` で確定します。仕様 PR では `LLMGenerated/` を変更できません。
2. 実装を更新するときは最新の `release` から分岐し、承認済みの `main` を取り込みます。`main` との差分は `LLMGenerated/` 配下の Lean ファイルに限ります。`lake run pdd.check`、`lake build`、`lake test` を通して `release` に PR を作ります。
3. CI は検査開始時に取得した `main` の先端と比較します。同じリポジトリからのドラフトでない PR は、検査成功後に対象のコミットを指定して自動マージを要求します。

GitHub の設定でマージコミットと Allow auto-merge を有効にします。`main` では `PDD verification for spec`、`release` では `PDD verification for release` を必須チェックにし、マージ前にブランチを最新に保つ設定を有効にします。自動マージのジョブ自体は必須チェックに含めません。
