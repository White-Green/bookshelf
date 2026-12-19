# bookshelf

[prover-driven-toolkit](https://github.com/White-Green/prover-driven-toolkit) は [lakefile.lean](lakefile.lean) で指定したコミットを Lake が GitHub から取得します。`lake run pdd.check` で検査します。`lake test` は HTTP サーバーを起動し、`GET /health` の 204 応答を確認します。

toolkit を更新する場合は `lakefile.lean` のコミットを変更し、`lake update pdd_toolkit` を実行します。`lake-manifest.json` と、検査用に別途取得する [.github/workflows/pdd-spec.yml](.github/workflows/pdd-spec.yml) と [pdd-release.yml](.github/workflows/pdd-release.yml) の toolkit の `ref` も同じコミットに揃えます。

現時点の API は `/health` だけです。表層状態の初版は [State/State.lean](State/State.lean) にあります。[Config/PddConfig.lean](Config/PddConfig.lean) にあるストアは使用を許可した候補で、ヘルスチェックでは開きません。

[Entrypoint/Migrate.lean](Entrypoint/Migrate.lean) には証明済みの更新を受け取る関数だけを置いています。移行用の実行ファイルとデプロイ処理は未登録です。

## 変更手順

[エージェントに実装と証明を依頼する手順](docs/implementation-pr.md) に、依頼文の例と `release` 向け PR の作成・検査方法をまとめています。

1. 仕様を変えるときは `main` から分岐し、`api/`、`Spec/` などを編集して `main` に PR を作ります。状態を変える場合は編集前に `lake run pdd.spec next` を実行し、`State/FromParent.lean` と合わせて `lake run pdd.spec seal` で確定します。仕様 PR では `LLMGenerated/` を変更できません。
2. 実装を更新するときは最新の `release` から分岐し、承認済みの `main` を取り込みます。`main` との差分は `LLMGenerated/` 配下の Lean ファイルに限ります。`lake run pdd.check`、`lake build`、`lake test` を通して `release` に PR を作ります。
3. CI は検査開始時に取得した `main` の先端と比較します。同じリポジトリからのドラフトでない PR は、検査成功後に対象のコミットを指定して自動マージを要求します。

GitHub の設定でマージコミットと Allow auto-merge を有効にします。`main` では `PDD verification for spec`、`release` では `PDD verification for release` を必須チェックにし、マージ前にブランチを最新に保つ設定を有効にします。自動マージのジョブ自体は必須チェックに含めません。
