# preview-markdown 要件・設計

## 1. 目的

Emacs で編集中の Markdown を、GitHub に近い見た目で Emacs 内に表示する。
レンダリングは go-grip に任せ、Emacs 側はサーバーの起動・停止と表示 URL の管理を担う。

## 2. 要件

### 2.1 機能要件

| ID | 要件 |
| --- | --- |
| F1 | `preview-markdown` で、カレントバッファの Markdown ファイルをプレビューできる |
| F2 | `preview-markdown-project-mode` で、プロジェクト単位の自動プレビューを有効／無効にできる |
| F3 | 自動プレビューが有効なプロジェクトでは、Markdown ファイルを選択中のウィンドウに表示したときにプレビューを開く |
| F4 | プロジェクトモードでは、プロジェクト内の相対パス（例：`/docs/sample.md`）で各ファイルを表示する |
| F5 | プレビュー前に、対象バッファが未保存なら保存する |
| F6 | 複数のルートを同時にプレビューでき、それぞれ別ポートを使う |
| F7 | 同じ種類・同じルートのサーバーが動いていれば再利用し、新たに起動しない |
| F8 | 手動プレビューのサーバーを、ファイルごとに `preview-markdown-stop-current` で停止できる |
| F9 | `preview-markdown-stop` で全サーバーを停止し、全プロジェクトの自動プレビューを解除する |
| F10 | プロジェクトモードを無効化すると、そのプロジェクトのサーバーを停止し、同じプロジェクトの全バッファでモードを解除する |
| F11 | プロジェクトモードの状態をモードラインに表示する（nerd-icons があればアイコン） |

### 2.2 非機能要件

- go-grip が見つからない、または起動直後に終了した場合は `user-error` で原因（出力の末尾）を示す。
- 他のプロセスが使っているポートを避けて起動する。
- 自動プレビューが有効なプロジェクトがないときは、グローバルなフックを登録しない。
- `unload-feature` でサーバーとフックを片付ける。
- Emacs 終了時にサーバープロセスの確認を求めない（`:noquery t`）。
- 動作状況を `*Messages*` に記録できる（無効化も可能）。

### 2.3 対象外

- Markdown のレンダリング自体（go-grip に委譲）
- xwidget を持たない Emacs での表示
- リモートファイル（TRAMP）への対応

## 3. 設計

### 3.1 構成

```
Emacs ──(make-process)──> go-grip -b=false -p PORT .   (cwd = ROOT)
  │                              │
  └─(xwidget-webkit-browse-url)──┴─> http://localhost:PORT/<ROOT からの相対パス>
```

### 3.2 ルートと URL の決め方

go-grip はファイルを引数に渡すと、**そのファイルの親ディレクトリ**をドキュメントルートにする（go-grip `internal/files.go` の `ResolveTarget`）。
このずれを避けるため、本パッケージはファイルを渡さず、`default-directory` をルートにして `.` を渡す。
ルートは Elisp 側で決め、URL はルートからの相対パスを要素ごとに `url-hexify-string` で組み立てる。

| 入口 | 種類 | ルート | `ROOT/docs/sample.md` の URL |
| --- | --- | --- | --- |
| `preview-markdown` | `manual` | ファイルのディレクトリ | `/sample.md` |
| プロジェクトモード | `project` | `project-root` | `/docs/sample.md` |

ルートは `file-truename` と `file-name-as-directory` で正規化する。

### 3.3 状態

| 変数 | 内容 |
| --- | --- |
| `preview-markdown--servers` | ハッシュ表。キーは `(KIND . ROOT)`（KIND は `manual` か `project`）、値は plist `(:process P :port N :file F)` |
| `preview-markdown--enabled-projects` | 自動プレビューが有効なプロジェクトルートのリスト |

キーに種類を含めるので、同じディレクトリでも手動とプロジェクトのサーバーは別になる。
プロジェクトモードを無効化しても、手動プレビューのサーバーは止まらない。

ポートは `preview-markdown-port` から +1 ずつ探す。次の両方を満たす最初のポートを使う。

1. 上の表のサーバーが使っていない
2. `localhost` に一時的にバインドできる（他のプロセスが使っていない）

`preview-markdown-port-search-limit` の範囲で見つからなければエラーにする。

### 3.4 処理の流れ

**プレビュー（`--preview-file FILE KIND ROOT SOURCE`）**

1. バッファが未保存なら保存する。
2. `--ensure-server`：`(KIND . ROOT)` のプロセスが生きていれば `:file` を更新して再利用する。なければポートを割り当てて go-grip を起動し、`startup-delay` 秒待って生存を確認する。失敗したら状態を消して `user-error` にする。
3. `--browse`：URL を組み立てて `xwidget-webkit-browse-url` で開く（新しいセッション）。

**自動プレビュー**

- 有効なプロジェクトが 1 つ以上あるときだけ、`window-buffer-change-functions` に `--maybe-preview-window` を登録する（`--update-hook`）。
- 選択中のウィンドウのバッファが Markdown で、かつそのプロジェクトが有効なら、そのバッファでモードを有効にしてプレビューする。

**プロジェクトモードの無効化**

`enabled-projects` からルートを外し、`(project . ROOT)` のサーバーを止める。
同じプロジェクトの全バッファでモード変数を `nil` にし、必要ならフックを外す。

**終了処理**

- プロセスのセンチネルが終了（exit / signal / failed）を検知したら、そのキーの状態を消す。
- `preview-markdown-stop` は全サーバーを止め、全バッファのモード表示を解除し、フックを外す。
- `preview-markdown-unload-function` は `preview-markdown-stop` を呼ぶ。

### 3.5 モードライン

`display-graphic-p` が真で、nerd-icons がロード済みのときは、`preview-markdown-mode-line-icon` のアイコンを表示する。
それ以外は `preview-markdown-mode-line-text` を表示する。
アイコン名の接頭辞（`nf-cod-` など）から、呼び出す nerd-icons の関数を選ぶ。
再描画のたびにファイル検索が走らないよう、`require` ではなく `featurep` で判定する。

### 3.6 公開インターフェース

- feature：`preview-markdown`
- コマンド：`preview-markdown`、`preview-markdown-project-mode`、`preview-markdown-stop-current`、`preview-markdown-stop`
- カスタム変数：README の「設定」を参照（グループ `preview-markdown`）
- 内部関数・変数は `preview-markdown--` 接頭辞

## 4. 既知の制約

- ポートの空き確認からバインドまでの間に、他のプロセスにポートを取られる可能性がある。その場合は go-grip の起動失敗として検出する。
- プレビューのたびに新しい xwidget セッションを開く。
