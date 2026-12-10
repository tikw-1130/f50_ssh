#!/system/bin/sh
# ============ F50 SSH 服务 (v2.0) ============
# 用法: sh /data/adb/modules/f50_ssh/service.sh [start|stop|restart|status]
#   start(默认)  启动（开机由 Magisk 自动调用）
#   stop         停止 SSH（立即生效）
#   restart      重启（修改密码/端口后使用）
#   status       查看状态与密码配置
MODDIR=${0%/*}
SSH_DIR=/data/adb/f50ssh
LOG=$SSH_DIR/sshd.log
DB=$MODDIR/bin/dropbear
CONF=$SSH_DIR/password.conf    # 密码配置（明文，可查看/修改）
OPTS=$SSH_DIR/ssh.opts         # 可选：SSH_ENABLE / SSH_PORT

mkdir -p "$SSH_DIR"; chmod 700 "$SSH_DIR"
log(){ echo "[f50_ssh $(date '+%m-%d %H:%M:%S')] $*" >>"$LOG"; }
alive(){ [ -n "$1" ] && [ -d "/proc/$1" ] && [ "$(readlink /proc/$1/exe 2>/dev/null)" = "$DB" ]; }
stop_all(){
  kill "$(cat "$SSH_DIR/dropbear.pid" 2>/dev/null)" 2>/dev/null
  # 只杀本模块的 dropbear（按 exe 路径精确匹配），不误伤其他同名进程
  for p in $(pidof dropbear 2>/dev/null); do
    [ "$(readlink /proc/$p/exe 2>/dev/null)" = "$DB" ] && kill "$p" 2>/dev/null
  done
  rm -f "$SSH_DIR/dropbear.pid"
}

# SELinux 兜底
if [ "$(getenforce 2>/dev/null)" = "Enforcing" ] && [ -f /data/adb/magisk/magiskpolicy ]; then
  /data/adb/magisk/magiskpolicy --live "allow magisk * * *" >/dev/null 2>&1
fi

case "${1:-start}" in
  stop)
    stop_all; log "SSH stopped by user"
    echo "SSH 已停止（Magisk 停用模块+重启 可彻底关闭）"; exit 0 ;;
  status)
    echo "== 进程 =="; ps -A 2>/dev/null | grep dropbear | grep -v grep
    echo "== 端口 =="; netstat -ltn 2>/dev/null | grep ":$SSH_PORT "
    echo "== 密码配置 ($CONF) =="; cat "$CONF" 2>/dev/null
    exit 0 ;;
  restart) stop_all ;;
esac

# ---------- 可配置项 ----------
SSH_ENABLE=1
SSH_PORT=2222
[ -f "$OPTS" ] && . "$OPTS"
log "=== service.sh ${1:-start} (enable:$SSH_ENABLE port:$SSH_PORT) ==="

if [ "$SSH_ENABLE" != 1 ]; then
  stop_all; log "SSH_ENABLE=0，服务已停止"; exit 0
fi

# ---------- 密码（来自 password.conf，可在设备内直接查看/修改） ----------
PASSWORD=admin
if [ -f "$CONF" ] && grep -qs '^PASSWORD=' "$CONF"; then
  . "$CONF"
fi
PASSWORD=${PASSWORD:-admin}
if [ ! -f "$CONF" ]; then
  printf "# SSH 登录密码（明文保存，可直接修改本行）\n# 修改后执行: sh /data/adb/modules/f50_ssh/service.sh restart\nPASSWORD='%s'\n" "$PASSWORD" > "$CONF"
fi
chmod 600 "$CONF"

# ---------- 由明文密码生成 root 行，双写挂载源与模块副本 ----------
HASH=$("$MODDIR/bin/mkpasswd" "$PASSWORD") || { log "ERROR mkpasswd 失败"; exit 1; }
printf 'root:%s:0:0:root:%s:/bin/sh\n' "$HASH" "$SSH_DIR" > "$SSH_DIR/passwd"
chmod 644 "$SSH_DIR/passwd"
mkdir -p "$MODDIR/system/etc" 2>/dev/null
cp "$SSH_DIR/passwd" "$MODDIR/system/etc/passwd" 2>/dev/null

# ---------- 确保 /etc/passwd 视图可见（正常由 magic mount 提供；缺失则 bind） ----------
grep -qs '^root:' /etc/passwd 2>/dev/null || \
  mount -o bind "$SSH_DIR/passwd" /etc/passwd 2>/dev/null

# ---------- 主机密钥 ----------
[ -f "$SSH_DIR/dropbear_ed25519_host_key" ] || \
  "$MODDIR/bin/dropbearkey" -t ed25519 -f "$SSH_DIR/dropbear_ed25519_host_key" >>"$LOG" 2>&1
[ -f "$SSH_DIR/dropbear_rsa_host_key" ] || \
  "$MODDIR/bin/dropbearkey" -t rsa -s 2048 -f "$SSH_DIR/dropbear_rsa_host_key" >>"$LOG" 2>&1

# ---------- 防火墙放行 ----------
if command -v iptables >/dev/null 2>&1; then
  iptables -C INPUT -p tcp --dport "$SSH_PORT" -j ACCEPT 2>/dev/null \
    || iptables -I INPUT 1 -p tcp --dport "$SSH_PORT" -j ACCEPT 2>/dev/null
fi

# ---------- 防重复启动 ----------
if [ -f "$SSH_DIR/dropbear.pid" ]; then
  PID=$(cat "$SSH_DIR/dropbear.pid" 2>/dev/null)
  if alive "$PID"; then
    log "already running pid=$PID（配置如已变更请用 restart）"
    exit 0
  fi
  rm -f "$SSH_DIR/dropbear.pid"
fi

# ---------- 启动 ----------
"$DB" -F -p 0.0.0.0:$SSH_PORT \
      -r "$SSH_DIR/dropbear_ed25519_host_key" \
      -r "$SSH_DIR/dropbear_rsa_host_key" >>"$LOG" 2>&1 &
echo $! > "$SSH_DIR/dropbear.pid"
sleep 1
if alive "$(cat "$SSH_DIR/dropbear.pid" 2>/dev/null)"; then
  log "dropbear started pid=$(cat "$SSH_DIR/dropbear.pid") port=$SSH_PORT"
  echo "SSH 已启动: 端口 $SSH_PORT，用户 root，密码见 $CONF"
else
  log "ERROR dropbear failed to start"
  echo "启动失败，查看日志: tail -20 $LOG"
fi
