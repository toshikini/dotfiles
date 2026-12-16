#!/usr/bin/env bash
# require-review.sh — PR の作成とマージの前に、そのコミットの見直しの記録があるかを確かめ、なければ止める
#
# 何をするか:
#   Claude Code の PreToolUse フック（.claude/settings.json）から呼ばれる。標準入力のツールの呼び出しを見て、
#   次のときに、記録（record-review.sh が .git の中に書く）を確かめる。なければ止める。push は止めない。
#   - PR の作成：Bash の gh pr create（gh pr new）、gh api での作成（repos/<owner>/<repo>/pulls へ -X POST か
#     -f・-F などの値付きで送るもの）、GitHub の MCP の create_pull_request。PR にするブランチの先頭のコミットの
#     記録を見る。ブランチは gh pr create の --head（-H）、gh api の head=、MCP の head の値。なければ作業する
#     場所の HEAD。作業する場所は、コマンドの先頭の「cd <場所> &&」の行き先、なければ Claude Code が渡す cwd
#     （フックの動く場所はこれと違うことがあり、worktree に cd して打つと、元の場所の HEAD を見てしまうため）。
#     ブランチの指定がなく、ほかの cd・pushd・popd があるとき、2行以上のコマンドで PR を作るとき、gh api の
#     --input でブランチを読めないときは止める（違うコミットを確かめて通してしまわないため）
#   - PR のマージ：Bash の gh pr merge、gh api での repos/<owner>/<repo>/pulls/<番号>/merge、GitHub の MCP の
#     merge_pull_request。GitHub に問い合わせた、その PR の先頭のコミットの記録を見る
#   同じコマンドの中でコミットを作ってから PR を作る・マージする（git commit ... && gh pr create など）ときは、
#   記録があっても止める。フックが見るのはコマンドを実行する前の状態で、あとから足したコミットが見直しなしで出るため。
#   見直しのしかたと記録のしかたは .claude/rules/git.md の「見直し」にある。
#
# 確かめないとき:
#   - 作業する場所が git のリポジトリの外で、CLAUDE_PROJECT_DIR もフックの動く場所もリポジトリの外のとき
#     （先頭の cd の行き先がリポジトリの外のときは止める）
#   - jq がないとき：PR の作成・マージらしい文字のない呼び出し（jq を入れるコマンドなど）は通す。
#     その文字を含む呼び出しは止める
#
# 限界:
#   - 調べるのは、よく使う書き方だけ：行の先頭、; & | ( ` { ! の直後、then・do・else の直後から始まるコマンド。
#     前に sudo・env・command・time・nohup・xargs や FOO=1 を付けたものも調べる。
#     止められない書き方は残る（bash -c "gh pr create"・eval・env -i gh ... など）
#   - Bash ツールを通らない操作（手元のターミナル・GitHub の画面）は止められない
#   - --head のブランチは、手元のブランチ、なければ origin のブランチの先頭を見る。手元のブランチが origin より
#     進んでいる・遅れているときは、GitHub に出る中身と違うコミットを確かめることになる。どちらにもないとき（同じコマンドで
#     push してから PR を作るときなど）は止める。owner:branch の形は、owner を外した名前で探す
#   - 作業する場所として読む cd は、コマンドの先頭の「cd <場所> &&」（か ;）の1つだけ。行き先に変数（$）や
#     ` を使ったもの、オプション付きのものは読めないので止める
#   - ブランチとして読むのは --head x・--head=x・-H x・-Hx、-f head=x・-fhead=x・--field=head=x の形。
#     -dHx のようにほかの1文字のオプションとまとめたものは読めない
#   - 記録は、記録したクローンの .git の中にだけある。ほかのクローン（クラウドのセッションと Mac など）の記録は見えない
#   - コマンドの文字で判断するので、本文の中の「gh pr create」などで止まることがある（避け方は .claude/rules/git.md の「コメントの形」）
#   - マージは、PR の番号（か URL）を付けた1件だけを1つのコマンドで打つ形しか通さない。番号のない gh pr merge、
#     1つのコマンドでの2件以上のマージは止める（引用符・改行の中の文字で番号を読み違えないため）
#
# 試し方:
#   jq -n --arg c 'gh pr create --fill' '{tool_name:"Bash",tool_input:{command:$c}}' | .claude/scripts/require-review.sh
#   止めるときは permissionDecision が deny の JSON を出す。通すときは何も出さない

