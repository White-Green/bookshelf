# bookshelf

[Svelte SPA](frontend/) で本の登録、編集、削除、タイトル検索、並べ替えができます。本棚とリストのどちらでも、本を選ぶと編集画面が開きます。

## ローカル起動

Node.js 24 と npm を用意し、このディレクトリで `npm --prefix frontend ci` を実行します。mise が設定ファイルの信頼を求めた場合は [mise.toml](mise.toml) を確認し、`mise trust` を実行します。

| コマンド | 用途 |
| --- | --- |
| `mise run demo` | **この仕様ブランチで画面を試す**。12 冊のサンプルを使い、変更は Vite の再起動でリセットされます。Lean と SQLite は使いません。 |
| `mise run dev` | CRUD の実装と証明が揃った環境で、Vite と `lake exe HttpApp 8080` を同時に起動します。 |
| `mise run web` | すでに API が起動している場合に Vite だけを起動します。 |

いずれもブラウザーで [http://127.0.0.1:5173/](http://127.0.0.1:5173/) を開きます。[Vite](frontend/vite.config.ts) がルートで SPA を配信し、通常起動時は `/api/` 以下を同じパスで `http://127.0.0.1:8080` に転送します。デモ時だけ [メモリ上の API](frontend/demo/api.ts) に切り替わります。

mise なしでデモを試す場合は `npm --prefix frontend run demo` を使えます。型検査は `npm --prefix frontend run check`、ビルドは `npm --prefix frontend run build` です。

## 仕様の検査

[prover-driven-toolkit](https://github.com/White-Green/prover-driven-toolkit) は [lakefile.lean](lakefile.lean) で指定したコミットを Lake が GitHub から取得します。`main` の仕様は `lake run pdd.check --no-llm` で検査します。

toolkit を更新する場合は `lakefile.lean` のコミットを変更し、`lake update pdd_toolkit` を実行します。`lake-manifest.json` と、検査用に別途取得する [.github/workflows/pdd-spec.yml](.github/workflows/pdd-spec.yml) と [pdd-release.yml](.github/workflows/pdd-release.yml) の toolkit の `ref` も同じコミットに揃えます。

## Book の仕様

[OpenAPI](api/openapi.yaml) に認証なしの CRUD を定義しています。Book の実装と証明は `release` 向けの作業です。`lake test` は HTTP サーバーを起動して `GET /api/health` の 204 応答を確認します。

| 操作 | 成功時の応答 |
| --- | --- |
| `POST /api/books` | 201 と採番済みの本 |
| `GET /api/books` | 200 と登録順の本の配列 |
| `GET /api/books/{bookId}` | 200 と指定した本 |
| `PUT /api/books/{bookId}` | 200 とタイトル・表紙を更新した本 |
| `DELETE /api/books/{bookId}` | 204、本体なし |

作成と更新では `{"title":"Lean","coverUrl":"https://example.org/lean.jpg"}` のように、必須のタイトルと任意の表紙を JSON で送ります。`PUT` で `coverUrl` を省略すると表紙を外します。表紙のない本は応答でも `coverUrl` を省略します。

本の追加・編集画面では次のどちらかで表紙を指定できます。

- **画像を選択** で JPEG・PNG・WebP（10 MiB 以下）を選ぶと、ブラウザーが縦横比を保って幅 480 px、高さ 720 px 以内の JPEG に変換します。保存時に `data:image/jpeg;base64,...` 形式で `coverUrl` に含めます。元のファイルは送信しません。
- **画像の URL** を入力すると、ブラウザーが指定先から HTTP または HTTPS で直接読み込みます。表紙が未設定の場合や読み込みに失敗した場合はタイトル入りの表紙を表示します。

現在の PDD HTTP 生成ツールは `multipart/form-data` を受け付けず、リクエスト本文の上限は 1 MiB です。`coverUrl` は接頭辞を含めて 524,288 文字までとしています。一覧取得時にもアップロードした表紙のデータを返すため、冊数に応じて応答が大きくなります。

ID は 1 から順に割り当て、削除後も再利用しません。指定した ID の本がない場合、取得・更新・削除は状態を変えずに 404 を返します。

[表層状態](State/State.lean) には本の一覧と次の ID を保存します。同じファイルの `invariant` で、ID が正かつ重複せず、次の ID が正で既存のすべての ID より大きいことを要求しています。HTTP と永続化は [同じ不変条件を参照します](Config/PddConfig.lean)。

[初版からの移行](State/archive/S_BookId/FromParent.lean) では元の並び順に ID を付け、同名の本も別々に残します。[表紙追加時の移行](State/FromParent.lean) では各本の ID、タイトル、並び順と次の ID を保ち、既存の本をすべて表紙なしにします。ID の再利用は [各操作の状態遷移](api/openapi.yaml) で防ぎます。作成時にのみ次の ID を 1 増やし、削除しても戻しません。

[Entrypoint/Migrate.lean](Entrypoint/Migrate.lean) には証明済みの更新を受け取る関数だけを置いています。移行用の実行ファイルとデプロイ処理は未登録です。

## HTTP サーバーの起動条件

[起動処理](Entrypoint/Serve.lean) は SQLite を開いてから HTTP の待ち受けを開始します。DB ファイルは環境変数 `PDD_BOOKSHELF_DB` で指定でき、省略時は作業ディレクトリの `bookshelf.sqlite3` を使います。接続に失敗した場合は終了コード 1 で停止します。スキーマの移行は実行しません。`lake test` は一時ディレクトリに専用の DB を作ります。

`release` 向けの実装では、[Entrypoint/Http.lean](Entrypoint/Http.lean) から次の 2 つを参照できるようにします。

- `Bookshelf.app : PddHttp.Generated.SharedApplication model` に、ハンドラーと CRUD の遷移や並行実行についての証明をまとめます。
- `Bookshelf.startup : Bookshelf.Spec.Startup model` で、[SQLite の実行規則と初期状態](Spec/Spec.lean) を満たすことを証明します。新規 DB は本が 0 冊、次の ID が 1 の状態を表します。既存 DB の移行は別途証明が必要です。

モデルには `PddPersistSQLite.Service.storeProtocol` の `ops`、`failed`、`recover` を使います。失敗時にもコミット済みの可能性を扱います。テーブル構成や表層状態との対応は実装側で決めます。ファイルシステムは設定上許可されていますが、現時点で起動できるドライバーは SQLite のみです。

仕様 PR では `lake build Entrypoint.Serve` で起動処理を単独で型検査できます。CRUD の実装と証明が揃うまでは `HttpApp` のビルドと `lake test` は通りません。

## 変更手順

[エージェントに実装と証明を依頼する手順](docs/implementation-pr.md) に、依頼文の例と `release` 向け PR の作成・検査方法をまとめています。

1. 仕様を変えるときは `main` から分岐し、`api/`、`Spec/` などを編集して `main` に PR を作ります。状態を変える場合は編集前に `lake run pdd.spec next` を実行し、`State/FromParent.lean` と合わせて `lake run pdd.spec seal` で確定します。仕様 PR では `LLMGenerated/` を変更できません。
2. 実装を更新するときは最新の `release` から分岐し、承認済みの `main` を取り込みます。`main` との差分は `LLMGenerated/` 配下の Lean ファイルに限ります。`lake run pdd.check`、`lake build`、`lake test` を通して `release` に PR を作ります。
3. CI は検査開始時に取得した `main` の先端と比較します。同じリポジトリからのドラフトでない PR は、検査成功後に対象のコミットを指定して自動マージを要求します。

GitHub の設定でマージコミットと Allow auto-merge を有効にします。`main` では `PDD verification for spec`、`release` では `PDD verification for release` を必須チェックにし、マージ前にブランチを最新に保つ設定を有効にします。自動マージのジョブ自体は必須チェックに含めません。
