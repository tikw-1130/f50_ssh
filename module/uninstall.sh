#!/system/bin/sh
# 卸载清理：进程、挂载、防火墙规则、配置目录
# 说明：Magisk magic mount（/system/etc/passwd、/system/etc/shells 覆盖）与
#       magiskpolicy --live 注入的 SELinux 规则属于 boot 期/运行态产物，
#       只能在重启时清除 —— 卸载后请重启一次，即完全干净。
DB=/data/adb/modules/f50_ssh/bin/dropbear

# 进程：兼容模块目录已被手动删除的情况（exe 链接带 " (deleted)" 后缀）
for p in $(pidof dropbear 2>/dev/null); do
  e=$(readlink /proc/$p/exe 2>/dev/null)
  case "$e" in "$DB"|"$DB (deleted)") kill "$p" 2>/dev/null ;; esac
done

# 运行时 bind mount
umount /etc/passwd 2>/dev/null
umount /system/etc/passwd 2>/dev/null

# 防火墙：先摘掉 INPUT 里的跳转，再清空并删除专用链（与端口无关）
while iptables -D INPUT -p tcp -j F50SSH 2>/dev/null; do :; done
iptables -F F50SSH 2>/dev/null
iptables -X F50SSH 2>/dev/null

# 兼容 1.0.1 及更早版本直接插在 INPUT 上的规则
SSH_PORT=2222
[ -f /data/adb/f50ssh/ssh.opts ] && . /data/adb/f50ssh/ssh.opts
iptables -D INPUT -p tcp --dport "${SSH_PORT:-2222}" -j ACCEPT 2>/dev/null
[ "${SSH_PORT:-2222}" != 2222 ] && iptables -D INPUT -p tcp --dport 2222 -j ACCEPT 2>/dev/null

# 配置目录（含 password.conf、主机密钥、passwd、shells、bin/ 软链、日志、cleanup.sh）
rm -rf /data/adb/f50ssh

# ---------- 收尾自检（重启后应全部为空）----------
echo "== f50_ssh 卸载自检 =="
mount 2>/dev/null | grep -E 'f50ssh|f50_ssh' || echo "  mount      : 无残留"
iptables -S 2>/dev/null | grep -E 'F50SSH' || echo "  iptables   : 无残留"
pidof dropbear 2>/dev/null || echo "  进程       : 无残留"
ls -d /data/adb/f50ssh 2>/dev/null || echo "  配置目录   : 已删除"
echo "  提示       : 重启一次以清除 magic mount 与 live SELinux 规则"
