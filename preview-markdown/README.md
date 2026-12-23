# preview-markdown

Emacs で Markdown を GitHub 風にプレビューするパッケージです。
[go-grip](https://github.com/chrishrb/go-grip) でローカルサーバーを起動し、xwidget-webkit で表示します。

## 必要なもの

- Emacs 27.1 以降（xwidget 付きでビルドされたもの）
- `go-grip`（`go install github.com/chrishrb/go-grip@latest`）
- 任意：`nerd-icons`（モードラインのアイコン表示）

## インストール

```elisp
(add-to-list 'load-path "/path/to/preview-markdown")
(require 'preview-markdown)
```

## 使い方

| コマンド | 動作 |
| --- | --- |
| `M-x preview-markdown` | 現在のファイルをプレビューする（ファイルのディレクトリをルートに起動） |
| `M-x preview-markdown-project-mode` | 現在のプロジェクトで自動プレビューを有効化／無効化する（プロジェクトルートをルートに起動） |
| `M-x preview-markdown-stop-current` | 現在のファイルの手動プレビューのサーバーを停止する |
| `M-x preview-markdown-stop` | すべてのサーバーを停止し、自動プレビューを無効化する |

`project-mode` が有効なプロジェクトでは、Markdown ファイルをウィンドウに表示するたびにプレビューが開きます。
有効／無効はプロジェクト単位で、どのバッファから切り替えてもプロジェクト全体に反映されます。

## 設定

| 変数 | 既定値 | 説明 |
| --- | --- | --- |
| `preview-markdown-command` | `"go-grip"` | go-grip のコマンド名またはパス |
| `preview-markdown-port` | `6419` | 開始ポート（使用中なら +1 ずつ探す） |
| `preview-markdown-port-search-limit` | `100` | 開始ポートから探す範囲 |
| `preview-markdown-startup-delay` | `1.0` | 起動確認の待ち時間（秒） |
| `preview-markdown-log-messages` | `t` | `*Messages*` にログを出力する |
| `preview-markdown-mode-line-text` | `" MdPrev"` | アイコンを使えないときのモードライン表示 |
| `preview-markdown-mode-line-icon` | `"nf-cod-markdown"` | モードラインのアイコン名（`nf-cod-` `nf-md-` `nf-oct-` `nf-fa-` `nf-dev-`） |

詳しい要件と設計は [docs/design.md](docs/design.md) を参照してください。
