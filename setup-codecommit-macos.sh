#!/usr/bin/env bash

set -euo pipefail

HOST="${CODECOMMIT_HOST:-git-codecommit.ap-northeast-1.amazonaws.com}"
REPOS=(
  "gifukenshi-groupware"
  "jamd-groupware"
)

echo "macOS 向け CodeCommit Git 接続設定"
echo
echo "対象ホスト: ${HOST}"
echo
echo "SourceTree を開いている場合は、先に終了してください。"
echo "このスクリプトは、パスワードをシェル履歴やファイルには保存しません。"
echo

if ! command -v git >/dev/null 2>&1; then
  echo "エラー: git コマンドが見つかりません。" >&2
  exit 1
fi

GIT_EXEC_PATH="$(git --exec-path)"
if [[ ! -x "${GIT_EXEC_PATH}/git-credential-osxkeychain" ]]; then
  echo "エラー: git credential-osxkeychain が利用できません。" >&2
  echo "Git for macOS または Xcode Command Line Tools を導入してから、再度実行してください。" >&2
  exit 1
fi

read -r -p "CodeCommit 用 Git ユーザー名: " CODECOMMIT_USERNAME
if [[ -z "${CODECOMMIT_USERNAME}" ]]; then
  echo "エラー: ユーザー名が空です。" >&2
  exit 1
fi

read -r -s -p "CodeCommit 用 Git パスワード: " CODECOMMIT_PASSWORD
echo
if [[ -z "${CODECOMMIT_PASSWORD}" ]]; then
  echo "エラー: パスワードが空です。" >&2
  exit 1
fi

echo
BACKUP_DIR="${HOME}/Library/Application Support/CodeCommitSetup/backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "${BACKUP_DIR}"

echo "実行前の設定をバックアップしています..."
if [[ -f "${HOME}/.gitconfig" ]]; then
  cp "${HOME}/.gitconfig" "${BACKUP_DIR}/gitconfig.backup"
else
  echo "~/.gitconfig は存在しませんでした。" > "${BACKUP_DIR}/gitconfig.backup.note.txt"
fi

git config --global --list > "${BACKUP_DIR}/gitconfig-list-before.txt" 2>/dev/null || true
security find-internet-password -s "${HOST}" > "${BACKUP_DIR}/keychain-codecommit-info-before.txt" 2>&1 || true

echo "バックアップ先: ${BACKUP_DIR}"
echo
echo "Git の認証設定を更新しています..."
git config --global credential.helper osxkeychain
git config --global credential.useHttpPath false

echo "${HOST} 向けの URL 個別 CodeCommit credential helper 設定があれば削除しています..."
git config --global --remove-section "credential \"https://${HOST}\"" >/dev/null 2>&1 || true
git config --global --remove-section "credential.https://${HOST}" >/dev/null 2>&1 || true

echo "${HOST} の古いキーチェーン認証情報があれば削除しています..."
security delete-internet-password -s "${HOST}" >/dev/null 2>&1 || true
security delete-generic-password -a "${CODECOMMIT_USERNAME}" -s "${HOST}" >/dev/null 2>&1 || true
security delete-generic-password -a "${CODECOMMIT_USERNAME}" -s "SourceTree (Access Key) for ${HOST}" >/dev/null 2>&1 || true
security delete-generic-password -l "${HOST} Access Key for ${CODECOMMIT_USERNAME}" >/dev/null 2>&1 || true

echo "CodeCommit 用 Git 認証情報を macOS キーチェーンに保存しています..."
printf 'protocol=https\nhost=%s\nusername=%s\npassword=%s\n\n' \
  "${HOST}" \
  "${CODECOMMIT_USERNAME}" \
  "${CODECOMMIT_PASSWORD}" \
  | git credential-osxkeychain store

unset CODECOMMIT_PASSWORD

echo
echo "読み取り接続を確認しています..."
for repo in "${REPOS[@]}"; do
  url="https://${HOST}/v1/repos/${repo}"
  echo "- ${repo}"
  if git -c credential.helper=osxkeychain -c credential.useHttpPath=false ls-remote "${url}" HEAD >/dev/null; then
    echo "  OK"
  else
    echo "  NG: ${url} に接続できませんでした" >&2
    echo
    echo "403 が返る場合は、以下を確認してください。" >&2
    echo "- CodeCommit 用 Git ユーザー名 / パスワードが正しいか" >&2
    echo "- IAM ユーザーに、このリポジトリへの codecommit:GitPull 権限があるか" >&2
    echo "- リポジトリ ARN のリージョンが ap-northeast-1 になっているか" >&2
    exit 1
  fi
done

echo
echo "完了しました。"
echo
echo "SourceTree を再起動しても失敗する場合は、SourceTree の高度な設定から以下の行を削除してください。"
echo "- ホスト名: ${HOST}"
echo "- ユーザー名: ${CODECOMMIT_USERNAME}"
echo
echo "その後、再度 fetch し、同じ CodeCommit 用 Git ユーザー名 / パスワードを入力してください。"
