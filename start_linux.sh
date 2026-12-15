#!/bin/bash
# TagClip 起動スクリプト（Linux用）。端末で ./start_linux.sh と入力して起動します。
cd "$(dirname "$0")" || exit 1

pause() {
    # ファイルマネージャーから起動したときに、メッセージを読む前に画面が閉じないようにする
    if [ -t 0 ]; then read -r -p "Enterキーで閉じます"; fi
}

if [ ! -x ".venv/bin/python" ]; then
    echo "[1/3] 仮想環境を作成しています（初回のみ）..."
    if ! command -v python3 > /dev/null; then
        echo "エラー：Python が見つかりません。README.md の「Linux の場合」を見てインストールしてください。"
        pause
        exit 1
    fi
    if ! python3 -m venv .venv; then
        rm -rf .venv
        echo "エラー：仮想環境を作れませんでした。Ubuntu / Debian では次のコマンドで必要な部品を入れてください："
        echo "  sudo apt install python3-venv python3-pip"
        pause
        exit 1
    fi
fi

echo "[2/3] 必要なパッケージを確認しています..."
if ! .venv/bin/python -m pip install -q --disable-pip-version-check -r requirements.txt; then
    echo "エラー：パッケージのインストールに失敗しました。インターネット接続を確認してください。"
    pause
    exit 1
fi

if [ ! -f ".venv/browser_ready.txt" ]; then
    echo "[3/3] JavaScript実行用のブラウザをダウンロードしています（初回のみ・数分かかります）..."
    if .venv/bin/python -m playwright install chromium; then
        # Linux では、ブラウザを動かすための部品（ライブラリ）が足りないことがあるので、実際に起動して確かめる
        if .venv/bin/python -c "
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    p.chromium.launch(headless=True).close()
" > /dev/null 2>&1; then
            echo ok > .venv/browser_ready.txt
        else
            echo "注意：ブラウザを動かすための部品が足りません。次のコマンドを1回だけ実行してから、起動し直してください："
            echo "  sudo .venv/bin/python -m playwright install-deps chromium"
            echo "（「JavaScriptを実行して取得する」を使わない場合は、このままでも使えます）"
        fi
    else
        echo "注意：ブラウザのダウンロードに失敗しました。Google Chrome が入っていればそれを使います。"
    fi
fi

# サービス登録（service_linux.sh）から呼ばれたときは、準備だけして終わる
if [ "$TAGCLIP_SETUP_ONLY" = "1" ]; then
    exit 0
fi

.venv/bin/python app.py