set -euo pipefail

deny() {
  # jq がなくても出せるよう、理由から " と \ を除く（ブランチ名・パスなど、コマンドから写した文字に入りうる）
  local m="${1//\"/}"
  m="${m//\\/}"
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$m"
  exit 0
}

# 記録があるかを確かめ、なければ止める。引数はコミットの ID と、止めるときの理由の続き
check_record() {
  local dir
  [ -n "$1" ] || deny "見直しの記録を確かめるコミットがわかりません。$2"
  dir="$(git -C "${work_dir:-.}" rev-parse --path-format=absolute --git-common-dir)"
  [ -s "$dir/claude-review/$1" ] && return 0
  deny "コミット ${1:0:7} の見直しの記録がありません。$2"
}
# PR にするブランチの先頭のコミットの記録を確かめる。引数は作業する場所と、ブランチ（空なら作業する場所の HEAD）
check_create() {
  local sha=""
  if [ -z "$2" ]; then
    sha="$(create_head "$1" "")" \
      || deny "作業する場所の HEAD のコミットがないため、見直しの記録を確かめられません。"
  else
    sha="$(create_head "$1" "$2")" \
      || deny "PR にするブランチ ${2#*:} の先頭のコミットが手元にも origin にも見つからないため、見直しの記録を確かめられません。push してから、PR の作成を別のコマンドで打ってください。"
  fi
  check_record "$sha" "$create_reason"
}
create_head() {
  local d="$1" b="${2#*:}" sha=""
  [ -d "$d" ] || d=.
  if [ -n "$b" ]; then
    sha="$(git -C "$d" rev-parse --verify -q "refs/heads/${b}^{commit}" 2>/dev/null)" \
      || sha="$(git -C "$d" rev-parse --verify -q "refs/remotes/origin/${b}^{commit}" 2>/dev/null)" \
      || return 1
  else
    sha="$(git -C "$d" rev-parse --verify -q HEAD 2>/dev/null)" || return 1
  fi
  printf '%s\n' "$sha"
}
create_reason=".claude/rules/git.md の「見直し」を行い、見つけたものを直してコミットしてから、.claude/scripts/record-review.sh で記録してください。"
merge_reason=".claude/rules/git.md の「マージ」の手順で見直してください。直したものがあれば、push して PR にコメントし、マージはしないでください。"

# owner/repo を origin の URL から出す
repo_slug() {
  git -C "$work_dir" remote get-url origin 2>/dev/null | sed -E 's#.*github\.com[:/]##; s#\.git$##; s#/$##'
}

# マージする PR の先頭のコミットを GitHub に問い合わせて確かめる。引数は owner/repo と PR の番号
check_merge() {
  local slug="$1" num="$2" sha=""
  [ -n "$slug" ] || deny "マージする PR のリポジトリがわからないため、見直しの記録を確かめられません。"
  [[ "$num" =~ ^[0-9]+$ ]] || deny "マージする PR の番号を読めません。gh pr merge <番号> --squash のように、番号を merge のすぐあとに付けて打ち直してください。"
  sha="$(gh api "repos/${slug}/pulls/${num}" --jq .head.sha 2>/dev/null)" || sha=""
  [ -n "$sha" ] || deny "マージする PR の先頭のコミットを GitHub から読めないため、見直しの記録を確かめられません。PR の番号を付けて打ち直してください。"
  check_record "$sha" "$merge_reason"
}

input="$(cat)"

# 当たりそうもない呼び出しは、jq を使う前に通す
grep -Eq 'pr[[:space:]]+(create|new|merge)|/pulls|create_pull_request|merge_pull_request' <<<"$input" || exit 0
command -v jq >/dev/null 2>&1 \
  || deny "jq がないため、見直しの記録を確かめられません。brew install jq で入れてください（Brewfile にあります）。"

