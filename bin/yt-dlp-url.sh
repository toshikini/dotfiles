#!/usr/bin/env bash
# yt-dlp-url.sh — ファイルに1行ずつ書いた URL の動画を、yt-dlp で順にダウンロードする
#
# 使い方:
#   yt-dlp-url.sh <URLリストファイル>
#   空行と # で始まる行は飛ばす。1件失敗しても次の URL に進む

set -euo pipefail

# === 引数チェック ===
if [[ $# -ne 1 ]]; then
  echo "使い方: $0 URLリストファイル"
  exit 1
fi

URL_FILE="$1"
# FORMAT="bestvideo+bestaudio/best"  # ダウンロードフォーマット
FORMAT="bv[vcodec!~='^(vp0?9|av0?1)']+ba[ext='m4a']"

# === URLファイルの存在確認 ===
if [[ ! -f "$URL_FILE" ]]; then
  echo "エラー: ${URL_FILE} が見つかりません。"
  exit 1
fi

# === ダウンロード処理 ===
while IFS= read -r url; do
  # 空行やコメント行(#で始まる行)はスキップ
  if [[ -z "$url" || "$url" =~ ^# ]]; then
    continue
  fi

  echo "ダウンロード開始: $url"
  yt-dlp -f "$FORMAT" "$url" || echo "失敗: ${url}"
done < "$URL_FILE"

echo "=== すべてのダウンロードが完了しました ==="

