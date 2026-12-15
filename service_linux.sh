#!/bin/bash
# TagClip を Linux のサービス（systemd のユーザーサービス）として登録・管理するスクリプト。
#
#   ./service_linux.sh install    サービスとして登録して起動（PCの起動時に自動で起動）
#   ./service_linux.sh status     動いているか確認
#   ./service_linux.sh log        ログ（動作記録）を表示（Ctrl + C で終了）
#   ./service_linux.sh restart    再起動（アプリを更新したときなど）
#   ./service_linux.sh stop       一時的に停止（次にPCを起動したときはまた起動）
#   ./service_linux.sh start      停止したものを起動
#   ./service_linux.sh uninstall  サービスの登録を解除
set -u
cd "$(dirname "$0")" || exit 1
APP_DIR="$(pwd)"
NAME="tagclip"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
UNIT_FILE="$UNIT_DIR/$NAME.service"
PORT="${TAGCLIP_PORT:-8000}"

if [ "$(id -u)" = "0" ]; then
    echo "エラー：sudo を付けずに、ふだんのユーザーのまま実行してください。"
    echo "（必要なところだけ、スクリプトがパスワードを聞きます）"
    exit 1
fi

# systemd の設定ファイルでは % と \ に特別な意味があるので、そのまま書けるようにする
unit_escape() {
    local text="${1//\\/\\\\}"
    printf '%s' "${text//%/%%}"
}

port_in_use() {
    (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2> /dev/null
}

show_urls() {
    local ip
    ip="$(hostname -I 2> /dev/null | awk '{print $1}')"
    echo "  このPCから     : http://localhost:$PORT"
    [ -n "$ip" ] && echo "  スマホなどから : http://$ip:$PORT"
}

install() {
    if systemctl --user is-active --quiet "$NAME" 2> /dev/null; then
        echo "すでにサービスとして動いています。設定を作り直すため、いったん止めます..."
        systemctl --user stop "$NAME"
    elif port_in_use; then
        echo "エラー：ポート $PORT はすでに使われています。"
        echo "start_linux.sh でアプリを起動している場合は、その端末で Ctrl + C を押して止めてから、もう一度実行してください。"
        exit 1
    fi

    echo "[1/3] アプリの準備をしています（初回は数分かかります）..."
    if ! TAGCLIP_SETUP_ONLY=1 ./start_linux.sh; then
        echo "エラー：準備に失敗しました。上のメッセージを確認してください。"
        exit 1
    fi

    echo "[2/3] サービスを登録しています..."
    mkdir -p "$UNIT_DIR"
    local dir
    dir="$(unit_escape "$APP_DIR")"
    cat > "$UNIT_FILE" <<EOF
# TagClip（タグ記事整理アプリ）のサービス設定。service_linux.sh が作成しました。
[Unit]
Description=TagClip

[Service]
WorkingDirectory=$dir
ExecStart="$dir/.venv/bin/python" "$dir/app.py"
Environment=TAGCLIP_PORT=$PORT
Environment=TAGCLIP_NO_BROWSER=1
Environment=PYTHONUNBUFFERED=1
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
    systemctl --user daemon-reload
    if ! systemctl --user enable --now "$NAME"; then
        echo "エラー：サービスを起動できませんでした。./service_linux.sh log で原因を確認してください。"
        exit 1
    fi

    echo "[3/3] PCの起動時に、ログインしなくても動くように設定します..."
    if [ "$(loginctl show-user "$USER" --property=Linger --value 2> /dev/null)" = "yes" ]; then
        echo "  設定済みです。"
    else
        echo "  PCのパスワードを聞かれたら入力してください。"
        if sudo loginctl enable-linger "$USER"; then
            echo "  設定しました。"
        else
            echo "  注意：設定できませんでした。この場合、アプリはあなたがPCにログインしている間だけ動きます。"
        fi
    fi

    sleep 3
    if systemctl --user is-active --quiet "$NAME"; then
        echo "============================================================"
        echo " TagClip をサービスとして登録し、起動しました"
        show_urls
        echo "  これからはPCを起動すると自動で動きます"
        echo "============================================================"
    else
        echo "エラー：サービスが起動していません。./service_linux.sh log で原因を確認してください。"
        exit 1
    fi
}

uninstall() {
    systemctl --user disable --now "$NAME" 2> /dev/null
    rm -f "$UNIT_FILE"
    systemctl --user daemon-reload
    echo "サービスの登録を解除しました（データ tagclip.db はそのまま残っています）。"
    echo "これからは ./start_linux.sh で起動できます。"
}

case "${1:-}" in
    install)   install ;;
    uninstall) uninstall ;;
    status)    systemctl --user status "$NAME" --no-pager; echo; show_urls ;;
    log)       journalctl --user -u "$NAME" -n 100 -f ;;
    restart)   systemctl --user restart "$NAME" && echo "再起動しました。" ;;
    stop)      systemctl --user stop "$NAME" && echo "停止しました（次にPCを起動したときは、また自動で起動します）。" ;;
    start)     systemctl --user start "$NAME" && echo "起動しました。" && show_urls ;;
    *)
        echo "使い方：./service_linux.sh <コマンド>"
        echo "  install    サービスとして登録して起動（PCの起動時に自動で起動）"
        echo "  status     動いているか確認"
        echo "  log        ログを表示（Ctrl + C で終了）"
        echo "  restart    再起動（アプリを更新したときなど）"
        echo "  stop       一時的に停止"
        echo "  start      停止したものを起動"
        echo "  uninstall  サービスの登録を解除"
        exit 1
        ;;
esac