tool="$(jq -r '.tool_name // ""' <<<"$input")"
work_dir="$(jq -r '.cwd // ""' <<<"$input")"
input_cwd="$work_dir"
in_repo() { [ -n "$1" ] && [ -d "$1" ] && git -C "$1" rev-parse --git-dir >/dev/null 2>&1; }
if ! in_repo "$work_dir"; then
  if in_repo "${CLAUDE_PROJECT_DIR:-}"; then work_dir="$CLAUDE_PROJECT_DIR"
  elif in_repo .; then work_dir=.
  else exit 0
  fi
fi

if [ "$tool" != "Bash" ]; then
  # settings.json の matcher より狭く、PR を作る・マージする MCP の道具だけにする
  if [[ "$tool" =~ __create_pull_request$ ]]; then
    check_create "$work_dir" "$(jq -r '.tool_input.head // ""' <<<"$input")"
  elif [[ "$tool" =~ __merge_pull_request$ ]]; then
    owner="$(jq -r '.tool_input.owner // ""' <<<"$input")"
    repo="$(jq -r '.tool_input.repo // ""' <<<"$input")"
    num="$(jq -r '.tool_input.pullNumber // .tool_input.pull_number // ""' <<<"$input")"
    slug="$(repo_slug)"
    if [ -n "$owner" ] && [ -n "$repo" ]; then slug="${owner}/${repo}"; fi
    [ -n "$num" ] || deny "マージする PR の番号がわからないため、見直しの記録を確かめられません。"
    check_merge "$slug" "$num"
  fi
  exit 0
fi

cmd="$(jq -r '.tool_input.command // ""' <<<"$input")"
start='(^|[;&|(`{!]|(^|[[:space:]])(then|do|else)[[:space:]])[[:space:]]*'
prefix='((sudo|env|command|time|nohup|xargs)[[:space:]]+|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*[[:space:]]+)*'
end='([[:space:];&|)`}]|$)'
git_opts='(/[^[:space:]]*/)?git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-;&|[:space:]][^;&|[:space:]]*)?)*[[:space:]]+'
gh_repo='(/[^[:space:]]*/)?gh([[:space:]]+(-R|--repo)([[:space:]]+|=)[^[:space:]]+)?[[:space:]]+'
gh_api='(/[^[:space:]]*/)?gh[[:space:]]+api[[:space:]][^;&|]*repos/[^/[:space:]]+/[^/[:space:]]+/pulls'
after="([\"'[:space:];&|)]|$)"

create=no; api_merge=no; pr_merge=no
if grep -Eq "${start}${prefix}${gh_repo}pr[[:space:]]+(create|new)${end}" <<<"$cmd"; then
  create=yes
elif grep -Eq "${start}${prefix}${gh_api}${after}" <<<"$cmd" \
  && grep -Eq '(-X|--method)([[:space:]]+|=)?POST|(^|[[:space:]])(-f|-F|--field|--raw-field|--input)([[:space:]]|=)|(^|[[:space:]])-[fF][^[:space:]]' <<<"$cmd" \
  && ! grep -Eq '(-X|--method)([[:space:]]+|=)?GET' <<<"$cmd"; then
  create=yes
fi
grep -Eq "${start}${prefix}${gh_api}/[0-9]+/merge${after}" <<<"$cmd" && api_merge=yes
grep -Eq "${start}${prefix}${gh_repo}pr[[:space:]]+merge${end}" <<<"$cmd" && pr_merge=yes
[ "$create$api_merge$pr_merge" != nonono ] || exit 0

if grep -Eq "${start}${prefix}${git_opts}(commit|merge|cherry-pick|am|revert|pull|rebase)${end}" <<<"$cmd"; then
  deny "同じコマンドの中でコミットを作ってから PR を作る・マージしています。コミットとは別のコマンドで打ってください（新しいコミットには見直しの記録が要ります）。"
fi

