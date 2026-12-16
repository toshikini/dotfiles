# スクリプトの書き方

`.claude/scripts/` などのスクリプトを足す・直すときの決まりだけを書く。

- 使い方（引数・例・注意点）は、スクリプト冒頭のコメントに書き、これを正本にする。ほかの場所からは呼び出し例だけを書いてリンクする
- シェルスクリプトは `#!/usr/bin/env bash` と `set -euo pipefail` で始め、`chmod +x` で実行権限を付ける
- Python は uv で動かす。先頭を `#!/usr/bin/env -S uv run --script` にし、依存ライブラリは冒頭の `# /// script` ブロックに書く。`pip install` は使わない。`chmod +x` を付ける（uv は `config/mise/config.toml` で入れる）
- 実行は `.claude/scripts/<名前>` と直接パスで呼ぶ（`python3 ...` だと uv の環境を使わない）
- シェル変数のすぐ後ろに日本語（全角の括弧・記号を含む）を続けるときは `${var}` と書く。macOS の bash 3.2 は、日本語の文字の一部を変数名として読んでしまう
