#!/system/bin/sh
# 卸载清理：进程、挂载、防火墙规则、配置目录
DB=/data/adb/modules/f50_ssh/bin/dropbear
for p in $(pidof dropbear 2>/dev/null); do
  [ "$(readlink /proc/$p/exe 2>/dev/null)" = "$DB" ] && kill "$p" 2>/dev/null
done
umount /system/etc/passwd 2>/dev/null || umount /etc/passwd 2>/dev/null
iptables -D INPUT -p tcp --dport 2222 -j ACCEPT 2>/dev/null
rm -rf /data/adb/f50ssh
