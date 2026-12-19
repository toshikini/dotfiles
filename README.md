# dotfiles

Mac の設定ファイル。`~/dotfiles` に clone し、`make link` で各設定の場所からリンクを張って使う。

## 構成

| 場所 | 中身 |
|---|---|
| `Brewfile` | Homebrew で入れるコマンドとアプリ（`make brew`） |
| `Makefile` | `brew`（Brewfile で入れる・Brewfile にないものを消す）と `link`（設定へのリンクを張る） |
| `zshrc`・`vimrc`・`gitconfig` | zsh・Vim・git の設定（`~/.zshrc` などにリンク） |
| `config/` | `~/.config` にリンクする設定（alacritty・bat・gh・git・herdr・htop・lf・linearmouse・mise・nvim・sheldon・sk・skhd・yabai・zellij） |
| `hammerspoon/` | Hammerspoon の設定（`~/.hammerspoon` にリンク） |
| `lima/` | Lima の仮想マシンの設定 |
| `bin/` | ふだん使う小さなコマンド（Python のものは uv で動く） |
| `scripts/` | macOS の初期設定のスクリプト（`scripts/setup_macOS.sh`） |
| `CLAUDE.md`・`.claude/` | AI エージェント（Claude Code）がこのリポジトリを直すときの決まりとスクリプト |
| `.github/workflows/` | push と PR のたびに秘密が入っていないかを検査する（gitleaks） |

どこにリンクを張るかは `Makefile` の `link` が正本。

## Setup macOS

**Install Homebrew**
```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

**Git Clone to ~/dotfiles**
```
cd ~
git clone https://github.com/toshikini/dotfiles.git
```

**Link config file**
```
make link
source ~/.zshrc
```

**brew**（Brewfile にないアプリは消える）
```
make brew
```

**mise**（uv・node・python などの言語とツールと、lf のプレビューで使う xlsx2csv を入れる。uv は Homebrew ではなく mise で入れる）
```
mise install
```
