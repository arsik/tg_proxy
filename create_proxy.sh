bash <(curl -sL https://raw.githubusercontent.com/TelegramMessenger/MTProxy/master/Makefile -o /dev/null; cat <<'SCRIPT'
#!/bin/bash
set -e

# --- Настройки ---
PORT=443
LOCAL_PORT=8888
WORKERS=2
INSTALL_DIR=/opt/MTProxy

# --- Установка зависимостей ---
echo "📦 Устанавливаю зависимости..."
if command -v apt &>/dev/null; then
    apt update -qq && apt install -y git curl build-essential libssl-dev zlib1g-dev xxd
elif command -v yum &>/dev/null; then
    yum groupinstall -y "Development Tools"
    yum install -y openssl-devel zlib-devel git curl vim-common
fi

# --- Сборка ---
echo "🔨 Собираю MTProxy..."
rm -rf $INSTALL_DIR
git clone https://github.com/TelegramMessenger/MTProxy $INSTALL_DIR
cd $INSTALL_DIR
make -j$(nproc)

# --- Скачиваю конфиги Telegram ---
echo "📡 Загружаю конфигурацию Telegram..."
curl -s https://core.telegram.org/getProxySecret -o $INSTALL_DIR/proxy-secret
curl -s https://core.telegram.org/getProxyConfig -o $INSTALL_DIR/proxy-multi.conf

# --- Генерирую секрет ---
SECRET=$(head -c 16 /dev/urandom | xxd -ps)
echo "🔑 Сгенерирован секрет: $SECRET"

# --- Создаю systemd-сервис ---
echo "⚙️ Создаю systemd-сервис..."
cat > /etc/systemd/system/mtproxy.service <<EOF
[Unit]
Description=MTProxy Telegram Proxy
After=network.target

[Service]
Type=simple
WorkingDirectory=$INSTALL_DIR
ExecStart=$INSTALL_DIR/objs/bin/mtproto-proxy -u nobody -p $LOCAL_PORT -H $PORT -S $SECRET --aes-pwd $INSTALL_DIR/proxy-secret $INSTALL_DIR/proxy-multi.conf -M $WORKERS
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# --- Создаю крон для обновления конфига ---
cat > /etc/cron.daily/mtproxy-update-config <<EOF
#!/bin/bash
curl -s https://core.telegram.org/getProxyConfig -o $INSTALL_DIR/proxy-multi.conf
curl -s https://core.telegram.org/getProxySecret -o $INSTALL_DIR/proxy-secret
systemctl restart mtproxy
EOF
chmod +x /etc/cron.daily/mtproxy-update-config

# --- Запускаю ---
systemctl daemon-reload
systemctl enable mtproxy
systemctl start mtproxy

# --- Получаю IP сервера ---
SERVER_IP=$(curl -s ifconfig.me || curl -s icanhazip.com)

# --- Итог ---
echo ""
echo "=============================================="
echo "✅ MTProxy успешно установлен и запущен!"
echo "=============================================="
echo ""
echo "📌 Сервер:  $SERVER_IP"
echo "📌 Порт:    $PORT"
echo "📌 Секрет:  $SECRET"
echo ""
echo "🔗 Ссылка для подключения:"
echo "   tg://proxy?server=${SERVER_IP}&port=${PORT}&secret=dd${SECRET}"
echo ""
echo "🔗 Или через HTTPS:"
echo "   https://t.me/proxy?server=${SERVER_IP}&port=${PORT}&secret=dd${SECRET}"
echo ""
echo "   (dd-префикс включает random padding для обхода блокировок)"
echo ""
echo "📊 Статистика: curl http://localhost:${LOCAL_PORT}/stats"
echo "📋 Статус:     systemctl status mtproxy"
echo "📋 Логи:       journalctl -u mtproxy -f"
echo "=============================================="
SCRIPT
)
