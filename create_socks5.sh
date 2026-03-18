#!/bin/bash
set -e

# ========================================
#  SOCKS5 прокси для Telegram (3proxy)
#  Порт: 1080 | Авто-генерация пароля
# ========================================

# --- Настройки (меняй если нужно) ---
PORT=1080
USER="tgproxy"
PASS=$(head -c 12 /dev/urandom | xxd -ps)
INSTALL_DIR=/opt/3proxy

# --- Установка зависимостей ---
echo "📦 Устанавливаю зависимости..."
if command -v apt &>/dev/null; then
    apt update -qq && apt install -y git curl build-essential
elif command -v yum &>/dev/null; then
    yum groupinstall -y "Development Tools"
    yum install -y git curl
fi

# --- Сборка 3proxy ---
echo "🔨 Собираю 3proxy..."
rm -rf /tmp/3proxy-build $INSTALL_DIR
git clone https://github.com/3proxy/3proxy /tmp/3proxy-build
cd /tmp/3proxy-build
ln -s Makefile.Linux Makefile
make -j$(nproc)
mkdir -p $INSTALL_DIR/logs
cp bin/3proxy $INSTALL_DIR/
rm -rf /tmp/3proxy-build

# --- Конфиг ---
echo "⚙️ Создаю конфиг..."
cat > $INSTALL_DIR/3proxy.cfg <<EOF
daemon
nserver 8.8.8.8
nserver 1.1.1.1
nscache 65536
timeouts 1 5 30 60 180 1800 15 60
log $INSTALL_DIR/logs/3proxy.log D
logformat "- +_L%t.%. %N.%p %E %U %C:%c %R:%r %O %I %h %T"

auth strong
users $USER:CL:$PASS

allow $USER

socks -p$PORT
EOF

# --- Systemd-сервис ---
echo "⚙️ Создаю systemd-сервис..."
cat > /etc/systemd/system/3proxy.service <<EOF
[Unit]
Description=3proxy SOCKS5 Proxy
After=network.target

[Service]
Type=forking
ExecStart=$INSTALL_DIR/3proxy $INSTALL_DIR/3proxy.cfg
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# --- Открываем порт в файрволе ---
echo "🔓 Открываю порт $PORT..."
iptables -I INPUT -p tcp --dport $PORT -j ACCEPT 2>/dev/null
if command -v firewall-cmd &>/dev/null && firewall-cmd --state &>/dev/null 2>&1; then
    firewall-cmd --permanent --add-port=$PORT/tcp
    firewall-cmd --reload
fi

# --- Запуск ---
systemctl daemon-reload
systemctl enable 3proxy
systemctl start 3proxy
sleep 1

# --- Получаю IP ---
SERVER_IP=$(curl -s ifconfig.me || curl -s icanhazip.com)

# --- Проверка ---
if ss -tlnp | grep -q ":$PORT"; then
    STATUS="✅ РАБОТАЕТ"
else
    STATUS="❌ НЕ ЗАПУСТИЛСЯ — проверь: journalctl -u 3proxy -n 20"
fi

# --- Итог ---
echo ""
echo "=============================================="
echo " $STATUS"
echo " SOCKS5 прокси установлен!"
echo "=============================================="
echo ""
echo " 📌 Сервер:   $SERVER_IP"
echo " 📌 Порт:     $PORT"
echo " 📌 Логин:    $USER"
echo " 📌 Пароль:   $PASS"
echo ""
echo " 🔗 Ссылка для Telegram:"
echo " tg://socks?server=${SERVER_IP}&port=${PORT}&user=${USER}&pass=${PASS}"
echo ""
echo " 📱 Или вручную в Telegram:"
echo "    Настройки → Данные и память → Прокси"
echo "    Тип: SOCKS5"
echo "    Сервер: $SERVER_IP"
echo "    Порт: $PORT"
echo "    Логин: $USER"
echo "    Пароль: $PASS"
echo ""
echo " 🛠 Управление:"
echo "    systemctl status 3proxy"
echo "    systemctl restart 3proxy"
echo "    tail -f $INSTALL_DIR/logs/3proxy.log"
echo ""
echo " 🔑 Конфиг: $INSTALL_DIR/3proxy.cfg"
echo "=============================================="
