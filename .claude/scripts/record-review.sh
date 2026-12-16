#!/usr/bin/env bash
# record-review.sh — 見直し（.claude/rules/git.md の「見直し」）を終えたコミット（HEAD）を、見直し済みとして記録する
#
# 何をするか:
#   いまのコミットの ID を名前にしたファイルを .git の中（claude-review/）に書く。コミットされない。
#   require-review.sh が、PR の作成とマージの前にこの記録を確かめる。
#   見直しのしかたは .claude/rules/git.md の「見直し」にある。
#
# 使い方:
#   .claude/scripts/record-review.sh "<見直しの要約>"
#   例: .claude/scripts/record-review.sh "自分で見直し、別のエージェントの指摘3件のうち2件を直した"
#
# 注意:
#   - コミットしていない変更があると記録しない（git add し忘れた新しいファイルも含む）。直したものをコミットしてから記録する。
#     PR の説明などの一時ファイルは、リポジトリの外に置く
#   - 記録は Claude の自己申告。見直しを終えていないのに記録しない
#   - worktree でも、元のリポジトリと同じ記録の置き場を使う

set -euo pipefail

if [ $# -lt 1 ] || [ -z "$1" ]; then
  echo "見直しの要約を引数に書いてください" >&2
  exit 2
fi
if [ -n "$(git status --porcelain)" ]; then
  echo "コミットしていない変更があります。直したものをコミットしてから記録してください" >&2
  exit 1
fi

dir="$(git rev-parse --path-format=absolute --git-common-dir)/claude-review"
mkdir -p "$dir"
head="$(git rev-parse HEAD)"
printf '%s\n%s\n' "$(date '+%Y-%m-%d %H:%M')" "$1" > "$dir/$head"
echo "記録しました：${head:0:7}"