if [ "$api_merge$pr_merge" != nono ]; then
  n="$(grep -Eo "pr[[:space:]]+merge|pulls/[0-9]+/merge" <<<"$cmd" | wc -l | tr -d ' ')"
  [ "$n" -le 1 ] || deny "1つのコマンドで2件以上マージしようとしているか、コマンドの中に「pr merge」の文字がほかにもあります。マージは1件ずつ、ほかのコマンドと分けて打ってください。"
fi

# 空白と ; & | ( ) ` を含まない引用符は外し、それ以外の引用符と「\ 」は1語の仮の文字（_Q_）にする。
# --title などの値の中の文字を、オプションや PR の指定と読み違えないため
mask_quotes() {
  tr '\n' ' ' | sed -E 's/\\ /_Q_/g; s/"([^" ;&|()`]+)"/\1/g; '"s/'([^' ;&|()\`]+)'/\\1/g"'; s/"[^"]*"/_Q_/g; '"s/'[^']*'/_Q_/g"
}

if [ "$create" = yes ]; then
  [ "$(printf '%s\n' "$cmd" | wc -l | tr -d ' ')" -le 1 ] \
    || deny "2行以上のコマンドで PR を作ると、見直しの記録を確かめるブランチを読めません。PR の作成は1行で、ほかのコマンドと分けて打ってください（本文は --body-file で渡す）。"
  # 先頭の「cd <場所> &&」（か ;）の行き先を作業する場所にする。~ は展開し、引用符は外す
  rest="$cmd"
  if grep -Eq '^[[:space:]]*cd([[:space:]]|$)' <<<"$cmd"; then
    rest="$(sed -E 's/^[[:space:]]*cd[[:space:]]+("[^"]+"|'"'[^']+'"'|[^[:space:];&|]+)[[:space:]]*(&&|;)//' <<<"$cmd")"
    cd_dir="$(sed -nE 's/^[[:space:]]*cd[[:space:]]+("[^"]+"|'"'[^']+'"'|[^[:space:];&|]+)[[:space:]]*(&&|;).*/\1/p' <<<"$cmd" | head -n 1)"
    case "$cd_dir" in
      ''|-*|*'$'*|*'`'*) deny "コマンドの先頭の cd の行き先を読めないため、見直しの記録を確かめられません。cd <場所> && のあとに続ける形で、行き先を変数やオプションなしで書いてください。" ;;
    esac
    cd_dir="${cd_dir#[\"\']}"; cd_dir="${cd_dir%[\"\']}"
    case "$cd_dir" in '~'|'~/'*) cd_dir="${HOME}${cd_dir#\~}" ;; esac
    case "$cd_dir" in
      /*) ;;
      *) [ -n "$input_cwd" ] && [ -d "$input_cwd" ] \
           || deny "コマンドを打つ場所がわからないため、cd の行き先を読めません。cd のあとに / から始まる場所を書いてください。"
         cd_dir="${input_cwd}/${cd_dir}" ;;
    esac
    git -C "$cd_dir" rev-parse --git-dir >/dev/null 2>&1 \
      || deny "コマンドの先頭の cd の行き先 ${cd_dir} が git のリポジトリでないため、見直しの記録を確かめられません。"
    work_dir="$cd_dir"
  fi
  # PR にするブランチ。gh pr create の --head（-H）、gh api の head= を読む。何度も書いたものは最後の値
  masked="$(mask_quotes <<<"$cmd")"
  head_branch=""; next=no; skip=no; set -f
  for tok in $(grep -Eo "pr[[:space:]]+(create|new)([[:space:]][^;&|]*)?" <<<"$masked" | head -n 1); do
    if [ "$next" = yes ]; then head_branch="$tok"; next=no; continue; fi
    if [ "$skip" = yes ]; then skip=no; continue; fi
    case "$tok" in
      -H|--head) next=yes ;;
      --head=*) head_branch="${tok#--head=}" ;;
      -H?*) head_branch="${tok#-H}" ;;
      -t|--title|-b|--body|-F|--body-file|-B|--base|-l|--label|-r|--reviewer|-a|--assignee|-m|--milestone|-p|--project|-T|--template|-R|--repo) skip=yes ;;
    esac
  done
  api_seg="$(grep -Eo "api[[:space:]][^;&|]*repos/[^/[:space:]]+/[^/[:space:]]+/pulls([\"'[:space:]][^;&|]*)?" <<<"$masked" | head -n 1 || true)"
  for tok in $api_seg; do
    if [ "$next" = yes ]; then
      case "$tok" in head=*) head_branch="${tok#head=}" ;; esac
      next=no; continue
    fi
    case "$tok" in
      -f|-F|--field|--raw-field) next=yes ;;
      -fhead=*|-Fhead=*) head_branch="${tok#-?head=}" ;;
      --field=head=*|--raw-field=head=*) head_branch="${tok#*=head=}" ;;
    esac
  done
  set +f
  # --input があると、-f の値は本文ではなく URL の引数になり、head は --input のファイルから読まれる
  ! grep -Eq -- "(^|[[:space:]])--input([[:space:]]|=)" <<<"$api_seg" \
    || deny "gh api の --input で PR を作ると、見直しの記録を確かめるブランチを読めません。--input を使わず、-f head=<ブランチ> で渡してください。"
  if [ -z "$head_branch" ]; then
    grep -Eq "${start}${prefix}(cd|pushd|popd)${end}" <<<"$(mask_quotes <<<"$rest")" \
      && deny "コマンドの途中で場所を変えて PR を作ると、見直しの記録を確かめるコミットがわかりません。--head <ブランチ> を付けるか、cd <場所> && gh pr create の形で打ってください。"
  fi
  [ "$head_branch" != _Q_ ] || deny "PR にするブランチの名前を読めないため、見直しの記録を確かめられません。引用符や空白なしで書いてください。"
  check_create "$work_dir" "$head_branch"
fi

if [ "$api_merge" = yes ]; then
  seg="$(grep -Eo "repos/[^/[:space:]]+/[^/[:space:]]+/pulls/[0-9]+/merge" <<<"$cmd" | head -n 1)"
  check_merge "$(sed -E 's#^repos/([^/]+/[^/]+)/pulls/.*#\1#' <<<"$seg")" "$(sed -E 's#.*/pulls/([0-9]+)/merge#\1#' <<<"$seg")"
fi

if [ "$pr_merge" = yes ]; then
  slug="$(grep -Eo -- "(-R|--repo)([[:space:]]+|=)[^[:space:]]+" <<<"$cmd" | head -n 1 | sed -E 's#^(-R|--repo)([[:space:]]+|=)##; s#.*github\.com/##; s#/$##' || true)"
  [ -n "$slug" ] || slug="$(repo_slug)"
  args="$(grep -Eo "pr[[:space:]]+merge([[:space:]][^;&|]*)?" <<<"$cmd" | head -n 1)"
  args="${args#pr}"; args="${args#*merge}"
  # merge のあとの、オプションでない最初の語を PR の指定として読む（オプションの値は飛ばす）
  args="$(mask_quotes <<<"$args")"
  num=""; target=""; skip=no
  set -f
  for tok in $args; do
    if [ "$skip" = yes ]; then skip=no; continue; fi
    case "$tok" in
      -t|--subject|-b|--body|-F|--body-file|-A|--author-email|--match-head-commit|-R|--repo) skip=yes ;;
      -*) ;;
      *) target="$tok"; break ;;
    esac
  done
  set +f
  case "$target" in
    '') ;;
    *github.com/*/pull/[0-9]*) num="$(sed -E 's#.*/pull/([0-9]+).*#\1#' <<<"$target")" ;;
    *) [[ "$target" =~ ^#?[0-9]+$ ]] && num="${target#\#}" ;;
  esac
  if [ -n "$target" ] && [ -z "$num" ]; then
    deny "マージする PR を番号か URL で指定してください（ブランチ名では見直しの記録を確かめられません）。"
  fi
  check_merge "$slug" "$num"
fi
exit 0
