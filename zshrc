#################################
# 環境変数
#################################

export HOMEBREW_BREWFILE=~/dotfiles/Brewfile
export EDITOR='nvim'
alias vi="nvim"
alias vim="nvim"

# terraform のプロバイダをプロジェクト間で使い回す（フォルダがないとキャッシュされない）
export TF_PLUGIN_CACHE_DIR="$HOME/.cache/terraform/plugin-cache"
[[ -d "$TF_PLUGIN_CACHE_DIR" ]] || mkdir -p "$TF_PLUGIN_CACHE_DIR"

# gitにpushしたくない環境変数は別ファイルに書いて.zshrcからインポート
[[ -f ~/.env ]] && source ~/.env

#################################
# PATH
#################################

export PATH="/usr/local/bin:$PATH"
export PATH="$HOME/bin:$PATH"

# rustup-initでインストールしたRustを有効にする（~/.cargo/bin をPATHに足す）
[[ -f ~/.cargo/env ]] && source ~/.cargo/env

export PATH="/opt/homebrew/share/google-cloud-sdk/bin:$PATH"

# brewで入れたコマンドのパスを通す（brewのコマンドを上のものより優先する）
eval "$(/opt/homebrew/bin/brew shellenv)"

# 言語とツールはmiseで入れる（asdf・pyenv・voltaから移行済み）
eval "$(mise activate zsh)"

#################################
# 設定読み込み
#################################

# zshプラグインマネージャーのsheldonを有効にする
eval "$(sheldon source)"

# zshのプロンプトをかっこよくする
eval "$(starship init zsh)"


#################################
# cd
#################################
cdpath=(~)

# ディレクトリ名だけを入力した場合に、そこにcdする
# .. で親ディレクトリに移動する
setopt auto_cd

# ディレクトリ移動時に、移動元をディレクトリスタックにpushする
setopt auto_pushd

# ディレクトリスタックに同じディレクトリがあった場合に追加しない
setopt pushd_ignore_dups


#################################
# history
#################################

# ヒストリを保存するファイル
HISTFILE=~/.zsh_history

# ヒストリの保存件数
HISTSIZE=20000

# メモリ上に置いておくヒストリ検索対象の件数
SAVEHIST=20000

# すでに存在するヒストリファイルにヒストリを追記
setopt append_history

# ヒストリファイルに保存するときに、余分なスペースを削除
setopt hist_reduce_blanks

# ヒストリファイルを複数のzshで共有
setopt share_history

# history検索のキーバインド
bindkey -e  # ^P, ^N のキーをそれぞれのヒストリ検索に割り当て
bindkey '^P' history-beginning-search-backward
bindkey '^N' history-beginning-search-forward

# 検索後のカーソルの単語単位での移動のキーバインド
bindkey '^B' backward-word
bindkey '^F' forward-word

#################################
# 入力補完
#################################

# brewの補完パスをfpathに追加
fpath+=("$HOMEBREW_PREFIX/share/zsh/site-functions")

# completion
autoload -Uz compinit
compinit

# 大文字・小文字の補完
# 1. そのまま探す
# 2. 見つからなければ、小文字を大文字にも当てる
# 3. それでも見つからなければ、大文字も小文字に当てる（大文字小文字を無視）
zstyle ':completion:*' matcher-list '' 'm:{[:lower:]}={[:upper:]}' '+m:{[:upper:]}={[:lower:]}'

# terraform の補完（terraform 自身が bash 形式の補完を持っている）
autoload -U +X bashcompinit && bashcompinit
complete -o nospace -C terraform terraform


#################################
# alias
#################################

# brew install trashを入れてターミナルからrmをしたら
# macOSのゴミ箱に入るようにする
# 下記を参考にした
# https://qiita.com/TomokiYamashit3/items/d0e0fbbc736400e0aa39
if type trash > /dev/null 2>&1; then
    alias rm='trash'
fi

# lsコマンドのエイリアス
case "${OSTYPE}" in
darwin*)
  alias ls="ls -G"
  alias ll="ls -lG"
  alias la="ls -laG"
  ;;
linux*)
  alias l='ls -CF'
  alias la='ls -A'
  alias ll='ls -l'
  alias ls='ls -h --color=always'
  ;;
esac

# cdと同時にpwdとls
function cdpwdls() {
  builtin cd "$@" && pwd && ls
}
alias cd=cdpwdls

# 過去のcdしたディレクトリをskで選んで移動する。skで何も選択しない時は何もしない
alias cdh='dir=$(dirs -lv | sk --no-sort --prompt="Cd History > " | awk "{print \$2}") && [ -n "$dir" ] && cd "$dir"'

# gitのルートディレクトリに移動する
alias cdr='cd $(git rev-parse --show-toplevel)'


#################################
# コマンド定義
#################################

# projectコマンド
# ローカルリポジトリの一覧を表示して選択をしたリポジトリパスに移動をする
# 下記の記事を参考に
# https://blog.abekoh.dev/posts/shell-2023
prj () {
  local project_path=$(ghq list -p | sk --layout reverse --query "$LBUFFER")
  if [ -z "$project_path" ]; then
    return
  fi
  local project_name=$(echo "$(basename $(dirname $project_path))/$(basename $project_path)" | sed -e 's/\./_/g')
  if zellij action query-tab-names | grep -Fxq $project_name; then
    zellij action go-to-tab-name $project_name
  else
    zellij action new-tab --layout project --name $project_name --cwd $project_path
  fi
}


# コマンド履歴をskで選んで実行する
function select-history() {
  BUFFER=$(history -n -r 1 | sk --no-sort --query "^$LBUFFER" --prompt="Command History > ")
  CURSOR=$#BUFFER
}
zle -N select-history
bindkey '^r' select-history


# git addをskで選んで実行する
function gita() {
    local selected
    selected=$(git status -s | sk -m --ansi --preview="echo {} | awk '{print \$2}' | xargs git diff --color" | awk '{print $2}')
    if [[ -n "$selected" ]]; then
        selected=$(tr '\n' ' ' <<< "$selected")
        git add $(echo $selected)
        echo "Completed: git add $selected"
    fi
}


# 複数ファイルを圧縮する
mozjpeg_batch() {
  # 引数が渡されていない場合の処理
  if [ $# -eq 0 ]; then
    echo "使い方: mozjpeg_batch <ファイル1> <ファイル2> ..."
    return 1
  fi

  for file in "$@"; do
    if [[ -f "$file" ]]; then
      local base="${file%.*}"
      local ext="${file##*.}"
      local output="${base}_min.${ext}"
      
      echo "圧縮中: $file -> $output"
      
      # djpegで一度展開し、パイプ(|)でcjpegに渡して圧縮する
      djpeg "$file" | cjpeg -quality 85 > "$output"     

      if [ $? -eq 0 ]; then
        echo "完了: $output"
      else
        echo "エラー: '$file' の圧縮に失敗しました。"
        # エラー時に生成されてしまった空のファイルを削除
        rm "$output"
      fi
    else
      echo "エラー: '$file' は見つかりません。"
    fi
  done
  echo "すべての圧縮が完了しました。"
}



#################################
# zellijの起動
#################################
# if [[ -z "$ZELLIJ" ]]; then
#     eval "$(direnv hook zsh)"
#     zellij attach --create main
# fi



#################################
# herdr の起動
#################################
# インタラクティブシェルで、かつまだHerdr内にいない場合だけ自動起動
if [[ $- == *i* ]] && [[ -z "$HERDR_ENV" ]] && command -v herdr >/dev/null 2>&1; then
  exec herdr
fi
